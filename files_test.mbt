///|
test "directory import, relative reads and search roots" {
  let files = Map([
    ("app/main.nix", "(import ./pkg) + (import <dep>)"),
    ("app/pkg/default.nix", "builtins.readFile ../text"),
    ("app/text", "hello"),
    ("lib/n.nix", "\"!\""),
  ])
  assert_eq(
    @moonnix.eval_files(files, "app/main.nix", search=[("dep", "/lib/n.nix")]),
    Json::string("hello!"),
  )
}

///|
test "scoped imports and missing paths" {
  let files = Map([
    (
      "app.nix", "[ (scopedImport {x=5;} ./dep.nix) (builtins.pathExists ./missing) (builtins.readDir ./.).\"dep.nix\" ]",
    ),
    ("dep.nix", "x + 1"),
  ])
  assert_eq(
    @moonnix.eval_files(files, "app.nix").stringify(),
    "[6,false,\"regular\"]",
  )
}

///|
test "cyclic imports and missing files produce diagnostics" {
  for entry in ["import ./b.nix", "builtins.readFile /not-found"] {
    let files = Map([("a.nix", entry), ("b.nix", "import ./a.nix")])
    try @moonnix.eval_files(files, "a.nix") catch {
      e => assert_true(Show::to_string(e).contains("evaluation error"))
    } noraise {
      _ => fail("expected file error")
    }
  }
}

///|
test "memory file hash and normalization" {
  let files = Map([
    ("app.nix", "builtins.hashFile \"sha256\" ./dir/../text"),
    ("text", "abc"),
  ])
  assert_eq(
    @moonnix.eval_files(files, "app.nix"),
    @moonnix.eval_to_json("builtins.hashString \"sha256\" \"abc\""),
  )
}

///|
test "search roots can be shadowed lexically" {
  let files = Map([
    ("main.nix", "let __nixPath=[{path=./b;}]; in import <item.nix>"),
    ("a/item.nix", "1"),
    ("b/item.nix", "2"),
  ])
  assert_eq(
    @moonnix.eval_files(files, "main.nix", search=[("", "/a")]).stringify(),
    "2",
  )
}

///|
test "display functions and finite references to cyclic values" {
  let s = @moonnix.eval("[ (n: n) (let x=[x]; in x) ]").render()
  assert_eq(s, "[ <LAMBDA> [ [ «repeated» ] ] ]")
}
