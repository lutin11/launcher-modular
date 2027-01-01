#!/bin/sh
# Est-ce que le filtre de jours des sections « appels » et « messages » de la
# page Aujourd'hui ne rend bien QUE le jour choisi ?
#
# Pourquoi cette sonde existe. Le mainteneur a demande le 30 decembre 2026 que
# l'agenda, les appels et les messages de la page soient « uniquement ceux du
# jour choisi ». Les deux sections lisent le journal du telephone par
# Lomiri.History, avec les bornes que calcule TodayRules.historyDayRange. Ce que
# la lecture du code ne dit pas, et qu'aucun autre outil de tools/ ne voit :
#
#   - ce que valent vraiment les chaines d'horodatage du journal : le daemon
#     compare des chaines en heure locale, pas en UTC (mesure du 30 decembre
#     2026 dans les deux containers de demo) ;
#   - que la borne basse est incluse et la minuit du lendemain exclue : un appel
#     a 23:59 est du jour, un message a 00:03 est du lendemain ;
#   - que HistoryIntersectionFilter avec ces deux bornes rend exactement ce que
#     SQL rend pour les memes bornes (propriete filtree, flags de comparaison) ;
#   - qu'un modele deja lu SE RELIT quand la page deplace le jour : la page change
#     les bornes, elle ne recree pas le modele ;
#   - que HistoryFilter {} (le filtre vide des widgets d'accueil) ne rend RIEN
#     sur un modele d'evenements — c'est ce qui oblige les widgets a garder leur
#     modele de conversations quand la page ne reclame pas de jour.
#
# Le module Lomiri.History ne lit pas le fichier SQLite lui-meme : il parle au
# daemon d'historique (mesure du 30 decembre 2026 : une base posee dans un HOME
# different ne rend rien, le daemon repond pour la sienne). La sonde tourne donc
# dans un container ou ce daemon vit, avec le journal deja seedee — les memes
# containers de demo que le reste du kit. Les jours verifier et leurs attendus
# viennent du journal reel, compte par SQL dans le meme container : la sonde
# n'invente aucun attendu, elle compare le modele a SQL, jour par jour.
#
#   sh tools/debug/history-day-check.sh
#   HISTORY_DAY_CONTAINER=lm-demo-2004 sh tools/debug/history-day-check.sh
#   HISTORY_DAY_DB=/root/.local/share/history-service/history.sqlite \
#       sh tools/debug/history-day-check.sh
#
# Une copie mutee de la sonde se designe avec HISTORY_DAY_PROBE, pour montrer que
# la sonde sait refuser (les deux mutants mesures sont decrits plus bas).
#
# Sortie : 0 si chaque jour rendu par le modele compte ce que SQL y compte, sans
# ligne d'erreur, et si les trois controles passent — filtre vide (rien sur un
# modele d'evenements), filtre qui filtre vraiment, et rattachement de chaque
# evenement a une conversation (c'est la que les widgets prennent le nom du
# contact : un evenement orphelin s'afficherait sans nom) ; 1 sinon, y compris
# quand le journal est absent ou vide — une sonde qui n'a rien a comparer ne
# prouve rien.
#
# Montree capable d'echouer le 30 decembre 2026, avec deux copies de la sonde
# (HISTORY_DAY_PROBE) et le journal de demo de lm-demo (10 lignes, une conversation
# active sur deux jours) :
#   - borne haute retiree (le MatchLess enleve) : refuse, 2 echecs — le 18 rend
#     « messages n=5 attendu=0 » et « appels n=5 attendu=1 », le lendemain entier
#     est revenu dans la journee ;
#   - filtre pose sur les CONVERSATIONS (HistoryThreadModel, lastEventTimestamp)
#     au lieu des evenements : refuse, 2 echecs — et le detail est une mesure en
#     soi : ce modele-la a rendu 5 lignes estampillees du 19 pour le 18, comme si
#     le filtre d'intersection n'avait jamais ete applique. Un jour ne se filtre
#     que sur les evenements ; c'est ce que font les widgets, qui gardent le
#     modele de conversations pour les noms.
# Les deux cibles tournees le 30 decembre 2026 : lm-demo (24.04) et
# lm-demo-2004 (20.04), 15 controles PASS chacune, quatre jours compares a SQL —
# dont la frontiere de minuit (un message du 29 a 00:03 n'est pas du 28).
#
# Le troisieme controle (rattachement) a ete montre capable d'echouer le meme
# jour, avec une copie ou la jointure est cherchee du cote des conversations
# D'APPELS alors que les evenements compares sont des SMS : refuse, « les
# evenements=5 conversations=3 orphelins=5 » — exactement ce qui, dans
# l'application, laisserait une ligne du jour sans nom de contact.

