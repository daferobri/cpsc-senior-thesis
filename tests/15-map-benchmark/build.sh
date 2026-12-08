#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
mkdir -p build

ldc2 -O3 -betterC -checkaction=halt -mtriple=wasm32-unknown-emscripten \
    -d-version=BetterCMapBenchmark -I=../../source -i -c \
    -of=build/map_benchmark.o benchmark.d

emcc build/map_benchmark.o -O3 -o build/map_benchmark.js \
    --no-entry -sMODULARIZE=1 -sENVIRONMENT=node \
    -sEXPORTED_FUNCTIONS='["_setupBenchmark","_tableCapacity","_probeStatistic","_runLookups","_finishBenchmark"]'

node benchmark.js
