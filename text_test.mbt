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
