#!/bin/sh
# Controle les references « fichier:ligne » que les documents du depot font au
# code. Un document qui cite `Main.qml:971` apres un deplacement de lignes
# affirme une contrevérite, et c'est le defaut le plus frequent de ce depot :
# trois passes manuelles de correction ont deja ete necessaires.
#
# Dispositif de lecture seule, deux modes :
#   sh tools/debug/doc-line-check.sh
#       verifie que toute reference designe une ligne qui existe (fichier
#       resolvable, ligne dans les limites du fichier). Sortie 1 sinon.
#   sh tools/debug/doc-line-check.sh --print
#       imprime « document -> fichier:ligne | contenu de la ligne », pour la
#       relecture humaine : seule elle peut dire si la ligne visee est la bonne.
#
# Un document cite souvent un fichier par son nom seul (`Weather.qml:46`) ou par
# un chemin partiel (`kodi/Settings.qml:80`). Le nom est resolu d'abord par
# suffixe de chemin, puis par basename : s'il designe un seul fichier du depot,
# la borne est verifiee sur celui-la ; s'il en designe plusieurs, la reference
# est marquee AMBIGUE et non verifiee, jamais devinee. Une reference AMBIGUE est
# une faiblesse du document, pas une contrevérite : elle n'est pas comptee.
#
# Citations exemptees : tools/debug/doc-line-check.ignore, qui porte la RAISON de
# chaque exemption (journal d'un chantier clos, par exemple).
#
# Limites, a lire avant de se fier au resultat :
# - Le dispositif ne juge pas le SENS. Une reference dans les limites et fausse
#   en sens passe ; c'est ce que --print sert a attraper.
# - Une reference sans nom de fichier (un « :971 » seul dans une table, le nom
#   etant porte par la ligne precedente) n'est pas detectee.
# - Les references a un repertoire, a une URL, ou a un numero d'item de liste
#   (« §2.18 », « item 19 ») ne sont pas concernees.

set -u
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
cd "$ROOT" || exit 1

MODE=""
if [ "${1:-}" = "--print" ]; then
    MODE="print"
    shift
fi

TARGETS=${*:-"docs AGENTS.md SECU.md README.md"}
SEARCH="qml plugins tests tools docs"
IGNORE="tools/debug/doc-line-check.ignore"

TMP="${TMPDIR:-/tmp}/docline.$$"
PAIRS="${TMP}.pairs"
INDEX="${TMP}.index"
OUT="${TMP}.out"
EXEMPT="${TMP}.exempt"
trap 'rm -f "$TMP" "$PAIRS" "$INDEX" "$OUT" "$EXEMPT"' EXIT

# Index basename -> chemin(s), pour resoudre les citations par nom seul.
find $SEARCH -type f 2>/dev/null \
  | while read -r p; do printf '%s\t%s\n' "$(basename "$p")" "$p"; done \
  | sort > "$INDEX"

# Exemptions : premiere colonne avant « # », comparees a « fichier:ligne[-ligne] ».
if [ -f "$IGNORE" ]; then
    sed -e 's/#.*//' -e 's/[[:space:]]*$//' -e 's/^[[:space:]]*//' "$IGNORE" \
      | grep . | sort -u > "$EXEMPT"
else
    : > "$EXEMPT"
fi

# grep -r -n -o rend « document:ligneDansLeDocument:reference ». Un chemin du
# depot ne contient jamais « : », donc la reference est le dernier segment.
grep -rnoE '[A-Za-z0-9_./-]+\.(qml|js|cpp|h|hpp|md|yml|yaml|in|json|sh|mjs|po|pot|desktop|apparmor|contenthub):[0-9]+(-[0-9]+)?' \
    $TARGETS 2>/dev/null \
  | awk -F: '{
      doc = $1
      idx = index($0, ":")
      rest = substr($0, idx + 1)
      idx2 = index(rest, ":")
      if (idx2 == 0) next
      ref = substr(rest, idx2 + 1)
      n = split(ref, p, ":")
      if (n < 2 || p[n] !~ /^[0-9]+(-[0-9]+)?$/) next
      file = ref
      sub(/:[0-9]+(-[0-9]+)?$/, "", file)
      if (file == ref) next
      m = split(p[n], r, "-")
      print doc "\t" file "\t" r[1] "\t" (m > 1 ? r[2] : r[1])
    }' | sort -u > "$PAIRS"

: > "$OUT"
total=0
bad=0
skipped=0
while IFS="	" read -r doc file first last; do
    [ -n "${file:-}" ] || continue

    cite="$file:$first"
    [ "$first" != "$last" ] && cite_both="$file:$first-$last" || cite_both=""
    if grep -qxF -e "$cite" -e "$cite_both" "$EXEMPT" 2>/dev/null; then
        skipped=$((skipped + 1))
        continue
    fi
    total=$((total + 1))

    target="$file"
    if [ ! -f "$target" ]; then
        # chemin partiel ou nom seul : resolution par suffixe, puis basename
        base=$(basename "$file")
        hits=$(awk -F'\t' -v b="$base" -v f="$file" '
            $1 == b {
                sinon = sinon "\n" $2
                if ($2 ~ "/" f "$") precis = precis "\n" $2
            }
            END {
                gsub(/^\n/, "", precis)
                gsub(/^\n/, "", sinon)
                print (precis != "" ? precis : sinon)
            }' "$INDEX" | grep . | sort -u)
        n=$(printf '%s\n' "$hits" | grep -c . || true)
        if [ "$n" -eq 1 ]; then
            target="$hits"
        elif [ "$n" -gt 1 ]; then
            printf 'AMBIGU   %-34s %s:%s  designe %s fichiers  dans %s\n' \
                "$file" "$file" "$first" "$n" "$doc" >> "$OUT"
            continue
        else
            printf 'ABSENT   %-34s cite dans %s\n' "$file" "$doc" >> "$OUT"
            bad=$((bad + 1))
            continue
        fi
    fi

    len=$(wc -l < "$target")
    if [ "$first" -gt "$len" ] || [ "$last" -gt "$len" ]; then
        printf 'HORS     %-34s %s:%s-%s  (le fichier fait %s lignes)  dans %s\n' \
            "$file" "$target" "$first" "$last" "$len" "$doc" >> "$OUT"
        bad=$((bad + 1))
        continue
    fi
    if [ "$MODE" = "print" ]; then
        printf '%s -> %s:%s-%s | %s\n' "$doc" "$target" "$first" "$last" \
            "$(sed -n "${first}p" "$target" | cut -c1-96)" >> "$OUT"
    fi
done < "$PAIRS"

sort -u "$OUT"
if [ "$MODE" = "print" ]; then
    echo "=== $(grep -c . "$OUT") reference(s) imprimee(s), $skipped exemptee(s) ==="
    exit 0
fi
echo "=== $total reference(s) testee(s) dans: $TARGETS ($skipped exemptee(s)) ==="
if [ "$bad" -gt 0 ]; then
    echo "=== $bad reference(s) hors portee ==="
    exit 1
fi
echo "toutes les references designent une ligne existante"
