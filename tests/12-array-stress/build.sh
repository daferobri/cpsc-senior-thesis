#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"
mkdir -p build

ldc2 -betterC -checkaction=halt -I=../../source -i \
    -d-version=NativeRunner -L=--wrap=realloc -L=--wrap=free \
    -of=build/array_stress_native test.d
./build/array_stress_native

ldc2 -I=../../source -i -of=build/array_comparison compare.d
./build/array_comparison

ldc2 -betterC -checkaction=halt -mtriple=wasm32-unknown-emscripten \
    -I=../../source -i -c -of=build/array_stress.o test.d

emcc build/array_stress.o -o build/array_stress.js \
    -Wl,--wrap=realloc -Wl,--wrap=free \
    --no-entry -sMODULARIZE=1 -sENVIRONMENT=node \
    -sEXPORTED_FUNCTIONS='["_runTests"]'

node test.js
