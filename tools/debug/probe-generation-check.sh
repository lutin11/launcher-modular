#!/bin/sh
# Checks that qml-compile-check.sh generates the same probe whatever shell runs
# it. No Docker, no network, no build tree: it costs one second.
#
#   sh tools/debug/probe-generation-check.sh
#
# Why this exists. The list of files cannot be given to qmlscene as arguments (it
# refuses anything but one file), so qml-compile-check.sh writes it into a QML
# file it generates. Generating text is the one place where the shell has a
# meaning: « echo » is not one command. Under bash it prints « \n » as two
# characters, under dash - what /bin/sh is on a GitHub Actions runner - it prints
# a real line break. On 29 December the CI therefore generated a probe whose error
# message had its regex cut in half: « probe.qml:24 Unterminated regular
# expression literal », all 11 lots interrupted, and a red CI that named no cause
# (run 52612960897). The same evening, « dash tools/debug/qml-compile-check.sh »
# reproduced it here in one line - which is why this check compares bytes rather
# than trusting that a green run on one machine means anything.
#
# The assertion is deliberately not « the probe compiles » (that is the control
# lot inside qml-compile-check.sh, in the image): here the point is that a
# generator whose output depends on the shell is a defect, whichever shell happens
# to be installed. So every shell found on the machine must produce exactly the
# bytes this shell produced.
#
# Exit codes: 0 all shells agree, 1 they disagree (the diff is printed), 2 the
# generator could not be run.
set -e

REPO=$(cd "$(dirname "$0")/../.." && pwd)
GEN=${GEN:-"$REPO/tools/debug/qml-compile-check.sh"}

if [ ! -r "$GEN" ]; then
    echo "generateur introuvable: $GEN"
    exit 2
fi

WORK=$(mktemp -d /tmp/probe-generation-check.XXXXXX)
trap 'rm -rf "$WORK"' EXIT

# PROBE_DUMP=1 makes the generator write one witness probe and exit before
# looking for Docker or a build tree.
if ! PROBE_DUMP=1 sh "$GEN" > "$WORK/reference" 2>"$WORK/error"; then
    echo "le generateur ne rend rien sous sh:"
    cat "$WORK/error"
    exit 2
fi
if [ ! -s "$WORK/reference" ]; then
    echo "le generateur a rendu un fichier vide sous sh (PROBE_DUMP ignores ses cibles?)"
    exit 2
fi

SHELLS_FOUND=0
FAILED=0
for shell in sh bash dash ash ksh zsh; do
    command -v "$shell" >/dev/null 2>&1 || continue
    SHELLS_FOUND=$((SHELLS_FOUND + 1))
    NAME=$(basename "$(command -v "$shell")")
    if ! PROBE_DUMP=1 "$shell" "$GEN" > "$WORK/out.$NAME" 2>"$WORK/err.$NAME"; then
        echo "ECHEC  $NAME: le generateur sort en erreur"
        sed 's/^/       /' "$WORK/err.$NAME"
        FAILED=$((FAILED + 1))
        continue
    fi
    if cmp -s "$WORK/reference" "$WORK/out.$NAME"; then
        echo "OK     $NAME: memes octets que sh"
    else
        FAILED=$((FAILED + 1))
        echo "ECHEC  $NAME: sa generation differe de celle de sh"
        # Only the offending lines: a whole-file diff of a 20-line probe is
        # readable, but the point is to see the cut line at a glance.
        diff "$WORK/reference" "$WORK/out.$NAME" | sed 's/^/       /'
    fi
done

echo "---"
echo "$SHELLS_FOUND shell(s) teste(s), generation de reference: $(wc -l < "$WORK/reference" | tr -d ' ') ligne(s)"

if [ "$SHELLS_FOUND" -lt 2 ]; then
    # One shell on the machine proves nothing about the CI runner: say so instead
    # of printing a green check for a test that compared nothing.
    echo "Attention: un seul shell disponible (dash n'est pas installe) - la"
    echo "comparaison n'a rien pu verifier. Installez dash, ou testez sur le"
    echo "coureur CI. Consider this check as not run."
    exit 0
fi

if [ "$FAILED" -ne 0 ]; then
    echo "$FAILED shell(s) ne produisent pas la meme generation:"
    echo "une ligne generee par echo change selon le shell - ecrire avec printf '%s\n'."
    echo "La correction est dans write_probe() de $GEN."
    exit 1
fi
echo "tous les shells trouvent la meme generation"
exit 0
