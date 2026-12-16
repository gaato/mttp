# gaato/mttp_core/h1client

An HTTP/1.1 client connection engine over the `gaato/mttp_core/rt` ports.

It keeps a pool of connections per origin, admits at most the configured number
of active exchanges, reads every response head, chunk-size line and trailer
section through the bounded `gaato/mttp_core/h1` codec, and puts each phase of an
exchange under a deadline. `Client` implements `@mttp_core.Backend`, so a policy
layer (retries, redirects, cookies, content decoding) wraps it without
knowing it.

> [`gaato/mttp`](https://mooncakes.io/docs/gaato/mttp) wires
> this engine to sockets, TLS and an event loop; most applications use that
> instead.

## Sending a request

The engine needs the ports only: a `Dialer`, a `Clock`, a `Timer` and a
`Coordination`. Here the in-memory doubles of `gaato/mttp_core/sim` stand in for
a network, so the example runs on every target:

```mbt check
///|
test "send a request and read the response" {
  let driver = @driver.Driver::new()
  let conn = @sim.ScriptedConn::new([
    Chunk(b"HTTP/1.1 200 OK\r\nContent-Length: 5\r\n\r\nhello"),
  ])
  let client = @h1client.Client::new(
    dialer=@sim.ScriptedDialer::new([conn]),
    clock=@sim.SimClock::new(driver),
    timer=@sim.SimTimer::new(driver),
    coordination=@sim.SimCoordination::new(driver),
    config={
      ..@h1client.ClientConfig::default(),
      connect_timeout_ms: Some(10000),
    },
    max_connection_age_ms=300000,
  )
  driver.run(() => {
    let response = client.send(
      @mttp_core.Request::get("http://example.test/"),
      { timeout_ms: Some(30000), body: Exchange(max_bytes=1 << 20), },
    )
    assert_eq(response.status, 200)
    guard response.body is Stream(body) else { fail("expected a body") }
    assert_eq(@mttp_core.read_bounded(body.take(), 1 << 20), b"hello")
    // Read to its end, the connection is parked for the next request.
    assert_eq(client.idle_connections(), 1)
    client.close()
  })
  assert_eq(conn.closes(), 1)
}
```

`max_connection_age_ms` is an optional constructor argument, separate from
the frozen `ClientConfig`. It defaults to `None` (off), preserving existing
reuse behavior. Age starts at the beginning of the dial and does not reset
when a connection is parked again. At the boundary, the next pool take
closes it and dials again, allowing DNS changes to take effect. Active
exchanges continue; zero or less prevents reuse. Build `ClientConfig` from
`default()` and record update as above.

`ProxyConfig::fixed("socks5h://user:password@proxy.test:1080")` selects
SOCKS5 CONNECT (RFC 1928) and optional username/password authentication
(RFC 1929). Names use ATYP 3 and are resolved by the proxy; numeric IPv4
and IPv6 literals use ATYP 1 and 4 respectively, with no DNS lookup;
HTTPS then starts TLS inside the tunnel with the original hostname.
`from_env` and `NO_PROXY` work as for HTTP proxies. `socks5://` is refused
with a message naming `socks5h://`: local DNS awaits a resolver port.
SOCKS reply codes become `Proxy(status=code)` in phase Dial, authentication
refusals `Proxy(status=407)`, malformed replies `Protocol`, and handshake
EOF `Connect`. Transport failures retain their kind and acquire phase Dial.
No proxy credential is sent to the origin. SOCKS credentials use cleartext
on the connection to the proxy.

## What it guarantees

- **Validation first.** An invalid URL, method, header or framing (including
  values with leading/trailing SP or HTAB; trim before setting), and
  `SendOptions` that `validate` refuses, fail with `Invalid` (or
  `Timeout(ms)` for a nonpositive deadline) in phase Pool before any dial.
- **Raw bytes.** The engine adds a `Host` field and the framing fields and
  nothing else: no `Accept-Encoding`, no decoding, no redirects, no retries.
- **Bounded input.** Heads, chunk-size lines and trailers are read within
  `ClientConfig.head_limits`. With `Exchange(max_bytes)` at most `max_bytes`
  body bytes (and `ClientConfig.max_body_bytes`) are read from the wire; a
  streamed body is bounded by the configured ceiling. The read that would
  cross the bound raises `TooLarge(limit)` in phase Body and discards the
  connection.
- **Deadlines.** `SendOptions.timeout_ms` covers the head and, with
  `Exchange`, the whole body; with `Stream(idle_ms)`, each body read waits at
  most `idle_ms`. The `ClientConfig` limits bound each phase on top. A
  `Timeout(ms)` names the limit that ran out and the phase it ran out in.
- **Uploads.** A stream body is taken and its first piece read before
  anything is written, so a stream that fails or lies about being empty
  sends nothing; it is closed on every exit. A response that arrives during
  an upload ends the upload, and that connection is not reused. A request
  with `Expect: 100-continue` and a body sends its head alone, and its body
  after the server's `100 Continue`, or after one second without an answer
  (never past the attempt deadline); a final response that comes first is
  the answer, and the body is not sent.
- **Reuse.** A connection is parked only after a complete, keep-alive
  exchange with no unread bytes, and is handed only to a request with the
  same origin and User-Agent. A connection parked for 100 ms or more is
  checked first, waiting at most 2 ms on the Timer: if the server closed it
  or sent anything on it, it is closed and the request goes out on another,
  whatever its method. If the timer expires, the check also consults
  `Conn::has_read_result()` after the read unwinds. This catches a close or
  unsolicited bytes the adapter recorded before cancellation arrived.
  If a reused connection refuses the first write with `Closed`, it sent
  nothing. The client then sends the request on a fresh connection. This
  can happen when a TLS peer shuts down after the check. A request on
  a reused connection that still fails before any response byte arrived is
  resent once on a fresh connection, if its body is replayable and it is
  idempotent (`@mttp_core.is_idempotent`); such a response carries the
  `stale_resend` attribute.
- **Proxies.** `ClientConfig.proxy` names an HTTP(S) or SOCKS5h proxy per scheme and a
  `NO_PROXY` list, as data: `ProxyConfig::from_env(lookup)` reads the usual
  environment variables once, through a lookup the caller passes, and the
  client never reads the environment itself. With HTTP proxies, `http://` requests are
  forwarded with an absolute target; `https://` requests go through a
  `CONNECT` tunnel with TLS end to end. SOCKS5h tunnels both schemes with
  proxy DNS, then starts TLS for HTTPS. A request's own
  `Proxy-Authorization` is never sent; a proxy's credentials (from its
  URL) go to that proxy only. Connections through different proxies, or
  none, are pooled apart.
- **Phase events.** A request whose `@mttp_core.on_phase` attribute is set
  (a `Client` with `events` sets it) hears `Dialed(addr)` when a connection
  opens (`addr` is `host:port`, the proxy's with a proxy), `TlsDone` when the
  TLS session the request is written in is up, `Pooled(reused)` when the
  request has its connection (`reused=true`: from the pool, with no
  `Dialed` or `TlsDone`), `Written` when the whole request was written and
  `FirstByte` when the response began, in that order, once each, and none
  after the send returned. A stale connection's replacement does not repeat
  them, and a response that begins before the upload ends leaves `Written`
  out.
- **Ownership.** A response body owns its connection and slot until it is
  read to its end or closed. Cancelling a send or a read closes what it
  owns and propagates unchanged.
