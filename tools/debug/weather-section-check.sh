#!/bin/sh
# Est-ce que qml/pages/today/WeatherSection.qml dessine le jour, la semaine et le
# repli vertical sur ce que le service a vraiment repondu ?
#
# Pourquoi cette sonde existe (lot meteo du 30 decembre de
# docs/work/page-aujourdhui). La section est le seul endroit ou une journee
# devient des colonnes : elle lit les deux modeles meteo, demande a
# WeatherRules les tranches et la semaine, et decide a l'ecran du tableau ou de
# la liste. Les regles sont sous tools/tests/run.mjs, mais la section ne l'est
# pas, et qml-compile-check.sh charge un fichier sans jamais evaluer une
# liaison. Ce qui n'est juge ici que par un appareil sans cette sonde :
#
#   - qu'un reglage change le dessin a lui seul : les colonnes sont une
#     **liaison** sur todayWeatherSlices et les deux heures. Une simple
#     assignation dans reload() se verrait identique... jusqu'a ce qu'aucune
#     reponse n'arrive jamais ;
#   - que le jour deplace par les fleches de la page relit LA MEME reponse
#     (aucune requete de plus) et rend l'autre jour ;
#   - que la largeur mesuree decide du glissement, pas une taille d'ecran : une
#     colonne ne descend jamais sous le plancher lisible, et c'est la journee
#     qui deborde alors (demande du 30 decembre, qui remplace la liste verticale
#     du 29 decembre — le plancher rendait cette porte irreversible) ;
#   - que la fleche de vent tourne selon le code du service et ne se dessine pas
#     sans releve ;
#   - qu'une colonne porte la temperature moyenne, le vent **le plus fort avec
#     son orientation**, l'humidite moyenne ; que la colonne traversée est mise
#     a part et que les passees restent visibles ;
#   - que la vue ne s'attache a la source partagee que quand la page est a
#     l'ecran, et rend la cle quand elle n'y est plus.
#
# Les modeles sont de vrais XmlListModel qui lisent des fixtures ecrites par ce
# script a la forme du service (horodatages ISO UTC sans « Z », roles identiques
# a ceux de qml/helpers/WeatherSource.qml). La journee horaire est le jour local
# traverse : c'est ce qui rend mesurables la colonne courante et l'attenuation.
# Les deux images tournent en UTC (mesure) ; la premiere verification le dit,
# une sonde qui lirait un fuseau de travers sans le dire vaut moins qu'un echec.
#
#   sh tools/debug/weather-section-check.sh
#   WEATHER_SECTION_IMAGE=clickable/amd64-20.04-amd64 sh tools/debug/weather-section-check.sh
#   WEATHER_SECTION_BUILD=/chemin/vers/un/copie/mutee sh tools/debug/weather-section-check.sh
#
# Un arbre de build est necessaire, du meme framework que l'image :
#   CLICKABLE_FRAMEWORK=ubuntu-touch-24.04-1.x clickable build --arch amd64
#
# Sept cibles dans chaque image :
#   arbre            — la section telle que le build la livre, tout doit PASS ;
#   sans-reglage     — le nombre de tranches lu a une constante : la sonde DOIT
#                      refuser que le reglage suive ;
#   sans-jour        — l'ecoute de dayOffset retiree : elle DOIT refuser que le
#                      jour deplace change les colonnes ;
#   sans-abonnement  — l'appel a attach() retire : elle DOIT refuser que la vue
#                      affichee reclame la cle meteo ;
#   sans-plancher    — la largeur minimale de colonne retiree : elle DOIT refuser
#                      que la journee soit serree au lieu de deborder (le
#                      scroll horizontal demande sur l'appareil le 30 decembre) ;
#   sans-surbrillance-jour   — la regle qui eteint la colonne un jour autre que
#                              celui de l'horloge retiree : la sonde DOIT refuser
#                              qu'une colonne reste surlignee ce jour-la ;
#   sans-surbrillance-semaine — la regle qui eteint la rangee de la semaine
#                              retiree : la sonde DOIT refuser que la premiere
#                              rangee reste surlignee un autre jour.
#
# Sortie : 0 si la cible reelle rend checks=41 failures=0 sans ligne d'erreur et
# si les six mutants sont refuses ; 1 sinon.

set -u

