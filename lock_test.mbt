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
