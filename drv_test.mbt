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
