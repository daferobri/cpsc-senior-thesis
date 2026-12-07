module benchmark;

import betterc_array : BetterCArray;
import core.memory : GC;
import core.time : MonoTime;
import std.algorithm.sorting : sort;
import std.exception : enforce;
import std.stdio : writefln, writeln;

enum warmupTrials = 4;
enum measuredTrials = 21;

struct Sample {
    long appendNs;
    long readNs;
    size_t appendCollections;
}

pragma(inline, false)
long sumValues(const(int)[] elements) {
    long sum;
    foreach (element; elements)
        sum += element;
    return sum;
}

Sample measure(bool useBetterC)(int count) {
    static if (useBetterC)
        BetterCArray!int array;
    else
        int[] array;

    // Begin each trial after an explicit collection outside the timed regions.
    GC.collect();
    auto collectionsBefore = GC.profileStats.numCollections;
    auto appendStart = MonoTime.currTime;
    foreach (i; 0 .. count) {
        static if (useBetterC) {
            if (!array.push(i))
                enforce(false, "BetterCArray allocation failed");
        } else {
            array ~= i;
        }
    }
    auto appendEnd = MonoTime.currTime;
    auto appendCollections = GC.profileStats.numCollections - collectionsBefore;

    auto elements = array[];
    auto readStart = MonoTime.currTime;
    auto sum = sumValues(elements);
    auto readEnd = MonoTime.currTime;

    enforce(elements.length == count && sum == cast(long) count * (count - 1) / 2,
        "array length or checksum differs");
    return Sample((appendEnd - appendStart).total!"nsecs",
        (readEnd - readStart).total!"nsecs", appendCollections);
}

void printSummary(int count, string name, const(Sample)[] samples) {
    long[measuredTrials] appendTimes, readTimes;
    size_t collections;
    foreach (i, sample; samples) {
        appendTimes[i] = sample.appendNs;
        readTimes[i] = sample.readNs;
        collections += sample.appendCollections;
    }
    sort(appendTimes[]);
    sort(readTimes[]);
    auto appendMedian = appendTimes[measuredTrials / 2];
    auto readMedian = readTimes[measuredTrials / 2];

    writefln("%d,%s,%d,%.3f,%d,%.3f,%d",
        count, name, appendMedian, cast(double) appendMedian / count,
        readMedian, cast(double) readMedian / count, collections);
}

void main() {
    writefln("Warmups per implementation and size: %d, measured trials: %d",
        warmupTrials, measuredTrials);
    writeln("elements,implementation,append_median_ns,append_ns_per_element,"
        ~ "read_median_ns,read_ns_per_element,append_gc_collections");

    foreach (int count; [1_024, 65_536, 1_048_576]) {
        Sample[measuredTrials] nativeSamples, betterCSamples;
        foreach (trial; 0 .. warmupTrials + measuredTrials) {
            Sample nativeSample, betterCSample;
            if (trial % 2 == 0) {
                nativeSample = measure!false(count);
                betterCSample = measure!true(count);
            } else {
                betterCSample = measure!true(count);
                nativeSample = measure!false(count);
            }
            if (trial >= warmupTrials) {
                nativeSamples[trial - warmupTrials] = nativeSample;
                betterCSamples[trial - warmupTrials] = betterCSample;
            }
        }

        printSummary(count, "D array", nativeSamples[]);
        printSummary(count, "BetterCArray", betterCSamples[]);
    }
}
