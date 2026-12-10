# MoonNix

MoonNix evaluates Nix configuration expressions in memory. It provides a
MoonBit library and a command-line tool for evaluating small configurations,
checking syntax, and inspecting a syntax tree on machines with MoonBit.

## Run

```sh
moon update
moon run cmd/main -- eval --expr 'let x = 6; in x * 7'
moon run cmd/main -- eval --file examples/demo.nix
moon run cmd/main -- ast --file examples/demo.nix
moon run cmd/main -- --help
```

`eval` forces the returned data to produce JSON. Indicate which data you need
with selectors such as `config.port` to keep unrelated fields lazy. `ast` prints
the parsed tree and its source positions. Both report line and column numbers
with a source excerpt and a non-zero status on failure.

The library entry points are `parse`, `ast_to_json`, `eval`, and
`eval_to_json`. The value returned by `eval` retains lazy set and list members.
Call its `to_json()` method to force those members.

```mbt check
///|
test {
  let source =
    #|let settings = { port = 8080; unused = throw "skip this"; };
    #|in settings.port
  assert_eq(@moonnix.eval_to_json(source).stringify(), "8080")
}
```

## Language coverage

- Signed 64-bit integers, finite floating-point numbers, booleans, null, lists,
  sets, ordinary interpolated strings, and path literals.
- Recursive sets and `let`, dotted and computed attribute names, `inherit`,
  `with`, conditionals, assertions, closures, and set arguments with defaults,
  `...`, and aliases. Attribute selection supports `or` and `?`.
- Core operator precedence and short-circuit evaluation. Thunks cache
  successfully evaluated values. Active thunks detect self-reference and
  evaluation limits bound growing recursion and deeply nested results.

The interpreter recognizes 30 functions in `builtins`.

| Area | Functions |
| --- | --- |
| Lists | `map`, `filter`, `foldl'`, `length`, `head`, `tail`, `elemAt`, `elem`, `any`, `all`, `concatLists` |
| Sets | `attrNames`, `attrValues`, `getAttr`, `hasAttr`, `listToAttrs`, `intersectAttrs`, `removeAttrs` |
| Strings and JSON | `concatStringsSep`, `stringLength`, `substring`, `toString`, `toJSON`, `fromJSON` |
| Types and errors | `typeOf`, `isAttrs`, `isList`, `isString`, `isInt`, `throw` |

Path values currently retain their source spelling and serialize as strings.
String operations use UTF-8 byte offsets and report an error when a substring
would split a UTF-8 character. The current scope covers single-file,
pure expression evaluation. Planned work includes indented strings, deeper Nix
compatibility, virtual file access for `import`, additional built-ins, and
offline parsers for `flake.lock` and `.drv`. Store builds, downloads, the Nix
daemon, package installation, and whole-`nixpkgs` evaluation are outside the
project scope.

## Verify

```sh
moon check --deny-warn
moon test --deny-warn
moon fmt --check
moon build --target wasm
moon run --deny-warn tests/compare.mbtx --moon-only
```

The comparison tool exercises the built Wasm executable against 45 independent
expression cases and the configuration file example. With Nix installed, run
`moon run --deny-warn tests/compare.mbtx` to compare every result to
`nix-instantiate --eval --strict --json` as well. GitHub Actions runs this mode
and checks the generated MoonBit interfaces.

MoonNix is an independent implementation under Apache-2.0. The public Nix
manual documents the language rules and standard built-ins.
[Language constructs](https://nix.dev/manual/nix/latest/language/syntax),
[operators](https://nix.dev/manual/nix/latest/language/operators),
[built-ins](https://nix.dev/manual/nix/latest/language/builtins),
and [the reference evaluator](https://nix.dev/manual/nix/latest/command-ref/nix-instantiate).
