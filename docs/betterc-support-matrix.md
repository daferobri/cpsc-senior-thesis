# BetterC support in Gravity Jump

Gravity Jump runs the original game's core operations in a browser using D
compiled with `-betterC`, the C allocator, SDL3, and cJSON. This matrix records
the changes required by four representative engine operations. The comparison
uses the [original Gravity Jump engine][original] and the BetterC port at commit
`8fd5955fdb8b7bdf181feeb29c84f88e894a6dcc`.

| Engine operation | Original call site | BetterC port | Caller-visible change and evidence |
| --- | --- | --- | --- |
| Grow and slice an array | The [scene tree][tree] appends a child with `mChildren ~= t`. The [scene loader][scene] appends integer tiles to an `int[]`. | [Tilemap.Load](../demo/src/tilemap.d) calls `BetterCArray!int.push`. The [scene](../demo/src/scene.d) also owns a growable `BetterCArray!GameObject` and iterates through a slice. | Slicing existing storage compiled directly in BetterC. Built-in append failed on its GC dependency. `push` reports failure with `false` and preserves the old buffer on failure. Callers must drop borrowed views before growth that can relocate the buffer and before freeing the owner. [Array semantics](betterc-array.md) and [experiment 12](../tests/12-array-stress/). |
| Look up and iterate associative-array entries | The [resource manager][resources] caches SDL textures in `SDL_Texture*[string]`, iterates entries to destroy textures, and stores named frame sequences in `long[][string]`. | [BetterCMap](../source/betterc_map.d) supplies `put`, `get`, and `opApply`. The [port's resource manager](../demo/src/resourcemanager.d) uses these for textures, sound, animation data, and named sequences. | Built-in insertion and iteration failed on `TypeInfo` in the probe. The replacement reports allocation failure on insert and a missing key on lookup. Cache keys and values can borrow backing storage. Cache teardown destroys resources explicitly and then frees the map's table. [Experiment 10](../tests/10-generic-map/) covers lookups, growth, and pointer-value iteration. |
| Construct and dispatch a player script | [PlayerScript][script] derives from `IScript`. The [game object][object] dispatches through attached script references, and its factory constructs the player script with `new`. | [PlayerScript](../demo/src/script.d) is a struct owned by [Scene](../demo/src/scene.d). The scene calls its update method directly and handles death, progression, and victory using the returned result. | The class probe compiled to an object in BetterC and failed to link on `_d_allocclass`, class metadata, and `Object` methods. The port retains per-player behavior and state with explicit initialization, reset, and dispatch. |
| Load JSON assets | The [scene loader][scene] and [resource manager][resources] call `std.json.parseJSON` and look up keys through `JSONValue`. | [LoadJson](../demo/src/assetjson.d) reads a file with SDL and parses its bytes through cJSON. [Scene](../demo/src/scene.d) validates fields and retains the scene document while caches borrow its paths. The [resource manager](../demo/src/resourcemanager.d) copies animation names and frame indices before freeing the animation parse tree. | The `parseJSON` probe failed on `TypeInfo`. The port checks failure explicitly and releases the SDL file buffer, cJSON trees, and copied metadata through their respective owners. [Experiment 09](../tests/09-json-parse/) checks nested animation data, missing and wrong types, and malformed JSON. |

## Compiler evidence

The probes used LDC 1.43.0 and Emscripten 6.0.12. Each operation listed below
compiled to an object in native full D. The class example also linked and ran
in full D.

| Probe | Native BetterC | BetterC targeting WebAssembly |
| --- | --- | --- |
| Slice a supplied `int[]` | Compiled | Compiled |
| Append one integer to `int[]` with `~=` | Compile error for GC-dependent append | Same compile error |
| Insert into and iterate an `int[string]` | Compile error for `TypeInfo` in `core.internal.newaa` | Same compile error |
| Construct a derived D class and call an override | Link error for `_d_allocclass`, class metadata, and `Object` methods | Compiled, then failed to link on the same dependencies |
| Read an integer field from `std.json.parseJSON` | Compile error for `TypeInfo` in `std.json` | Same compile error |

Save each probe as a separate `probe.d` and run the following commands.
The object builds isolate frontend support. The last two commands check the
class example's link dependencies.

```bash
ldc2 -c probe.d -of=full-d.o
ldc2 -betterC -c probe.d -of=native-betterc.o
ldc2 -betterC -mtriple=wasm32-unknown-emscripten -c probe.d -of=wasm-betterc.o

# Class probe only
ldc2 -betterC probe.d -of=native-betterc
emcc wasm-betterc.o -o wasm-betterc.js
```

```d
// Slicing
extern(C) int probe(int[] values) { auto view = values[0 .. 1]; return view[0]; }

// Append
extern(C) int probe(int value) { int[] a; a ~= value; return a[0]; }

// Associative array
extern(C) int probe(int value) {
    int[string] map;
    map["coin"] = value;
    int total;
    foreach (key, entry; map) total += entry;
    return total;
}

// Class allocation and dispatch
abstract class Script { int update(); }
class Player : Script { override int update() { return 1; } }
pragma(mangle, "main")
extern(C) int main() {
    Script script = new Player;
    return script.update() == 1 ? 0 : 1;
}

// JSON
import std.json : parseJSON;
extern(C) int probe(string input) { return cast(int) parseJSON(input)["x"].integer; }
```

## Integration and deployment evidence

```bash
bash tests/09-json-parse/build.sh   # 3/3 passed under Node
bash tests/10-generic-map/build.sh  # 5/5 passed under Node
bash tests/12-array-stress/build.sh # 4 native and 4 Wasm stress cases passed
bash demo/scripts/build.sh         # WebAssembly browser build linked
```

Experiment 12 also passed its native DRuntime comparison with 65,536 elements.
The earlier [clean-build baseline](clean-build-baseline.md) and [native
benchmark results](../tests/12-array-stress/benchmark-results.md) record their
own scopes and measurements.

The [GitHub Pages workflow run][deployment] succeeded for the demo commit above.
The author reported that the deployed game worked in the browser. The browser
version and individual playthrough checks were not recorded.

The later [lifecycle experiment](../tests/14-demo-lifecycle/RESULTS.md) exposed
a tilemap file-buffer leak and verified the fix across 200 headless Wasm
restarts. Its results cover the local build with the fix.

[original]: https://github.com/Fall25BuildingGameEngines/finalproject-david-r/tree/681a3e0171e4b353f33f8c9004dade8aa8004cef/PSET/Engine
[tree]: https://github.com/Fall25BuildingGameEngines/finalproject-david-r/blob/681a3e0171e4b353f33f8c9004dade8aa8004cef/PSET/Engine/src/tree.d#L36
[scene]: https://github.com/Fall25BuildingGameEngines/finalproject-david-r/blob/681a3e0171e4b353f33f8c9004dade8aa8004cef/PSET/Engine/src/scene.d#L68
[resources]: https://github.com/Fall25BuildingGameEngines/finalproject-david-r/blob/681a3e0171e4b353f33f8c9004dade8aa8004cef/PSET/Engine/src/resourcemanager.d
[script]: https://github.com/Fall25BuildingGameEngines/finalproject-david-r/blob/681a3e0171e4b353f33f8c9004dade8aa8004cef/PSET/Engine/src/script.d#L14
[object]: https://github.com/Fall25BuildingGameEngines/finalproject-david-r/blob/681a3e0171e4b353f33f8c9004dade8aa8004cef/PSET/Engine/src/gameobject.d#L75
[deployment]: https://github.com/daferobri/cpsc-senior-thesis/actions/runs/47916283637
