module test;

import betterc_array : BetterCArray;
import core.stdc.stdlib : malloc;
import core.stdc.string : memcpy;

extern(C) void __real_free(void* pointer);

private struct AllocatorState {
    void* live;
    size_t size;
    size_t attempts;
    size_t moves;
    size_t releases;
    bool failNext;
    bool unexpected;
}

private __gshared AllocatorState allocator;

// The linker redirects BetterCArray's C allocation calls to these wrappers.
// Keep the old block live until its data has been copied to the new block.
extern(C) void* __wrap_realloc(void* pointer, size_t size) {
    ++allocator.attempts;
    if (pointer !is allocator.live || size <= allocator.size) {
        allocator.unexpected = true;
        return null;
    }
    if (allocator.failNext) {
        allocator.failNext = false;
        return null;
    }

    auto replacement = malloc(size);
    if (replacement is null) return null;
    if (pointer !is null) {
        memcpy(replacement, pointer, allocator.size);
        __real_free(pointer);
        ++allocator.moves;
    }
    allocator.live = replacement;
    allocator.size = size;
    return replacement;
}

extern(C) void __wrap_free(void* pointer) {
    if (pointer is null) return;
    if (pointer !is allocator.live) {
        allocator.unexpected = true;
        return;
    }
    __real_free(pointer);
    allocator.live = null;
    allocator.size = 0;
    ++allocator.releases;
}

private int testInitialFailure() {
    BetterCArray!int values;
    allocator.failNext = true;
    if (values.push(10)) return __LINE__;
    if (allocator.attempts != 1 || allocator.live !is null) return __LINE__;
    if (!values.isEmpty() || values.length() != 0 || values.getCapacity() != 0 ||
        values[].ptr !is null) return __LINE__;
    if (!values.push(10) || values.get(0) != 10) return __LINE__;
    return 0;
}

private int testGrowthFailure() {
    BetterCArray!int values;
    foreach (i; 0 .. 4)
        if (!values.push(i + 10)) return __LINE__;

    auto view = values[];
    auto capacity = values.getCapacity();
    allocator.failNext = true;
    if ((values ~= 99)) return __LINE__;
    if (allocator.failNext || allocator.attempts != 2 || allocator.moves != 0)
        return __LINE__;
    if (values.length() != 4 || values.getCapacity() != capacity ||
        values[].ptr !is view.ptr) return __LINE__;
    foreach (i; 0 .. 4)
        if (view[i] != i + 10) return __LINE__;

    view = null;
    if (!values.push(99) || values.length() != 5 || values.get(4) != 99)
        return __LINE__;
    return 0;
}

private int testMovingGrowth() {
    BetterCArray!int values;
    foreach (i; 0 .. 4)
        if (!values.push(i)) return __LINE__;

    auto view = values[1 .. $];
    view[0] = 42;
    if (values.get(1) != 42) return __LINE__;
    view = null;

    if (!values.push(4) || allocator.moves != 1) return __LINE__;
    // Growth moved and freed the old buffer. Only use the new slice.
    auto fresh = values[];
    if (fresh.length != 5 || fresh[0] != 0 || fresh[1] != 42 ||
        fresh[2] != 2 || fresh[3] != 3 || fresh[4] != 4) return __LINE__;
    fresh = null;
    values.freeMemory();
    if (values[].ptr !is null || allocator.live !is null) return __LINE__;
    return 0;
}

private int testRepeatedOwnership() {
    static assert(!__traits(compiles, {
        BetterCArray!int owner;
        auto copy = owner;
    }));

    foreach (cycle; 0 .. 100) {
        {
            BetterCArray!int values;
            foreach (i; 0 .. 257)
                if (!values.push(cycle + i)) return __LINE__;
            foreach (i, value; values[])
                if (value != cycle + i) return __LINE__;

            if (cycle % 2 == 0) {
                values.freeMemory();
                values.freeMemory();
                if (allocator.live !is null || !values.isEmpty()) return __LINE__;
                if (!values.push(cycle) || values.get(0) != cycle) return __LINE__;
            }
        }
        if (allocator.live !is null || allocator.unexpected) return __LINE__;
    }

    if (allocator.releases != 150 || allocator.moves != 700) return __LINE__;
    return 0;
}

extern(C) int runTests(int id) {
    if (allocator.live !is null) return __LINE__;
    allocator = AllocatorState.init;
    int failure;
    switch (id) {
        case 0: failure = testInitialFailure(); break;
        case 1: failure = testGrowthFailure(); break;
        case 2: failure = testMovingGrowth(); break;
        case 3: failure = testRepeatedOwnership(); break;
        default: return -1;
    }
    if (allocator.unexpected || allocator.live !is null) return __LINE__;
    return failure;
}

version (NativeRunner) {
    import core.stdc.stdio : printf;

    extern(C) int main() {
        foreach (id; 0 .. 4) {
            int result = runTests(id);
            if (result != 0) {
                printf("FAIL: case %d at test.d:%d\n", id, result);
                return 1;
            }
            printf("PASS: case %d\n", id);
        }
        return runTests(4) == -1 ? 0 : 1;
    }
}
