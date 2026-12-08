// The exchange loop of one connection: read a head, refuse it or hand the
// request to the handler while a monitor watches the peer, write the
// response, drain what the handler left unread, and decide whether the next
// request may follow. Every exit closes the connection (in `serve_conn`).

///|
priv struct Session {
  wire : Wire
  clock : &@rt.Clock
  auto_date : Bool
  mut date_cache : (Int64, String)?
  coordination : &@rt.Coordination
  handler : @mttp_core.Handler
  limits : ServerLimits
  scheme : String
  peer : String?
  authority : String
  on_error : (@mttp_core.TransportError) -> Unit
  on_response_complete : () -> Unit
  stopping : () -> Bool
  background : ((async () -> Unit) -> Unit)?
  mut control : @control.SessionState
  mut upgrade : (async (&@rt.Conn, Bytes, () -> Bool) -> Unit noraise)?
  /// Whether the last message written ended as its framing says, so that a
  /// close now cuts nothing short (`serve_conn`'s `before_close`).
  mut clean : Bool
}

///|
fn Session::set_busy(self : Session, busy : Bool) -> Unit {
  self.control = self.control.step(if busy { Begin } else { Finish }).state
}

///|
fn Session::report(self : Session, error : @mttp_core.TransportError) -> Unit {
  (self.on_error)(error)
}

///|
/// Serves requests until the connection ends or must close.
async fn Session::run(self : Session) -> Unit noraise {
  while !(self.stopping)() {
    self.set_busy(false)
    match self.wire.head(self.limits) {
      Idle => return
      Lost(error) => {
        self.report(error)
        return
      }
      Refuse(status~, error~) => {
        self.report(error)
        self.reject(status)
        return
      }
      Request(request) => {
        self.set_busy(true)
        if !self.exchange(request) {
          return
        }
      }
    }
  }
}

///|
/// Serves one request; `true` when the connection may carry the next one.
async fn Session::exchange(
  self : Session,
  parsed : @h1.ParsedRequest,
) -> Bool noraise {
  let { meth, target, version, headers, } = parsed
  let framing = @h1.request_framing(headers) catch {
    @h1.ParseError(kind~, detail~) => {
      self.report(@mttp_core.TransportError(kind=Protocol, phase=Head, detail~))
      self.reject(framing_status(kind))
      return false
    }
  }
  if meth == Connect {
    self.report(protocol("CONNECT is not served"))
    self.reject(501)
    return false
  }
  if headers.contains("upgrade") &&
    !(framing is NoBody || framing is Length(0L)) {
    self.report(protocol("an upgrade request must not carry a body"))
    self.reject(400)
    return false
  }
  if framing is Length(n) && n > self.limits.max_body_bytes.to_int64() {
    self.report(
      @mttp_core.TransportError(
        kind=TooLarge(limit=self.limits.max_body_bytes),
        phase=Head,
        detail="Content-Length exceeds \{self.limits.max_body_bytes} bytes",
      ),
    )
    self.reject(413)
    return false
  }
  // An HTTP/1.0 client cannot wait for 100 Continue, so its expectation is
  // ignored (RFC 9110, section 10.1.1); any other expectation is refused.
  let expect = match headers.get_all("expect") {
    [] => false
    [value] if lower_trim(value) == "100-continue" => version == Http11
    _ => {
      self.report(protocol("unsupported expectation"))
      self.reject(417)
      return false
    }
  }
  let url = self.request_url(target, headers) catch {
    error => {
      self.report(error)
      self.reject(400)
      return false
    }
  }
  let source = RequestBody::new(
    self.wire,
    self.clock,
    self.coordination,
    framing,
    self.limits,
    expect~,
  )
  let body : @mttp_core.Body = if source.done {
    Empty
  } else {
    Stream(
      @mttp_core.StreamBody::new(
        source,
        length?=match framing {
          Length(n) => Some(n)
          _ => None
        },
      ),
    )
  }
  defer (if body is Stream(stream) { stream.close() })
  let mut attributes = @mttp_core.Attributes::empty().put(
    @mttp_core.protocol,
    alpn_id(version),
  )
  if self.peer is Some(peer) {
    attributes = attributes.put(@mttp_core.remote_addr, peer)
  }
  // The scheme serve_conn was given, not the target's.
  if @mttp_core.connection_scheme_of(self.scheme) is Some(scheme) {
    attributes = attributes.put(@mttp_core.connection_scheme, scheme)
  }
  if self.background is Some(schedule) {
    attributes = attributes.put(@mttp_core.background, schedule)
  }
  let request = @mttp_core.Request::{
    ..@mttp_core.Request::new(meth, url),
    headers,
    body,
    attributes,
  }
  let mut keep = false
  self.coordination.supervise(
    primary=() => keep = self.respond(request, source, version),
    monitor=() => self.watch_peer(source),
  ) catch {
    error => {
      self.report(error)
      return false
    }
  }
  // supervise has joined the peer monitor, including its cancelled read.
  // No HTTP reader or timer survives the hand-over.
  if self.upgrade is Some(upgrade) {
    self.upgrade = None
    let pending = self.wire.pending
    self.wire.pending = b""
    upgrade(self.wire.conn, pending, self.stopping)
    // The upgraded protocol frames its own messages.
    self.clean = true
    return false
  }
  keep
}

