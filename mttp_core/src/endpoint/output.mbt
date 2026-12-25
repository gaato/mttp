///|
/// One status and representation with typed response encoders and decoders.
struct Variant[T] {
  status : Int32
  status_of : ((T) -> Int32)?
  dynamic_media : Bool
  matches : (T) -> Bool
  media_type : String?
  schema : @schema.Schema?
  item_schema : @schema.Schema?
  headers : Array[String]
  header_schemas : Map[String, @schema.Schema]
  description : String
  /// Attributes every response of this variant carries, such as
  /// `close_on_shutdown` on server-sent events.
  attributes : @mttp_core.Attributes
  encode : (T) -> (@mttp_core.Headers, @mttp_core.Body)
  decode_bytes : ((@mttp_core.ResponseHead, Bytes) -> T raise)?
  decode_stream : (async (@mttp_core.ResponseHead, &@mttp_core.BodyStream) -> T)?
}

///|
/// Documentation metadata for one response representation.
pub struct VariantDoc {
  status : Int32
  dynamic_status : Bool
  dynamic_media : Bool
  media_type : String?
  schema : @schema.Schema?
  // Schema of each item of a sequential media type (an SSE event), as in
  // OpenAPI 3.2's Media Type Object `itemSchema`.
  item_schema : @schema.Schema?
  headers : Array[String]
  header_schemas : Map[String, @schema.Schema]
  description : String
}

///|
/// Returns the status, media type, schema and header metadata.
pub fn[T] Variant::doc(self : Variant[T]) -> VariantDoc {
  {
    status: self.status,
    dynamic_status: self.status_of is Some(_),
    dynamic_media: self.dynamic_media,
    media_type: self.media_type,
    schema: self.schema,
    item_schema: self.item_schema,
    headers: self.headers.copy(),
    header_schemas: self.header_schemas.copy(),
    description: self.description,
  }
}

///|
/// Creates a buffered response variant from a body codec and fixed status.
pub fn[T] json_variant(
  status : Int32,
  codec : @schema.BodyCodec[T],
  description~ : String = "",
) -> Variant[T] {
  let media_type = codec.media_type()
  {
    status,
    status_of: None,
    dynamic_media: false,
    matches: _ => true,
    media_type: Some(media_type),
    schema: Some(codec.schema()),
    item_schema: None,
    headers: [],
    header_schemas: {},
    description,
    attributes: @mttp_core.Attributes::empty(),
    encode: v => {
      (
        @mttp_core.Headers::of([("content-type", media_type)]),
        Bytes(codec.encode(v)),
      )
    },
    decode_bytes: Some((h, bytes) => {
      codec.decode(bytes) catch {
        @schema.DecodeFailure(..) as f =>
          raise DecodeError(h, message=f.message(), body=bytes)
      }
    }),
    decode_stream: None,
  }
}

///|
/// Creates a fixed-status variant with no body representation.
pub fn empty_variant(
  status : Int32,
  description~ : String = "",
) -> Variant[Unit] {
  {
    status,
    status_of: None,
    dynamic_media: false,
    matches: _ => true,
    media_type: None,
    schema: None,
    item_schema: None,
    headers: [],
    header_schemas: {},
    description,
    attributes: @mttp_core.Attributes::empty(),
    encode: _ => (@mttp_core.Headers::empty(), Empty),
    decode_bytes: Some((_, _) => ()),
    decode_stream: None,
  }
}

