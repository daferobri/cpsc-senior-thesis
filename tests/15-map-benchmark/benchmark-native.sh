#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
mkdir -p build

ldc2 -O3 -I=../../source -i -d-version=NativeMapBenchmark \
    -d-version=BetterCMapBenchmark -of=build/map_benchmark_native native.d benchmark.d
./build/map_benchmark_native