///|
/// Runs the handler, writes its response and drains the rest of the body;
/// `true` when the connection may carry the next request.
async fn Session::respond(
  self : Session,
  request : @mttp_core.Request,
  source : RequestBody,
  version : @h1.Version,
) -> Bool noraise {
  let response = match self.limits.handler_timeout_ms {
    None => (self.handler)(request)
    Some(ms) => {
      let mut response = None
      // A handler that returned has finished, whatever the deadline did
      // after it.
      let _ = self.wire.timer.within(ms, () => {
        response = Some((self.handler)(request))
      })
      guard response is Some(response) else {
        self.report(timeout(ms, Unknown, "the handler"))
        self.reject(504)
        return false
      }
      response
    }
  }
  // A returned body keeps admission through all wire writes and draining,
  // also on error/cancellation. An accepted upgrade owns the connection
  // beyond this HTTP exchange, until its hand-over callback has returned.
  defer (if self.upgrade is None { (self.on_response_complete)() })
  // A body the handler could not read is answered with its own status, even
  // when the handler caught the failure and returned a response.
  let input_failed = source.failure is Some(_)
  let response = match source.failure {
    Some(error) => {
      response.close()
      self.report(error)
      @mttp_core.Response::new(
        body_status(error),
        headers=@mttp_core.Headers::of([("connection", "close")]),
      )
    }
    None => response
  }
  let keep_alive = match version {
    Http11 => !has_token(request.headers, "connection", "close")
    _ =>
      has_token(request.headers, "connection", "keep-alive") &&
      !has_token(request.headers, "connection", "close")
  }
  let close = (self.stopping)() ||
    !keep_alive ||
    has_token(response.headers, "connection", "close") ||
    response.attributes.get(@mttp_core.abandon_request_body) == Some(true) ||
    source.expect
  let response = @ws.prepare_upgrade(
    response,
    clock=self.clock,
    timer=self.wire.timer,
    coordination=self.coordination,
  )
  let sent = Ref(false)
  if response.status == 101 &&
    version == Http11 &&
    has_token(request.headers, "connection", "upgrade") &&
    request.headers.get_all("upgrade").iter().any(v => !v.trim().is_empty()) &&
    response.attributes.get(@rt.upgrade) is Some(upgrade) {
    defer response.close()
    self.write_upgrade(response, sent) catch {
      error => {
        self.report(error)
        if !sent.val {
          self.reject(500)
        }
        return false
      }
    }
    self.upgrade = Some(upgrade)
    return false
  }
  let reused = self.write_response(
    response,
    source,
    request.meth,
    version,
    close,
    sent,
  ) catch {
    error => {
      self.report(error)
      if !sent.val {
        // The producer's timer can cancel a request pull before its own
        // timer records a failure. An unread body alone proves nothing:
        // an independent producer's timeout is a server failure.
        let status = match (source.failure, error) {
          (Some(failure), _) => body_status(failure)
          (None, @mttp_core.TransportError(kind=Timeout(..), phase=Body, ..)) if source.reading =>
            408
          _ => 500
        }
        self.reject(status)
      }
      return false
    }
  }
  // A later response pull may have caught an input error after the head was
  // sent. Report it even when Connection: close already prevents draining.
  if !input_failed && source.failure is Some(error) {
    self.report(error)
    return false
  }
  reused &&
  (source.drain() catch {
    error => {
      self.report(error)
      false
    }
  })
}

