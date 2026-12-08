///|
/// A pool of integer connections, each parked as
/// `(origin, id, user_agent, parked_at_ms)`, in parking order.
fn pool_of(
  parked : Array[(String, Int32, String?, Int64)],
  max_per_origin~ : Int32 = 4,
  idle_max_ms~ : Int32 = 100,
) -> IdlePool[Int32] {
  let pool = IdlePool::new(max_total=256, max_per_origin~, idle_max_ms~)
  for entry in parked {
    let (origin, conn, user_agent, parked_at_ms) = entry
    pool.next_id += 1L
    let id = pool.next_id
    pool.resources[id] = conn
    let entries = pool.control.parked
      .get(origin)
      .unwrap_or(@vector.Vector::empty())
    let entry : @control.Idle = {
      id,
      user_agent,
      parked_at_ms,
      opened_at_ms: parked_at_ms,
    }
    pool.control = {
      ..pool.control,
      parked: pool.control.parked.insert(origin, entries.push(entry)),
    }
  }
  pool
}

///|
/// The parked ids per origin, oldest first, e.g. `a[1 2] b[3]`.
fn parked_ids(pool : IdlePool[Int32]) -> String {
  let origins = []
  for origin, _ in pool.control.parked {
    origins.push(origin)
  }
  origins.sort()
  origins
  .map(origin => {
    let ids = pool.control.parked[origin]
      .iter()
      .map(idle => pool.resources[idle.id].to_string())
      .collect()
    origin + "[" + ids.join(" ") + "]"
  })
  .join(" ")
}

///|
fn sorted(conns : Array[Int32]) -> Array[Int32] {
  let copy = conns.copy()
  copy.sort()
  copy
}

///|
test "maximum connection age handles the boundary backward clocks overflow and disabled reuse" {
  for
    (born, now, limit, expired) in [
      (0L, 99L, 100, false),
      (0L, 100L, 100, true),
      (100L, 99L, 1, false),
      (100L, 99L, 0, true),
      (0L, 0L, 0, true),
      (0L, 0L, -1, true),
      (-9223372036854775808L, 9223372036854775807L, 100, true),
    ] {
    let pool : IdlePool[Int32] = IdlePool::new(
      max_total=4,
      max_per_origin=4,
      idle_max_ms=1000,
      max_connection_age_ms=limit,
    )
    assert_eq(pool.put("a", None, 1, now~, opened_at_ms=born), [])
    let (taken, closed) = pool.take("a", None, now~)
    assert_eq(taken, if expired { None } else { Some(1) })
    assert_eq(closed, if expired { [1] } else { [] })
  }
}

///|
test "take reuses the newest young connection with the same User-Agent" {
  // now = 1000 and idle_max_ms = 100, so a connection parked at 900 is expired.
  let rows : Array[
    (
      String,
      Array[(String, Int32, String?, Int64)],
      String?,
      Int32?,
      Array[Int32],
      String,
    ),
  ] = [
    ("empty pool", [], None, None, [], ""),
    (
      "age exactly idle_max is expired",
      [("a", 1, None, 900)],
      None,
      None,
      [1],
      "",
    ),
    ("age idle_max - 1 is reused", [("a", 1, None, 901)], None, Some(1), [], ""),
    (
      "User-Agent mismatch is skipped",
      [("a", 1, Some("x"), 950)],
      Some("y"),
      None,
      [],
      "a[1]",
    ),
    (
      "no User-Agent does not match one",
      [("a", 1, Some("x"), 950)],
      None,
      None,
      [],
      "a[1]",
    ),
    (
      "a User-Agent does not match none",
      [("a", 1, None, 950)],
      Some("x"),
      None,
      [],
      "a[1]",
    ),
    (
      "newest wins",
      [("a", 1, None, 950), ("a", 2, None, 960)],
      None,
      Some(2),
      [],
      "a[1]",
    ),
    (
      "expired entries older than the match are closed too",
      [("a", 1, None, 800), ("a", 2, None, 950)],
      None,
      Some(2),
      [1],
      "",
    ),
    (
      "expired entries before a mismatch are closed",
      [("a", 1, Some("x"), 950), ("a", 2, None, 850)],
      None,
      None,
      [2],
      "a[1]",
    ),
    (
      "expired entries of other origins are closed",
      [("b", 1, None, 800), ("a", 2, None, 950)],
      None,
      Some(2),
      [1],
      "",
    ),
    (
      "young entries of other origins stay",
      [("b", 1, None, 950), ("a", 2, None, 950)],
      None,
      Some(2),
      [],
      "b[1]",
    ),
    ("unknown origin", [("b", 1, None, 950)], None, None, [], "b[1]"),
  ]
  for row in rows {
    let (label, parked, user_agent, reused, closed, remaining) = row
    let pool = pool_of(parked)
    let (got, expired) = pool.take("a", user_agent, now=1000)
    assert_eq(got, reused, msg=label)
    assert_eq(sorted(expired), closed, msg=label)
    assert_eq(parked_ids(pool), remaining, msg=label)
  }
}