REPO=$(cd "$(dirname "$0")/../.." && pwd)
IMAGE=${WEATHER_SECTION_IMAGE:-clickable/amd64-ut24.04-1.x-amd64}
BUILD=${WEATHER_SECTION_BUILD:-"$REPO/build/x86_64-linux-gnu/app/install"}
MAIN="$REPO/tools/debug/weathersectionprobe/main.qml"
SECTION="$BUILD/qml/pages/today/WeatherSection.qml"

if [ ! -f "$SECTION" ]; then
    echo "pas de section livree: $SECTION"
    echo "lancez d'abord: CLICKABLE_FRAMEWORK=ubuntu-touch-24.04-1.x clickable build --arch amd64"
    exit 1
fi
if [ ! -f "$MAIN" ]; then
    echo "sonde absente: $MAIN"
    exit 1
fi

WORK=$(mktemp -d /tmp/weather-section.XXXXXX)
# KEEP=1 garde le dossier (fixtures, quatre cibles, sortie brute de chaque
# conteneur) et l'imprime a la fin : c'est ce qui permet de relancer une cible a
# la main sans tout regenerator.
if [ -n "${KEEP:-}" ]; then
    echo "### dossier garde: $WORK"
else
    trap 'rm -rf "$WORK"' EXIT
fi

# ---------------------------------------------------------------------------
# Les fixtures. La premiere journee locale est repondue a l'heure (24 releves),
# les quatre suivantes a trois heures : la forme reelle des deux bouts de la
# reponse. Les valeurs sont choisies pour que la moyenne, l'extreme et le plus
# fort se verifient a la main : temperature 10 + heure, humidite 50 + (heure %
# 10), vent 1 + heure, orientation qui tourne sur les huit codes du service.
# Le vent croissant est ce qui prouve qu'une colonne rend la lecture la plus
# forte et non la derniere vue.
# ---------------------------------------------------------------------------
generer_fixtures() {
    cible=$1
    base=$(date -u -d today +%Y-%m-%d)
    lendemain=$(date -u -d "$base + 1 day" +%Y-%m-%d)
    {
        echo '<?xml version="1.0" encoding="UTF-8"?>'
        echo '<current>'
        echo '  <city name="Paris"/><temperature value="12.5" min="12.5" max="12.5" unit="celsius"/>'
        echo '  <weather number="802" value="scattered clouds" icon="03d"/>'
        echo '  <wind><speed value="4.2" name="Gentle breeze"/><direction value="210" code="SSW" name="South-southwest"/></wind>'
        echo '  <humidity value="64" unit="%"/><pressure value="1018" unit="hPa"/>'
        echo '</current>'
    } > "$WORK/$cible/fixtures/current.xml"

    {
        echo '<?xml version="1.0" encoding="UTF-8"?>'
        echo '<weatherdata>'
        echo '  <location><name>Paris</name><country>FR</country><timezone>0</timezone></location>'
        echo '  <forecast>'
        heure=0
        while [ "$heure" -lt 24 ]; do
            code=$(code_vent "$heure")
            var=$(var_dessin "$heure")
            if [ "$heure" -eq 23 ]; then fin="$lendemain"; else fin="$base"; fi
            printf '    <time from="%sT%02d:00:00" to="%sT%02d:00:00">\n' \
                   "$base" "$heure" "$fin" "$((heure + 1))"
            printf '      <symbol number="802" name="heure %02d" var="%s"/>\n' "$heure" "$var"
            printf '      <windSpeed mps="%d.0" name="Gentle breeze"/>\n' "$((heure + 1))"
            printf '      <windDirection deg="%d" code="%s"/>\n' \
                   "$(((heure * 45) % 360))" "$code"
            printf '      <temperature value="%d" min="%d" max="%d" unit="celsius"/>\n' \
                   "$((10 + heure))" "$((10 + heure))" "$((10 + heure))"
            printf '      <humidity value="%d" unit="%%"/>\n' "$((50 + heure % 10))"
            echo '      <pressure value="1018" unit="hPa"/>'
            echo '    </time>'
            heure=$((heure + 1))
        done
        jour=1
        while [ "$jour" -lt 5 ]; do
            nom=$(date -u -d "$base + $jour day" +%Y-%m-%d)
            surlendemain=$(date -u -d "$base + $((jour + 1)) day" +%Y-%m-%d)
            tranche=0
            while [ "$tranche" -lt 8 ]; do
                heure=$((tranche * 3))
                code=$(code_vent "$((jour + tranche))")
                var=$(var_dessin "$heure")
                printf '    <time from="%sT%02d:00:00" to="%sT%02d:00:00">\n' \
                       "$nom" "$heure" "$surlendemain" "$((heure + 3))"
                printf '      <symbol number="802" name="jour %d heure %02d" var="%s"/>\n' \
                       "$jour" "$heure" "$var"
                printf '      <windSpeed mps="%d.0" name="Gentle breeze"/>\n' "$((tranche + 1))"
                printf '      <windDirection deg="%d" code="%s"/>\n' \
                       "$(((tranche * 45) % 360))" "$code"
                printf '      <temperature value="%d" min="%d" max="%d" unit="celsius"/>\n' \
                       "$((20 + tranche))" "$((20 + tranche))" "$((20 + tranche))"
                printf '      <humidity value="%d" unit="%%"/>\n' "$((60 + tranche))"
                echo '      <pressure value="1018" unit="hPa"/>'
                echo '    </time>'
                tranche=$((tranche + 1))
            done
            jour=$((jour + 1))
        done
        echo '  </forecast>'
        echo '  <lastupdate>2030-01-01T00:00:00</lastupdate>'
        echo '</weatherdata>'
    } > "$WORK/$cible/fixtures/forecast.xml"
}

