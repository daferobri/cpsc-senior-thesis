const assert = require("node:assert/strict");
const createModule = require("./build/array_stress.js");

const cases = [
    "first allocation failure and retry",
    "growth failure preserves data, capacity, and the live slice",
    "forced relocation and slice reacquisition",
    "repeated ownership, cleanup, and reuse",
];

async function main() {
    const wasm = await createModule();
    for (const [id, name] of cases.entries()) {
        const result = wasm._runTests(id);
        assert.equal(result, 0, `${name} failed at test.d:${result}`);
        console.log(`PASS: ${name}`);
    }
    assert.equal(wasm._runTests(cases.length), -1, "unknown test ID");
    console.log(`${cases.length}/${cases.length} Wasm stress tests passed`);
}

main().catch(error => {
    console.error(error);
    process.exitCode = 1;
});