set -u

REPO=$(cd "$(dirname "$0")/../.." && pwd)
CONTAINER=${HISTORY_DAY_CONTAINER:-lm-demo}
DB=${HISTORY_DAY_DB:-/root/.local/share/history-service/history.sqlite}
RULES="$REPO/qml/pages/today/TodayRules.js"
MAIN=${HISTORY_DAY_PROBE:-"$REPO/tools/debug/historydayprobe/main.qml"}
DISTANT=/tmp/history-day-probe

if [ ! -f "$RULES" ]; then
    echo "regles absentes: $RULES"
    exit 1
fi
if [ ! -f "$MAIN" ]; then
    echo "sonde absente: $MAIN"
    exit 1
fi
if [ "$(docker inspect -f '{{.State.Running}}' "$CONTAINER" 2>/dev/null)" != "true" ]; then
    echo "container $CONTAINER non lance: la sonde a besoin du daemon d'historique"
    exit 1
fi

WORK=$(mktemp -d /tmp/history-day.XXXXXX)
trap 'rm -rf "$WORK"' EXIT

# Le journal est-il la, et peuple ? Sans lignes, la comparaison serait vide de
# sens : les attendus viendraient du vide, pas du filtre.
total=$(docker exec "$CONTAINER" sqlite3 "$DB" \
        "select (select count(*) from text_events) + (select count(*) from voice_events);" \
        2>/dev/null)
case "$total" in
    ''|*[!0-9]*)
        echo "journal illisible dans $CONTAINER: $DB"
        echo "seedez le container de demo (seed-history.py) ou pointez HISTORY_DAY_DB"
        exit 1 ;;
esac
if [ "$total" -eq 0 ]; then
    echo "journal vide dans $CONTAINER ($DB): la sonde n'aurait rien a comparer"
    exit 1
fi

# Les jours candidats sont relatifs a l'horloge DU CONTAINER : c'est elle que la
# page lit quand elle calcule « aujourd'hui ». Borne basse inclusive, minuit du
# lendemain exclusive, dans la forme que l'application ecrit.
TODAY=$(docker exec "$CONTAINER" date '+%Y-%m-%d')
: > "$WORK/attendus.sql"
offset=-13
while [ "$offset" -le 2 ]; do
    jour=$(date -d "$TODAY $offset day" '+%Y-%m-%d')
    lendemain=$(date -d "$jour +1 day" '+%Y-%m-%d')
    if [ "$offset" -gt -13 ]; then
        printf 'union all\n' >> "$WORK/attendus.sql"
    fi
    printf "select '%d|%s|%s' || '|' || (select count(*) from text_events where timestamp >= '%s 00:00:00' and timestamp < '%s 00:00:00') || '|' || (select count(*) from voice_events where timestamp >= '%s 00:00:00' and timestamp < '%s 00:00:00')\n" \
        "$offset" "$jour" "$lendemain" "$jour" "$lendemain" "$jour" "$lendemain" \
        >> "$WORK/attendus.sql"
    offset=$((offset + 1))
done

docker exec -i "$CONTAINER" sqlite3 "$DB" < "$WORK/attendus.sql" > "$WORK/attendus.txt" 2>"$WORK/attendus.err"
if [ -s "$WORK/attendus.err" ] || [ ! -s "$WORK/attendus.txt" ]; then
    echo "SQL refuse de compter les jours:"
    cat "$WORK/attendus.err"
    exit 1
fi

