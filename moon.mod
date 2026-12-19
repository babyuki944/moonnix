// Learn more about moon.mod configuration:
// https://docs.moonbitlang.com/en/latest/toolchain/moon/module.html
//
// To add a dependency, run this command in your terminal:
//   moon add moonbitlang/x
//
// Or manually declare it in `import`, for example:
// import {
//   "moonbitlang/x@0.4.6",
// }

name = "babyuki944/moonnix"

version = "0.1.0"

readme = "README.mbt.md"

repository = "https://github.com/babyuki944/moonnix"

license = "Apache-2.0"

keywords = [ "nix", "interpreter", "configuration" ]

preferred_target = "wasm"

description = "Lazy Nix expression evaluation and offline flake.lock and .drv inspection in MoonBit"

import {
  "moonbitlang/x@0.5.10",
  "moonbitlang/async@0.22.11",
  "moonbit-community/toml@0.5.2",
  "moonbitstack/moonregex@0.2.2",
}
