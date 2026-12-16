///|
test "OAuth2 router missing token has the Bearer status and challenge" {
  let flows : Array[@endpoint.OAuthFlow] = [
    ClientCredentials(token_url="https://id.test/token", refresh_url=None, scopes={}),
  ]
  let router = @router.Router::new([
    @endpoint.endpoint
    .get("/oauth")
    .security(@endpoint.oauth2(flows~))
    .serve(_ => Ok(()), (_, _) => Ok(())),
    @endpoint.endpoint
    .get("/bearer")
    .security(@endpoint.bearer())
    .serve(_ => Ok(()), (_, _) => Ok(())),
  ])
  @driver.run_sync(() => {
    let actual = router.dispatch(@mttp_core.Request::get("/oauth"))
    let expected = router.dispatch(@mttp_core.Request::get("/bearer"))
    assert_eq(actual.status, 401)
    assert_eq(actual.status, expected.status)
    assert_eq(actual.headers.get("www-authenticate"), Some("Bearer"))
    assert_eq(
      actual.headers.get("www-authenticate"),
      expected.headers.get("www-authenticate"),
    )
  })
}

///|
test "router refuses equivalent cross-method templates with inconsistent capture names" {
  let get = @endpoint.endpoint
    .get("/pets/{id}")
    .input(@endpoint.path("id", @schema.string))
    .serve_public(_ => Ok(()))
  let delete = @endpoint.endpoint
    .delete("/pets/{name}")
    .input(@endpoint.path("name", @schema.string))
    .serve_public(_ => Ok(()))
  for endpoints in [[get, delete], [delete, get]] {
    try ignore(@router.Router::new(endpoints)) catch {
      @endpoint.DefinitionError(problems) =>
        assert_true(
          problems
          .iter()
          .any(p => {
            p.fatal &&
            p.message.has_prefix(
              "path capture names differ from equivalent template ",
            )
          }),
        )
    } noraise {
      _ => fail("inconsistent route capture names accepted")
    }
  }
}

///|
test "literal routes win without falling through and HEAD OPTIONS are automatic" {
  let dynamic = @endpoint.endpoint
    .get("/items/{id}")
    .input(@endpoint.path("id", @schema.string))
    .output(@endpoint.json_out(@schema.text_body))
    .serve_public(id => Ok(id))
  let literal = @endpoint.endpoint.post("/items/new").serve_public(_ => Ok(()))
  let router = @router.Router::new([dynamic, literal])
  @driver.run_sync(() => {
    assert_eq(
      router.dispatch(@mttp_core.Request::get("/items/new")).status,
      405,
    )
    let response = router.dispatch(@mttp_core.Request::get("/items/abc"))
    assert_eq(response.body, @mttp_core.Bytes(b"abc"))
    assert_eq(
      response.attributes.get(@endpoint.route_template),
      Some("/items/{id}"),
    )
    let response = router.dispatch(@mttp_core.Request::new(Head, "/items/abc"))
    assert_eq(response.status, 200)
    assert_eq(response.body, @mttp_core.Empty)
    let response = router.dispatch(
      @mttp_core.Request::new(Options, "/items/abc"),
    )
    assert_eq(response.status, 204)
    assert_eq(response.headers.get("allow"), Some("GET, HEAD, OPTIONS"))
    assert_eq(router.dispatch(@mttp_core.Request::get("/unknown")).status, 404)
    assert_eq(router.dispatch(@mttp_core.Request::get("/bad path")).status, 400)
  })
}

///|
test "definition checks refuse ambiguous routes and repeated operation IDs" {
  let a = @endpoint.endpoint
    .get("/a/{id}")
    .input(@endpoint.path("id", @schema.string))
  let b = @endpoint.endpoint
    .get("/a/{other}")
    .input(@endpoint.path("other", @schema.string))
  let refused = try {
    ignore(
      @router.Router::new([
        a.serve_public(_ => Ok(())),
        b.serve_public(_ => Ok(())),
      ]),
    )
    false
  } catch {
    @endpoint.DefinitionError(_) => true
  }
  assert_true(refused)
  let docs = [
    @endpoint.endpoint.get("/one").operation_id("one").doc(),
    @endpoint.endpoint.post("/two").operation_id("one").doc(),
  ]
  assert_true(@endpoint.check_definitions(docs).iter().any(p => p.fatal))
  for
    doc in [
      @endpoint.endpoint.get("relative").doc(),
      @endpoint.endpoint
      .get("/{id}/{id}")
      .input(@endpoint.path("id", @schema.string))
      .doc(),
      @endpoint.endpoint.post("/negative").max_body_bytes(-1).doc(),
      @endpoint.endpoint.get("/empty/").doc(),
    ] {
    assert_true(!doc.problems().is_empty())
  }
}

