.pragma library

// Compares two dotted versions, and says which one is older.
//
// One decision depends on it: `Main.qml` shows the change log when the version
// stored in the profile is older than the running one. Wrong by one here and
// either the log never appears, or it appears on every start.
//
// It lives here rather than inside `Main.qml` for the same reason as the other
// helpers of this directory: CI only compiles QML, so a comparison changed in
// place is caught on a phone or not at all. `Main.qml` keeps its
// `compareVersions()` method - custom pages under ~/.launchermodular/pages/ may
// call it through the `launchermodular` id - and that method now only forwards.
//
// The rules below are the behaviour `Main.qml` had since the function appeared;
// they are written out, not invented. Changing one is a decision about the
// change log, so it goes through tools/tests/versions.test.mjs first.

// Numbers of a version, in order. A part that is not a number comes back as
// NaN and is read as 0 by compare() below (`NaN || 0`), which is the rule the
// previous inline function relied on.
function splitVersion(version) {
    if (version === undefined || version === null)
        return []
    return String(version).split(".").map(Number)
}

// Compares `first` with `second` component by component: -1 when `first` is
// older, 1 when newer, 0 when they carry the same numbers.
//
// A missing component counts as 0, so "2.5" equals "2.5.0": releases are
// written three-part in manifest.json.in, but a version stored by an older
// version of the application may not be.
//
// A component that is not a number counts as 0 too. That is what makes
// "2.5.0-1" (a Click version with a revision suffix, which the store can hold)
// equal "2.5.0" rather than crash or sort on noise: the suffix carries no
// ordering meaning here. It is also what makes an empty stored version count as
// "0", which is what shows the change log on a first run.
function compare(first, second) {
    var left = splitVersion(first)
    var right = splitVersion(second)

    var maxLength = Math.max(left.length, right.length)

    for (var i = 0; i < maxLength; i++) {
        var leftNumber = left[i] || 0
        var rightNumber = right[i] || 0

        if (leftNumber < rightNumber)
            return -1
        if (leftNumber > rightNumber)
            return 1
    }
    return 0
}

// `first` is strictly older than `second`. Named because the one call site in
// the application asks that question, and `compare(...) < 0` reads like an
// accident of the return convention.
function isOlder(first, second) {
    return compare(first, second) < 0
}
