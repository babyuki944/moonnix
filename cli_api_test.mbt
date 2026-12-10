///|
test "syntax JSON retains node kind and source position" {
  let json = @moonnix.ast_to_json("  42")
  assert_true(
    json
    is {
      "at": { "line": Number(1.0, ..), "column": Number(3.0, ..), .. },
      "kind": Array([String("Number"), String("42")]),
      ..
    },
  )
}

///|
test "AST conversion rejects a deep left-associated tree safely" {
  let source = "1 + ".repeat(220) + "1"
  try @moonnix.ast_to_json(source) catch {
    error =>
      assert_true(Show::to_string(error).contains("syntax tree nesting limit"))
  } noraise {
    _ => fail("expected a syntax depth diagnostic")
  }
}
