# gaato/mttp_ng

HTTP/2 and HTTP/3, client and server, for
[gaato/mttp](https://mooncakes.io/docs/gaato/mttp), on the native target.
The protocols come from the system's nghttp2, nghttp3 and ngtcp2, used
without I/O. The sockets, the timers and TLS (OpenSSL) are driven from
MoonBit on the same runtime as gaato/mttp's HTTP/1.1 engine, so deadlines,
body bounds and phase-tagged errors behave as they do there.

mttp's Client keeps every policy (retries under a budget, deadlines,
redirects, cookies); a backend only moves bytes.

## Install

```sh
moon add gaato/mttp
moon add gaato/mttp_ng
```

For the examples below, import `"gaato/mttp"` and `"gaato/mttp_ng"` in
`moon.pkg`. Both examples use the native target.

Install Node and pkg-config. When your program builds, Node runs
`build.js` to find the libraries with pkg-config and pass their flags to
the linker. The packages you import determine which libraries you need.

| What you import | Needs |
| --- | --- |
| `h2client` or `h2server` | nghttp2 1.59 or later and OpenSSL 3.0 or later |
| `h3`, `h3client` or `h3server` | ngtcp2 1.12 or later with its OpenSSL crypto library, nghttp3 and OpenSSL 3.5 or later |
| Root package (`backend()` or `serve()`) | Both sets of libraries, even when HTTP/3 is disabled |

To build with HTTP/2 alone, import `gaato/mttp_ng/h2client` or
`gaato/mttp_ng/h2server` directly.

