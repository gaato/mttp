///|
priv struct SocketConn[R, W] {
  reader : R
  writer : W
  close_ : () -> Unit
  mut closed : Bool
  mut eof : Bool
  /// Whether a read found the TLS session ended without close_notify;
  /// every later read raises `IncompleteClose` again, as `rt.Conn` asks.
  mut incomplete : Bool
  mut pending : Bytes
  /// Private scratch, never exposed as Bytes: reuse must not alias a read
  /// already returned or committed by the child of a cancelled waiter.
  mut read_buffer : FixedArray[Byte]
  mut read_size : Int32
  mut cancel_read : (() -> Unit)?
  mut cancel_write : (() -> Unit)?
  /// A cancelled TLS read may leave input on the connection below before
  /// the session gets to interpret it, including a peer's close_notify.
  lower : &@rt.Conn?
  /// For a TLS session, how many writes it has started on the connection
  /// beneath, which every byte it sends goes through, that may have sent
  /// bytes; `None` over TCP.
  lower_sends : (() -> Int64)?
  /// For a TLS session, the last error the connection beneath raised to
  /// it; `None` over TCP. See `cause`.
  lower_failure : (() -> @mttp_core.TransportError?)?
}

///|
impl[R : @io.BinaryReader, W : @io.BinaryWriter] @rt.Conn for SocketConn[R, W] with fn read(
  self,
  max_len~,
) {
  if max_len <= 0 {
    raise @mttp_core.TransportError(
      kind=Invalid,
      phase=Unknown,
      detail="max_len must be positive",
    )
  }
  if self.closed || (self.eof && self.pending.is_empty()) {
    return None
  }
  if !self.pending.is_empty() {
    return Some(self.take_pending(max_len))
  }
  if self.incomplete {
    raise incomplete_close_error()
  }
  let size = max_len.min(self.read_size)
  if self.read_buffer.length() < size {
    self.read_buffer = FixedArray::make(size, b'\x00')
  }
  let buffer = self.read_buffer
  // core's handle close can detach an outstanding read without waking it.
  // The group callback owns the I/O and joins before this operation returns.
  // Only close needs another child: it ends the group and wakes that owner,
  // even when the handle close detached its outstanding runtime operation.
  @async.with_task_group(group => {
    self.cancel_read = Some(() => {
      group.spawn_bg(no_wait=true, () => group.return_immediately())
    })
    defer {
      self.cancel_read = None
    }
    if self.closed {
      return
    }
    let n = self.reader.read_into(buffer.mut_view(end=size))
    // Commit consumed bytes in the child before waking its waiter. A
    // cancelled read-ahead waiter must not discard the next request.
    if n == 0 {
      self.eof = true
    } else {
      self.pending = Bytes::from_array(buffer[:n])
      // A small caller limit is not evidence that bulk storage is
      // useful. Only a full read at the current target grows it.
      if n == self.read_size {
        self.read_size = (self.read_size * 2).min(65536)
      }
    }
  }) catch {
    error => {
      // Cleanup may fail while the owner is being cancelled. The caller's
      // cancellation still wins over that ordinary I/O error.
      if @async.is_being_cancelled() {
        @async.pause()
      }
      raise self.read_failure(error)
    }
  }
  // A completed owner can race cancellation of its waiter. Deliver that
  // pending signal here, after committing bytes, as Task::wait used to do.
  if @async.is_being_cancelled() {
    @async.pause()
  }
  if self.closed || self.pending.is_empty() {
    None
  } else {
    Some(self.take_pending(max_len))
  }
}

///|
impl[R : @io.BinaryReader, W : @io.BinaryWriter] @rt.Conn for SocketConn[R, W] with fn has_read_result(
  self,
) {
  self.closed ||
  self.eof ||
  self.incomplete ||
  !self.pending.is_empty() ||
  (self.lower is Some(inner) && inner.has_read_result())
}

///|
/// The failure of a read. A TLS session whose peer closed the connection
/// beneath without close_notify is `IncompleteClose`, which `rt.Conn`
/// reserves for that end: the bytes before it may be the whole message
/// or a truncated one, and only the caller's framing can tell (RFC 9112,
/// section 9.8). Over TCP the end has no signal of its own to miss.
fn[R, W] SocketConn::read_failure(
  self : SocketConn[R, W],
  error : Error,
) -> @mttp_core.TransportError {
  if self.lower_sends is Some(_) && incomplete_close(error) {
    self.incomplete = true
    return incomplete_close_error()
  }
  transport_error(self.cause(error))
}

///|
fn incomplete_close_error() -> @mttp_core.TransportError {
  @mttp_core.TransportError(
    kind=IncompleteClose,
    phase=Unknown,
    detail="peer closed the TLS connection without close_notify",
  )
}

///|
fn[R, W] SocketConn::take_pending(
  self : SocketConn[R, W],
  max_len : Int32,
) -> Bytes {
  let n = self.pending.length().min(max_len)
  let bytes = self.pending[:n].to_owned()
  self.pending = self.pending[n:].to_owned()
  bytes
}