///|
/// Embeds a response variant in a larger type using a partial projection.
pub fn[A, T] Variant::contramap(
  self : Variant[A],
  project : (T) -> A?,
  inject : (A) -> T,
) -> Variant[T] {
  {
    status: self.status,
    status_of: self.status_of.map(f => {
      value => {
        match project(value) {
          Some(value) => f(value)
          None => self.status
        }
      }
    }),
    dynamic_media: self.dynamic_media,
    matches: t => {
      match project(t) {
        Some(value) => (self.matches)(value)
        None => false
      }
    },
    media_type: self.media_type,
    schema: self.schema,
    item_schema: self.item_schema,
    headers: self.headers,
    header_schemas: self.header_schemas,
    description: self.description,
    attributes: self.attributes,
    encode: t => {
      match project(t) {
        Some(a) => (self.encode)(a)
        None => (@mttp_core.Headers::empty(), Empty)
      }
    },
    decode_bytes: match self.decode_bytes {
      Some(f) => Some((h, b) => inject(f(h, b)))
      None => None
    },
    decode_stream: match self.decode_stream {
      Some(f) => Some((h, s) => inject(f(h, s)))
      None => None
    },
  }
}

///|
/// tapir header[T] as an output (SC-03): a type-changing pair, like map2.
/// The client decoder reads the header; to_openapi documents it.
pub fn[T, H] Variant::and_header(
  self : Variant[T],
  name : String,
  codec : @schema.TextCodec[H],
) -> Variant[(T, H)] {
  let enc = self.encode
  let header_schemas = self.header_schemas.copy()
  header_schemas[name.to_lower()] = codec.schema()
  {
    status: self.status,
    status_of: self.status_of.map(f => value => f(value.0)),
    dynamic_media: self.dynamic_media,
    matches: v => (self.matches)(v.0),
    media_type: self.media_type,
    schema: self.schema,
    item_schema: self.item_schema,
    headers: [..self.headers, name],
    header_schemas,
    description: self.description,
    attributes: self.attributes,
    encode: v => {
      let (hs, body) = enc(v.0)
      (hs.add(name, codec.encode(v.1)), body)
    },
    decode_bytes: match self.decode_bytes {
      Some(f) =>
        Some((h, b) => {
          let t = f(h, b)
          guard h.headers.get(name) is Some(raw) else {
            raise DecodeError(h, message="missing header \{name}", body=b)
          }
          (t, codec.decode(raw))
        })
      None => None
    },
    decode_stream: match self.decode_stream {
      Some(f) =>
        Some((h, s) => {
          guard h.headers.get(name) is Some(raw) else {
            s.close()
            raise DecodeError(h, message="missing header \{name}", body=b"")
          }
          let header = codec.decode(raw) catch {
            error => raise DecodeError(h, message=error.message(), body=b"")
          }
          (f(h, s), header)
        })
      None => None
    },
  }
}

///|
/// A header that is always written (Cache-Control, a fixed Location).
pub fn[T] Variant::fixed_header(
  self : Variant[T],
  name : String,
  value : String,
) -> Variant[T] {
  let enc = self.encode
  let header_schemas = self.header_schemas.copy()
  header_schemas[name.to_lower()] = @schema.string
    .schema()
    .patch({ "const": Json(value) })
  {
    ..self,
    headers: [..self.headers, name],
    header_schemas,
    encode: v => {
      let (hs, body) = enc(v)
      (hs.add(name, value), body)
    },
  }
}

///|
/// An ordered collection of response variants for one output type.
struct Out[T, M] {
  mode : M
  variants : Array[Variant[T]]
  negotiate : Bool
}

///|
/// Creates an ordered output union; the first matching encoder is selected.
pub fn[T] one_of(variants : Array[Variant[T]]) -> Out[T, @client.Buffered] {
  { mode: @client.Buffered::{ }, variants: variants.copy(), negotiate: false, }
}

///|
/// Creates a single buffered body-codec output, defaulting to status 200.
pub fn[T] json_out(
  codec : @schema.BodyCodec[T],
  status~ : Int32 = 200,
) -> Out[T, @client.Buffered] {
  {
    mode: @client.Buffered::{ },
    variants: [json_variant(status, codec)],
    negotiate: false,
  }
}

///|
/// Creates a bodyless 204 output.
pub fn no_content() -> Out[Unit, @client.Buffered] {
  {
    mode: @client.Buffered::{ },
    variants: [empty_variant(204)],
    negotiate: false,
  }
}

