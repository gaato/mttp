// The server against this module's HTTP/2 client, gaato/mttp's HTTP/1.1
// client and curl, all on 127.0.0.1, with the test certificate of
// mttp_ng/testdata.

///|
async fn testdata(name : String) -> String {
  for dir in ["../../testdata", "testdata", "mttp_ng/testdata"] {
    if @fs.exists("\{dir}/\{name}") {
      return @fs.realpath("\{dir}/\{name}")
    }
  }
  fail("no testdata/\{name} below the working directory")
}

///|
async fn server_tls() -> @tls.ServerTls {
  @tls.ServerTls::from_pem(
    chain=@fs.read_text(testdata("localhost.pem")),
    key=@fs.read_text(testdata("localhost.key")),
  )
}

///|
/// How many `/drained` handlers started.
let drained_started : Ref[Int32] = Ref(0)

///|
/// The test handler, by path.
async fn answer(request : @mttp_core.Request) -> @mttp_core.Response noraise {
  let url = @mttp_core.Url::parse(request.url) catch {
    _ => return @mttp_core.Response::new(400)
  }
  match url.path {
    "/hello" =>
      @mttp_core.Response::new(
        200,
        headers=@mttp_core.Headers::of([
          ("content-type", "text/plain"),
          (
            "x-protocol",
            request.attributes.get(@mttp_core.protocol).unwrap_or(""),
          ),
          (
            "x-scheme",
            request.attributes.get(@mttp_core.connection_scheme).unwrap_or(""),
          ),
          // A connection-specific field the server must leave out.
          ("connection", "keep-alive"),
        ]),
        body=Bytes(b"hello"),
      )
    // Echoes the body and its x-checksum trailer, and answers with a
    // grpc-status trailer, or one a trailer section cannot carry.
    "/trailers" => {
      let body = request.body.read_all(max=8 << 20) catch {
        _ => return @mttp_core.Response::new(400)
      }
      let sum = request.body.trailers().get("x-checksum").unwrap_or("none")
      let trailers = if url.query == Some("bad") {
        @mttp_core.Headers::of([("content-length", "1")])
      } else {
        @mttp_core.Headers::of([("grpc-status", "0")])
      }
      @mttp_core.Response::new(
        200,
        body=@mttp_core.Body::with_trailers(
          @utf8.encode("\{@utf8.decode_lossy(body)} \{sum}"),
          trailers~,
        ),
      )
    }
    "/echo" => {
      let body = request.body.read_all(max=8 << 20) catch {
        error =>
          return @mttp_core.Response::new(
            if error is @mttp_core.TransportError(kind=TooLarge(..), ..) {
              413
            } else {
              400
            },
          )
      }
      @mttp_core.Response::new(
        200,
        headers=@mttp_core.Headers::of([
          ("x-received", body.length().to_string()),
          ("x-method", request.meth.to_string()),
        ]),
        body=Bytes(body),
      )
    }
    "/big" =>
      @mttp_core.Response::new(
        200,
        body=Stream(@mttp_core.StreamBody::new({ left: 100, size: 30000, })),
      )
    "/slow" => {
      @async.sleep(300)
      @mttp_core.Response::new(200, body=Bytes(b"slow"))
    }
    "/drained" => {
      drained_started.val += 1
      @async.sleep(300)
      @mttp_core.Response::new(200, body=Bytes(b"drained"))
    }
    "/badfield" =>
      // A field value with CR and LF, as a handler reflecting its input
      // might return.
      @mttp_core.Response::new(
        200,
        headers=@mttp_core.Headers::of([("x-echo", "a\r\nset-cookie: b")]),
      )
    "/bytes" =>
      // A large fixed body: the handler is done once it is queued.
      @mttp_core.Response::new(200, body=Bytes(Bytes::make(2000000, b'b')))
    "/events" =>
      // An endless event stream: one event, then silence.
      {
        ..@mttp_core.Response::new(
          200,
          body=Stream(@mttp_core.StreamBody::new(Events::{ sent: false, })),
        ),
        attributes: @mttp_core.Attributes::empty().put(
          @mttp_core.close_on_shutdown, true,
        ),
      }
    "/relay" =>
      // Streams the request body back, read by the response's producer.
      @mttp_core.Response::new(
        200,
        body=Stream(
          @mttp_core.StreamBody::new(Relay::{ request, done: false, }),
        ),
      )
    "/protected" => {
      // A handler that finishes its work even when its stream is reset.
      drained_started.val += 1
      @async.protect_from_cancel(() => @async.sleep(500)) catch {
        _ => ()
      }
      @mttp_core.Response::new(200, body=Bytes(b"protected"))
    }
    "/early" =>
      // Answers without reading the request body.
      @mttp_core.Response::new(413, body=Bytes(b"early"))
    _ => @mttp_core.Response::new(404)
  }
}

