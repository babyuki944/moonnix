///|
test "AST snapshot includes operator associativity and locations" {
  let expression = @syntax.parse("1 + 2 * 3")
  debug_inspect(
    expression,
    content=(
      #|{
      #|  at: { offset: 0, line: 1, column: 1 },
      #|  kind: Binary(
      #|    "+",
      #|    { at: { offset: 0, line: 1, column: 1 }, kind: Number("1") },
      #|    {
      #|      at: { offset: 4, line: 1, column: 5 },
      #|      kind: Binary(
      #|        "*",
      #|        { at: { offset: 4, line: 1, column: 5 }, kind: Number("2") },
      #|        { at: { offset: 8, line: 1, column: 9 }, kind: Number("3") },
      #|      ),
      #|    },
      #|  ),
      #|}
    ),
  )
}

///|
test "nested interpolation can reenter ordinary strings" {
  let source =
    #|"outer ${"inner ${{ x = "ok"; }.x}"}"
  let expression = @syntax.parse(source)
  assert_true(
    expression.kind
    is Text(
      [Literal("outer "), Interpolation({ kind: Text(_), .. }), Literal("")],
    ),
  )
}

///|
test "paths and division use different tokens" {
  let path = @syntax.parse("./configs/base.nix")
  assert_true(path.kind is FilePath([Literal("./configs/base.nix")]))
  let division = @syntax.parse("8 / 4")
  assert_true(division.kind is Binary("/", _, _))
}

///|
test "application and list items" {
  let expression = @syntax.parse("[ f x (f x) ]")
  assert_true(
    expression.kind
    is List(
      [
        { kind: Variable("f"), .. },
        { kind: Variable("x"), .. },
        { kind: Apply(_, _), .. },
      ],
    ),
  )
}

///|
test "formal defaults and postfix alias" {
  let expression = @syntax.parse("{ a, b ? a, ... }@args: b")
  assert_true(
    expression.kind
    is Lambda(
      Pattern(
        [
          { name: "a", default_value: None, .. },
          { name: "b", default_value: Some(_), .. },
        ],
        true,
        Some("args"),
      ),
      _,
    ),
  )
}

///|
test "syntax error includes its source location and caret" {
  let source = "{\n  a = ;\n}"
  try @syntax.parse(source) catch {
    error =>
      inspect(
        error.render(source),
        content="2:7: syntax error: expected an expression\n  a = ;\n      ^",
      )
  } noraise {
    _ => fail("incomplete binding should fail to parse")
  }
}

///|
test "unterminated nested interpolation" {
  try @syntax.parse("\"${{ a = 1; }") catch {
    @syntax.Syntax(_, _) => ()
    other => fail("unexpected diagnostic: \{other}")
  } noraise {
    _ => fail("expected syntax error")
  }
}

///|
test "unterminated ordinary string" {
  try @syntax.parse("\"broken") catch {
    @syntax.Syntax(_, _) => ()
    other => fail("unexpected diagnostic: \{other}")
  } noraise {
    _ => fail("expected syntax error")
  }
}

///|
test "unterminated block comment" {
  try @syntax.parse("1 /* comment") catch {
    @syntax.Syntax(_, _) => ()
    other => fail("unexpected diagnostic: \{other}")
  } noraise {
    _ => fail("expected syntax error")
  }
}

///|
test "unclosed list" {
  try @syntax.parse("[1 2") catch {
    @syntax.Syntax(_, _) => ()
    other => fail("unexpected diagnostic: \{other}")
  } noraise {
    _ => fail("expected syntax error")
  }
}

///|
test "invalid binding" {
  try @syntax.parse("{ a 1; }") catch {
    @syntax.Syntax(_, _) => ()
    other => fail("unexpected diagnostic: \{other}")
  } noraise {
    _ => fail("expected syntax error")
  }
}

///|
test "missing in" {
  try @syntax.parse("let x = 1;") catch {
    @syntax.Syntax(_, _) => ()
    other => fail("unexpected diagnostic: \{other}")
  } noraise {
    _ => fail("expected syntax error")
  }
}

///|
test "missing else" {
  try @syntax.parse("if true then 1") catch {
    @syntax.Syntax(_, _) => ()
    other => fail("unexpected diagnostic: \{other}")
  } noraise {
    _ => fail("expected syntax error")
  }
}

///|
test "unexpected closing token" {
  try @syntax.parse("1 )") catch {
    @syntax.Syntax(_, _) => ()
    other => fail("unexpected diagnostic: \{other}")
  } noraise {
    _ => fail("expected syntax error")
  }
}

///|
test "duplicate formal" {
  try @syntax.parse("{a, a}: a") catch {
    @syntax.Syntax(_, _) => ()
    other => fail("unexpected diagnostic: \{other}")
  } noraise {
    _ => fail("expected syntax error")
  }
}

///|
test "missing path component" {
  try @syntax.parse("x.") catch {
    @syntax.Syntax(_, _) => ()
    other => fail("unexpected diagnostic: \{other}")
  } noraise {
    _ => fail("expected syntax error")
  }
}

///|
test "invalid character" {
  try @syntax.parse("`x`") catch {
    @syntax.Syntax(_, _) => ()
    other => fail("unexpected diagnostic: \{other}")
  } noraise {
    _ => fail("expected syntax error")
  }
}

///|
test "nonassociative comparison" {
  try @syntax.parse("1 < 2 < 3") catch {
    @syntax.Syntax(_, _) => ()
    other => fail("unexpected diagnostic: \{other}")
  } noraise {
    _ => fail("expected syntax error")
  }
}

///|
test "invalid unparenthesized list operator" {
  try @syntax.parse("[ 1 + 2 ]") catch {
    @syntax.Syntax(_, _) => ()
    other => fail("unexpected diagnostic: \{other}")
  } noraise {
    _ => fail("expected syntax error")
  }
}