///|
test "router backend strips local attributes and enforces closed state" {
  let router = @router.Router::new([
    @endpoint.endpoint
    .get("/ip")
    .input(@endpoint.attribute(@mttp_core.remote_addr))
    .output(@endpoint.json_out(@schema.text_body))
    .serve_public(address => Ok(address.unwrap_or("missing"))),
  ])
  @driver.run_sync(() => {
    let request = @mttp_core.Request::get("/ip").attribute(
      @mttp_core.remote_addr, "caller",
    )
    let response = router.send(request, @mttp_core.SendOptions::default())
    assert_eq(response.body, @mttp_core.Bytes(b"in-process"))
    // In process, the request's own scheme stands for the connection's.
    let scheme_router = @router.Router::new([
      @endpoint.endpoint
      .get("/scheme")
      .input(@endpoint.attribute(@mttp_core.connection_scheme))
      .output(@endpoint.json_out(@schema.text_body))
      .serve_public(scheme => Ok(scheme.unwrap_or("unset"))),
    ])
    for case in [("https://app.test/scheme", b"https"), ("/scheme", b"http")] {
      let (url, want) = case
      let r = scheme_router.send(
        @mttp_core.Request::get(url),
        @mttp_core.SendOptions::default(),
      )
      assert_eq(r.body, @mttp_core.Bytes(want))
    }
    scheme_router.close()
    assert_eq(response.attributes.get(@endpoint.route_template), None)
    router.close()
    router.close()
    let refused = try {
      ignore(router.send(request, @mttp_core.SendOptions::default()))
      false
    } catch {
      @mttp_core.TransportError(kind=Closed, ..) => true
      _ => false
    }
    assert_true(refused)
    assert_eq(router.dispatch(request).status, 503)
  })
}

///|
test "exact paths outrank empty rests regardless of route registration order" {
  let exact = @endpoint.endpoint
    .get("/a")
    .output(@endpoint.text_out())
    .serve_public(_ => Ok("exact"))
  let rest = @endpoint.endpoint
    .get("/a/{tail...}")
    .input(@endpoint.paths("tail"))
    .output(@endpoint.text_out())
    .serve_public(_ => Ok("rest"))
  for endpoints in [[exact, rest], [rest, exact]] {
    let router = @router.Router::new(endpoints)
    assert_eq(router.docs().length(), 2)
    @driver.run_sync(() => {
      assert_eq(
        router.dispatch(@mttp_core.Request::get("/a")).body,
        @mttp_core.Bytes(b"exact"),
      )
      assert_eq(router.dispatch(@mttp_core.Request::get("/")).status, 404)
      assert_eq(
        router.dispatch(@mttp_core.Request::get("/a/b")).body,
        @mttp_core.Bytes(b"rest"),
      )
    })
  }
}

///|
test "middleware forwarded requests are validated before route decoding" {
  let middleware : @router.Middleware = (request, next) => {
    next({ ..request, url: "http://[", })
  }
  let router = @router.Router::new([], options={
    ..@router.ServerOptions::default(),
    middleware: [middleware],
  })
  @driver.run_sync(() => {
    assert_eq(router.dispatch(@mttp_core.Request::get("/")).status, 400)
  })
}

///|
test "authentication failures are opaque with a challenge" {
  let router = @router.Router::new([
    @endpoint.endpoint
    .get("/private")
    .security(@endpoint.bearer())
    .serve(_ => Ok(()), (_, _) => Ok(())),
  ])
  @driver.run_sync(() => {
    let response = router.dispatch(@mttp_core.Request::get("/private"))
    assert_eq(response.status, 401)
    assert_eq(response.headers.get("www-authenticate"), Some("Bearer"))
    assert_eq(
      response.headers.get("content-type"),
      Some("application/problem+json"),
    )
  })
}

///|
/// A router built in a top-level definition, as an application or a
/// JavaScript entry writes it.
let must_router : @router.Router = @router.Router::must([
  @endpoint.endpoint
  .get("/ping")
  .output(@endpoint.text_out())
  .serve_public(_ => Ok("pong")),
])

///|
test "Router::must builds a checked router in a top-level definition" {
  @driver.run_sync(() => {
    let response = must_router.dispatch(@mttp_core.Request::get("/ping"))
    assert_eq(response.status, 200)
  })
}

///|
fn duplicate_route() -> Array[@endpoint.ServerEndpoint] {
  let duplicate = @endpoint.endpoint
    .get("/twice")
    .output(@endpoint.text_out())
    .serve_public(_ => Ok("x"))
  [duplicate, duplicate]
}

///|
#cfg(not(target="native"))
test "panic Router::must aborts on a definition problem" {
  ignore(@router.Router::must(duplicate_route()))
}

///|
/// The native test driver marks panic tests unsupported. The runtime gate
/// runs just this case again in a child to observe the actual abort.
#cfg(target="native")
test "Router::must rejects a duplicate route" {
  let routes = duplicate_route()
  if @env.get_env_var("MTTP_PROBE_ROUTER_ABORT") == Some("1") {
    ignore(@router.Router::must(routes))
    return
  }
  try ignore(@router.Router::new(routes)) catch {
    @endpoint.DefinitionError(problems) =>
      assert_true(
        problems
        .iter()
        .any(p => p.fatal && p.message == "conflicts with /twice"),
      )
  } noraise {
    _ => fail("the duplicate route was accepted")
  }
}