///|
/// A response body of `left` pieces of `size` bytes.
priv struct Pieces {
  mut left : Int32
  size : Int32
}

///|
impl @mttp_core.BodyStream for Pieces with fn read_some(self) {
  if self.left == 0 {
    return None
  }
  self.left -= 1
  Some(Bytes::make(self.size, b'p'))
}

///|
impl @mttp_core.BodyStream for Pieces with fn close(_) {
  ()
}

///|
/// Runs `run` with a server listening on 127.0.0.1, then stops it.
async fn with_server(
  run : async (Int32) -> Unit,
  tls~ : Bool = true,
  h2c~ : Bool = false,
  limits~ : @h1server.ServerLimits = @h1server.ServerLimits::default(),
  h2_limits~ : @h2server.H2Limits = @h2server.H2Limits::default(),
) -> Unit {
  let config = if tls { Some(server_tls()) } else { None }
  @async.with_timeout(30000, () => {
    @async.with_task_group(group => {
      let port : Ref[Int32?] = Ref(None)
      let listening = @cond_var.Cond()
      group.spawn_bg(() => {
        @h2server.serve(
          answer,
          addr="127.0.0.1:0",
          tls?=config,
          h2c~,
          limits~,
          h2_limits~,
          on_listen=addr => {
            port.val = Some(
              @string.parse_int(addr[addr.rev_find(":").unwrap() + 1:]) catch {
                _ => 0
              },
            )
            listening.broadcast()
          },
        )
      })
      while port.val is None {
        listening.wait()
      }
      run(port.val.unwrap())
      group.return_immediately()
    })
  })
}

///|
async fn h2_client(h2c~ : Bool = false) -> @h2client.H2Backend {
  @h2client.H2Backend::new(trust=PemFile(testdata("root.pem")), h2c~)
}

///|
let defaults : @mttp_core.SendOptions = @mttp_core.SendOptions::default()

///|
async fn text(response : @mttp_core.Response) -> String {
  @utf8.decode_lossy(response.body.read_all(max=16 << 20))
}

///|
async test "HTTP/2 over TLS, between this module's client and server" {
  with_server(port => {
    let client = h2_client()
    defer client.close()
    let response = client.send(
      @mttp_core.Request::get("https://localhost:\{port}/hello"),
      defaults,
    )
    assert_eq(response.status, 200)
    assert_eq(response.attributes.get(@mttp_core.protocol), Some("h2"))
    assert_eq(response.headers.get("x-protocol"), Some("h2"))
    assert_eq(response.headers.get("x-scheme"), Some("https"))
    assert_eq(response.headers.get("connection"), None)
    assert_true(response.headers.get("date") is Some(_))
    assert_eq(text(response), "hello")
  })
}