///|
/// Pairs every output variant with a typed response header.
pub fn[T, H, M] Out::and_header(
  self : Out[T, M],
  name : String,
  codec : @schema.TextCodec[H],
) -> Out[(T, H), M] {
  {
    mode: self.mode,
    negotiate: self.negotiate,
    variants: self.variants.map(v => v.and_header(name, codec)),
  }
}

///|
/// Outside the generic `Out::docs` for the same reason as
/// `multipart_location`.
let invalid_accept : String = "Invalid Accept"

///|
let not_acceptable : String = "Not Acceptable"

///|
/// Returns metadata for each declared output variant.
pub fn[T, M] Out::docs(self : Out[T, M]) -> Array[VariantDoc] {
  let docs = self.variants.map(v => {
    let doc = v.doc()
    if self.negotiate {
      let headers = if doc.headers.iter().any(name => name.to_lower() == "vary") {
        doc.headers
      } else {
        [..doc.headers, "vary"]
      }
      let header_schemas = doc.header_schemas.copy()
      header_schemas["vary"] = @schema.string.schema()
      { ..doc, headers, header_schemas, }
    } else {
      doc
    }
  })
  if self.negotiate {
    docs.push(
      VariantDoc::new(400, headers=["vary"], description=invalid_accept),
    )
    docs.push(
      VariantDoc::new(406, headers=["vary"], description=not_acceptable),
    )
  }
  docs
}

///|
/// Set on a response by the endpoint that encoded it: the names of the
/// response headers its chosen variant declares (`and_header`,
/// `fixed_header`), in declaration order. `@router.cors` exposes them to
/// other origins, so a typed client there can read them.
pub let declared_headers : @mttp_core.AttributeKey[Array[String]] = @mttp_core.AttributeKey::new(
  "declared_headers",
)

///|
fn[T, M] Out::encode(
  self : Out[T, M],
  v : T,
  request_headers~ : @mttp_core.Headers = @mttp_core.Headers::empty(),
) -> @mttp_core.Response? {
  let mut variants = self.variants
  let mut selected_body : (@mttp_core.Headers, @mttp_core.Body)? = None
  if self.negotiate {
    let candidates = variants.filter(variant => (variant.matches)(v))
    if candidates.is_empty() {
      return None
    }
    let first = candidates[0]
    let first_status = match first.status_of {
      Some(status_of) => status_of(v)
      None => first.status
    }
    // Bodyless statuses have no representation even when the variant normally
    // carries one. Keep the usual ordered selection and discard its body below.
    if first_status == 204 ||
      first_status == 304 ||
      (first.media_type is None && !first.dynamic_media) {
      variants = [candidates[0]]
    } else {
      let encoded = candidates.map(variant => {
        // Streaming encoders transfer ownership without pulling the source.
        // Cache them too so every negotiation rejection can close the body.
        if variant.dynamic_media || variant.decode_stream is Some(_) {
          Some((variant.encode)(v))
        } else {
          None
        }
      })
      let offers = candidates.mapi((i, variant) => {
        match encoded[i] {
          Some((headers, _)) =>
            headers.get("content-type").unwrap_or("application/octet-stream")
          None => variant.media_type.unwrap_or("application/octet-stream")
        }
      })
      let choice = @representation.negotiate_media(request_headers, offers[:]) catch {
        _ => {
          for item in encoded {
            if item is Some((_, body)) {
              discard(body)
            }
          }
          return Some(
            @mttp_core.Response::new(
              400,
              headers=@mttp_core.Headers::of([("vary", "Accept")]),
            ),
          )
        }
      }
      let chosen = match choice {
        Offer(index) => Some(index)
        _ => None
      }
      for i, item in encoded {
        if chosen != Some(i) && item is Some((_, body)) {
          discard(body)
        }
      }
      match choice {
        Offer(index) => {
          variants = [candidates[index]]
          selected_body = encoded[index]
        }
        Unacceptable =>
          return Some(
            @mttp_core.Response::new(
              406,
              headers=@mttp_core.Headers::of([("vary", "Accept")]),
            ),
          )
        @representation.MediaChoice::.. => return None
      }
    }
  }
  for variant in variants {
    if (variant.matches)(v) {
      let status = match variant.status_of {
        Some(f) => f(v)
        None => variant.status
      }
      if status < 200 || status > 599 {
        if selected_body is Some((_, body)) {
          discard(body)
        }
        return None
      }
      let (headers, body) = selected_body.unwrap_or_else(() => {
        (variant.encode)(v)
      })
      let headers = if self.negotiate {
        headers.add("vary", "Accept")
      } else {
        headers
      }
      let response = if status == 204 || status == 304 {
        discard(body)
        @mttp_core.Response::new(status, headers~)
      } else {
        @mttp_core.Response::new(status, headers~, body~)
      }
      let attributes = if variant.headers.is_empty() {
        variant.attributes
      } else {
        variant.attributes.put(declared_headers, variant.headers.copy())
      }
      return Some({ ..response, attributes, })
    }
  }
  None
}

