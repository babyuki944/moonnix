///|
test "legacy let is a recursive set selecting body" {
  assert_eq(
    @moonnix.eval_to_json("let { x = 21; body = x * 2; }").stringify(),
    "42",
  )
}

///|
test "URI and search path AST" {
  assert_eq(
    @moonnix.eval_to_json("https://example.org/x?q=5"),
    Json::string("https://example.org/x?q=5"),
  )
  ignore(@moonnix.parse("<nixpkgs/lib>"))
}

///|
test "merge nested declarations and detect static conflicts before evaluation" {
  assert_eq(
    @moonnix.eval_to_json("{ a.b = 2; a = { c = 3; }; }.a.c").stringify(),
    "3",
  )
  for source in ["{ a.b = 1; a = { b = 2; }; }", "let a = 1; a = 2; in 3"] {
    try @moonnix.parse(source) catch {
      e => assert_true(Show::to_string(e).contains("already defined"))
    } noraise {
      _ => fail("duplicate")
    }
  }
}

///|
test "closed AST checks names with recursive bindings and dynamic with scopes" {
  ignore(@moonnix.ast_to_json("with {}; f 1"))
  ignore(@moonnix.ast_to_json("let x = y; y = 3; in x"))
  try @moonnix.ast_to_json("x: y") catch {
    e => assert_true(Show::to_string(e).contains("undefined"))
  } noraise {
    _ => fail("expected an unbound variable")
  }
}