///|
async test "bodies both ways, and many streams at once" {
  with_server(port => {
    let client = h2_client()
    defer client.close()
    let big = Bytes::makei(300000, i => (i % 251).to_byte())
    let response = client.send(
      @mttp_core.Request::put("https://localhost:\{port}/echo").body_bytes(big),
      defaults,
    )
    assert_eq(response.headers.get("x-received"), Some("300000"))
    assert_true(response.body.read_all(max=1 << 20) == big)
    let response = client.send(
      @mttp_core.Request::get("https://localhost:\{port}/big"),
      defaults,
    )
    assert_eq(response.body.read_all(max=8 << 20).length(), 3000000)
    let answers = []
    @async.with_task_group(group => {
      for _ in 0..<40 {
        group.spawn_bg(() => {
          let response = client.send(
            @mttp_core.Request::get("https://localhost:\{port}/hello"),
            defaults,
          )
          answers.push(text(response))
        })
      }
    })
    assert_eq(answers.length(), 40)
    assert_true(answers.iter().all(a => a == "hello"))
    assert_eq(client.connections(), 1)
  })
}

///|
async test "a body over max_body_bytes is answered 413" {
  with_server(
    limits={ ..@h1server.ServerLimits::default(), max_body_bytes: 1000, },
    port => {
      let client = h2_client()
      defer client.close()
      // Declared: refused before the handler.
      let response = client.send(
        @mttp_core.Request::post("https://localhost:\{port}/echo").body_bytes(
          Bytes::make(5000, b'x'),
        ),
        defaults,
      )
      assert_eq(response.status, 413)
      ignore(text(response))
      // Streamed: the read that crosses it fails.
      let response = client.send(
        {
          ..@mttp_core.Request::post("https://localhost:\{port}/echo"),
          body: Stream(@mttp_core.StreamBody::new({ left: 5, size: 1000, })),
        },
        defaults,
      )
      assert_eq(response.status, 413)
      ignore(text(response))
    },
  )
}

///|
async test "an early answer ends the client's upload" {
  with_server(port => {
    let client = h2_client()
    defer client.close()
    let response = client.send(
      {
        ..@mttp_core.Request::post("https://localhost:\{port}/early"),
        body: Stream(
          @mttp_core.StreamBody::new({ left: 1000000, size: 16384, }),
        ),
      },
      defaults,
    )
    assert_eq(response.status, 413)
    assert_eq(text(response), "early")
    // The connection serves the next request.
    let response = client.send(
      @mttp_core.Request::get("https://localhost:\{port}/hello"),
      defaults,
    )
    assert_eq(text(response), "hello")
  })
}

///|
async test "a handler over handler_timeout_ms is answered 504" {
  with_server(
    limits={
      ..@h1server.ServerLimits::default(),
      handler_timeout_ms: Some(50),
    },
    port => {
      let client = h2_client()
      defer client.close()
      let response = client.send(
        @mttp_core.Request::get("https://localhost:\{port}/slow"),
        defaults,
      )
      assert_eq(response.status, 504)
      ignore(text(response))
    },
  )
}

///|
async test "a client without h2 by ALPN gets HTTP/1.1" {
  with_server(port => {
    // gaato/mttp's own backend speaks HTTP/1.1 and offers no ALPN.
    let client = @backend.AsyncBackend::new(
      config=@h1client.ClientConfig::default(),
      trust=PemFile(testdata("root.pem")),
    )
    defer client.close()
    let response = client.send(
      @mttp_core.Request::get("https://localhost:\{port}/hello"),
      defaults,
    )
    assert_eq(response.headers.get("x-protocol"), Some("http/1.1"))
    assert_eq(text(response), "hello")
  })
}

///|
async test "cleartext: HTTP/2 by prior knowledge with h2c, HTTP/1.1 otherwise" {
  with_server(tls=false, h2c=true, port => {
    let client = h2_client(h2c=true)
    defer client.close()
    let response = client.send(
      @mttp_core.Request::get("http://127.0.0.1:\{port}/hello"),
      defaults,
    )
    assert_eq(response.headers.get("x-protocol"), Some("h2"))
    assert_eq(response.headers.get("x-scheme"), Some("http"))
    assert_eq(text(response), "hello")
    let plain = @backend.AsyncBackend::new(
      config=@h1client.ClientConfig::default(),
    )
    defer plain.close()
    let response = plain.send(
      @mttp_core.Request::post("http://127.0.0.1:\{port}/echo").body_bytes(
        b"over HTTP/1.1",
      ),
      defaults,
    )
    assert_eq(text(response), "over HTTP/1.1")
  })
}

