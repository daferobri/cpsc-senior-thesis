module native_map_runner;

import core.time : MonoTime;
import std.algorithm.sorting : sort;
import std.exception : enforce;
import std.stdio : writefln, writeln;

extern(C) {
    int setupBenchmark(int large);
    uint runLookups(int miss, int passes);
    uint runNativeLookups(int miss, int passes);
    void finishBenchmark();
}

private enum warmups = 4;
private enum trials = 21;
private enum targetLookups = 1_000_000;

void main() {
    writefln("Warm-up batches per case: %d, measured batches: %d", warmups, trials);
    writeln("workload,entries,implementation,lookup,lookups_per_batch,median_ns_per_lookup");

    foreach (int large, workload; ["animation", "asset-cache"]) {
        int count = setupBenchmark(large);
        enforce(count == (large ? 3_072 : 8), "Could not set up benchmark");
        scope(exit) finishBenchmark();

        int passes = (targetLookups + count - 1) / count;
        int operations = count * passes;
        uint[2] expected = [cast(uint)(cast(ulong) operations * (count + 1) / 2),
                            cast(uint) operations];
        long[trials][4] samples;
        foreach (trial; 0 .. warmups + trials) {
            // Alternate which map goes first and rotate the lookup kind.
            foreach (offset; 0 .. 4) {
                int sample = (trial + offset) % 4;
                int miss = sample / 2;
                auto lookup = sample % 2 == 0 ? &runLookups : &runNativeLookups;
                auto start = MonoTime.currTime;
                auto checksum = lookup(miss, passes);
                auto elapsed = MonoTime.currTime - start;
                enforce(checksum == expected[miss], "Lookup checksum differs");
                if (trial >= warmups)
                    samples[sample][trial - warmups] = elapsed.total!"nsecs";
            }
        }

        foreach (sample, ref times; samples) {
            sort(times[]);
            auto name = sample % 2 == 0 ? "BetterCMap" : "D associative array";
            auto kind = sample < 2 ? "hit" : "miss";
            writefln("%s,%d,%s,%s,%d,%.3f", workload, count, name, kind, operations,
                cast(double) times[trials / 2] / operations);
        }
    }
}
