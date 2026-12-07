const assert = require("node:assert/strict");
const { readFileSync } = require("node:fs");
const path = require("node:path");

const cases = [
    ["empty array", "[]"],
    ["integer array", "[-10, 20]"],
    ["empty map", "[]"],
    ["map with nested frame slice", '["walkLeft": [4, 5, 6, 7]]'],
    ["escaped string", String.raw`["line\n\"quote\"\\\x00"]`],
    ["largest unsigned integer", "18446744073709551615"],
    ["Boolean", "true"],
    ["resource pointer", /^\["asset": 0x[0-9a-f]+\]$/i],
];

const build = path.join(__dirname, "build");
const targets = [
    ["native BetterC", "native.out"],
    ["WebAssembly", "wasm.out"],
];

for (const [target, filename] of targets) {
    const lines = readFileSync(path.join(build, filename), "utf8").split(/\r?\n/);
    assert.equal(lines.pop(), "", `${target} output must end with a newline`);
    assert.equal(lines.length, cases.length, `${target} output line count`);

    for (const [i, [name, expected]] of cases.entries()) {
        const context = `${target}: ${name}`;
        if (expected instanceof RegExp) {
            assert.match(lines[i], expected, context);
        } else {
            assert.equal(lines[i], expected, context);
        }
    }

    console.log(`PASS: ${target} (${cases.length}/${cases.length} output checks)`);
}