- openSUSE Tumbleweed: `libnghttp2-devel libopenssl-3-devel nghttp3-devel ngtcp2-devel libngtcp2_crypto_ossl-devel`
- Debian 13: `libnghttp2-dev libssl-dev`, and for HTTP/3 from
  trixie-backports `libngtcp2-dev libngtcp2-crypto-ossl-dev libnghttp3-dev`
  (trixie's own ngtcp2 has no OpenSSL crypto library)

It is tested on Linux with nghttp2 1.71.0, nghttp3 1.19.0, ngtcp2 1.26.0
and OpenSSL 3.5.3, and on Debian 13 with its and trixie-backports'
versions. Its HTTP/2 server passes h2spec 2.6.0 but for the cases
`interop_ng/h2spec_known.tsv` in the repository lists, which are nghttp2's
own handling of frames it no longer tracks or does not validate. It is
also tested on macOS with Homebrew's libraries, and its HTTP/2 packages
alone on Ubuntu 24.04 with nghttp2 1.59 and OpenSSL 3.0. Windows, wasm and
js are not supported.

## A client

Give `backend()` to the Client:

```mbt check
///|
pub async fn show_status() -> Unit {
  let api = @mttp.client(
    base_url="https://api.example.com",
    backend=@mttp_ng.backend(http3=true),
  )
  defer api.close()
  let reply = api.send(@mttp.get("/status"))
  println(reply.status)
}
```

`backend()` is `@mttp.backend()` with HTTP/2 and, when asked, HTTP/3:
responses arrive decoded (gzip, deflate, br, zstd), and an
`Accept-Encoding` is offered unless the request names its own.

- `https` origins are offered `h2` and `http/1.1` by ALPN. A server that
  chooses HTTP/2 gets one connection carrying every request to it at once;
  one that chooses HTTP/1.1, or nothing, gets HTTP/1.1 on that same
  connection through gaato/mttp_core's HTTP/1 client, and keeps it for ten
  minutes.
- `http` URLs get HTTP/1.1. `@h2client.H2Backend::new(h2c=true)` speaks
  cleartext HTTP/2 with prior knowledge to servers known to take it.
- `http3=true` tries HTTP/3 (QUIC) first for `https` origins. An origin
  whose QUIC handshake does not finish within a second goes over TCP, and
  is not tried over QUIC again for five minutes; the time QUIC took comes
  off the request's deadline.
- `trust`: `System`, `PemFile(path)` (the roots in that file only) or
  `Insecure`.
- `config` is gaato/mttp_core's `@h1client.ClientConfig`: its phase limits,
  body ceiling, head bound and idle time apply to every protocol; its
  proxy and connection caps to the requests that go over HTTP/1.1. With no
  `config`, the `http_proxy`, `https_proxy`, `all_proxy` and `no_proxy`
  variables are read once, as `@mttp.backend()` reads them.
- `max_connection_age_ms` closes connections at that age once their last
  request ends; zero or less prevents reuse.

## A server

```mbt check
///|
pub async fn serve_ok(cert : String, key : String) -> Unit {
  @mttp_ng.serve(
    _ => @mttp.Response::new(200, body=Bytes(b"ok")),
    addr="0.0.0.0:8443",
    cert~,
    key~,
    h3=true,
  )
}
```

`serve()` is `@server.serve` with HTTP/2 and HTTP/3. It uses the same
handler type, listener, admission bound and graceful stop, through
`@server.serve_conns`.

- With `cert` and `key` (PEM: the certificate chain, leaf first, and its
  private key), connections are TLS, and ALPN chooses HTTP/2 or HTTP/1.1.
- With `h3` too, HTTP/3 listens on the same port over UDP. Every TCP
  response then carries `Alt-Svc: h3=":port"; ma=86400` unless the handler
  set one, so that clients find it.
- Without a certificate, connections are cleartext HTTP/1.1, and with
  `h2c` also cleartext HTTP/2 from clients that start with its preface.
  The HTTP/1.1 `Upgrade: h2c` is not offered.
- `limits` (`@h1server.ServerLimits`) applies to every protocol: a
  declared body over `max_body_bytes` is answered 413 before the handler
  runs, a handler over `handler_timeout_ms` 504, and `max_header_bytes`
  bounds every header block. `h2_limits` and `h3_settings` give the
  streams and windows of HTTP/2 and HTTP/3.
- A request carries `@mttp.protocol` (`http/1.1`, `h2` or `h3`),
  `@mttp.connection_scheme` and `@mttp.remote_addr`.

Cancelling `serve()` stops it. Connections of every protocol get
`limits.drain_ms` to finish what is in flight, and HTTP/2 and HTTP/3
clients are told to go away first (GOAWAY). A TLS connection ends with
close_notify, except after a body delimited by the close (an HTTP/1.0
client's) that the stop cut short, so that the client can tell.

The HTTP/3 server finds a datagram's connection by its connection ID, so a
client may change its address (or its NAT rebind it) and keep the
connection. Once a quarter of `limits.max_connections` are connections
whose handshake has not completed, a new client is first sent a Retry and
gets a connection only by answering it from its address, so Initials from
forged addresses cannot fill the server. A closed connection's IDs are kept
for three probe timeouts, in which a lost CONNECTION_CLOSE is sent again,
and a packet for a connection the server no longer has gets a Stateless
Reset, so the client learns at once that it is gone.

0-RTT is off unless asked for. `serve(early_data=true)` (with `h3`) gives
each HTTP/3 client a session ticket, and a client that resumes with it may
send requests before the handshake completes. Such a request can be a
replay, so only a safe method (GET, HEAD, OPTIONS, TRACE) reaches the
handler, marked `@h3server.early_data`; any other is answered 425 Too
Early. `backend(http3=true, early_data=true)` sends only safe requests with
a body in memory in 0-RTT, and sends a request again after the handshake
when the server rejects its early data or answers 425. Early data is
HTTP/3's only; HTTP/2 over TLS sends none.

## What it does not do

- No server push and no WebSockets over HTTP/2 or HTTP/3: a
  request with `Upgrade` goes over HTTP/1.1.
- HTTP/3 is not sent through proxies, which would take CONNECT-UDP
  (RFC 9298), and `http` URLs go to a proxy over HTTP/1.1. An `https`
  origin behind a proxy gets HTTP/2 through the proxy's tunnel.
- The HTTP/3 server has no limit of connections per client address, as
  gaato/mttp's TCP listener has none; `max_connections` bounds them all.

## Known HTTP/3 limitations

HTTP/3 is opt-in. Use `backend()` and `serve()` with their default
protocol settings to keep traffic on HTTP/2 and HTTP/1.1.

- In HTTP/3 loopback tests, Debian 13's curl 8.14.1 sometimes completed
  the QUIC handshake but stalled before the server saw request headers.
  The same test passed with curl 8.23.0 from trixie-backports.
- In one test under AddressSanitizer, the response to a 500,000-byte
  HTTP/3 PUT lacked the test server's `x-received` header. Focused reruns
  passed. The cause is unknown.

## License

Apache-2.0. See [LICENSE](https://github.com/gaato/mttp/blob/main/mttp_ng/LICENSE).
