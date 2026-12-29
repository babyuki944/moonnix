# Reproducing the benchmarks

From a checkout with dependencies installed, run

```sh
moonc -v
moon bench --release --target wasm --deny-warn
```

[These five workloads](../performance_bench_test.mbt) ran on
[revision 230772c](https://github.com/babyuki944/moonnix/tree/230772cc222eea6579a88f8381d9b6146be3e9eb)
with `moon 0.1.20261218` and `moonc 1.0.0-rc3+59b6157b9`. Each value is the
mean ± standard deviation in microseconds across ten samples. The
[Linux x64 log](https://github.com/babyuki944/moonnix/actions/runs/52530037966/job/162520828802)
also shows the range and iteration count for each sample.

| Input | Ubuntu 24.04 x64, GitHub Actions | Windows x64, local |
| --- | ---: | ---: |
| Parse 100 static attributes | 211.47 ± 2.06 | 679.22 ± 81.62 |
| Select one of 1,000 generated elements | 159.12 ± 9.12 | 525.70 ± 39.19 |
| Materialize 100 generated elements as JSON | 138.00 ± 1.97 | 466.84 ± 15.18 |
| Import one module twice | 143.37 ± 10.99 | 588.91 ± 45.14 |
| Resolve a v7 lock with a follows edge | 6.24 ± 0.04 | 20.81 ± 1.94 |

Inputs are built outside the timed loop. End-to-end evaluation includes
parsing and lexical name resolution. The selection case allocates the
element thunks but forces only the selected one. The import case starts a
new evaluation each iteration. It reaches one file through both a directory
and an explicit `default.nix` path, sharing the cached value within that
iteration.

Hardware and load differ across these machines. For a regression comparison,
run both revisions on the same idle host with the same toolchain.
