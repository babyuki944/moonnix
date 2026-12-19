///|
test "bench parse 100 static attributes" (it : @bench.T) {
  let source = StringBuilder()
  source.write_char('{')
  for i in 0..<100 {
    source.write_string("v\{i} = \{i}; ")
  }
  source.write_char('}')
  let text = source.to_string()
  it.bench(fn() { it.keep(try! @moonnix.parse(text)) })
}

///|
test "bench lazy select without forcing 1000 elements" (it : @bench.T) {
  let text = "let xs = builtins.genList (n: n * n) 1000; in builtins.elemAt xs 999"
  it.bench(fn() { it.keep(try! @moonnix.eval_to_json(text)) })
}

///|
test "bench force 100 elements" (it : @bench.T) {
  let text = "builtins.genList (n: n * n) 100"
  it.bench(fn() { it.keep(try! @moonnix.eval_to_json(text)) })
}

///|
test "bench two imports of one module" (it : @bench.T) {
  let files = Map([
    ("main.nix", "(import ./sub).x + (import ./sub/default.nix).x"),
    ("sub/default.nix", "{x=21;}"),
  ])
  it.bench(fn() { it.keep(try! @moonnix.eval_files(files, "main.nix")) })
}

///|
test "bench lock graph with follows" (it : @bench.T) {
  let s =
    #|{"version":7,"root":"app","nodes":{"app":{"inputs":{"x":"a","y":["x"]}},"a":{}}}
  it.bench(fn() { it.keep(try! @moonnix.parse_flake_lock(s)) })
}
