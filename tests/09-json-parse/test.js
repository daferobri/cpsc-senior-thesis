const assert = require("node:assert/strict");
const createModule = require("./build/json_parse.js");

const tests = [
    "parse animation metadata and preserve frame order",
    "inspect missing keys and wrong value types",
    "reject malformed JSON",
];

async function main() {
    const wasm = await createModule();
    let failures = 0;

    for (const [id, name] of tests.entries()) {
        const result = wasm._runTests(id);
        if (result === 0) {
            console.log(`PASS: ${name}`);
        } else {
            failures++;
            const reason = result === -1 ? "unknown test ID" : `test.d:${result}`;
            console.error(`FAIL: ${name} (${reason})`);
        }
    }

    assert.equal(wasm._runTests(tests.length), -1, "unknown test ID should return -1");
    console.log(`${tests.length - failures}/${tests.length} tests passed`);
    if (failures) process.exitCode = 1;
}

main().catch(error => {
    console.error(error);
    process.exitCode = 1;
});