///|
fn media_matches(variant_media : String?, ct : String?) -> Bool {
  match (variant_media, ct) {
    (None, None) => true
    (None, Some(_)) | (Some(_), None) => false
    (Some(m), Some(c)) => media_type_token(m) == media_type_token(c)
  }
}

///|
/// Every variant whose (status, media type) matches the head, in
/// declaration order: a framework problem+json 404 never matches a
/// declared application/json 404 (I-02), and two declared variants at one
/// status are tried in turn (SC-04).
fn[T, M] Out::for_head(
  self : Out[T, M],
  head : @mttp_core.ResponseHead,
) -> Array[Variant[T]] {
  let ct = head.headers.get("content-type")
  self.variants.filter(v => {
    (v.status_of is Some(_) || v.status == head.status) &&
    (v.dynamic_media || media_matches(v.media_type, ct))
  })
}

///|
/// Buffered decode: first variant that decodes wins; Deserialization only
/// when every candidate failed.
fn[T, M] Out::decode_bytes(
  self : Out[T, M],
  head : @mttp_core.ResponseHead,
  body : Bytes,
) -> T? raise {
  let candidates = self.for_head(head)
  if candidates.is_empty() {
    return None
  }
  let mut last : Error = DecodeError(head, message="no buffered decoder", body~)
  for v in candidates {
    match v.decode_bytes {
      Some(f) =>
        return Some(f(head, body)) catch {
          DecodeError(_, ..) as e => {
            last = e
            continue
          }
          @schema.DecodeFailure(..) as e => {
            last = DecodeError(head, message=e.message(), body~)
            continue
          }
          error => raise error
        }
      None => last = DecodeError(head, message="streaming variant", body~)
    }
  }
  raise last
}

///|
/// The SSE fields `sse_out` writes beside an event's data: its `id`, its event
/// name (`event`; `""` or `"message"` leaves the event unnamed) and a `retry`
/// reconnection hint in milliseconds. Build it with `SseMeta::new`.
#derive(Eq, Debug)
pub(all) struct SseMeta {
  id : String?
  event : String
  retry : Int32?
}

///|
/// Creates event metadata; every field is absent by default.
///
/// ```mbt check
/// test {
///   let meta = @endpoint.SseMeta::new(id="7", event="update")
///   assert_eq(meta.id, Some("7"))
///   assert_eq(meta.retry, None)
/// }
/// ```
pub fn SseMeta::new(
  id? : String,
  event~ : String = "",
  retry? : Int32,
) -> SseMeta {
  { id, event, retry, }
}

///|
/// Compares all metadata fields.
pub extend SseMeta with Eq::{equal, not_equal}

///|
/// Debug representation of event metadata.
pub extend SseMeta with @debug.Debug::{to_repr}

