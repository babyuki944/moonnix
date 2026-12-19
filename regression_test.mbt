///|
test "large application inputs fail safely" {
  for
    src in [
      "let loop = x: loop (x + 1); in loop 0", "builtins.genList (x: x) 9999999999",
      "builtins.substring (-1) 2 \"a\"", "builtins.match \"(unfinished\" \"\"", "builtins.readFile /not-granted",
      "builtins.fromTOML \"birth = 2026-01-01\"", "let a=b; b=a; in a", "{x=1;}.absent",
    ] {
    try @moonnix.eval_to_json(src) catch {
      _ => ()
    } noraise {
      _ => fail("accepted " + src)
    }
  }
}

///|
test "trace observes memoization without forcing an unused binding" {
  let log = []
  let source =
    #|let x = builtins.trace "first" 21; y = builtins.trace "unused" 0; in x + x
  let value = @moonnix.eval_in(source, "/app.nix", @vfs.memory(Map([])), trace=message => {
    log.push(message)
  })
  assert_eq(value.stringify(), "42")
  assert_eq(log, ["first"])
}

///|
test "UTF-8 and empty regex captures" {
  let source =
    #|builtins.split "(x)|(y)" "月xλ"
  assert_eq(
    @moonnix.eval_to_json(source).stringify(),
    "[\"月\",[\"x\",null],\"λ\"]",
  )
}

///|
test "aliases and lazy fallback preserve the source value" {
  assert_eq(
    @moonnix.eval_to_json("({x ? 7}@args: args.x or x) {}").stringify(),
    "7",
  )
  assert_eq(
    @moonnix.eval_to_json("({ x=2; }.x or (throw \"bad\"))").stringify(),
    "2",
  )
}