///|
async test "curl speaks HTTP/2 to it" {
  with_server(port => {
    let result = @process.run(
      "curl",
      [
        "--silent",
        "--show-error",
        "--http2",
        "--cacert",
        testdata("root.pem"),
        "--write-out",
        " %{http_version}",
        "https://localhost:\{port}/hello",
      ],
      stdout=Collect,
    )
    assert_eq(result.exit_code, 0)
    assert_eq(@utf8.decode_lossy(result.stdout_binary()), "hello 2")
  })
}

///|
async test "a stop lets a stream in flight finish" {
  let config = server_tls()
  let client = h2_client()
  defer client.close()
  let outcome : Ref[String?] = Ref(None)
  @async.with_timeout(30000, () => {
    @async.with_task_group(outer => {
      let port : Ref[Int32?] = Ref(None)
      let listening = @cond_var.Cond()
      let server = outer.spawn(allow_failure=true, () => {
        @h2server.serve(answer, addr="127.0.0.1:0", tls=config, on_listen=addr => {
          port.val = Some(
            @string.parse_int(addr[addr.rev_find(":").unwrap() + 1:]) catch {
              _ => 0
            },
          )
          listening.broadcast()
        })
      })
      while port.val is None {
        listening.wait()
      }
      let port = port.val.unwrap()
      let started = drained_started.val
      outer.spawn_bg(() => {
        // The listener only binds IPv4. The certificate has this IP SAN;
        // keep name resolution and IPv6 fallback out of the shutdown test.
        let response = client.send(
          @mttp_core.Request::get("https://127.0.0.1:\{port}/drained"),
          defaults,
        )
        outcome.val = Some(text(response))
      })
      // Stopped once the request is in its handler.
      while drained_started.val == started {
        @async.sleep(10)
      }
      server.cancel()
      server.wait() catch {
        @async.WaitedTaskAlreadyCancelled => ()
        error => raise error
      }
    })
  })
  assert_eq(outcome.val, Some("drained"))
}

///|
/// The handler cap refuses new streams but keeps reading the connection:
/// a handler reading a body that arrives in many DATA frames gets it whole.
/// (Pausing the reads at the cap starved such a handler, Codex's review of
/// #58.)
async test "at the handler cap, a running handler still gets its body" {
  with_server(
    h2_limits={ ..@h2server.H2Limits::default(), max_concurrent_streams: 1, },
    port => {
      let client = h2_client()
      defer client.close()
      let response = client.send(
        {
          ..@mttp_core.Request::post("https://localhost:\{port}/echo"),
          body: Stream(@mttp_core.StreamBody::new({ left: 40, size: 10000, })),
        },
        defaults,
      )
      assert_eq(response.headers.get("x-received"), Some("400000"))
      assert_eq(response.body.read_all(max=1 << 20).length(), 400000)
    },
  )
}

///|
/// A request body that sends a small piece every 40 ms, for 40 seconds.
priv struct Trickle {
  mut left : Int32
}

///|
impl @mttp_core.BodyStream for Trickle with fn read_some(self) {
  if self.left == 0 {
    return None
  }
  self.left -= 1
  @async.sleep(40)
  Some(Bytes::make(100, b't'))
}

///|
impl @mttp_core.BodyStream for Trickle with fn close(_) {
  ()
}