///|
test "put parks below the cap and hands back what it cannot keep" {
  // The connection being checked in is 99; now = 1000.
  let rows : Array[
    (
      String,
      Int32,
      Int32,
      Bool,
      Array[(String, Int32, String?, Int64)],
      Array[Int32],
      String,
    ),
  ] = [
    ("first park creates the origin", 1, 100, false, [], [], "a[99]"),
    ("below the cap parks", 2, 100, false, [("a", 1, None, 950)], [], "a[1 99]"),
    (
      "live == max closes the new one",
      1,
      100,
      false,
      [("a", 1, None, 950)],
      [99],
      "a[1]",
    ),
    (
      "another origin's count does not apply",
      1,
      100,
      false,
      [("b", 1, None, 950)],
      [],
      "a[99] b[1]",
    ),
    ("max_idle = 0 disables reuse", 0, 100, false, [], [99], ""),
    ("idle_max = 0 disables reuse", 4, 0, false, [], [99], ""),
    ("closed pool parks nothing", 4, 100, true, [], [99], ""),
    (
      "expired entries do not count toward the cap",
      1,
      100,
      false,
      [("a", 1, None, 800)],
      [1],
      "a[99]",
    ),
    (
      "expired entries of other origins are closed",
      4,
      100,
      false,
      [("b", 1, None, 800)],
      [1],
      "a[99]",
    ),
  ]
  for row in rows {
    let (
      label,
      max_per_origin,
      idle_max_ms,
      closed,
      parked,
      handed_back,
      remaining,
    ) = row
    let pool = pool_of(parked, max_per_origin~, idle_max_ms~)
    pool.control = { ..pool.control, closed, }
    let rejected = pool.put("a", None, 99, now=1000)
    assert_eq(sorted(rejected), handed_back, msg=label)
    assert_eq(parked_ids(pool), remaining, msg=label)
  }
}

///|
test "drain hands back every parked connection and closes the pool" {
  let pool = pool_of([
    ("a", 1, None, 950),
    ("b", 2, None, 950),
    ("a", 3, None, 960),
  ])
  assert_eq(pool.count(), 3)
  assert_eq(sorted(pool.drain()), [1, 2, 3])
  assert_eq(pool.count(), 0)
  assert_eq(pool.put("a", None, 4, now=1000), [4])
}

///|
test "idle pool total bound also bounds the origin index" {
  let pool : IdlePool[Int32] = IdlePool::new(
    max_total=2,
    max_per_origin=4,
    idle_max_ms=100,
  )
  assert_eq(pool.put("a", None, 1, now=0L), [])
  assert_eq(pool.put("b", None, 2, now=0L), [])
  assert_eq(pool.put("c", None, 3, now=0L), [3])
  assert_eq(pool.control.parked.length(), 2)
  let evicted = pool.put("c", None, 4, now=100L)
  // Both origins expire; their map traversal order is not a pool contract.
  evicted.sort()
  assert_eq(evicted, [1, 2])
  assert_eq(pool.count(), 1)
  assert_eq(pool.control.parked.length(), 1)
}
