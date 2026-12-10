///|
test "infix precedence" {
  assert_eq(@moonnix.eval_to_json("1 + 2 * 3").stringify(), "7")
}

///|
test "parenthesized precedence" {
  assert_eq(@moonnix.eval_to_json("(1 + 2) * 3").stringify(), "9")
}

///|
test "arithmetic is left associative" {
  assert_eq(@moonnix.eval_to_json("18 - 5 - 2").stringify(), "11")
}

///|
test "integer division truncates" {
  assert_eq(@moonnix.eval_to_json("(-7) / 2").stringify(), "-3")
}

///|
test "mixed numeric arithmetic" {
  assert_eq(@moonnix.eval_to_json("0.5 + 2").stringify(), "2.5")
}

///|
test "large integer JSON is exact" {
  assert_eq(
    @moonnix.eval_to_json("9223372036854775807").stringify(),
    "9223372036854775807",
  )
}

///|
test "short circuit conjunction" {
  assert_eq(
    @moonnix.eval_to_json("false && throw \"unused\"").stringify(),
    "false",
  )
}

///|
test "short circuit disjunction" {
  assert_eq(
    @moonnix.eval_to_json("true || throw \"unused\"").stringify(),
    "true",
  )
}

///|
test "short circuit implication" {
  assert_eq(
    @moonnix.eval_to_json("false -> throw \"unused\"").stringify(),
    "true",
  )
}

///|
test "boolean precedence" {
  assert_eq(
    @moonnix.eval_to_json("!false && false || true").stringify(),
    "true",
  )
}

///|
test "condition skips its unchosen branch" {
  assert_eq(
    @moonnix.eval_to_json("if true then 42 else throw \"unused\"").stringify(),
    "42",
  )
}

///|
test "assert yields its body" {
  assert_eq(@moonnix.eval_to_json("assert 3 > 0; 7").stringify(), "7")
}

///|
test "attribute fields are lazy" {
  assert_eq(
    @moonnix.eval_to_json("{ ok = 42; unused = throw \"unused\"; }.ok").stringify(),
    "42",
  )
}

///|
test "has attribute is lazy even at the selected leaf" {
  assert_eq(
    @moonnix.eval_to_json("{ unused = throw \"unused\"; } ? unused").stringify(),
    "true",
  )
}

///|
test "has attribute works across nested paths" {
  assert_eq(@moonnix.eval_to_json("{ a.b = 1; } ? a.b").stringify(), "true")
}

///|
test "missing attribute has a lazy fallback" {
  assert_eq(@moonnix.eval_to_json("({}.missing or 3)").stringify(), "3")
}

///|
test "existing attribute skips fallback" {
  assert_eq(
    @moonnix.eval_to_json("{ a = 7; }.a or (throw \"unused\")").stringify(),
    "7",
  )
}

///|
test "nested attribute paths merge" {
  assert_eq(
    @moonnix.eval_to_json("{ a.b = 1; a.c = 2; }").stringify(),
    "{\"a\":{\"b\":1,\"c\":2}}",
  )
}

///|
test "literal sets and dotted definitions merge" {
  assert_eq(
    @moonnix.eval_to_json("{ a = { b = 1; }; a.c = 2; }").stringify(),
    "{\"a\":{\"b\":1,\"c\":2}}",
  )
}

///|
test "set update replaces the right-hand field" {
  assert_eq(
    @moonnix.eval_to_json("{ a = 0; b = 1; } // { a = 2; }").stringify(),
    "{\"a\":2,\"b\":1}",
  )
}

///|
test "plain inherit captures the enclosing scope" {
  assert_eq(
    @moonnix.eval_to_json("let a = 3; in rec { inherit a; b = a + 1; }").stringify(),
    "{\"a\":3,\"b\":4}",
  )
}

///|
test "inherit from a set" {
  assert_eq(
    @moonnix.eval_to_json("{ inherit ({ a = 2; b = 3; }) a b; }").stringify(),
    "{\"a\":2,\"b\":3}",
  )
}

///|
test "recursive set sibling lookup" {
  assert_eq(
    @moonnix.eval_to_json("rec { b = a + 2; a = 4; }").stringify(),
    "{\"a\":4,\"b\":6}",
  )
}

///|
test "forward lexical references" {
  assert_eq(
    @moonnix.eval_to_json("let b = a + 1; a = 5; in b").stringify(),
    "6",
  )
}

///|
test "unused let binding is lazy" {
  assert_eq(
    @moonnix.eval_to_json("let unused = throw \"unused\"; in 4").stringify(),
    "4",
  )
}

///|
test "argument is a lazy thunk" {
  assert_eq(@moonnix.eval_to_json("(x: 4) (throw \"unused\")").stringify(), "4")
}

///|
test "closures capture lexical bindings" {
  assert_eq(
    @moonnix.eval_to_json("let n = 2; f = x: x + n; in let n = 20; in f 3").stringify(),
    "5",
  )
}

///|
test "curried functions apply left to right" {
  assert_eq(@moonnix.eval_to_json("(x: y: x - y) 9 4").stringify(), "5")
}

///|
test "destructuring defaults can use other formals" {
  assert_eq(
    @moonnix.eval_to_json("({ b ? a + 1, a }: b) { a = 3; }").stringify(),
    "4",
  )
}

///|
test "ellipsis accepts extra attributes" {
  assert_eq(
    @moonnix.eval_to_json("({ a, ... }: a) { a = 4; b = 3; }").stringify(),
    "4",
  )
}

///|
test "prefix alias sees original arguments" {
  assert_eq(
    @moonnix.eval_to_json("(args@{ a ? 4, ... }: args ? a) {}").stringify(),
    "false",
  )
}

