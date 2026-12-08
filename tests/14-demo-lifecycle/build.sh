#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"
experiment_dir=$PWD
mkdir -p build
cd ../../demo

dub build --compiler=ldc2 --arch=wasm32-unknown-emscripten --combined
dub describe --compiler=ldc2 --arch=wasm32-unknown-emscripten > "$experiment_dir/build/dub.json"

mapfile -t import_flags < <(python3 - "$experiment_dir/build/dub.json" <<'PY'
import json
from pathlib import Path
import sys

for package in json.loads(Path(sys.argv[1]).read_text())["packages"]:
    for directory in package["importPaths"]:
        print(f"-I={Path(package['path']) / directory}")
PY
)

ldc2 -betterC -mtriple=wasm32-unknown-emscripten \
    -d-version=BindSDL_Static -d-version=SDL_3_4_2 -I=src -I=../source \
    "${import_flags[@]}" -c "$experiment_dir/test.d" -of="$experiment_dir/build/test.o"

emcc -c "$experiment_dir/allocations.c" --use-port=sdl3 -o "$experiment_dir/build/allocations.o"
emcc -c ../source/cjson/cJSON.c -o "$experiment_dir/build/cJSON.o"
emcc "$experiment_dir/build/test.o" "$experiment_dir/build/allocations.o" \
    build/web/libapplication.a "$experiment_dir/build/cJSON.o" \
    -Wl,--wrap=malloc,--wrap=calloc,--wrap=realloc,--wrap=free,--wrap=SDL_LoadFile \
    --use-port=sdl3 --embed-file assets@/assets --embed-file game@/game \
    -sENVIRONMENT=node -sALLOW_MEMORY_GROWTH=1 -o "$experiment_dir/build/lifecycle.js"
node "$experiment_dir/build/lifecycle.js"
