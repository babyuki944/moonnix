# MoonNix

[![CI](https://github.com/babyuki944/moonnix/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/babyuki944/moonnix/actions/workflows/ci.yml)

MoonNix evaluates Nix expressions in MoonBit. Use it to turn a small configuration
into JSON, inspect a syntax tree, or follow dependencies in a `flake.lock` or a
`.drv` file. Evaluation runs locally without a Nix installation.

## Install the library

From an existing MoonBit module, install
[MoonNix 0.1.0](https://mooncakes.io/docs/babyuki944/moonnix).

```sh
moon add babyuki944/moonnix
```

Add `"babyuki944/moonnix"` to the imports in `moon.pkg`. The
[executable example](README.mbt.md#use-moonnix-in-a-second-project)
evaluates `let x = 6; in x * 7` and prints `42`.

**Changes since 0.1.0** in this checkout include the `check` command and
stricter name resolution. The evaluator catches an unbound name even in
unused code and shows the source location for syntax errors in nested
imports. The compatibility results below refer to the source checkout.

## Try the CLI

Install [MoonBit](https://www.moonbitlang.com/download) with **moonc 1.0.0-rc3
or newer**. Check the compiler with `moonc -v`. The `moon` build tool has a
separate version number.

```sh
moonc -v
git clone https://github.com/babyuki944/moonnix.git
cd moonnix
moon update
moon run cmd/main -- eval --file examples/demo.nix
```

```json
{
  "endpoint": "http://127.0.0.1:8080/health",
  "ports": [
    8080,
    8081,
    8082
  ],
  "ready": true
}
```

The configuration includes a field that throws. The selected result never
reads that field. Try selecting it in the file to see a diagnostic.

## Check a configuration in CI

The source checkout includes a batch checker. It parses Nix expressions and
checks lexical names without evaluating values or following imports. For a
file named `flake.lock` it validates the v7 graph. For `.drv` files it reads
the ATerm structure without printing the environment or running a builder.

```sh
moon run cmd/main -- check --file examples/demo.nix examples/flake.lock examples/demo.drv
```

```text
OK examples/demo.nix
OK examples/flake.lock
OK examples/demo.drv
```

The checker visits every input. Exit status `0` means all passed, `1` indicates
a read or validation error and `2` indicates invalid arguments. A syntax error
includes the file, line, column and source excerpt. Run
`moon run cmd/main -- check --expr 'let port = 8080; in prot'` to see one.
Missing imports, dynamic lookups through `with` and runtime errors require
evaluation. Use `eval` to check the selected result and its dependencies.

## Other commands

| Task | Command from this checkout |
| --- | --- |
| Evaluate a single expression | `moon run cmd/main -- eval --expr 'let x = 6; in x * 7'` |
| Inspect functions or cycles | `moon run cmd/main -- show --expr 'x: x'` |
| Inspect syntax and source positions | `moon run cmd/main -- ast --file examples/demo.nix` |
| Load a second file | `moon run cmd/main -- eval --file examples/multi/main.nix` |
| Resolve a v7 lock graph | `moon run cmd/main -- lock --file examples/flake.lock` |
| Inspect derivation arguments | `moon run cmd/main -- drv --file examples/demo.drv` |

The file CLI reads trusted configurations under the entry directory. For
untrusted inputs use the in-memory library API. A derivation report includes
its environment values. Review it before sharing.

## Library and browser

[The package guide](README.mbt.md) contains executable examples, integration
steps, the language matrix and the complete builtin inventory. To try the
browser playground with Node.js 22 or newer, run

```sh
moon build --target wasm
node examples/web/serve.mjs
```

Open [the local playground](http://127.0.0.1:4173/) and press Ctrl+Enter or
Cmd+Enter. The page runs the Wasm evaluator in memory. Stop the server with
Ctrl+C. Only the HTML page, JavaScript bridge and Wasm file are served.

## Compatibility and verification

MoonNix agreed with [Nix 2.18.1](https://github.com/NixOS/nix/tree/2.18.1)
on **300 of 300 comparisons** in the
[reference run](https://github.com/babyuki944/moonnix/actions/runs/52489064730/job/162382324870).
[Compatibility results](docs/compatibility.md) cover 151 upstream tests, 149
additional cases, the eight excluded upstream tests and remaining limits.
[Benchmarks](docs/benchmarks.md) include the command and a Windows baseline.
The Linux CI summary includes MoonBit unit coverage. The CLI and WebAssembly
integration tests run as separate processes and are outside those counters.
Every push to main and every pull request runs Wasm debug, Wasm release
and native tests on Windows x64, Linux x64 and Linux ARM64. A manual run of
[the same workflow](https://github.com/babyuki944/moonnix/actions/workflows/ci.yml)
also requests a macOS 15 runner. Linux x64 runs the reference comparisons,
benchmarks and package installation test.

For local verification install Node.js 22 or newer and run these checks from
the checkout.

```sh
node tests/toolchain.mjs
moon check --deny-warn
moon test --deny-warn
moon fmt --check
moon info
moon build --target wasm
moon run --deny-warn tests/compare.mbtx --moon-only
node tests/web.mjs
node tests/cli.mjs
moon bench --release --target wasm --deny-warn
node tests/release.mjs
node tests/consumer.mjs
```

The last command unpacks the distribution with `tar.exe` on Windows or
`unzip` on Linux and macOS, then runs the guide's example in a new project.
After publication, `node tests/consumer.mjs --registry` checks that
`moon add babyuki944/moonnix` installs this version and the program prints `42`.

## Scope and license

MoonNix is an independent [Apache-2.0](LICENSE) implementation. It follows the
[Nix language manual](https://nix.dev/manual/nix/2.18/language/) and uses
[Nix 2.18.1](https://github.com/NixOS/nix/tree/2.18.1)
([LGPL-2.1](https://github.com/NixOS/nix/blob/2.18.1/COPYING)) as a reference
in CI. The upstream implementation and its fixture tree are not bundled.

MoonNix does no store realization, building, fetching or daemon communication.
It targets the stable expression language and offline inspection. Experimental
features, native plugins and evaluation of all of nixpkgs are out of scope.