///|
async test "a request body that keeps trickling ends at body_timeout_ms" {
  // Each piece wakes the handler's read; the body's deadline runs from its
  // first read all the same. Were it reset by each piece, the upload would
  // outlast the test's 30 seconds.
  with_server(
    limits={ ..@h1server.ServerLimits::default(), body_timeout_ms: 300, },
    port => {
      let client = h2_client()
      defer client.close()
      let response = client.send(
        {
          ..@mttp_core.Request::post("https://localhost:\{port}/echo"),
          body: Stream(@mttp_core.StreamBody::new({ left: 1000, })),
        },
        defaults,
      )
      // The body's failure decides the answer, as h1server's does.
      assert_eq(response.status, 408)
      response.close()
    },
  )
}

///|
/// nghttp2 checks only what it receives: a response field with CR or LF is
/// refused here, as h1server refuses one (the audit of #58).
async test "a response with an invalid field is answered 500" {
  with_server(port => {
    let client = h2_client()
    defer client.close()
    let response = client.send(
      @mttp_core.Request::get("https://localhost:\{port}/badfield"),
      defaults,
    )
    assert_eq(response.status, 500)
    assert_eq(response.headers.get("x-echo"), None)
    ignore(text(response))
  })
}

///|
/// One event, then nothing until the server stops.
priv struct Events {
  mut sent : Bool
}

///|
impl @mttp_core.BodyStream for Events with fn read_some(self) {
  if !self.sent {
    self.sent = true
    return Some(b"data: one\n\n")
  }
  @async.sleep(1000000)
  None
}

///|
impl @mttp_core.BodyStream for Events with fn close(_) {
  ()
}

///|
/// A response marked `close_on_shutdown` ends where its stream got to when
/// the server stops, as h1server ends one, instead of holding the stop for
/// its whole drain time and being cut off (Codex's review of #58).
async test "a stop ends a close_on_shutdown stream cleanly" {
  let config = server_tls()
  let client = h2_client()
  defer client.close()
  let outcome : Ref[String?] = Ref(None)
  @async.with_timeout(20000, () => {
    @async.with_task_group(outer => {
      let port : Ref[Int32?] = Ref(None)
      let listening = @cond_var.Cond()
      let server = outer.spawn(allow_failure=true, () => {
        @h2server.serve(answer, addr="127.0.0.1:0", tls=config, on_listen=addr => {
          port.val = Some(
            @string.parse_int(addr[addr.rev_find(":").unwrap() + 1:]) catch {
              _ => 0
            },
          )
          listening.broadcast()
        })
      })
      while port.val is None {
        listening.wait()
      }
      let port = port.val.unwrap()
      let response = client.send(
        @mttp_core.Request::get("https://localhost:\{port}/events"),
        defaults,
      )
      // The head comes after the first event was pulled.
      assert_eq(response.status, 200)
      server.cancel()
      outcome.val = Some(text(response))
    })
  })
  assert_eq(outcome.val, Some("data: one\n\n"))
}

///|
/// A streamed response's first piece is pulled before the head, so a
/// producer that meets the request body's failure decides the answer, as
/// in h1server.
async test "a producer meeting the request body's failure is answered with it" {
  with_server(
    limits={ ..@h1server.ServerLimits::default(), max_body_bytes: 1000, },
    port => {
      let client = h2_client()
      defer client.close()
      let response = client.send(
        {
          ..@mttp_core.Request::post("https://localhost:\{port}/relay"),
          body: Stream(@mttp_core.StreamBody::new({ left: 10, size: 1000, })),
        },
        defaults,
      )
      assert_eq(response.status, 413)
      ignore(text(response))
    },
  )
}

///|
/// A response body that reads the request's, whole, as its one piece.
priv struct Relay {
  request : @mttp_core.Request
  mut done : Bool
}

///|
impl @mttp_core.BodyStream for Relay with fn read_some(self) {
  if self.done {
    return None
  }
  self.done = true
  Some(self.request.body.read_all(max=1 << 20))
}

///|
impl @mttp_core.BodyStream for Relay with fn close(_) {
  ()
}

