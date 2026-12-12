// Harness to test the ".pragma library" JavaScript of the app with node, on
// the host: no dependency, no QML runtime, no build tree.
//
// Such a file is not a module: it declares plain functions and constants at
// the top level. loadLibrary() reads it, drops the pragma which node cannot
// parse, and returns the names a test asks for.
//
// Used by run.mjs; see it for how to run the tests.

import { readFileSync } from "node:fs"
import path from "node:path"
import { fileURLToPath } from "node:url"

// Repository root, from tools/tests/.
const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "../..")

export function loadLibrary(file, names) {
    const source = readFileSync(path.join(ROOT, file), "utf8")
            .replace(/^\s*\.pragma library\s*$/m, "")
    return new Function(source + "\nreturn { " + names.join(", ") + " };")()
}
