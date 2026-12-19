# Reproducing the benchmarks

Run `moon bench --release --target wasm --deny-warn` from the module root. The
runner repeats each input and keeps its result. Checks and setup are outside
the timed loop. Parsing is included in each end-to-end evaluation. The memory
import benchmark creates a fresh evaluation session each time, so its cache is
shared only between the two imports in that invocation.

| Input | Mean | Standard deviation |
| --- | ---: | ---: |
| Parse 100 static attributes | 195.73 µs | 2.52 µs |
| Select one of 1,000 generated elements | 99.17 µs | 3.09 µs |
| Materialize 100 generated elements as JSON | 91.27 µs | 1.42 µs |
| Import one module twice | 87.44 µs | 2.66 µs |
| Resolve a v7 lock with a follows edge | 6.12 µs | 0.29 µs |

These are observations from one Windows x86-64 run with MoonBit
`0.1.20261207`, Wasm release, 10 samples per case. The generator allocates
the element thunks before the selection. Only the selected element is forced.
CI runs the same workloads and records fresh timings. For comparisons, run
both revisions on the same idle machine with the same toolchain.
