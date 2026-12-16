# mttp design

**Status: rebuilt on 2026-11-08.** The design accepted on 2026-10-24 was implemented on branch `ccr-eae554e2-r0xapl-u1` (PR #2, head `1ea1b3b`). The 2026-11-08 decisions in §0.1 split its lower half into a stable, separately versioned `gaato/http` 0.6, rename the I/O module to `gaato/http-async`, and move the runtime to `moonbitlang/core/async` now. Where an older passage disagrees with §0.1, §0.1 wins. On 2026-11-11 the family took its final form (§0.0): gaato/http folded into gaato/mttp, gaato/http-async became gaato/mttp_async with the app's entry, and §0.0 wins over everything below it. On 2026-11-12 the names moved (§0.0, "Names"): the core is gaato/mttp_core and the app module gaato/mttp.

PR #2 is the **reference branch**: its code, tests and measurements are the source for the rebuild, component by component (§7.2), but it is not merged. Its status notes (`design/implementation-status.md`, `design/validation.md`) describe that branch and are not carried over. The contracts of its two follow-up documents (portable engines; typed responses) are folded into this document: §5.11 (layers), §4.4 and §4.7 (Result-based responses), CONTRACT.md (ports and attempts).

Items still marked **[needs-prototype]** are settled during implementation; remaining **[proposed]** items are the defaults. Public signatures are generated in each package's `.mbti` file once the package lands; the sketches here are the intent.

> **Note on paths and history.** §10 records facts verified in October 2026 with prototypes built in a temporary session directory (`wf2/*`, `wf3/rev`, `v4/*`), on moonc 0.10.16 and 0.10.17, before core/async shipped. Those prototypes are kept as sources on branch `ccr-eae554e2-r0xapl-seeds` (and `wf3/rev` as `design/prototype/` on `ccr-eae554e2-r0xapl-prototype`, commit 105d062). Package names in §10 (`mttp-net`, `@model`, `@clock`) are the names of the time; §4 gives the current ones.

| Prototype | Path (under the October session's scratchpad) | Result |
|---|---|---|
| Revised design, end to end (model, clock, client, schema, endpoint, endpoint/testkit, router, apispec, openapi, testing, an app with a definition package and e2e tests) | `wf3/rev` | 31/31 on wasm-gc, js, native and wasm with moonc 0.10.16 and 0.10.17 |
| Integration prototype of the first architecture | `wf2/integration` | 27/27 on 4 targets |
| v0.1-sized client | `wf2/scope/v01` | 4/4 |
| Resolver experiments (isolated MOON_HOME, fake registry) | `wf2/resolver` | §10 |
| Runtime adapters (moonbitlang/async 0.22.5 and core-main async) | `wf2/runtime` | §10 |
| Completeness probes (schema, outputs, regex, security) | `wf2/completeness` | 4 targets × 2 toolchains |
| Consumer ports (discord REST, GitHub, OpenAI SSE, URL join, bridge) | `wf2/consumer-migration` | 4 targets × 2 toolchains |
| Final-review probes | `v4/ne`, `v4/rev` | F52–F54 |

The 2026-12-16 pin is MoonBit 1.0.0-rc2+ca74ebe6d (moon and moonrun `454d7df`).
The server uses `local_addr()` and reads the peer from `remote_addr()` on the connection
returned by `accept()`. The 0.10.22 canary runs the previous socket implementation
(`1c0f1c41`). The RC and nightly channels check current sources.

The 0.10.22 upgrade was checked against the bundled core interfaces versus
0.10.21+06da1ed44:

- Adopt `read_into(MutArrayView[Byte])`: every core/async reader (`File`,
  `FileView`, sockets, TLS, pipes, process and stdio streams) dropped
  `read_into(FixedArray, offset?, max_len?)`, so the socket adapter and the
  positioned file read pass `buffer.mut_view(end=...)`. gaato/mttp 0.5.1 and
  earlier no longer build for native or wasm (js still builds).
- `async fn main` no longer needs `moonbitlang/core/async` imported; the
  import becomes `unused_package` under `--deny-warn`, so the serve example
  and the cache-tests proxy drop it and its experimental opt-in.
- Not used by mttp: core/async/gzip is removed (compress/gzip gains
  `StreamDecoder` and `StreamEncoder`), core/async/http and websocket take a
  `Proxy` instead of a `ClientConnection`, `Iter::new` becomes the deprecated
  alias of `Iter::Iter`, and `Utf8Reader::read_line`/`read_lines` and
  `fs.read_lines` are new.

The 0.10.21 upgrade (2026-11-17) was checked against the bundled core sources and interfaces versus
0.10.20+65efd5b93. The bundled core changelog has no 0.10.21 section (it is
unchanged from 0.10.20); the docs record [core/async example migration](https://github.com/moonbitlang/moonbit-docs/commit/919d3bdb98)
and [trait diagnostics](https://github.com/moonbitlang/moonbit-docs/commit/a54598676e) rather than a
versioned release note. Source differences determine the adoption below:

- Adopt `Buffer(capacity=...)`, `AbortController()`, `mkdir(allow_existing=...)`
  and recursive `fs.remove`: their predecessors warn or no longer compile.
- Adopt the IO traits' `name` and `flush_partial_data`, typed ReaderError and
  WriterError wrapping, `File::at(...).read_into(max_len=...)`, and TLS's
  default `require_shutdown=true`. The former canary overlay is now ordinary
  source, so missing close_notify is tested as IncompleteClose on the pin too.
- Adopt Addr's UInt16 ports and readable fields; remove the old port-type
  bridge and textual address conversion. Keep the adapter's recorded lower
  failure because TLS retains an IO failure and rethrows it on later operations.
- Regenerate JSON interfaces with core's `DecodeContext` name. Keep `JsonPath`
  in source: core explicitly retains it as a nondeprecated alias for decoders.
  Context nodes may now be reused by collection decoders; mttp's codecs use
  them only during decoding and propagate failures immediately, without
  retaining contexts in decoded values.
- Keep mttp's bounded HTTP codec, TLS test server and entropy source. Core's
  HTTP/socket/TLS changes do not supply our HTTP bounds or ALPN, additive roots,
  mTLS, Unix sockets or write-half shutdown; TLS server and crypto helpers
  were removed from its public surface. New IO memory pipes and lexbuf scanners
  are unused and do not replace the bounded Driver/Conn abstractions.
- Compiler/formatter changes are adopted by regenerating interfaces, formatting
  and schemagen goldens. Example overviews have no MoonBit test blocks, so they
  are ordinary Markdown, avoiding main-package blackbox warnings. Canary
  formatting/interface notes remain for future nightly differences.
- Adopt the script diagnostics too: use `radix=` for integer parsing and
  nocancel recursive removal with `allow_missing=true` in fixture defers.
  An async existence check in a defer could itself be cancelled before cleanup.

---

## 0. Decisions

### 0.0 Final form (2026-11-11)

Decided by the owner on 2026-11-11 after a review from first principles; the module names were changed on 2026-11-12 ("Names" below). Where §0.1, §0.2 or a later section disagrees, this section wins. Sections 1–6 already use the names below; §7–§10 are kept as records of the rebuild and keep the names of their time.

**Criteria.** Every structural choice follows from these; a change is reopened only when one of them is found broken or a new fact appears.

1. **Who chooses it**: MoonBit users who outgrow `moonbitlang/core/async/http`: API clients and SDKs, long-running services, typed APIs with OpenAPI. Simple GETs are left to the standard library. What the family offers on top: policy (retries under a budget, deadlines, rate limits, redirects, cookies), typed errors, typed endpoints with OpenAPI, and an I/O-free core tested identically on four targets. Bounded parsing is not a selling point once core fixes its #4612 P0-2 findings.
2. **Quality is the entry ticket**: bounded defaults, deterministic tests and the gates stay.
3. **One module per job** for an app, whose first example fits in about ten lines compiled in CI; no experimental opt-in on a recommended path. One accepted exception: an app with typed endpoints lists gaato/mttp_core as well, because its endpoint definitions belong in an I/O-free package that the server, the client and the tests share, and that package depends on gaato/mttp_core anyway.
4. **Libraries carry no I/O**: an SDK depends on no I/O module, builds on wasm-gc, and does not re-release when the runtime or a codec changes.
5. **Module boundaries only by principle 8.** A module boundary needs a reason that lasts: a dependency that not every user needs, on another module (the codecs, moonbitlang/x, a parser) or on a system library (libcurl), and the one entry an app starts from (principle 3). In this family that line falls on I/O: everything without I/O is gaato/mttp_core, which every library and app shares and uses broadly, and each way of doing I/O is a module of its own or inside gaato/mttp. The runtime's experimental status is no such reason, and the registry's moonbitlang/async no longer one (2026-11-22, "Module boundaries re-examined"). Package boundaries follow dependencies.
6. **Names**: every module carries the brand `mttp`; each description names the job; the first line of each README routes the reader.
7. **Experimental only for a concrete reason** (a planned break, a compiler-internal dependency).
8. **Nothing left open without a reason**: an improvement is done or declined with its reason; only items waiting on an outside fact stay open, and say what they wait for.

**Modules.**

| Module | Holds | Who adds it |
|---|---|---|
| `gaato/mttp_core` 0.1 (gaato/mttp ≤ 0.2) | Everything without I/O: the vocabulary (root package, `@mttp_core`), `rt`, `attempt`, `h1`, `h1client`, `h1server`, `driver`, `sim` (formerly gaato/http), the client and its policy, `sse`, `multipart`, `cookie`, `jsonkit`, `schema`, `testing`, and the endpoint layer (`endpoint`, `endpoint/testkit`, `router`, `apispec`, `openapi`) | Libraries (SDKs), and code that shares endpoint definitions on wasm-gc |
| `gaato/mttp` 0.3 (gaato/mttp_async 0.1) | I/O on moonbitlang/core/async (formerly gaato/http-async: `backend`, `runtime`, `codings`, `conn`, `server`, `fetch`, `hosts`, `trust`) and the app's entry in its root: `run`, `client()` and re-exports | Apps; the only module in their moon.mod unless they use typed endpoints |
| `gaato/mttp_digest` 0.3 | Digest authentication (moonbitlang/x for crypto) | Apps that need Digest |

- **Names** (2026-11-12). The app module is `gaato/mttp` and the core `gaato/mttp_core`; until then they were `gaato/mttp_async` 0.1 and `gaato/mttp` 0.2. Reasons: `_async` read as an asynchronous variant of the core, though the core's Client is async too and the difference is I/O; most people who run `moon add` on an HTTP module are writing an app, while the core's direct users are a few library authors (the SDKs, mttp_digest) and wasm-gc programs; and since the runtime can be shared, other backends (such as gaato/mttp_moonfetch) plug into the app module's `client(backend=...)`, so "the module with the default network path" is the natural owner of the brand. It was done before any module outside the family depended on either name. The app module continues at 0.3.0 because the registry holds gaato/mttp 0.1 and 0.2 (the core); those and every gaato/mttp_async version are deprecated with a pointer to the new name. The core's root is read as `@mttp_core` (its default alias) and the app's as `@mttp`, so code says which module a name comes from. The app root re-exports what an app without typed endpoints needs (the messages, `Url`, `Handler`, request attributes and their keys, streamed bodies, `Backend`, the client API), so such an app lists gaato/mttp alone; typed endpoints stay in the core because their definitions are shared with wasm-gc code (criterion 3's exception).
- gaato/http and gaato/http-async are deprecated with a pointer to these; gaato/requesto's and gaato/req's deprecation reasons point to gaato/mttp (`moon deprecate --reason` rewrites them).
- **No neutral HTTP layer of our own.** A runtime-independent HTTP vocabulary belongs in the standard library (Go's net/http, the Web platform's Request/Response); today core's HTTP types live inside `core/async/http`. It is proposed upstream in a new issue referencing #4613 and #4686; if core adopts one, gaato/mttp_core moves onto it.
- **sttp mapping**: sttp-model → gaato/mttp_core's root, sse, multipart, cookie; client4 core → `mttp_core/client`; client4 backends → gaato/mttp (core/async) or any other module implementing `Backend` or the `rt` ports; tapir core, server and stub → `endpoint`, `router`, `endpoint/testkit`; sttp-apispec and openapi-docs → `apispec`, `openapi`. Differences: three modules, not a dozen (MoonBit compiles only imported packages, and every 0.x module adds version coordination); the core has no default backend (ours needs a runtime and codecs, the JVM's HttpClient needs nothing); one client, so the client interpreter stays in `endpoint`; no sttp-shared (direct-style async); an HTTP/1.1 engine of our own (no neutral one exists in MoonBit).
- **The entry** (`gaato/mttp` root): `run(async fn)` starts core/async's loop without the app importing core/async. `client()` builds a Client over AsyncBackend with `RetryPolicy::conservative()` under a `RetryBudget` (retries on by default, as API SDKs and ky do; the budget keeps retries within 20 % of recent requests plus 10 per second), a 30 s attempt and 120 s call deadline, redirects (10 hops) and decompression; `backend=`, `clock=` and `timer=` swap the I/O for a stub and a virtual clock in tests while keeping these defaults. `backend()` is the I/O alone (AsyncBackend with decompression). The root re-exports the vocabulary and the client API an app uses; serving goes through `gaato/mttp/server` and a Router's handler.
- **Redirects and cookies are Client policies** (2026-11-12), like retries, deadlines and rate limits: `Client::new` takes `redirect~ : RedirectConfig` and `cookies? : CookieJar` and wraps its backend as `FollowRedirects(Cookies(backend, jar))`, so they work over any backend, a test stub included, and an SDK that receives `@mttp.backend()` follows redirects through its own Client. The hops of one attempt keep sharing one admission and the attempt deadline; retries stay outside the chain. `RedirectConfig::none()` (any `max_redirects` ≤ 0) means the Client adds no redirect layer at all, rather than a layer limited to zero hops, so that a hand-built stack that already contains `FollowRedirects` keeps its own `redirect_history` and `final_url` and receives the per-request `redirect_limit`; a zero-hop outer layer would overwrite both attributes and could follow what the inner one was told not to. `FollowRedirects` and `Cookies` stay public for such stacks.
- **Graduated**: endpoint, endpoint/testkit, router, apispec, openapi, h1client and h1server are no longer experimental. `driver` stays experimental: it relies on the compiler's `%async` intrinsics. apispec types OpenAPI 3.2's fields now, unset in 3.1 documents, because a struct cannot be `#non_exhaustive`.
- **Declined, with reasons** (§12 keeps only what waits on outside facts):
  - SDKs emitting Endpoint values: OpenAPI documents of third-party APIs come from their providers and the SDKs are generated from them; `BackendStub` already fakes them in tests; the SDKs' public API would be tied to the endpoint layer's.
  - AsyncAPI: there is nothing to describe (no WebSockets; SSE is described with `itemSchema`).
  - An endpoint core without the client (as tapir-core is without sttp's client): the client interpreter uses the endpoint's private internals, so separating it would freeze them as a public API and turn `ep.request(...)` into a function; it saves only one package's compile for server-only users, and the family has one client while tapir has several.
  - Reporting core/async/http's head bound and CL+TE handling: core's own review tracks both as P0-2 with reproductions.
  - Re-exporting core/async's concurrency API (tasks, task groups) from gaato/mttp so that apps need no opt-in for it: that would name runtime types in gaato/mttp's public API (principle 9). The README shows `run` in plain tests and says where concurrency comes from.
- **Trial before the first release** (2026-11-11): a short-link service built on these modules found that `@schema.pattern` raised (now it records a definition problem instead, so endpoints can be top-level values), that error types lacked `Show`, that typed SSE dropped event ids and names and could not stop early, and that endless streams held up shutdown; all were fixed before 0.2.0, together with the full RFC 9110 reason-phrase table and the documentation gaps it found. A second and third round served the same definitions from Deno and from a Rabbita admin page: `Router::must` lets a router be a top-level value, the process-host shims gained `shutdown()` so SSE ends at shutdown there too, aborts after a completed response are ignored, and the README of gaato/mttp_core says how to use it on another runtime (a framework on the registry `moonbitlang/async` was then thought unable to share a program with core/async; since its 0.22.6 it runs on core/async's runtime, verified on 2026-11-12 with gaato/mttp's server and client and a gaato/mttp_core Client over moonbitstack/moonfetch in one native program. Adapters for such libraries live in their own repositories, because this repository does not depend on `moonbitlang/async`). A fourth round served Discord interactions on workerd: the Workers entry the hosts README showed did not start, because evaluating a compiled MoonBit module draws its hash seed from `crypto.getRandomValues` and Workers refuses that in global scope (moonbitlang/core#2901, open). The Workers shim now imports the app inside the first request, `scripts/gates.sh full` runs a Workers app on workerd, and `@fetch.env_string` reads a string binding without hand-written FFI. A minimal js bundle measured about 650 KB raw (90 KB gzipped) for the client, mostly the client itself, core's number formatting and JSON parsing; with no size target and no obvious waste, nothing was changed.
- **HTTP/2 and HTTP/3 in mind** (2026-11-15). HTTP/2 and HTTP/3 can reach mttp's Client through a backend (an unpublished experiment, gaato/mttp_moonfetch, did), so the layers above the engines no longer assume HTTP/1.1, while an engine of our own still waits (below). Reasons: such a backend had to report a refused stream as phase Pool, which promises that no byte was written, to keep it retryable; and the Router told the server to close by writing `Connection: close`, a header HTTP/2 and HTTP/3 forbid. So `Kind::Refused` says that the peer did not process a request (REFUSED_STREAM, a stream above GOAWAY, H3_REQUEST_REJECTED) in the phase reached, and `is_unsent` counts it; the `abandon_request_body` response attribute says that the server will not read the rest of the request body, which h1server carries out by closing and an HTTP/2 server would by resetting the stream; `Response::closes_connection` is deprecated, since only h1server reads the Connection header; the `protocol` attribute records the ALPN identifier of the protocol that carried a message; and the Backend contract allows early data (0-RTT) only for requests that may be replayed (rules 10 and 11). Not done, with reasons: a connection-scoped task port in `rt` for multiplexing (its shape depends on an engine that does not exist, and only this repository implements `rt`, so changing it later is cheap); ALPN in `Dialer` (core/tls has none); response trailers (nobody asks; adding a field to `pub(all)` Response is a 0.x minor change when someone does); Alt-Svc (a backend's concern); WebSockets over HTTP/2 (RFC 8441), deferred with WebSockets.
- **Waiting on outside facts**: OpenAPI 3.2 as the default output (openapi-generator cannot read 3.2 yet, F71). An HTTP/2 engine of our own no longer waits for core/tls's ALPN: gaato/mttp_ng binds OpenSSL itself (2026-11-23, below). WebSockets no longer wait: §4.13 (2026-11-15). A Backend over moonbitstack/moonfetch (gaato/mttp_moonfetch, needing `moonbitlang/async@0.22.6` or later so both runtimes are one) was built on 2026-11-12 against gaato/mttp 0.2 and kept unmerged on the `moonfetch` branch: six Codex reviews each found new holes in moonfetch 0.1.8, and the adapter grew from 217 to 650 lines, mostly workarounds that a fixed moonfetch would remove. It has not followed the renames or 0.10.21. It was re-evaluated on 2026-11-22 and not revived; HTTP/2 and HTTP/3 come through gaato/mttp_curl instead (the two entries below).
- **HTTP/2 and HTTP/3 over libcurl, a prototype** (2026-11-22). The moonfetch Backend was re-evaluated first, against moonfetch 0.2.1: it builds with the renames only and passes its 40 tests on native and wasm, and moonfetch now reads a whole HTTP/3 body, but every connection-management gap that shelved it is still in moonfetch's source (the stream table is never pruned, one failed exchange closes the shared connection, no wait at SETTINGS_MAX_CONCURRENT_STREAMS, a self-raised REFUSED_STREAM, no idle age for HTTP/1.1 connections, a socket leaked when proxy setup fails, HTTP/1.1 uploads collected in memory), so none of its workarounds could go. libcurl is the route instead, as gaato/mttp_curl: a user-selected `CurlBackend` in this repository (it sits on gaato/mttp_core and gaato/mttp and breaks with them, the reason mttp_moonfetch moved in), native only, in a `curl` gate of its own (the `gate` column of scripts/modules.tsv; only the CI job that installs libcurl links it, and that job is outside `gates.needs` while this is a prototype). gaato/mttp's default backend stays the HTTP/1.1 engine. Answers, all from tests against a local node:http2 server (h2c with prior knowledge, and TLS with ALPN) and the opt-in `curl-live` gate: (1) a C thread drives the CURLM and signals each transfer's eventfd, and MoonBit waits on a dup of it in a core/async `RawFd`; cancelled sends, deadlines and closing the backend with exchanges in flight work, since MoonBit hands a transfer back exactly once and the thread frees it. (2) libcurl itself resends a request on a new connection when its stream is refused or above a GOAWAY, up to five times, so mttp sees such a refusal only when all five were refused, as CURLE_RECV_ERROR with the text "tried 5 times before giving up"; the backend reports that as `Refused` (the only error text it reads), and mttp's retry budget does not count libcurl's attempts. (3) Redirects, content decoding, cookies, curl's reading of the proxy variables and its `Expect: 100-continue` and `Accept: */*` are all off; a Client over the backend gets decoding from `@codings.Decompress`, as the network backend has it built in. (4) The prereq callback separates unsent failures (phase Dial, so `is_unsent`) from sent ones, and the moment the whole request was sent (CURLINFO_POSTTRANSFER_TIME_T, watched from the progress callback) separates Write from Head. (5) The head bound is the header callback's (TooLarge in Head), the body bound the backend's (TooLarge in Body), and a 64 KiB buffer pauses libcurl when full; 5 MB streams through it. Also: every request to an https origin shares one HTTP/2 connection (libcurl's PIPEWAIT, set over TLS only: libcurl 8.14 leaves a cleartext connection abandoned mid-stream undecided about multiplexing, and a waiting request then never starts, which the CI image's libcurl showed and 8.23 does not); a server limit of one concurrent stream still completes four requests; HTTP/3 reads a whole uncompressed page; `gaato/mttp_core/sim`'s `check_backend_contract` passes. Size: about 640 lines of C and 690 of MoonBit with their comments (the tests are about 880 more); the workarounds of libcurl in them are the error-text match and PIPEWAIT's limit to TLS. Not done, with reasons: phase events (libcurl's points would need care to keep rule 13's order); proxies (off rather than half-mapped from `ProxyConfig`); upgrades and 101 (refused before I/O: libcurl cannot hand a connection over); an early final response during a streamed upload still lets the upload finish; macOS (eventfd is Linux's; a pipe with F_SETNOSIGPIPE is the plan). It needs libcurl 8.10 or later (CURLINFO_POSTTRANSFER_TIME_T), which Debian 13 (8.14.1, built with HTTP/3, the CI image's) and the openSUSE it was written on (8.23.0) have and Ubuntu 24.04 (8.5) does not. Recommendation: go; the decision is open. Next, on go: a `network()`-style constructor with Decompress, a README, the CI job among `gates.needs`, a canary job for `curl-live`, and the items above as users ask.
- **gaato/mttp_curl: go** (2026-11-22). The maintainer decided go, and that the gaps the prototype left go in before 0.1.0, on the same pull request (#54). Done since the prototype: proxies, as `proxy? : @h1client.ProxyConfig` defaulting to the environment as `@mttp.backend()` does, with a refused tunnel as `Proxy(status)` in Dial (libcurl's `CURLINFO_HTTP_CONNECTCODE`; `CURLOPT_SUPPRESS_CONNECT_HEADERS`, since otherwise the proxy's "200 Connection Established" reaches the header callback as if it were the response); phase events in rule 13's order (`Dialed`, `TlsDone` and `Pooled` at the prereq callback, telling a new connection from a reused one by `CURLINFO_NUM_CONNECTS`, then `Written`, then `FirstByte` at the first status line; a `Written` after an early `FirstByte` is left out); an early final response during a streamed upload stops reading the caller's stream and keeps libcurl's upload paused, and libcurl then finishes the response over HTTP/2 and HTTP/1.1 alike and does not reuse that connection, so no workaround was needed; `@mttp_curl.backend()`, a CurlBackend under `@codings.Decompress`, in the shape of `@mttp.backend()`. Older libcurl: the engine keeps its own list of added transfers instead of `curl_multi_get_handles` (8.4), and `CURLINFO_POSTTRANSFER_TIME_T` (8.10) is used when present, so the floor is 7.85 (`CURLOPT_PROTOCOLS_STR`); without it there is no `Written` event and a failure after the prereq callback says Write. Ubuntu 24.04's libcurl 8.5.0 passes the whole suite. Debian 12's 7.88.1 fails a second request on a reused cleartext HTTP/2 (h2c) connection, a path only the tests took (the public API speaks HTTP/1.1 to http URLs), so the tests of connection reuse run over TLS; and it does not resend a stream above a GOAWAY but fails it as Protocol, which the README states and the test accepts before 8.14. Other than Linux, a pipe replaces the eventfd; the thread keeps its own read end open, so its writes cannot raise SIGPIPE and F_SETNOSIGPIPE is not needed. Kept out, with reasons: upgrades and 101, refused before I/O, because libcurl can hand a connection over only through CONNECT_ONLY or its own WebSocket API, which cannot give rule 12's take-once connection with the bytes read past the head; trailers and 1xx; Windows. CI: the `curl` job and a `curl-macos` job (Apple's libcurl, the pinned moon installed by its installer) are among the needs of `gates`; canary adds `curl` on the latest and nightly images and `curl-live`. mttp_curl becomes a release module (`mttp_curl-v*`); its publish job installs libcurl.
- **gaato/mttp_curl: the review of #54, by cause** (2026-11-22). Codex found a use-after-free when an engine is closed, a GET with a body sent as PUT, an engine used after it was freed when a close came during the request body's first read, and `timeout_ms` not bounding the request body's reads. They were fixed by cause rather than one by one. (A) Lifetimes: the worker thread alone decided when C memory was freed while MoonBit held raw pointers across awaits. Engines and transfers are now reference counts (MoonBit's GC-managed box, each transfer, each queued command, the multi handle while a transfer is added, the thread until it ends), whoever lets go last frees, a box's finalizer closes an engine or releases a transfer dropped without that, and a closed engine refuses new transfers itself, which MoonBit reports as `Closed` in Pool. (B) Implicit defaults: the method followed from other libcurl options (UPLOAD meaning PUT, POSTFIELDS meaning POST); it is now always CURLOPT_CUSTOMREQUEST, a body is always an upload (an empty POST, PUT or PATCH an upload of length 0, so Content-Length: 0 and no form Content-Type), and a table test checks every method and body kind over HTTP/2 and HTTP/1.1 for the method, the body length and no field of libcurl's own. A HEAD request with a body is refused before I/O, since libcurl reads a HEAD response as bodiless only with NOBODY. (C) Invariants checked at one await: one deadline is taken when a send starts and every wait, the request body's reads included, goes through one helper that turns its end into a Timeout in the phase reached (Pool for the first read, so unsent). The sanitizer gate now covers mttp_curl, and its canary job installs libcurl. The third review found the rest of cause C, and a cause above it ("Module boundaries re-examined" below): an upload read that waited hid an early answer, a close and a failure, a deadline passed before a buffered body was read went unnoticed, and the body count was Int32. mttp_curl now runs on gaato/mttp_core's `attempt` (every read of a body passes its timer, which checks the deadline when a read starts, and a `BodyBudget` in Int64 with the declared length checked first) and uploads as h1client does, the uploader the monitor of `Coordination::supervise`, so the exchange waits only for the transfer and cancels the uploader when it ends. That rebuild found a libcurl bug on macOS's 8.7.1 and Debian 12's 7.88.1: when an error answer stops the upload while it is paused, req_set_upload_done clears KEEP_SEND but not KEEP_SEND_PAUSE (8.14 clears KEEP_SENDBITS), and a transfer with any send bit never completes, so the body never ended. Abandoning the upload now unpauses once, which clears the bit; and a body of undeclared length ends where it is, so that a success answer, after which libcurl keeps sending, also completes on those versions. The one error text the backend read ("Connection died, tried 5 times before giving up", read as Refused) turned out to mean more than a refused stream: libcurl's Curl_retry_request sends a request again, up to five times, both when an HTTP/2 or HTTP/3 stream was refused (REFUSED_STREAM, above a GOAWAY: not processed, the protocol says) and when a reused connection died before any answer (the server may have processed it), and only when no body has to be rewound (cr_in_rewind refuses a read callback without a seek callback, and a zero-length body never calls it, so an empty POST was resent). The text match is gone; giving up is Network. And the backend now counts libcurl's prereq calls, and the callback aborts the second attempt of a request that is not idempotent (is_idempotent: the method or replay_safe). A first try let it through when the first attempt's connection was known to be HTTP/2 or HTTP/3 (the version it answered in, by CURLINFO_CONN_ID), so that POSTs survive GOAWAY and a concurrent-stream limit; Codex reproduced a duplicate with it on libcurl 8.5.0: a reused HTTP/2 connection that died after processing a POST, with a GOAWAY that named its stream as processed, is the first case, not a refusal. The version says nothing about processing, and libcurl's public API does not say which case led to the resend; its "REFUSED_STREAM, retrying a fresh connect" debug line is not printed on a reused connection, so even the log would not tell. So every such resend is stopped, a refused stream included, and that is Network, not unsent; CONTRACT.md rule 2 now allows that safe side. A second review of the change found the other half: a reconnect libcurl makes for its resend fails before the second prereq, with a connect error, and that was Connect, unsent, though the first attempt had gone out. Any connect, TLS or proxy failure after the first prereq is now Network. The next review found two more of cause B, a PemFile that still trusted the build's default CA directory (CURLOPT_CAPATH stays beside CAINFO; Debian's libcurl has one, openSUSE's not) and an empty field value sent as libcurl's suppression form; auditing every translation into libcurl options then found two it had not, NO_PROXY read from the environment when CURLOPT_NOPROXY is unset and the path's dot segments resolved unless CURLOPT_PATH_AS_IS. All four are set explicitly now; the table test checks an empty field and the target as given, and the live gate checks that PemFile refuses a publicly trusted site.
- **Module boundaries re-examined** (2026-11-22). A Backend over libcurl kept missing what SendOptions promise (a deadline checked only while waiting, an upload read that hid an early answer, a body count in Int32), because the parts that keep those promises lived privately in h1client, and every Backend that hands the transport to something else (libcurl, a host's fetch, later WASI's HTTP, an OS client or moonfetch) had to write them again. That raised the question whether the module line itself was drawn for lasting reasons. The reasons written on 2026-11-11 do not all last. That core/async is experimental is a passing fact, and this family is 0.x too. That the registry's moonbitlang/async must stay out of libraries' dependencies (F31: a module import reaches every consumer's download set and version selection; F35: it could not share a process with the toolchain's runtime) has gone, since the runtime is core/async in the standard library and moonbitlang/async runs on its loop from 0.22.6. What lasts: a module boundary keeps a dependency that not every user needs out of the rest (the codecs gaato/mttp imports, moonbitlang/x for Digest, libcurl, the schema generator's parser), and an app starts from one module. Output size and wasm-gc are not module reasons, since only the packages a program imports are built and a package narrows its targets. sttp draws its line by outside dependency instead of I/O: sttp-model holds the slow-changing vocabulary and is versioned on its own, client's core holds the Backend abstraction and each platform's own client (Java's HttpClient, fetch, curl on Native), and backends that bring a library are separate modules; it writes no HTTP engine and lets each backend support timeouts and size limits as far as its library does, while mttp promises one Backend contract that the Client's retries and deadlines rely on. Three layouts were compared. L0, today's: everything without I/O in gaato/mttp_core. L1: also the I/O that needs only core/async (conn, runtime, server, fetch, files, trust, an undecoded backend) in gaato/mttp_core, gaato/mttp keeping the codecs and the entry; it would make every I/O change move the version libraries depend on, and a Backend that does not run on core/async (WASI's HTTP) would have no place on that line. L2: the vocabulary as gaato/mttp_model on its own version, as sttp-model is; it helps only users of the vocabulary alone, and the users today (the SDKs, discord.mbt, kbbi.mbt) use gaato/mttp_core widely, from the vocabulary to the engines, the endpoint layer and the test tools. Decided: L0 and the name gaato/mttp_core stay, on the reasons that last (principle 5 now says them). L1 is to be weighed when the I/O API is settled, L2 when a user of the vocabulary alone appears. The parts that keep SendOptions' promises are without I/O, so they move into gaato/mttp_core as `attempt`: `AttemptTimer` (h1client's PhaseTimer, which checks a phase's budget when it starts), `PhaseLimits`, `BodyBudget` (Int64 count compared with what is left, and a declared length refused before reading) and the timer and bound of a body under a BodyTiming. h1client runs on them with its tests unchanged; the JS fetch backend already checked its deadline on entry and counted in Int64, which a new test now pins, so it keeps its own timer.
- **A WASI 0.3 trial of gaato/mttp_core** (2026-11-22). Before gaato/mttp_core's release with `attempt`, a third kind of Backend, on neither core/async nor the Driver, tested whether the `rt` ports, `attempt` and the Backend contract hold outside the two runtimes they were written beside. It is a component: wit-bindgen 0.63.0's MoonBit generator and its own runtime, async-core; wasi:http@0.3.0 from wasmtime 51.0.0's p3 WIT; wasm-tools 1.263.0; moonc 0.10.22; run on wasmtime 51.0.0 against a local node server. Its code is on the branch `wasi-spike` (spikes/wasi), not in main. The ports (Clock on wasi:clocks' system clock and monotonic `wait-for`, Timer, Gate, Signal, Coordination) took 165 lines, nearly line for line from gaato/mttp's runtime, since async-core follows core/async's API (`with_task_group`, `return_immediately`, `protect_from_cancel`, `CondVar`, `Semaphore`); only `pause` is missing, and `check_cancellation` stands in. `check_coordination_contract` passes inside the component. The Timer and Gate cases of mttp/src/runtime/contract_test.mbt pass too, but had to be written again, since `sim` has no shared checker for them. `attempt` needed no change: a slow head under a 300 ms deadline is Timeout in Head (302 ms), a slow body is Timeout in Body under Exchange and under Stream's idle limit, a declared length over the bound is refused before reading, and a body read cancelled by `Timer::within` lets the host drop its connection. The host accepts `remaining()` as its connect and first-byte timeouts. `client.send` is one await for connect, write and head, so the phase of a host failure comes from `error-code` alone, and a deadline inside it is Head, not unsent: rule 2's safe side again. `check_backend_contract` passes, and the Client over the backend does a GET, a streamed POST and `max_body_bytes`. In `error-code`, DNS failures, the destination codes, `connection-refused` and `TLS-certificate-error` are Connect in Dial, so unsent. `TLS-protocol-error` and `TLS-alert-received` stay in the phase reached, since the WIT does not say they come only in the handshake. No code says a stream was refused, so nothing is Refused. Rule 3's first read before sending is kept by reading before `request.new`. Rules 5 and 10 cannot be told to the host: wasi:http has no replay-safe flag and does not say whether the host sends a request again, so a WASI backend's documentation would have to state its host's behaviour. There is no protocol (rule 11) and no phase event (rule 13), which both rules allow. One finding is outside the API: on wasm, `rt.default_random` calls moonbitlang/core/env's `rand`, which imports `wasi_snapshot_preview1::random_get`, so a component that links the Client fails to encode until that import is adapted. The spike's adapter answers ENOSYS, so the xorshift fallback runs. Client's `random?` already lets an app pass its own source, but the default links the import anyway. Result: gaato/mttp_core's public API needs no change for a Backend of this kind, so its release goes ahead. Later and additive: shared Timer and Gate checkers in `sim`; the p1 import, in core or in `default_random` on wasm; and whether to make a WASI backend at all.
- **HTTP/2 and HTTP/3 engines of our own: gaato/mttp_ng** (2026-11-23). The maintainer decided to build HTTP/2 and HTTP/3, client and server, on the system's nghttp2, nghttp3 and ngtcp2, linked as mttp_curl links libcurl, in one pull request, and to keep gaato/mttp_curl in main until the two can be compared on the same tests (its fate is decided then). Decided with reasons: (1) One module, `gaato/mttp_ng`, native only, in a gate of its own (`ng`, principle 5: system libraries), with HTTP/3 in packages of its own (`h3`, `h3client`, `h3server`), so that a program importing only `h2client` and `h2server` needs neither ngtcp2 nor an OpenSSL with QUIC (F74: only imported packages' stubs are compiled and linked). (2) The libraries are used without I/O: C callbacks append records to an event buffer that MoonBit decodes after each step, so no C code calls into MoonBit and nothing is reentrant; a body leaves from a per-stream queue, and receive windows open only as a reader takes bytes (the connection's as bytes enter a stream's buffer). nghttp3 keeps pointers into what it sent until the peer acknowledges it, so HTTP/3 bodies are chunk lists freed on acknowledgement. (3) TLS of our own (`tls`), over memory BIOs on any `rt.Conn`, because core/tls has no ALPN (F67); QUIC's TLS is ngtcp2_crypto_ossl (OpenSSL 3.5 or later). (4) No task belongs to a client connection, and `rt` gets no new port: whoever waits on a connection (for a head, body bytes, queue room or a free stream) takes the reader's role for one read and gives it up as soon as what it waits for came from elsewhere (a stream released while the server is silent: a reader that kept reading deadlocked the fourth of four requests under a one-stream limit until its read became cancellable on the change); writes run protected from cancellation with a deadline of their own, since a cancelled write would leave half a frame on a shared connection; the QUIC reader also runs the connection's timers. (5) Refusals are exact: REFUSED_STREAM, a stream above GOAWAY and H3_REQUEST_REJECTED are `Refused`, a stream whose HEADERS never went out fails in Pool, and the engines never resend. (6) HTTP/1.1 where HTTP/2 is not spoken: a server that chooses http/1.1 by ALPN gets the request on the TLS connection already open, handed to h1client through a dialer that returns it unchanged, and cleartext URLs, CONNECT, upgrades and schemes with a configured proxy go to h1client too, so proxies and NO_PROXY behave as in `@mttp.backend()`; HTTP/2 through proxies (an exported tunnel from h1client) was left out until asked for. (7) `backend(http3=true)` tries QUIC first and falls back to TCP when the handshake does not finish in a second, remembering the origin for five minutes; a race of the two (happy eyeballs) was left out, since a stream request body cannot go to both. Alt-Svc is advertised by the server and not read by the client. (8) Servers run on gaato/mttp's listener through a new `@server.serve_conns`, so admission and graceful stop are not copied; an HTTP/2 stop sends GOAWAY (a notice, then the last stream), HTTP/3 connections close at once. A server caps the handlers of a connection, cancelled ones still finishing included, and refuses a request stream that arrives at the cap with REFUSED_STREAM (CVE-2023-44487); pausing the reads instead, as first written, starved the running handlers of the DATA and WINDOW_UPDATE frames they wait for (Codex's review of #58). (9) A client does not advertise SETTINGS_MAX_HEADER_LIST_SIZE: node:http2 honours it by resetting the stream with FRAME_SIZE_ERROR, which says nothing of why; unadvertised, the head arrives and is `TooLarge` in Head. h2spec 2.6.0 (`scripts/gates.sh h2spec`, in the `ng` job) found two faults, both fixed: a waiter of the HTTP/2 and HTTP/3 servers could miss a wake-up (`timer.within` suspends before its body waits, so a broadcast in between was lost, and a handler whose request's DATA frames came in the same read waited out `body_timeout_ms`), and a connection error nghttp2 answers itself (an invalid PING) left the connection open, since nghttp2 does not make `recv` raise (the server now closes once nghttp2 reads no more, after reading and dropping the client's last bytes for 100 ms, so that the close is not a reset). The cases still failing, 8 over TLS and 9 over h2c, are nghttp2's own choices (frames for a stream it no longer keeps are dropped, PRIORITY is not validated, a window overflow on a stream ends the connection) or the h2c port serving HTTP/1.1 too; `interop_ng/h2spec_known.tsv` lists each with its reason and the nghttp2 versions it is known for (Debian 13's 1.64.0 passes seven of them), and at a version the table names a new failure or a listed case that passes fails the script. (10) Codex's second review of #58 found three more faults: HTTP/3's client left an untaken request body open when a send failed before its stream opened, the servers' request body deadline started afresh at every wake-up so unrelated traffic kept a stalled read alive, and a header block begun in one drain of events and ended in the next lost its first fields. Their roots, with the two h2spec faults and the two first-review ones (the cap that stopped reads, and HTTP/3 stream credit never given back): the HTTP/2 and HTTP/3 engines were copies that drifted (HTTP/3's server also read a streamed response body without its timeout and had no handler cap), each wait was written by hand, state spanning drains was not looked for, and the libraries' duties of an application were not read through. So `internal/mux` now holds one server stream core (`ServerContext`, behind a `ServerConn` of each protocol) and one client exchange (`exchange`, behind a `ClientConn`, with `RequestSource` owning a request body from the start of a send), and `Changes` is the one way the engines wait: a waiter takes the sticky signal before it suspends, and waits until an absolute deadline, so a wake-up that does not satisfy it leaves less time, not more; a request body's `body_timeout_ms` runs from its first read to its end, as h1server's. Header blocks are the session's state, kept across drains. An audit of what nghttp2's, ngtcp2's and nghttp3's headers ask of an application found, and the pull request fixed: the token of any client Initial was passed to ngtcp2, which takes it as the address validated and lifts the three-times limit (the server issues no token, so none is passed); body bytes an HTTP/3 handler never read held the connection's window shut (`consume` opens both windows, and nobody consumed them; now given back when the stream ends, as HTTP/2 credits the connection on arrival); HTTP/3's header section bound was one counter that any stream's section reset, while nghttp3 decodes the sections of several streams at once (now per stream); nghttp3's STOP_SENDING request sent RESET_STREAM; no Version Negotiation; a request stream left open when its submit failed; the HTTP/3 error code implied by an nghttp3 failure not passed to ngtcp2 in four callbacks and the write loop; STREAM_NOT_FOUND from a write taken as a connection error; three unidirectional streams with no credit given back; the HTTP/3 client counting only its own stream limit, so a send opened a stream the server's MAX_STREAMS did not allow yet and retired the connection; nghttp2's queued output written after FLOODED, which says the session must be closed; a response body queue kept after its HEADERS were never sent; and response fields not validated before nghttp2 and nghttp3 send them (500 now, as h1server refuses them). Left, with reasons: the closing and draining periods and stateless reset (a closed connection is freed at once, so a lost CONNECTION_CLOSE leaves the client to its idle timeout), a graceful HTTP/3 stop with GOAWAY (connections close with H3_NO_ERROR at once, as before), Retry or a per-address limit against Initials filling `max_connections`, the client's CONNECTION_CLOSE when it drops a connection (closing does not wait for a send), and routing by connection ID for clients that share one UDP socket among connections; each changes how the HTTP/3 server keeps connections, beyond this pull request's root causes. (11) Codex's third review of #58 found two more of the same roots, both fixed: the HTTP/2 server's last output was written beside its writer task, which could still be in a write (the writer is now the connection's only writer, and the teardown waits for it to say what is left), and the shared server core had h1server's limits but not its lifecycle: a response marked `close_on_shutdown` was not ended when the server stopped, so the stop waited out its drain time and cut the stream off. Read against h1server's `write_response` line by line, the core also lacked the pull of a streamed body's first piece before the head, which lets a producer that meets the request body's failure decide the answer; it now has both, and a producer silent from its start is answered 500. (12) Its fourth review found the HTTP/3 server's connections without the connection-level part of h2server's lifecycle: `header_timeout_ms` was never applied, so a client that completed its handshake and kept the connection alive with QUIC traffic, never completing a request, held a `max_connections` slot without end. A connection on which no handler runs is now closed after `header_timeout_ms`, as HTTP/2's server ends one without streams; its test also found that a close by the peer was reported with this end's code, not the peer's. (13) Its fifth review, and a test of (11) that failed once in CI, found a stream's end taken for its response's end: a stream's task ended once its response was queued, so the connection counted as idle while bytes were still going out, and a stop (gaato/mttp's listener closes idle connections at once) or `header_timeout_ms` cut a slow download off. A stream's task now waits until the stream closes (over QUIC, until its data is acknowledged), each wait for progress (data of the stream sent) bounded by `body_timeout_ms`. (14) Fuzzing was added to the pull request at the maintainer's request (it had been left out by this record's author, not by a decision): `fuzz_ng/` in the ng gate, daily in canary in the gate image, with the module's C stubs instrumented beside the generated C (TEST_COVERAGE.md). Its first runs found two faults of the libraries' defaults and versions, both fixed in `h2_stub.c` with regression tests: nghttp2 drops a field with forbidden characters and passes the rest of the message on, where RFC 9113 makes it malformed (nghttp3 does the same with no setting to change it, recorded rather than fixed); and nghttp2 1.64 sends RST_STREAM for a request that closed before its HEADERS went, an idle stream to the peer, which ends the connection. (15) Codex's sixth review found two faults of roots already named. A connection's state that streams did not show: an HTTP/3 server's GOAWAY that leaves a request unprocessed need not reset it, and nghttp3 does not close it (nghttp2 does close HTTP/2's), so the request waited for its deadline; the client now closes such streams as `Refused` when the GOAWAY arrives. And a wait that consumed before it suspended: a TLS read took decrypted bytes from OpenSSL and then wrote the session's own output (an answer to a KeyUpdate), so a read cancelled in that write lost its bytes and, the write cut short, broke the stream for every later write; readers of HTTP/2 are cancelled routinely. A read now writes nothing beneath: RFC 8446, section 4.6.3 lets the answer wait for this end's next application data, which `write` sends after it, and renegotiation, which would need a write to go on, was already off. (16) The maintainer asked whether every reason given for what was left out held; read again, several did not, and those were done. The sanitizer gate's reason ("fuzzing came later") was none: `scripts/gates.sh sanitize --gate ng` runs mttp_core's, gaato/mttp's and this module's native tests under ASan with the C stubs instrumented, daily in canary (`sanitize-ng`). "Untried" was a reason to try the macOS and Ubuntu 24.04 jobs, not to leave them: `ng-macos` runs the ng gate over Homebrew's libraries, and `ng-h2-floor` runs the HTTP/2 packages alone on Ubuntu 24.04 (nghttp2 1.59, OpenSSL 3.0, no ngtcp2 with OpenSSL), with a consumer that links neither ngtcp2 nor nghttp3 (`scripts/gates.sh ng-h2`). The graceful HTTP/3 stop had been put down to changing how the server keeps connections, but it is the root named in (11) to (13), h1server's lifecycle not carried over: a stop now drains HTTP/3 as gaato/mttp's listener drains TCP (no new connection, the GOAWAY notice and then the last stream a round trip later, `close_on_shutdown` streams ended, `limits.drain_ms` for what runs, then every connection closed). The client's CONNECTION_CLOSE was put down to closing not waiting for a send, which holds only for `close()`, synchronous by the Backend contract with no detached task in core/async to send for it: a connection the backend drops itself (idle, too old, after GOAWAY) is dropped inside a send, which can wait, so it now sends one, protected from cancellation and bounded. A fault the first not-done list did not name at all: the TLS server never sent close_notify (RFC 8446, section 6.1). It cannot simply always send it: a body delimited by the close (an HTTP/1.0 client's) that a stop cut short must end without it, or the client takes it as whole (RFC 9112, section 9.8), and h1server's hooks did not tell a cut close from a clean one. So `h1server.serve_conn` gained `before_close?`, told whether the last message ended as its framing says (a change to gaato/mttp_core, additive), and the dispatcher sends close_notify only then; HTTP/2 frames every message, so its connections always end with it. A test of the HTTP/3 stop found one more fault of the root named in (15), a connection's state that no task drives: a client connection runs only while someone waits on it, so ngtcp2's delayed acknowledgement (every second packet, or `max_ack_delay` later) of a response's last packets waited for the next request, and the server, which keeps a stream until its data is acknowledged (13), waited out `body_timeout_ms` for it; the client now acknowledges every packet with its next datagram (`ack_thresh` 1). The first `ng-macos` run found a use-after-free that every platform had: ngtcp2_crypto_ossl asks the application to clear the SSL's app data before `SSL_free`, since `SSL_free` releases OpenSSL's held crypto data through a callback that reaches the `ngtcp2_conn` through it, and the stub freed the `ngtcp2_conn` first and never cleared it. Homebrew builds ngtcp2 with assertions, which stopped there; the distributions' release builds read the freed connection inside ngtcp2, where neither ASan (the libraries are not instrumented) nor a test sees it. The app data is now cleared first, and the stub's pointer to the freed connection is nulled, so a regression crashes the HTTP/3 tests on Linux too (checked). The same run's slow-download test of (13) paused after every read, about one datagram, and took 24 seconds on Linux and over its 30 on macOS; it pauses per 100 kB now. Retry or a limit per client address against forged Initials filling `max_connections` is still left (SECURITY_CLASSES.md, "QUIC Initial flood"): a slot comes back after `header_timeout_ms`, and Retry changes how a connection starts (tokens, a second Initial), a feature of its own rather than a fault of a named root. (17) Codex's seventh review found four faults, each of a root named before, and each root was looked through again. h1server's lifecycle (11): read against h1server's `exchange` line by line, as `write_response` had been, the shared core lacked the request side's expectations (`Expect: 100-continue` got no 100, so a client that waits for it waited out `body_timeout_ms` and got 408; any other expectation went to the handler instead of 417) and answered CONNECT 400 where h1server answers 501; the core now sends 100 Continue when the handler first reads a body that has not started (an informational head: `submit_info` over nghttp2 and nghttp3), and refuses as h1server does. A sibling's failure not reaching the group: with `h3`, a UDP port that could not be bound was recorded while the TCP listener served on, advertising an HTTP/3 that was not there; either listener's failure now ends the group. The libraries' semantics read through (10): the HTTP/3 write loop reported a stream's FIN as sent with the first write that offered it, though ngtcp2 encodes it only with all the data offered, so a client exchange took a long upload for done and moved to the response deadline; FIN now counts only when every vector was taken. A wait without its share of the deadline: the QUIC dial tried the first resolved address with the whole handshake budget, so a family that drops QUIC silently kept the other from being tried; the families now race, the second starting 250 ms in or when the first fails, as core/async's happy eyeballs staggers TCP. Its first test raced `localhost`'s `[::1]` and 127.0.0.1, and returned early where there is no IPv6 loopback, which is the gate image: the coverage gate showed the race never ran there, so the race is now tested on two IPv4 addresses as well (`race_wbtest.mbt`), on every host. Looking further under each root found nothing more: the other task groups raise their children's failures, HTTP/2's `Sent` comes from frames nghttp2 reports sent, and h2client's TCP dial is core/async's happy eyeballs (one address only under `refuse_internal`, gaato/mttp's choice against DNS rebinding). (18) Its eighth review found an HTTP/2 body queue that kept what it had sent until it emptied, so a body whose reader never quite caught up grew its queue by everything that went through it (8 MiB over a 6 MB upload); the queue now drops what was sent before it grows. Its root is a bound claimed without a test that drives it: RESOURCE_BOUNDS.md listed "a body waits in a stream's queue of at most 64 KiB" among the bounds no test drove. So each of that list's bounds was driven where it could be. The body queues of both protocols, through a C probe of what a queue holds (`session_wbtest.mbt`, `connection_wbtest.mbt`; HTTP/3's frees each piece as it is acknowledged, and its test fails when freed pieces are counted as held). `max_connections`, which (16)'s CONNECTION_CLOSE test already drove. And the handler cap against CVE-2023-44487, in both servers: a handler that runs on after its stream was reset still counts, so a request opened right after is refused; each test fails without the cap. Left in the list: the TLS session's one record of ciphertext, which only OpenSSL's memory BIO could show. (19) Its ninth review found a zero error code taken for a completed exchange, the other face of (13)'s root: both servers left a stream's handler running when the client reset the stream with NO_ERROR, so a silent `close_on_shutdown` response reset so held its handler slot until the server stopped. What tells a finished exchange is whether the response was all sent (`sent_end`); a NO_ERROR reset after it is the end of a request body nobody reads on, and before it ends the exchange as any reset does, so the handler is cancelled. The one other place a zero code stands for completion is the client's, kept with its reason: a NO_ERROR reset ends a response body without a declared length, since servers send it before the frame that ends the body (a declared length still tells a short body). Measured: the 114 tests of the module pass on openSUSE (nghttp2 1.71.0, nghttp3 1.19.0, ngtcp2 1.26.0, OpenSSL 3.5.3) and, run by hand in the gate image, on Debian 13 with trixie-backports (F75); curl speaks HTTP/2 and HTTP/3 to the servers, and the HTTP/2 client passes node:http2's scenarios of mttp_curl's tests and `check_backend_contract`. Not done, with reasons: a shared `parity` module running mttp_curl's and mttp_ng's clients on one table of scenarios (left out by this record's author, not the maintainer, who had agreed only to its coming in a later pull request; this record first called it the maintainer's deferral; the scenarios were repeated in h2client meanwhile, and the comparison was then made feature by feature instead, the next entry); HTTP/2 and HTTP/3 through proxies (this record's author's choice, not the maintainer's: a scheme with a configured proxy goes over HTTP/1.1 through it, which works, and the tunnel h1client would have to export is published API to design when someone asks); Retry and a per-address limit (above); QUIC's closing and draining periods and stateless reset (a closed connection's state is freed at once, where RFC 9000, section 10.2 says the periods SHOULD last three PTOs and a server with an open socket SHOULD NOT end them early; ending them early is allowed only where late packets induce no response, which holds here, since the server answers nothing for a connection it no longer keeps; the cost is that a lost CONNECTION_CLOSE is not sent again, leaving the peer to its idle timeout, so this is a known departure from a SHOULD, kept because the periods need per-connection state held past the close and a timer for it); routing by connection ID and QUIC migration (the server routes by the client's address and disables migration, so a client that changes address reconnects; routing by connection ID comes with migration); the CONNECTION_CLOSE of `H3Backend::close()` (above); trailers (mttp_core's Response has none to carry); and 0-RTT (replayable requests only, rules 10 and 11, and nothing asks for it).
- **gaato/mttp_curl: removed** (2026-11-26). The maintainer had kept gaato/mttp_curl until it and gaato/mttp_ng could be compared on one table of scenarios. Compared feature by feature instead (mttp_curl was never released, so nobody depends on it), mttp_ng lacks two things libcurl gave: HTTP/2 through a proxy (mttp_ng sends a proxied scheme over HTTP/1.1, which works), and reach: libcurl 7.85 or later, which Debian 12 has, and macOS's own libcurl with nothing installed, where mttp_ng needs nghttp2 1.59 (Debian 12 has 1.52.0) and OpenSSL 3.0, and Homebrew on macOS. mttp_ng has what mttp_curl lacked: servers; CONNECT and upgrades, through h1client; ClientConfig's phase limits and connection caps; refusals reported as `Refused`, which the Client may send again whatever the method, where libcurl resent up to five times by itself and so a request that was not idempotent failed as `Network` even when refused; and one behaviour across library versions, where libcurl's differed (a stream above a GOAWAY, an early answer to an upload, `Written`). The maintainer decided to remove it, and no parity module is built. Its tests against public servers move to mttp_ng (`scripts/gates.sh ng-live`, daily in canary), the one check it had that mttp_ng did not; its node:http2 scenarios were already in h2client. The curl gate, its CI and canary jobs, its release tag and its resolver consumer go with it, and the test certificates the two shared are mttp_ng's alone (`scripts/gen_ng_test_certs.sh`). Putting mttp_ng in `scripts/docs_audit.json` in mttp_curl's place found that #58 had not listed it there: its README lacked a License section and three impls of `TlsConn` their doc comments, both fixed.
- **QUIC connection management in gaato/mttp_ng's HTTP/3 server** (2026-11-26, after #58). The maintainer asked for the rest of what #58 left undone before the first release, leaving to this record's author whether it went into #58 and when to merge #58; the author merged #58 as it was, reviewed and green, and took the rest up on a new branch, the server's connection management first since it changes no published API but `h3`'s, which is not released. The server routed datagrams by the client's address, which is why it disabled migration, had no closing or draining period, and could not tell a packet for a forgotten connection from noise; the root of all four is that a connection was the address, so the server now finds a datagram's connection by its Destination Connection ID (the ID of the client's first Initial, and those the connection issued and has not retired, synchronised after every step). On that: (1) migration and NAT rebinding: a datagram's source address goes to ngtcp2 with it, which validates a new path, and each datagram ngtcp2 writes carries its own destination, since they differ while a path is validated (`disable_active_migration` is now off for the server); (2) a connection closed by a CONNECTION_CLOSE, either end's, keeps its IDs routed for three probe timeouts (at most 30 s, at most `max_connections` such records), sending the close again at the 1st, 2nd, 4th... packet that arrives when this end closed, and only to the address the connection had validated, nothing when the client did (RFC 9000, section 10.2), where it was freed at once and a lost close left the client to its idle timeout; a connection that timed out is forgotten at once (section 10.1); (3) a short header packet for no connection gets a Stateless Reset, one byte smaller than it up to 43 bytes and at most 100 a second, and the server now gives the reset token of its first connection ID in its transport parameters, without which a client could not tell the reset of that ID from noise (the IDs issued later carried theirs); (4) Retry: once a quarter of `max_connections` (at least one) are connections whose handshake has not completed, a new client is sent a Retry and gets a connection only by returning the token from its address, so forged Initials hold at most that quarter; a Retry token that does not verify (expired after 10 s, or for another address) is answered with INVALID_TOKEN, and only a verified token is passed to ngtcp2, which takes a passed token as the address validated. The threshold is derived rather than a setting, since nothing yet asks to tune it. Left, with reasons: a limit of connections per client address (gaato/mttp's TCP listener has none, and many clients share an address behind a NAT); NEW_TOKEN (h3client keeps no tokens, so a token would save no client its Retry); closing and draining periods on the client (its UDP socket is its connection's alone and closes with it, so late packets reach no state). Each new test fails without its change: the migration, closing-period, stateless-reset and Retry tests against the code before it (all four), and the reset test without the first ID's token. The amplification test (three times what an address sent until it is validated) could not be made to fail by passing ngtcp2 a fake token, which only broke the connection; what it measures instead is that the server stops after the handshake and one probe (5790 bytes to 2400, on openSUSE with ngtcp2 1.26.0) where without the limit probes would go on at about 1, 3 and 7 seconds, past 7200. The TLS session's one record of ciphertext, the last bound #58 left undriven, is now driven by a probe of OpenSSL's input BIO (65448 bytes held when the read beneath takes 1 MiB). The CONNECTION_CLOSE of `H3Backend::close()` had been left because close is synchronous by the Backend contract and core/async has no detached task to send for it; but a send needs no task: core/async guarantees its `Fd` the OS descriptor's ABI, so one `send(2)` with MSG_DONTWAIT on the connected socket sends the close synchronously, and a socket that cannot take it at once drops it, as the network might. Every close of a client connection now sends it, and the bounded async send the backend's own drops used (`close_gracefully`) went, being the same send with a wait it did not need. Its test (a second backend served at once under `max_connections: 1` after the first's `close()`) fails without the send. Codex's review of #59 found the closing period answering any address: a packet carrying a closed connection's ID got the close sent to its source, though a connection ID proves nothing of who sends (another client of the server sees one) and the close may be larger than the packet, a reflection at whatever address a forger names. The root was the address left behind when the connection became an `Ended` record; every other answer was already safe (a live connection's new path goes to ngtcp2, which keeps the three-times limit until it validated the path, and each stateless answer is smaller than what it answers). The record now keeps the validated address and answers only it. The closing-period test then showed itself timing-bound: it stopped driving the connection when the handshake completed, so the server's probes of an unfinished handshake filled the wait, and three probe timeouts on a settled loopback connection are under 100 ms; it now settles the connection, drops the close itself and acts at once, and fails without the address check. Its next review found the reset and Retry keys process-wide: two HTTP/3 listeners in one process (two `serve` calls) share no routes, so one answered a packet for the other's connection with the reset token that connection's client accepts, the oracle of RFC 9000, section 21.11. The root was keys placed by what was convenient to reach from C (a static), not by what owns the state they protect, the routes; they are now a listener's (`ServerKeys`, made when it starts, passed to its connections, resets and Retries).
- **HTTP/2 through proxies** (2026-11-26). Asked for by the maintainer with the rest of #58's not-done list; #58 had left it out by this record's author's choice. An `https` origin behind a proxy is reached as h1client reaches it, through one new published function of gaato/mttp_core (`h1client.https_tunnel`, additive): the proxy's tunnel (HTTP CONNECT, over TLS to an https proxy, with its credentials; or SOCKS5), chosen by h1client's own routing, so NO_PROXY and the proxy settings mean the same to both clients. h2client then runs its TLS with ALPN inside it, and HTTP/2 when the origin chooses h2. An origin that chooses http/1.1 in a tunnel is not handed over as a direct one is (the hand-over dialer answers for the origin's address, while h1client dials the proxy): its connection is closed, the origin is remembered as HTTP/1.1, and h1client makes its own tunnel, one extra connection on first contact. `http` URLs keep going to a forward proxy over HTTP/1.1 (HTTP/2 to a forward proxy is not done in practice). HTTP/3 is not sent through proxies: that takes CONNECT-UDP (RFC 9298), which the common forward proxies do not offer; `backend(http3=true)` goes over TCP for a scheme with a proxy, as before. Codex's review of #62 found two rules of h1client's own sends that the new path did not carry: a request's own `Proxy-Authorization`, which h1client drops on every route, went to the origin inside the tunnel (and, the test showed, had always gone to an origin over HTTP/2 and HTTP/3 directly too); and an https proxy's TLS ran under the raw dialer's system roots instead of the backend's trust, which h1client's dialer (the hand-over one) carries. The shared request fields now leave `Proxy-Authorization` out for both protocols, and the tunnel is opened with the dialer h1client gets; the node test server has an https proxy for the second, and each test fails without its fix.
- **0-RTT over HTTP/3** (2026-11-26). The maintainer decided to put it in before the first release, asked whether to leave it until someone asked; the design is this record's author's. Off by default on both ends (`ServerQuic::from_pem(early_data?)`, `H3Backend::new(early_data?)`, and the root `serve` and `backend`), since early data gives up replay protection (RFC 9001, section 9.2) and a deployment chooses that. Server: one ticket per connection, stamped with the QUIC version and the connection's settings, since early data obeys the limits of the connection the ticket came from (RFC 9000, section 7.4.1), so a server whose settings changed resumes with a full handshake; OpenSSL's replay protection takes each ticket once from its session cache (at most 4096); the HTTP/3 layer is made with the 1-RTT keys, before the handshake completes, so 0-RTT requests find it (ngtcp2's examples do so); a request whose stream carried 0-RTT data reaches a handler only with a safe method (RFC 9110, section 9.2.1), marked `early_data`, and any other is answered 425 Too Early (RFC 8470, section 5.2), which also covers servers spread over processes that share no ticket cache. Client: each origin's latest ticket and the server's transport parameters, with the address its connection used, for one resumption (at most 256 origins); a resumed connection takes requests at once, but only safe ones with a body in memory go before the handshake, and a request whose early data the server rejected (its streams are discarded, and their IDs reused, so they leave the connection's map at once) or that it answered 425 is sent again once after the handshake, as RFC 8470, section 4.2 asks of a client; it is replayable by construction. On rejection the HTTP/3 layer, built over 0-RTT, is made again over 1-RTT (ngtcp2's examples do so). The first backend test found the server rejecting every early request after a closed connection: OpenSSL takes an SSL freed without a TLS shutdown for a bad session and drops it from the cache, where its replay protection needs the ticket, and QUIC never shuts TLS down; a completed handshake's session is now marked shut down before it is freed. The test of the POST that waits for the handshake cannot tell the wait from the server's 425 and the resend that follow without it (the answer is the same); the wait saves a round trip, and the server's 425 is what keeps a replay from repeating the POST. The 425 resend test fails without the resend. Codex's review of #61 found two faults of one root, 0-RTT paths added around `try_send` without its invariants: the resend made a new attempt timer, so a request sent again took a whole deadline afresh, and a request waiting for the handshake could be cancelled before the defer that gives back its connection reservation was registered, leaking it. The resend now runs within the attempt it began in (`send_within` with the first timer, the wait for the handshake included), and the reservation's cleanup is registered before any wait; the leak has no test of its own (it shows only as a connection never idle). The deadline's test found a third fault: with connections retiring at once, the resend dialed a new connection, resumed with a fresh ticket, went early again, got 425 again, and never ended. RFC 8470, section 4.2 asks for the resend after the handshake, so a request sent again never goes in early data; its test fails without that. Its next review found the same root once more: a connection resumed in 0-RTT was handed back before its handshake, outside the dial's one-second budget, so an origin that stopped answering QUIC (a network that drops UDP) kept its requests waiting, and `backend(http3=true)`, which falls back to TCP only on a dial that gave up, never did. An early connection now has its handshake deadline at the dial's budget, kept by its reader; past it the connection fails as declined, and the request, safe to repeat by construction, is left to the backend behind (the origin remembered as without QUIC, as after a failed dial). Its test, against a port that drops every datagram, hangs without it. Not done: early data over HTTP/2 (TLS 1.3 early data over TCP; h2client reuses connections, so it would save less).
- **Trailer fields** (2026-11-26). The maintainer decided to put them in before the first release of gaato/mttp_ng, asked when this record's author offered to leave them until someone asked, and on the author's word that they would change mttp_core's Request and Response. They did not have to: the author then carried them on the body, as hyper (`Frame::trailers` in `http_body`) and Go (`Response.Trailer`, filled at EOF) do, since a trailer section belongs to the body it follows and arrives only after it. `BodyStream` gained `trailers()`, a method with a default (as `Backend::close` has one), so every implementation outside the module compiles unchanged, and the release is additive. Rules (CONTRACT.md, BodyStream rule 7): a stream gives its trailers once it returned EOF and keeps them after `close` (TakenStream closes its source at EOF); a sender sends a stream's after its last byte, HTTP/1.1 only in the last chunk of a chunked body; a section a sender cannot carry (the fields h1's decoder refuses as smuggling, and over HTTP/2 and HTTP/3 the connection-specific ones and TE) fails the message as a producer's failure does rather than end it as whole; and a wrapper that passes a body through passes them on. The wrappers that did so were found by listing every `BodyStream` implementation and every `StreamBody::new` (29 implementations): the router's and endpoint's ownership and limit wrappers, the fault injector, the codings (a content coding covers the bytes, RFC 9110, section 8.4) and the server's response lease delegate; streams that make their own bytes (multipart, SSE events, buffered bytes, files, fetch) have none. `httpcache` stores bodies as bytes, so a response that had trailers is not stored rather than served without them on a hit. Over HTTP/2 and HTTP/3 the body queue keeps the trailer section to send, and its data callback ends the body with NO_END_STREAM and submits it (nghttp2 and nghttp3 allow both within the callback); received sections after the head are the stream's trailers (HTTP/3's trailer callbacks are now the header ones, under the same bound, where they dropped the fields), and a head that came with its trailers and no body becomes an empty body that carries them. Tested both ways over HTTP/1.1 in each engine, over HTTP/2 and HTTP/3 between this module's client and server, and with node:http2 over HTTP/2 and its HTTP/1.1 fallback; a section that cannot be sent fails the upload in phase Body, cuts the HTTP/1.1 response before its last chunk, and resets an HTTP/2 or HTTP/3 stream. Codex's review of #60 found the encoding wrapper exposing its source's trailers while it still had the gzip footer to hand out. Its root was every wrapper's: each took its source's end for its own, though a wrapper's end may come later (an encoder or decoder with bytes left) or not at all (TakenStream refuses a stream shorter than its declared length at its end, and the trailers showed on the failed body), and `Body::trailers` read the source beneath the taken stream, past its checks. Each wrapper now gives trailers only once it returned EOF itself, and `Body::trailers` asks the stream that `take` handed out; the encoder's white-box test fails without its own check. Not done: the JavaScript fetch backend and Workers server (fetch exposes no trailers), and a request's `TE: trailers`, which the caller sets (h2client and h3client pass it on, as RFC 9113, section 8.2.2 allows).


### 0.1 Rebuild (2026-11-08)

Made by the user on 2026-11-08. They supersede the 2026-10-24 rows marked † in §0.2 and anything below that says otherwise.

| Topic | Decision | Replaces |
|---|---|---|
| Lower layer | **`gaato/http` 0.6.0**, the breaking successor of the published mbt-sdk `gaato/http` 0.5. It holds the wire vocabulary, the runtime ports, the h1 codec, the client and server connection engines and the `Backend` trait. It depends on moonbitlang/core only and builds on all four targets. Nothing of 0.5's own packages is carried over: retry, sse, cookie, multipart, Retry-After and Link parsing already live in mttp, and Transport plus middleware are replaced by `Backend` and wrappers. | §5.8 "gaato/http never gets a 0.6"; M-01; the `model`, `clock`, `conn` and `h1` packages of gaato/mttp |
| I/O module | **`gaato/http-async` 0.6.0**, renamed from `gaato/mttp-net` (never published). It depends on gaato/http, `moonbitlang/core/async` and the codec modules, **not on gaato/mttp**. mttp and http-async share only gaato/http, so either can take a minor release without the other (this removes the F29 problem, M-09). | §0.2 "Module names"; M-04, M-09, Q5, Q6 |
| Policy layer | **`gaato/mttp` 0.1.0** depends on gaato/http and core only: client, retry, rate limits, cookies, SSE reader, multipart, schema, endpoint, router, OpenAPI, test stubs. **`gaato/mttp_digest` 0.1.0** stays as it is. | M-01 |
| Facade | **`quick` is dropped**, together with `client.quick_request` and the root `new_client` factory. One-liners belong to `moonbitlang/core/async/http`. That client has no bound on the response head, accepts Content-Length together with Transfer-Encoding and decodes only gzip, so it is for trusted, throwaway use only; this document and the READMEs say so. | §0.2 "Facade"; M-06, Q3 |
| Why core/async/http is not the foundation | No head-size bound, CL+TE accepted, gzip only, connection reuse still provisional (F65). A general lower layer cannot be built on it; gaato/http keeps its own codec and engines and uses core/async only through http-async's adapters. | — |
| Runtime | **Stage R executes now**, on MoonBit 1.0.0-rc2 and `moonbitlang/core/async`. `moonbitlang/async` is forbidden in every module (gate, §5.13). Old-stack graphs (anything still on gaato/http ≤ 0.5 or http-async ≤ 0.5) are frozen: they are not patched onto core/async (Q15, G-06 answered with option (b)). | the former Stage R; G-06, Q15 |
| Metadata | Request and response metadata stay `Attributes` with typed keys. MoonBit has no TypeId, so a type-keyed map in the style of hyper's Extensions cannot be built soundly. | — |
| Compression | Engines move raw bytes only. Decoding is the `@codings.Decompress` Backend wrapper, encoding the `@codings.compress` Handler wrapper, both in http-async. Bounds are two-level: the engine counts wire bytes, the mttp Client counts decoded bytes (§5.2). RFC 9842 dictionaries ride on the same wrappers: `Decompress` given a `@dictionary.DictionaryStore` (mttp_core, I/O-free, with `cache`, `urlpattern` and `sf` beneath it), and `dictionary_compress`, a superset of `compress`. | C-13 (`decompress` option) |
| Experimental packages | A stable module may hold experimental packages. They declare `options(experimental: true)` in moon.pkg, and every importer opts in by listing them, as in `options("allow-experimental-packages": ["gaato/http/h1client"])` (list form only; `true` is refused by the gate; the workspace PR confirms the list form). gaato/http's `h1client`, `h1server` and `driver` start experimental, and so do mttp's endpoint layer, router, apispec and openapi. | principle 8 (old) |
| PRs | **PR #2 is superseded** by a stack of PRs from `main`, each ≲ 5k lines and passing every gate on its own (§7.1). They merge after the gates pass and the Codex review findings are resolved. PR #2 is closed with a link to the stack; its branch stays as the reference. Nothing is published from the PRs; publishing is a separate, owner-approved step: the train of §8.2, and since 2026-11-12 a pushed release tag (§5.8). | §0.2 "PRs" (kept in spirit) |
| Rewrite or keep | Chosen per component by quality, from "move as is" to "rewrite" (§7.2). Starting from zero is allowed where the reference is weak. | — |
| Toolchain | 1.0.0-rc2+ca74ebe6d, pinned. The `%async` intrinsics used by the Driver exist in 0.10.20 and are confined to one file (§5.6). When the pin moves, each module's changelog entry for that release says whether its previous release still builds on the new toolchain and on which targets, checked by building it from the registry: a downstream module otherwise meets a compile error inside our package with no pointer to the fix (requesto met `ConnIo` on gaato/mttp 0.4.0 under 0.10.21). | §5.6 toolchain pins |
| OpenAPI version | (2026-11-11) **3.1 now, ready for 3.2.** Code generators cannot read 3.2 yet: openapi-generator's parser, swagger-parser 2.1.48, rejects a 3.2 document, and Redoc reads up to 3.1. A document other languages cannot generate clients from loses the point of one definition for server, client and docs. Ready for 3.2 means each sequential item is already described in 3.2's shape: an SSE event is `x-oai-itemSchema` (the OpenAPI Initiative's registered extension for `itemSchema` before 3.2) with string `event`/`data`/`id`, integer `retry` and the JSON payload as `contentSchema` of `data`. Moving to 3.2 renames that member to `itemSchema` and changes the version field. | P-11 (3.1-only needs-user-input), the OpenAPI half of open question 2 (§12), `x-mttp-sse-data-schema` |

### 0.2 Original decisions (2026-10-24)

Made by the user on 2026-10-24; they superseded the corresponding [needs-user-input] items. Rows marked † are superseded by §0.1.

| Topic | Decision | Replaces |
|---|---|---|
| Scope | v0.1–v0.4 are implemented; the endpoint layer, router, openapi and the test toolkit ship as **experimental** in 0.1.x, outside the §5.6 freeze. WebSockets are deferred (see X-06). | V-01, Q1, Q12 |
| PRs † | This document lands on its own; the implementation follows as stacked PRs, one per review unit (≲ 5k lines, fully gated). Merge commits. Nothing is published from them. | — |
| `Request.url` | `String`. The raw string is refused if it contains space, CR, LF or other controls (before parsing: the WHATWG parser strips them), then parsed strictly at send time; the engine re-serialises the request target from the parsed form and validates headers. No URL type exists in core or core/async. | X-01, Q2 |
| Module names † | `gaato/mttp`, `gaato/mttp-net`, and `gaato/mttp_digest`. Later third-party integrations follow sttp/tapir: `gaato/mttp-<lib>-backend`, `gaato/mttp-<lib>-server`. The tapir-equivalent packages stay inside `gaato/mttp`. (Still valid: the Digest module, renamed `gaato/mttp_digest` before its first publish because a library's last path segment is its default import alias and `-` is not valid in one; the naming of later integrations; the tapir packages in mttp.) | M-04, M-07, Q6 |
| Facade † | `mttp-net/quick` and `client.quick_request(req)`; requesto deprecated later. (Still valid: requesto is deprecated and its keyword-argument API is not carried over.) | M-06, Q3 |
| jsonkit | `gaato/mttp/jsonkit`. | M-03 |
| Shim | None (G-02 default (d)). | G-02, Q4 |
| Server | 400 for invalid bodies; credentials first. | P-04, P-05, Q7, Q8 |
| WebSockets | Not now: core/async's websocket lacks size bounds, aborts on misuse, needs a concurrent reader for ping, never waits for the peer's Close, validates UTF-8 loosely, sends a fixed 101 header set, has no js/wasm-gc support, and upgrades only core/async/http's `ServerConnection`. Reserved hooks: `Response.attributes`, an internal 101 hand-off in the h1 server engine, no compression on 101, no runtime type in any public signature. | X-06, Q12 |
| Test architecture † | A runtime-free deterministic driver and contract-bound doubles; no `async test` in the portable modules; VirtualClock redesigned. (Still valid in substance; the Driver now lives in `gaato/http/driver` and the doubles in `gaato/http/sim`, §4.10.) | §4.10, §5.7 |

## 1. Goals and non-goals

| Goals | Non-goals |
|---|---|
| An HTTP library family that MoonBit users pick when they outgrow the standard library's HTTP (§0.0), with sttp's split of responsibilities: vocabulary (sttp-model), client (client4), endpoint descriptions with server and client interpreters (tapir), and a spec model (sttp-apispec) | sttp's type machinery: F[_], capability type parameters, a sttp-shared layer |
| A runtime-free core (`gaato/mttp_core`) that libraries build on, so an app chooses the I/O | A second runtime, or code that runs on two event loops in one process |
| Sans-IO by default: every package except `gaato/mttp` builds and tests on wasm-gc, wasm, js and native | Building on `moonbitlang/core/async/http` (§0.1) |
| Move gaato's existing consumers (discord, discord_voice, discord-cli, openai, anthropic, github, codex-protocol, kbbi, nekosama, profile-readme) onto one stack, with one retry loop, one error pair and one transport trait | Keeping sdk-runtime, requesto, gaato/http or gaato/http-async as parallel long-term APIs; a neutral HTTP vocabulary of our own (it belongs in the standard library) |
| Keep gaato's strengths: injected clock and randomness; bounded-by-default with ledgers; phase-tagged errors with `is_unsent`; the incremental SSE parser; deterministic tests on every target | AsyncAPI and WebSockets |
| HTTP/2 and HTTP/3, client and server, on native, as engines of our own over nghttp2, nghttp3 and ngtcp2 (gaato/mttp_ng, §0.0, 2026-11-23) | |

## 2. Principles

1. **sttp's split of responsibilities, not its types.** The layers are vocabulary, client, endpoint description, interpreters and spec model.
2. **Sans-IO by default.** Only `gaato/mttp` touches sockets, the event loop, TLS or JS host objects. gaato/mttp_core is runtime-free; their async code is tested through the runtime-free Driver (`@driver.run_sync`).
3. **Injected nondeterminism.** Clock, Timer, Gate, Dialer, Coordination and randomness are always passed in. No code reads wall time or calls a global RNG.
4. **Bounded by default; refuse rather than degrade.** Every bound has a RESOURCE_BOUNDS row naming a test (§7.1).
5. **Transport failures carry their phase.** `is_unsent` decides whether a non-idempotent request may be resent.
6. **One mechanism per concern.** One sending path (`Client::send`), one wrapper form (a `Backend` struct, or `from_fn`), one attempt deadline, one bucket channel, one body direction (pull), one response type for both directions, one definition checker, one framing function for both engines. §5.10 lists the mechanisms that were removed.
7. **Codegen is optional.** Generated code is code a person could write by hand.
8. **A module boundary needs one of two reasons:** (a) an **external dependency**, because a module's imports reach every consumer's download set and version selection (F31); or (b) an **independent version cadence**, such as a stable lower layer under an experimental upper one (a split isolates consumers' versions only if the parts are versioned independently, F32). Target isolation is *not* a reason: per-package `supported_targets` does it inside one module (F17). Inside a stable module, an experimental package sets `experimental: true` in its moon.pkg, and each importer opts in with the list form of `allow-experimental-packages`; the gate refuses `true`.
9. **No public signature names a runtime type.** This covers moonbitlang/core/async's `TaskGroup`, `@io.BinaryReader`/`BinaryWriter`, `@socket.Tcp`, `@tls.Tls` and every `@js_async.*` type, and it applies to gaato/mttp_core and gaato/mttp alike (gaato/mttp_digest has no async adapter to leak). Ports are traits in `gaato/mttp_core/rt`; adapters implement them privately. This keeps signatures stable across runtime changes; it does not keep consumers' manifests stable (an `async fn main` still imports the runtime).
10. **Evolution rules from the first release.** Every `pub(all)` enum that may grow is `#non_exhaustive`. `pub(all)` struct field sets are frozen at release, and users build these structs through `::new`/`::default()` plus record update. Suberrors cannot be made non-exhaustive, so a suberror that may grow carries a `#non_exhaustive` kind enum; every other suberror is frozen at release (§5.6).
11. **Three layers inside the engines** (§5.11): pure decisions over persistent snapshots, local orchestration over injected ports, and runtime adapters. Effects never enter the pure layer, and adapters commit a new state before acting on it.
12. **Expected failures are values.** A rejected status or an undecodable body is a `Result` value; transport failures, cancellation and unknown user errors stay effects with their identity (§4.4).

## 3. Module and package map

### 3.1 Modules

| Module | Kind | Depends on | Why it is a module (principle 8) |
|---|---|---|---|
| `gaato/mttp_core` 0.1 | the runtime-free core; wasm-gc, wasm, js, native | moonbitlang/core only; never `core/async*` or `core/compress*` | (a) Libraries depend on it without taking the runtime or the codecs. |
| `gaato/mttp` 0.3 | the only I/O module and the app's entry; native, wasm, js | gaato/mttp_core, moonbitlang/core (incl. `core/async`, opted in), gaato/codec_bytes, gaato/deflate, gaato/brotli, gaato/zstd | (a) External dependencies (codecs) and the one runtime. |
| `gaato/mttp_digest` 0.3 | Digest authentication wrapper | gaato/mttp_core, moonbitlang/x | (a) Crypto dependency; it must not reach every mttp consumer. |
| `gaato/mttp_ng` 0.0 | HTTP/2 and HTTP/3 clients and servers; native | gaato/mttp_core, gaato/mttp, the system's nghttp2, nghttp3, ngtcp2 and OpenSSL | (a) System libraries no other user needs (§0.0, 2026-11-23). |
| `gaato/mttp-gen` | tool, **later** | moonbitlang/parser | A tool, installed with `moon install`, never listed in any moon.mod (F51). Dropped until a consumer needs it. |

Unpublished members of the workspace (`moon.work`): `conformance` (corpora, ledgers, cross-layer e2e suite), `examples` (`get`, `serve`, `fetch`) and `benchmarks`. Socket and adversarial suites live inside gaato/mttp's own packages as native/wasm tests.

Retired or replaced paths:

| Path | Fate |
|---|---|
| `gaato/http` ≤ 0.6 | Folded into gaato/mttp 0.2, now gaato/mttp_core (§0.0); deprecated. |
| `gaato/http-async` ≤ 0.6 | Renamed gaato/mttp_async 0.1, now gaato/mttp (§0.0); deprecated. |
| `gaato/mttp` ≤ 0.2 | The core, renamed gaato/mttp_core 0.1 (§0.0); deprecated. From 0.3 the name is the app module's. |
| `gaato/mttp_async` 0.1 | Renamed gaato/mttp 0.3 (§0.0); deprecated. |
| `gaato/sdk-runtime` | Replaced by `gaato/mttp_core/client`; deprecated after the SDKs moved. |
| `gaato/requesto`, `gaato/req` | Deprecated; the reason points to gaato/mttp. |
| `gaato/mttp-net` | Never published; the name is dropped. |

`gaato/clock` and `gaato/jsonkit` are not modules: the ports are packages of gaato/mttp_core (`rt`) and jsonkit is a package of gaato/mttp_core. A consumer compiles only the packages it imports (F18).

### 3.2 Packages of gaato/mttp_core: vocabulary, codec, engines

All build on all four targets. "Status" is the package's stability inside the stable module.

| Package | Status | Responsibility | Source in PR #2 |
|---|---|---|---|
| root `@mttp_core` | stable | Method, Headers, Url (WPT parser), Request/Response (+ heads), Body/StreamBody/BodyStream, TransportError (Kind, Phase, `is_unsent`), Attributes, Handler, URL/form/date helpers. **New:** `trait Backend`, `SendOptions`, `BodyTiming` (§4.2) | `mttp/model`; Backend from `mttp/client` |
| `rt` | stable | Port traits: Clock, Timer, Gate, Conn, Dialer, Signal, Coordination; `default_random` | `mttp/clock`, `mttp/conn` |
| `attempt` | stable | What SendOptions promise for one attempt, for every Backend: `AttemptTimer` (attempt deadline and per-phase limits, checked when a phase starts), `PhaseLimits`, `BodyBudget`, `body_limit` (2026-11-22) | h1client's private PhaseTimer and body count |
| `h1` | stable | Sans-IO HTTP/1.1 codec: HeadDecoder, `scan_head`, `parse_request_head`/`parse_response_head` returning named structs `ParsedRequest`/`ParsedResponse`, framing, ChunkedDecoder, wire writers, `Limits`, `ParseError` | `mttp/h1` |
| `h1client` | stable | Client connection engine: pool, slots, wire, body, deadlines, proxy CONNECT and NO_PROXY. `Client::new(dialer~, clock~, timer~, coordination~, config~ : ClientConfig)` and `impl @mttp_core.Backend` | `mttp-net/internal/h1client`, `mttp-net/h1/client` |
| `h1server` | stable | `serve_conn` (one accepted connection, `scheme~` added), `ServerLimits`, `ServerConfigError` (validation only) | `mttp-net/internal/h1server`, `mttp-net/h1`, `mttp-net/h1/server` |
| `internal/control` | internal | Persistent pure state machines: admission, pool metadata, peer EOF/failure, listener lifecycle | `mttp-net/internal/control` |
| `driver` | experimental | Runtime-free deterministic scheduler: `run_sync`, `Driver`, tasks, virtual timers; the only file with `%async` intrinsics | `mttp/testing/driver` |
| `sim` | stable | Port doubles and contract checks: SimConn (`pair`), ScriptedConn, ScriptedDialer, SimCoordination, FakeClock, SimClock, SimGate, Feed, quickcheck generators, `check_splits`, **new** `check_conn`, and the Backend/BodyStream/Coordination contract checkers | `mttp/testing/conn`, `mttp/clock/fake`, `mttp/testing/feed`, `mttp/testing/gen`, the checkers of `mttp/testing` |
| `internal/form`, `internal/text` | internal | Form and UTF-8 helpers behind the root's public functions | `mttp/internal/*` |

The root package's alias is `@mttp_core`, so it no longer collides with `moonbitlang/core/async/http`'s `@http`.

### 3.3 Packages of gaato/mttp: I/O and the app's entry

core/async is not experimental after MoonBit 0.10.22 (core of 2026-11-23), so its importers list no opt-in; until then each listed the exact core/async packages it used in `allow-experimental-packages`.

| Package | Targets | Responsibility | Source in PR #2 |
|---|---|---|---|
| `runtime` | native, wasm, js | AsyncClock (`@async.sleep`, `now`), ClockTimer (task group + `spawn_bg`), SemaphoreGate (`@semaphore`), RuntimeCoordination (`Cond`), `with_timeout_opt`, VirtualClock, NoQuiescence | `mttp-net/runtime` (rewritten) |
| root | native, wasm, js | The app's entry: `run`, `client()`, re-exports of the vocabulary and the client API (§0.0) | new in the final form |
| `trust` | native, wasm, js | `Trust { System; Insecure; PemFile(String) }`, shared by socket dialers and the cross-target backend constructor; ignored by JS fetch | moved from the root (formerly from `conn`) |
| `conn` | native, wasm | `TcpDialer`: `Tcp::connect_to_host`, then `Tls::client(ConnIo(&Conn), host~, trust~)`, so TLS also runs inside a CONNECT tunnel. Trust comes from the `trust` package; no core type is exposed. `internal/socketconn` adapts a Tcp/Tls to `&@rt.Conn` | `mttp-net/conn`, `mttp-net/internal/socketconn` (rewritten) |
| `server` | native, wasm | Listener: TcpServer accepts and hands each connection to `@h1server.serve_conn`. Bind and accept failures are `ListenError` | `mttp-net/server` (rewritten; tests kept) |
| `files` | native, wasm | `static_files(root, prefix?, cache_control?, index?)`: a Handler serving a directory's regular files over core/async's `fs`, streamed in 64 KiB slices; segments starting with `.` (dot segments, hidden files) refused and real paths kept below the root's | new after the 2026-11-11 trial |
| `backend` | native, wasm, js | One type, `AsyncBackend`: on native/wasm the h1client engine + TcpDialer + Decompress; on js `fetch` over core's js_async. `impl @mttp_core.Backend` | `mttp-net/backend` |
| `codings` | native, wasm, js | Bounded ContentDecoder/ContentEncoder, coding plans, negotiation; **new** `Decompress` (Backend wrapper) and `compress` (Handler wrapper) | `mttp-net/codings` |
| `fetch` | js | Host-neutral `fetch_handler(handler)(req, background)` | `mttp-net/fetch` |
| `hosts` | js | JS entry shims for Workers, Fastly, Vercel, Deno, Bun and AWS Lambda URLs | `mttp-net/fetch` host shims |

### 3.4 Packages of gaato/mttp_core: client, schema and endpoint layer; gaato/mttp_digest

All of gaato/mttp_core builds on all four targets. The tiers of the 2026-10-24 design (v0.1–v0.4) are all in gaato/mttp_core; the endpoint layer graduated from experimental on 2026-11-11 (§0.0).

| Package | Responsibility | sttp/tapir counterpart |
|---|---|---|
| `jsonkit` | Presence, ObjBuilder, field helpers, open enums | — |
| `sse` | SseEvent, incremental SseParser, encoder | sttp-model sse |
| `multipart` | Writer with MultipartError and streaming parts; boundary from injected randomness | sttp-model Part |
| `cookie` | RFC 6265 CookieJar (clock injected); Set-Cookie helpers | CookieWithMeta + storage |
| `sf` | RFC 9651 Structured Field Values: parse and serialize Lists, Dictionaries and Items | (new) |
| `urlpattern` | WHATWG URL patterns without regular expressions, matched by an automaton | (new) |
| `cache` | RFC 9111 freshness and age, RFC 5861 stale-while-revalidate and stale-if-error, as pure functions | (new) |
| `dictionary` | RFC 9842 Use-As-Dictionary and the client's bounded, partitioned DictionaryStore | (new) |
| `client` | RequestPlan/ResponsePlan with Buffered/Streaming modes, Result readers, ResponseFailure, Client (the policy loop), RetryPolicy and typed decisions, RateLimiter, Paginator, FollowRedirects (+ its config), `from_fn`, Retry-After and Link helpers | client4 core, wrappers, RetryWhen |
| `client/retry` | Retry decisions as data | RetryWhen |
| `client/ratelimit` | WindowLimiter, Pace, GlobalWindow, LimitScope, rate_limit_headers | — |
| `client/cookies` | The `Cookies` Backend wrapper | client4 cookie handling |
| `testing` | BackendStub (`expect`/`when`/`sent`/`verify`), Canned, Recorded, `fail_sends` | client4 testing |
| `schema` | Schema (JSON Schema 2020-12 + defs), Issue, DecodeFailure, Validator, TextCodec, JsonCodec, BodyCodec | tapir Codec, Schema, Validator |
| `endpoint` | Inputs, outputs, declared errors, Endpoint builders with a response mode, server dispatch, client interpreter, definition checker | tapir core + interpreters |
| `endpoint/testkit` | `when_endpoint`, `verify` | tapir stub / verifier |
| `router` | Router, ServerOptions, Middleware, problem+json, CORS, `impl @mttp_core.Backend for Router` | tapir server core + stub server |
| `apispec`, `openapi` | Typed OpenAPI model (3.1 fields, plus 3.2's left unset); `to_openapi`, `docs_endpoint`, `check_documented` | sttp-apispec, tapir openapi-docs |
| `internal/form`, `internal/text` | Helpers for schema, which imports no HTTP vocabulary | — |

`gaato/mttp_digest` (root package): `DigestScheme` as an origin-scoped Backend wrapper, ported from requesto.

`DigestScheme` rules beyond those its README states:

- Each cnonce uses four draws of `random` (128 bits); the nonce count starts at one and is sent as eight hex digits. Concurrent calls share increasing counts, including responses to challenges with an already-used nonce. A new nonce or a `stale=true` challenge resets the count to one.
- It closes intermediate responses unread and keeps the final body owned by the caller. It passes `SendOptions` through unchanged on every send; a `Client` with a Timer bounds the whole exchange. Request streams close on every exit, including validation refusal and cancellation. Close is idempotent and clears retained nonces.
- `auth` is preferred over `auth-int` (the latter needs a buffered body). Legacy non-session challenges without qop are accepted without preemptive nonce reuse. `-sess` without qop and SHA-512-256 are declined: `moonbitlang/x` does not provide SHA-512/256's distinct initialization values.
- All `WWW-Authenticate` values together have a 16 KiB UTF-8 budget; a larger challenge returns the 401 unchanged. The nonce store retains at most 16 origins, evicts the oldest on overflow and forgets a nonce when its count would exceed `ffffffff`. A same-nonce challenge at exhaustion returns the 401 unchanged rather than reusing a count. Each wrapper is scoped to one origin.

### 3.5 Responsibility rules

- **gaato/mttp_core's vocabulary, codec and engines** own the wire. **They hold no policy**: no retry, no redirect following, no cookies, no rate limits, no content-coding negotiation, no decoded-body limits.
  - **root** names things on the wire and defines `Backend`. No I/O, no codec beyond HTTP syntax.
  - **rt** defines what the engines need from a runtime; it implements nothing.
  - **h1** turns bytes into heads and framing, and heads into bytes. No connections.
  - **h1client / h1server** drive one or many connections over `rt` ports, with wire-level bounds and deadlines. They never import codings.
  - **internal/control** decides; it never acts.
  - **driver / sim** are test infrastructure. No production package imports them (gate).
- **gaato/mttp_core's client and endpoint layer** own policy and descriptions. A client policy goes in one of three places:
  - a **Backend wrapper**, if it needs only the request and the response head: redirects, cookies, header injection, wire logging, Digest;
  - the **Client loop**, if it must see the read outcome or pair work across one attempt: retry, rate-limit admission and release, deadlines, decoded-body limits, the attempt observer;
  - the **Client defaults**: base URL, default headers, default SendOptions.
  - **schema** converts and describes values; it knows nothing about HTTP. **endpoint** describes operations and interprets one endpoint on both sides. **router** chooses the endpoint and applies server-wide policy; it is a Handler and a Backend. **apispec** is document data; **openapi** projects endpoints onto it. **testing** and **endpoint/testkit** hold doubles and checkers.
- **gaato/mttp** owns the runtime, sockets, TLS, JS host objects and compression. It adapts; it adds no HTTP policy beyond content codings, except the entry's default wiring (`client()`), which only chooses among gaato/mttp_core's policies.

### 3.6 Dependency diagram

```
moonbitlang/core
   │
   ▼
gaato/mttp_core  (core only; wasm-gc, wasm, js, native)        (A ──► B means "A imports B")
   rt                          (core only)
   root (@mttp_core) ──► internal/form, internal/text
   h1 ──► root
   internal/control            (core only; no async, no mut, no Ref)
   h1client ──► root, rt, h1, internal/control
   h1server ──► root, rt, h1, internal/control
   driver                      (core only; %async intrinsics in one file)  [experimental]
   sim ──► root, rt, driver
   jsonkit                     (core json only)
   sse, multipart, cookie ──► root (+ rt for cookie)
   client/retry ──► root
   client ──► root, rt, sse, client/retry
   internal/window             (core only; clock-free window arithmetic)
   client/ratelimit ──► client, rt, internal/window
   client/cookies ──► client, cookie
   testing ──► root, client
   schema ──► jsonkit, internal/*                           (no HTTP vocabulary)
   endpoint ──► root, schema, client
   router ──► root, schema, client, endpoint, rt, ws, cookie, sf, internal/window
   endpoint/testkit ──► root, client, endpoint, router, testing
   apispec                     (core json only)
   openapi ──► root, schema, endpoint, apispec

gaato/mttp_digest ──► gaato/mttp_core (root, client), moonbitlang/x

gaato/mttp ──► gaato/mttp_core
   trust                       (core only)
   runtime ──► rt + core/async
   conn ──► rt, trust + core/async (socket, tls)
   codings ──► root + codec modules                          (all 4 targets)
   backend ──► h1client, conn, runtime, codings, trust (native/wasm); js_async fetch (js)
   server ──► h1server, conn, runtime, codings
   fetch, hosts ──► root + js_async                          (js)
   root (entry) ──► backend, runtime, trust, mttp_core root, client, h1client + core/async

libraries ──► gaato/mttp_core: gaato/{openai,anthropic,github}, codex-protocol
apps and I/O libraries ──► gaato/mttp (+ gaato/mttp_core for its other packages):
           gaato/discord, discord_voice, discord-cli, kbbi, nekosama, profile-readme
tools (never imported): mbt-sdk tools/gen (Python)
```

Rules: an endpoint-definition package imports only gaato/mttp_core's root, `schema` and `endpoint`, never gaato/mttp, so it checks on wasm-gc. Every package that imports a target-restricted package declares `supported_targets` itself (F17). Every package that imports an experimental package lists it in `allow-experimental-packages`.

### 3.7 Consumer manifests

Packages of a transitive module cannot be imported (F31), but a re-export (`pub using`) can be used across modules (verified 2026-11-11). So an app lists only `gaato/mttp`: its root re-exports the vocabulary and the client API, and `run` spares the app the core/async import and opt-in. An app that uses other gaato/mttp_core packages directly (the endpoint layer, `schema`, `sse`) lists `gaato/mttp_core` too. A library lists `gaato/mttp_core` only; one that does I/O itself (discord's gateway and interactions listener) lists `gaato/mttp` as well. gaato/mttp_digest lists gaato/mttp_core.

## 4. Layer-by-layer design

The sketches use 0.10.20 syntax with bodies omitted. Unless marked otherwise, a signature is the one PR #2 compiled under its old package name, moved to the package given in §3; `(new)` means designed but not yet compiled anywhere. The `#non_exhaustive` attributes and read-only visibilities required by the evolution rules (§5.6) are applied throughout.

Names used in PR #2, §8 and §10, and their homes now:

| PR #2 / earlier text | Now |
|---|---|
| `@model` (`gaato/mttp/model`) | `@mttp_core` (gaato/mttp_core root) |
| `@clock` (`gaato/mttp/clock`), `@conn` (`gaato/mttp/conn`) | `@rt` (`gaato/mttp_core/rt`) |
| `clock/fake`, `testing/conn`, `testing/feed`, `testing/gen`, contract checkers of `testing` | `@sim` (`gaato/mttp_core/sim`) |
| `testing/driver`, `testing.run_sync` | `@driver` (`gaato/mttp_core/driver`) |
| `gaato/mttp/h1` | `@h1` (`gaato/mttp_core/h1`) |
| `mttp-net/internal/h1client`, `mttp-net/h1/client.H1Backend`, `mttp-net/backend.H1Backend` | `@h1client.Client` (`gaato/mttp_core/h1client`) |
| `mttp-net/internal/h1server`, `mttp-net/h1` (ServerLimits, ServerConfigError), `mttp-net/h1/server.serve_conn` | `@h1server` (`gaato/mttp_core/h1server`) |
| `mttp-net/internal/control` | `gaato/mttp_core/internal/control` |
| `@client.Backend`, `@client.RequestOptions` | `@mttp_core.Backend`, `@mttp_core.SendOptions` + `@mttp_core.BodyTiming` |
| `ServeError`, `ServerConfigError::{Bind, Accept}` | `@mttp_core.TransportError`; `@server.ListenError` |
| any other `mttp-net/<pkg>` | `gaato/mttp/<pkg>` |
| `mttp-net/quick`, `client.quick_request`, root `new_client` | removed (§0.1) |

### 4.1 rt, sim and jsonkit

```moonbit
// gaato/mttp_core/rt — ports; implemented by gaato/mttp_core/sim (tests) and gaato/mttp/runtime, conn (real)
pub(open) trait Clock { async fn sleep(Self, Int) -> Unit noraise; fn now_unix_ms(Self) -> Int64 }
pub(open) trait Timer { async fn within(Self, Int, async () -> Unit noraise) -> Bool noraise }
pub(open) trait Gate  { async fn acquire(Self) -> Unit noraise; fn release(Self) -> Unit }
pub(open) trait Conn {
  async fn read(Self, max_len~ : Int) -> Bytes? raise @mttp_core.TransportError
  async fn write(Self, Bytes) -> Unit raise @mttp_core.TransportError
  fn close(Self) -> Unit
}
pub(open) trait Dialer {
  async fn connect(Self, host~ : String, port~ : Int) -> &Conn raise @mttp_core.TransportError
  async fn start_tls(Self, &Conn, host~ : String) -> &Conn raise @mttp_core.TransportError
}
pub(open) trait Signal { async fn wait(Self) -> Unit noraise; fn notify(Self) -> Unit }
pub(open) trait Coordination {
  fn signal(Self) -> &Signal
  async fn supervise(Self, primary~ : async () -> Unit raise @mttp_core.TransportError,
    monitor~ : async () -> Unit raise @mttp_core.TransportError) -> Unit raise @mttp_core.TransportError
}
pub fn default_random() -> Double
```

`rt` imports the root for `TransportError`; the root does not import `rt`, so `Backend` (in the root) names no port. Their rules (sticky EOF, idempotent close, TLS ownership transfer, supervision outcomes, cancellation) are in CONTRACT.md. The traits are new traits with the old names; they are not re-exports of gaato/mttp_core 0.5's clock traits (G-02).

`sim` holds the doubles: `FakeClock::new(start_unix_ms~ : Int64 = 0L)` (a sequential accumulator), `SimClock`/`SimTimer`/`SimGate` sharing a Driver's time, `pair(coordination, chunk_bytes?)` for two SimConn ends with configurable fragmentation and separate write-half shutdown, `ScriptedConn` (read steps: chunk, EOF, failure, wait), `ScriptedDialer`, `SimCoordination::new(driver)`, `Feed` (a scripted BodyStream), quickcheck generators, `check_splits`, `explore` (seeded schedules, §4.10), and the contract checkers `check_conn` (new name of `check_conn_pair_contract`), `check_coordination_contract`, `check_body_stream_contract` and `check_backend_contract`. The checkers live here, in gaato/mttp_core, because gaato/mttp runs them against its own adapters and a module cannot import the module that depends on it. `sim` imports `driver`, so it lists `driver` in `allow-experimental-packages` like any other importer, and its Driver-taking constructors (`SimCoordination::new`, `Feed::new`, SimClock) change only when `driver` does.

`gaato/mttp_core/jsonkit`: `Presence[T]` (Absent/Null/Value), `ObjBuilder`, `field`, `opt_field`, `presence_field`, `expect_object`, `open_int`, `open_string`. The alias `@json` would collide with core's, hence the name.

### 4.2 gaato/mttp_core root

```moonbit
#non_exhaustive
pub(all) enum Method { Get; Head; Post; Put; Delete; Connect; Options; Trace; Patch; Other(String) } derive(Eq, Hash, Debug)
pub fn Method::parse(s : String) -> Method                 // to_string, Show, is_idempotent

pub struct Headers { priv pairs : Array[(String, String)] } // immutable, ordered, duplicates kept, case-insensitive lookup
pub fn Headers::of(pairs : ArrayView[(String, String)]) -> Headers   // empty, get, get_all, add, set, remove, iter, length
pub fn Headers::validate(self : Headers) -> Unit raise TransportError // CR/LF/NUL, token names

#non_exhaustive
pub(all) enum Phase { Pool; Dial; Write; Head; Body; Unknown } derive(Eq, Debug)
#non_exhaustive
pub(all) enum Kind { Invalid; Connect; Timeout(ms~ : Int); Network; Protocol; Proxy(status~ : Int)
  TooLarge(limit~ : Int); TooManyRedirects(max~ : Int); RedirectRefused; Unreplayable; Closed
  IncompleteClose; Refused } derive(Eq, Debug) // IncompleteClose: a TLS peer closed without close_notify; EOF where framing delimits (RFC 9112 §9.8). Refused: the peer did not process the request (RFC 9113 §8.7, RFC 9114 §8.1)
pub(all) suberror TransportError { TransportError(kind~ : Kind, phase~ : Phase, detail~ : String) } derive(Debug)
pub fn TransportError::is_unsent(self : TransportError) -> Bool        // Pool/Dial, Connect, Proxy or Refused; message

pub(open) trait BodyStream { async fn read_some(Self) -> Bytes? raise TransportError; fn close(Self) -> Unit }
pub struct StreamBody { /* take-once cell */ }
pub fn StreamBody::new(s : &BodyStream, length? : Int64) -> StreamBody // take (second take: Unreplayable, Pool), close, length
#non_exhaustive
pub(all) enum Body { Empty; Bytes(Bytes); Stream(StreamBody) }        // Eq (Stream by identity), Debug
pub fn Body::is_replayable(self : Body) -> Bool
pub async fn read_bounded(s : &BodyStream, limit : Int) -> Bytes raise TransportError
pub async fn Body::read_all(self : Body, max~ : Int) -> Bytes raise TransportError  // TooLarge(limit=max); takes and closes a stream

pub fn[T] AttributeKey::new(name : String) -> AttributeKey[T]          // Attributes::empty, put, get
pub let remote_addr : AttributeKey[String]                            // set by server adapters
pub let replay_safe : AttributeKey[Bool]                              // "resend is safe even after the write"
pub let background : AttributeKey[(async () -> Unit) -> Unit]         // set by adapters that can run detached work
pub let abandon_request_body : AttributeKey[Bool]                     // on a response: the rest of the request body is not read
pub let protocol : AttributeKey[String]                               // ALPN identifier of the carrying protocol (http/1.1, h2, h3)

pub(all) struct Request { meth : Method; url : String; headers : Headers; body : Body; attributes : Attributes }
pub fn Request::new(meth : Method, url : String) -> Request           // get, post, put, patch, delete, options
// header, set_header, bearer, basic, query, body_bytes, body_text, body_json, body_form, body_stream, attribute, head
pub fn is_idempotent(req : Request) -> Bool                           // method, or replay_safe; an Idempotency-Key header alone is not enough
pub(all) struct Response { status : Int; headers : Headers; body : Body; attributes : Attributes }   // both directions
pub fn Response::new(status : Int, headers? : Headers, body? : Body) -> Response   // head, close; closes_connection (deprecated)
pub type Handler = async (Request) -> Response noraise

// URLs and helpers (moved): Url::parse/resolve/path_segments/query_params, join_url, encode_path, append_query,
// retry_after_ms, parse_retry_after, parse_link_next, http dates, percent_*, form_urlencode,
// form_urldecode(max_pairs? = 256), is_success, reason_phrase, UriBuilder/UriPart/Trusted, uri(f)

// (new) the transport seam
pub(open) trait Backend {
  async fn send(Self, Request, SendOptions) -> Response raise TransportError
  fn close(Self) -> Unit = _
}
pub(all) struct SendOptions { timeout_ms : Int?; body : BodyTiming } derive(Eq, Debug)
#non_exhaustive
pub(all) enum BodyTiming {
  Exchange(max_bytes~ : Int)   // the caller reads the whole body inside the attempt: one deadline over head and body,
                               // and at most max_bytes on the wire
  Stream(idle_ms~ : Int?)      // the caller streams: the deadline ends at the head; each later read gets idle_ms
} derive(Eq, Debug)
pub fn SendOptions::default() -> SendOptions   // { timeout_ms: None, body: Exchange(max_bytes=64 MiB) }
```

Design notes:

- **`Request.url : String`** (X-01). Engines parse it once at send time; a bad URL is `TransportError(Invalid, Pool)`, which counts as unsent. Generated SDK code stays non-raising.
- **One `Response` for both directions.** A server closes after a response with `Connection: close`. `Response.attributes` is the response-side channel (redirect history, route template).
- **Stream bodies are taken once** (CONTRACT, BodyStream 3). A second take raises `TransportError(Unreplayable, Pool)`.
- **SendOptions replaces RequestOptions.** The old struct let a caller build meaningless combinations (`read_idle_ms` with a buffered body, a `body_deadline` flag that contradicted the reader, redirect and decoding switches that the engine never read). `BodyTiming` makes the buffered/streaming choice one value, and `Exchange` cannot be built without a byte limit. Policy knobs moved out: redirects to FollowRedirects (§4.4), decoding to `@codings.Decompress` (§4.11).
- **No type-keyed extensions.** `Attributes` with typed keys stays the metadata channel (§0.1).

### 4.3 sse, multipart, cookie

| Package | Contents |
|---|---|
| `sse` | `SseEvent{event, data, id, retry}`, `SseParser::new(max_event_bytes? = 16 MiB)`, `feed`, `finish`, `encode`. On overflow, `feed` and `finish` raise `@mttp_core.TransportError(TooLarge(limit), Body)`; events completed earlier in the same chunk are delivered first. |
| `multipart` | `body(req, parts, boundary~) -> @mttp_core.Request raise MultipartError`, `encode_segments_fresh(parts, random~)`, `make_boundary(random)`, streaming parts with ownership rules. `MultipartError` keeps InvalidBoundary, BoundaryCollision, InvalidHeaderValue and StreamPart. A bounded reader comes later. |
| `cookie` | `CookieJar::new(clock, max_per_domain? = 50, max_total? = 3000, is_public_suffix?)`, `SetCookie::to_header`, `parse_cookie_header`. |

### 4.4 client

This section is the accepted Result-based contract (the "typed responses" follow-up of PR #2). It replaces the exception-first `ResponseAs`/`ResponseError` design of 2026-10-24, whose names survive only in §8 and §10.

```moonbit
// response modes: what the description may do with the body
pub(all) struct Buffered {}                 // read inside the attempt; retryable
pub(all) struct Streaming {}                // handed to a callback after the attempt; never replayed
pub(open) trait ResponseMode { /* sealed in practice: Buffered, Streaming */ }

#non_exhaustive
pub(all) enum ResponseFailure {             // an expected failure: a value, not an effect
  UnexpectedStatus(@mttp_core.ResponseHead, body~ : Bytes)                  // body: at most 1 MiB of diagnostic bytes
  Deserialization(@mttp_core.ResponseHead, message~ : String, body~ : Bytes)
} derive(Eq, Debug)
pub fn ResponseFailure::head(self : ResponseFailure) -> @mttp_core.ResponseHead
pub fn status_of(f : ResponseFailure) -> Int?
pub(all) suberror InvalidRequest { InvalidRequest(message~ : String) } derive(Debug)   // raised by encoders, never sent

// how to read a response
pub struct ResponsePlan[T, M] { /* private */ }
pub fn as_bytes() -> ResponsePlan[Result[Bytes, ResponseFailure], Buffered]     // as_string, as_json_value, as_form(max_pairs?), ignore_body
pub fn[T : FromJson] as_json() -> ResponsePlan[Result[T, ResponseFailure], Buffered]
pub fn[T] as_stream(f : async (@mttp_core.ResponseHead, &@mttp_core.BodyStream) -> T) -> ResponsePlan[Result[T, ResponseFailure], Streaming]
pub fn as_sse(f : async (@sse.SseEvent) -> Unit, max_event_bytes? : Int, stop? : (@sse.SseEvent) -> Bool)
  -> ResponsePlan[Result[Unit, ResponseFailure], Streaming]                       // as_lines(f, max_line_bytes? = 1 MiB)
pub fn[T, M : ResponseMode] from_head(choose : (@mttp_core.ResponseHead) -> ResponsePlan[T, M]) -> ResponsePlan[T, M]
pub fn[A, B] as_both(a : ResponsePlan[A, Buffered], b : ResponsePlan[B, Buffered]) -> ResponsePlan[(A, B), Buffered]
pub fn[T] ResponsePlan::new(f : (@mttp_core.ResponseHead, Bytes) -> T raise) -> ResponsePlan[T, Buffered]
pub fn[T] ResponsePlan::stream(f : async (@mttp_core.ResponseHead, &@mttp_core.BodyStream) -> T) -> ResponsePlan[Result[T, ResponseFailure], Streaming]
pub fn[T] ResponsePlan::reject() -> ResponsePlan[Result[T, ResponseFailure], Buffered]
// any_status, map, map_ok, map_with_head; as_streaming (Buffered -> Streaming widening only)

// a request plus how to read its response
pub struct RequestPlan[T, M] { /* private: raw request, plan, per-request overrides */ }
pub fn request(raw : @mttp_core.Request) -> RequestPlan[Result[String, ResponseFailure], Buffered]   // get(url), post(url)
pub fn[T, M] RequestPlan::new(raw : @mttp_core.Request, plan : ResponsePlan[T, M]) -> RequestPlan[T, M]
pub fn[T, U, M, N] RequestPlan::response(self : RequestPlan[T, M], plan : ResponsePlan[U, N]) -> RequestPlan[U, N]
// header, bearer, body_bytes, body_json, body_fn (built per attempt, after admission), attribute,
// timeout_ms, max_body_bytes, read_idle_ms; follow_redirects(Bool), max_redirects(Int) set the redirect attribute
pub async fn[T, M : ResponseMode] RequestPlan::send(self : RequestPlan[T, M], client : Client,
  decide_retry? : (AttemptResult[T], RetryContext) -> @retry.Decision) -> Reply[T]
pub fn[T] RequestPlan::to_curl(self : RequestPlan[T, Buffered], sensitive_headers? : Array[String], include_body? : Bool) -> String
pub type ClientRequest[T] = RequestPlan[T, Buffered]
pub type ResponseAs[T] = ResponsePlan[T, Buffered]

pub(all) struct Reply[T] { status : Int; headers : @mttp_core.Headers; body : T; request : @mttp_core.RequestHead; attributes : @mttp_core.Attributes }

// Backend + defaults + policy: the only sending path
pub fn Client::new(
  backend : &@mttp_core.Backend, clock : &@rt.Clock,
  base_url? : String,             // prefix join (join_url), never RFC 3986 resolve
  headers? : @mttp_core.Headers,       // defaults; a header the request sets itself wins
  timeout_ms? : Int,              // (new form) attempt deadline, passed as SendOptions.timeout_ms
  max_body_bytes? : Int,          // (new form) decoded limit for Buffered plans, 64 MiB; also the wire cap sent as Exchange(max_bytes)
  read_idle_ms? : Int,            // (new form) per-read deadline for Streaming plans, sent as Stream(idle_ms)
  timer? : &@rt.Timer,            // required when total_ms is set
  retry? : RetryPolicy,           // default: none
  limiter? : &RateLimiter,
  redirect? : RedirectConfig,     // default RedirectConfig::default(); none() adds no redirect layer
  cookies? : @cookie.CookieJar,   // wraps the backend in Cookies, inside FollowRedirects
  total_ms? : Int,                // whole-call deadline
  observer? : (Attempt) -> Unit,
  random? : () -> Double,
) -> Client
pub async fn[T, M : ResponseMode] Client::send(self : Client, r : RequestPlan[T, M],
  decide_retry? : (AttemptResult[T], RetryContext) -> @retry.Decision) -> Reply[T]
pub fn Client::close(self : Client) -> Unit

// retry: policy data plus an optional typed decision
pub(all) enum AttemptResult[T] { Buffered(Reply[T]); StreamReady(@mttp_core.ResponseHead); TransportFailure(@mttp_core.TransportError) }
pub(all) struct RetryContext { request : @mttp_core.RequestHead; idempotent : Bool; bucket : String; attempt : Int; random : Double
  now_unix_ms : Int64; remaining_ms : Int64?; replayable : Bool; default_decision : @retry.Decision }
pub fn RetryContext::capture(request : @mttp_core.Request, ..) -> RetryContext      // reads live facts once
pub fn RetryContext::new(head : @mttp_core.RequestHead, idempotent~ : Bool, replayable~ : Bool, ..) -> RetryContext
pub(all) struct RetryPolicy { rule : @retry.RetryRule } derive(Eq, Debug)
pub fn RetryPolicy::conservative() -> RetryPolicy   // none, default, from_rule, with_max_retries, allow_non_idempotent
pub(open) trait RateLimiter {
  async fn acquire(Self, String, global_exempt~ : Bool) -> Admission
  async fn release(Self, Admission, status~ : Int, headers~ : @mttp_core.Headers) -> Unit
}
pub struct Admission { /* opaque bucket and limiter-issued sequence */ }
pub fn Admission::new(bucket : String, sequence~ : Int64) -> Admission
pub fn Admission::bucket(Self) -> String
pub fn Admission::sequence(Self) -> Int64
// Return each Admission only to its issuer. A second release is ignored;
// implementations track outstanding identities within their resource bound.
pub(all) struct Attempt { request : @mttp_core.RequestHead; attributes : @mttp_core.Attributes; bucket : String; attempt : Int
  status : Int; headers : @mttp_core.Headers; duration_ms : Int64; error : Error?; decision : @retry.Decision? }
pub let rate_limit_bucket : @mttp_core.AttributeKey[String]     // global_exempt, operation_id
pub fn[T, E] Paginator::with_cursor(f : async (String?) -> Result[Page[T], E]) -> Paginator[T, E]   // new, next_page, each, collect(max~)

// Backend wrappers
pub fn from_fn(f : async (@mttp_core.Request, @mttp_core.SendOptions) -> @mttp_core.Response raise @mttp_core.TransportError, on_close? : () -> Unit) -> &@mttp_core.Backend
pub(all) struct RedirectConfig { max_redirects : Int; allow_downgrade : Bool; credential_headers : Array[String] }  // (new) default 10, false, the credential set
pub let redirect_limit : @mttp_core.AttributeKey[Int]          // (new) per-request override; 0 = do not follow
pub fn FollowRedirects::new(inner : &@mttp_core.Backend, config? : RedirectConfig, on_redirect? : (RedirectHop) -> Unit) -> FollowRedirects
pub let redirect_history : @mttp_core.AttributeKey[Array[RedirectHop]]
// gaato/mttp_core/client/cookies
pub fn Cookies::new(inner : &@mttp_core.Backend, jar : @cookie.CookieJar) -> Cookies
```

**Response modes.** Requests and response descriptions carry their mode in the type. A Buffered plan is read inside the attempt, so a reader's `Err` or a rejected status reaches the decision; a Streaming plan's callback starts only after the attempt's release and observation, and its result or exception is never retried. `from_head` lets the head choose a branch, but the *mode* only describes what may happen; the chosen branch decides the actual lifetime, and metadata selection never turns a stream callback into a retryable buffered operation. `as_both` accepts only Buffered plans; a Buffered plan may widen to Streaming explicitly (`as_streaming`), never the reverse.

**Expected failures are values.** Built-in readers return `Result[_, ResponseFailure]`: a rejected status is `UnexpectedStatus` with the real head and at most 1 MiB of body, an undecodable body is `Deserialization`. `TransportError` stays raised, and cancellation and unknown user exceptions keep their identity. SDKs expose expected API, decode and validation failures as values and propagate TransportError separately.

**Mapping a plan to SendOptions.** The Client sends `SendOptions { timeout_ms, body }` with `Exchange(max_bytes = max_body_bytes)` for a Buffered plan and `Stream(idle_ms = read_idle_ms)` for a Streaming one; per-request overrides win field by field. The engine bounds wire bytes with that cap; the Client's reader bounds decoded bytes with the same number. A coded body whose wire form is larger than its decoded form at the limit is refused at the wire; the cap is a safety bound, not a quota. A `from_head` plan is sent as `Stream(idle_ms)`, because the branch is unknown until the head arrives. When the head selects a Buffered branch, the Client reads that body under the remainder of the attempt's `timeout_ms` (its own Timer, started with the attempt) and bounds decoded bytes with `max_body_bytes`; wire bytes stay bounded by the engine ceiling `ClientConfig.max_body_bytes`, which applies in both modes. The selected branch therefore keeps the deadline and cap it would have had as a plain Buffered plan, apart from the per-request wire cap.

**The Client loop.** sdk-runtime's hardened loop, generalised.

1. **Prepare once.** `url = join_url(base_url, raw.url)`; defaults merge under the request's own headers; the bucket is the `rate_limit_bucket` attribute, else `"default"`; `global_exempt` from its attribute. The request is replayable if `body_fn` is set or the body is replayable.
2. **Validate before admission.** A total deadline without a Timer, or a non-positive limit, fails before admission or body acquisition. A non-positive attempt `timeout_ms` fails that attempt at once with `Timeout(ms)`; the backend never sees a value ≤ 0.
3. **Total deadline.** `total_ms` covers admission, body preparation, attempts, backoff and stream consumption. It requires a Timer. Expiry requests cancellation; required cleanup may finish after the deadline. No attempt and no consumer starts after expiry.
4. **Each attempt.** `acquire`, then the body from `body_fn`, then `send`. The head is captured as soon as it arrives.
5. **Head rejected:** read at most 1 MiB, close the body, produce `Err(UnexpectedStatus)` inside the attempt, so the decision sees error statuses even for Streaming plans.
6. **Exactly one `release` per completed `acquire`, with that acquire's `Admission`.** It uses the head's status and headers whenever a head arrived, even if reading failed. A cancelled admission wait has no release. Duplicate releases are ignored. Release must complete or roll back safely when cancelled: synchronous close and compensation run during unwind, and only necessary asynchronous cleanup is shielded.
7. **Release errors.** A release failure after the exchange produced a value (including an `Err` value) reaches the caller and closes any held body. It never replaces an already raised error or a cancellation.
8. **Observer.** Gets one `Attempt` after release is attempted, with the actual status and head, any raised error and the decision. Logical calls, policy attempts, redirects and stale-connection repairs are distinct and never conflated.
9. **Decision.** `RetryPolicy` is data; `decide_retry` is an optional typed function over `AttemptResult` that also receives the policy's `default_decision`. The executor enforces the retry count, the replay source and the remaining budget whatever the function says: without a body factory, a stream request is never resent; a `Wait` past the budget becomes `Stop(Budget)`. `Wait(ms)` sleeps on the injected clock.
10. **Idempotency** comes from the method or the explicit `replay_safe` attribute. An Idempotency-Key header alone does not prove that a service deduplicates. Vendor presets (the old `stainless`) belong to the SDK that needs them; the core keeps `none`, `default` and `conservative`.
11. **Close.** Records shared closure before closing the backend idempotently. A planned retry checks closure before backoff and after waking, before another acquire/attempt, and returns the last outcome as `Stop` would. An existing `Clock.sleep` is not interrupted; later sends fail with `Closed` in phase Pool before admission. The completed attempt still releases its Admission.

**Redirects and cookies.** The Client wraps its backend once, at construction, as `FollowRedirects(Cookies(backend, jar))` (Cookies only with a jar; FollowRedirects unless `redirect.max_redirects` ≤ 0). FollowRedirects is configured once (`RedirectConfig`) and overridden per request through the `redirect_limit` attribute (set by `RequestPlan::follow_redirects` and `max_redirects`). It closes intermediate bodies unread and records `redirect_history` and `final_url`. The whole chain is one attempt: one admission and release (with the final head), one `Attempt`, one attempt deadline. Retry sits above redirects: a 503 on hop 2 re-sends hop 1.

Credential stripping uses the union of `RedirectConfig.credential_headers` and the request-local root `credential_headers : AttributeKey[Array[String]]`, ignoring case. `Request::credential(name, value)` adds a header with the same validation as `Request::header` and records its lowercase name without mutating an earlier request. Marks remain in the attributes across all hops, so a same-origin first hop cannot lose the stripping rule for a later origin change. The existing same-host HTTP port 80 to HTTPS port 443 exception keeps credentials. `to_curl` always redacts marked names; `redact_headers`, which has no request, accepts an optional `credential_headers` argument that augments its `names` list. Unmarked requests keep their existing behavior.

**Rate limiter (`client/ratelimit`).** The rules `WindowLimiter` keeps; the package README shows how to wire it.

`rate_limit_headers` reads a nonnegative remaining count and a reset in
decimal seconds. A relative reset takes precedence over an absolute Unix
reset; missing or malformed relative values fall back to the absolute one.
The limiter consumes remaining quota at admission and records response
headers on release. A status of zero means no response and preserves state.

Each successful acquire returns an opaque `@client.Admission` with its bucket
and a strictly increasing sequence assigned by this limiter. Pass that token
to release, including on transport failure or cancellation. A token belongs
to its issuing limiter. The first release removes it before processing the
head; duplicate releases are ignored, even if recording the first head failed.

Each key holds two optional, independent constraints: an ordinary quota with
remaining/reset and restriction/consumption sequences, and a Retry-After
block with its own deadline and admission sequence. They expire independently:
expiring a short block never discards a longer quota window, and expiring
quota never discards a longer block.

Responses are ordered by admission identity, never by reset timestamps. An
ordinary quota remembers the greatest sequence that restricted it; a block
retains the greatest sequence of its Retry-After responses. A response may
relax quota only if its own sequence exceeds both active authority watermarks.
It must also not predate local quota consumption: a request's own response
can refresh the quota it consumed, while an older response cannot undo later
admissions. Relative reset delivery drift confers no permission to replenish.

An eligible bucket 429 can replace prior ordinary exhaustion with its
Retry-After block, including when quota headers are absent. An ineligible
429 keeps newer ordinary quota and only adds or extends the independent block.
Stale positive responses cannot reinstate quota while a newer block fences
them. An eligible newer response can supply fresh quota for use after the
block; responses never shorten an active block. Ordinary quota cannot change
the block's deadline, but can independently require a longer admission wait.

`Pace` groups buckets with a minimum interval between admissions.
`GlobalWindow` counts non-exempt admissions across buckets. On 429,
`LimitScope` selects a bucket block, a global block, shared parsed state, or
no change. Retry-After (including `retry-after-ms` and HTTP dates) overrides
the bucket reset; `default_retry_after_ms` handles missing or invalid values.
Every server-specified wait, including the fallback, is capped at one hour.

Optional `gate` factories provide fresh capacity-one FIFO `@rt.Gate`s,
held from admission until release. This guarantees FIFO order inside a pace
group. Independent groups compete in scheduler order; without gates there
is no FIFO guarantee. Every successful acquire needs one release with that
acquire's Admission. A cancelled
wait consumes neither global nor bucket quota and returns any held gate.
The final global, bucket and pace checks commit without suspension.

`server_key` can map several caller buckets to one server window. Every key
transition joins the two constraints independently and cannot relax either.
Quota joins take the smaller remaining count, later reset and greater quota
watermarks; block joins take the later block deadline and greater block
sequence. An absent quota or block contributes no restriction and never deletes
the destination's existing constraint. Learning, changing or removing an alias
first joins the previously resolved state into the destination, even without
parsed quota headers. The source stays available to other buckets. The
response is then reconciled using its own sequence, so a genuinely eligible
response may refresh quota after the transfer.

Aliases expire independently after one hour and survive quota resets and
sweeps of expired quota state. Expiry copies any live shared constraints to
the caller bucket before detaching. If the state map has no room for that
fallback, the alias retains its old route until a later lookup or sweep can
transfer it, or its constraints expire. A refused response transition leaves
the previous route and its constraints intact. These rules prevent a key
change or eviction from bypassing a block or replenishing quota.
Expired state, aliases and pace deadlines
are swept on traffic, at doubling thresholds or every 60 seconds. Each map
(including active gate groups and outstanding admission tokens) has a fixed
4096-entry ceiling, including deferred alias expirations and copied fallback
states. Outstanding bookkeeping holds at most 4096 tokens, including multiple
requests for the same bucket, and is removed by every first release,
including transport failures, ignored responses and recording refusals. New entries
beyond it raise `TransportError(kind=TooLarge(4096), ..)` after eviction of expired
entries; live state is retained. The phase is Pool on acquisition and Unknown
on release, because a response was already received. A release that refuses
recording still frees its gate. The caller controls the number of waiting calls.
Sequence numbers never wrap: exhaustion of Int64 raises `Invalid` in phase
Pool before admission, preserving quota and returning any acquired gate.

The Clock port exposes Unix time rather than a monotonic clock. Internal
deadlines use nondecreasing elapsed time built from positive clock deltas
and completed sleeps. A backward clock adjustment cannot lengthen a wait by
the size of that adjustment; overlapping sleeps are not summed. Forward
wall adjustments still count as elapsed time. Unix time remains the input to
server date parsing and the time reported by `state`.

**Port note.** `client/retry` and `client/ratelimit` keep their PR #2 form; the only change is `@model`/`@clock` → `@http`/`@rt`. RetryRule consumes a RequestHead plus explicit idempotency and replayability (§5.11).

### 4.5 h1 codec and the connection engines

PR #2 measured the reasons for owning the codec (F36–F39): stock parsers read heads and chunk lines without a bound, ingest headers quadratically, serve a smuggled request after CL+TE and merge duplicate headers. The same gaps remain in core/async/http on 0.10.20 (F65). gaato/mttp_core therefore owns the codec, and both engines parse with it.

```moonbit
// gaato/mttp_core/h1 — all 4 targets; imports the root only
pub(all) struct Limits { max_head_bytes : Int; max_chunk_line_bytes : Int; max_trailer_bytes : Int
  max_headers : Int } derive(Eq, Debug)       // default: 16 KiB incl. CRLF, 4 KiB, 16 KiB, 100 fields (also per trailer block)
#non_exhaustive
pub(all) enum ParseKind { HeadTooLarge; Malformed; Smuggling; Unsupported } derive(Eq, Debug)
pub(all) suberror ParseError { ParseError(kind~ : ParseKind, detail~ : String) } derive(Debug)
#non_exhaustive
pub(all) enum Version { Http10; Http11 } derive(Eq, Debug)
pub fn HeadDecoder::new(max? : Int) -> HeadDecoder                          // feed -> HeadResult, finish; linear, sticky errors
pub fn scan_head(buf : BytesView, max~ : Int) -> Int? raise ParseError       // stateless alternative
pub struct ParsedRequest { meth : @mttp_core.Method; target : String; version : Version; headers : @mttp_core.Headers }   // (new) read-only
pub struct ParsedResponse { version : Version; status : Int; headers : @mttp_core.Headers }                         // (new) read-only
pub fn parse_request_head(head : BytesView, limits? : Limits) -> ParsedRequest raise ParseError    // (new form; was a 4-tuple)
pub fn parse_response_head(head : BytesView, limits? : Limits) -> ParsedResponse raise ParseError  // (new form; was a 3-tuple)
#non_exhaustive
pub(all) enum Framing { NoBody; Length(Int64); Chunked; UntilClose } derive(Eq, Debug)
pub fn request_framing(headers : @mttp_core.Headers) -> Framing raise ParseError  // CL+TE -> Smuggling; duplicate (even identical) or invalid CL -> Malformed
pub fn response_framing(headers : @mttp_core.Headers, status~ : Int, meth? : @mttp_core.Method) -> Framing raise ParseError
pub fn ChunkedDecoder::new(limits : Limits) -> ChunkedDecoder                // feed -> Decoded, finish; payload not buffered
pub struct Decoded { chunks : Array[Bytes]; done : Bool; trailers : @mttp_core.Headers; consumed : Int }   // read-only
pub fn write_request_head(meth : @mttp_core.Method, target : String, headers : @mttp_core.Headers, framing : Framing, version : Version) -> Bytes raise ParseError
pub fn write_response_head(status : Int, headers : @mttp_core.Headers, framing : Framing, version : Version) -> Bytes raise ParseError
pub fn encode_chunk(b : Bytes) -> Bytes
```

The parse results become named, read-only structs because a stable layer cannot grow a tuple without breaking every match; a read-only struct can gain fields. Wire writers raise rather than emit unsafe bytes, and they replace CL/TE from the supplied framing.

Codec rules (RFC 9112, stricter where noted):

| Case | Behaviour |
|---|---|
| `HeadTooLarge` | 431 and close; 501 when the method runs past the limit, 414 when the target does (RFC 9112 §3) |
| `Malformed` (incl. a missing `Host` on HTTP/1.1; obs-fold, controls, whitespace before a colon; any duplicate Content-Length; a request with `chunked` before another transfer coding) | 400 and close |
| `Smuggling` (CL and TE together) | 400 and close, in **both** engines through the same `request_framing`/`response_framing` |
| `Unsupported` (any other transfer coding than a single `chunked`) | 501 |
| HTTP/1.0 request | Keep-alive only when asked for; framed by `Length` or `UntilClose`, never `Chunked` |
| `Expect: 100-continue` | `100 Continue` only after the route, the security inputs and the head inputs passed; otherwise the final status and close, without reading the body |
| Successful CONNECT | `NoBody` describes the message only; the engine hands the remaining bytes to the tunnel |

```moonbit
// gaato/mttp_core/h1client
pub(all) struct ClientConfig {        // (new) collects H1Backend::new's optional parameters; build with default() + record update
  proxy : String?; lookup : ((String) -> String?)?      // proxy env lookup is captured at construction through the callback
  connect_timeout_ms : Int?; write_timeout_ms : Int?; read_timeout_ms : Int?; pool_timeout_ms : Int?
  max_connections : Int?; max_connections_per_origin : Int?          // unset = no cap; caps below 1 count as 1
  max_idle_connections : Int; max_idle_per_origin : Int; idle_max_ms : Int   // 256, 4, 10 000
  max_body_bytes : Int?               // hard wire ceiling; effective cap = min(ceiling, Exchange.max_bytes)
  head_limits : @h1.Limits
}
pub fn ClientConfig::default() -> ClientConfig
pub fn Client::new(dialer~ : &@rt.Dialer, clock~ : &@rt.Clock, timer~ : &@rt.Timer,
  coordination~ : &@rt.Coordination, config~ : ClientConfig) -> Client
pub impl @mttp_core.Backend for Client                                    // idle_connections
// gaato/mttp_core/h1server
pub(all) struct ServerLimits { max_body_bytes : Int; header_timeout_ms : Int; body_timeout_ms : Int; max_header_bytes : Int
  max_connections : Int; drain_max_bytes : Int; handler_timeout_ms : Int?; drain_ms : Int }
pub fn ServerLimits::default() -> ServerLimits     // 1 MiB, 5000, 5000, 16 KiB, 256, 64 KiB, None, 10 000; validate
pub(all) suberror ServerConfigError { InvalidMaxBodyBytes(value~ : Int); InvalidBodyTimeoutMs(value~ : Int)
  InvalidHeaderTimeoutMs(value~ : Int); InvalidMaxConnections(value~ : Int); InvalidMaxHeaderBytes(value~ : Int)
  InvalidDrainMaxBytes(value~ : Int); InvalidHandlerTimeoutMs(value~ : Int); InvalidDrainMs(value~ : Int) } derive(Debug)
pub async fn serve_conn(conn : &@rt.Conn, handler : @mttp_core.Handler, clock~ : &@rt.Clock, timer~ : &@rt.Timer,
  coordination~ : &@rt.Coordination, scheme~ : String, limits? : ServerLimits, peer? : String, authority? : String,
  on_error? : (@mttp_core.TransportError) -> Unit, stopping? : () -> Bool, background? : (async () -> Unit) -> Unit) -> Unit
```

Engine rules:

- **Client engine.** Pool, slots, wire, body and deadlines run over the ports; the Buffered/Streaming choice comes from `BodyTiming`. It reads response heads, chunk lines, trailers and a proxy's CONNECT answer within `head_limits`, so the old "unbounded client head" gap (F63, risk 20) is closed for every target that uses the engine. A response that arrives early during an upload cancels the unfinished upload and excludes the socket from reuse; informational responses keep upload progress. The outgoing stream's first read happens before the head is written, so a stream that fails or lies about being empty sends nothing.
- **Stale-connection repair.** A failure on a reused idle connection before any response byte is resent once on a fresh connection only if the body is replayable *and* the request is resend-safe (`@mttp_core.is_idempotent`: an idempotent method or the `replay_safe` attribute). Receiving no response bytes does not prove the request was unprocessed, so replayability alone never licenses a resend; otherwise the failure surfaces with its phase. This repair is not a policy attempt and is reported separately (§4.4 rule 8).
- **Server engine.** `serve_conn` owns the accepted connection and closes it on every exit. The handler gets an absolute `Request.url` from `scheme~` and the `Host` header. A supplied background scheduler owns detached work; without one, no `background` attribute is advertised. A client disconnect cancels the handler. Failures reported through `on_error` are `TransportError` values; runtime error identities never escape. Compression is not an engine concern: wrap the handler with `@codings.compress` (§4.11).
- **Incomplete close.** A read that ends without the transport's own end-of-stream signal (`IncompleteClose`: a TLS peer closed without close_notify) is EOF wherever the framing delimits the message: response heads, a proxy's CONNECT answer, Content-Length and chunked bodies, the stale-connection repair and every read of the server engine. Only a response body framed `UntilClose` fails then, `Protocol` in phase Body, since its end cannot be told from a truncation (RFC 9112 §9.8).
- **Control.** Admission, pool metadata, peer EOF/failure and listener lifecycle are transitions of `internal/control` (§5.11).
### 4.6 schema

```moonbit
pub(all) struct Schema { name : String?; json : Json; defs : Map[String, Json] } derive(Eq, Debug)  // defs: every named schema reachable
pub fn Schema::of(json : Json) -> Schema
pub fn Schema::reference(self : Schema, into : Map[String, Json]) -> Json   // "$ref" for a named schema (merging defs), the body otherwise
pub(all) struct Issue { path : String; code : String; message : String } derive(Eq, Debug, ToJson)
// (new form) wf3/rev compiled DecodeFailure with these cases as its own constructors; the kind form lets it grow (§5.6)
#non_exhaustive
pub(all) enum DecodeKind { Missing; Multiple(Int); Malformed; Invalid(Array[Issue])
  Mismatch(expected~ : String, actual~ : String); TooLarge(limit~ : Int); UnsupportedMediaType(String) } derive(Debug)
pub(all) suberror DecodeFailure { DecodeFailure(kind~ : DecodeKind, message~ : String) } derive(Debug)
pub fn DecodeFailure::message(self : DecodeFailure) -> String

pub fn minimum(n : Int) -> Validator[Int]          // max_length; (new) maximum, min_length, one_of_values, custom(f, keywords?)
pub(all) suberror UnsupportedPattern { UnsupportedPattern(String) } derive(Debug)   // (new)
pub fn pattern(ecma : String) -> Validator[String] raise UnsupportedPattern       // (new) [needs-prototype] see below
pub fn[T] TextCodec::new(decode : (String) -> T raise DecodeFailure, encode : (T) -> String, schema : Schema) -> TextCodec[T]
pub let int : TextCodec[Int]                        // string; (moved/new) int64, double, bool, enum_of
pub fn[T] TextCodec::validate(self : TextCodec[T], v : Validator[T]) -> TextCodec[T]
pub fn[T, U] TextCodec::map(self : TextCodec[T], to : (T) -> U raise DecodeFailure, from : (U) -> T) -> TextCodec[U]

pub let jint : JsonCodec[Int]                       // jstring, jvalue (Json passthrough); (new) jint64, jdouble, jbool, option, map_of
pub fn[T] array(c : JsonCodec[T]) -> JsonCodec[Array[T]]   // collects every issue with its index path
pub fn[T, A] field(name : String, codec : JsonCodec[A], get : (T) -> A) -> Field[T, A]
pub fn[T, A, B] object2(name : String, a : Field[T, A], b : Field[T, B], make : (A, B) -> T) -> JsonCodec[T]  // object1..object8 generated; more on demand
pub fn[T] recursive(name : String, body : (JsonCodec[T]) -> JsonCodec[T]) -> JsonCodec[T]  // tapir SRef: $ref to itself
pub fn[T : FromJson + ToJson] JsonCodec::derived(schema : Schema) -> JsonCodec[T]
pub(open) trait JsonSchema { json_schema(Self?) -> Schema }
pub fn[T : FromJson + ToJson + JsonSchema] json() -> JsonCodec[T]
// (new) discriminated and untagged unions; derive(ToJson) cannot emit {"type": ..., fields} (F21)
pub fn[T, A] case_(tag : String, codec : JsonCodec[A], project : (T) -> A?, inject : (A) -> T) -> Case[T]
pub fn[T] tagged(name : String, discriminator : String, cases : Array[Case[T]]) -> JsonCodec[T]   // oneOf + discriminator.mapping
pub fn string_enum(name : String, values : Array[String]) -> JsonCodec[String]   // any_of(..) for untagged unions
pub fn[T] presence(codec : JsonCodec[T]) -> JsonCodec[@jsonkit.Presence[T]]       // (new) open_string(known); the jsonkit edge
pub fn[T] omittable(codec : JsonCodec[T]) -> JsonCodec[T?]   // may be absent, not null; the child's schema, not required

pub fn[T] JsonCodec::body(self : JsonCodec[T]) -> BodyCodec[T]
pub let text_body : BodyCodec[String]               // raw_bytes; (new) form_body(max_pairs?)
pub fn[T] form_codec(codec : JsonCodec[T]) -> BodyCodec[T]   // (new) urlencoded form for an object codec: values coerced by property type
```

- **Named children are `$ref`s.** Combinators embed a named child through `reference` and carry its definition in `defs`, so nested types keep their names and recursive types are possible. In `wf3/rev`, Team refers to User by `$ref` and Tree's `children.items` refers to Tree (SC-01).
- **Patterns are ECMA-262 source.** `@string.Regex` uses lexmatch syntax and rejects real spec patterns, for example `^[a-zA-Z0-9_-]{1,64}$` and `\d` (F22). `pattern(ecma)` translates the common subset (`\d \w \s` to POSIX classes, an edge `-` to `\-`). It refuses anything else when the validator is built, and the documentation emits the original ECMA string. tools/gen routes spec patterns through the same translator. The translator **[needs-prototype]**; a translation corpus goes to `mttp_core/conformance`.
- **Three JSON mechanisms, one role each.**
  - `as_json` (derive FromJson) is for client readers.
  - `JsonCodec` is for endpoints: it collects every issue and its schema cannot drift.
  - `jsonkit` is for generated SDK models.

### 4.7 endpoint

```moonbit
// inputs: untyped atoms (routing, docs, ranking of failures) built together with typed staged closures
#non_exhaustive
pub(all) enum AuthScheme { Bearer(format~ : String?); Basic; ApiKeyHeader(String); ApiKeyQuery(String); ApiKeyCookie(String); Signature(String) }   // OAuth2, OpenIdConnect later
#non_exhaustive
pub(all) enum Location { Path; Query; Header; Cookie; Auth(scheme~ : AuthScheme, scheme_name~ : String); Body(media_type~ : String, streamed~ : Bool); RawBody; Derived }   // Derived: attribute/unit inputs, read from no part of the request
pub struct Atom { location : Location; name : String; schema : @schema.Schema; required : Bool; description : String? }  // (new: read-only; pub(all) in wf3/rev) docs fields will grow (SC-13)
pub fn Atom::new(location : Location, name : String, schema : @schema.Schema, required? : Bool, description? : String) -> Atom  // (new)
pub struct Head { request : @mttp_core.Request; captures : Map[String, String]; query : Array[(String, String)] }   // what an input sees before the body
pub struct RequestSink { /* private */ }                                    // (new) opaque; wf3/rev had read-only `mut` fields (E4094 outside endpoint)
pub fn RequestSink::set_header(self : RequestSink, name : String, value : String) -> Unit    // (new)
pub fn RequestSink::add_query(self : RequestSink, name : String, value : String) -> Unit     // (new)
pub fn RequestSink::set_capture(self : RequestSink, name : String, value : String) -> Unit   // (new)
pub fn RequestSink::set_body(self : RequestSink, body : @mttp_core.Body) -> Unit                 // (new)
pub(all) enum BodyValue { NoBody; Buffered(Bytes); Streamed(&@mttp_core.BodyStream) }
pub struct Staged[T] { /* private */ }
pub fn[T] Staged::ready(v : T) -> Staged[T]                                                     // (new) head-only input
pub fn[T] Staged::after_body(finish : (BodyValue) -> T raise InputErrors) -> Staged[T]          // (new) needs the body
pub(all) struct InputFailure { atom : Atom; failure : @schema.DecodeFailure }
pub(all) suberror InputErrors { InputErrors(Array[InputFailure]) }
pub fn[T] Input::new(atoms : Array[Atom], decode : (Head) -> Staged[T] raise InputErrors, encode : (T, RequestSink) -> Unit) -> Input[T]

pub fn unit() -> Input[Unit]
pub fn[T] path(name : String, codec : @schema.TextCodec[T]) -> Input[T]    // query, header; (new) query_list, cookie
pub fn bearer(scheme_name? : String) -> Input[String]                     // missing -> 401 + WWW-Authenticate; (new) basic, api_key_*
pub fn signature_header(name : String) -> Input[String]                   // missing -> 401; documented as a required header
pub fn raw_body() -> Input[Bytes]                                         // in a security input: buffered (endpoint limit) before authenticate
pub fn[T] body(codec : @schema.BodyCodec[T]) -> Input[T]                  // 415 media type, 413 size, 400 issues
pub fn[T] attribute(key : @mttp_core.AttributeKey[T]) -> Input[T?]            // server-only: no docs, no-op on encode (SC-07)
// (new) stream_body(media), query_params(), headers(), paths(name) for a {name...} capture, client_ip(trust_forwarded~)
pub fn[T] Input::optional(self : Input[T]) -> Input[T?]
pub fn[T, U] Input::map(self : Input[T], to : (T) -> U raise @schema.DecodeFailure, from : (U) -> T) -> Input[U]
pub fn[A, B, T] Input::map2(a : Input[A], b : Input[B], to : (A, B) -> T, from : (T) -> (A, B)) -> Input[T]  // map3..map8 generated; nest pairs beyond 8
pub fn[A, B] pair(a : Input[A], b : Input[B]) -> Input[(A, B)]

// outputs and declared errors: a variant = (status, media type, headers, codec); an Out carries a response mode
pub fn[T] json_variant(status : Int, codec : @schema.BodyCodec[T], description? : String) -> Variant[T]
pub fn empty_variant(status : Int, description? : String) -> Variant[Unit]
pub fn[A, T] Variant::contramap(self : Variant[A], project : (T) -> A?, inject : (A) -> T) -> Variant[T]
pub fn[T, H] Variant::and_header(self : Variant[T], name : String, codec : @schema.TextCodec[H]) -> Variant[(T, H)]   // fixed_header, and_status
pub fn[T] one_of(variants : Array[Variant[T]]) -> Out[T, @client.Buffered]
pub fn[T] json_out(codec : @schema.BodyCodec[T], status? : Int) -> Out[T, @client.Buffered]       // no_content, text_out, bytes_out
pub fn stream_body_out(status? : Int) -> Out[(String?, @mttp_core.Body), @client.Buffered]              // content type computed per response
pub fn[T] sse_body_out(codec : @schema.BodyCodec[T], meta? : (T) -> SseMeta) -> Out[EventStream[T], @client.Streaming]   // data = the codec's bytes as UTF-8 text (HTML for htmx)
pub fn[T] sse_out(codec : @schema.JsonCodec[T], meta? : (T) -> SseMeta) -> Out[EventStream[T], @client.Streaming]           // sse_body_out(codec.body(), meta?)
pub fn[T, H, M] Out::and_header(self : Out[T, M], name : String, codec : @schema.TextCodec[H]) -> Out[(T, H), M]   // and_status, set_cookie
pub fn[T] EventStream::from_pull(next : async () -> T?, close : () -> Unit) -> EventStream[T]       // from_array, each, each_item, next, next_item, close
pub fn[T] EventStream::channel(coordination~ : &@rt.Coordination, capacity~ : Int = 16) -> (EventSender[T], EventStream[T])   // push producer → pull stream; send waits when full, false after the reader closes; close / fail end it
pub(all) struct SseMeta { id : String?; event : String; retry : Int? } derive(Eq, Debug)   // SseMeta::new(id?, event?, retry?)
pub(all) struct SseItem[T] { data : T; id : String?; event : String; retry : Int? } derive(Eq, Debug)   // SseItem::new
pub(all) struct NoError derive(Eq, Debug)

// endpoints: builders never raise, so endpoints are top-level `pub let`s; the fifth parameter is the response mode
pub let endpoint : Endpoint[Unit, Unit, NoError, Unit, @client.Buffered]
pub fn[S, I, E, O, M] Endpoint::path(self : Endpoint[S, I, E, O, M], template : String) -> Endpoint[S, I, E, O, M]   // get, post, delete, with_method
pub fn[I, E, O, S2, M] Endpoint::security(self : Endpoint[Unit, I, E, O, M], s : Input[S2]) -> Endpoint[S2, I, E, O, M]   // set-once
pub fn[S, E, O, I2, M] Endpoint::input(self : Endpoint[S, Unit, E, O, M], i : Input[I2]) -> Endpoint[S, I2, E, O, M]
pub fn[S, I, O, E2, M] Endpoint::errors(self : Endpoint[S, I, NoError, O, M], e : Out[E2, @client.Buffered]) -> Endpoint[S, I, E2, O, M]
pub fn[S, I, E, O2, M, N] Endpoint::output(self : Endpoint[S, I, E, Unit, M], o : Out[O2, N]) -> Endpoint[S, I, E, O2, N]
// operation_id, summary, tag, max_body_bytes, rate_limit_bucket(f : (@mttp_core.Request) -> String), doc() -> EndpointDoc

// the one definition checker (Router::new, to_openapi and testkit.verify all call it)
pub(all) struct DefinitionProblem { template : String; message : String; fatal : Bool } derive(Eq, Debug)
pub fn check_definitions(docs : Array[EndpointDoc]) -> Array[DefinitionProblem]
pub(all) suberror DefinitionError { DefinitionError(Array[DefinitionProblem]) } derive(Debug)

// server interpreter (one endpoint; the router picks it). Declared errors are values: no Error bound on E
#non_exhaustive
pub(all) enum FailureStage { Security; Head; Body } derive(Eq, Debug)
pub(all) struct FailureContext { request : @mttp_core.Request; endpoint : EndpointDoc; failures : Array[InputFailure]; stage : FailureStage }
pub(all) struct DispatchContext { max_body_bytes : Int; max_issues : Int
  decode_failure : (FailureContext) -> @mttp_core.Response; unhandled : (@mttp_core.Request, Error) -> @mttp_core.Response }
pub let route_template : @mttp_core.AttributeKey[String]     // set on every dispatched response
pub let declared_headers : @mttp_core.AttributeKey[Array[String]]   // the encoded variant's declared header names; cors exposes them
pub fn[S, I, E, O, P, M] Endpoint::serve(self : Endpoint[S, I, E, O, M], authenticate : async (S) -> Result[P, E],
  handle : async (P, I) -> Result[O, E]) -> ServerEndpoint
pub fn[I, E, O, M] Endpoint::serve_public(self : Endpoint[Unit, I, E, O, M], handle : async (I) -> Result[O, E]) -> ServerEndpoint
// serve_with / serve_public_with: the handler also gets the request's @mttp_core.Attributes (remote_addr, background), so shared definitions stay the wire contract
pub async fn ServerEndpoint::dispatch(self : ServerEndpoint, req : @mttp_core.Request, params : Map[String, String], ctx : DispatchContext) -> @mttp_core.Response noraise

// client interpreter: relative targets, joined onto Client's base_url
pub fn[S, I, E, O] Endpoint::request(self : Endpoint[S, I, E, O, @client.Buffered], security : S, input : I)
  -> @client.RequestPlan[Result[Result[O, E], @client.ResponseFailure], @client.Buffered] raise @client.InvalidRequest
pub fn[S, I, E, O, R, M] Endpoint::stream_request(self : Endpoint[S, I, E, O, M], security : S, input : I, use_ : async (O) -> R)
  -> @client.RequestPlan[Result[Result[R, E], @client.ResponseFailure], @client.Streaming] raise @client.InvalidRequest
pub async fn[S, I, E, O] Endpoint::call(self : Endpoint[S, I, E, O, @client.Buffered], client : @client.Client, security : S, input : I)
  -> Result[Result[O, E], @client.ResponseFailure]
pub async fn[S, I, E, O, R, M] Endpoint::call_with(self : Endpoint[S, I, E, O, M], client : @client.Client, security : S, input : I,
  use_ : async (O) -> R) -> Result[Result[R, E], @client.ResponseFailure]
```

**Custom inputs.** `Input::new` is public so that third-party inputs (client IP, custom auth) can be written outside the package. In `wf3/rev` it could not be used from outside: `Staged[T]` had no public constructor (E4015), and `RequestSink`'s `mut` fields are read-only outside the package (E4094). `Staged::ready`/`after_body` and the `RequestSink` setters above fix both. P-01 stays "Input::new usable outside endpoint: not yet verified" until a cross-package test passes.

**Result contract.** The client result is `Result[Result[O, E], ResponseFailure]`: the outer `Err` is a response the endpoint did not declare (or could not decode), the inner `Err` a declared application error. Server `authenticate` and handlers return `Result` too. These wrappers never change the wire JSON. A Streaming endpoint rejects a Buffered request (`Endpoint::request` takes only Buffered endpoints), and `as_both` rejects streaming readers; both are compile-time refusals checked by an external-package type probe (`scripts/type_contracts.mbtx`).

**Empty versus absent bodies.** Framing decides whether a request has no body (`Body::Empty`) or a stream; the endpoint checks `Empty` first, before reading, so an absent body is never confused with an empty one (the regression from PR #2's review, `endpoint/input.mbt`).

Client interpreter rules (verified unless marked):

- **Variant selection by (status, media type).** An empty variant matches only a response without a content type. A framework `application/problem+json` 404 is never decoded as a declared `application/json` 404; it surfaces as `Err(UnexpectedStatus(404))` (I-02).
- **Same-status variants are tried in declaration order.** `Deserialization` results only if every candidate fails (SC-04).
- **Inside the attempt.** Output and declared-error variants are matched and decoded inside the attempt, so `call_with` (streaming) sees the same retry decisions on 503 as `call` (I-03). The streaming callback itself runs after the attempt and is never replayed (§4.4).
- **Request attributes.** The encoded request carries `operation_id`. It sets `rate_limit_bucket` only when the endpoint declares `rate_limit_bucket(f)`; otherwise the Client uses `"default"`. GitHub and discord bucket by method, URL and route, never by operation id.
- **Marking a call.** `@api.op.request(s, i).attribute(@mttp_core.replay_safe, true)`.
- **Sync half stays internal.** `encode_request`/`decode_response` stay internal until a consumer (browser, Rabbita) needs them.

Known limits, documented rather than changed:

- **Set-once leaks while a slot's type is `Unit`.** `.output(no_content()).output(json_out(..))` compiles (I-07).
- **A base endpoint cannot share a path capture.** Each endpoint re-declares `{org}` in its own input (I-08).
- **Unqualified constructors work only inside the defining package** (I-06). Declared errors are ordinary values now, so this affects only pattern matches on them: qualify as `@api.NotFound`.

Usage (sketch in the Result form; PR #2's `endpoint`, `router` and conformance tests hold compiled equivalents):

```moonbit
// definition package: imports @http, schema and endpoint only; checks on wasm-gc
pub(all) enum ApiError { NotFound(Int); Forbidden; NoTeam(String) } derive(Eq, Debug)
let api_errors : @endpoint.Out[ApiError, @client.Buffered] = @endpoint.one_of([
  @endpoint.json_variant(404, @schema.jint.body()).contramap(e => match e { NotFound(id) => Some(id); _ => None }, id => NotFound(id)),
  @endpoint.json_variant(404, @schema.jstring.body()).contramap(e => match e { NoTeam(n) => Some(n); _ => None }, n => NoTeam(n)),
  @endpoint.empty_variant(403).contramap(e => match e { Forbidden => Some(()); _ => None }, _ => Forbidden),
])
pub let get_user : @endpoint.Endpoint[String, Int, ApiError, User, @client.Buffered] = @endpoint.endpoint
  .path("/api/v1").security(@endpoint.bearer()).errors(api_errors)
  .get("/users/{id}")
  .input(@endpoint.path("id", @schema.int.validate(@schema.minimum(1))))
  .output(@endpoint.json_out(user_json.body()))
  .operation_id("getUser")

// server package
let auth : async (String) -> Result[String, @api.ApiError] = token => if token == "secret" { Ok("admin") } else { Err(@api.Forbidden) }
let router = @router.Router::new([
  @api.get_user.serve(auth, (_who, id) => match store.get(id) { Some(u) => Ok(u); None => Err(@api.NotFound(id)) }),
])
// client: any Backend, including the Router itself in tests
let client = @client.Client::new(router, clock, base_url="http://in-process")
match @api.get_user.call(client, "secret", 1) {
  Ok(Ok(user)) => ...
  Ok(Err(@api.NotFound(_))) => ...              // declared
  Ok(Err(other)) => ...
  Err(failure) => ...                            // undeclared status or undecodable body
}
```

### 4.8 router

```moonbit
pub using @endpoint {type FailureContext}
pub type Middleware = async (@mttp_core.Request, async (@mttp_core.Request) -> @mttp_core.Response noraise) -> @mttp_core.Response noraise
pub(all) struct ServerOptions {
  max_body_bytes : Int                                                   // default per-endpoint limit (1 MiB); Endpoint::max_body_bytes overrides
  max_issues : Int                                                       // 100
  decode_failure : (@endpoint.FailureContext) -> @mttp_core.Response?       // None = default table
  reject : (@mttp_core.Request, Array[@mttp_core.Method]) -> @mttp_core.Response    // 404 / 405 + Allow
  on_unhandled : (@mttp_core.Request, Error) -> @mttp_core.Response?            // None = plain 500 problem; never shows details by default
  middleware : Array[Middleware]
}
pub fn ServerOptions::default() -> ServerOptions
pub fn Router::new(endpoints : Array[@endpoint.ServerEndpoint], options? : ServerOptions) -> Router raise @endpoint.DefinitionError
pub async fn Router::dispatch(self : Router, req : @mttp_core.Request) -> @mttp_core.Response noraise
pub fn Router::handler(self : Router) -> async (@mttp_core.Request) -> @mttp_core.Response noraise
pub fn Router::docs(self : Router) -> Array[@endpoint.EndpointDoc]
pub impl @mttp_core.Backend for Router
pub fn problem(status : Int, title : String, errors? : Json) -> @mttp_core.Response    // RFC 9457 problem+json
pub fn default_decode_failure(ctx : @endpoint.FailureContext) -> @mttp_core.Response
pub fn cors(allow_origins : Array[String], allow_credentials~ : Bool = false, expose_headers~ : Array[String] = []) -> Middleware  // also exposes declared_headers
// (new) hide_endpoints_with_auth : (FailureContext) -> Response?   — a decode_failure preset (404 instead of 401)
// (new) request_id(), access_log(clock, sink)
// (new) same_origin(allowed_origins?) — refuses unsafe methods from other sites by Sec-Fetch-Site, else Origin
```

The pipeline. Credentials are checked first, a deliberate deviation from tapir (P-04, **[needs-user-input]**).

1. **Route** by template. Literal segments beat captures, position by position.
   - Unknown path: 404. Known path with the wrong method: 405 with `Allow`.
   - HEAD is served by GET; OPTIONS is answered automatically.
   - Once a route matches there is no fall-through.
   - Equivalent template hierarchies must use identical capture names across methods. The shared definition checker refuses aliases such as GET `/pets/{id}` and DELETE `/pets/{name}`, so routing names stay consistent and OpenAPI cannot emit forbidden duplicate hierarchies. Rest captures follow the same naming rule after projecting their suffix away.
   - A `{name...}` rest capture with the lowest specificity is decided before P-03/P-06 freeze **[needs-prototype]**.
2. **Decode the heads** of the security and regular inputs, collecting every failure up to `max_issues`.
3. **Security head failed:** answer now. Auth atoms give 401 with `WWW-Authenticate`, others 400. The body is closed unread.
4. **`raw_body` in the security input:** buffer the body now, bounded. Over the limit gives 413 with `Connection: close`.
5. **Run `authenticate`.** An `Err(e)` answers with its declared variant; a raised error goes to `on_unhandled`.
6. **Regular head failures** answer 400 listing every problem (problem+json).
7. **Body:** content type (415), bounded read (413 + close) or stream handover, then decode and validate (400; 422 is P-05).
8. **Run the handler.** `Ok(o)` encodes as its output variant, `Err(e)` as its declared variant; a raised error is a 500 without details. Every response carries the `route_template` attribute, so request-level middleware can label metrics and spans after `next` (SC-06).

**Server body limit (new).** The effective limit is `min(adapter ceiling, Endpoint::max_body_bytes or else ServerOptions.max_body_bytes)`. The adapter ceilings are `@h1server.ServerLimits.max_body_bytes` (1 MiB) and `fetch_handler(max_body_bytes?)` (1 MiB, the default `wf2/runtime/shared/fetch` compiled). When the router knows the ceiling, `check_definitions` reports an endpoint override above it as an advisory problem.

**Request URL on the server (new).** Adapters put an absolute URL into `Request.url`, built from `serve_conn`'s `scheme~` and the `Host` header (h1server) or taken from `JsRequest.url` (fetch); Router-as-Backend already uses `http://in-process/...`. The router matches only the path.

**Router as a Backend.** The server side gets a fresh request whose attributes hold only `remote_addr = "in-process"`; the client never sees server-side response attributes (I-09, as over a socket). A WebSocket 101 runs its server callback over a bounded byte pair and returns a client-role codec under `ws.ws_session`; clock, timer, coordination and a task-owning background scheduler must be supplied to the Router. Bodies pass through unbuffered because both directions are pull: an SSE stream of 50 events goes through untouched, while a buffered reader with `max_body_bytes(100)` refuses with `TooLarge(limit=100)` (verified).

### 4.9 apispec and openapi

`apispec` is plain data with `derive(ToJson, FromJson)` and field renames (`in`, `type`, `$ref`). Its records are OpenApi, Info, Server, PathItem, Operation, Parameter, RequestBody, MediaTypeObject, ResponseObject (with `headers`), HeaderObject, Components, SecurityScheme and Tag. It depends only on core json. A comparator comes later. The objects gain `extensions : Map[String, Json]` (new).

```moonbit
pub fn to_openapi(docs : Array[@endpoint.EndpointDoc], info : @apispec.Info, servers~ : Array[@apispec.Server] = [], version~ : OpenApiVersion = V3_1, tags~ : Array[@apispec.Tag] = [], security? : Array[Map[String, Array[String]]], webhooks~ : Array[(String, @endpoint.EndpointDoc)] = []) -> @apispec.OpenApi raise @endpoint.DefinitionError
pub fn docs_endpoint(spec : @apispec.OpenApi, path? : String) -> @endpoint.ServerEndpoint
pub fn check_documented(spec : @apispec.OpenApi, template : String, meth : @mttp_core.Method, status : Int) -> String?
```

Projection rules (verified in `wf3/rev` unless marked):

| Concern | Rule |
|---|---|
| Paths | Client requests, projection and observed-status checks share literal-segment encoding, while capture placeholders remain intact. Dot-only literal segments are refused because transports normalize them away. |
| Request bodies | Raw-only inputs use wildcard media and their requiredness. Raw security plus a typed body preserves the typed representation and is required if either consumer is required. Absence differs from present empty bytes for raw, typed and streamed inputs. Content keys use the interpreter's case-insensitive media token without parameters. |
| Parameters | Named input parameters must be unique by name/location (header names case-insensitive). Projection refuses ordinary/signature Accept, Content-Type and Authorization header parameters because OpenAPI ignores them and would lose enforced constraints. Collection/derived inputs introduce no invented named requirements. |
| Statuses | One response object per status. Dynamic success and declared-error variants join every explicit fixed/framework status, with `default` covering the remaining final codes: explicit responses shadow default in OpenAPI. Explicit 204/304 responses omit content because the encoder strips their bodies. Content is keyed by media type. Variants with the same status and media type use inclusive `anyOf` when their schemas differ: they may overlap, so `oneOf` would reject values admitted by both. Dynamic `*/*` schemas also join specific media entries because those entries shadow the wildcard. |
| Framework statuses | Default router policy adds 400, 404, 405 and 500 per endpoint as `application/problem+json` with `$ref: #/components/schemas/Problem`, plus 401 for security-stage Auth atoms, 413 for body consumers and 415 for typed bodies. Ordinary-input Auth failures use 400. Framework representations merge with declared fixed and dynamic variants; a declared 404 and the router's 404 share one response. Custom response policies must document any additional representations themselves. |
| Schemas | Component schemas are the union of every `defs`. (new) Two different definitions under one name are refused, and every `$ref` must resolve (conformance check). |
| Examples and defaults | `JsonCodec::with_examples` and `TextCodec::with_examples` patch JSON Schema `examples`; `with_default` uses the codec's own encoder (a text default is a JSON string). Annotations do not change decoding or missing-value behavior. Endpoint `request_example` and `response_example` store Example Objects with `value` and optional `summary`, projected to each media type's `examples` map after media merging, through the released model's `unmodeled` field. Names are unique per request or per response status; no request body or undeclared response status is fatal. Dynamic statuses admit examples for 200–599 and create explicit response entries; bodyless responses have no media examples. |
| Tags and webhooks | Listed tag descriptions are retained, including unused tags; used tags absent from the list are appended. Named webhooks project the endpoint request as server-sent content and responses as receiver answers. Receiver routes are checked independently, allowing matching paths; duplicate webhook names and operation IDs across the document are fatal. Paths and webhooks share component schema and security-scheme namespaces and reference checks. |
| Response headers | `Variant::and_header`/`fixed_header` names appear under `responses.<status>.headers`. Differing header schemas use `anyOf`; a header is required only when every merged representation of that status, including framework problems, supplies it. Otherwise an omitted header would incorrectly invalidate a real response. |
| Wire schemas | Fixed headers include their constant values. SSE is a framed string (`schema`) whose events are described one by one in OpenAPI 3.2's item shape under the Media Type Object's `x-oai-itemSchema` (§0.1, references checked), rather than pretending the entire wire body is a JSON value. Item schemas of one media type merge with `anyOf`; a representation without one (a dynamic media type, for example) leaves the items unconstrained, so the merge drops it. Form fields admit scalar or repeated string values. Response Content-Type comes from the representation, since OpenAPI ignores it as a Header Object. |
| Security | All Auth atoms of one security input form **one** requirement object (AND). An all-optional security input adds `{}`. Optional document `security` requirements must name schemes defined by endpoint atoms in paths or webhooks; signatures do not define schemes. Each operation retains its explicit requirement (public operations use `[]`), overriding root security. OAuth2 and OpenIdConnect inputs read Bearer tokens and declare schemes together; applications validate tokens and scope grants. OAuth2 flows require their relevant URLs, have distinct kinds, and advertise available scopes; required scopes must be advertised by at least one flow. Equal scheme names require equal flow declarations, independent of operation scopes. Per-scheme operation scopes are unioned, lexically sorted and de-duplicated. Root OAuth2 scopes are checked against the flows; OIDC scopes are accepted without discovery I/O. DeviceAuthorization requires OpenAPI 3.2 and is refused in 3.1. |
| Signatures | A `signature_header` atom is a required header parameter, never an invented scheme type. |
| Version | OpenAPI 3.1, ready for 3.2 (§0.1). |


### 4.10 driver, sim, testing and endpoint/testkit

```moonbit
// gaato/mttp_core/driver — experimental; the only package with %async intrinsics (one file: intrinsics.mbt)
pub fn[X] run_sync(f : async () -> X, schedule? : Schedule) -> X raise  // drives f to completion on virtual time; refuses, never hangs
pub fn Driver::new(auto_advance? : Bool, max_steps? : Int, start_ms? : Int64, schedule? : Schedule) -> Driver
pub fn Schedule::seeded(seed : Int) -> Schedule; Schedule::replay(choices : Array[Int]) -> Schedule; Schedule::choices(Self) -> Array[Int]
pub fn io_event(f : () -> Unit) -> Unit                    // wakes inside f are I/O events a schedule may deliver late
pub fn[X] Driver::run(self : Driver, f : async () -> X) -> X raise
pub fn Driver::spawn(self : Driver, f : async () -> Unit, label? : String, allow_failure? : Bool) -> Task
// step, advance, advance_to_next_timer, add_timer, park, park_check_cancel, pause, sleep, cancel_and_join, live_tasks, pending_timers
pub(all) suberror DriverError { DriverError(kind~ : DriverErrorKind, detail~ : String) } derive(Debug)
#non_exhaustive
pub(all) enum DriverErrorKind { Deadlock(parked~ : Int); Suspended(parked~ : Int); NoQuiescence(steps~ : Int)
  UnwindIncomplete(live~ : Int); TaskFailed(label~ : String, cause~ : Error); MainCancelled; Reentrant; NotInTask }

// gaato/mttp_core/testing — imports @http and client only, so SDK tests do not compile the endpoint layer
pub fn BackendStub::new() -> BackendStub                  // expect (FIFO), when, sent, remaining, verify
pub impl @mttp_core.Backend for BackendStub
pub fn fail_sends(inner : &@mttp_core.Backend, e : @mttp_core.TransportError, times? : Int) -> &@mttp_core.Backend

// gaato/mttp_core/endpoint/testkit
pub fn[S, I, E, O, M] when_endpoint(stub : @testing.BackendStub, ep : @endpoint.Endpoint[S, I, E, O, M],
  respond : async (I) -> Result[O, E]) -> @testing.BackendStub raise @endpoint.DefinitionError
pub fn verify(docs : Array[@endpoint.EndpointDoc]) -> Array[@endpoint.DefinitionProblem]
```

- **Cancellation is a signal, not an Error.** The Driver delivers cancellation the way core/async does: a cancelled task unwinds through its `defer`s and the canceller observes completion, but no `Error` value is raised for user code to catch and swallow. `run_sync` reports a cancelled main task as `MainCancelled`. CONTRACT.md (Driver) holds the rules; the same contract tests run against gaato/mttp's runtime (§5.12).
- **One file of intrinsics.** `%async` appears only in `gaato/mttp_core/src/driver/intrinsics.mbt`, in a package that sets `-unused_async`. A canary diffs it against core's `async_primitive.mbt` on each toolchain (§5.6).
- **No `async test` in portable modules.** gaato/mttp_core tests async code with plain `test` blocks through `run_sync`, so wasm-gc runs them too (F16). Production packages never import `driver`, `sim` or `testing` (gate).
- `when_endpoint` encodes through a one-endpoint Router, so declared errors are classified as in `serve`.
- **Seeded schedules.** A `Schedule` lets a Driver take the orderings core/async can also produce and FIFO cannot show: a task woken by an I/O event (`io_event`, which `SimConn` uses for the bytes and EOF it delivers) may be overtaken by tasks that became ready after it at the same virtual instant. Any time advance, including manual control while tasks are ready, ends that delay. Timers always fire in (deadline, arming) order, including equal deadlines armed at different instants. Everything the program orders itself (spawn, pause, signals, gates, joins, cancellation) stays FIFO, because core/async's run queue and sorted timer set fix it; a reordering there would report failures no runtime produces (CONTRACT.md, Driver rule 9). `@sim.explore(scenario, seeds?, max_runs?)` runs a scenario in FIFO order and under seeds 0 to 31, replays a failing seed to confirm it is deterministic, shrinks its choice list with ddmin and prints the `Schedule::replay([..])` call that pins it as a regression test. It lives in `sim` rather than `testing` because `sim` already holds the Driver-taking doubles and the property checkers, and `testing` stays free of the driver so SDK tests that only stub a Backend do not compile it. The engine suites (`h1server`, `h1client`) run their tests that meet a decision point under it; tests over stub backends, ScriptedConn or the rate limiter meet none, since nothing there is an I/O event.

### 4.11 gaato/mttp

Until MoonBit 0.10.22 every package here opted in to the core/async packages it used with the list form of `allow-experimental-packages`; core/async is not experimental after it. No public signature names a core/async type (principle 9); the mbti gate checks it.

```moonbit
// runtime (native, wasm, js)
pub fn AsyncClock::new() -> AsyncClock                       // impl @rt.Clock: @async.sleep, now
pub fn ClockTimer::new(clock? : &@rt.Clock) -> ClockTimer    // impl @rt.Timer: a task group + spawn_bg
pub fn SemaphoreGate::new(permits? : Int) -> SemaphoreGate   // impl @rt.Gate: @semaphore
pub fn RuntimeCoordination::new() -> RuntimeCoordination     // impl @rt.Coordination: Cond
pub async fn[X] with_timeout_opt(clock : &@rt.Clock, ms : Int, f : async () -> X) -> X?
pub fn VirtualClock::VirtualClock(start_ms? : Int64) -> VirtualClock   // ported: discord calls VirtualClock(..) at ~230 sites
// advance, advance_to_next, next_deadline, settle(until~), pending; NoQuiescence(rounds~)

// root (native, wasm, js): shared data keeps the backend signature portable
#non_exhaustive
pub(all) enum Trust { System; Insecure; PemFile(String) } derive(Eq, Debug)
// conn (native, wasm)
pub fn TcpDialer::new(trust? : @http_async.Trust) -> TcpDialer // impl @rt.Dialer
// connect: Tcp::connect_to_host; start_tls: Tls::client(ConnIo(&Conn), host~, trust~). ConnIo implements core's
// Binary*Impl over any &@rt.Conn, so TLS runs over a plain socket or inside a CONNECT tunnel alike.
// Half-close: core has no shutdown-write API, so Conn has none; the adapter documents it as unavailable.

// server (native, wasm)
pub(all) suberror ListenError {                              // frozen at release
  Config(@h1server.ServerConfigError)                        // limits refused before binding or on_listen
  Bind(detail~ : String)                                     // names the address and keeps the system's reason
  Accept(detail~ : String)                                   // keeps the runtime's reason
} derive(Debug)
pub async fn serve(handler : @mttp_core.Handler, addr~ : String, on_listen? : (String) -> Unit,
  limits? : @h1server.ServerLimits, on_error? : (@mttp_core.TransportError) -> Unit) -> Unit raise ListenError
// TcpServer accepts; each connection goes to @h1server.serve_conn with scheme~="http"
// TcpServer binds with reuse_addr=true (SO_REUSEADDR, as Go and Node): a restart binds while the old
// connections are in TIME-WAIT. core/async ignores it on Windows, where it would allow port takeover.

// backend (native, wasm, js)
pub fn AsyncBackend::new(config? : @h1client.ClientConfig, trust~ : @http_async.Trust = System,
  clock? : &@rt.Clock, timer? : &@rt.Timer) -> AsyncBackend
// Defaults: AsyncClock and ClockTimer on the chosen clock. Socket pool expiry and
// phase deadlines use these ports; JS uses them for upload/head/body deadlines.
// On JS only config.max_body_bytes applies; trust and socket phase settings are ignored.
pub impl @mttp_core.Backend for AsyncBackend                      // idle_connections
// native/wasm: @h1client.Client over TcpDialer, AsyncClock, ClockTimer, RuntimeCoordination, always wrapped in Decompress
// (a request that sets its own Accept-Encoding opts out, per the table below)
// js: fetch over core's js_async; one type, so callers never branch on the target

// codings (native, wasm, js)
pub fn coding_plan(content_encoding : String) -> Array[Coding] raise @mttp_core.TransportError     // <= 5 codings
pub fn ContentDecoder::new(plan : Array[Coding]) -> ContentDecoder raise @mttp_core.TransportError  // feed, pull (<= 64 KiB), end
pub fn ContentEncoder::new(c : Coding) -> ContentEncoder                                           // gzip, deflate, br, zstd (level 3)
pub fn negotiate_encoding(h : @mttp_core.Headers) -> EncodingChoice raise @mttp_core.TransportError
pub fn Decompress::new(inner : &@mttp_core.Backend, dictionaries? : @dictionary.DictionaryStore, partition? : String) -> Decompress  // (new) impl @mttp_core.Backend; RFC 9842 with a store
pub fn compress(handler : @mttp_core.Handler, min_bytes? : Int) -> @mttp_core.Handler   // (new) negotiates and encodes responses
pub fn dictionary_compress(handler, dictionaries : Array[ServerDictionary], min_bytes?, secure? : (Request) -> Bool = secure_context) -> @mttp_core.Handler  // compress, plus dcb/dcz (RFC 9842); secure_context reads @mttp_core.connection_scheme
pub fn use_as_dictionary(response, match_~ : String, match_dest?, id?) -> @mttp_core.Response raise @mttp_core.TransportError

// fetch, hosts (js)
#external pub type JsRequest
#external pub type JsPromise
#external pub type JsBackground
#external pub type JsEnv
pub let env : @mttp_core.AttributeKey[JsEnv]
pub fn fetch_handler(handler : @mttp_core.Handler, max_body_bytes? : Int) -> (JsRequest, JsBackground) -> JsPromise
// MoonBit entry: `pub let fetch = ...` is not exported (F20); write `pub fn fetch(req, bg) { h(req, bg) }`
```

**Decompress** (replaces the `decompress` option):

| Case | Behaviour |
|---|---|
| Request without `Accept-Encoding` | Sends `Accept-Encoding: gzip, deflate, br, zstd`, undoes the codings in 64 KiB pulls, removes them from `Content-Encoding` and drops `Content-Length`. An unknown coding stays on the body untouched. |
| Request with its own `Accept-Encoding` | Sent as is; the body comes back as sent. |
| With a dictionary store, a request without its own `Accept-Encoding` or `Available-Dictionary` that a stored dictionary matches | Also sends `Available-Dictionary`, `Dictionary-ID` when the dictionary has an id, and `dcb, dcz`; a dcb/dcz response is decoded with that dictionary after its header's hash is checked. A 200 with `Use-As-Dictionary` is stored once read to the end. |
| No wrapper | The engine never touches codings; bytes pass through. |
| JS | fetch always negotiates and decodes; a per-target CONTRACT exception. |

The wrapper passes SendOptions through unchanged, so the engine caps **wire** bytes; the mttp Client's reader caps **decoded** bytes (§4.4). Neither layer trusts the other's count.

**compress** encodes a response only when the request's Accept-Encoding allows it, the response has no Content-Encoding, is not a 101/204/304 and is large enough; each input chunk is sync-flushed and each pull yields at most 64 KiB.

**Targets.** wasm means wasm1 under moonrun only. wasm-gc has no core/async: types, codec, engines and the policy layer run there, and a wasm-gc application that needs the network supplies its own `rt` implementations (the README says so).

**fetch behaviour** (kept from PR #2): the handler calls the `JsBackground` callback once, synchronously, at request entry, with one aggregate promise that settles when all work started through the `background` attribute has finished. `JsRequest.signal` maps to handler cancellation. Host shims:

| Host | Shim |
|---|---|
| Cloudflare Workers | `export default { fetch(req, env, ctx) }` passes `p => ctx.waitUntil(p)` and sets `env` |
| Fastly Compute | registers the promise with `event.waitUntil` synchronously, before `event.respondWith` |
| Vercel | `waitUntil` from `@vercel/functions` |
| Deno, Bun | a tracker that keeps the promise alive |
| AWS Lambda URLs | builds a Web `Request` from the event, passes `undefined` as the body when the event has none (so the handler sees `Body::Empty`), and awaits the background promise before returning |

### 4.12 Codegen

- **mbt-sdk tools/gen (Python) stays.**
- **Phase 1** retargets the emitter mechanically:
  - `@mttp_core.Request::get/post/put/patch/delete(path)` from gaato/mttp_core 0.5 becomes the same call on gaato/mttp_core 0.6 with `Method` values; anything else becomes `@mttp_core.Request::new(@mttp_core.Method::parse("X"), path)`. `.json_body` becomes `.body_json`; `@multipart.apply(request, parts, boundary)` becomes `@multipart.body(request, parts, boundary~)`.
  - Generated `*_request` functions stay non-raising, except multipart operations, which keep `raise @multipart.MultipartError` and their explicit `boundary` parameter. Hand-written facade encoders raise `@client.InvalidRequest`.
  - Decoders become `*_decode(head : @mttp_core.ResponseHead, body : Bytes) -> Result[T, @client.ResponseFailure]`, used as `@client.ResponsePlan::new((h, b) => @gen.x_decode(h, b))` or through `map_ok`, so 403/429 still reach the retry decision as values.
  - `@sdkjson` imports `gaato/mttp_core/jsonkit` directly (qualified constructors do not resolve through `pub using`, E4021).
  - The output is regenerated, not hand-edited.
- **Phase 2** (opt-in, later): Endpoint values as `pub let`; needs header outputs, nesting beyond map8 and multipart bodies.
- **`gaato/mttp-gen`** is dropped until a consumer exists (F51).

### 4.13 WebSockets (ws)

Decided by the owner on 2026-11-15: RFC 6455 of our own, as a codec without I/O in gaato/mttp_core, verified with the Autobahn TestSuite; not core/async's websocket (F69). The names and shapes below were agreed before the code was written.

Packages, dependencies pointing left: `internal/sha1` ← `ws/frame` ← `ws` ← `ws/handshake` ← `h1client`, `h1server`, `endpoint` ← gaato/mttp's `ws` and `fetch`.

```moonbit
// ws/frame: bytes in, events out; any split of the input gives the same events
pub(all) enum Opcode { Continuation; Text; Binary; Close; Ping; Pong }
pub(all) enum Role { Client; Server }                 // which side reads: decides the mask direction
pub(all) struct FrameHead { fin : Bool; rsv1 : Bool; opcode : Opcode; masked : Bool; length : Int64 }
pub fn Parser::new(role~ : Role, max_frame_bytes~ : Int, allow_rsv1~ : Bool) -> Parser
pub fn Parser::feed(Self, BytesView) -> Unit
pub fn Parser::next(Self) -> Event? raise FrameError  // Head | Payload | End; an error stays
pub fn encode_head(FrameHead, mask? : Bytes) -> Bytes raise FrameError
pub fn Utf8Validator::push(Self, BytesView) -> Bool   // false: invalid for certain, across frames
pub fn Utf8Validator::finish(Self) -> Bool

// ws: what an app holds
pub(all) enum Message { Text(String); Binary(Bytes) }
#non_exhaustive
pub(all) enum CloseCode { Normal; GoingAway; ProtocolError; UnsupportedData; NoStatus; Abnormal
  InvalidPayload; PolicyViolation; MessageTooBig; MissingExtension; InternalError; Other(Int) }
pub fn CloseCode::sendable(Self) -> Bool              // false for 1005, 1006, 1015 and reserved codes
pub(all) struct CloseFrame { code : CloseCode; reason : String }   // reason at most 123 bytes
#non_exhaustive
pub(all) enum WsErrorKind { Closed(CloseFrame); Protocol; TooLarge(limit~ : Int); Timeout(ms~ : Int)
  Transport(@mttp_core.TransportError); Handshake(status~ : Int) }
pub(all) suberror WsError { WsError(kind~ : WsErrorKind, detail~ : String) }
pub(open) trait Session {
  async fn recv(Self) -> Message raise WsError        // one receiving task; answers Ping and Close itself
  async fn send(Self, Message) -> Unit raise WsError  // one frame per message, senders queue in order
  async fn close(Self, CloseFrame) -> Unit noraise    // idempotent; waits for the peer's Close up to close_timeout_ms
  fn abort(Self) -> Unit                              // drops the connection (1006), idempotent
  fn subprotocol(Self) -> String?
}
pub(open) trait Extension {                           // per message, so a JS host's API can carry it
  fn name(Self) -> String
  fn encode(Self, Bytes) -> (Bytes, Bool)             // payload and RSV1
  fn decode(Self, Bytes, rsv1~ : Bool, max_bytes~ : Int) -> Bytes raise WsError
}
pub fn WsLimits::default() -> WsLimits                // table below

// rt: finish bounded control writes before delivering caller cancellation
pub async fn Coordination::protect(Self, work~ : async () -> Unit raise @mttp_core.TransportError) -> Unit raise @mttp_core.TransportError

// ws/handshake
pub(all) enum OriginPolicy { SameOrigin; Allow(Array[String]); Any }   // default SameOrigin; no Origin field is allowed
pub fn accept_value(String) -> String                 // Sec-WebSocket-Accept, over internal/sha1
pub fn client_request(String, key~ : String, subprotocols? : Array[String], headers? : @mttp_core.Headers) -> @mttp_core.Request raise WsError
pub fn check_client_request(@mttp_core.Request, origins? : OriginPolicy) -> Offer raise Refusal   // 400, 403 or 426

// gaato/mttp_core/rt: the hand-over, carried in attributes (§5.4)
pub let upgrade : @mttp_core.AttributeKey[async (&Conn, Bytes, () -> Bool) -> Unit noraise]
pub(open) trait Upgraded { fn take_conn(Self) -> (&Conn, Bytes)? }
pub let upgraded : @mttp_core.AttributeKey[&Upgraded]
// gaato/mttp_core/ws: a backend that has a session already (Router, JS hosts, HTTP/2 later)
pub let ws_session : @mttp_core.AttributeKey[&Session]

// endpoint: one definition, four uses
pub struct WsEndpoint[S, I, In, Out]                  // security, handshake inputs, client-to-server and server-to-client messages
```

| Limit | Default | Why |
|---|---|---|
| frame, message | 16 MiB each | as SSE events; tungstenite 16/64 MiB, ws 100 MiB, gorilla none: the smaller side |
| control payload | 125 bytes, fixed | RFC 6455 §5.5 |
| send wait | 30 s | a slow reader cannot hold a sender forever |
| close wait | 5 s | as `body_timeout_ms` |
| ping interval / answer | 30 s / 10 s, can be off | below the 60 s idle cutoff of common load balancers |
| pending Pongs | the latest one | a Ping flood takes no memory |
| empty frames in a row | 1024 | as the JS host's empty-chunk bound |
| decompressed message | the message bound, its own ledger row | wire and decoded bytes are bounded apart (§5.2) |
| permessage-deflate | off; window 15 required; no context takeover offered | gaato/deflate has a fixed 32 KiB window; constant memory per connection |

The connection hand-over keys and `Upgraded` live in `rt` because `rt` depends on the root, so the root cannot name `Conn`; the session key lives in `ws` to avoid the same dependency cycle. The client takes its connection once and closes it to release the slot; the server joins its HTTP reader before invoking the callback and retains admission until return, with shutdown reported by the probe.

`recv` retains parser/assembly state and committed messages across cancellation; its control writes use `rt.Coordination.protect` bounded by `min(send_timeout_ms, close_timeout_ms)` (5 s by default), including FIFO wait. Control frames are at most 131 bytes, so a cancelled receiver joining a protected Pong or Close reply need not wait the full data-send deadline. Expiry closes the Conn independently of caller cancellation; `abort()` from another task closes it immediately and wakes the protected write, so no partial reply remains on a reusable connection (owner decision, 2026-11-15).
The answer wait starts after the Ping write completes, since the peer cannot answer an incomplete frame; a byte received during that write already establishes life.

Not done: a frame-level API (a JS host's WebSocket exposes messages only), and extensions per frame. Forecloses: a Backend wrapper that drops response attributes turns an upgrade into "101 without a session" at run time, so `check_backend_contract` gains a test that attributes pass.

## 5. Cross-cutting concerns

### 5.1 Error taxonomy

| Error | Package | Raised or returned by | Meaning / handling |
|---|---|---|---|
| `TransportError(kind~, phase~, detail~)`, `#non_exhaustive Kind` | http root | Backend::send, BodyStream::read_some, rt ports, engines, wrappers, the Client's deadlines, SseParser, a second take of a stream body; passed to server `on_error` | No usable response, the bytes did not move, or a policy refused (sttp SttpClientException). `is_unsent` gates resends. |
| `UrlError` | http root | `Url::parse`, `percent_decode` | Engines map it to `Kind::Invalid`, phase Pool (unsent). |
| `ResponseFailure::{UnexpectedStatus, Deserialization}` | client | built-in readers, as a **value** | A response we did not want (sttp ResponseException). Diagnostic bodies capped at 1 MiB. |
| `InvalidRequest(message~)` | client | facade encoders, `Endpoint::request` | The request could not be built and was never sent. |
| `MultipartError` | multipart | `body`, `encode_segments_fresh`, generated multipart `*_request` | Raised before anything is sent. |
| any user error | readers (`map`), callbacks | user code | Keeps its identity; never converted. |
| `DecodeFailure(kind~, message~)` / `InputErrors` | schema / endpoint | decoders | Mapped to 400/401/413/415 by the decode-failure table. |
| `UnsupportedPattern` | schema | `pattern(ecma)` | Refused when the validator is built. |
| declared `E` | endpoint | handlers and `authenticate`, as `Err(e)` **values** | Encoded as its declared variant; the client returns the same value in the inner `Result`. |
| `DefinitionError` | endpoint | Router::new, to_openapi, `verify` | Bad definitions are refused at construction. |
| `h1.ParseError(kind~, detail~)` | h1 | codec | 431, 400 or 501, with close. |
| `ServerConfigError` | h1server | `ServerLimits::validate` | Invalid limits, before any connection is served. |
| `ListenError::{Config, Bind, Accept}` | mttp/server | `serve` | Configuration and listening failures. |
| `DriverError(kind~, detail~)` | driver | `run_sync`, `Driver::run`, `step` | The computation needed a real event source, deadlocked or could not unwind. |
| `NoQuiescence(rounds~)` | mttp/runtime | `VirtualClock::settle` and friends | The simulated tasks never settled. |

Cancellation is never converted into another error, and no test asserts on `detail` text, which differs across targets.

### 5.2 Resource bounds

All byte limits are `Int` (≤ 2 GiB); lengths are `Int64`. Wire and decoded bytes are separate bounds with separate RESOURCE_BOUNDS rows (`bounds_check`, §5.13).

| Bound | Default | On overflow |
|---|---|---|
| Buffered client body, **wire** bytes (engine, `Exchange(max_bytes)`, min with `ClientConfig.max_body_bytes`) | the Client's `max_body_bytes` | `TooLarge`, phase Body, at the crossing chunk; the connection is discarded |
| Buffered client body, **decoded** bytes (mttp Client reader) | 64 MiB | `TooLarge`, phase Body, at the crossing chunk |
| Decoder output per pull | 64 KiB per stage | returned in slices; never eagerly decoded |
| Content codings | ≤ 5 stages; windows: DEFLATE 32 KiB, Brotli ≤ 16 MiB, zstd ≤ 8 MiB | Protocol |
| Diagnostic body in `UnexpectedStatus` | 1 MiB | truncated for the failure value only |
| SSE event | 16 MiB | `TooLarge(limit)`, phase Body |
| Line reader | 1 MiB | `TooLarge(limit)`, phase Body |
| Head, both engines (`h1.Limits`) | 16 KiB incl. CRLF, 100 fields | 431 + close (server); `Protocol`/`TooLarge`, phase Head (client) |
| Chunk-size line / trailers | 4 KiB / 16 KiB, 100 fields | 400 + close (server); phase Body (client) |
| CONNECT answer | `h1.Limits` | refused in phase Dial before TLS |
| CL+TE, duplicate or invalid CL | rejected | 400 + close |
| Redirect hops | 10 | `TooManyRedirects`; each 3xx body closed unread |
| Cookies | 50 per domain, 3000 total, 4096 B, 400 days | dropped per RFC 6265 |
| Retries | per policy and `total_ms` | stop with StopReason |
| Server-specified waits (rate limits, Retry-After) | 1 hour | clamped |
| Idle pool | 256 total, 4 per origin, 10 s | closed |
| Active client connections | unset; caps below 1 count as 1 | queued until a slot, Pool timeout, cancellation or close |
| Socket reads and writes | 64 KiB | sliced |
| Server request body | `min(adapter ceiling, endpoint override or router default)`; 1 MiB each | 413 + `Connection: close` |
| Server header / body timeout | 5 s / 5 s; optional handler deadline; 10 s drain | 408/504 + close |
| Server connections | 256 | not accepted until a slot frees |
| Drain of an unread body | 64 KiB | close instead |
| Query pairs / path segments | 256 / 64 | 400 / 404 |
| Issues collected per request | 100 | truncated with a marker |
| JSON nesting, recursive codecs | 128 / 128 | Malformed / depth issue |
| JS upload buffer / delivery slice / empty host chunks | 16 MiB / 64 KiB / 1024 | refused |
| Lambda buffering | 1 MiB in / 4 MiB out | refused / reader cancelled |
| Digest challenge / nonce origins | 16 KiB / 16 | 401 returned unchanged / oldest evicted |
| Driver steps / unwind rounds | 100 000 000 / 8 | `NoQuiescence` / `UnwindIncomplete` |

The old "client response head unbounded" row (F63, risk 20) is gone: the h1client engine parses responses with `h1`.

### 5.3 Time and randomness

Every policy takes `&@rt.Clock`, and where needed `&@rt.Timer`, `&@rt.Gate` and `random : () -> Double`: the Client loop, CookieJar, WindowLimiter, the multipart boundary, access logs and both engines. Portable tests use `@sim` doubles under `@driver.run_sync`; runtime tests use gaato/mttp's VirtualClock.

### 5.4 Streaming, SSE and WebSockets

- **One direction: pull.** Bodies are pull `BodyStream`s in both directions, so the CONTRACT rules and the conformance harness stay single.
- **Server SSE.** A handler returns an `EventStream[T]` through `sse_out` (JSON data) or `sse_body_out` (any body codec's text, such as HTML for htmx); the endpoint encodes it as a stream; the adapter writes it with backpressure; Router-as-Backend passes it through unbuffered. The stream opens with an SSE comment, because every server (ours, the fetch adapter, a host's) pulls a stream's first piece before writing the head, so that a producer failing at once still gets a 500; without it an idle stream has no head, and a host cannot attach shutdown handling to it.
- **No push bodies.** A producer-style handler bridges through a runtime queue in the application.
- **Client SSE.** `as_sse` with a `stop` predicate for sentinels such as OpenAI's `data: [DONE]`.
- **WebSockets** (§4.13): the HTTP/1.1 engines hand the connection over on a 101 through response attributes: the client accepts a 101 only to a request that asked for an upgrade, and passes the connection with the bytes read past the head; the server writes a 101 only for a response that carries an upgrade and a request that asked for one, then leaves its HTTP loop and keeps the connection's slot until the session ends, sending Close 1001 at shutdown. A `Session` is message-level, so it has an implementation over a byte connection and one over a JS host's WebSocket. Router-as-Backend runs the server callback over a byte pair with 64 KiB per-direction backpressure and returns a client-role `session_over_conn` under `ws.ws_session`, so the real codec runs end to end; other attributes remain isolated.

### 5.5 Target matrix

| Unit | wasm-gc | wasm | js | native |
|---|---|---|---|---|
| all of gaato/mttp_core (incl. engines; async tests via `run_sync`) | ✓ | ✓ | ✓ | ✓ |
| all of gaato/mttp_core, gaato/mttp_digest | ✓ | ✓ | ✓ | ✓ |
| mttp/codings | – | ✓ | ✓ | ✓ |
| mttp/runtime, backend | – | ✓ (moonrun) | ✓ (request bodies buffered, ≤ 16 MiB) | ✓ |
| mttp/conn, server | – | ✓ | – | ✓ |
| mttp/fetch, hosts | – | – | ✓ | – |

CI lists packages per target and **asserts the test count per package and target** (F16). gaato/mttp_core must produce the same mbti on all four targets.

### 5.6 Churn policy

- **Toolchain.** Pinned to 1.0.0-rc2+ca74ebe6d (`moonbit-version`). The RC and nightly canaries compile and test the Driver. At the RC2 pin the four signatures in `driver/intrinsics.mbt` still match core's `async_primitive.mbt`. The 0.10.22 canary checks the previous implementation.
- **Warnings.** `moon check --deny-warn` on all targets. Async-typed parameters take arrow lambdas (F6, F54); the driver package sets `-unused_async`.
- **Deprecated forms** the toolchain warns about (`#derive`, `clamped_view`, `Map([])`, `Json(v)`, `to_owned`, Debug instead of Show) are fixed at once, and the generators emit the new forms.
- **Snapshots.** mbti per package and target; diffs are reviewed in every PR.
- **Containment.** Runtime API churn stays in gaato/mttp (its `internal/` adapters). Intrinsic churn stays in one file of `driver`.
- **Evolution rules.**
  - **(a) Enums.** `#non_exhaustive` on Body, Method, Kind, Phase, BodyTiming, `@retry.Decision`, ResponseFailure, DecodeKind, AuthScheme, Location, FailureStage, h1 Framing, ParseKind, Version, Trust, DriverErrorKind, and any later enum that may grow.
  - **(b) Structs.** Downstream code builds `pub(all)` structs through `::new`/`::default()` plus record update. Field sets frozen at release: Request, Response, RequestHead, ResponseHead, SendOptions, RetryContext, RetryPolicy, RedirectConfig, Attempt, Reply, SseEvent, SseMeta, SseItem, multipart Part, RetryRule and its records, GlobalWindow, Pace, RateLimitState, Page, h1 Limits, ClientConfig, ServerLimits, DispatchContext, FailureContext, DefinitionProblem, InputFailure, Schema, Issue, ServerOptions, apispec records.
  - **Read-only instead of frozen.** ParsedRequest, ParsedResponse, Decoded, Atom, VariantDoc and EndpointDoc are read-only `pub`, so they can grow.
  - **(c) Suberrors.** A suberror that may grow takes the kind form: TransportError, DecodeFailure, ParseError, DriverError. Every other suberror is frozen at release: InvalidRequest, MultipartError, UnsupportedPattern, InputErrors, DefinitionError, ServerConfigError, ListenError, NoQuiescence.
  - **Opaque structs.** `Out`, `Variant`, `ResponsePlan`, `RequestPlan`, `Input`, `Staged`, `RequestSink`, the engines' `Client` and the Driver can change internally without breaking.

### 5.7 Testing and conformance

| Suite | Where | What |
|---|---|---|
| In-package | every gaato/mttp_core package | plain tests through `run_sync` on all 4 targets |
| Engines over sim | `h1client`, `h1server` | Pool, slots, deadlines, proxy, CONNECT/TLS event order, early responses, half-close, peer failure, 1/17/65536-byte fragmentation, hostile heads and chunk lines, slow headers, floods, drain, 100-continue, disconnect cancellation — on all 4 targets. PR #2 checked most of this only over sockets (53 client and 31 server tests against 5 and 6 portable ones); the rebuild moves them onto sim + Driver. |
| Contracts | `sim` checkers | Conn, Coordination, BodyStream and Backend contracts, run against the sim doubles and against gaato/mttp's adapters |
| Cross-layer gate | `conformance` | definition package → Router → `Endpoint::call` through `Client`; 200/400/401/403/404/405/413/415/500, retries, SSE, `when_endpoint`, OpenAPI |
| Corpora | `conformance` | SSE, http-state cookies, WPT URL, form decoding, router path matching, **h1 smuggling and split-read corpus**, ECMA pattern translation, `$ref` resolution |
| Sockets | gaato/mttp packages (native, wasm) | loopback, verified and nested TLS, proxy, coding and upload suites; listener; adversarial probes against `serve` |
| JS | gaato/mttp (js) | Node host-shim tests, Lambda empty-body POST, `scripts/browser_gate.mbtx` |
| End to end | `examples` | `get` (status, headers, gzip and br bodies on native and wasm), `serve` with curl (keep-alive 200; 20 KiB header → 431; CL+TE → 400), `fetch` |
| Release | CI | `--deny-warn` on all targets; resolver gate; per-target test counts; mbti equality; coverage ledger |
| Interop | `interop` (daily, canary.yml) | The client against nginx, Caddy and Apache over HTTP/1.1 and TLS, native and js under Node, Bun and Deno; the server under curl, Go, httpx, Node, Bun, Deno and raw-socket smuggling probes, directly and behind the three as reverse proxies. Images pinned by digest; expectations and known third-party quirks in `interop/cases.tsv` |

### 5.8 Versioning and release

The rows on gaato/mttp 0.5 and 0.6 below date from the 2026-11-08 rebuild, when gaato/http was the lower layer, and keep the names of their time; the modules now are gaato/mttp_core, gaato/mttp and gaato/mttp_digest (§0.0). Facts the rules rest on (F26–F33): moon selects, per module, the **highest of the declared minimums**. moon.mod accepts only plain `X.Y.Z` minimums. All 0.x and 1.x versions share one compatibility set; only a new path (`/v2`) can coexist. Deprecation is module-wide and advisory, and does not affect selection; there is no per-version yank. Workspace members override requirements.

| Rule | Why |
|---|---|
| A patch or security fix reaches dependents only when they raise their minimum. Every gaato dependent raises it in the same train. | MVS never upgrades on its own (F26). |
| **Flag-day rule for gaato/mttp 0.6.** It is published in the same release train as the SDK re-releases (openai, anthropic, github) and their consumers, never ahead of them. openai, anthropic, github and sdk-runtime depend only on gaato/mttp 0.5, and 0.5 and 0.6 are one compatibility set: once anything in a graph requires 0.6, every 0.5-only library in it breaks. | One compatibility set (F28). |
| No breaking 0.x release is "contained". A later breaking gaato/mttp minor is a new flag day for every module that imports it. | F28 |
| **Old-stack graphs are frozen.** Graphs that hold gaato/mttp ≤ 0.5, mttp_async ≤ 0.5, sdk-runtime, requesto ≤ 0.2 or discord ≤ 0.13 get no further releases on those lines; they keep resolving as they do today and cannot be combined with the new stack. | §0.1 (G-06 option (b)); F35 |
| mttp and mttp_async are versioned independently. They share only gaato/mttp, so neither needs the other's minor (the F29 hazard is gone). | Principle 8 (b) |
| `gaato/mttp/v2` and `gaato/mttp/v2` are the escape hatches. | Only a new path coexists (F28). |
| **Resolver gate:** each published module is resolved and built from a scratch consumer outside moon.work; the gate also checks that using an experimental package from outside requires the opt-in. A version is bumped whenever moon.mod imports change. | Workspace members hide real resolutions (F30). |
| Deprecate a module only after its last gaato dependent moved; publish nothing to it afterwards. gaato/mttp and mttp_async are **not** deprecated: their 0.6 is the future of the same path. | F27 |
| No moon.mod lists `gaato/mttp-gen`. | F51 |
| **A release is a tag.** Pushing `<module>-v<version>` (a release module of `scripts/modules.tsv`, at its moon.mod version, on a commit of main) is the owner's approval: `.github/workflows/release.yml` runs the full gates, then `scripts/release.mbtx publish <module>` publishes that module alone, built outside the workspace, and the workflow creates the GitHub Release from the module's CHANGELOG section. A real publish needs `MTTP_RELEASE_TAG` to name that tag, which only the workflow sets. A module is tagged after the versions it imports are published. | Every publish has passed the full gates on the tagged commit, and its run records them; a dependency resolves from the registry as it will for a consumer (F30). |

### 5.9 Naming

| Rule | Reason |
|---|---|
| The field is `meth` | `method` is reserved and warns |
| `input`/`output`/`security`/`errors` builders | `in` is a keyword |
| `ignore_body`, never `ignore` | shadows the prelude |
| `router` (not `server`) in gaato/mttp_core; `endpoint/testkit` (not `testing`); `jsonkit` (not `json`); `sim` (not `testing`) in gaato/mttp_core | duplicate package aliases warn |
| `@h1client.Client` vs `@client.Client` | different layers; always used through their aliases |
| `Reply[T]`, `@retry.AttemptOutcome` | avoid a second Response and a third Outcome |
| Rename `moonbitlang/core/async/http` (for example `@corehttp`) wherever it meets the root `@http` | equal default aliases (§3.2) |
| No "tapir" or "sttp" names in the API | the family is mttp |

### 5.10 Mechanisms removed

| Removed | Replacement |
|---|---|
| `RequestOptions` (`timeout_ms`, `body_deadline`, `read_idle_ms`, `max_body_bytes`, `follow_redirects`, `max_redirects`, `decompress`) | `@mttp_core.SendOptions { timeout_ms, body : BodyTiming }`; the Client's `timeout_ms`/`max_body_bytes`/`read_idle_ms`; redirect knobs → `RedirectConfig` on FollowRedirects plus the per-request `redirect_limit` attribute; `decompress` → the `@codings.Decompress` wrapper |
| `ServeError` (a struct passed to `on_error`) | `@mttp_core.TransportError` |
| `ServerConfigError::{Bind, Accept}` | `@server.ListenError::{Bind, Accept}`; configuration problems as `ListenError::Config` |
| `serve(compression?)`, `serve_conn(compression?)` | `@codings.compress(handler)` |
| `H1Backend` in `mttp-net/backend` and `mttp-net/h1/client` (duplicates of the engine), `mttp-net/h1`, `mttp-net/h1/client`, `mttp-net/h1/server` | `@h1client.Client`, `@h1server`; `AsyncBackend` as the one I/O backend |
| `mttp-net/quick`, `client.quick_request`, root `new_client` (mttp-net) and the empty root `gaato/mttp_core` facade | none in the family; `moonbitlang/core/async/http` for trusted throwaway use (§0.1) |
| `testing.run_sync`, `testing/driver`, `testing/conn`, `testing/feed`, `testing/gen`, `clock/fake` | `@driver`, `@sim` |
| `@client.Backend`, `@model`, `@clock`, `@conn` | `@mttp_core.Backend`, `@http`, `@rt` |
| Vendor retry presets in the core (`stainless`) | the SDK that needs them |
| Header-only idempotency (`Idempotency-Key`) | method or `replay_safe` |
| Exception-first readers (`ResponseAs` raising `ResponseError`), `classify` for declared errors | Result readers with `ResponseFailure`; declared errors as values |
| From the 2026-10-24 drafts (still removed) | `PartialRequest`, `RequestBuilder`, `basic_request`, `WebSocketRequest`; Policy-as-value; `layer`; `as_*_always`, `as_either`; `ReadMode`; `ServerBody::Push`, `EventStream::from_producer`; `ServerResponse`, `Outcome`; `RouteError`, `EndpointDefinitionError`; five body-limit knobs; Workers-shaped `fetch_handler`; `serve_result`; `RecordingBackend`; ChallengeAuth/Digest in the core; the gaato/clock and gaato/jsonkit modules; the forward 0.5.1 shim; DeadlineTransport |

### 5.11 Layers inside the engines

| Layer | Owns | Examples |
|---|---|---|
| Pure decisions | Immutable snapshots, persistent collections, returned effect descriptions | retry and redirect plans; admission counts and queued ids; idle-pool metadata; peer EOF/failure; listener shutdown |
| Local parsing and orchestration | One reader's mutable buffers and cursors; interpretation of decisions against injected ports | h1 decoders, request/response bodies, the h1client and h1server engines |
| Runtime adapters | TCP/TLS, time, scheduling, resource handles, wait/wake/close/cancel | TcpDialer, RuntimeCoordination, ClockTimer, the listener |

Binding rules:

- `internal/control` contains no sockets, tasks, waiters, callbacks, async functions, `mut` fields or `Ref`s (gate). Each transition returns a new state and leaves old states usable; persistent HashMap/Vector updates avoid copying a whole pool per event.
- Adapters keep a separate id-to-resource table and **commit a transition before interpreting its actions** (close, cancel, wake). Local builders never escape into states.
- The engines are portable orchestration, not pure functions: they call Conn, Dialer, Clock, Timer and Coordination. Parsers still mutate private buffers, because a persistent buffer per input byte would cost more without strengthening the ownership contract.
- Retry and redirect planning consume snapshots (RequestHead plus explicit idempotency and replayability). `RetryContext::capture` reads the live request facts once, at the application boundary, so a later acquisition or closure of a stream cannot change a captured decision. Body reuse and closure happen outside the planner. Capturing availability never authorizes resending a stream: the Client still needs a body factory.
- The transitions of `internal/control` (admission, pool metadata, peer EOF/failure, listener lifecycle) return new persistent states and effect descriptions; old snapshots stay valid. Connections, tasks, waiters and notifications belong to the engines and adapters and never appear in those states. Decoder buffers and body cursors stay locally mutable, owned by a single exchange or reader.

### 5.12 Expected failure modes and their prevention

| Failure mode | Prevention by types and structure |
|---|---|
| Request smuggling (CL with TE, duplicate CL) | Both engines use the same `request_framing`/`response_framing`; `Smuggling` is 400 and close. Checked by the h1 conformance corpus. |
| Memory exhaustion (head, chunk line, trailers, body, decompression bomb) | Limits, ServerLimits and ClientConfig always carry default bounds. `Exchange(max_bytes~)` cannot be built without a limit. Decoding runs in 64 KiB pulls, and decoded bytes have their own bound (§5.2). |
| A non-idempotent request resent after it was sent | `Phase` drives `is_unsent`. Stale-connection repair resends only requests with a replayable body that are idempotent or marked `replay_safe`; the Client loop never resends a stream without a body factory. |
| Two runtimes linked into one process | Only gaato/mttp imports core/async; the gate forbids `moonbitlang/async` everywhere. |
| Experimental API leaking into the stable layer | `experimental: true`, list-form opt-in, and the gate's allow list. |
| Runtime types in a public API | An mbti grep gate over every module; ports are `@rt` traits. |
| Cancellation swallowed | Cancellation is a non-Error signal; contract tests run against the Driver and against mttp's runtime. |
| Connection or slot leaks | StreamBody is taken once; `close_if_unclaimed`; sim and the Driver count live connections and tasks at the end of each test. |
| An absent body confused with an empty one (two PR #2 review findings) | Framing decides `Body::Empty` versus `Stream`; the endpoint checks `Empty` first; the Lambda shim passes `undefined` for a missing body. |
| gaato/mttp_core and gaato/mttp drifting apart | gaato/mttp depends on gaato/mttp_core and re-exports its types; the resolver gate builds both, and gaato/mttp_digest, from outside the workspace in that order. |
| A toolchain changing the intrinsics | One intrinsics file; a canary diffs it against core's `async_primitive.mbt`. |

### 5.13 Gates

Module-level allowed imports live in `scripts/modules.tsv`; the gates read it, so adding a package is a data change.

| Gate | Checks |
|---|---|
| `architecture_gate` | gaato/mttp_core imports no module and no `core/async*` or `core/compress*` package, and contains no `extern` and no `async test`. gaato/mttp_digest imports only gaato/mttp_core, moonbitlang/x and core; gaato/mttp only gaato/mttp_core, core and the codec modules. The engines never import codings. `moonbitlang/async` is forbidden everywhere. `internal/control` has no `async fn`, `mut` or `Ref`. `allow-experimental-packages` is always a list. |
| `runtime_gates` | No public mbti of any module names a runtime type. gaato/mttp_core produces identical mbti on all four targets. Test counts per package and target are pinned. |
| `test_layout` | `%async` appears only in `mttp_core/src/driver/intrinsics.mbt`. No production package imports `driver`, `sim` or `testing`. |
| `bounds_check` | Every RESOURCE_BOUNDS row names an existing test; wire and decoded bytes are separate rows. |
| `resolver_gate` | The library modules resolve and build from a scratch consumer outside moon.work; an experimental package needs the consumer's opt-in. |
| `type_contracts` | Compile-fail fixtures from an external package: a Streaming endpoint refuses a Buffered request; `as_both` refuses streaming readers. |
| `interop` (`scripts/gates.sh interop`, not in `full`) | Third-party implementations, not mttp's own, on the other end: each case passes, or fails as `interop/cases.tsv` records with the third party's reason. A container engine and the network make it a daily canary job rather than a PR gate. |

`scripts/*.mbtx` move to core/async's `fs` and shell APIs. A `.mbtx` script cannot set the experimental opt-in (front matter accepts `import` and `permission` only), so up to MoonBit 0.10.22 it ran with the experimental warning on stderr, which `scripts/gates.sh` filtered; later toolchains print none. The release helper is `scripts/release.mbtx` too (`bump`, `note`, `check`, `publish --dry-run` for every module, and `publish [--dry-run] <module>`, whose real publish runs only in the release workflow, §5.8); only `gates.sh` stays bash, because it runs `moon` itself on every toolchain including nightly and runs npm. The shared `docs_audit.mbtx` was the last script on moonbitlang/async 0.22.5; it moved in every gaato repository on 2026-11-10, and the gate has no exemption left.
## 6. sttp/tapir concept map

| sttp / tapir concept | mttp home, or the reason it is omitted |
|---|---|
| sttp-model Uri, UriInterpolator | `@mttp_core.Url` (WPT parser) + string targets; `UriBuilder`/`UriPart` |
| Method, StatusCode, Header(s), MediaType, Request/ResponseMetadata | `@mttp_core.Method`, Int status + helpers, `Headers`, `MediaType`, `RequestHead`/`ResponseHead` |
| Part, ServerSentEvent, CookieWithMeta | `multipart`, `sse`, `cookie` |
| sttp-shared MonadError, F[_], Streams capability | omitted: direct-style async, one `BodyStream` |
| sttp-shared AttributeMap | `@mttp_core.Attributes` (typed keys) on Request and Response; no type-keyed map (no TypeId) |
| client4 PartialRequest / Request / RequestBuilder; basicRequest | `@mttp_core.Request` builders + `RequestPlan[T, M]` (`@client.request`, `get`, `post`); Client defaults replace the template value |
| quickRequest / simple client | omitted (§0.1); `moonbitlang/core/async/http` for trusted throwaway use |
| ResponseAs: asString, asJson, asEither, fromMetadata, ignore, asStream*, asBoth, asParams, asFile | `ResponsePlan` with a Buffered/Streaming mode: `as_string`, `as_json` (Result values), `ResponsePlan::reject`/`any_status`, `from_head`, `ignore_body`, `as_stream`, `as_both`, `as_form`; `as_file` later (gaato/mttp) |
| Backend / StreamBackend / SyncBackend | `@mttp_core.Backend` (always pull bodies; `BodyTiming` says buffered or streamed); no sync split |
| WebSocketBackend, WebSocketStub | later (§5.4) |
| RequestOptions, maxRedirects, redirectToGet | `@mttp_core.SendOptions` (set by the Client from its defaults and per-request overrides); `RedirectConfig` on FollowRedirects + the `redirect_limit` attribute |
| compressBody / compression | `@codings.Decompress` (client responses), opt-in `@codings.CompressRequests` (client requests; outside DigestScheme), `@codings.compress_request` (once up front), and `@codings.compress` (server) in gaato/mttp. Bytes stay replayable; streams opt in; a 415 with an excluding Accept-Encoding permits one replayable uncompressed resend. |
| SttpClientException / ResponseException | `TransportError` (raised) / `ResponseFailure` (a value) |
| FollowRedirectsBackend | `FollowRedirects` (final URL and history as response attributes) |
| DigestAuthenticationBackend | `gaato/mttp_digest` (`DigestScheme`) |
| ResolveRelativeUrisBackend | `Client` base_url (prefix join, not RFC 3986) |
| ListenerBackend, LoggingBackend, OTel/Prometheus | `Client` observer (per attempt) + `from_fn`; `on_attempt_start`, header redaction helper later |
| CachingBackend (C7) | `client/httpcache.HttpCache`: RFC 9111 private GET cache, HEAD reuse, lazy EOF storage, 304 validation and stale-if-error; Authorization partitions, bounded LRU, body bytes and Vary selections. Compose `AuthRefresh(HttpCache(Decompress(engine)))`. |
| RetryWhen, resilience | `RetryDecider` over the decoded outcome + `client/retry` + the Client loop |
| EitherBackend, TryBackend, MappedEffectBackend | omitted: they exist only for F[_] |
| BackendStub / RecordingBackend | `testing.BackendStub` (`sent` replaces RecordingBackend) |
| ToCurlConverter | `RequestPlan::to_curl` (Buffered plans) |
| Proxy (HTTP/SOCKS) | `h1client`: HTTP CONNECT only (TLS inside the tunnel via `ConnIo`) |
| tapir Endpoint, EndpointInput/Output/IO | `Endpoint`, `Input` (atoms + staged), `Out`/`Variant` |
| ParamConcat, `.in(a).in(b)` | set-once builders + map2..map8; nest pairs beyond 8; a derived input later |
| path DSL, paths (rest) | OpenAPI templates + typed `path`; `{name...}` + `paths(name)` [needs-prototype] |
| header / setCookie / statusCode outputs, emptyOutputAs | `and_header`, `fixed_header`, `and_status`, `set_cookie` |
| extractFromRequest, clientIp, queryParams, headers | `attribute(key)`, `client_ip`, `query_params()`, `headers()` |
| Codec, Schema, Validator, Schema.derived, SRef | `schema` package; `recursive`; mttp-gen later |
| oneOfUsingField / discriminator | `tagged` + `case_` (verified in `wf2/completeness/schema/src/fix/union.mbt`) |
| DecodeResult | raised `DecodeFailure`/`InputErrors` inside input decoding; client results as `Result[Result[O, E], ResponseFailure]` |
| oneOf / oneOfVariant | `one_of` + `Variant::contramap`; same status tried in order |
| oneOfBody, NotAcceptableInterceptor (406) | `Out::negotiated` uses `representation.negotiate_media`: Accept weights, then specificity and offer order; `Vary: Accept`, 406 for no acceptable offer, 400 for malformed/oversized Accept. `one_of` alone keeps ordered value selection. |
| serverLogic / serverSecurityLogic / PartialServerEndpoint | `serve` / `serve_public` with `Result`-returning handlers; no PartialServerEndpoint type |
| serverLogicRecoverErrors | `serve` (declared errors are `Err` values) |
| ServerInterpreter | `ServerEndpoint::dispatch` + `Router` (credentials-first deviation) |
| DecodeFailureHandler / RejectHandler / ExceptionHandler | `decode_failure` / `reject` / `on_unhandled` (returns a Response) |
| hideEndpointsWithAuth | `hide_endpoints_with_auth` preset (new) |
| RequestInterceptor / EndpointInterceptor, metrics | `Middleware` + the `route_template` response attribute; `on_body_end` later |
| CORS interceptor | `cors` middleware |
| SttpClientInterpreter | `Endpoint::request` / `call` / `call_with` |
| TapirStubInterpreter / sttp-stub4-server | `impl Backend for Router` + `testkit.when_endpoint` |
| EndpointVerifier | `testkit.verify` (= `check_definitions`) |
| OpenAPIDocsInterpreter / sttp-apispec / Comparator | `openapi.to_openapi` / `apispec` / comparator later |
| Examples, docs extensions, Input default, deprecated params, docs UIs (swagger, redoc) | later (SC-13) |
| auth.bearer/basic/apiKey; oauth2; openIdConnect | `bearer`, `signature_header`, basic, api keys; OAuth2/OIDC later |
| multipartBody (client and endpoint) | client: `@multipart.body`; endpoint: `stream_body_out` for replies, multipart input later |
| static files (files module) | `mttp/files.static_files`; `ranges=true` enables strong size/nanosecond-mtime ETags, RFC precondition order and single bytes ranges (206/416). Default keeps weak tags and whole files. |
| Conditional requests / Range / Accept | Pure `mttp_core/representation`: `Validators`, `evaluate_preconditions`, `not_modified`, `choose_range`, `content_range`, `range_not_satisfiable`, `negotiate_media`. Range: 1 KiB/100 ranges, multiple/unknown/malformed/overflow selects Full; Accept: 16 KiB/128 items, overflow raises Invalid in Head. No multipart ranges or language/charset negotiation. |
| streamBody / serverSentEventsBody / webSocketBody | `stream_body` / `sse_out` + `EventStream` / later |
| server backends (netty, jdkhttp), serverless | `mttp/server` (over `h1server`), `mttp/fetch` + `hosts` (Workers, Fastly, Vercel, Deno, Bun, Lambda URLs); `h1server.serve_conn` for any other runtime |
| openapi-codegen | mbt-sdk tools/gen (Python) |
| AsyncAPI | omitted for now **[needs-user-input]** |
| per-integration modules (zio, cats, circe, ...) | omitted: one runtime, one JSON |


## 7. Implementation plan

The tiers of the 2026-10-24 design (v0.1 client half, v0.2 requesto parity, v0.3 experimental endpoint layer, v0.4 OpenAPI) were all implemented on PR #2 and stay in scope; what changes is the module layout and the order of review. "Later, on demand" stays as it was: WebSockets, a multipart reader and endpoint multipart input, static files, 406 negotiation, OAuth2/OIDC, a docs UI, a caching backend, request compression, file bodies, mttp-gen, a public sync client half, HTTP/2, AsyncAPI.

### 7.1 The PR stack

Each PR branches from the previous one, stays at about 5k changed lines or fewer, and passes `scripts/gates.sh full` on its own. A PR merges after its gates pass and its Codex review findings are resolved. "Bounds" lists the RESOURCE_BOUNDS rows the PR must register, each naming a test that drives the structure to its limit and one past it.

| # | Scope | Bounds to register |
|---|---|---|
| 1 | This design, CONTRACT.md | — |
| 2 | Workspace and gates: `moon.work` (http, http-async, mttp, mttp_digest, conformance, examples), module skeletons, scripts ported to core/async, `scripts/modules.tsv`, CI and release for four modules, the experimental opt-in probe; empty RESOURCE_BOUNDS.md and TEST_COVERAGE.md skeletons so `bounds_check` runs from the start | — |
| 3 | `http/rt`, `http/driver`, `http/sim` | Driver steps per run, unwind rounds, timer callbacks per run, cleanup steps per round; generator size clamps |
| 4 | `http` root vocabulary, `Backend`, `SendOptions`/`BodyTiming` | `read_bounded`; StreamBody declared length; `form_urldecode` pairs (256) |
| 5 | `http/h1` with the struct API and the smuggling and split-read corpus | head bytes and fields (16 KiB, 100); chunk-size line (4 KiB); trailer bytes and fields (16 KiB, 100) |
| 6 | `http/internal/control` and the h1client core (pool, slots, wire, body, deadlines) with sim tests | idle pool (256 total, 4 per origin, 10 s) and origin index; active-connection caps and queued waiters; 64 KiB reads and writes; buffered **wire** bytes (`Exchange.max_bytes`, `ClientConfig.max_body_bytes`); response head/chunk/trailer ingestion through `h1.Limits` |
| 7 | h1client proxy, CONNECT, NO_PROXY, uploads and early responses | CONNECT answer ingestion; TLS layers (one origin, at most one proxy) |
| 8 | `http/h1server`, `ServerLimits`, hostile-input tests over sim (slow heads, floods, drain, 100-continue, disconnect cancellation) | server heads (16 KiB) and accepted connections (256); read-ahead and 64 KiB writes; drain (64 KiB); header/body/handler/drain durations; adapter body ceiling (1 MiB) |
| 9 | mttp `jsonkit`, `sse`, `multipart`, `cookie`, `internal` | SSE event (16 MiB); cookie entries (50/3000), name/value and attribute bytes (4096/1024), lifetime (400 days); multipart boundary scan |
| 10 | mttp `client` (loop, wrappers, `from_fn`, Retry-After and Link), `client/retry`, `testing` | buffered **decoded** bytes (64 MiB); diagnostic excerpt (1 MiB); line reader (1 MiB); call duration (`timeout_ms`, `total_ms`) |
| 11 | mttp `client/ratelimit`, `client/cookies`, FollowRedirects config, Paginator | redirect hops (10); server-specified waits (1 hour); paginator collection; rate-limit state sweeps (rate × lifetime row) |
| 12 | mttp `schema` | JSON nesting (128); recursive codec depth (128); pattern compilation limits; union cases (1–64); form pairs |
| 13 | mttp `endpoint` + `endpoint/testkit`, with the `Body::Empty`-first fix and its regression test | endpoint body limit (1 MiB); query pairs (256); reported issues (100) |
| 14 | mttp `router`, `apispec`, `openapi` | path segments (64); OpenAPI traversal (128 edges, 100 000 nodes) |
| 15 | http-async `runtime` (+ VirtualClock), `conn` and socketconn, `codings` with `Decompress` and `compress` | decoder stages (5); decoded output per pull (64 KiB); codec windows; encoder output per pull (64 KiB); Accept-Encoding negotiation (16 KiB, 128 entries); VirtualClock `settle` rounds |
| 16 | http-async `backend` (native, wasm, js), socket integration tests, `examples/get` | JS upload buffer (16 MiB); JS delivery slices (64 KiB) and empty host chunks (1024) |
| 17 | http-async `server`, `fetch`, `hosts` with the Lambda empty-body fix (`undefined` when the event has no body); `examples/serve`, `examples/fetch` | fetch request body (1 MiB); fetch delivered chunks and empty-input budget; Lambda buffering (1 MiB / 4 MiB) |
| 18 | `mttp_digest`, `conformance`, `benchmarks`, the coverage ledger, `release.mbtx check` dry runs for all four modules | Digest challenge (16 KiB) and nonce origins (16) |

TEST_COVERAGE.md rows (uncovered lines with their reason) are added by each PR for its own packages; PR 18 closes the ledger with the full native coverage run.

### 7.2 Per-component decisions

| Component | Decision | Reason |
|---|---|---|
| model → http root | move | 68 tests and the WPT URL conformance suite pass on 4 targets |
| h1 codec | refactor | Strict syntax handling is right, but a tuple API does not suit a stable layer, and 13 tests are thin: add a smuggling and split-read conformance corpus |
| conn, clock, driver, sim family | move | Small, contracts already in CONTRACT.md; the intrinsics exist in 0.10.20 |
| internal/control | move | Pure, with property tests |
| h1client, h1server | refactor and **rewrite the tests** | The logic is mature, but most behaviour was checked only by socket tests (53 and 31) against 5 and 6 portable ones; move them onto sim + Driver so they run on 4 targets |
| mttp-net/h1, h1/client, h1/server, H1Backend duplicates, root facade, quick | delete | Duplicates, or replaced |
| mttp/client | refactor | Backend and SendOptions move to gaato/http |
| other mttp packages | move | Only the `@model` → `@http` import changes |
| endpoint | move + fix | Review finding: check `Empty` before reading (`endpoint/input.mbt`) |
| runtime (AsyncClock and the rest) | rewrite | Small, with a contract and 20 tests |
| VirtualClock | port | discord uses it at about 230 sites |
| TcpDialer, socketconn | rewrite | The old `@io.Reader`/`Writer` they used are gone in core/async |
| server listener | rewrite | 226 lines; keep its tests |
| codings | refactor + add the wrappers | Keep the 32 core tests |
| fetch, hosts | port + fix | Port to core's js_async; review finding: `hosts/lambda.mjs` must pass `undefined` when there is no body |
| mttp_digest | keep | — |

## 8. Migration and release

### 8.1 Consumer migration

Done inside the approved plan, in isolated migration worktrees (`/var/tmp/mttp-handoff-20261025/*-migration`); the consumers' own working copies are not touched.

| Consumer | Change |
|---|---|
| **mbt-sdk** | The generator targets `@http` (gaato/http 0.6) and `@client` (§4.12). openai, anthropic and github move; each SDK owns its vendor retry preset (`stainless` for openai and anthropic). sdk-runtime is retired. The `mbt-sdk/http` and `http-async` directories are removed once nothing uses them. |
| **codex-protocol** | `@sdkjson` → `gaato/mttp/jsonkit`. |
| **jsonrpc-async, codex-app-server** | Onto core/async; apply principle 9 if their APIs should survive (they expose `TaskGroup` and reader/writer types today). |
| **discord** | `ListenError`; `@server.serve` for the interactions listener; VirtualClock from http-async; the experimental opt-in for h1server/h1client users; `@http.Method` replaces moonbitlang/async's `RequestMethod`; see the table below. |
| **discord_voice, discord-cli** | Re-released on the new discord and core/async. |
| **kbbi, nekosama, profile-readme** | Onto mttp + http-async. |
| **requesto** | Last release: deprecation notice and a feature-by-feature migration map (without `quick`, which no longer exists). |

gaato/http 0.5 → gaato/http 0.6 + gaato/mttp:

| gaato/http 0.5 | Now |
|---|---|
| `Request{http_method : String, ..}` (mutable headers), `Response{.., body : Bytes}` | `@http.Request{meth : Method, ..}` (immutable headers, attributes), `@http.Response` with a pull `Body`; buffered reads through `@client.as_bytes()` |
| Url, UrlError, ipv6, utf8, percent/form/date helpers, `is_idempotent`, `append_query`, `retry_after_ms`, `parse_link_next` | `@http` (is_idempotent no longer trusts a header alone) |
| Body / StreamBody / BodyStream / TakenStream | `@http.Body` / `StreamBody` / `BodyStream` (take-once inside StreamBody) |
| Transport (send, send_stream), Middleware, send_with | `@http.Backend` (one send + SendOptions), wrappers, `@client.from_fn` |
| follow_redirects, RedirectHop, plan_redirect | `@client.FollowRedirects` + `RedirectConfig` |
| HttpError, RedirectError, Phase | `@http.TransportError(kind, phase, detail)` |
| clock, sync, random | `@rt` (same names, new trait identity) |
| mock.FakeClock / FakeTransport | `@sim.FakeClock` / `@testing.BackendStub` |
| cookie, multipart, retry, sse | `@cookie` + `@client/cookies`, `@multipart`, `@client/retry`, `@sse` + `as_sse` (all in mttp) |

gaato/http-async 0.5 → 0.6:

| 0.5 | 0.6 |
|---|---|
| AsyncTransport (send / send_stream) | `@backend.AsyncBackend` (one type for native, wasm and js) |
| DeadlineTransport | dropped: `timeout_ms` + Client `total_ms` |
| AsyncClock, ClockTimer, SemaphoreGate, with_timeout_opt; mock.VirtualClock, NoQuiescence | `@runtime`, same constructor forms |
| content_coding / content_decoder | `@codings` (+ `Decompress`, `compress`) |

gaato/sdk-runtime → gaato/mttp/client:

| sdk-runtime | mttp |
|---|---|
| `Client::new(transport, clock, base_url, default_headers, auth, retry, limiter, middleware, observer, random, timeouts)` | `@client.Client::new(backend, clock, base_url?, headers?, timeout_ms?, max_body_bytes?, read_idle_ms?, timer?, retry?, limiter?, total_ms?, observer?, random?)`; auth becomes a default header; middleware a Backend wrapper |
| `Timeouts{timer, attempt_ms, total_ms}` | `timer?`, `timeout_ms?`, `total_ms?` with the rules of §4.4 |
| send / send_json / send_stream; accept hook; body thunk | `RequestPlan::send` with `as_bytes` / `as_json` / `as_stream`; `ResponsePlan::map`/`map_ok`; `body_fn` |
| SdkError::Transport / Status / RateLimited / Decode / Config | `TransportError` (raised) / `ResponseFailure` values / `InvalidRequest` |
| RetryPolicy, RetryDecider, RetryContext; RateLimiter, WindowLimiter and friends; Paginator; json | `@client` (typed `decide_retry`), `@client/ratelimit`, `@client.Paginator` (Result-based), `@jsonkit` |

requesto 0.2 → mttp: `Response.url`/`history` from the `redirect_history` attribute; retries from the observer; Digest from `gaato/mttp_digest`; cookies from `client/cookies`; `steps`/`on_request`/`on_response` as Backend wrappers (they run per attempt) and the observer; MockTransport as BackendStub or Router-as-Backend; `sse(idle_timeout)` as `as_sse` + `read_idle_ms`; RequestoError as TransportError + ResponseFailure.

discord 0.13 → next:

| discord 0.13 | next |
|---|---|
| `http.Client(transport? : &@gaato/http.Transport)`; the sdk-runtime Client | `backend? : &@http.Backend`; `@client.Client` |
| `request_timeout_ms`, `max_connections`, `MAX_RESPONSE_BODY_BYTES` | Client `timeout_ms`; `ClientConfig.max_idle_per_origin`; Client `max_body_bytes` (+ the engine ceiling) |
| `DiscordHttpError::{Transport, Timeout}(phase~ : @gaato/http.Phase, ..)` | `phase~ : @http.Phase` (public break) |
| DiscordRetry over SdkError | a `decide_retry` function over `AttemptResult` |
| `REPLAY_SAFE_HEADER` + ClosedGate header stripping | `@http.replay_safe`; ClosedGate as a `from_fn` wrapper raising `Kind::Closed` |
| telemetry from `Attempt.body` | a per-call bounded excerpt recorded through an explicit private annotation |
| `pub using @ahttp {type RequestMethod}` | `@http.Method` |
| endpoint_http (stock parser) | a signed Endpoint served by `@server.serve` with discord's limits (1 MiB, 5 s, 5 s, 256) and `handler_timeout_ms = None` |
| JS facade and host adapters | `fetch_handler(handler)(req, background)` + the `hosts` shims |
| re-exported `ServerConfigError` with Bind | `ListenError`; qualified constructors rewritten |
| `@simclock.VirtualClock(..)`, `NoQuiescence` | `@runtime`, same constructor form |
| gateway websocket | discord's own, now on core/async |

### 8.2 Release train

**Every step below is an external operation and needs the owner's go-ahead at the time.** Nothing in §7.1 publishes. Since 2026-11-12 a module's go-ahead is pushing its release tag (§5.8).

1. Publish the four modules in one train: gaato/http 0.6.0, gaato/http-async 0.6.0, gaato/mttp 0.1.0, gaato/mttp_digest 0.1.0. Before that: resolver gate green, `release.mbtx check` dry runs green, and the SDK and discord migrations green against the candidates as workspace members.
2. Publish openai, anthropic and github in the same train or immediately after (flag-day rule, §5.8).
3. discord → discord_voice → discord-cli.
4. kbbi, nekosama, profile-readme.
5. requesto's last release.
6. `moon deprecate` sdk-runtime and requesto. Never gaato/http or http-async.

PR #2 is closed with a link to the stack when the stack is opened; its branch `ccr-eae554e2-r0xapl-u1` stays for reference.
## 9. Decision log

The log of 2026-10-24, with statuses updated by §0.1. Ids are kept so that §10, §11 and PR #2's history stay readable; the "Decision" column keeps its original wording, and the status says what replaced it.

| Id | Decision | Status | Rationale |
|---|---|---|---|
| M-01 | Modules: gaato/mttp (core only; incl. clock, clock/fake, jsonkit), gaato/mttp-net (all I/O), gaato/mttp-gen (tool, later). Existing gaato/http, http-async, sdk-runtime, requesto kept until Stage 6. | superseded: four modules, gaato/http 0.6 as the lower layer (§0.1, §3.1) | Module imports reach every consumer (F31); only external deps justify a module (R-12, S-02). |
| M-02 | clock and clock/fake are packages of gaato/mttp, with today's names and signatures. | superseded: the ports are `gaato/http/rt`, FakeClock is in `gaato/http/sim` (§3.2) | No non-HTTP consumer; consumers compile only imported packages (F18). |
| M-03 | jsonkit is `gaato/mttp/jsonkit`; alternatively it stays in mbt-sdk. | decided (§0) | Location only; the alias must not be `json`. |
| M-04 | mttp-net: backend, codings, runtime (v0.1); facade (v0.2); server, fetch (v0.3); files later; `internal/io`. No digest. Name mttp-net vs mttp-async. | superseded: `gaato/http-async` 0.6, no `quick` (§0.1, §3.3) | Digest's crypto dependency would reach every consumer; only requesto uses it (S-09). `internal/` keeps the bridges unimportable, as discord does. |
| M-05 | Runtime transition: signatures stay runtime-free; the switch is a flag day per application graph (Stage R), editing consumers' manifests. | decided: executed now on 0.10.20 (§0.1) | The runtimes cannot coexist (F35); async main/test needs the runtime in each consumer's manifest (F15, R-10). |
| M-06 | Exactly one facade at v0.2: requesto 0.3 (thin, no HTTP logic) or `mttp-net/quick` with requesto deprecated. | superseded: no facade (§0.1) | Neither has a consumer in the workspace (S-10). |
| M-07 | Digest and ChallengeAuth leave the core; requesto implements Digest itself if kept. | decided: Digest is `gaato/mttp_digest` | S-09. |
| M-08 | Monorepo with moon.work, plus the resolver gate, manifest-vs-index ledger, per-target test counts and paired-runtime mbti diff. | proposed | Workspace overrides hide real resolutions (F30). |
| M-09 | mttp ↔ mttp-net compatibility rule: option 1 (each mttp minor compiles the previous mttp-net minor) or option 2 (mttp-net patch per mttp minor). | resolved: mttp and http-async share only gaato/http (§0.1) | Lockstep cannot be enforced (F29, R-07). |
| M-10 | Reserve `gaato/mttp/v2` as the escape hatch. | decided; `gaato/http/v2` reserved too | Only a new path coexists (F28). |
| M-11 | Publish gate: mttp 0.1 and mttp-net 0.1 are published only after discord REST and openai pass against them as moon.work path members. | decided, extended to the four-module train (§8.2) | Under F28 every API fix found while porting would otherwise be a breaking 0.2. |
| E-01 | `TransportError(kind~, phase~, detail~)` with `#non_exhaustive Kind`; Int limits. | proposed | Extensible without breaking matches (F3); one integer type at every seam (I-14). |
| E-02 | `ResponseError` + `InvalidRequest`; SdkError dissolves; SDK signatures become open-raising. | superseded: `ResponseFailure` values; `InvalidRequest` kept (§4.4) | CM-12; sttp ResponseException. |
| E-03 | Declared errors: classify + per-variant codecs; same-status variants tried in order; no serve_result. | superseded: declared errors are `Result` values (§4.7) | Verified (SC-04); serve_result had no consumer (S-13). |
| C-01 | `Backend { send(Request, RequestOptions) -> Response raise TransportError; close }`; no WebSocketBackend. | superseded: `@http.Backend` with `SendOptions` (§4.2) | E4038 rules out polymorphic send (F1); WS deferred. |
| C-02 | Wrappers are Backend structs, or `from_fn`; no `layer`. | proposed | `layer` was one line over from_fn (S-04a). |
| C-03 | `ResponseAs{accept_head, reject, read, streaming}` with a public `ResponseAs::new`; `any_status`; buffered `from_head`; no `_always`/`as_either`. | superseded: ResponsePlan with modes and Result readers (§4.4) | Fixes call_with retries (I-03, verified); one mechanism (S-04b). |
| C-04 | Request shaping on `@model.Request`; opaque `ClientRequest[T]::new(raw, response_as)` with per-field option overrides and `ClientRequest::attribute`; no PartialRequest, RequestBuilder or WebSocketRequest. | proposed (overrides and `attribute` not in wf3/rev) | S-03, I-11, CM-02; endpoint calls must be markable as replay-safe or exempt. |
| C-05 | Placement rule: Backend wrapper / Client loop / Client defaults. | proposed | Unchanged principle. |
| C-06 | `client/retry` and `client/ratelimit` ported (substitution table in §4.4); `RetryDecider` over Error; `RetryContext::new` kept; presets keep today's method rules (`conservative`, `stainless`). | decided; vendor presets move to the SDKs (§4.4) | I-12, CM-15; both packages name `@http.Headers`/`@sync.Gate`/`HttpError` today. |
| C-07 | Rate limiter kept; the bucket comes only from the `rate_limit_bucket` attribute, set by the facade or by `Endpoint::rate_limit_bucket(f)`, never from the operation id; release uses the head's status and headers once a head is known. | proposed | S-04d, S-12 (verified); GitHub and discord bucket by method, URL and route. |
| C-08 | One attempt deadline (`timeout_ms`), the `body_deadline` flag, `read_idle_ms`; Client `total_ms` shrinks it; no attempt starts after the total; non-positive limits fail at once; Timer only as fallback. | superseded: `BodyTiming` + Client defaults; a total deadline requires a Timer (§4.4) | RT-07, S-04c, CM-09; sdk-runtime's `check_deadline` and `retry_timeouts_test.mbt`; flag and fallback verified. |
| C-09 | Typed attributes on Request **and** Response, from v0.1. | proposed | replay_safe, operation_id (v0.1), remote_addr, background, route_template (v0.3); adding the field later would break literals (E4044). |
| C-10 | `Client` (backend + defaults + policy) is the only sending path; base URLs joined by prefix. | proposed | sdk-runtime's shape (S-03); RFC 3986 resolve drops /v1 (CM-01, verified). |
| C-11 | Client-wide `options : RequestOptions` on `Client::new` (v0.1); AsyncBackend keeps `max_body_bytes` as a hard ceiling. | superseded: Client `timeout_ms`/`max_body_bytes`/`read_idle_ms`; the engine keeps `ClientConfig.max_body_bytes` as a ceiling | discord, openai, anthropic and github all set client-wide timeouts or body caps. |
| C-12 | The loop enforces only replayability (a `Wait` on an unreplayable request becomes `Stop(NotReplayable)`); method gating is the decider's. `Body::Stream` keeps the take-once guard. | decided (implemented in PR #2) | `stainless` resends POST today; CONTRACT 8. |
| C-13 | `decompress`: true sends the full Accept-Encoding when the request has none and decodes; a request's own Accept-Encoding passes through; false sends the request's value or `identity`. | superseded: `@codings.Decompress` wrapper (§4.11) | Keeps http-async's behaviour; F40. |
| X-01 | `Request.url : String` (absolute or relative; parsed at send). | decided (§0) | Generated code stays non-raising; a read-only `Url` field forces E4036 or new raises (CM-02, S-11). |
| X-02 | Int status; `#non_exhaustive Method` with Show; immutable ordered Headers. | proposed | I-13, S-05. |
| X-03 | UriBuilder/UriPart/Trusted at v0.2; `uri()` returns String (no raise). | proposed | No v0.1 consumer (S-11). |
| X-04 | Pull-only bodies in both directions; one `Response` type; `#non_exhaustive Body`. | proposed | S-04e/f; verified. |
| X-05 | Server SSE as pull `EventStream` → `Body::Stream`; no push bridge. | proposed | Replaces the old needs-prototype item; verified through Router-as-Backend. |
| X-06 | WebSockets of our own (2026-11-15, §4.13): a codec without I/O in gaato/mttp_core with bounds and Autobahn, the client and the server through the h1 101 hand-off, JS hosts, `WsEndpoint`, then discord and discord_voice moved onto it. Supersedes the earlier order with a client over `@http.Client` passthrough. | decided | discord's Gateway and voice are the consumers; core/async's websocket lacks receive bounds, mask checks, strict UTF-8 and a full close handshake (F69). |
| X-07 | Evolution rules (§5.6): `#non_exhaustive` on every enum that may grow (incl. AuthScheme, Location, Framing, FailureStage, Decision); a growing suberror takes the kind form (DecodeFailure, ParseError), all other suberrors frozen; frozen-struct lists per tier; Atom/VariantDoc/EndpointDoc read-only with constructors. | proposed | S-05; F3, F4, F52. |
| X-08 | `impl Eq` (Stream by identity) and `Debug` for `Body`. | proposed | The moved multipart `Part` derives Eq and Debug over its body. |
| P-01 | Input = atoms + staged closures; `Input::new` public with `Staged::ready`/`after_body`, an opaque `RequestSink` with setters, and `Atom::new`; `attribute(key)` input; client_ip/query_params/headers at v0.3. | proposed (Input::new usable outside endpoint: not yet verified) | SC-07; attribute input verified; in wf3/rev `Input::new` fails outside the package (E4015, E4094). |
| P-02 | Set-once builders, with the Unit-slot and base-capture limits documented. | proposed | I-07, I-08. |
| P-03 | OpenAPI templates + typed path inputs; `{name...}` rest capture decided before freeze. | needs-prototype | SC-09. |
| P-04 | Credentials-first server ordering (documented deviation). | decided (§0) | Verified behaviour; may surprise tapir users. |
| P-05 | 400 vs 422 for invalid bodies. | decided (§0) | — |
| P-06 | Router: trie, literal beats capture, 404/405/HEAD/OPTIONS, no fall-through. | proposed | Verified. |
| P-07 | Middleware over Response; `route_template` response attribute; `on_unhandled -> Response?`; decode_failure/reject hooks; FailureContext and DispatchContext in endpoint. | proposed | I-01, SC-06; verified. |
| P-08 | Client interpreter on `Client`: selection by (status, media type); reject inside the attempt; relative targets; sync half internal. | proposed | I-02, I-03, I-04, S-07; verified. |
| P-09 | Router-as-Backend isolates attributes; `testkit.when_endpoint` with async raising respond; one checker. | proposed | I-09, I-10, SC-17, S-04g; verified. |
| P-10 | Schema with `defs`/`$ref`, `recursive`, `tagged`, objectN up to 8; ECMA `pattern` translator. | proposed (translator needs-prototype) | SC-01, SC-11 verified; SC-02. |
| P-11 | apispec/openapi at v0.4; merge rules; AND security; signatures as header parameters; OpenAPI 3.1 only. | proposed (version decided in §0.1) | I-15, SC-04, SC-05; verified. |
| P-12 | Codegen: tools/gen (Python) phase 1 now; mttp-gen dropped until a consumer exists. | proposed | S-07, R-11. |
| P-13 | Header outputs (`and_header`, `fixed_header`); `and_status`, `set_cookie` at v0.3; WWW-Authenticate on declared 401s. | proposed | SC-03, CM-13; header output verified. |
| T-01 | `run_sync` in one file; its package allows `unused_async`. | decided: `run_sync` lives in `gaato/http/driver` (§4.10) | S-14; verified. |
| T-02 | Conformance: corpora, ledgers, the cross-layer e2e gate, per-target test counts. | proposed | I-16, RT-15, R-08. |
| T-03 | FakeClock in mttp/clock/fake; VirtualClock in mttp-net/runtime. | superseded: FakeClock in `gaato/http/sim`, VirtualClock in `http-async/runtime` | — |
| T-04 | `testing` (model + client only) separate from `endpoint/testkit`. | decided; contract checkers move to `gaato/http/sim` (§4.1) | S-06. |
| T-05 | `moon check --deny-warn` on all 4 targets with both toolchains is a Stage 0 exit criterion and a CI gate. | decided; one pinned toolchain (0.10.22) | wf3/rev has 84 warnings today (F53). |
| B-01 | Bounds as in §5.2. | proposed | — |
| B-02 | A sans-IO HTTP/1.1 codec (`gaato/mttp/h1`) replaces the stock server parsers: version, 100-continue, chunked decoder reporting end, trailers and consumed bytes; later also used by AsyncBackend for responses. | decided: `gaato/http/h1`, used by both engines (§4.5) | RT-04, RT-06, RT-13; RESOURCE_BOUNDS client-side known gap. |
| B-03 | Server body limit = `min(adapter ceiling, endpoint override or router default)`; both adapter ceilings 1 MiB; an override above a known ceiling is an advisory definition problem. | proposed | Four knobs without a stated precedence. |
| A-01 | Runtime-free adapter API: serve (+ Bind/Accept, ServeError); host-neutral `fetch_handler(handler)(req, background)` with JS shims per host; `pub fn fetch`. | decided; `ServeError` → `TransportError`, Bind/Accept → `ListenError` (§4.11) | RT-01, RT-08, RT-09, RT-12, CM-05; discord supports six JS hosts, and Fastly needs `waitUntil` synchronously. |
| A-02 | Bounded content decoding; Accept-Encoding per C-13. | proposed | RT-16. |
| A-03 | mttp-net/server never ships without `h1`. Until discord's endpoint_http adopts `h1`, it sits behind a header-limiting proxy, and discord's README says so. | decided: the server engine parses only with `h1` | RT-05; F36–F38 apply to endpoint_http today. |
| G-01 | SDK phases: phase 1 mechanical retarget (§4.12); phase 2 opt-in after v0.3/v0.4. | proposed | CM-02, CM-04. |
| G-02 | No forward shim. Default (d): clocks are new traits and mixed graphs pass two clocks. Optional gaato/http 0.5.1 `bridge` package for mixed graphs. Alternative (a): `mttp/clock` re-exports gaato/http 0.5.0's traits until a later minor. | decided (§0) | A forward 0.5.1 shim is inert unless something requires it (F33). |
| G-03 | discord 0.14 as in §8.6 (including the DiscordHttpError phase type and the client options); interactions server onto `h1` at Stage 3 (Q9 (c)) or Stage 4. | superseded: discord moves once, onto the new stack and core/async together (§8.1) | CM-05, CM-06, CM-10. |
| G-04 | Retirement by advisory deprecation; no yanks; security via patches plus raised minimums. | proposed | F26, F27. |
| G-05 | Stage R train list (§8.1), including discord-cli and kbbi if migrated. | superseded: Stage R happens with the rebuild (§0.1) | RT-03, CM-10; registry index. |
| G-06 | Old-stack graphs at Stage R: (a) an http-async 0.5.x patch on core async, or (b) frozen pre-R. | decided: (b), old-stack graphs frozen (§5.8) | F35; http-async's API names no runtime type; F26. |
| G-07 | Published consumers kbbi and discord-cli join the plan; kbbi migrates or stays on the 0.4 stack. | decided: both migrate (§8.1) | Registry index: kbbi 0.1.6 and discord-cli 0.1.8. |
| G-08 | discord breaks twice (0.14 at Stage 2, again at Stage R) rather than once. | resolved: discord breaks once (§8.1) | The REST move need not wait on a toolchain. |
| N-01 | Naming rules (§5.9). | proposed | — |
| N-02 | Adapters set `remote_addr` and `background`; the Workers shim also sets `env`; handlers read them through `attribute`. | proposed | SC-07, RT-08. |
| N-03 | HTTP/1.1 only; TLS and HTTP/2 via a front proxy. | superseded: gaato/mttp's engines stay HTTP/1.1, and gaato/mttp_ng has HTTP/2 and HTTP/3 engines of our own, client and server, on native, with TLS of its own for ALPN (2026-11-23); gaato/mttp_curl, a client over libcurl (2026-11-22), was removed before any release (2026-11-26) | — |
| V-01 | Staged tiers v0.1 → v0.4 (§7). | superseded: all tiers in mttp 0.1; review order by the PR stack (§7) | S-01, S-07. |

## 10. Verified facts and refuted assumptions

F1–F64 were verified in October 2026, before core/async shipped, and use the package names of that time (`mttp-net`, `@model`, `@clock`). They are kept as the record behind the decisions; F65–F68 were added for the rebuild. "4×2" means wasm-gc, js, native and wasm, each with moonc 0.10.16+b1a0e846e and 0.10.17+d971670cd. Paths are relative to the scratchpad directory given at the top.

### 10.1 Verified facts

| # | Fact | How verified | Where |
|---|---|---|---|
| F1 | A trait with a polymorphic method cannot be a trait object (E4038). | compile probes (first workflow) | wf1 designs D1, D3 |
| F2 | A suberror cannot take type parameters. | parse error | D1, D4 |
| F3 | `#non_exhaustive` is enforced on enums across packages (a catch-all is required). It is ignored on suberrors and on structs (warning 0043); see F52 for the consequence. | 0.10.16 and 0.10.17 | `wf2/scope/e2`, `e2b` |
| F4 | Adding a field to a `pub(all)` struct breaks downstream literals (E4044); record updates keep compiling. A read-only `pub` struct cannot be built or record-updated outside its package (E4036). | 0.10.16 and 0.10.17 | `wf2/scope/e2`, `wf2/sigprobe/src/b/b.mbt` |
| F5 | `in` is a keyword; `method` warns on 0.10.17; `pub fn ignore` breaks the generated test driver; duplicate package aliases warn. | compile probes | D1, D2 |
| F6 | Arrow lambdas type-check against async function types, including closed `raise TransportError`. They cannot take an `async` prefix. An `async fn` literal implies open raise (E4118 where closed is expected) and warns `unused_async` if it never awaits. | 4×2 | `wf2/integration` (I-17), `wf3/rev` |
| F7 | `E::_` downcast in a generic function is E4225; a concrete `ApiError::_ as a` works. | compile probe | D2; `wf3/rev/app/src/api/api.mbt` |
| F8 | Methods on a specialised self type give set-once builders. Set-once is not enforced while the slot's type is `Unit`. | 4×2 | `wf2/integration/app/src/e2e/findings_test.mbt`, `wf3/rev` |
| F9 | A named closed-raise function is rejected where an open-raise function type is expected (E4014). | 0.10.16 and 0.10.17 | `wf2/consumer-migration/negatives/raise_subtype` |
| F10 | `pub using` re-exports across modules preserve trait identity through registry resolution and execution, 4×2, but only when the shim version is the one selected. Qualified constructors through a `pub using` type re-export fail (E4021). | fake registry; 4×2 | `wf2/resolver/g2d`, `g2e`, `g2h`; `wf2/consumer-migration/jsonkit-shim` |
| F11 | Outside the defining package, unqualified constructors in open-raise contexts are unbound (E4021) and `catch` over `Error` cannot resolve them (E4029). | 4×2 | `wf2/integration` (I-06) |
| F12 | Unused top-level `pub let` values are removed in release builds. | wasm-gc size probe | first workflow, feasibility judge |
| F13 | `try?` is removed in 0.10.17. Both toolchains deprecate `Map::new()`, `.to_json()` on literals, `StringView::to_string`, Show-for-debugging and `to_array`. | compile output | `wf3/rev` (`moon check`) |
| F14 | `Method` without a Show impl cannot be interpolated (E4018). | 0.10.16 and 0.10.17 | I-13; `wf3/rev/mttp/src/model/model_test.mbt` |
| F15 | `async fn main` needs moonbitlang/async imported by the consumer (E4037). moon 0.1.20261023 generates `async test` drivers calling `@moonbitlang/core/async.run_async_main` (E4020 without it). A plain `test` driving async code through `%async.run` + `%async.capture_cancellation` works on all 4 targets. | 0.10.16 and 0.10.17 | `wf2/resolver/c4`, `c6`, `c7`, `c8`; `wf3/rev/mttp/src/testing/run_sync.mbt` |
| F16 | On wasm-gc, `async test`s are silently skipped ("Total tests: 0", or a deliberately failing one counted as passed). | both toolchains; core-main | `wf2/resolver/rootonly`; `wf2/runtime/core/async/zz_mttp_model/async_probe_wbtest.mbt` |
| F17 | An unrestricted package importing a target-restricted one breaks whole-module checks for other targets. Scoped (`-p`) checks and consumers that import only unaffected packages still work; declaring `supported_targets` on the importer fixes it. | 0.10.16 and 0.10.17 | `wf2/resolver/t4a`, `c3`, `c10`, `c11` |
| F18 | A consumer compiles only the packages it imports from a dependency, plus their transitive imports. | `moon build --dry-run` | `wf2/scope/e1`, `e1b` |
| F19 | A per-package `warnings = "-unused_async"` in moon.pkg makes the run_sync intrinsics pass `--deny-warn`. This covers the run_sync file only; `wf3/rev` as a whole does not pass (F53). | 0.10.16 and 0.10.17 | `wf3/warnprobe` |
| F20 | A JS `pub let fetch = ...` is not exported (the module exports only `default`); a `pub fn fetch(req)` wrapper is. | Node 22, both toolchains | `wf2/runtime/v0225/src/worker`, `wf2/runtime/run_worker.mjs` |
| F21 | `derive(ToJson)` cannot emit `{"type": tag, ...fields}`; `repr(tag=..)` alone is silently ignored. A hand combinator `tagged` round-trips and documents oneOf + discriminator. | 4×2 | `wf2/completeness/schema/src/derive`, `schema/src/fix/union.mbt` |
| F22 | `@string.Regex` (lexmatch) rejects ECMA-262 patterns from the SDK specs (`^[a-zA-Z0-9_-]{1,64}$`, `\d`, `\w`). | 4×2 | `wf2/completeness/regex/src/re/re_test.mbt` |
| F23 | RFC 3986 `resolve` drops the base path ("https://api.openai.com/v1" + "/chat" → "https://api.openai.com/chat"); prefix join keeps it. | 4×2 | `wf2/consumer-migration/urlres`; `wf3/rev/mttp/src/model/model_test.mbt` |
| F24 | String ordering in MoonBit is length-first (affects sorted-key assertions). | test output | `wf3/rev` openapi test |
| F25 | `apispec` derive renames (`in`, `type`, `$ref`) round-trip; None fields are omitted. | 0.10.16 and 0.10.17 | `wf2/scope/e3`, `wf3/rev` |
| F26 | moon's MVS selects the highest *declared minimum* per module, not the newest published version. A root requiring gaato/http@0.1.0 resolves 0.1.0 although 0.1.1–0.5.0 exist. | fake registry; e1 re-run for this draft | `wf2/resolver/e1`, `e5c` |
| F27 | `moon deprecate` applies to all versions of a module, is advisory, does not affect selection, and later versions start undeprecated. `--deny-warn` still passes with a deprecated dependency. The registry index stores a deprecation as `yanked: true` plus `yanked_reason` on each version existing at that time; across the whole index, one module has mixed values, and only because a later version was published (moonbit-community ffi 0.2.1–0.2.5 yanked, 0.2.6 not). | `moon deprecate --help` on both toolchains (re-run); fake registry; scan of `~/.moon/registry/index` for this draft | `wf2/resolver/e5a`, `e5b` |
| F28 | 0.x and 1.x are one compatibility set; 1.0.0 and 2.0.0 on one path is a hard error; `lib` and `lib/v2` coexist. | fake registry | `wf2/resolver/e4b`, `e4h`, `e4c` |
| F29 | moon.mod accepts only plain `X.Y.Z` (no `=`, `~`, `^`, `<`, or `0.1`). An app requiring net@0.1.0 plus an SDK requiring core@0.2.0 builds old net against new core and fails (E4021). | fake registry | `wf2/resolver/vq1`–`vq5`, `s1` |
| F30 | A moon.work member silently overrides a lower requirement and only warns on a higher one. mbt-sdk's local manifests already differ from the registry entries of the same versions. So does discord.mbt: the local discord_voice 0.3.1 imports discord 0.13.0, gaato/http 0.5.0 and http-async 0.5.0, while the registry's 0.3.1 requires discord 0.12.0, gaato/http 0.4.1 and http-async 0.4.2. | both toolchains; index grep (discord_voice re-checked for this draft) | `wf2/resolver/ws1`; `discord.mbt/discord_voice/moon.mod`; `~/.moon/registry/index/user/gaato/discord_voice.index` |
| F31 | A module-level import reaches every consumer's download set and version selection (a consumer of only net/codings on wasm-gc still downloads moonbitlang/async and is lifted 0.22.0 → 0.22.5). Packages of a transitive module cannot be imported. | fake registry | `wf2/resolver/c1`, `c5`, `c9` |
| F32 | Split, independently versioned modules isolate consumers' versions; a merged module does not. | fake registry | `wf2/resolver/fake/split` (`s2`, `s3`) |
| F33 | A forward shim (gaato/http 0.5.1 re-exporting new traits) is inert unless something requires 0.5.1 (7 trait errors). It works when the app requires it. A reverse shim (new module re-exporting the old traits) works with no release. | fake registry; 4×2 | `wf2/resolver/g2a`, `g2c`, `g2d`, `g2e`, `g2g` |
| F34 | Adapter public APIs (AsyncBackend, serve, ServerLimits, ServerConfigError, fetch_handler) built on moonbitlang/async 0.22.5 and on core-main async produce identical mbti files apart from the package line. Tests pass on native, wasm and js. | moon info diff; 0.10.17 (+ 0.10.16 for 0.22.5) | `wf2/runtime/v0225/src/net`, `wf2/runtime/core/async/zz_mttp_net`, `wf2/runtime/shared/fetch` |
| F35 | moonbitlang/async 0.22.5 and the toolchain runtime cannot coexist in one native process: both define a non-static global `pool` (duplicate symbol at link). Nested loops block each other, and cross-runtime calls abort (SIGABRT) or panic on JS. | link and run (runtime review); source check for this draft: both `thread_pool.c` files (toolchain `lib/runtime` of 0.10.16 and 0.10.17, and async 0.22.5) define a global `} pool;` | `wf2/runtime/core/async_coexist`, `wf2/runtime/old_syms.txt` |
| F36 | Both stock server parsers grow memory without bound on a long header or chunk-size line (≈29–37 MiB in 5 s) with quadratic ingest (16 MiB line: ≈21–23 s). A bounded pre-scan or own codec holds 16–108 KiB. Pre-scan in front of the stock parser is possible only on core-main (`Tcp.peek_at_least`). An own-codec loop on raw Tcp works on 0.22.5 today: re-run for this draft, it answered an oversize head with 431, reset a 5 s header-line flood after 320 KiB with no measurable RSS growth (stock: +35 MiB), and passed 6/6 tests on native. | RSS/time tests; 0.22.5 re-run on moon 0.1.20261023 | `wf2/runtime/core/async/zz_mttp_net/net_test.mbt`, `wf2/runtime/v0225/src/net` (`serve_conn_own_codec`) |
| F37 | The 5 s header timeout bounds time, not bytes: 32 flooding connections reached ≈129 MiB accepted and +52 MiB peak RSS; with a pre-scan, 16 KiB per connection, 431 and close. | net test | same |
| F38 | Stock servers serve a smuggled request after Content-Length + Transfer-Encoding (two responses on one connection) on both runtimes. | net test | same (`*CL+TE*`) |
| F39 | The runtime `send_response` merges duplicate response headers, and both stock parsers merge duplicate request headers. Raw writes keep duplicate Set-Cookie. | round trips | same |
| F40 | Core's client auto-gunzips only when no Accept-Encoding is sent, and raises NotImplemented for br/zstd and for any transfer coding other than chunked. The JS client buffers request bodies. | source reading + backend prototype | `send.mbt`, `parser.mbt`, `client.js.mbt` in both runtimes |
| F41 | core-main async builds and tests with today's toolchain from a core checkout (http 63/63 native, js_async 13/13 js on 0.10.17). | moon test | `wf2/runtime/core` |
| F42 | core-main vs 0.22.5: io.Reader/Writer → BinaryReader/BinaryWriter; `&@io.Data` removed (writes take BytesView); `read_until` takes and returns bytes; `drop` → `drop_all`/`drop_exactly`; URIParseError → UriParseError; http get/post/put take `*_binary`/`_text`/`_json`; `Client(verify?)` removed; `@fs.read_file` removed; CondVar alias, `is_cancellation_error`, `with_cancellation_handler` removed; `set_external_event_loop` native-only; `return_immediately()` takes no value; `Tls::server` takes optional files + pfx; TaskGroup non-generic. Duplicate-header merging is the same in both. | mbti diff | `wf2/runtime` (RT-14) |
| F43 | moonbitlang/core has no crypto; requesto's Digest uses moonbitlang/x. | source | first workflow |
| F44 | **Revised design end to end**: 31/31 tests, 4×2. Covered: definition package on wasm-gc; `Endpoint::call` through `Client` → Router-as-Backend → serve; declared errors as the user's type; two same-status variants; 400 listing every problem; 401 before body read; 404/405/HEAD/OPTIONS; framework 404 vs declared 404; 413 + close, 415, 201 + Location header output; signed webhook with raw_body; retry with FakeClock and observer bucket; call_with retried on 503; unbuffered SSE pull through the router and refusal over a buffered limit; attribute isolation and `remote_addr`; `route_template` for middleware; `when_endpoint` with a declared error; OpenAPI merge (two media types, oneOf, nested and recursive `$ref`, header docs, signature as parameter); one checker; GraphQL-in-200 retry with prefix base URL, default-header precedence and release with the 200's head; `body_deadline` flag; Timer fallback; `replay_safe`; `join_url`; Method Show. Not covered: the `total_ms` deadline rules, `body_fn`, replayability enforcement in the loop, limiter waits under `total_ms`, the real `client/retry` port (`wf3/rev` uses a stand-in rule), Client-wide options, the take-once stream cell, `Input::new` from another package. Re-run on a copy with the F54 edit (`v4/rev`, 0.10.17): 31/31 on wasm-gc, js, native and wasm. | `moon test` on all 8 combinations | `wf3/rev` |
| F45 | First integration prototype: 27/27 on 4 targets (re-run on 0.10.17), including Push buffering and the findings later fixed in F44. | re-run | `wf2/integration` |
| F46 | A v0.1-sized client (one ClientRequest + a Client bundle) passes the GraphQL retry scenario. The endpoint layer adds on top of unchanged v0.1 model and client. | re-run (0.10.16, wasm-gc and native) | `wf2/scope/v01` |
| F47 | Real consumer ports on the proposed client compile and pass 4×2: discord REST (DiscordRetry, ClosedGate, 429 body telemetry, replay-safe attribute), GitHub (GraphQL in 200, Link paginator as `Paginator[T, Error]`), OpenAI SSE with a `[DONE]` sentinel (429 head retried, body read once). | 4×2 | `wf2/consumer-migration/cm/src/{discord_rest,github,openai_stream}` |
| F48 | Output headers, dynamic status and `one_of_body` with 406 round-trip. | 4×2 | `wf2/completeness/out/src/o` |
| F49 | A Backend → gaato/http 0.5.0 Transport bridge works (buffered) on 4 targets. | 4 targets | `wf2/consumer-migration/bridge` |
| F50 | Staged decoding gives security before body: 401 after zero body reads, 401 outranks 400, and `raw_body` in a security input lets a signed webhook check the raw bytes. | 4×2 | D4 runner; `wf3/rev` |
| F51 | moon 0.1.20261023 no longer supports `bin-deps` in moon.mod; moon.mod has no dev or optional imports; `moonx` lists only the wasm target. moonbitlang/parser 0.4.6 depends on moonbitlang/async 0.22.4, moonbitlang/x 0.5.1, lexer, moon_config and prettyprinter. | binary strings, `moonx --help`, registry index | R-11 (`wf2/resolver`) |
| F52 | `#non_exhaustive pub(all) suberror E {A; B}` gives warning 0043, and a downstream exhaustive `catch { A => ..; B => .. }` over `raise E` compiles. Adding a constructor `C` then breaks that downstream function (partial match: the uncaught case makes a non-raising function raise). | 0.10.17 compile, before and after adding `C` | `crit/ne` (critic's probe), `v4/ne` (with `C`) |
| F53 | `moon check --target wasm-gc` on `wf3/rev` reports 84 warnings (48 deprecated, 21 unused_async, 15 unused_package), so `--deny-warn` fails. unused_async fires in seven library files (`client/response_as.mbt:73`, `endpoint/output.mbt:238` and `:343`, `endpoint/server.mbt:245`, `endpoint/testkit/testkit.mbt:24`, `openapi/openapi.mbt:144`, `testing/run_sync.mbt:21`), besides the app and tests; `testing/moon.pkg` sets no `-unused_async`. | 0.10.17 (the critic reports the same counts on 0.10.16) | `v4/rev`, a copy of `wf3/rev` |
| F54 | Writing the e2e server's `authenticate` and handlers as arrow lambdas (`let auth : async (String) -> String = token => ..`, `serve(auth, (_who, q) => {..})`) compiles, removes every warning from `app/src/e2e/app.mbt`, and keeps 31/31 on wasm-gc, js, native and wasm. | 0.10.17 | `v4/rev/app/src/e2e/app.mbt` |
| F55 | In `wf3/rev`, `Staged[T]` is `pub` with private fields and no constructor, and `RequestSink` is a read-only `pub` struct with `mut` fields, so `Input::new` cannot be used outside `endpoint` (E4015 "has no method ready", E4094 "Cannot modify a read-only field"). | mbti inspection; the critic's cross-package compile | `wf3/rev/mttp/src/endpoint/pkg.generated.mbti` |
| F56 | The registry index lists two published gaato consumers that are not among the checked-out repositories: `gaato/kbbi` 0.1.6 (gaato/http 0.4.0, http-async 0.4.1, moonbitlang/async 0.22.5) and `gaato/discord-cli` 0.1.8 (discord 0.13.0, moonbitlang/async 0.22.5). `gaato/req` 0.1.0 is already deprecated ("Renamed to gaato/requesto"). | index read | `~/.moon/registry/index/user/gaato/*.index` |
| F57 | http-async's public API names no runtime type: the mbti of `gaato/http-async` imports only gaato/http, http/clock and http/sync, and `mock` imports only http/clock and core debug. | mbti read | `mbt-sdk/http-async/src/**/pkg.generated.mbti` |
| F58 | `RetryPolicy::stainless` retries 408/409/429/5xx with `methods: Any` and `sent_failures: Any`; `conservative` retries 429 for any method but 408/409/500/502–504 and sent failures only for idempotent requests. openai and anthropic default to `stainless`. `StopReason::NotReplayable` exists, and `@retry.Decision` is not `#non_exhaustive`. | source read | `mbt-sdk/sdk-runtime/src/retry.mbt`; `http/src/retry/pkg.generated.mbti`; `openai/src/client.mbt:56`, `anthropic/src/client.mbt:63` |
| F59 | sdk-runtime raises `Timeout(phase=Unknown, ms=total_ms)` before an attempt once the total deadline has passed, without asking the decider or calling the observer; non-positive limits fail at once; `remaining_ms` reaches the decider. runtime-tests pins this in three tests. | source read | `sdk-runtime/src/client.mbt` (`Timeouts` doc, `check_deadline`); `runtime-tests/src/retry_timeouts_test.mbt:64,131,186` |
| F60 | discord's `RequestMethod` is moonbitlang/async/http's type (`pub using @ahttp {type RequestMethod}`); gaato/http has none. discord/http also uses `@async.with_task_group`, `is_being_cancelled` and `pause`. | source read | `discord/src/http/route.mbt:3`, `moon.pkg`, `request.mbt`, `handles_channel.mbt` |
| F61 | discord's JS interactions run on six hosts through `handleInteraction(request, config, scheduleBackground)` / `handleRawInteraction`: Workers, Fastly (`event.waitUntil` registered synchronously before `respondWith`), Vercel (`waitUntil` from `@vercel/functions`), Deno and Bun (`trackBackground`), and Lambda URLs (no Web Request; awaits the background before replying). | source read | `discord.mbt/examples/{interactions_js,workers_echo,fastly_echo,vercel_echo,deno_echo,bun_echo,lambda_url_echo}` |
| F62 | tools/gen never emits `SdkError::Config`; generated multipart operations raise `@multipart.MultipartError` and take `boundary : String`; GET/POST/PUT/PATCH/DELETE use builders and anything else `@http.Request::new("X", ..)` (no SDK hits that branch; GitHub has 74 `Request::patch` calls). `Config` is raised by hand-written facade encoders. | source read, grep | `tools/gen/emit_moonbit.py:703,730,754–758,845`; `openai/src/encode.mbt` |
| F63 | The client side of the runtime reads response heads, chunk-size lines, trailers and a proxy's CONNECT answer with an unbounded `read_until`. | RESOURCE_BOUNDS known-gaps row | `mbt-sdk/RESOURCE_BOUNDS.md` ("Known gaps") |
| F64 | github.com/gaato/mttp exists with no commits (a local clone with origin `https://github.com/gaato/mttp`). `mbt-sdk/conformance` holds cookie, sse, url, harness and jsonrpc corpora and imports gaato/http 0.5.0 and jsonrpc. | git, ls | local clones of `mttp` and `mbt-sdk/conformance` |
| F65 | `moonbitlang/core/async/http` on 0.10.20 bounds neither the size of a response or request head, accepts a message with both Content-Length and Transfer-Encoding, decodes only gzip, and its connection reuse is still provisional. | source reading during the rebuild planning (2026-11-08) | `moonbitlang/core` 0.10.20, `async/http` |
| F66 | MoonBit 0.10.20 (moonc dated 2026-11-05) ships `moonbitlang/core/async`. Its packages declare `options(experimental: true, ..)`, so importers must opt in with `allow-experimental-packages`. The `%async` intrinsics the Driver uses are still present (core keeps its own in `async/internal/coroutine/async_primitive.mbt`). | `moon version --all`; core sources | `moon version --all` = 0.10.20+65efd5b93; `~/.moon/lib/core/async/*/moon.pkg` |
| F67 | core/async's socket and TLS APIs have no write-half shutdown, and core/tls has no ALPN. | source reading during the rebuild planning | `moonbitlang/core` 0.10.20, `async/socket`, `async/tls` |
| F68 | PR #2's engines are mature but mostly socket-tested: h1client 53 socket tests vs 5 portable, h1server 31 vs 6; the h1 codec has 13 tests; model 68 tests plus WPT URL conformance; codings 32 core tests; runtime 20 tests. | test counts on the reference branch | `ccr-eae554e2-r0xapl-u1` (1ea1b3b) |
| F69 | core/tls 0.10.20 and main (2026-11-15): `Tls::client(inner, host?, sni?, trust?)` with `TrustedRoot` NoVerification, SystemRoot or CustomPemFile only, so roots can be replaced but not added; no client certificate (mTLS) and no ALPN. core/async/socket's `Addr::resolve(host, port~, protocol?)` returns one address (V4/V6 preference only), `Tcp::connect` takes a resolved `Addr`, and there are no Unix domain sockets. core#4684 (TLS configuration) is open, #4811 (TLS API cleanup, server API made test-only) merged on 2026-11-10, #4616 and #4617 (http parsing, websocket masking) are open and unreviewed. | source read, `gh` | `async/tls/pkg.generated.mbti:26-56`, `async/socket/pkg.generated.mbti:32` |
| F70 | moonbitlang/parser 0.4.8 (2026-11-11) still depends on the registry `moonbitlang/async` 0.22.4; moon no longer supports `bin-deps` and points to `moonx` for tools. A code generator built on the parser can therefore be its own module run with `moonx`, keeping the parser's dependencies out of the programs it generates for. | registry index, moon source | `~/.moon/registry/index/user/moonbitlang/parser.index`; moonbitlang/moon `crates/mooncake/src/resolver.rs` |
| F71 | OpenAPI 3.2 readers (2026-11-15): openapi-generator 7.27.0 does not read 3.2 (issues #22728, #25477 open); Redoc 3.0, Redocly CLI 2.7x, Swagger UI 5.33 and Scalar do. | release notes | openapi-generator, redoc, swagger-ui, scalar release pages |
| F72 | External harnesses (2026-11-15): http-garden's origin servers answer on port 80 with the parsed request as JSON whose values are base64 (`method`, `uri`, `version`, `headers`, `body`); Http11Probe (MIT) has no published image and runs on the .NET 10 SDK, writing `results[].id/category/verdict`; `crossbario/autobahn-testsuite:25.10.1` is pullable. No prior use of libFuzzer or AFL++ on MoonBit's native output was found; ASan works through `link.native` `cc-flags`/`stub-cc-flags` with `libmoonbitrun.o` replaced to take mimalloc out, and UBSan is untried. | repositories read, registry | http-garden `images/gunicorn/server.py`; Http11Probe `Reporting/JsonReporter.cs`; Docker Hub; `moonbit-c-binding` skill, `asan-validation.md` |
| F73 | moon 0.1.20261119 with moonc 0.10.22 (2026-11-23): a library package's `link.native.cc-link-flags` reaches only executables of that package (its own tests); a program that imports it links its stub archive without the flags, so a call into the stub fails with undefined references. A consumer that imports the package but never calls into it links, since the archive's members are not pulled in, which is how the resolver gate missed it for gaato/mttp_curl. The flags reach every executable that links a package when the module's prebuild script (`options("--moonbit-unstable-prebuild": "build.js")` in moon.mod, run under Node with moon's environment and paths on stdin) prints `{"link_configs": [{"package": ..., "link_flags": ...}]}`; its `vars` are substituted as `${build.NAME}` into the package's `link.native.stub-cc-flags`. A package no program imports has its stub neither compiled nor linked. | probe modules outside the workspace and a consumer of gaato/mttp_curl | moon's `propagate_link_config`; registry modules that ship a build.js (Kaida-Amethyst/readline) |
| F74 | Packages and their stubs (2026-11-23): a package no program imports has its C stub neither compiled nor linked, so gaato/mttp_ng's HTTP/3 packages need nothing of a program that imports only its HTTP/2 ones; a prebuild's `link_configs` entry is per package. | probe modules (F73) and gaato/mttp_ng's build.js | moon 0.1.20261119 |
| F75 | Packages (2026-11-23): Debian 13 has nghttp2 1.64.0 and OpenSSL 3.5.9, and ngtcp2 1.11 with only its GnuTLS crypto library; trixie-backports has ngtcp2 1.22.1 with libngtcp2-crypto-ossl-dev and nghttp3 1.15.0 (ngtcp2_crypto_ossl first appeared in ngtcp2 1.12). Debian 13's curl 8.14.1 speaks HTTP/3. Ubuntu 24.04 has nghttp2 1.59 and OpenSSL 3.0, so HTTP/2 only; Homebrew's libngtcp2 1.26 depends on openssl@4 (keg-only). nghttp2's size-typed API (`mem_recv2`, `data_provider2`) arrived in 1.60, `set_stream_reset_rate_limit` in 1.57, `set_max_continuations` in 1.61, `set_glitch_rate_limit` in 1.67. | apt in the gate image; nghttp2's headers at each tag; Debian, Ubuntu and Homebrew package indexes | `ghcr.io/gaato/moonbit:0.10.22-124d61d05`; nghttp2 tags v1.56.0 to v1.70.0 |
| F76 | Servers (2026-11-23): node:http2 counts a stream the client reset until its own stream object is destroyed, so under `maxConcurrentStreams: 1` a stream opened right after a reset is answered ENHANCE_YOUR_CALM; and it honours a client's SETTINGS_MAX_HEADER_LIST_SIZE by resetting a larger response with FRAME_SIZE_ERROR. Its default limit on a header block it sends is 64 KiB. | tests of gaato/mttp_ng/h2client against testdata/h2_server.mjs | Node 26 |
| F77 | core/async 0.10.22 (2026-11-23): `Addr::resolve("localhost")` gives `[::1]` first, and UDP has no connect that would try the next address, so a QUIC client tries the other family itself; the runtime opens `libssl.so.3` on Linux, the same library gaato/mttp_ng links, so OpenSSL's error queue is shared and every C entry clears it first. | probe test; `~/.moon/lib/runtime/openssl.c` | moonc 0.10.22 |

### 10.2 Refuted or corrected assumptions of the first architecture

| Assumption | Finding | Evidence |
|---|---|---|
| "MVS: the highest wins" | the highest *required* minimum wins; patches do not propagate | F26 (R-01) |
| "A yanked version still resolves; deprecate ≈ yank" | there is no yank; deprecation is module-wide and advisory | F27 (R-04) |
| "gaato/http 0.5.1 shim makes discord 0.13, sdk-runtime 0.7 and http-async 0.5 interoperate" | inert unless required; only the clock traits would be shared anyway | F33 (R-02, CM-11) |
| "mttp and mttp-net in lockstep minors" | not enforceable; old net plus new core resolves | F29 (R-07) |
| "A module split gives no 0.x isolation" | it does when the parts are versioned independently | F32 (R-06) |
| "Target isolation is a module reason" | per-package `supported_targets` suffices | F17 (R-08) |
| "gaato/clock and gaato/jsonkit must be modules" | no non-HTTP consumer; packages compile individually | F18 (R-12, S-02) |
| "Runtime-free signatures mean the runtime switch does not change consumers" | consumers' manifests change; two loops cannot coexist | F15, F31, F35 (R-10, RT-02) |
| "Stage 4 touches mttp-net and discord's gateway; jsonrpc-async is untouched" | jsonrpc-async, codex-app-server and discord_voice expose runtime types | RT-03, CM-10 |
| "A head reader in front of the runtime parser enforces 431 and bounded chunk lines" | only on core-main, never for chunk lines | F36 (RT-04) |
| "Until B-02, slowloris protection rests on the header timeout" | the timeout bounds time, not bytes | F37 (RT-05) |
| "The runtime parser is safe enough for request framing" | CL+TE smuggling | F38 (RT-06) |
| "discord endpoint_http cancels a handler on disconnect" | it does not; this is new behaviour | RT-11 |
| "Core-main merges duplicate server headers (unlike 0.22.5)" | both merge | F39, F42 (RT-14) |
| "`fetch_handler(handler)` replaces discord's Workers facade" | needs a background channel (waitUntil or its equivalent per host), env on Workers, and the abort signal | RT-08, CM-05, F61 |
| "`pub let fetch = fetch_handler(..)` exports fetch" | not exported | F20 (RT-09) |
| "`RequestOptions.timeout_ms` covers the head or the whole body" | the backend cannot tell which without a flag | RT-07 |
| "FailureContext/ServerOptions.decode_failure in router" | import loop; they must live in endpoint | I-01 |
| "The client picks the variant by status" | a framework 404 becomes Deserialization; same-status variants are unreachable | I-02, SC-04 |
| "A static ReadMode gives call_with the same retry semantics" | call_with was never retried on 503 | I-03 |
| "encode_request(base : Url, ..) works over the model Url" | E4036; resolve drops the base path | I-04, F23 |
| "Every type in the sketches is defined" | seven were not | I-05, SC-19 |
| "set-once: a second .input()/.output() is a type error" | not while the slot is Unit | F8 (I-07) |
| "client/retry moved verbatim; FakeClock `start_unix_ms?`" | ported; today's form is `start_unix_ms~ : Int64 = 0L` | I-12, CM-15 |
| "Named schemas are hoisted into components" (nested, recursive) | nested ones were inlined; recursion did not compile | SC-01 |
| "A pattern validator uses the same pattern it documents" | lexmatch vs ECMA-262 | F22 (SC-02) |
| "One Middleware type replaces tapir's interceptors" | needed route info after `next` and a shaped 500 | SC-06 |
| "Auth atoms become securitySchemes" (sufficient) | two required credentials were documented as OR | SC-05 |
| "`PartialRequest::base_url` replaces sdk-runtime base_url" | RFC 3986 drops /v1, /api/v3, /api/v10 | F23 (CM-01) |
| "SDK phase 1 is an import-table change; keep `@http` to shrink diffs" | builder calls and the URL type change the emitter | CM-02 |
| "Generated decoders via `as_bytes_always().map_with_head`" | 403/429 are no longer retried | CM-04 |
| "SdkError::Config is construction-time only" | raised at call time by encoders | CM-12 |
| "One mechanism per concern" | eleven duplications | S-04 |
| "A single `testing` package ships in Stage 0" | its endpoint helpers did not exist yet, and it would compile the endpoint layer into every SDK test | S-06 |
| "run_sync fits deny-warn" | unused_async; fixed per package | F19 (S-14) |
| "Two event loops are assumed not to work (unverified)" | confirmed | F35 |

Corrections to the previous draft (from the final critique, each checked against the sources):

| Claim of the previous draft | Finding | Evidence |
|---|---|---|
| "The loop resends a non-idempotent request only if unsent or idempotent" | contradicts `stainless`, which openai and anthropic use; method gating belongs to the decider | F58 |
| "Every Client-loop rule has a test in wf3/rev" | four client tests; the deadline rules, `body_fn`, replayability and limiter-wait rules are untested, and `client/retry` is a stand-in | F44, F59 |
| "An unreplayable body is never resent" (in wf3/rev) | the loop only hands `replayable` to the decider; a custom decider can resend a consumed stream | `wf3/rev/mttp/src/client/client.mbt` |
| "`client/ratelimit` moves verbatim" | it names `@http.Headers` and `@sync.Gate` | sdk-runtime mbti |
| "`ClientRequest::new(.., options?)` is enough" | no client-wide default can be merged; every v0.1 consumer needs one | `discord/src/http/client.mbt`; SDK constructors |
| "The endpoint uses the operation id as the bucket" | GitHub and discord bucket by method, URL and route | `github/src/call.mbt` |
| "`fetch_handler(req, env, ctx)` replaces discord's JS facade" | Workers-only; five other hosts | F61 |
| "`RequestMethod` is gaato/http's" | moonbitlang/async/http's | F60 |
| "Generated `*_request` raise `SdkError::Config`" | they never do; multipart ones raise MultipartError | F62 |
| "wf3/rev passes `--deny-warn`" | 84 warnings | F53 |
| "`Input::new` is usable by third parties" | not outside the package | F55 |
| "Stage 0 creates the mttp repo" | it exists, empty | F64 |
| "The consumers are discord, the SDKs, codex-protocol and requesto" | kbbi and discord-cli are published consumers too | F56 |


## 11. Risks

| # | Risk | Mitigation |
|---|---|---|
| 1 | The Driver depends on undocumented `%async` intrinsics. | One file; a daily canary diffs it against core's `async_primitive.mbt`; driver is experimental, so a change does not break the stable surface. |
| 2 | core/async is experimental and still renames APIs. | Only gaato/mttp imports it; its adapters are private (`internal/`), and the mbti gate keeps its types out of every public signature. |
| 3 | The flag day: gaato/http 0.6 breaks every graph that also holds a 0.5-only library (F28). | Publish it only in the train with the SDK re-releases (§5.8); the resolver gate builds the SDKs and discord from outside before the train. |
| 4 | Under MVS, breaking 0.x releases propagate and patches do not. | Coordinated minimum bumps; `/v2` paths reserved. |
| 5 | Workspace builds hide consumer resolutions. | Resolver gate outside moon.work. |
| 6 | Experimental opt-in semantics are new: whether the list form works from `.mbtx` scripts and from inside the same module is unverified. | The workspace PR probes both; scripts may stay on moonbitlang/async 0.22.5 as a documented exception. |
| 7 | Moving the engines' tests from sockets to sim may lose coverage of real socket behaviour. | Keep the socket suites in http-async (native, wasm); the coverage ledger records any line covered only there. |
| 8 | Closure-erased endpoints: hand-built `Input::new` atoms can disagree with their closures. | `verify`, round-trip properties. |
| 9 | Readers inside retried attempts must be pure; a side-effecting buffered reader runs again. | Documented; streaming callbacks run once. |
| 10 | JS limits: fetch follows redirects, merges headers, hides Set-Cookie and decodes codings; request bodies are buffered; each serverless host keeps deferred work alive differently. | Per-target CONTRACT exceptions; host-neutral `fetch_handler` with per-host shims. |
| 11 | wasm (moonrun) async is experimental; wasm-gc has no runtime. | Per-target test counts; portable tests through `run_sync`; the README tells wasm-gc users to supply `rt`. |
| 12 | The credentials-first ordering may surprise tapir users. | Documented; overridable via `decode_failure` (P-04). |
| 13 | Unmeasured costs: immutable Headers copies, closures per request, persistent control states. | `benchmarks/` (state copies, one reused TCP connection) before release. |
| 14 | String URLs surface invalid targets only at send time (`Kind::Invalid`, unsent). | Accepted (X-01); `uri()` for builders. |
| 15 | The ECMA pattern translator covers only a subset. | Corpus from the three SDK specs; refusal at construction. |
| 16 | The endpoint layer left experimental on 2026-11-11 and now follows the §5.6 evolution rules; a break needs a minor release of gaato/mttp_core. | `#non_exhaustive` enums, frozen field sets, apispec typing 3.2's fields already (§0.0). |
| 17 | Migration size: discord's public API, three generated SDKs (github ≈ 243k lines), discord_voice, requesto users. | Mechanical emitter changes; isolated migration worktrees; one break for discord instead of two. |
| 18 | Users reach for `moonbitlang/core/async/http` for production work. | §0.1 and the READMEs state its gaps (F65); upstream reports are a separate, owner-approved task. |
| 19 | Frozen old-stack graphs strand users of requesto 0.2, kbbi 0.1 and discord ≤ 0.13. | Every gaato consumer moves in the train; requesto's last release documents the migration. |

## 12. Open questions

Answered: Q1–Q4, Q6–Q8, Q11 and Q12 in §0.2; Q3 again, Q5, Q6, Q14, Q15 and Q16 by §0.1 (no facade; mttp and http-async share only gaato/http; `gaato/http-async`; discord breaks once; old-stack graphs frozen; kbbi and discord-cli migrate). Q9 is moot: discord's interactions listener moves to `@server.serve` over `h1server` in the train. Q13 is answered by §5.8: sdk-runtime and requesto are deprecated, gaato/http and http-async are not.

Closed on 2026-11-11 (§0.0): SDK phase 2 (declined), AsyncAPI (declined), an endpoint core without the client (declined), the OpenAPI version (3.1 now, 3.2's fields typed).

Waiting on outside facts, each saying what it waits for:

1. **OpenAPI 3.2 output as the default**: until openapi-generator (swagger-parser) reads 3.2; Redoc, Swagger UI and Scalar already do (F71). The move renames `x-oai-itemSchema` to `itemSchema` and sets the version; 3.2 output becomes available as an option first.
2. **WebSockets**: no longer waiting. On 2026-11-15 the owner chose an implementation of our own, a codec without I/O in gaato/mttp_core verified with the Autobahn TestSuite, instead of core/async's websocket, which still lacks receive bounds, mask-direction checks, strict UTF-8 and a full close handshake (core#4617 open, F69). X-06 and §5.4 are rewritten when the work starts; AsyncAPI stays out until then.
3. **An HTTP/2 engine of our own**: closed on 2026-11-23. gaato/mttp_ng binds OpenSSL itself for ALPN instead of waiting for core/tls (F67), and has HTTP/2 and HTTP/3 engines, client and server (§0.0).
4. **Upstream**: a new core issue proposing a runtime-independent HTTP vocabulary (referencing #4613 and #4686), and a report that core/async/http mishandles status lines without a reason phrase, which core's review does not cover. Both go out after the owner reads the drafts; the head bound and CL+TE are already core's P0-2.
