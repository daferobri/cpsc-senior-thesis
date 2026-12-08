# Clean checkout build baseline

All 11 experiment build scripts and the separate experiment 04 browser build exited with status 0 at commit `df6cc155227cda432fa3da15a58dac63dca3c7b9`. The automated assertions in experiments 04, 08, 09, and 10 passed under Node. The SDL browser builds linked successfully. This baseline describes the recorded checkout. The
[later port and deployment](betterc-support-matrix.md#integration-and-deployment-evidence)
are recorded separately.

## Environment

- WSL2 Linux `6.18.40.1-microsoft-standard-WSL2` on x86-64
- LDC 1.43.0 with the DMD 2.113.0 frontend and LLVM 22.1.8
- Emscripten 6.0.12 at revision `5488e0871d46d19a3209988190fa6a653126256f`
- DUB 1.42.0 and Node.js 18.19.1

The detached clone started and ended with empty `git status --porcelain` output. It used the host's installed toolchain, DUB package cache, and Emscripten cache. The baseline covers a clean source checkout with those prerequisites available.

## Reproduction commands

Run from the repository root with `ldc2`, `emcc`, `dub`, and `node` on `PATH`.

```bash
baseline_dir=$(mktemp -d)
git clone --no-local . "$baseline_dir/checkout"
cd "$baseline_dir/checkout"
git checkout --detach df6cc155227cda432fa3da15a58dac63dca3c7b9
git status --porcelain

(cd tests/01-basic-wasm && bash build.sh)
(cd tests/02-int-array && bash build.sh)
bash tests/03-emscripten-test/build.sh
bash tests/04-emscripten-dynamic-array/build.sh
bash tests/05-emscripten-sdl3/build.sh
bash tests/06-emscripten-bindbc/scripts/build.sh
bash tests/07-sdl-animation/scripts/build.sh
bash tests/08-int-map/build.sh
bash tests/09-json-parse/build.sh
bash tests/10-generic-map/build.sh
bash tests/11-animation-map/scripts/build.sh
bash tests/04-emscripten-dynamic-array/build-html.sh

git status --porcelain
```

## Observed results

| Experiment | Exit status | Observed output or artifact |
| --- | --- | --- |
| 01 Basic Wasm | 0 | Node printed `10 + 20 = 30`. |
| 02 Integer array | 0 | Node printed `Test success: true`, length `3`, and elements `10`, `20`, `30`. |
| 03 Emscripten allocation | 0 | Node printed `Result: 60`. |
| 04 Dynamic array | 0 | Node printed `PASS: all dynamic array tests` after two rounds. |
| 05 SDL3 | 0 | Browser build linked. |
| 06 BindBC SDL | 0 | DUB built the archive and Emscripten linked the browser build. |
| 07 SDL animation | 0 | DUB built the archive and Emscripten linked the browser build. |
| 08 Integer map | 0 | Node printed `12/12 tests passed`. |
| 09 JSON parsing | 0 | Node printed `3/3 tests passed`. |
| 10 Generic map | 0 | Node printed `4/4 tests passed`. |
| 11 Animation map | 0 | Produced `index.html`, `index.js`, `index.wasm`, and `index.data` in `build/web/`. |
| 04 Browser build | 0 | Printed `Browser build complete.` |

A browser launch was attempted through the installed Windows Edge executable. WSL interop failed with `UtilBindVsockAnyPort:317: socket failed 1`. For the experiment 11 browser check, serve the built directory with the following command, open `http://localhost:8000`, and verify that both sprites animate and only the player responds to WASD.

```bash
python3 -m http.server 8000 -d tests/11-animation-map/build/web
```
