///|
test "follow inputs from a custom root and report unreachable nodes" {
  let source =
    #|{"version":7,"root":"a","nodes":{"a":{"inputs":{"b":"b1","x":["b","x"]}},"b1":{"inputs":{"x":"leaf","parent":[]}},"leaf":{},"old":{}}}
  let g = @moonnix.parse_flake_lock(source)
  assert_eq(g.edges["a"]["x"], "leaf")
  assert_eq(g.edges["b1"]["parent"], "a")
  assert_eq(g.orphans, ["old"])
}

///|
test "reject invalid versions, dangling edges and recursive follows" {
  for
    doc in [
      "{\"version\":6,\"nodes\":{\"a\":{}},\"root\":\"a\"}", "{\"version\":7,\"nodes\":{\"a\":{\"inputs\":{\"b\":\"bad\"}}},\"root\":\"a\"}",
      "{\"version\":7,\"nodes\":{\"a\":{\"inputs\":{\"b\":[\"c\"],\"c\":[\"b\"]}}},\"root\":\"a\"}",
      "{\"version\":7,\"nodes\":{\"a\":{\"inputs\":{\"b\":[true]}}},\"root\":\"a\"}",
    ] {
    try @moonnix.parse_flake_lock(doc) catch {
      _ => ()
    } noraise {
      _ => fail("invalid lock accepted")
    }
  }
}

///|
test "lock reader distinguishes malformed structures and unresolved follows" {
  for
    (fragment, expected) in [
      ("null", "node r must be an object"),
      ("{\"locked\":42}", "invalid locked on r"),
      ("{\"original\":true}", "invalid original on r"),
      ("{\"inputs\":[]}", "invalid inputs on r"),
      ("{\"inputs\":{\"bad\":false}}", "expected a node id or a follows path"),
      ("{\"inputs\":{\"bad\":[\"absent\"]}}", "missing input r.absent"),
    ] {
    let source = "{\"version\":7,\"root\":\"r\",\"nodes\":{\"r\":" +
      fragment +
      "}}"
    try @moonnix.parse_flake_lock(source) catch {
      err => assert_eq(Show::to_string(err), expected)
    } noraise {
      _ => fail("bad lock accepted " + fragment)
    }
  }
}

///|
test "real node cycles are allowed and orphan reports are sorted" {
  let source =
    #|{"version":7,"root":"r","nodes":{"r":{"inputs":{"lib":"p"}},"z":{},"p":{"inputs":{"self":"p","back":"r"}},"a":{}}}
  let graph = @moonnix.parse_flake_lock(source)
  assert_eq(graph.edges["p"]["back"], "r")
  assert_eq(graph.edges["p"]["self"], "p")
  assert_eq(graph.orphans, ["a", "z"])
}
