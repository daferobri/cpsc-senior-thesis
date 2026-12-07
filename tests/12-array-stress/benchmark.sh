#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"
mkdir -p build
ldc2 -O3 -I=../../source -i -of=build/array_benchmark benchmark.d
./build/array_benchmark
