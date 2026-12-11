# MoonNix

MoonNix evaluates Nix 2.18 expressions and exports their values as JSON. The
interpreter is written in MoonBit and runs without a Nix installation.

Install the [MoonBit toolchain](https://www.moonbitlang.com/download), clone this
repository, then run the example from the project root.

```sh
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

The example uses `let`, a recursive set, a function with a default parameter,
and `builtins.map`. It leaves a field that would raise an error unevaluated.

See the [full usage, language coverage, and verification instructions](README.mbt.md).
MoonNix is available under the [Apache License 2.0](LICENSE).
