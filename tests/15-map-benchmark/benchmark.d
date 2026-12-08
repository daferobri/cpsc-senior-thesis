module map_benchmark;

import betterc_map : BetterCMap;
import core.stdc.stdio : snprintf;

private enum largeSize = 3_072;
private enum keyBytes = 32;
private __gshared BetterCMap!(string, uint) cache;
private __gshared char[keyBytes][largeSize] hitStorage, missStorage;
private __gshared string[largeSize] hitKeys, missKeys;
private __gshared size_t[largeSize] queryOrder;
private __gshared size_t keyCount;

version (NativeMapBenchmark) {
    private uint[string] nativeCache;
}

private immutable string[8] animationHits = [
    "walkDown", "walkLeft", "walkRight", "walkUp",
    "idleDown", "idleLeft", "idleRight", "idleUp",
];
private immutable string[8] animationMisses = [
    "fallDown", "fallLeft", "fallRight", "fallUp",
    "jumpDown", "jumpLeft", "jumpRight", "jumpUp",
];

extern(C) int setupBenchmark(int large) {
    cache.freeMemory();
    version (NativeMapBenchmark) nativeCache = null;
    keyCount = large ? largeSize : animationHits.length;
    foreach (i; 0 .. keyCount) {
        if (large) {
            int hitLength = snprintf(hitStorage[i].ptr, keyBytes, "textures/tile-%04x.png", cast(uint) i);
            int missLength = snprintf(missStorage[i].ptr, keyBytes, "textures/tile-%04x.png", cast(uint)(i + largeSize));
            if (hitLength <= 0 || missLength <= 0 || hitLength >= keyBytes || missLength >= keyBytes)
                return 0;
            hitKeys[i] = cast(string) hitStorage[i][0 .. hitLength];
            missKeys[i] = cast(string) missStorage[i][0 .. missLength];
        } else {
            hitKeys[i] = animationHits[i];
            missKeys[i] = animationMisses[i];
        }
        uint value = cast(uint)(i + 1);
        if (!cache.put(hitKeys[i], value)) return 0;
        version (NativeMapBenchmark) nativeCache[hitKeys[i]] = value;
        queryOrder[i] = i;
    }

    // Shuffle once so a timed batch visits every query exactly once per pass.
    uint seed = 42;
    foreach_reverse (i; 1 .. keyCount) {
        seed = seed * 1_664_525 + 1_013_904_223;
        size_t j = seed % (i + 1);
        auto selected = queryOrder[i];
        queryOrder[i] = queryOrder[j];
        queryOrder[j] = selected;
    }

    foreach (i; 0 .. keyCount) {
        uint value;
        if (!cache.get(hitKeys[i], value) || value != i + 1 || cache.get(missKeys[i], value))
            return 0;
        version (NativeMapBenchmark) {
            auto nativeValue = hitKeys[i] in nativeCache;
            if (nativeValue is null || *nativeValue != i + 1 || (missKeys[i] in nativeCache) !is null)
                return 0;
        }
    }
    return cast(int) keyCount;
}

extern(C) size_t tableCapacity() {
    return cache.benchmarkCapacity();
}

extern(C) size_t probeStatistic(int miss, int maximum) {
    auto keys = miss ? missKeys[] : hitKeys[];
    size_t result;
    foreach (i; 0 .. keyCount) {
        auto probes = cache.benchmarkProbeCount(keys[i]);
        if (!maximum) result += probes;
        else if (probes > result) result = probes;
    }
    return result;
}

private uint lookupBatch(bool useNative)(int miss, int passes) {
    auto keys = miss ? missKeys[] : hitKeys[];
    uint checksum;
    foreach (pass; 0 .. passes) {
        foreach (i; queryOrder[0 .. keyCount]) {
            static if (useNative) {
                auto value = keys[i] in nativeCache;
                checksum += value is null ? 1 : *value;
            } else {
                uint value;
                checksum += cache.get(keys[i], value) ? value : 1;
            }
        }
    }
    return checksum;
}

extern(C) uint runLookups(int miss, int passes) {
    return lookupBatch!false(miss, passes);
}

version (NativeMapBenchmark) {
    extern(C) uint runNativeLookups(int miss, int passes) {
        return lookupBatch!true(miss, passes);
    }
}

extern(C) void finishBenchmark() {
    cache.freeMemory();
    version (NativeMapBenchmark) nativeCache = null;
}