///|
/// A response still going out keeps its connection busy after its handler
/// returned: `header_timeout_ms` does not end the connection under a slow
/// download (Codex's review of #58).
async test "a slow download outlasts header_timeout_ms" {
  with_server(
    limits={ ..@h1server.ServerLimits::default(), header_timeout_ms: 300, },
    port => {
      let client = h2_client()
      defer client.close()
      let response = client.send(
        @mttp_core.Request::get("https://localhost:\{port}/bytes"),
        defaults,
      )
      guard response.body is Stream(cell) else { fail("no stream body") }
      let source = cell.take()
      let mut total = 0
      while source.read_some() is Some(bytes) {
        total += bytes.length()
        @async.sleep(20)
      }
      assert_eq(total, 2000000)
    },
  )
}

///|
/// A TLS connection of this module's client to the server on `port`,
/// offering `alpn`.
async fn raw_tls(port : Int32, alpn : String) -> @tls.TlsConn {
  let tcp = @conn.TcpDialer::new().connect(host="127.0.0.1", port~)
  @tls.ClientTls::new(trust=PemFile(testdata("root.pem")), alpn=[alpn]).connect(
    tcp,
    host="localhost",
    coordination=@runtime.RuntimeCoordination::new(),
  )
}

///|
/// Reads `conn` to its end: the bytes, and whether the server ended the
/// session with close_notify (EOF) rather than without (IncompleteClose).
async fn read_to_end(conn : @tls.TlsConn) -> (Bytes, Bool) {
  let got = Buffer()
  while true {
    let chunk = conn.read(max_len=65536) catch {
      @mttp_core.TransportError(kind=IncompleteClose, ..) =>
        return (got.to_bytes(), false)
      error => raise error
    }
    match chunk {
      Some(bytes) => got.write_bytesview(bytes)
      None => return (got.to_bytes(), true)
    }
  }
  (got.to_bytes(), true)
}

///|
/// A body delimited by the close is whole only if close_notify follows it
/// (RFC 9112, section 9.8): the server sends it once the body ended.
async test "an HTTP/1.0 body delimited by the close ends with close_notify" {
  with_server(port => {
    let conn = raw_tls(port, "http/1.1")
    defer conn.close()
    conn.write(b"GET /big HTTP/1.0\r\nhost: localhost\r\n\r\n")
    let (bytes, notified) = read_to_end(conn)
    let text = @utf8.decode_lossy(bytes)
    assert_true(text.has_prefix("HTTP/1.1 200 "))
    assert_true(
      !text.contains("transfer-encoding") && !text.contains("content-length"),
    )
    let head_end = text.find("\r\n\r\n").unwrap() + 4
    assert_eq(bytes.length() - head_end, 3000000)
    assert_true(notified)
  })
}

///|
async test "an HTTP/2 connection over TLS ends with close_notify" {
  with_server(
    limits={ ..@h1server.ServerLimits::default(), header_timeout_ms: 200, },
    port => {
      let conn = raw_tls(port, "h2")
      defer conn.close()
      assert_eq(conn.alpn(), Some("h2"))
      // The preface and empty SETTINGS; then nothing, so the server ends
      // the idle connection with GOAWAY.
      conn.write(
        b"PRI * HTTP/2.0\r\n\r\nSM\r\n\r\n\x00\x00\x00\x04\x00\x00\x00\x00\x00",
      )
      let (_, notified) = read_to_end(conn)
      assert_true(notified)
    },
  )
}

