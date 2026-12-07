#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"
mkdir -p build

ldc2 -betterC -checkaction=halt -I=../../source -i \
    -of=build/debug_print_native test.d

ldc2 -betterC -checkaction=halt -mtriple=wasm32-unknown-emscripten \
    -I=../../source -i -c -of=build/debug_print.o test.d

emcc build/debug_print.o -sENVIRONMENT=node -o build/debug_print.js

./build/debug_print_native > build/native.out
node build/debug_print.js > build/wasm.out
node test.js
