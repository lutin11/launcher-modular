// Version comparison (qml/helpers/Versions.js).
//
// The change log appears when the version stored in the profile is older than
// the running one, so this decides whether a user sees the notes of a release
// at all. It used to be a method of Main.qml, where no device could reach it:
// CI only compiles QML.
//
// Two kinds of assertions below. The first ones state the rules a release
// manager needs. The last one is the one that made moving the function out of
// Main.qml safe: the previous inline body is recopied here and both are run
// over the same matrix, so the extraction is proved equal to what it replaced
// rather than reviewed by eye.

import assert from "node:assert/strict"
import { loadLibrary } from "./harnais.mjs"

const Versions = loadLibrary("qml/helpers/Versions.js",
                             ["compare", "isOlder", "splitVersion"])

// The body Main.qml carried, recopied from the file as it was before the
// extraction. Kept here on purpose: the day someone edits Versions.js, this
// test says whether the change log's decision moved too.
function compareAvant(v1, v2) {
    const a = v1.split(".").map(Number)
    const b = v2.split(".").map(Number)
    const maxLength = Math.max(a.length, b.length)
    for (let i = 0; i < maxLength; i++) {
        const num1 = a[i] || 0
        const num2 = b[i] || 0
        if (num1 < num2) return -1
        if (num1 > num2) return 1
    }
    return 0
}

const PAIRS = [
    ["2.5.0", "2.5.0"], ["2.5.0", "2.4.9"], ["2.4.9", "2.5.0"],
    ["2.5", "2.5.0"], ["2.5.0", "2.5"], ["1.0.0", "2.5.0"],
    ["2.5.0", ""], ["", "2.5.0"], ["2.5.0-1", "2.5.0"], ["2.5.0", "2.5.0-1"],
    ["2.10.0", "2.9.0"], ["2.9.0", "2.10.0"], ["02.05.00", "2.5.0"],
    ["2.x.1", "2.0.1"], ["2.5.0", "2.5.0.1"], ["2.5.0.1", "2.5.0"],
    ["3", "2.9.9"], ["2.5.0 ", "2.5.0"], ["", ""], ["0.0.0", ""]
]

export default {
    "the same version compares equal": () => {
        assert.equal(Versions.compare("2.5.0", "2.5.0"), 0)
    },

    "an older minor or patch is older": () => {
        assert.equal(Versions.compare("2.4.9", "2.5.0"), -1)
        assert.equal(Versions.compare("2.5.0", "2.4.9"), 1)
        assert.equal(Versions.compare("1.9.9", "2.0.0"), -1)
    },

    "parts count as numbers, not as text": () => {
        // Lexical order would say "2.10.0" < "2.9.0", and the change log of
        // 2.10.0 would then never show on a device coming from 2.9.0.
        assert.equal(Versions.compare("2.10.0", "2.9.0"), 1)
        assert.equal(Versions.compare("2.9.0", "2.10.0"), -1)
    },

    "a missing part counts as zero": () => {
        assert.equal(Versions.compare("2.5", "2.5.0"), 0)
        assert.equal(Versions.compare("2.5.1", "2.5"), 1)
    },

    "an empty stored version is older than any release": () => {
        // The first-run path: the profile has no version yet, and the notes of
        // the release the user is installing must show.
        assert.equal(Versions.compare("", "2.5.0"), -1)
        assert.equal(Versions.isOlder("", "2.5.0"), true)
    },

    "a revision suffix carries no ordering": () => {
        // A Click version can hold "2.5.0-1". The suffix is not a number, so it
        // counts as 0 and both spellings are the same release: showing the log
        // again for a rebuild would be the bug here.
        assert.equal(Versions.compare("2.5.0-1", "2.5.0"), 0)
        assert.equal(Versions.compare("2.5.0", "2.5.0-1"), 0)
    },

    "a non-numeric part counts as zero": () => {
        assert.equal(Versions.compare("2.x.1", "2.0.1"), 0)
        assert.equal(Versions.compare("2.x.1", "2.1.0"), -1)
    },

    "leading zeros do not change anything": () => {
        assert.equal(Versions.compare("02.05.00", "2.5.0"), 0)
    },

    "a version with one more part is newer": () => {
        assert.equal(Versions.compare("2.5.0.1", "2.5.0"), 1)
        assert.equal(Versions.compare("2.5.0", "2.5.0.1"), -1)
    },

    "a missing version is the oldest": () => {
        // The profile can hold nothing at all: an undefined must not throw on
        // split, and must let the change log show.
        assert.equal(Versions.compare(undefined, "2.5.0"), -1)
        assert.equal(Versions.compare(undefined, undefined), 0)
        assert.equal(Versions.compare(null, "2.5.0"), -1)
    },

    "isOlder is the question the application asks": () => {
        assert.equal(Versions.isOlder("2.4.9", "2.5.0"), true)
        assert.equal(Versions.isOlder("2.5.0", "2.5.0"), false)
        assert.equal(Versions.isOlder("2.5.1", "2.5.0"), false)
    },

    "splitVersion returns numbers": () => {
        assert.deepEqual(Versions.splitVersion("2.5.0"), [2, 5, 0])
        assert.deepEqual(Versions.splitVersion(undefined), [])
    },

    // La preuve de l'extraction: mement corps, memes reponses.

    "the extracted helper answers exactly what Main.qml answered": () => {
        for (const [first, second] of PAIRS) {
            assert.equal(Versions.compare(first, second), compareAvant(first, second),
                         `divergence sur ${JSON.stringify([first, second])}`)
        }
    },

    "that matrix really covers the three answers": () => {
        // Sans ce test, la comparaison ci-dessus pourrait passer sans jamais
        // rencontrer un des trois cas: un comparateur qui ne peut echouer ne
        // prouve rien (c'est ce qu'a donne la premiere version de celui du
        // cache, voyant avancement-refacto-qualite.md).
        const seen = new Set(PAIRS.map(([a, b]) => compareAvant(a, b)))
        assert.equal(seen.has(-1), true, "aucun cas plus ancien dans la matrice")
        assert.equal(seen.has(0), true, "aucun cas egal dans la matrice")
        assert.equal(seen.has(1), true, "aucun cas plus recent dans la matrice")
    },

    "the old body itself rejects the shapes the helper accepts": () => {
        // Consignee, pas recherchee: compareAvant appelle .split() sur son
        // argument, donc un profil sans version du tout levait. Le helper
        // rend -1, ce qui laisse apparaitre le change log. C'est la seule
        // difference de comportement entre les deux corps, et elle est
        // volontaire.
        assert.throws(() => compareAvant(undefined, "2.5.0"))
        assert.equal(Versions.compare(undefined, "2.5.0"), -1)
    }
}
