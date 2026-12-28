// Runs every *.test.mjs of this directory, one line per test.
//
//   node tools/tests/run.mjs            # all the tests
//   node tools/tests/run.mjs caldav     # the files whose name holds "caldav"
//
// The CI layout has a job for them (`verify`), never run on GitHub Actions;
// only compilation has run so far (see AGENTS.md). These tests cover the pure
// JavaScript the app loads at runtime (helpers and page libraries); the C++
// harness lives in tests/run.sh and the QML probes in tools/debug/.

import { readdirSync } from "node:fs"
import path from "node:path"
import { fileURLToPath, pathToFileURL } from "node:url"

const directory = path.dirname(fileURLToPath(import.meta.url))
const filter = process.argv[2]

let ran = 0
let failures = 0

for (const file of readdirSync(directory).filter(name => name.endsWith(".test.mjs")).sort()) {
    if (filter && !file.includes(filter))
        continue
    const tests = (await import(pathToFileURL(path.join(directory, file)).href)).default
    console.log("\n" + file)
    for (const [name, check] of Object.entries(tests)) {
        try {
            check()
            console.log("  ok    " + name)
        } catch (error) {
            failures++
            console.log("  FAIL  " + name)
            console.log("        " + String(error.message).replace(/\n/g, "\n        "))
        }
        ran++
    }
}

console.log("\n" + (ran - failures) + "/" + ran + " tests passent")
process.exit(failures > 0 ? 1 : 0)
