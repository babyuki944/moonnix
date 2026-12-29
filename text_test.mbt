///|
test "versions, pre-release and name split" {
  let source =
    #|with builtins; [ (compareVersions "1.0pre1" "1.0") (compareVersions "2.10" "2.3") (parseDrvName "lib-a-2.1").version ]
  assert_eq(@moonnix.eval_to_json(source).stringify(), "[-1,1,\"2.1\"]")
}

///|
test "POSIX captures and nonparticipating split groups" {
  let source =
    #|with builtins; [ (match "[[:space:]]+([[:upper:]]+)" "  OK") (split "(a)|(b)" "ab") ]
  assert_eq(
    @moonnix.eval_to_json(source).stringify(),
    "[[\"OK\"],[\"\",[\"a\",null],\"\",[null,\"b\"],\"\"]]",
  )
}

///|
test "replacement is lazy and advances by character" {
  let src =
    #|builtins.replaceStrings ["z" ""] [(throw "unused") "-"] "a月"
  assert_eq(@moonnix.eval_to_json(src), Json::string("-a-月-"))
}

///|
test "TOML decoding and XML escaping" {
  let src =
    #|(builtins.fromTOML "[service]\nport=8080").service.port
  assert_eq(@moonnix.eval_to_json(src).stringify(), "8080")
  assert_true(
    @moonnix.eval_to_json("builtins.toXML \"<a>\"")
    .stringify()
    .contains("&lt;a&gt;"),
  )
}

///|
test "XML retains parameter shapes and escapes nested keys and values" {
  let src =
    #|builtins.toXML { "a&b" = [ null true "<&>" (x: x) ({ a, ... }@all: a) ]; }
  guard @moonnix.eval_to_json(src) is String(xml) else { fail("expected XML") }
  for
    fragment in [
      "<attrs>", "<attr name=\"a&amp;b\">", "<list>", "<null />", "<bool value=\"true\" />",
      "<string value=\"&lt;&amp;&gt;\" />", "<varpat name=\"x\" />", "<attrspat ellipsis=\"1\" name=\"all\">",
      "<attr name=\"a\" />", "</attrspat>", "</function>", "</list>", "</attr>",
      "</attrs>",
    ] {
    assert_true(xml.contains(fragment[:]))
  }
}

///|
test "concatenating contextual strings merges shared outputs once" {
  let src =
    #|with builtins; let
    #|  drv = "/nix/store/00000000000000000000000000000000-demo.drv";
    #|  a = appendContext "a" { ${drv}.outputs = ["dev" "out"]; };
    #|  b = appendContext "b" { ${drv}.outputs = ["out" "lib"]; };
    #|  c = appendContext "c" { ${drv}.allOutputs = true; };
    #|in [ (getContext (a + b)).${drv}.outputs (getContext (unsafeDiscardOutputDependency c)).${drv}.path ]
  assert_eq(
    @moonnix.eval_to_json(src).stringify(),
    "[[\"dev\",\"out\",\"lib\"],true]",
  )
}
