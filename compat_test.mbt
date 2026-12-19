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

///|
test "context survives interpolation, addition and substring" {
  let src =
    #|with builtins; let s = appendContext "abc" { "/nix/store/00000000000000000000000000000000-a".path = true; };
    #|in [ (hasContext (substring 0 1 ("x" + "${s}"))) (s == "abc") (hasContext (unsafeDiscardStringContext s)) ]
  assert_eq(@moonnix.eval_to_json(src).stringify(), "[true,true,false]")
}

///|
test "recursive overrides replace bindings and interpolation respects conversion" {
  assert_eq(
    @moonnix.eval_to_json("(rec { a=1; b=a; __overrides = {a=2;}; }).b").stringify(),
    "2",
  )
  let src =
    #|"${{ __toString = self: self.outPath; outPath = "ok"; }}"
  assert_eq(@moonnix.eval_to_json(src), Json::string("ok"))
}

///|
test "nested with and functor capture lexical names" {
  let src = "let v=2; in with {v=9;}; with {x=3;}; { __functor = self: n: v + x + n; } 7"
  assert_eq(@moonnix.eval_to_json(src).stringify(), "12")
}

///|
test "or is accepted as an application argument but not a standalone variable" {
  try @moonnix.parse("let or = 4; in or") catch {
    e => assert_true(Show::to_string(e).contains("unexpected 'or'"))
  } noraise {
    _ => fail("standalone or must be rejected")
  }
  assert_eq(
    @moonnix.eval_to_json("let or = x: y: x || y; in (f: f true false) or").stringify(),
    "true",
  )
}