# Les huit codes d'orientation du service, dans son ordre.
code_vent() {
    case $(($1 % 8)) in
        0) echo N ;; 1) echo NE ;; 2) echo E ;; 3) echo SE ;;
        4) echo S ;; 5) echo SW ;; 6) echo W ;; *) echo NW ;;
    esac
}

# Le fichier de dessin correspondant a l'heure : la nuit hors 06:00-19:00.
var_dessin() {
    if [ "$1" -lt 6 ] || [ "$1" -ge 20 ]; then
        echo 01n
    else
        echo 01d
    fi
}

# Un Button de Lomiri ecrase le processus ici, et non dans l'application : sa
# forme de dessin (UCLomiriShape::updatePaintNode) demande un contexte GL, que
# -platform offscreen ne donne pas, et l'image n'a aucun pilote GL logiciel,
# donc Xvfb n'y change rien. Mesure du 30 decembre, trace complete sous gdb, sur
# un Button meme visible: false. Le bouton n'est pas ce que cette sonde juge: il
# n'existe que pour ouvrir les reglages quand aucune cle n'est posee, et sa vue
# ne change rien aux colonnes. Il est donc remplace par un Item, et le script le
# verifie: un Button revenu ailleurs dans le fichier se voit au lieu de se payer
# un « aucune sortie ».
neutraliser_bouton() {
    cible=$1
    source="$WORK/$cible/pages/today/WeatherSection.qml"
    if ! grep -q 'Button {' "$source"; then
        echo "le bouton attendu est introuvable dans la section: le fichier a change"
        exit 1
    fi
    sed -e 's/^\( *\)Button {/\1Item {/' \
        -e '/text: i18n.tr("Open the weather settings")/d' \
        -e '/onClicked: pageStack.push/d' "$source" > "$WORK/$cible/sansbouton.qml"
    mv "$WORK/$cible/sansbouton.qml" "$source"
    if grep -q 'Button {' "$source"; then
        echo "un Button est reste dans la copie de $cible: le conteneur ecrasera"
        exit 1
    fi
}