///|
/// One typed event with its SSE fields. On a client, `id` is the stream's last
/// event ID as of this event (an `id` field stays in effect until another
/// replaces it), so it is the value to send back with `last_event_id()` when
/// resuming; `event` is the event name, `""` for an unnamed event (also one
/// named `message`); `retry` is the reconnection hint sent with this event.
/// Items of a stream made with `from_pull` or `from_array` have no SSE fields:
/// `id: None, event: "", retry: None`.
#derive(Eq, Debug)
pub(all) struct SseItem[T] {
  data : T
  id : String?
  event : String
  retry : Int32?
}

///|
/// Creates an item; the SSE fields are absent by default.
pub fn[T] SseItem::new(
  data : T,
  id? : String,
  event~ : String = "",
  retry? : Int32,
) -> SseItem[T] {
  { data, id, event, retry, }
}

///|
/// Compares the data and all SSE fields.
pub extend SseItem with Eq::{equal, not_equal}

///|
/// Debug representation of an item.
pub extend SseItem with @debug.Debug::{to_repr}

///|
/// Pull event streams; `channel` bridges a producer that pushes.
struct EventStream[T] {
  pull : async () -> SseItem[T]?
  close_ : () -> Unit
  mut closed : Bool
}

///|
/// Creates a pull stream with cleanup invoked once on EOF, error or close.
pub fn[T] EventStream::from_pull(
  next : async () -> T?,
  close : () -> Unit,
) -> EventStream[T] {
  {
    pull: () => next().map(data => SseItem::new(data)),
    close_: close,
    closed: false,
  }
}

///|
/// Creates a pull stream over the supplied ordered events.
pub fn[T] EventStream::from_array(items : Array[T]) -> EventStream[T] {
  let i : Ref[Int32] = { val: 0, }
  EventStream::from_pull(
    () => {
      if i.val < items.length() {
        i.val += 1
        Some(items[i.val - 1])
      } else {
        None
      }
    },
    () => (),
  )
}

///|
/// Consumes events in order and closes the source even when the callback fails.
pub async fn[T] EventStream::each(
  self : EventStream[T],
  f : async (T) -> Unit,
) -> Unit {
  defer self.close()
  while self.next_item() is Some(item) {
    f(item.data)
  }
}

///|
/// Consumes events with their SSE fields in order, like `each`, and closes the
/// source even when the callback fails.
pub async fn[T] EventStream::each_item(
  self : EventStream[T],
  f : async (SseItem[T]) -> Unit,
) -> Unit {
  defer self.close()
  while self.next_item() is Some(item) {
    f(item)
  }
}

///|
/// Pulls the next event, or `None` at the end; after the end every call
/// returns `None`. The stream closes itself at the end, on failure and on
/// cancellation; a caller that stops before the end calls `close` (a client
/// stream borrowed by `stream_request` or `call_with` is also closed when the
/// callback returns).
pub async fn[T] EventStream::next(self : EventStream[T]) -> T? {
  self.next_item().map(item => item.data)
}

///|
/// Pulls the next event with its SSE fields, as `next` does.
pub async fn[T] EventStream::next_item(self : EventStream[T]) -> SseItem[T]? {
  if self.closed {
    return None
  }
  errdefer self.close()
  let item = (self.pull)()
  if item is None {
    self.close()
  }
  item
}

///|
/// Closes the event source once, including when it was never read.
pub fn[T] EventStream::close(self : EventStream[T]) -> Unit {
  if !self.closed {
    self.closed = true
    (self.close_)()
  }
}

///|
/// A stream of `f` applied to each event, keeping each event's `id`, event
/// name and `retry`. The new stream owns this one: closing it, or reaching
/// its end, closes this one. Read only the new stream.
pub fn[T, U] EventStream::map(
  self : EventStream[T],
  f : (T) -> U,
) -> EventStream[U] {
  {
    pull: () => {
      self
      .next_item()
      .map(item => {
        SseItem::new(
          f(item.data),
          id?=item.id,
          event=item.event,
          retry?=item.retry,
        )
      })
    },
    close_: () => self.close(),
    closed: false,
  }
}

