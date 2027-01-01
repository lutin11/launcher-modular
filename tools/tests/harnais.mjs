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
    const library = new Function(source + "\nreturn { " + names.join(", ") + " };")()
    // A name the file does not declare comes back undefined, and the test then
    // fails far away with "x is not a function". Say here what is missing: a
    // constant or a function added to the app's helper has to be added to the
    // test's list of names too, and that is easy to forget. Names may be
    // values (CachePolicy.MAX_STORED_BODY_BYTES), so only undefined is wrong.
    for (const name of names) {
        if (library[name] === undefined)
            throw new Error(name + " is not declared by " + file
                            + " (declare it there, and list it in the names of"
                            + " loadLibrary here)")
    }
    return library
}