///|
/// Until the first body pull, reads raw bytes into the existing 64 KiB
/// pending buffer. A claim cancels and joins that read before waking the
/// body reader: the connection always has exactly one reader. Full buffers
/// stop monitoring; progress then relies on body pulls or a configured
/// handler deadline. Read-ahead does not parse a body, start its timer or
/// send 100 Continue.
/// Once the body is complete, one bounded read watches for peer failure.
/// Clean EOF always preserves the current response (a sending half-close).
async fn Session::watch_peer(
  self : Session,
  source : RequestBody,
) -> Unit raise @mttp_core.TransportError {
  if !source.done {
    self.coordination.supervise(primary=() => source.claim.wait(), monitor=() => {
      // Append tiny fragments without repeatedly copying the whole buffer.
      // Restore pending input on every exit, including handoff cancellation.
      let pending = Buffer()
      pending.write_bytesview(self.wire.pending)
      self.wire.pending = b""
      defer {
        self.wire.pending = pending.to_bytes()
      }
      while !source.claimed && pending.length() < io_bytes {
        match self.read_peer(io_bytes - pending.length()) {
          None => return
          Some(bytes) => pending.write_bytesview(bytes)
        }
      }
    })
    source.ready.notify()
  }
  while !source.done {
    source.changed.wait()
  }
  if !self.wire.pending.is_empty() {
    return
  }
  if self.read_peer(io_bytes) is Some(bytes) {
    self.wire.unread(bytes)
  }
}

///|
/// Reads directly from the connection. Only the peer monitor calls this,
/// while it owns the read direction.
async fn Session::read_peer(
  self : Session,
  max_len : Int32,
) -> Bytes? raise @mttp_core.TransportError {
  let next = read_conn(self.wire.conn, max_len) catch {
    error => {
      let change = self.control.step(PeerFailure)
      self.control = change.state
      if change.cancel_exchange {
        let @mttp_core.TransportError(kind~, detail~, ..) = error
        raise @mttp_core.TransportError(kind~, phase=Unknown, detail~)
      }
      return None
    }
  }
  match next {
    None => {
      self.control = self.control.step(PeerEof).state
      None
    }
    Some(_) => next
  }
}

///|
/// Answers with a bare `status` and `Connection: close`, ignoring failures:
/// the connection closes next either way.
async fn Session::reject(self : Session, status : Int32) -> Unit noraise {
  let date = if self.auto_date { "date: \{self.date()}\r\n" } else { "" }
  let head = "HTTP/1.1 \{status} \{@mttp_core.reason_phrase(status)}\r\nconnection: close\r\n\{date}content-length: 0\r\n\r\n"
  self.clean = false
  self.wire.write(@mttp_core.encode_utf8(head), self.limits.body_timeout_ms) catch {
    _ => return
  }
  self.clean = true
}

///|
/// Cache by the clock's second, including backward jumps. Floor negative
/// times like format_http_date, without overflowing at Int64's minimum.
fn Session::date(self : Session) -> String {
  let now = self.clock.now_unix_ms()
  let second = if now < 0L { (now + 1L) / 1000L - 1L } else { now / 1000L }
  if self.date_cache is Some((cached, text)) && cached == second {
    return text
  }
  let text = @mttp_core.format_http_date(now)
  self.date_cache = Some((second, text))
  text
}

///|
/// The absolute URL the handler sees: an absolute-form target as it came
/// (its host wins over `Host`, RFC 9112, section 3.2.2), otherwise the
/// configured scheme, the `Host` field (or the configured authority when an
/// HTTP/1.0 request has none) and the target. The asterisk-form of `OPTIONS
/// *` becomes the path `/*`.
fn Session::request_url(
  self : Session,
  target : String,
  headers : @mttp_core.Headers,
) -> String raise @mttp_core.TransportError {
  let url = if target.has_prefix("/") || target == "*" {
    let host = headers.get("host").unwrap_or(self.authority)
    let path = if target == "*" { "/*" } else { target }
    "\{self.scheme}://\{host}\{path}"
  } else {
    target
  }
  let _ = @mttp_core.Url::parse(url) catch {
    _ => raise protocol("the request URL does not parse")
  }
  url
}

///|
fn protocol(detail : String) -> @mttp_core.TransportError {
  @mttp_core.TransportError(kind=Protocol, phase=Head, detail~)
}

///|
fn lower_trim(value : String) -> String {
  value.trim(chars=" \t").to_owned().to_lower()
}

///|
/// The ALPN identifier of a wire version (`@mttp_core.protocol`).
fn alpn_id(version : @h1.Version) -> String {
  match version {
    Http10 => "http/1.0"
    _ => "http/1.1"
  }
}

///|
/// Whether a comma-separated field `name` lists `wanted`, ignoring case.
fn has_token(
  headers : @mttp_core.Headers,
  name : String,
  wanted : String,
) -> Bool {
  headers
  .get_all(name)
  .iter()
  .any(field => {
    field.split(",").any(token => lower_trim(token.to_owned()) == wanted)
  })
}
