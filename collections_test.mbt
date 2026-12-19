///|
test "attribute transformations retain lazy values" {
  let src =
    #|with builtins; (zipAttrsWith (k: vs: head vs) [ (mapAttrs (n: v: n + v) {a = "b";}) { a = throw "later"; } ]).a
  assert_eq(@moonnix.eval_to_json(src), Json::string("ab"))
}

///|
test "group, partition and flatten" {
  let src =
    #|with builtins; let xs = genList (i: i) 5; in concatMap (v: [v v]) (partition (v: v > 1) (groupBy (v: "x") xs).x).right
  assert_eq(@moonnix.eval_to_json(src).stringify(), "[2,2,3,3,4,4]")
}

///|
test "stable comparison and key deduplication" {
  let src =
    #|with builtins; catAttrs "a" (sort (x: y: x.k < y.k) [{k=2;a=5;} {k=1;a=9;} {k=2;a=3;}])
  assert_eq(@moonnix.eval_to_json(src).stringify(), "[9,5,3]")
  assert_eq(
    @moonnix.eval_to_json(
      "builtins.length (builtins.genericClosure { startSet=[{key=1;}]; operator=x: [x]; })",
    ).stringify(),
    "1",
  )
}

///|
test "math and types" {
  let src =
    #|with builtins; [(bitXor (bitAnd 7 3) 1) (floor (-1.8)) (div 5 2) (isFunction head) (functionArgs ({x,y ? 2}: x)).y]
  assert_eq(@moonnix.eval_to_json(src).stringify(), "[2,-2,2,true,true]")
}
