module betterc_map;

import core.stdc.stdlib : calloc, free;

private enum isIntegerKey(K) = __traits(isIntegral, K) && is(K : ulong);

// Owns the table. Slice keys and values borrow their backing storage.
// String keys must remain alive and immutable until the map is cleared.
struct BetterCMap(K, V, bool quadratic = false)
    if ((is(K == string) || isIntegerKey!K) && __traits(isPOD, V))
{
    private struct Entry {
        bool occupied;
        K key;
        V value;
    }

    private Entry* entries;
    private size_t capacity;
    private size_t count;

    @disable this(this);

    private static ulong hashKey(K key) {
        static if (is(K == string)) {
            ulong hash = 14695981039346656037UL;
            foreach (char byteValue; key) {
                hash ^= cast(ubyte) byteValue;
                hash *= 1099511628211UL;
            }
            return hash;
        } else {
            return cast(ulong) key;
        }
    }

    private static bool sameKey(K left, K right) {
        static if (is(K == string)) {
            if (left.length != right.length) return false;
            foreach (i, byteValue; left)
                if (byteValue != right[i]) return false;
            return true;
        } else {
            return left == right;
        }
    }

    private static size_t findSlot(bool measure = false)(
        const(Entry)* table, size_t slots, K key, size_t* probes = null
    ) {
        size_t index = cast(size_t)(hashKey(key) % slots);
        static if (quadratic) size_t step = 1;
        static if (measure) *probes = 1;
        while (table[index].occupied && !sameKey(table[index].key, key)) {
            // Triangular offsets cover every slot at power-of-two capacities.
            static if (quadratic) index = (index + step++) % slots;
            else index = (index + 1) % slots;
            static if (measure) ++*probes;
        }
        return index;
    }

    private bool grow() {
        if (capacity > size_t.max / Entry.sizeof / 2) return false;
        size_t newCapacity = capacity == 0 ? 16 : capacity * 2;
        auto newEntries = cast(Entry*) calloc(newCapacity, Entry.sizeof);
        if (newEntries is null) return false;

        foreach (i; 0 .. capacity) {
            if (entries[i].occupied) {
                size_t index = findSlot(newEntries, newCapacity, entries[i].key);
                newEntries[index] = entries[i];
            }
        }

        free(entries);
        entries = newEntries;
        capacity = newCapacity;
        return true;
    }

    // Returns false on allocation failure and preserves existing entries.
    bool put(K key, V value) {
        if (capacity == 0 && !grow()) return false;

        size_t index = findSlot(entries, capacity, key);
        if (entries[index].occupied) {
            entries[index].value = value;
            return true;
        }

        if (count >= capacity - capacity / 4) {
            if (!grow()) return false;
            index = findSlot(entries, capacity, key);
        }
        entries[index] = Entry(true, key, value);
        ++count;
        return true;
    }

    // Leaves value unchanged when the key is missing.
    bool get(K key, ref V value) {
        if (capacity == 0) return false;
        size_t index = findSlot(entries, capacity, key);
        if (!entries[index].occupied) return false;
        value = entries[index].value;
        return true;
    }

    version (BetterCMapBenchmark) {
        size_t benchmarkProbeCount(K key) const {
            if (capacity == 0) return 0;
            size_t probes;
            findSlot!true(entries, capacity, key, &probes);
            return probes;
        }

        size_t benchmarkCapacity() const {
            return capacity;
        }
    }

    // Visits occupied entries in unspecified order. The key and value are
    // passed by value. Do not insert or clear entries during iteration.
    int opApply(scope int delegate(K, V) visit) {
        foreach (i; 0 .. capacity) {
            if (entries[i].occupied) {
                int result = visit(entries[i].key, entries[i].value);
                if (result != 0) return result;
            }
        }
        return 0;
    }

    size_t length() const {
        return count;
    }

    void freeMemory() {
        free(entries);
        entries = null;
        capacity = 0;
        count = 0;
    }

    ~this() {
        freeMemory();
    }
}
