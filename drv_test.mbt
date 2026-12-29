///|
test "parse derivation outputs, inputs and escapes" {
  let src =
    #|Derive([("out","/out","",""),("dev","/dev","","")],[("/x.drv",["lib","dev"])],["/source"],"aarch64-linux","/builder",["a\nb","a\"b","\\"],[("name","foo")])
  let d = @moonnix.parse_drv(src)
  assert_eq(d.outputs["dev"].path, "/dev")
  assert_eq(d.inputDrvs["/x.drv"], ["lib", "dev"])
  assert_eq(d.inputSrcs, ["/source"])
  assert_eq(d.builder, "/builder")
  assert_eq(d.args, ["a\nb", "a\"b", "\\"])
  assert_eq(d.env["name"], "foo")
}

///|
test "reject truncated and malformed derivations" {
  for
    bad in [
      "Derive([", "NotPresent()", "Derive([],[],[],\"s\",\"b\",[],[])garbage", "Derive([],[],[],\"s\",\"b\",[],[(\"k\",\"1\"),(\"k\",\"2\")])",
      "Derive([],[(\"x\",[])],[],\"s\",\"b\",[],[])",
    ] {
    try @moonnix.parse_drv(bad) catch {
      _ => ()
    } noraise {
      _ => fail("invalid term accepted")
    }
  }
}

///|
test "ATerm reports broken escapes at the responsible offset" {
  let prefix = "Derive([],[],[],\""
  for
    (tail, offset, reason) in [
      ("a\\", 2, "unfinished escape"),
      ("a\\q", 2, "unsupported string escape"),
      ("abc", 3, "unterminated string"),
    ] {
    try @moonnix.parse_drv(prefix + tail) catch {
      err =>
        assert_eq(
          Show::to_string(err),
          "ATerm offset \{prefix.length() + offset}: \{reason}",
        )
    } noraise {
      _ => fail("unterminated field accepted")
    }
  }
}

///|
test "ATerm preserves control characters and source argument order" {
  let src =
    #|Derive([],[],["/b","/a"],"sys","/tool",["x\ty","a\rb"],[("PATH","/bin")])
  let d = @moonnix.parse_drv(src)
  assert_eq(d.args, ["x\ty", "a\rb"])
  assert_eq(d.inputSrcs, ["/b", "/a"])
  assert_eq(d.env["PATH"], "/bin")
}
