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

The native benchmark builds linear `BetterCMap`, quadratic `BetterCMap`,
and D's built-in `uint[string]` into the same executable with `ldc2 -O3`.
They use the same keys, values, insertion order, and query order. Both
BetterC maps use the same hash function and capacities (16 and 4,096 slots).
The quadratic variant advances by successive steps of one, two, three, and
so on. D's built-in map uses its own hashing, sizing, and collision policy.

```bash
taskset -c 2 bash tests/15-map-benchmark/benchmark-native.sh
```

Both runs used the same CPU, OS, and compiler version as the Wasm experiment.
The runner rotates all six cases, discards four warm-up batches per case,
and reports the median of 21 measurements per case. Timing includes checksum
accumulation and excludes setup, validation, and probe counting. Hits reuse
the key slices supplied at insertion. The runner does not count DRuntime probes.

| Workload | Lookup | Implementation | Run 1 ns/lookup | Run 2 ns/lookup | Mean probes | Max probes |
| --- | --- | --- | ---: | ---: | ---: | ---: |
| animation | hit | BetterCMap linear | 19.287 | 19.154 | 1.000 | 1 |
| animation | hit | BetterCMap quadratic | 20.149 | 19.865 | 1.000 | 1 |
| animation | hit | D associative array | 14.470 | 14.355 | — | — |
| animation | miss | BetterCMap linear | 15.768 | 15.198 | 2.000 | 3 |
| animation | miss | BetterCMap quadratic | 22.669 | 22.311 | 2.375 | 6 |
| animation | miss | D associative array | 10.832 | 10.870 | — | — |
| asset-cache | hit | BetterCMap linear | 87.211 | 86.487 | 2.550 | 75 |
| asset-cache | hit | BetterCMap quadratic | 84.452 | 81.263 | 2.003 | 18 |
| asset-cache | hit | D associative array | 40.096 | 39.498 | — | — |
| asset-cache | miss | BetterCMap linear | 152.891 | 151.889 | 7.612 | 77 |
| asset-cache | miss | BetterCMap quadratic | 133.816 | 134.028 | 4.529 | 29 |
| asset-cache | miss | D associative array | 35.539 | 33.862 | — | — |

At 3,072 entries, quadratic probing reduced mean miss probes from 7.612 to
4.529 and the maximum from 77 to 29. Median miss latency fell about 12%
and hit latency fell about 3–6%. D's built-in map still took about half as
long as quadratic probing for hits and about one quarter as long for misses.
With eight entries, quadratic probing was slower, particularly on misses.
Linear probing remains the default. These are native lookup measurements
for the tested keys and table sizes. The Wasm results above cover linear
`BetterCMap` alone.
