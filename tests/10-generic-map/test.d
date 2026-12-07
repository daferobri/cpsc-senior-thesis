module test;

import betterc_map : BetterCMap;

private int testAnimationSequences() {
    alias Frames = immutable(uint)[];
    static immutable uint[] walk = [4, 6, 5, 7];
    static immutable uint[] idle = [0];
    immutable char[9] lookup = "walk.left";
    BetterCMap!(string, Frames) map;
    Frames result = idle;

    if (map.get(lookup[], result) || result.ptr !is idle.ptr) return __LINE__;
    if (!map.put("walk.left", walk) || !map.put("idle.down", idle)) return __LINE__;
    if (!map.get(lookup[], result) || result.ptr !is walk.ptr) return __LINE__;
    if (result.length != 4 || result[1] != 6 || result[2] != 5) return __LINE__;
    if (map.get("walk", result) || map.get("Walk.left", result)) return __LINE__;
    if (!map.put(lookup[], idle) || map.length() != 2) return __LINE__;
    if (!map.get("walk.left", result) || result.ptr !is idle.ptr) return __LINE__;
    return 0;
}

private int testStringGrowth() {
    immutable char[2][32] keys = [
        "aa", "ab", "ac", "ad", "ae", "af", "ag", "ah",
        "ai", "aj", "ak", "al", "am", "an", "ao", "ap",
        "ba", "bb", "bc", "bd", "be", "bf", "bg", "bh",
        "bi", "bj", "bk", "bl", "bm", "bn", "bo", "bp"
    ];
    BetterCMap!(string, int) map;
    foreach (int i, ref key; keys)
        if (!map.put(key[], i)) return __LINE__;
    if (!map.put("", -1) || !map.put("a\0b", -2)) return __LINE__;
    if (map.length() != keys.length + 2) return __LINE__;

    int result;
    foreach (int i, ref key; keys)
        if (!map.get(key[], result) || result != i) return __LINE__;
    if (!map.get("", result) || result != -1) return __LINE__;
    if (!map.get("a\0b", result) || result != -2) return __LINE__;
    if (map.get("a", result) || result != -2) return __LINE__;
    return 0;
}

private int testIntegerCollisions() {
    BetterCMap!(int, long) map;
    foreach (i; 0 .. 120)
        if (!map.put(i * 16 - 1, 4_000_000_000L + i)) return __LINE__;
    if (map.length() != 120) return __LINE__;

    long result;
    foreach (i; 0 .. 120)
        if (!map.get(i * 16 - 1, result) || result != 4_000_000_000L + i)
            return __LINE__;
    if (map.get(int.min, result)) return __LINE__;
    return 0;
}

private int testEnumAndReuse() {
    enum Component { transform, sprite }
    struct Position { int x; int y; }
    BetterCMap!(Component, Position) map;
    if (!map.put(Component.transform, Position(5, 9))) return __LINE__;
    map.freeMemory();
    map.freeMemory();

    Position result = Position(1, 2);
    if (map.length() != 0 || map.get(Component.transform, result)) return __LINE__;
    if (result.x != 1 || result.y != 2) return __LINE__;
    if (!map.put(Component.sprite, Position(-3, 4))) return __LINE__;
    if (!map.get(Component.sprite, result) || result.x != -3 || result.y != 4)
        return __LINE__;
    return 0;
}

private int testEntryIteration() {
    int[20] resources;
    immutable char[2][20] paths = [
        "aa", "ab", "ac", "ad", "ae", "af", "ag", "ah", "ai", "aj",
        "ak", "al", "am", "an", "ao", "ap", "aq", "ar", "as", "at"
    ];
    BetterCMap!(string, int*) map;
    foreach (path, resource; map)
        return __LINE__;

    foreach (i, ref path; paths)
        if (!map.put(path[], &resources[i])) return __LINE__;

    bool[20] seen;
    size_t visited;
    foreach (path, resource; map) {
        if (path.length != 2 || path[0] != 'a' || path[1] < 'a' || path[1] > 't')
            return __LINE__;
        size_t index = path[1] - 'a';
        if (seen[index] || resource !is &resources[index]) return __LINE__;
        seen[index] = true;
        ++visited;
    }
    if (visited != paths.length) return __LINE__;

    visited = 0;
    foreach (path, resource; map) {
        ++visited;
        break;
    }
    if (visited != 1) return __LINE__;

    map.freeMemory();
    foreach (path, resource; map)
        return __LINE__;
    return 0;
}

extern(C) int runTests(int testId) {
    switch (testId) {
        case 0: return testAnimationSequences();
        case 1: return testStringGrowth();
        case 2: return testIntegerCollisions();
        case 3: return testEnumAndReuse();
        case 4: return testEntryIteration();
        default: return -1;
    }
}
