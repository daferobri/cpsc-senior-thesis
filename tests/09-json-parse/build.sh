#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"
cjson_dir=../../source/cjson
mkdir -p build

ldc2 \
    -mtriple=wasm32-unknown-emscripten \
    -betterC \
    -checkaction=halt \
    -I="$cjson_dir" \
    -J=fixtures \
    -i \
    -c \
    -of=build/json_parse.o \
    test.d

emcc -c "$cjson_dir/cJSON.c" -o build/cJSON.o

emcc build/json_parse.o build/cJSON.o \
    -o build/json_parse.js \
    --no-entry \
    -sMODULARIZE=1 \
    -sENVIRONMENT=node \
    -sEXPORTED_FUNCTIONS='["_runTests"]'

node test.js
