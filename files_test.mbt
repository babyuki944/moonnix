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

///|
test "imports normalize equivalent paths and memoize within one call only" {
  let entries = Map([("pkg/default.nix", "builtins.trace \"loaded\" 21")])
  let fs = @vfs.memory(entries)
  let log = []
  for _ in 0..<2 {
    let sum = @moonnix.eval_in(
      "(import ./pkg) + (import ./pkg/default.nix)",
      "/main.nix",
      fs,
      trace=msg => log.push(msg),
    )
    assert_eq(sum.stringify(), "42")
  }
  assert_eq(log, ["loaded", "loaded"])
}

///|
test "later host edits cannot change an existing file and search snapshot" {
  let entries = Map([("lib/value.nix", "7")])
  let search = [("other", "/elsewhere"), ("dep", "/lib")]
  let variables = Map([("MODE", "before")])
  let fs = @vfs.memory(entries, variables~, search~)
  entries["lib/value.nix"] = "9"
  variables["MODE"] = "after"
  search.clear()
  let src =
    #|[ (import <dep/value.nix>) (builtins.getEnv "MODE") (builtins.getEnv "SECRET") ]
  assert_eq(
    @moonnix.eval_in(src, "/main.nix", fs).stringify(),
    "[7,\"before\",\"\"]",
  )
}

///|
test "file metadata can describe links without opening their targets" {
  let reads = []
  let fs : @vfs.Files = {
    read: path => {
      reads.push(path)
      None
    },
    kind: path => {
      match path {
        "/lib/linked" | "/lib/ldir" => Some("symlink")
        "/lib" => Some("directory")
        "/lib/file" => Some("regular")
        _ => None
      }
    },
    names: path => {
      if path == "/lib" {
        Some(["linked", "ldir", "file"])
      } else {
        None
      }
    },
    variables: Map([]),
    search: [],
  }
  let source =
    #|with builtins; [ (readFileType ./lib/linked) (readFileType ./lib/ldir)
    #|  (readDir ./lib).linked (readDir ./lib).file (pathExists ./lib/absent) ]
  assert_eq(
    @moonnix.eval_in(source, "/app.nix", fs).stringify(),
    "[\"symlink\",\"symlink\",\"symlink\",\"regular\",false]",
  )
  assert_eq(reads, [])
}

///|
test "missing entry and invalid UTF-8 produce specific diagnostics" {
  try @moonnix.eval_files(Map([]), "missing.nix") catch {
    e =>
      assert_true(
        Show::to_string(e).contains("missing entry file /missing.nix"),
      )
  } noraise {
    _ => fail("missing entry accepted")
  }
  let fs : @vfs.Files = {
    read: _ => Some(b"\xff"),
    kind: _ => Some("regular"),
    names: _ => None,
    variables: Map([]),
    search: [],
  }
  try @moonnix.eval_in("builtins.readFile ./raw", "/app.nix", fs) catch {
    e => assert_true(Show::to_string(e).contains("invalid UTF-8 file"))
  } noraise {
    _ => fail("binary file read as text")
  }
}

///|
test "strict display shares the import environment and preserves function values" {
  let fs = @vfs.memory(Map([("lib.nix", "{ f = x: x; b = true; a = null; }")]))
  assert_eq(
    @moonnix.render_in("import ./lib.nix", "/app.nix", fs),
    "{ a = null; b = true; f = <LAMBDA>; }",
  )
}
