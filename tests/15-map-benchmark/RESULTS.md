# BetterCMap string lookup in WebAssembly

An eight-entry animation cache averaged one slot probe per hit and two per
miss. In a synthetic cache with 3,072 entries, hits averaged 2.55 probes and
misses averaged 7.61. The longest miss examined 77 slots.

## Reproduction

Run from the repository root with LDC, the activated Emscripten SDK, and Node
on `PATH`:

```bash
taskset -c 2 bash tests/15-map-benchmark/build.sh
```

Both recorded runs used CPU affinity on x86-64 WSL2 Linux
`6.18.40.1-microsoft-standard-WSL2`, on an Intel Core i7-8750H. The toolchain
was LDC 1.43.0, Emscripten 6.0.12, and Node 18.19.1. Run the script directly
if CPU affinity is unavailable.

## Method

The optimized Wasm module (`-O3` in LDC and Emscripten) benchmarks the shared
`BetterCMap!(string, uint)`. The animation workload uses eight directional
animation names and eight absent names. The asset workload uses paths of the
form `textures/tile-0000.png`. The first 3,072 paths are present and the next
3,072 are absent. Both store integer IDs so the timing focuses on lookup.
Actual table capacities give load factors of 50% and 75%, respectively.

Each batch visits every query in a fixed, deterministically shuffled order
and repeats that pass to reach roughly one million lookups. Node measures
the duration of one Wasm call per batch. The script alternates hit and miss
order, discards four warm-up batches per case, and reports the median of 21
measured batches per case. Table construction, individual lookup validation,
checksum validation, and probe counting are outside the timed interval.

The separate probe pass counts every slot inspected by the same lookup logic,
including the matching slot for a hit or the empty slot that ends a miss.
The timed lookup uses the normal `get` path with counting compiled out.

## Results

| Workload | Entries / slots | Lookup | Lookups per batch | Run 1 ns/lookup | Run 2 ns/lookup | Mean probes | Max probes |
| --- | ---: | --- | ---: | ---: | ---: | ---: | ---: |
| Animation | 8 / 16 | Hit | 1,000,000 | 37.302 | 37.118 | 1.000 | 1 |
| Animation | 8 / 16 | Miss | 1,000,000 | 31.739 | 31.721 | 2.000 | 3 |
| Asset cache | 3,072 / 4,096 | Hit | 1,001,472 | 153.243 | 159.799 | 2.550 | 75 |
| Asset cache | 3,072 / 4,096 | Miss | 1,001,472 | 267.750 | 273.064 | 7.612 | 77 |

The larger workload shows the cost of long probe chains, particularly for
misses. Probe count alone gives an incomplete timing explanation. Small-cache
misses were quicker despite visiting more slots, and visiting a slot can
involve an empty check, an early string mismatch, or a full key comparison.
The two workloads also differ in key length, distribution, table size, and
load factor. These measurements describe the tested key sets under Node and
do not isolate the effect of any one factor.

## Native comparison with DRuntime

The native benchmark puts `BetterCMap!(string, uint)` and D's built-in
`uint[string]` in the same executable, built with `ldc2 -O3` and linked against
DRuntime. It uses the same keys, values, query order, and batch sizes as the
Wasm experiment. The built-in map uses `in` to retrieve a value pointer and
detect a missing key. Both maps return the same checksums. Hit queries reuse
the same key slices supplied at insertion, as in the Wasm workload.

```bash
taskset -c 2 bash tests/15-map-benchmark/benchmark-native.sh
```

The runs used the same CPU, OS, LDC version, warm-up count, and measurement
count as the Wasm experiment. The native runner rotates the four cases
across batches and measures elapsed time with D's monotonic clock. Each
measurement covers lookup and checksum accumulation. It excludes building
and destroying the maps.

| Workload | Lookup | Implementation | Run 1 ns/lookup | Run 2 ns/lookup |
| --- | --- | --- | ---: | ---: |
| Animation | Hit | BetterCMap | 30.433 | 30.413 |
| Animation | Hit | D associative array | 21.845 | 22.166 |
| Animation | Miss | BetterCMap | 23.382 | 23.426 |
| Animation | Miss | D associative array | 16.203 | 16.374 |
| Asset cache | Hit | BetterCMap | 133.785 | 275.944 |
| Asset cache | Hit | D associative array | 62.859 | 122.857 |
| Asset cache | Miss | BetterCMap | 224.594 | 435.978 |
| Asset cache | Miss | D associative array | 53.584 | 103.705 |

D's built-in map had lower lookup time in all four cases. On the large
workload, BetterCMap took 2.13–2.25 times as long for hits and about 4.2 times
as long for misses. Absolute timings for this workload varied substantially
between runs, while the paired ratios were closer. This comparison uses
each map's own sizing, hashing, and collision handling. It does not measure
the built-in map's probe count or isolate the overhead of DRuntime. The
native and Wasm timings are separate measurements.
