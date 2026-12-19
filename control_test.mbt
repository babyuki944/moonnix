///|
test "tryEval catches throw and assertion, not abort" {
  let src =
    #|with builtins; [ (tryEval (throw "x")).success (tryEval (assert false; 1)).value (tryEval {x=throw "later";}).success ]
  assert_eq(@moonnix.eval_to_json(src).stringify(), "[false,false,true]")
  try @moonnix.eval_to_json("builtins.tryEval (abort \"fatal\")") catch {
    e => assert_true(Show::to_string(e).contains("fatal"))
  } noraise {
    _ => fail("abort is not catchable")
  }
}

///|
test "deepSeq terminates on cycles and forces hidden exceptions" {
  assert_eq(
    @moonnix.eval_to_json("builtins.deepSeq (rec {x = [x];}) 42").stringify(),
    "42",
  )
  let src =
    #|with builtins; (tryEval (deepSeq [ {bad=throw "x";} ] true)).success
  assert_eq(@moonnix.eval_to_json(src).stringify(), "false")
}

///|
test "hashString uses UTF-8 and source positions name the binding" {
  assert_eq(
    @moonnix.eval_to_json("builtins.hashString \"sha256\" \"abc\""),
    Json::string(
      "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
    ),
  )
  assert_eq(
    @moonnix.eval_to_json(
      "(builtins.unsafeGetAttrPos \"x\" {\n  x = 1; }).column",
    ).stringify(),
    "3",
  )
}

///|
test "derivation metadata is lazy but no store paths are synthesized" {
  let src =
    #|let d = derivation { name="demo"; builder="/bin/false"; system="test"; nested = throw "skip"; }; in d.drvAttrs.name
  assert_eq(@moonnix.eval_to_json(src), Json::string("demo"))
  try @moonnix.eval_to_json("(derivation {name=\"demo\";}).outPath") catch {
    error => assert_true(Show::to_string(error).contains("Nix store"))
  } noraise {
    _ => fail("unexpected output path")
  }
}

///|
test "output placeholders are deterministic without store access" {
  assert_eq(
    @moonnix.eval_to_json("placeholder \"out\""),
    Json::string("/1rz4g4znpzjwh1xymhjpm42vipw92pr73vdgl6xs1hycac8kf2n9"),
  )
  assert_eq(@moonnix.eval_to_json("builtins.break 42").stringify(), "42")
}
