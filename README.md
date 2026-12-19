# MoonNix

[![CI](https://github.com/babyuki944/moonnix/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/babyuki944/moonnix/actions/workflows/ci.yml)

MoonNix evaluates Nix expressions in MoonBit. Use it to turn a small configuration
into JSON, inspect a syntax tree, or follow dependencies in a `flake.lock` or a
`.drv` file. Evaluation runs locally without a Nix installation.

## Try the CLI

Install [MoonBit](https://www.moonbitlang.com/download). From a shell with Git
and `moon` available, run

```sh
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

The reference is [Nix 2.18.1](https://github.com/NixOS/nix/tree/2.18.1).
[Compatibility results](docs/compatibility.md) describe the comparisons,
excluded cases, and limits. [Benchmarks](docs/benchmarks.md) include the
command and a Windows baseline. To run the local checks without installing Nix,
use

```sh
moon check --deny-warn
moon test --deny-warn
moon fmt --check
moon info
moon build --target wasm
moon run --deny-warn tests/compare.mbtx --moon-only
node tests/web.mjs
moon bench --release --target wasm --deny-warn
```

## Scope and license

MoonNix is an independent [Apache-2.0](LICENSE) implementation. It follows the
[Nix language manual](https://nix.dev/manual/nix/2.18/language/) and uses
[Nix 2.18.1](https://github.com/NixOS/nix/tree/2.18.1)
([LGPL-2.1](https://github.com/NixOS/nix/blob/2.18.1/COPYING)) as a reference
in CI. The upstream implementation and its fixture tree are not bundled.

MoonNix does no store realization, building, fetching or daemon communication.
It targets the stable expression language and offline inspection. Experimental
features, native plugins and evaluation of all of nixpkgs are out of scope.