///|
/// A body delimited by the close and cut at shutdown must not look whole:
/// the server closes without close_notify.
async test "an HTTP/1.0 body delimited by the close and cut at a stop ends without close_notify" {
  let config = server_tls()
  let outcome : Ref[(Bytes, Bool)?] = Ref(None)
  @async.with_timeout(30000, () => {
    @async.with_task_group(outer => {
      let port : Ref[Int32?] = Ref(None)
      let listening = @cond_var.Cond()
      let server = outer.spawn(allow_failure=true, () => {
        @h2server.serve(answer, addr="127.0.0.1:0", tls=config, on_listen=addr => {
          port.val = Some(
            @string.parse_int(addr[addr.rev_find(":").unwrap() + 1:]) catch {
              _ => 0
            },
          )
          listening.broadcast()
        })
      })
      while port.val is None {
        listening.wait()
      }
      let conn = raw_tls(port.val.unwrap(), "http/1.1")
      defer conn.close()
      conn.write(b"GET /events HTTP/1.0\r\nhost: localhost\r\n\r\n")
      // The head and the first event, then the stop.
      let first = conn.read(max_len=65536)
      assert_true(first is Some(_))
      server.cancel()
      outcome.val = Some(read_to_end(conn))
    })
  })
  guard outcome.val is Some((_, notified)) else { fail("no outcome") }
  assert_false(notified)
}

///|
/// A request that expects `100 Continue` gets it when the handler reads its
/// body, before the client sends any of it, as h1server sends it (Codex's
/// review of #58); another expectation is refused with 417, and CONNECT
/// with 501. The client here is a bare session that sends the body only
/// after the 100, as a client that waits for it does.
async test "Expect: 100-continue gets a 100 before the body is sent, over HTTP/2" {
  with_server(
    limits={ ..@h1server.ServerLimits::default(), body_timeout_ms: 2000, },
    port => {
      let conn = raw_tls(port, "h2")
      defer conn.close()
      let session = @h2.H2Session::client()
      defer session.free()
      let heads : Array[(Int32, String)] = []
      let bodies : Map[Int32, Buffer] = Map([])
      let ended : Array[Int32] = []
      // Writes what the session has to say, then reads until `done`.
      let exchange = async fn(done : () -> Bool) {
        while true {
          let out = session.output()
          if out.length() > 0 {
            conn.write(out)
          }
          for event in session.events() {
            match event {
              Headers(stream~, fields~, end_stream~, ..) => {
                heads.push((stream, fields[0].1))
                if end_stream {
                  ended.push(stream)
                }
              }
              Data(stream~, data) => {
                session.consume_connection(data.length())
                session.consume_stream(stream, data.length())
                if !bodies.contains(stream) {
                  bodies[stream] = Buffer()
                }
                bodies[stream].write_bytesview(data)
              }
              EndStream(stream~) => ended.push(stream)
              _ => ()
            }
          }
          if done() {
            break
          }
          guard conn.read(max_len=65536) is Some(bytes) else {
            fail("the server closed the connection")
          }
          session.recv(bytes)
        }
      }
      let request = (meth : String, path : String, expect : String) => {
        [
          (":method", meth),
          (":scheme", "https"),
          (":authority", "localhost"),
          (":path", path),
          ("expect", expect),
        ]
      }
      let id = session.submit_request(
        request("POST", "/echo", "100-continue"),
        body=true,
      )
      exchange(() => heads.contains((id, "100")))
      session.push(id, b"sent after the 100", end=true)
      exchange(() => ended.contains(id))
      assert_eq(heads.filter(h => h.0 == id).map(h => h.1), ["100", "200"])
      assert_eq(
        bodies.get(id).map(b => @utf8.decode_lossy(b.to_bytes())),
        Some("sent after the 100"),
      )
      let refused = session.submit_request(
        request("POST", "/echo", "something-else"),
        body=false,
      )
      exchange(() => ended.contains(refused))
      assert_eq(heads.filter(h => h.0 == refused).map(h => h.1), ["417"])
      let connect = session.submit_request(
        [(":method", "CONNECT"), (":authority", "example.com:443")],
        body=false,
      )
      exchange(() => ended.contains(connect))
      assert_eq(heads.filter(h => h.0 == connect).map(h => h.1), ["501"])
    },
  )
}

