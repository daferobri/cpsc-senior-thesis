#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"
mkdir -p build

ldc2 \
    -mtriple=wasm32-unknown-emscripten \
    -betterC \
    -checkaction=halt \
    -I=../../source \
    -i \
    -c \
    -of=build/generic_map.o \
    test.d

emcc build/generic_map.o \
    -o build/generic_map.js \
    --no-entry \
    -sMODULARIZE=1 \
    -sENVIRONMENT=node \
    -sEXPORTED_FUNCTIONS='["_runTests"]'

node test.js
