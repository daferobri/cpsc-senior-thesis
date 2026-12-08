# Gravity Jump WebAssembly lifecycle results

Before the fix, one Level 1 restart left an additional 1,562-byte SDL allocation live. That matches the 1,561-byte map file plus its terminating
NUL. The parser advanced the file pointer before passing it to `SDL_free`.
The fix retains the allocation's base pointer and uses a separate parse
cursor. [Tilemap loader](../../demo/src/tilemap.d)

## Reproduce

Run from the repository root with LDC, DUB, Emscripten, Python 3, and Node
available.

```bash
bash tests/14-demo-lifecycle/build.sh
```

The recorded run used LDC 1.43.0, Emscripten 6.0.12, SDL 3.4.2, and Node
18.19.1 on x86-64 WSL2. The test uses SDL dummy video and audio drivers
and the software renderer. It uses the demo's assets and production scene
code. It opens both sound streams, warms each level before sampling,
and reaches Level 2 by completing Level 1 with scripted input. Every
restart must match the warmed live allocation counts and byte totals for
that level.

The harness tracks requested bytes and live blocks for wrapped C allocation
calls and SDL's allocator hooks, starting after SDL, the window, and the
renderer are initialized. Wasm linear memory is reported separately and
includes memory outside the tracking window, including the embedded assets.
The test covers the headless configuration and allocation paths observed by
these hooks.

## Observed results after the fix

| Checkpoint | C blocks | C bytes | SDL blocks | SDL bytes | Wasm linear memory in bytes |
| --- | ---: | ---: | ---: | ---: | ---: |
| Level 1 warmed | 140 | 9,691 | 234 | 5,441,427 | 17,235,968 |
| Level 1 after 100 restarts | 140 | 9,691 | 234 | 5,441,427 | 17,235,968 |
| Level 2 warmed | 140 | 9,691 | 234 | 5,441,427 | 17,235,968 |
| Level 2 after 100 restarts | 140 | 9,691 | 234 | 5,441,427 | 17,235,968 |
| After scene and resource cleanup | 0 | 0 | 121 | 11,532 | 17,235,968 |
| After renderer and window destruction and SDL shutdown | 0 | 0 | 0 | 0 | 17,235,968 |

All 200 restart checks passed. The remaining SDL blocks were released during
the final renderer, window, and SDL teardown. Wasm linear memory retained its
capacity after the tracked allocations were freed.
