#!/bin/sh
# Refuse a Connections handler written in the Qt 5.15 inline form.
#
# `Connections { function onX() { ... } }` is not a handler on Qt 5.12: it
# parses as a plain function of the component root, connects to nothing, and
# reports nothing. Measured on 27 December 2026 in the two images of the
# toolchain - a probe that emits one signal on a QtObject with two
# Connections, one written each way:
#
#   Qt 5.12.8  (ubuntu-sdk-20.04)        inline NEVER fires,  classic fires
#   Qt 5.15.13 (ubuntu-touch-24.04-1.x)  inline fires,        classic fires,
#                                                             + a deprecation
#                                                             warning
#
# The 20.04 target stays maintained (decision D8, docs/work/refacto-qualite/
# design-refacto-qualite.md §13), so the classic form `onX: { ... }` is the one
# to write: it connects on both versions, and the warning it earns on 24.04 is
# the accepted price. Qt 6 removes it, which docs/QT6.md records as a blocker.
#
# Unlike the compile probe this needs neither a build tree nor Docker: it reads
# the working tree, so it belongs at the front of a review, not at its end.
#
# A function named "on" + a capital counts as a handler wherever it is written.
# Outside a Connections it would be a helper nobody can tell apart from a
# handler, and reading one reported line costs less than a silent no-op on one
# target. Lines starting with // or * are skipped; a handler hidden inside a
# /* */ block is not (this repository comments with //).
#
#   sh tools/debug/connections-syntax-check.sh            # the whole qml/ tree
#   sh tools/debug/connections-syntax-check.sh <path>     # one file or folder
#
# The optional path exists to test the guard itself: point it at a directory
# holding one offending file and it has to report exit 1. A check that can only
# answer 0 is not a check - so a missing path is an error here, not a silence.
#
# Exit codes: 0 nothing to report, 1 at least one inline handler,
#             2 the path to check does not exist.
set -e

REPO=$(cd "$(dirname "$0")/../.." && pwd)
TARGET=${1:-$REPO/qml}

if [ ! -e "$TARGET" ]; then
    echo "chemin a verifier introuvable: $TARGET"
    exit 2
fi

BAD=$(grep -rnE '^[[:space:]]*function[[:space:]]+on[A-Z]' "$TARGET" --include='*.qml' \
        | grep -vE ':[0-9]+:[[:space:]]*(//|\*)' || true)

if [ -n "$BAD" ]; then
    echo "handlers écrits en forme inline: ils ne se connectent PAS sous Qt 5.12 (ubuntu-sdk-20.04)"
    printf '%s\n' "$BAD"
    echo ""
    echo "écrivez « onSignale: { ... } »: cette forme se connecte sur les deux cibles."
    exit 1
fi

echo "0 handler en forme inline"