///|
test "postfix alias sees extra arguments" {
  assert_eq(
    @moonnix.eval_to_json("({ ... }@args: args.a) { a = 4; }").stringify(),
    "4",
  )
}

///|
test "lexical lookup precedes a with scope" {
  assert_eq(
    @moonnix.eval_to_json("let a = 9; in with { a = 1; }; a").stringify(),
    "9",
  )
}

///|
test "with lookup walks from inner to outer" {
  assert_eq(
    @moonnix.eval_to_json("with { a = 5; }; with { b = 3; }; a + b").stringify(),
    "8",
  )
}

///|
test "lexical lookup skips unused with source" {
  assert_eq(
    @moonnix.eval_to_json("with (throw \"unused\"); 7").stringify(),
    "7",
  )
}

///|
test "dynamic string attribute name" {
  assert_eq(
    @moonnix.eval_to_json("let key = \"a\"; in { ${key} = 8; }.a").stringify(),
    "8",
  )
}

///|
test "null dynamic attribute names are omitted" {
  assert_eq(
    @moonnix.eval_to_json("{ ${null} = 1; b = 2; }").stringify(),
    "{\"b\":2}",
  )
}

///|
test "nested interpolated strings evaluate" {
  assert_eq(
    @moonnix.eval_to_json("\"x${\"y${\"z\"}\"}\"").stringify(),
    "\"xyz\"",
  )
}

///|
test "list append remains shallow" {
  assert_eq(@moonnix.eval_to_json("[ 1 2 ] ++ [ 3 ]").stringify(), "[1,2,3]")
}

///|
test "lists and sets compare structurally" {
  assert_eq(
    @moonnix.eval_to_json("[ { a = 2; } ] == [ { a = 2; } ]").stringify(),
    "true",
  )
}

///|
test "a cyclic attribute set equals itself" {
  assert_eq(
    @moonnix.eval_to_json("let x = { x = x; }; in x == x").stringify(),
    "true",
  )
}

///|
test "direct thunk recursion" {
  try @moonnix.eval_to_json("rec { a = a; }.a") catch {
    error => assert_true(Show::to_string(error).contains("infinite recursion"))
  } noraise {
    _ => fail("expected an evaluation diagnostic")
  }
}

///|
test "mutual thunk recursion" {
  try @moonnix.eval_to_json("let a = b; b = a; in a") catch {
    error => assert_true(Show::to_string(error).contains("infinite recursion"))
  } noraise {
    _ => fail("expected an evaluation diagnostic")
  }
}

///|
test "unbounded function calls end safely" {
  try @moonnix.eval_to_json("let f = x: f x; in f 0") catch {
    error =>
      assert_true(Show::to_string(error).contains("nesting limit exceeded"))
  } noraise {
    _ => fail("expected an evaluation diagnostic")
  }
}

///|
test "cyclic JSON ends safely" {
  try @moonnix.eval_to_json("let f = { a = f; }; in f") catch {
    error =>
      assert_true(Show::to_string(error).contains("nesting limit exceeded"))
  } noraise {
    _ => fail("expected an evaluation diagnostic")
  }
}

///|
test "overflow raises a diagnostic" {
  try @moonnix.eval_to_json("9223372036854775807 + 1") catch {
    error => assert_true(Show::to_string(error).contains("integer overflow"))
  } noraise {
    _ => fail("expected an evaluation diagnostic")
  }
}

///|
test "division by zero raises a diagnostic" {
  try @moonnix.eval_to_json("1 / 0") catch {
    error => assert_true(Show::to_string(error).contains("division by zero"))
  } noraise {
    _ => fail("expected an evaluation diagnostic")
  }
}

///|
test "invalid condition type" {
  try @moonnix.eval_to_json("if 1 then 2 else 3") catch {
    error => assert_true(Show::to_string(error).contains("expected a bool"))
  } noraise {
    _ => fail("expected an evaluation diagnostic")
  }
}

///|
test "assert false diagnostic" {
  try @moonnix.eval_to_json("assert false; 1") catch {
    error => assert_true(Show::to_string(error).contains("assertion failed"))
  } noraise {
    _ => fail("expected an evaluation diagnostic")
  }
}

///|
test "no function call on an integer" {
  try @moonnix.eval_to_json("1 2") catch {
    error =>
      assert_true(
        Show::to_string(error).contains("cannot call value of type int"),
      )
  } noraise {
    _ => fail("expected an evaluation diagnostic")
  }
}

///|
test "absent formal is rejected" {
  try @moonnix.eval_to_json("({ a }: a) {}") catch {
    error =>
      assert_true(Show::to_string(error).contains("missing argument 'a'"))
  } noraise {
    _ => fail("expected an evaluation diagnostic")
  }
}

///|
test "extra formal is rejected" {
  try @moonnix.eval_to_json("({ a }: a) { a = 1; b = 2; }") catch {
    error =>
      assert_true(Show::to_string(error).contains("unexpected attribute"))
  } noraise {
    _ => fail("expected an evaluation diagnostic")
  }
}

///|
test "strict JSON rejects closures" {
  try @moonnix.eval_to_json("x: x") catch {
    error =>
      assert_true(
        Show::to_string(error).contains("function cannot be converted"),
      )
  } noraise {
    _ => fail("expected an evaluation diagnostic")
  }
}

///|
test "duplicate bindings are diagnosed" {
  try @moonnix.eval_to_json("{ a = 1; a = 2; }") catch {
    error => assert_true(Show::to_string(error).contains("already defined"))
  } noraise {
    _ => fail("expected an evaluation diagnostic")
  }
}
