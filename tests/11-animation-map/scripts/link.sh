#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

asset_flags=()
if [[ -d assets && -n $(find assets -type f -print -quit) ]]; then
    asset_flags+=(--preload-file assets@/assets)
fi

emcc -c ../../source/cjson/cJSON.c -o build/web/cJSON.o
emcc build/web/libapplication.a build/web/cJSON.o -o build/web/index.html \
    --use-port=sdl3 "${asset_flags[@]}" \
    -sALLOW_MEMORY_GROWTH=1 -sASSERTIONS=2 -g