# On ne garde que ce qui prouve quelque chose : les jours ou le journal a des
# lignes, plus « aujourd'hui » et « demain » (une journee vide doit se lire
# vide, sinon la page afficherait la veille en pretendant montrer aujourd'hui).
nb_cas=0
: > "$WORK/cases.js"
printf 'function cas() {\n    return [\n' >> "$WORK/cases.js"
premier=1
while IFS='|' read -r offset jour lendemain messages appels; do
    lignes=$((messages + appels))
    if [ "$lignes" -eq 0 ] && [ "$offset" != "0" ] && [ "$offset" != "1" ]; then
        continue
    fi
    if [ "$nb_cas" -ge 8 ]; then
        continue
    fi
    if [ "$premier" -eq 0 ]; then
        printf ',\n' >> "$WORK/cases.js"
    fi
    premier=0
    nb_cas=$((nb_cas + 1))
    # Le mois est passe a zero base : `new Date(a, m, j)` attend 0 pour janvier
    # (mesure du 30 decembre 2026 : avec 12, la sonde comparait janvier 2027).
    printf '        { jour: "%s", lendemain: "%s", decalage: %d, messages: %d, appels: %d, total: %d,\n          maintenant: [%s, %s, %s, 12, 0, 0] }' \
        "$jour" "$lendemain" "$offset" "$messages" "$appels" "$total" \
        "$(echo "$TODAY" | cut -d- -f1)" "$((10#$(echo "$TODAY" | cut -d- -f2) - 1))" \
        "$((10#$(echo "$TODAY" | cut -d- -f3)))" >> "$WORK/cases.js"
done < "$WORK/attendus.txt"
printf '\n    ]\n}\n' >> "$WORK/cases.js"

if [ "$nb_cas" -eq 0 ]; then
    echo "aucun jour a verifier dans les 16 derniers jours: la sonde ne prouverait rien"
    exit 1
fi

docker exec "$CONTAINER" rm -rf "$DISTANT"
docker exec "$CONTAINER" mkdir -p "$DISTANT"
docker cp "$MAIN" "$CONTAINER:$DISTANT/main.qml"
docker cp "$RULES" "$CONTAINER:$DISTANT/TodayRules.js"
docker cp "$WORK/cases.js" "$CONTAINER:$DISTANT/cases.js"

# La sortie complete est gardee telle quelle, puis filtree : une erreur QML
# s'imprime avec le nom du fichier en préfixe et doit rester lisible (mesure du
# 30 decembre sur les autres sondes).
MOTIF_RAPPORT='CHECK |SUMMARY '
MOTIF_SOUCI='Error|error|warning|Segmentation|Abort'
MOTIF_ATTENDU='Implicitly defined onFoo properties'
timeout 150 docker exec -e QT_QUICK_BACKEND=software -e QT_QPA_PLATFORM=offscreen \
    "$CONTAINER" timeout 90 qmlscene "$DISTANT/main.qml" > "$WORK/sonde.raw" 2>&1
code=$?
sed -e 's/^qml: //' "$WORK/sonde.raw" > "$WORK/sonde.lines"

echo "### $CONTAINER  journal: $DB ($total lignes)  jours verifies: $nb_cas"
grep -E "$MOTIF_RAPPORT" "$WORK/sonde.lines" || true

# Tout ce qui ressemble a une erreur QML est un echec, sauf l'avertissement
# voulu des handlers inline en Qt 5.12 (connections-syntax-check.sh).
soucis=$(grep -E "$MOTIF_SOUCI" "$WORK/sonde.lines" | grep -v "$MOTIF_ATTENDU" || true)
if [ -n "$soucis" ]; then
    echo "--- ECHEC: la sortie contient des lignes d'erreur"
    echo "$soucis"
    exit 1
fi

if [ "$code" -ne 0 ]; then
    echo "--- ECHEC: qmlscene a rendu $code"
    cat "$WORK/sonde.raw"
    exit 1
fi

EXPECTED=$((nb_cas * 3 + 3))
if ! grep -q "^SUMMARY checks=$EXPECTED failures=0$" "$WORK/sonde.lines"; then
    echo "--- ECHEC: la sonde n'a pas rendu checks=$EXPECTED failures=0"
    exit 1
fi
if grep -q "^CHECK .* FAIL" "$WORK/sonde.lines"; then
    echo "--- ECHEC: au moins un controle en echec"
    exit 1
fi

echo "--- rapport conforme: $EXPECTED controles PASS ($nb_cas jours compares a SQL, trois controles)"