///|
/// The handler cap counts a handler whose stream was reset until it ends:
/// with a cap of one, a request opened right after resetting the first,
/// while its handler still runs, is refused with REFUSED_STREAM, so a
/// client that opens and resets streams cannot pile up handlers
/// (CVE-2023-44487).
async test "a reset stream's handler counts against the cap until it ends" {
  with_server(
    h2_limits={ ..@h2server.H2Limits::default(), max_concurrent_streams: 1, },
    port => {
      let conn = raw_tls(port, "h2")
      defer conn.close()
      let session = @h2.H2Session::client()
      defer session.free()
      let closed : Map[Int32, @h2.ErrorCode] = Map([])
      let flush = async fn() {
        let out = session.output()
        if out.length() > 0 {
          conn.write(out)
        }
      }
      let get = (path : String) => {
        [
          (":method", "GET"),
          (":scheme", "https"),
          (":authority", "localhost"),
          (":path", path),
        ]
      }
      // SETTINGS both ways, so the client knows the limit of one.
      flush()
      while true {
        guard conn.read(max_len=65536) is Some(bytes) else {
          fail("the server closed the connection")
        }
        session.recv(bytes)
        ignore(session.events())
        flush()
        if session.peer_max_streams() == 1 {
          break
        }
      }
      let started = drained_started.val
      let first = session.submit_request(get("/protected"), body=false)
      flush()
      while drained_started.val == started {
        @async.sleep(5)
      }
      session.reset(first, Cancel)
      let second = session.submit_request(get("/hello"), body=false)
      flush()
      while !closed.contains(second) {
        guard conn.read(max_len=65536) is Some(bytes) else {
          fail("the server closed the connection")
        }
        session.recv(bytes)
        for event in session.events() {
          if event is Closed(stream~, code~) {
            closed[stream] = code
          }
        }
        flush()
      }
      assert_eq(closed.get(second), Some(RefusedStream))
    },
  )
}

///|
/// A stream reset with NO_ERROR before its response ended ends its handler
/// as any other reset does: a silent `close_on_shutdown` stream reset so
/// otherwise held its handler, and with it the only slot under a cap of one,
/// until the server stopped (Codex's review of #58).
async test "a NO_ERROR reset before the response ended frees the handler" {
  with_server(
    h2_limits={ ..@h2server.H2Limits::default(), max_concurrent_streams: 1, },
    port => {
      let conn = raw_tls(port, "h2")
      defer conn.close()
      let session = @h2.H2Session::client()
      defer session.free()
      let heads : Map[Int32, String] = Map([])
      let closed : Map[Int32, @h2.ErrorCode] = Map([])
      let flush = async fn() {
        let out = session.output()
        if out.length() > 0 {
          conn.write(out)
        }
      }
      let step = async fn() {
        guard conn.read(max_len=65536) is Some(bytes) else {
          fail("the server closed the connection")
        }
        session.recv(bytes)
        for event in session.events() {
          match event {
            Headers(stream~, fields~, ..) => heads[stream] = fields[0].1
            Data(stream~, data) => {
              session.consume_connection(data.length())
              session.consume_stream(stream, data.length())
            }
            Closed(stream~, code~) => closed[stream] = code
            _ => ()
          }
        }
        flush()
      }
      let get = (path : String) => {
        [
          (":method", "GET"),
          (":scheme", "https"),
          (":authority", "localhost"),
          (":path", path),
        ]
      }
      flush()
      while session.peer_max_streams() != 1 {
        step()
      }
      let events = session.submit_request(get("/events"), body=false)
      flush()
      while !heads.contains(events) {
        step()
      }
      session.reset(events, NoError)
      flush()
      // The handler is cancelled, and its slot comes back once it ended.
      @async.sleep(200)
      let next = session.submit_request(get("/hello"), body=false)
      flush()
      while !closed.contains(next) {
        step()
      }
      assert_eq(heads.get(next), Some("200"))
      assert_eq(closed.get(next), Some(NoError))
    },
  )
}
