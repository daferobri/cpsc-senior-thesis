module native_map_runner;

import core.time : MonoTime;
import std.algorithm.sorting : sort;
import std.exception : enforce;
import std.stdio : writef, writefln, writeln;

extern(C) {
    int setupBenchmark(int large);
    uint runLookups(int miss, int passes);
    uint runQuadraticLookups(int miss, int passes);
    size_t tableCapacity();
    size_t quadraticCapacity();
    size_t probeStatistic(int miss, int maximum);
    size_t quadraticProbeStatistic(int miss, int maximum);
    uint runNativeLookups(int miss, int passes);
    void finishBenchmark();
}

private enum warmups = 4;
private enum trials = 21;
private enum targetLookups = 1_000_000;

void main() {
    writefln("Warm-up batches per case: %d, measured batches: %d", warmups, trials);
    writeln("workload,entries,implementation,lookup,lookups_per_batch,median_ns_per_lookup,mean_probes,max_probes");

    foreach (int large, workload; ["animation", "asset-cache"]) {
        int count = setupBenchmark(large);
        enforce(count == (large ? 3_072 : 8), "Could not set up benchmark");
        scope(exit) finishBenchmark();

        int passes = (targetLookups + count - 1) / count;
        int operations = count * passes;
        uint[2] expected = [cast(uint)(cast(ulong) operations * (count + 1) / 2),
                            cast(uint) operations];
        enforce(tableCapacity() == quadraticCapacity(), "BetterC map capacities differ");
        auto lookups = [&runLookups, &runQuadraticLookups, &runNativeLookups];
        auto names = ["BetterCMap linear", "BetterCMap quadratic", "D associative array"];
        long[trials][6] samples;
        foreach (trial; 0 .. warmups + trials) {
            // Alternate which map goes first and rotate the lookup kind.
            foreach (offset; 0 .. 6) {
                int sample = (trial + offset) % 6;
                int miss = sample / 3;
                auto lookup = lookups[sample % 3];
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
            auto implementation = sample % 3;
            auto miss = cast(int)(sample / 3);
            auto kind = miss ? "miss" : "hit";
            writef("%s,%d,%s,%s,%d,%.3f", workload, count, names[implementation], kind,
                operations, cast(double) times[trials / 2] / operations);
            if (implementation == 2) {
                writeln(",,");
            } else {
                auto probes = implementation == 0 ? &probeStatistic : &quadraticProbeStatistic;
                writefln(",%.3f,%d", cast(double) probes(miss, 0) / count, probes(miss, 1));
            }
        }
    }
}