///|
/// The encoded side: a pull BodyStream over the event stream, written by the
/// adapter with backpressure and passed through Router-as-Backend unbuffered.
priv struct EventBody[T] {
  events : EventStream[T]
  encode : (T) -> Bytes raise @mttp_core.TransportError
  mut opened : Bool
  mut done : Bool
}

///|
/// The first piece of every event stream: an SSE comment. Servers pull a
/// stream's first piece before writing the response head, so that a producer
/// failing at once can still be answered with 500, and a stream may wait long
/// for its first event. Giving a piece at once makes every server, ours or a
/// host's, send the head now: a browser's `onopen` fires, a proxy does not
/// time the request out, and a host can attach shutdown handling to the
/// response. Every event-stream parser ignores a comment line, and the blank
/// line after it dispatches nothing, since no data was buffered.
let stream_opening : Bytes = b":\n\n"

///|
impl[T] @mttp_core.BodyStream for EventBody[T] with fn read_some(self) {
  if self.done {
    return None
  }
  if !self.opened {
    self.opened = true
    return Some(stream_opening)
  }
  errdefer @mttp_core.BodyStream::close(self)
  let next = self.events.next() catch {
    _ =>
      raise @mttp_core.TransportError(
        kind=Protocol,
        phase=Body,
        detail="event source failed",
      )
  }
  match next {
    Some(value) => Some((self.encode)(value))
    None => {
      self.done = true
      self.events.close()
      None
    }
  }
}

///|
impl[T] @mttp_core.BodyStream for EventBody[T] with fn close(self) {
  if !self.done {
    self.done = true
    self.events.close()
  }
}

///|
/// Streams events whose `data` is the codec's JSON. `meta` gives each value
/// its `id`, event name and `retry`; without it each event has data only. A
/// client reads the fields back with `EventStream::next_item` or `each_item`.
/// The response opens with an SSE comment, so its head is sent before the
/// first event. This is `sse_body_out(codec.body(), meta?)`; for data that is
/// not JSON, such as HTML for htmx, use `sse_body_out`.
pub fn[T] sse_out(
  codec : @schema.JsonCodec[T],
  meta? : (T) -> SseMeta,
) -> Out[EventStream[T], @client.Streaming] {
  sse_body_out(codec.body(), meta?)
}

///|
/// Outside the generic `sse_body_out` for the same reason as
/// `multipart_location`.
let event_stream_media_type : String? = Some("text/event-stream")

