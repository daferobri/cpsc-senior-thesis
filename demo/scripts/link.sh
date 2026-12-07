#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

emcc -c ../source/cjson/cJSON.c -o build/web/cJSON.o
emcc build/web/libapplication.a build/web/cJSON.o -o build/web/index.html \
    --use-port=sdl3 --preload-file assets@/assets --preload-file game@/game \
    -sALLOW_MEMORY_GROWTH=1 -sASSERTIONS=2
