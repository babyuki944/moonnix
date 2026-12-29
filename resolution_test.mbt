///|
test "closed expressions reject free names before forcing any values" {
  for
    source in [
      "let unused = missing; in 42", "{ ok = 42; bad = missing; }.ok", "if true then 42 else missing",
      "({ x ? missing }: x) { x = 42; }", "let f = x: missing; in 42", "let s = { inherit missing; }; in 42",
    ] {
    try @moonnix.eval(source) catch {
      @syntax.Syntax(_, reason) =>
        assert_true(reason.contains("undefined variable 'missing'"))
      other => fail(Show::to_string(other))
    } noraise {
      _ => fail("accepted free variable in " + source)
    }
  }
}

///|
test "resolving names never runs expressions, opens imports or forces dynamic scopes" {
  let traces = []
  let src =
    #|let unused = import ./missing.nix; x = throw "lazy";
    #|in with (builtins.trace "not demanded" {}); if true then 42 else dynamic
  let result = @moonnix.eval_in(src, "/main.nix", @vfs.memory(Map([])), trace=msg => {
    traces.push(msg)
  })
  assert_eq(result.stringify(), "42")
  assert_eq(traces, [])
}

///|
test "imports start closed and scoped imports see precisely their extra bindings" {
  let files = Map([
    ("main.nix", "let fromCaller = 123; in import ./dep.nix"),
    ("dep.nix", "let hidden = fromCaller; in 42"),
  ])
  try @moonnix.eval_files(files, "main.nix") catch {
    error => {
      let message = Show::to_string(error)
      assert_true(message.contains("undefined variable 'fromCaller'"))
      assert_true(message.contains("/dep.nix:1:14:"))
    }
  } noraise {
    _ => fail("import captured the caller")
  }
  files["main.nix"] = "scopedImport { fromCaller = throw \"unused\"; } ./dep.nix"
  assert_eq(@moonnix.eval_files(files, "main.nix").stringify(), "42")
  files["dep.nix"] = "fromCaller"
  files["main.nix"] = "[ (scopedImport {fromCaller = 1;} ./dep.nix) (scopedImport {fromCaller = 2;} ./dep.nix) ]"
  assert_eq(@moonnix.eval_files(files, "main.nix").stringify(), "[1,2]")
}

///|
test "a syntax error in a nested import identifies the offending source" {
  let files = Map([
    ("main.nix", "import ./pkg"),
    ("pkg/default.nix", "import ./broken.nix"),
    ("pkg/broken.nix", "let x = 1;\nin missing"),
  ])
  try @moonnix.eval_files(files, "main.nix") catch {
    error => {
      let message = Show::to_string(error)
      assert_true(message.contains("/pkg/broken.nix:2:4:"))
      assert_true(message.contains("in missing\n   ^"))
      assert_true(message.contains("/pkg/default.nix:"))
    }
  } noraise {
    _ => fail("expected an import diagnostic")
  }
}
