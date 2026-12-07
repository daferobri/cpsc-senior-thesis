const assert = require("node:assert/strict");
const createModule = require("./build/generic_map.js");

const tests = [
    "look up and update named animation sequences",
    "preserve string keys through growth",
    "preserve colliding integer keys through growth",
    "store struct values by enum key and reuse a cleared map",
    "iterate cache entries after growth and stop early",
];

async function main() {
    const wasm = await createModule();

    for (const [id, name] of tests.entries()) {
        const result = wasm._runTests(id);
        assert.equal(result, 0, `${name} failed at test.d:${result}`);
        console.log(`PASS: ${name}`);
    }

    assert.equal(wasm._runTests(tests.length), -1, "unknown test ID");
    console.log(`${tests.length}/${tests.length} tests passed`);
}

main().catch(error => {
    console.error(error);
    process.exitCode = 1;
});
