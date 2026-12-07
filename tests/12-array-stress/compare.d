module compare;

import betterc_array : BetterCArray;
import std.exception : enforce;
import std.stdio : writeln;

void main() {
    int[] native;
    BetterCArray!int betterc;

    foreach (i; 0 .. 4) {
        native ~= i;
        enforce(betterc.push(i), "BetterCArray append failed");
    }

    auto nativeAlias = native;
    auto borrowed = betterc[];
    nativeAlias[1] = 42;
    borrowed[1] = 42;
    assert(native[1] == 42 && betterc.get(1) == 42);
    writeln("PASS: native array assignment and BetterC borrowing both share elements");

    // Keep the native slice alive across repeated growth.
    // Discard the BetterC view before the same append workload.
    borrowed = null;
    foreach (i; 4 .. 65_536) {
        native ~= i;
        enforce(betterc.push(i), "BetterCArray append failed");
    }
    assert(native.ptr !is nativeAlias.ptr, "native append did not relocate");
    assert(nativeAlias.length == 4 && nativeAlias[0] == 0 && nativeAlias[1] == 42 &&
        nativeAlias[2] == 2 && nativeAlias[3] == 3);
    nativeAlias[1] = -1;
    assert(native[1] == 42);
    writeln("PASS: retained native slice remains usable after append relocates the array");

    // Read the BetterC data through a fresh view of the current buffer.
    auto fresh = betterc[];
    assert(fresh == native);
    writeln("PASS: both containers preserve all ", fresh.length, " elements across growth");

    // Deliberately release the BetterC owner after dropping its final view.
    fresh = null;
    betterc.freeMemory();
    assert(betterc.isEmpty());
}
