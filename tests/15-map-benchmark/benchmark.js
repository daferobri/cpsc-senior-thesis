const assert = require("node:assert/strict");
const { performance } = require("node:perf_hooks");
const createModule = require("./build/map_benchmark.js");

const warmups = 4;
const trials = 21;
const targetLookups = 1_000_000;

async function main() {
    const wasm = await createModule();
    console.log(`Warm-up batches per case: ${warmups}, measured batches: ${trials}`);
    console.log("workload,entries,capacity,lookup,lookups_per_batch,median_ns_per_lookup,mean_probes,max_probes");

    for (const [large, name] of ["animation", "asset-cache"].entries()) {
        const count = wasm._setupBenchmark(large);
        assert.equal(count, large ? 3072 : 8, `${name} setup`);
        const capacity = wasm._tableCapacity();
        const passes = Math.ceil(targetLookups / count);
        const operations = count * passes;
        const expected = [passes * count * (count + 1) / 2, operations];
        const times = [[], []];

        for (let trial = 0; trial < warmups + trials; trial++) {
            for (const miss of [trial % 2, 1 - trial % 2]) {
                const start = performance.now();
                const checksum = wasm._runLookups(miss, passes);
                const elapsed = performance.now() - start;
                assert.equal(checksum, expected[miss], `${name} lookup checksum`);
                if (trial >= warmups) times[miss].push(elapsed * 1e6 / operations);
            }
        }

        for (const [miss, kind] of ["hit", "miss"].entries()) {
            times[miss].sort((left, right) => left - right);
            const median = times[miss][Math.floor(trials / 2)];
            const meanProbes = wasm._probeStatistic(miss, 0) / count;
            const maxProbes = wasm._probeStatistic(miss, 1);
            assert.ok(meanProbes >= 1 && meanProbes <= maxProbes && maxProbes <= capacity);
            console.log([name, count, capacity, kind, operations, median.toFixed(3),
                meanProbes.toFixed(3), maxProbes].join(","));
        }
        wasm._finishBenchmark();
    }
}

main().catch(error => {
    console.error(error);
    process.exitCode = 1;
});