for cible in arbre sans-reglage sans-jour sans-abonnement sans-plancher sans-surbrillance-jour sans-surbrillance-semaine; do
    mkdir -p "$WORK/$cible/pages/today" "$WORK/$cible/helpers" \
             "$WORK/$cible/widgets/weather/assets" "$WORK/$cible/fixtures"
    cp "$MAIN" "$WORK/$cible/main.qml"
    cp "$SECTION" "$WORK/$cible/pages/today/WeatherSection.qml"
    cp "$BUILD/qml/pages/today/TodayRules.js" "$WORK/$cible/pages/today/"
    # Le dessin de la fleche de vent, que la section monte pour ses deux vues:
    # sans ce fichier, chaque delegate imprime une erreur de composant inconnu.
    cp "$BUILD/qml/pages/today/WindArrow.qml" "$WORK/$cible/pages/today/"
    cp "$BUILD/qml/helpers/WeatherRules.js" "$WORK/$cible/helpers/"
    # Les dessins sont cherches par la section en ../../widgets/weather/assets :
    # sans eux, chaque Image imprime un avertissement et le controle
    # « aucune ligne d'erreur » n'aurait plus de sens.
    cp "$BUILD"/qml/widgets/weather/assets/*.svg \
       "$WORK/$cible/widgets/weather/assets/"
    neutraliser_bouton "$cible"
    generer_fixtures "$cible"
done

muter() {
    # $1 cible, $2 motif de controle, $3 expression sed
    cible=$1
    motif=$2
    substitution=$3
    source="$WORK/$cible/pages/today/WeatherSection.qml"
    if ! grep -q -- "$motif" "$source"; then
        echo "mutation introuvable ($cible): $motif"
        echo "le fichier a change: la sonde ne prouverait plus rien"
        exit 1
    fi
    sed "$substitution" "$source" > "$WORK/$cible/mute.qml"
    if cmp -s "$source" "$WORK/$cible/mute.qml"; then
        echo "mutation sans effet ($cible): $substitution"
        exit 1
    fi
    mv "$WORK/$cible/mute.qml" "$source"
}

# Le nombre de tranches ne vient plus du reglage : huit, gravees dans le fichier.
# La sonde doit refuser que le reglage suive.
muter sans-reglage 'launchermodular\.settings\.todayWeatherSlices,' \
     's/launchermodular\.settings\.todayWeatherSlices,/8,/'

# L'ecoute du jour deplace : les fleches de la page ne changent plus rien.
muter sans-jour 'onDayOffsetChanged: weatherSection\.reload()' \
     '/onDayOffsetChanged: weatherSection\.reload()/d'

# Le plancher de largeur retire : les colonnes seraient serrees sous ce qui se
# lit, au lieu que la journee deborde et se glisse. La sonde doit le refuser.
muter sans-plancher 'return Math\.max(weatherSection\.minColumnWidth, share)' \
     's/return Math\.max(weatherSection\.minColumnWidth, share)/return share/'

# L'attache a la source partagee : la page affichee ne reclamerait plus rien.
muter sans-abonnement 'launchermodular\.weatherSource\.attach(weatherSection)' \
     's/launchermodular\.weatherSource\.attach(weatherSection)//'

# La colonne surlignee un autre jour : la regle de TodayRules.highlightedIndex
# retiree, le premier creneau (non passe) reprendrait la surbrillance.
muter sans-surbrillance-jour \
     'TodayRules\.highlightedIndex(nowSlot, weatherSection\.dayOffset)' \
     's/TodayRules\.highlightedIndex(nowSlot, weatherSection\.dayOffset)/nowSlot/'

# La rangee surlignee un autre jour : la premiere rangee resterait marquee.
muter sans-surbrillance-semaine \
     'TodayRules\.highlightedIndex(0, weatherSection\.dayOffset)' \
     's/TodayRules\.highlightedIndex(0, weatherSection\.dayOffset)/0/'

echo "### $IMAGE"
echo "### source: $SECTION"

FAILED=0
# Toute la sortie du conteneur est gardee telle quelle dans .raw, puis filtree.
# Filtrer a la source avait rate une erreur de la sonde pendant dix minutes
# (mesure du 30 decembre) : une erreur QML s'imprime « main.qml:123: TypeError:
# ... », et le motif exigeait le mot « TypeError » juste apres le prefixe — une
# sonde qui meurt imprimait donc « rien » au lieu de sa propre erreur.
# Ce qui doit faire du bruit dans une sortie. Les deux formes de mise en page
# y sont parce qu'elles ne contiennent aucun des mots precedents: un Row dont un
# enfant est ancre horizontalement imprime « Cannot specify ... Row will not
# function » et ne pose plus rien du tout — c'est exactement ce que la sonde a
# trouve le 30 decembre sur les trois icones de la section.
MOTIF_SOUCI='CHECK |SUMMARY |Error|error|warning|Cannot specify|will not function|Segmentation|Abort'
# La forme inline d'un handler Connections est le seul avertissement voulu: les
# images 20.04 sont en Qt 5.12, ou « function onX() » ne se branche a rien sans
# rien imprimer (tools/debug/connections-syntax-check.sh). Le mot « deprecated »
# est donc retire du bruit, et lui seul.
MOTIF_ATTENDU='Implicitly defined onFoo properties'

run_target() {
    cible=$1
    timeout -s KILL 150 docker run --rm --network=none \
            -v "$WORK":/work -w /work \
            -e QT_QUICK_BACKEND=software "$IMAGE" \
            timeout 60 qmlscene -platform offscreen "/work/$cible/main.qml" \
            > "$WORK/$cible.raw" 2>&1 || true
    sed -e 's/^qml: //' "$WORK/$cible.raw" > "$WORK/$cible.lines"
    grep -E "$MOTIF_SOUCI" "$WORK/$cible.lines" \
         | grep -v "$MOTIF_ATTENDU" \
         | sed "s|^|SONDE $cible |" > "$WORK/$cible.out" || true
    cat "$WORK/$cible.out"
}

run_target arbre
run_target sans-reglage
run_target sans-jour
run_target sans-abonnement
run_target sans-plancher
run_target sans-surbrillance-jour
run_target sans-surbrillance-semaine

# Cible reelle : chaque verification doit PASS et le resume doit compter 0 echec.
EXPECTED=41
if ! grep -q "^SONDE arbre SUMMARY checks=$EXPECTED failures=0\$" "$WORK/arbre.out"; then
    echo "--- ECHEC: la cible arbre n'a pas rendu checks=$EXPECTED failures=0"
    FAILED=1
fi
if grep -q "^SONDE arbre CHECK .* FAIL" "$WORK/arbre.out"; then
    echo "--- ECHEC: au moins une verification echoue sur l'arbre"
    FAILED=1
fi
bruit=$(grep -E "$MOTIF_SOUCI" "$WORK/arbre.lines" \
           | grep -vE "CHECK |SUMMARY " | grep -v "$MOTIF_ATTENDU")
if [ -n "$bruit" ]; then
    echo "--- ECHEC: la cible arbre n'a pas rendu une sortie propre:"
    printf '%s\n' "$bruit" | head -6
    FAILED=1
fi

# Les six mutants DOIVENT etre refuses, chacun sur ce qu'il neutralise : sans
# cela, la sonde ne mesure pas ce qu'elle pretend garder.
verifier_mutant() {
    cible=$1
    attendu=$2
    if ! grep -q "^SONDE $cible CHECK $attendu FAIL" "$WORK/$cible.out"; then
        echo "--- ECHEC: le mutant $cible n'est pas refuse sur $attendu"
        FAILED=1
    fi
    if ! grep -q "^SONDE $cible SUMMARY checks=$EXPECTED failures=[1-9]" "$WORK/$cible.out"; then
        echo "--- ECHEC: resume du mutant $cible absent ou sans echec"
        FAILED=1
    fi
}

verifier_mutant sans-reglage reglage-tranche-suivi
verifier_mutant sans-jour jour-suivant-tranches
verifier_mutant sans-abonnement affichee-abonnee
verifier_mutant sans-plancher largeur-plancher-24
verifier_mutant sans-surbrillance-jour jour-suivant-sans-colonne
verifier_mutant sans-surbrillance-semaine jour-suivant-sans-rangee

# Le contraste n'est pas une mesure d'ecran, c'est une presence de code : les
# SVG du service sont a l'encre noire (mesure du 29 decembre), donc chaque dessin
# de la section doit porter un ColorOverlay, et aucune encre ne doit etre dure.
overlays=$(grep -c 'ColorOverlay {' "$SECTION")
if [ "$overlays" -lt 3 ]; then
    echo "--- ECHEC: la section ne pose que $overlays ColorOverlay (3 attendus au moins)"
    FAILED=1
else
    echo "CHECK coloroverlay-present PASS ($overlays)"
fi
if grep -E 'color: "#(FFFFFF|000000|111111)"' "$SECTION" | grep -q .; then
    echo "--- ECHEC: une encre de texte est codée en dur dans la section"
    FAILED=1
else
    echo "CHECK encre-du-theme PASS"
fi

if [ "$FAILED" -eq 0 ]; then
    echo "--- rapport conforme: $EXPECTED controles PASS en mode reel, six mutants refuses"
fi
exit "$FAILED"