///|
/// Streams events whose `data` is the body codec's encoding of each value,
/// read as UTF-8 text; a client decodes `data` with the same codec. `meta`
/// gives each value its `id`, event name and `retry`, as for `sse_out`. An
/// encoding that is not UTF-8 ends the stream with a `TransportError` of kind
/// `Invalid`, since an event's data is text. Text with line breaks is sent as
/// several `data` lines, which a client joins with LF, so a CR or CRLF arrives
/// as LF. The response opens with an SSE comment, so its head is sent before
/// the first event.
///
/// For htmx's SSE extension, stream HTML fragments with `@schema.html_body`;
/// `EventStream::map` turns a stream of rows into one of HTML strings:
///
/// ```mbt check
/// test {
///   let rows = @endpoint.endpoint
///     .get("/rows")
///     .output(
///       @endpoint.sse_body_out(@schema.html_body, meta=_ => {
///         @endpoint.SseMeta::new(event="row")
///       }),
///     )
///   let server = rows.serve_public(_ => {
///     let ids = @endpoint.EventStream::from_array([1, 2])
///     Ok(ids.map(id => "<tr id=\"row-\{id}\">\n<td>\{id}</td>\n</tr>"))
///   })
///   @driver.run_sync(() => {
///     let response = server.dispatch(
///       @mttp_core.Request::get("/rows"),
///       Map([]),
///       @endpoint.DispatchContext::new(),
///     )
///     let text = @utf8.decode(response.body.read_all(max=1024))
///     assert_true(text.has_prefix(":\n\nevent: row\ndata: <tr id=\"row-1\">\n"))
///   })
/// }
/// ```
pub fn[T] sse_body_out(
  codec : @schema.BodyCodec[T],
  meta? : (T) -> SseMeta,
) -> Out[EventStream[T], @client.Streaming] {
  let defs = Map([])
  let problems = []
  let data_schema = codec.schema().reference(defs, problems~)
  // One parsed event, in the shape OpenAPI 3.2 gives text/event-stream items:
  // every field is a string except retry, and the codec's payload is
  // described as the content of the data string.
  let event_schema : @schema.Schema = {
    name: None,
    defs,
    problems,
    json: {
      "type": "object",
      "required": ["data"],
      "properties": {
        "event": { "type": "string" },
        "data": {
          "type": "string",
          "contentMediaType": codec.media_type(),
          "contentSchema": data_schema,
        },
        "id": { "type": "string" },
        "retry": { "type": "integer", "minimum": 0 },
      },
    },
  }
  // An event's data is text, so bytes that are not UTF-8 cannot be sent
  // unchanged; the stream fails rather than replace them.
  let encode = (value : T) => {
    let data = @utf8.decode(codec.encode(value)) catch {
      _ =>
        raise @mttp_core.TransportError(
          kind=Invalid,
          phase=Write,
          detail="SSE data is not UTF-8",
        )
    }
    let fields = match meta {
      Some(mapper) => mapper(value)
      None => SseMeta::new()
    }
    @sse.encode(@sse.SseEvent::{
      event: fields.event,
      data,
      id: fields.id,
      retry: fields.retry,
    })
  }
  let variant : Variant[EventStream[T]] = {
    status: 200,
    status_of: None,
    dynamic_media: false,
    matches: _ => true,
    media_type: event_stream_media_type,
    schema: Some(@schema.string.schema()),
    item_schema: Some(event_schema),
    headers: [],
    header_schemas: {},
    description: "event stream",
    attributes: @mttp_core.Attributes::empty().put(
      @mttp_core.close_on_shutdown, true,
    ),
    encode: es => {
      let body : &@mttp_core.BodyStream = EventBody::{
        events: es,
        encode,
        opened: false,
        done: false,
      }
      (
        @mttp_core.Headers::of([("content-type", "text/event-stream")]),
        Stream(@mttp_core.StreamBody::new(body)),
      )
    },
    decode_bytes: None,
    decode_stream: Some((h, stream) => {
      let reader = @sse.SseReader::new(stream)
      EventStream::{
        pull: () => {
          match reader.next_event() {
            None => None
            Some(event) => {
              let data = codec.decode(@mttp_core.encode_utf8(event.data)) catch {
                failure =>
                  raise DecodeError(h, message=failure.message(), body=b"")
              }
              // The parser names an unnamed event `message`; items use the
              // `""` that SseMeta writes for one, so meta round-trips.
              let name = if event.event == "message" { "" } else { event.event }
              Some(SseItem::{
                data,
                id: event.id,
                event: name,
                retry: event.retry,
              })
            }
          }
        },
        close_: () => reader.close(),
        closed: false,
      }
    }),
  }
  { mode: @client.Streaming::{ }, variants: [variant], negotiate: false, }
}

///|
/// Marker for an endpoint without declared application errors.
#derive(Debug, Eq)
pub(all) struct NoError {}

///|
/// Compares the no-error marker.
pub extend NoError with Eq::{equal, not_equal}

///|
fn no_errors() -> Out[NoError, @client.Buffered] {
  { mode: @client.Buffered::{ }, variants: [], negotiate: false, }
}

///|
/// Selects a matching output representation using Accept and adds Vary: Accept.
/// A refused offer produces 406; malformed or oversized Accept produces 400.
pub fn[T, M] Out::negotiated(self : Out[T, M]) -> Out[T, M] {
  { ..self, negotiate: true, }
}

///|
#derive(Debug)
priv suberror DecodeError {
  DecodeError(@mttp_core.ResponseHead, message~ : String, body~ : Bytes)
}