///|
impl[R : @io.BinaryReader, W : @io.BinaryWriter] @rt.Conn for SocketConn[R, W] with fn write(
  self,
  bytes,
) {
  if self.closed {
    raise @mttp_core.TransportError(
      kind=Closed,
      phase=Unknown,
      detail="connection closed",
    )
  }
  let lower_before = self.lower_sends.map(count => count())
  let completed = Ref(false)
  @async.with_task_group(group => {
    self.cancel_write = Some(() => {
      group.spawn_bg(no_wait=true, () => group.return_immediately())
    })
    defer {
      self.cancel_write = None
    }
    for offset = 0; offset < bytes.length(); {
      if self.closed {
        return
      }
      let end = offset + (bytes.length() - offset).min(65536)
      self.writer.write(bytes[offset:end])
      continue end
    }
    completed.val = true
  }) catch {
    error => {
      if @async.is_being_cancelled() {
        @async.pause()
      }
      raise self.write_failure(self.cause(error), lower_before)
    }
  }
  if @async.is_being_cancelled() {
    @async.pause()
  }
  if !completed.val {
    // Part of `bytes` may have left: not `Closed`, which promises none.
    raise self.write_failure(
      @mttp_core.TransportError(
        kind=Network,
        phase=Unknown,
        detail="connection closed during write",
      ),
      lower_before,
    )
  }
}

///|
/// The error to report for `error`, which the reader or writer raised.
///
/// A TLS session fails because the connection beneath it did, or on its
/// own. core/async wraps errors from beneath in `@io.ReaderError`
/// or `@io.WriterError`, so an error other than a `TransportError` stands for the
/// last failure beneath, if there was one: the session raises that failure
/// again from every operation after it.
fn[R, W] SocketConn::cause(self : SocketConn[R, W], error : Error) -> Error {
  match error {
    @mttp_core.TransportError(..) => error
    _ =>
      match self.lower_failure {
        Some(failure) =>
          match failure() {
            Some(lower) => lower
            None => error
          }
        None => error
      }
  }
}

///|
/// The failure of a write, `Closed` only when none of it was sent.
///
/// Over TLS, none was sent when no write the session made on the
/// connection beneath during this one may have sent bytes: it started
/// none, or each it started raised `Closed` there. OpenSSL refuses every
/// write without starting one once the session is shut down, as it is
/// after a read took the peer's close_notify, even a read whose caller was
/// cancelled before it returned EOF. Any failure is then `Closed`.
///
/// Otherwise part may have left, and a `Closed` becomes `Network`. That
/// covers a `Closed` from beneath after an earlier write there went
/// through, and a read's `Closed`: core/async's TLS keeps the error of a
/// read beneath and raises it again from the next flush of a write.
fn[R, W] SocketConn::write_failure(
  self : SocketConn[R, W],
  error : Error,
  lower_before : Int64?,
) -> @mttp_core.TransportError {
  let sent_none = match (lower_before, self.lower_sends) {
    (Some(before), Some(count)) => count() == before
    _ => false
  }
  match error {
    @mttp_core.TransportError(kind=Closed, phase~, detail~) if !sent_none =>
      @mttp_core.TransportError(kind=Network, phase~, detail~)
    @mttp_core.TransportError(..) => transport_error(error)
    _ if sent_none =>
      @mttp_core.TransportError(
        kind=Closed,
        phase=Unknown,
        detail="the TLS session refused the write: \{error}",
      )
    _ => transport_error(error)
  }
}

///|
impl[R : @io.BinaryReader, W : @io.BinaryWriter] @rt.Conn for SocketConn[R, W] with fn close(
  self,
) {
  if !self.closed {
    self.closed = true
    self.pending = b""
    self.read_buffer = []
    if self.cancel_read is Some(cancel) {
      cancel()
    }
    if self.cancel_write is Some(cancel) {
      cancel()
    }
    (self.close_)()
  }
}

///|
pub fn transport_error(error : Error) -> @mttp_core.TransportError {
  match error {
    @mttp_core.TransportError(..) as original => original
    _ =>
      @mttp_core.TransportError(
        kind=Network,
        phase=Unknown,
        detail=error.to_string(),
      )
  }
}

///|
/// Accepted sockets cross the runtime boundary only inside gaato/mttp.
pub fn from_tcp(tcp : @socket.Tcp) -> &@rt.Conn {
  SocketConn::{
    reader: tcp,
    writer: tcp,
    close_: () => tcp.close(),
    closed: false,
    eof: false,
    incomplete: false,
    pending: b"",
    read_buffer: [],
    read_size: 4096,
    cancel_read: None,
    cancel_write: None,
    lower: None,
    lower_sends: None,
    lower_failure: None,
  }
}

///|
/// Successful TLS owns both the TLS session and the underlying tunnel.
/// `lower_sends`, when given, counts the writes the session has started on
/// `inner` that may have sent bytes, leaving out those that raised
/// `Closed`: a write the session fails while that count stays put is
/// reported as `Closed`, which `rt.Conn` reserves for a write that sent
/// nothing. `lower_failure`, when given, returns the last error `inner`
/// raised to the session, which a failure of the session reports when
/// core/async wraps it.
pub fn from_tls(
  tls : @tls.Tls,
  inner : &@rt.Conn,
  lower_sends? : () -> Int64,
  lower_failure? : () -> @mttp_core.TransportError?,
) -> &@rt.Conn {
  SocketConn::{
    reader: tls,
    writer: tls,
    close_: () => {
      tls.close()
      inner.close()
    },
    closed: false,
    eof: false,
    incomplete: false,
    pending: b"",
    read_buffer: [],
    read_size: 4096,
    cancel_read: None,
    cancel_write: None,
    lower: Some(inner),
    lower_sends,
    lower_failure,
  }
}
