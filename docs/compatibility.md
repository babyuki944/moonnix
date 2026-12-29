# Compatibility with Nix 2.18.1

[Reference run on main](https://github.com/babyuki944/moonnix/actions/runs/52530037966/job/162520828802)
used `nix-instantiate 2.18.1` on Ubuntu 24.04. The latest results are in the
[CI summary](https://github.com/babyuki944/moonnix/actions/workflows/ci.yml).

| Population | Compared | Matched |
| --- | ---: | ---: |
| Official parse success / failure | 11 + 14 | 25 |
| Official evaluation success / failure | 101 + 25 | 126 |
| Additional MoonNix cases | 149 | 149 |
| Total | 300 | 300 |

All 151 applicable upstream cases and 149 additional cases agreed in that
run. The 46 recorded CLI checks are included in the 149. They are run
separately as a quick check, but counted once. The percentages refer to this
suite. They do not imply compatibility with every Nix program.

## Method

[tests/oracle.mjs](../tests/oracle.mjs) checks the four upstream case counts
before executing any comparisons. [CI](../.github/workflows/ci.yml) pins the
[2.18.1 source revision](https://github.com/NixOS/nix/tree/f5f4de6a550327b4b1a06123c2e450f1b92c73b6/tests/lang)
and verifies the downloaded archive. It extracts the language fixtures and
one standard-library expression into runner temporary storage. The latter
lets the search-path fixture inspect a function without fetching a URL.
The evaluator runs with a dummy store. No fixtures are copied into this module.

* Parsing compares acceptance and rejection and checks that successful
  parses produce a tree. Tree shape and positions have separate MoonBit tests.
* Evaluation compares structured JSON, with object key order ignored. Paths
  are converted to text before serialization on the reference side to avoid
  copying them to a store. XML fixtures use strict XML without source locations.
  Function and cycle display uses plain Nix output.
* Negative cases require the reference to reject the input. The MoonNix
  diagnostic must match the expected phase or error category. Crashes,
  signals, timeouts and missing executables fail the run.
* CI requires all parse cases and all extensions to pass. It also requires
  at least 250 comparisons and 95% agreement both upstream and overall.
  A previous run caught the invalid standalone use of `or`. The regression
  suite now checks that rejection and the valid application argument form.
* Six negative cases exercise static binding in unused lets, unselected fields,
  dead branches, function defaults, closures and inherited names. Both
  evaluators must reject the expression and identify the missing identifier.
  Valid but unevaluated expressions such as `throw "unused"` stay lazy.

For an offline smoke check after building, run
`moon run --deny-warn tests/compare.mbtx --moon-only`.
For a full run, follow the two fixture steps in the workflow on Linux with
Node.js, MoonBit and Nix 2.18.1. Set `NIX_TESTS` to the extracted `tests`
directory and run `moon run --deny-warn tests/compare.mbtx`. The complete
machine-readable result is written to `_build/oracle.json`.

## Why an unused expression can still fail

Run these two commands from the checkout. The first prints `42`. The second
exits with status 1 and points at `missing` in column 14.

```sh
moon run cmd/main -- eval --expr 'let unused = 1 / 0; in 42'
moon run cmd/main -- eval --expr 'let unused = missing; in 42'
```

The [resolver](../syntax/resolve.mbt) walks the syntax tree before evaluation.
It can see that `missing` has no binding without performing the division.
Names introduced dynamically by `with` may still need runtime lookup.
Each [import](../eval/files.mbt) resolves against its own globals and any
bindings supplied by `scopedImport`. Ordinary imports share a cache for one
evaluation. The [regression tests](../resolution_test.mbt) also verify that
an invalid nested import points to its own file and source line.

## Eight excluded upstream inputs

These stay in the 159-case inventory and are excluded from both the numerator
and denominator.

| Upstream ID | Reason |
| --- | --- |
| `eval-okay-context` | Copies an interpolated file into the store |
| `eval-okay-context-introspection` | Inspects store paths of a real derivation |
| `eval-okay-eq-derivations` | Compares store outputs |
| `eval-okay-path` | Adds a filtered source tree to the store |
| `eval-okay-parse-flake-ref` | Uses the experimental flakes feature |
| `eval-okay-flake-ref-to-string` | Uses the experimental flakes feature |
| `eval-okay-fromTOML-timestamps` | Requires experimental timestamp parsing |
| `eval-okay-tail-call-1` | Disabled in the upstream suite via `.exp-disabled` |

## Where behavior differs

* The [guide](../README.mbt.md) inventories 92 callable entries.
  The pinned Nix installation additionally exposes `derivationStrict`,
  `fetchGit`, `fetchMercurial`, `fetchTarball`, `fetchTree`, `fetchurl`,
  `filterSource`, `path`, `storePath` and `toFile`. These require store or
  fetch functionality. `derivation` exposes lazy metadata only. `placeholder`
  produces a label without creating an output.
* The evaluator bounds recursion and evaluation steps. Arithmetic checks
  signed 64-bit overflow. Invalid UTF-8 slices are errors. Regular expressions
  use MoonRegex POSIX mode with a work limit. Edge cases can differ from a
  system regex implementation.
* File access, environment variables and search paths are supplied explicitly.
  String contexts are local metadata. No store path realization is attempted.
  `trace` is observable through the library callback. There is no debugger.
* The offline [lock graph](https://nix.dev/manual/nix/2.18/command-ref/new-cli/nix3-flake)
  reader checks version, references and follows paths. It cannot verify remote
  content. The [ATerm reader](https://nix.dev/manual/nix/2.19/protocols/derivation-aterm)
  accepts the classic seven-field `Derive` form and UTF-8 text. It inspects
  syntax and metadata without validating store hashes or invoking tools.

## Dependencies

The evaluator is implemented in MoonBit. It uses
[moonbit-community/toml](https://github.com/moonbit-community/toml-parser)
and [moonbitstack/moonregex](https://github.com/moonbitstack/moonregex)
(both Apache-2.0), as well as MoonBit's core library and
[moonbitlang/x](https://github.com/moonbitlang/x) for hashing and CLI files.
The comparison runner uses [moonbitlang/async](https://github.com/moonbitlang/async).
See [moon.mod](../moon.mod) for the direct versions.
