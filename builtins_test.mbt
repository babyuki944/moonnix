///|
test "map applies a curried lambda" {
  assert_eq(
    @moonnix.eval_to_json("builtins.map (x: x * 2) [ 1 2 3 ]").stringify(
      escape_slash=false,
    ),
    "[2,4,6]",
  )
}

///|
test "map results are lazy" {
  assert_eq(
    @moonnix.eval_to_json(
      "builtins.length (builtins.map (x: throw \"unused\") [ 1 2 ])",
    ).stringify(escape_slash=false),
    "2",
  )
}

///|
test "filter keeps matching items" {
  assert_eq(
    @moonnix.eval_to_json("builtins.filter (x: x > 2) [ 1 3 2 4 ]").stringify(
      escape_slash=false,
    ),
    "[3,4]",
  )
}

///|
test "strict fold visits items in order" {
  assert_eq(
    @moonnix.eval_to_json("builtins.foldl' (a: b: a - b) 12 [ 1 2 3 ]").stringify(
      escape_slash=false,
    ),
    "6",
  )
}

///|
test "empty fold returns the initial value" {
  assert_eq(
    @moonnix.eval_to_json("builtins.foldl' (a: b: a + b) 13 []").stringify(
      escape_slash=false,
    ),
    "13",
  )
}

///|
test "length never forces list items" {
  assert_eq(
    @moonnix.eval_to_json("builtins.length [ (throw \"unused\") ]").stringify(
      escape_slash=false,
    ),
    "1",
  )
}

///|
test "head forces only the first item" {
  assert_eq(
    @moonnix.eval_to_json("builtins.head [ 3 (throw \"unused\") ]").stringify(
      escape_slash=false,
    ),
    "3",
  )
}

///|
test "tail drops an unforced item" {
  assert_eq(
    @moonnix.eval_to_json("builtins.tail [ (throw \"unused\") 4 ]").stringify(
      escape_slash=false,
    ),
    "[4]",
  )
}

///|
test "elemAt works with zero-based indexes" {
  assert_eq(
    @moonnix.eval_to_json("builtins.elemAt [ 5 6 ] 1").stringify(
      escape_slash=false,
    ),
    "6",
  )
}

///|
test "elem compares nested values" {
  assert_eq(
    @moonnix.eval_to_json("builtins.elem { x = 4; } [ { x = 3; } { x = 4; } ]").stringify(
      escape_slash=false,
    ),
    "true",
  )
}

///|
test "any short-circuits" {
  assert_eq(
    @moonnix.eval_to_json("builtins.any (x: x == 1) [ 1 (throw \"unused\") ]").stringify(
      escape_slash=false,
    ),
    "true",
  )
}

///|
test "all short-circuits" {
  assert_eq(
    @moonnix.eval_to_json("builtins.all (x: x > 0) [ 0 (throw \"unused\") ]").stringify(
      escape_slash=false,
    ),
    "false",
  )
}

///|
test "concatLists concatenates one level" {
  assert_eq(
    @moonnix.eval_to_json("builtins.concatLists [ [ 1 ] [] [ [ 2 ] ] ]").stringify(
      escape_slash=false,
    ),
    "[1,[2]]",
  )
}

///|
test "attrNames sorts keys and skips values" {
  assert_eq(
    @moonnix.eval_to_json("builtins.attrNames { z = throw \"unused\"; a = 3; }").stringify(
      escape_slash=false,
    ),
    "[\"a\",\"z\"]",
  )
}

///|
test "attrValues follows the sorted names" {
  assert_eq(
    @moonnix.eval_to_json("builtins.attrValues { z = 1; a = 2; }").stringify(
      escape_slash=false,
    ),
    "[2,1]",
  )
}

///|
test "getAttr selects by a computed string" {
  assert_eq(
    @moonnix.eval_to_json("builtins.getAttr (\"a\" + \"b\") { ab = 5; }").stringify(
      escape_slash=false,
    ),
    "5",
  )
}

///|
test "hasAttr never forces the value" {
  assert_eq(
    @moonnix.eval_to_json("builtins.hasAttr \"x\" { x = throw \"unused\"; }").stringify(
      escape_slash=false,
    ),
    "true",
  )
}

///|
test "listToAttrs keeps the first duplicate" {
  assert_eq(
    @moonnix.eval_to_json(
      "builtins.listToAttrs [ { name = \"a\"; value = 3; } { name = \"a\"; value = throw \"unused\"; } ]",
    ).stringify(escape_slash=false),
    "{\"a\":3}",
  )
}

///|
test "intersectAttrs preserves values from the second set" {
  assert_eq(
    @moonnix.eval_to_json(
      "builtins.intersectAttrs { a = throw \"unused\"; } { a = 7; b = 8; }",
    ).stringify(escape_slash=false),
    "{\"a\":7}",
  )
}

///|
test "removeAttrs discards an unforced field" {
  assert_eq(
    @moonnix.eval_to_json(
      "removeAttrs { a = throw \"unused\"; b = 1; } [ \"a\" ]",
    ).stringify(escape_slash=false),
    "{\"b\":1}",
  )
}

///|
test "concatStringsSep joins with a separator" {
  assert_eq(
    @moonnix.eval_to_json(
      "builtins.concatStringsSep \"/\" [ \"a\" \"b\" \"c\" ]",
    ).stringify(escape_slash=false),
    "\"a/b/c\"",
  )
}

///|
test "stringLength counts bytes" {
  assert_eq(
    @moonnix.eval_to_json("builtins.stringLength \"月a\"").stringify(
      escape_slash=false,
    ),
    "4",
  )
}

