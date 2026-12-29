# MoonNix

MoonNix runs a lazy Nix evaluator and two offline file readers in MoonBit.
The default backend is Wasm. The library works without a system Nix installation.
Use `moonc -v` to check for MoonBit 1.0.0-rc3 or newer.

## Get started

From a [source checkout](https://github.com/babyuki944/moonnix), run

```sh
moon update
moon run cmd/main -- eval --expr 'let x = 6; in x * 7'
moon run cmd/main -- eval --file examples/demo.nix
```

The first result is `42`. The second shows a health endpoint, three ports
and a readiness flag. Run the five library tests in this guide with
`moon test README.mbt.md --deny-warn` from the checkout.

## Use MoonNix in a second project

For a published version, run `moon add babyuki944/moonnix` at the root of
your MoonBit project. Add `"babyuki944/moonnix"` to the imports of your
executable package. A minimal `moon.pkg` looks like this.

```text
import { "babyuki944/moonnix" }
pkgtype(kind: "executable")
```

Save the following as `main.mbt` in that package. Run `moon run .` from
its directory to print `42`. This example uses `try!` on a fixed input.
For user-supplied expressions, handle errors as in the diagnostics example.

```mbt nocheck
///|
fn main {
  println((try! @moonnix.eval_to_json("let x = 6; in x * 7")).stringify())
}
```

[The installation test](https://github.com/babyuki944/moonnix/blob/main/tests/consumer.mjs)
runs this program in a separate module against the packaged library.

## Select a field before converting to JSON

`eval` returns a lazy value. `eval_to_json` forces the selected result.
Select only the part you need when a set contains functions, recursive
references or expensive computations.

```mbt check
///|
test "project a port without evaluating a failing field" {
  let src =
    #|let settings = { port = 8080; unused = throw "skip this"; };
    #|in settings.port
  assert_eq(@moonnix.eval_to_json(src).stringify(), "8080")
  assert_eq(@moonnix.eval("n: n + 1").type_name(), "lambda")
}
```

## Parse and diagnose

`parse` accepts open syntax fragments. `ast_to_json` additionally checks
lexical names for a closed expression. Positions use one-based lines and columns.

```mbt check
///|
test "inspect a position and report a syntax error" {
  assert_eq(@moonnix.parse("\n  42").at.column, 3)
  let source = "let x = ; in x"
  try @moonnix.ast_to_json(source) catch {
    error => assert_true(error.render(source).contains("^"))
  } noraise {
    _ => fail("expected a syntax error")
  }
}
```

## Evaluate several files without host IO

`eval_files` takes a snapshot of UTF-8 text files. Paths are relative to the
importing file. Directory imports select `default.nix` and ordinary imports
share a cache for that evaluation. `scopedImport` can inject bindings.

```mbt check
///|
test "overlay defaults and load a named search root" {
  let files = Map([
    ("app/main.nix", "let d = import ./defaults; in d.port + (import <offset>)"),
    ("app/defaults/default.nix", "{ port = 8080; }"),
    ("settings/offset.nix", "1"),
  ])
  let value = @moonnix.eval_files(files, "app/main.nix", search=[
    ("offset", "/settings/offset.nix"),
  ])
  assert_eq(value.stringify(), "8081")
}
```

For binary reads, directory entries or a trace callback, use `eval_in` with
a `babyuki944/moonnix/vfs.Files` value. The host controls all reads and
environment variables. `render_in` and `Value::render` can display non-JSON
values such as functions and repeated references.

## Check a lock and inspect a derivation

A version 7 graph exposes its raw `nodes`, resolved `edges` and disconnected
`orphans`. A follows path starts at the root. A reference back to the root is
valid. A follows path that cannot resolve is an error.

```mbt check
///|
test "resolve a shared lock input" {
  let source =
    #|{"version":7,"root":"r","nodes":{"r":{"inputs":{"lib":"v1","copy":["lib"]}},"v1":{}}}
  let graph = @moonnix.parse_flake_lock(source)
  assert_eq(graph.edges[graph.root]["copy"], "v1")
}
```

The classic `Derive(...)` reader returns the output records, input
derivations, source paths, target system, builder, arguments and environment.
It does not run a builder. Treat environment values as sensitive data.

```mbt check
///|
test "inspect a build description" {
  let source =
    #|Derive([("out","/example","","")],[],[],"x86_64-linux","/bin/sh",["-e"],[("name","demo")])
  let info = @moonnix.parse_drv(source)
  assert_eq(info.system, "x86_64-linux")
  assert_eq(info.env["name"], "demo")
}
```

## CLI and browser

| Command | Result |
| --- | --- |
| `moon run cmd/main -- check --file examples/demo.nix examples/flake.lock examples/demo.drv` | One `OK` line per valid file, with errors for invalid files |
| `moon run cmd/main -- eval --file examples/multi/main.nix` | JSON after importing defaults |
| `moon run cmd/main -- ast --file examples/demo.nix` | Syntax tree with positions |
| `moon run cmd/main -- show --expr 'n: n'` | `<LAMBDA>` |
| `moon run cmd/main -- lock --file examples/flake.lock` | Raw pins and resolved inputs |
| `moon run cmd/main -- drv --file examples/demo.drv` | Derivation metadata |

Use `check` to validate Nix syntax and lexical names without evaluating
values or following imports. It also checks v7 lock graphs and reads
derivation records. It visits every input and exits with status `1` if
any file fails validation.

For evaluation, `--file` makes the entry directory available for reads.
Use `-I dir` or `-I name=dir` after the file for search paths relative to
that directory.
`--nix-lib dir` supplies a fallback for `<nix/...>`. Pass `--env NAME` to
expose one variable. Plain `--expr` has no host files. With `eval --root DIR
--expr EXPR`, imports resolve under DIR. Use a memory snapshot for untrusted
inputs. The CLI path checks are not an operating-system sandbox.

For an in-browser example run `moon build --target wasm` and
`node examples/web/serve.mjs` from the checkout. Visit
[127.0.0.1:4173](http://127.0.0.1:4173/). The page uses only the in-memory
interface. `node tests/web.mjs` verifies the same exports without a browser.

## Nix 2.18.1 compatibility

Starting with 0.1.1, evaluation rejects `let unused = missing; in 42`
because `missing` is unbound. The expression `let unused = 1 / 0; in 42`
still returns `42` because the division is never evaluated.

[The Linux reference run](https://github.com/babyuki944/moonnix/actions/runs/52530037966/job/162520828802)
matched `nix-instantiate 2.18.1` on **300 of 300 comparisons (100%)**.
This covers 151 upstream tests and 149 additional cases. Eight of the 159
upstream tests are outside the comparison set. Four need a real store,
three require experimental features, and one is disabled upstream.
The percentage describes this test set only.

| Language area | Implemented behavior |
| --- | --- |
| Literals | Signed 64-bit integers, finite floats, booleans, null, ordinary and indented strings, interpolation, URI literals and paths |
| Bindings | Recursive and plain sets, dotted and dynamic names, `inherit`, `let … in`, legacy `let { body = …; }` and nested `with` |
| Calls | Closures, partial application, patterns, defaults, aliases and `__functor` |
| Evaluation | Memoized thunks, recursion detection, assertions, short-circuit operators, list and set comparison, selection with `or` and `?` |
| Conversion | `__toString`, `outPath`, string context, JSON, TOML input, XML output and strict display |
| File access | Explicit search paths, UTF-8 text, binary hashing and read-only directory queries |

The callable inventory has 92 entries. Constants and aliases are counted
separately from functions.

| Area | Names in `builtins` |
| --- | --- |
| Types and ordering | `typeOf` `isAttrs` `isBool` `isFloat` `isFunction` `isInt` `isList` `isNull` `isPath` `isString` `lessThan` |
| Numbers | `add` `sub` `mul` `div` `bitAnd` `bitOr` `bitXor` `ceil` `floor` |
| Lists | `map` `filter` `foldl'` `head` `tail` `length` `elem` `elemAt` `genList` `any` `all` `concatLists` `concatMap` `sort` `partition` `groupBy` `genericClosure` |
| Sets and functions | `attrNames` `attrValues` `getAttr` `hasAttr` `listToAttrs` `intersectAttrs` `removeAttrs` `catAttrs` `mapAttrs` `zipAttrsWith` `functionArgs` `unsafeGetAttrPos` |
| Strings and versions | `concatStringsSep` `stringLength` `substring` `toString` `replaceStrings` `match` `split` `splitVersion` `compareVersions` `parseDrvName` |
| Data and digests | `fromJSON` `toJSON` `fromTOML` `toXML` `hashString` `hashFile` |
| Evaluation and diagnostics | `throw` `abort` `tryEval` `deepSeq` `seq` `trace` `traceVerbose` `addErrorContext` `break` |
| Read-only inputs | `import` `scopedImport` `readFile` `readFileType` `readDir` `pathExists` `getEnv` `findFile` `toPath` `dirOf` `baseNameOf` |
| Context and metadata | `appendContext` `getContext` `hasContext` `unsafeDiscardOutputDependency` `unsafeDiscardStringContext` `derivation` `placeholder` |

The [comparison report](https://github.com/babyuki944/moonnix/blob/main/docs/compatibility.md)
lists the pinned inputs, counts, exclusions and behavior outside the tests.
The [benchmark notes](https://github.com/babyuki944/moonnix/blob/main/docs/benchmarks.md)
explain how to repeat the measurements.

## Reference and limits

This independent [Apache-2.0 implementation](https://github.com/babyuki944/moonnix/blob/main/LICENSE)
uses the Nix 2.18 [syntax](https://nix.dev/manual/nix/2.18/language/syntax),
[operators](https://nix.dev/manual/nix/2.18/language/operators) and
[builtins](https://nix.dev/manual/nix/2.18/language/builtins) as its reference.
[Nix 2.18.1](https://github.com/NixOS/nix/tree/2.18.1) is
[LGPL-2.1](https://github.com/NixOS/nix/blob/2.18.1/COPYING).
CI fetches upstream fixtures separately. The package contains no Nix source tree.

No store builds, network fetchers, daemon, native plugins, experimental
features or full nixpkgs evaluation are provided. Derivation metadata is
available lazily. Demanding a store output path raises a diagnostic.