///|
test "substring handles UTF-8 boundaries" {
  assert_eq(
    @moonnix.eval_to_json("builtins.substring 0 3 \"月a\"").stringify(
      escape_slash=false,
    ),
    "\"月\"",
  )
}

///|
test "substring clamps length to the end" {
  assert_eq(
    @moonnix.eval_to_json("builtins.substring 2 100 \"abcd\"").stringify(
      escape_slash=false,
    ),
    "\"cd\"",
  )
}

///|
test "substring handles starts past the end" {
  assert_eq(
    @moonnix.eval_to_json("builtins.substring 10 1 \"abcd\"").stringify(
      escape_slash=false,
    ),
    "\"\"",
  )
}

///|
test "toString coerces lists and integers" {
  assert_eq(
    @moonnix.eval_to_json("toString [ 22 true \"hi\" ]").stringify(
      escape_slash=false,
    ),
    "\"22 1 hi\"",
  )
}

///|
test "toString honors the set coercion function" {
  assert_eq(
    @moonnix.eval_to_json("toString { x = \"ok\"; __toString = self: self.x; }").stringify(
      escape_slash=false,
    ),
    "\"ok\"",
  )
}

///|
test "toJSON orders keys" {
  assert_eq(
    @moonnix.eval_to_json("builtins.toJSON { z = 2; a = [ true null ]; }").stringify(
      escape_slash=false,
    ),
    "\"{\\\"a\\\":[true,null],\\\"z\\\":2}\"",
  )
}

///|
test "fromJSON distinguishes integers and floats" {
  assert_eq(
    @moonnix.eval_to_json(
      "builtins.map builtins.typeOf (builtins.fromJSON \"[1,1.5,null]\")",
    ).stringify(escape_slash=false),
    "[\"int\",\"float\",\"null\"]",
  )
}

///|
test "fromJSON supports objects" {
  assert_eq(
    @moonnix.eval_to_json("builtins.fromJSON \"{\\\"a\\\":1,\\\"b\\\":true}\"").stringify(
      escape_slash=false,
    ),
    "{\"a\":1,\"b\":true}",
  )
}

///|
test "typeOf reports function type" {
  assert_eq(
    @moonnix.eval_to_json("builtins.typeOf (x: x)").stringify(
      escape_slash=false,
    ),
    "\"lambda\"",
  )
}

///|
test "isAttrs recognizes sets" {
  assert_eq(
    @moonnix.eval_to_json("builtins.isAttrs {}").stringify(escape_slash=false),
    "true",
  )
}

///|
test "isList recognizes lists" {
  assert_eq(
    @moonnix.eval_to_json("builtins.isList []").stringify(escape_slash=false),
    "true",
  )
}

///|
test "isString distinguishes paths" {
  assert_eq(
    @moonnix.eval_to_json("builtins.isString ./demo.nix").stringify(
      escape_slash=false,
    ),
    "false",
  )
}

///|
test "isInt distinguishes floats" {
  assert_eq(
    @moonnix.eval_to_json("builtins.isInt 3.0").stringify(escape_slash=false),
    "false",
  )
}

///|
test "builtin can be partially applied" {
  assert_eq(
    @moonnix.eval_to_json("let get = builtins.getAttr \"a\"; in get { a = 9; }").stringify(
      escape_slash=false,
    ),
    "9",
  )
}

///|
test "throw reports the supplied message" {
  try @moonnix.eval_to_json("builtins.throw \"demo failure\"") catch {
    error => assert_true(Show::to_string(error).contains("demo failure"))
  } noraise {
    _ => fail("expected an evaluation diagnostic")
  }
}

///|
test "head rejects an empty list" {
  try @moonnix.eval_to_json("builtins.head []") catch {
    error => assert_true(Show::to_string(error).contains("non-empty list"))
  } noraise {
    _ => fail("expected an evaluation diagnostic")
  }
}

///|
test "elemAt rejects negative indexes" {
  try @moonnix.eval_to_json("builtins.elemAt [ 1 ] (-1)") catch {
    error => assert_true(Show::to_string(error).contains("out of bounds"))
  } noraise {
    _ => fail("expected an evaluation diagnostic")
  }
}

///|
test "elemAt rejects huge indexes" {
  try @moonnix.eval_to_json("builtins.elemAt [ 1 ] 4294967296") catch {
    error => assert_true(Show::to_string(error).contains("out of bounds"))
  } noraise {
    _ => fail("expected an evaluation diagnostic")
  }
}

///|
test "getAttr reports missing fields" {
  try @moonnix.eval_to_json("builtins.getAttr \"missing\" {}") catch {
    error => assert_true(Show::to_string(error).contains("missing attribute"))
  } noraise {
    _ => fail("expected an evaluation diagnostic")
  }
}

///|
test "fromJSON diagnoses malformed data" {
  try @moonnix.eval_to_json("builtins.fromJSON \"{\"") catch {
    error => assert_true(Show::to_string(error).contains("invalid JSON"))
  } noraise {
    _ => fail("expected an evaluation diagnostic")
  }
}

///|
test "substring reports split UTF-8" {
  try @moonnix.eval_to_json("builtins.substring 1 1 \"月\"") catch {
    error =>
      assert_true(Show::to_string(error).contains("splits a UTF-8 character"))
  } noraise {
    _ => fail("expected an evaluation diagnostic")
  }
}

///|
test "toJSON preserves floating-point tokens and sorts larger objects" {
  let source = "builtins.toJSON { ports = 1; ready = 2; endpoint = 3.0; }"
  assert_true(
    @moonnix.eval_to_json(source)
    is String("{\"endpoint\":3.0,\"ports\":1,\"ready\":2}"),
  )
}
