#!/bin/bash
# hifi-nodes-check.sh — inventaire EN LECTURE SEULE des nœuds fsapi d'un
# appareil Frontier Silicon : quels noms l'appareil expose réellement, et
# lesquels ressemblent à une sélection de préréglage ou à une image.
#
# Chantier docs/work/page-hifi/. Elle répond à deux questions que le code seul
# ne tranche pas : un clavier de mémoires 1 à 10 a-t-il une voie d'accès, et
# l'appareil donne-t-il autre chose que deux lignes de texte sur ce qu'il lit ?
#
# Cette sonde ne change RIEN sur l'appareil : uniquement GET et LIST_GET_NEXT.
# Elle ne lance aucun SET. Le PIN n'est jamais écrit dans le journal.
#
# Usage :
#   sh tools/debug/hifi-nodes-check.sh <ip> <pin> [arbre ...]
# Sans arbre, elle parcourt netRemote.play, netRemote.nav, netRemote.display et
# netRemote.sys.caps. Sortie : le nom des nœuds trouvés, un bilan, exit 1 si
# l'appareil n'a répondu à rien du tout (une sonde muette ne prouve rien).

set -u

IP="${1:-}"
PIN="${2:-}"
[ -n "$IP" ] || { echo "usage: $0 <ip> <pin> [arbre ...]"; exit 2; }
shift 2
TREES="$*"
[ -n "$TREES" ] || TREES="netRemote.play netRemote.nav netRemote.display netRemote.sys.caps"

LOG="/tmp/hifi-nodes-${IP}.log"
: > "$LOG"

# Le PIN est retiré de tout ce qui est écrit dans le journal.
log() { printf '%s\n' "$*" | sed "s/pin=${PIN}/pin=***/g" >> "$LOG"; }

BASE=$(curl -s -m 6 "http://${IP}/device" 2>/dev/null \
       | sed -n 's:.*<webfsapi>\(.*\)</webfsapi>.*:\1:p')
log "device: $(curl -s -m 6 "http://${IP}/device" 2>/dev/null | tr -d '\n')"
if [ -z "$BASE" ]; then
    echo "endpoint fsapi ABSENT sur ${IP} : ce n'est pas cet appareil, la sonde refuse de conclure"
    exit 1
fi
echo "endpoint : ${BASE}"

ASKED=0
ANSWERED=0
REFUSED=0
FOUND=0
PICTURES=""
PRESETS=""

# Une page de liste = LIST_GET_NEXT/<arbre>/<clé>, clé initiale 4294967295,
# puis la clé du dernier reçu (design §1.1). <listend/> ou FS_LIST_END terminent.
walk() {
    tree="$1"
    key="4294967295"
    pages=0
    while [ "$pages" -lt 12 ]; do
        ASKED=$((ASKED + 1))
        body=$(curl -s -m 8 "${BASE}/LIST_GET_NEXT/${tree}/${key}?pin=${PIN}&maxItems=32" 2>/dev/null)
        if [ -z "$body" ]; then
            log "${tree} : aucune réponse"
            return
        fi
        ANSWERED=$((ANSWERED + 1))
        # Un code refusé répond « 403 Error » en texte, sans <fsapi>. Compter une
        # telle réponse comme une réponse ferait croire à un appareil sans image
        # ni mémoire alors que la sonde n'a rien vu (mesuré §1.1).
        case "$body" in
            *"<fsapi"*) ;;
            *)
                REFUSED=$((REFUSED + 1))
                log "${tree} : refuse de lire (${body})"
                # Un mauvais code ne se corrige pas tout seul : insister douze fois
                # par arbre ne ferait que noyer le bilan.
                return
                ;;
        esac
        log "=== ${tree} à partir de ${key} ==="
        log "$body"

        case "$body" in
            *FS_LIST_END*|*"FS_INVALID_NODE"*|*"FS_NOT_SUPPORTED"*)
                log "${tree} : ${body%%<item*}"
                ;;
        esac
        case "$body" in
            *FS_LIST_END*) return ;;
        esac

        # Les noms que l'appareil emploie. Les deux formes rencontrées sont lues
        # sans hypothèse : celle des vraies radios, <field name="label">, et celle
        # d'un item nu, <text>. Un inventaire ne doit pas dépendre de la grammaire
        # d'un seul modèle.
        names=$(printf '%s' "$body" \
                | grep -oE '<field name="[^"]*"|<item key="[0-9]*"|<[a-z][a-z0-9_]*>' \
                | sed 's/<field name="//;s/"$//;s/<item key="/item:/;s/"$//;s/^<//;s/>$//' \
                | sort -u | tr '\n' ' ')
        if [ -n "$names" ]; then
            FOUND=$((FOUND + 1))
            echo "  noms : ${names}"
            log "  noms ${tree} :: ${names}"
        fi

        # Ce qui ressemble à une image, et à une sélection de mémoire.
        case " $names" in
            *graphic*|*Graphic*|*image*|*Image*|*art*|*Art*|*slide*|*Slide*|*logo*|*cover*|*pic*|*album*)
                PICTURES="${PICTURES} ${names}" ;;
        esac
        case " $names" in
            *preset*|*Preset*|*station*|*memory*|*Memory*|*recall*|*list*)
                PRESETS="${PRESETS} ${names}" ;;
        esac

        last=$(printf '%s' "$body" | grep -o 'key="[0-9]*"' | sed 's/key="//;s/"//' | tail -1)
        case "$body" in
            *"<listend/>"*) [ -n "$last" ] || return ;;
        esac
        [ -n "$last" ] || return
        [ "$last" = "$key" ] && return
        key="$last"
        pages=$((pages + 1))
    done
}

# Mode « nœuds candidats » : LIST_GET_NEXT ne parcourt PAS un conteneur (mesuré le
# 31 décembre sur les deux radios : FS_NODE_DOES_NOT_EXIST sur netRemote.play, .nav,
# .display, .sys.caps, code accepté). Cette API ne se découvre donc pas elle-même :
# chaque nom est une hypothèse, et seule la réponse de l'appareil compte. Distinguer
# les deux origines n'est pas un détail : « le constructeur l'emploie » et « c'est un
# nom de la famille fsapi » n'ont pas la même valeur.
#   - connus  : noms lus dans /web/common-1.0.3.js de l'appareil (le fabricant les
#     emploie lui-même), plus les deux que la page lit déjà, prouvés par fixtures ;
#   - candidats : noms de la même famille, **non** vus sur ces appareils, testés ici
#     précisément pour que l'appareil réponde.
GETS=""
for arg in "$@"; do
    [ "$arg" = "--play" ] && GETS="connu:netRemote.play.info.name connu:netRemote.play.info.text inconnu:netRemote.play.info.radioText inconnu:netRemote.play.info.pty inconnu:netRemote.play.info.frequency inconnu:netRemote.play.info.stationTemplate inconnu:netRemote.play.info.unicodeName inconnu:netRemote.play.info.unicodeText inconnu:netRemote.play.stream.bufferState inconnu:netRemote.nav.presetId connu:netRemote.nav.state connu:netRemote.nav.caps connu:netRemote.sys.info.friendlyName"
    # Barre de lecture (|< |<< stop lecture >>| >|). Cette liste est **celle que la
    # mesure a rendue** le 31 décembre au soir, avec un CD en lecture sur le Majority :
    # le transport n'est PAS une famille de nœuds (control.play, control.next… : tous
    # FS_NODE_DOES_NOT_EXIST), c'est **un seul nœud scalaire**, `netRemote.play.control`,
    # qu'on écrit avec une valeur, et un `play.status` qui rend l'état. Les noms qui
    # restent marqués « hypothese » n'ont jamais répondu sur les deux postes ; ils sont
    # gardés parce qu'un autre modèle pourrait les avoir. Tout est en GET : lire ne
    # change rien à l'appareil.
    [ "$arg" = "--transport" ] && GETS="connu:netRemote.play.control connu:netRemote.play.status connu:netRemote.play.caps connu:netRemote.play.position connu:netRemote.play.info.duration connu:netRemote.play.info.album connu:netRemote.play.info.artist connu:netRemote.play.repeat connu:netRemote.play.shuffle hypothese:netRemote.play.control.play hypothese:netRemote.play.control.next hypothese:netRemote.play.control.previous hypothese:netRemote.play.info.trackNumber hypothese:netRemote.play.trackCount"
    # Et l'inverse, utile quand un doute subsiste sur un nom : ce que la source rend
    # vraiment, en l'écrivant. Reserve a hifi-transport-check.sh, pas a cette sonde.

done

if [ -n "$GETS" ]; then
    echo "--- nœuds candidats en GET (lecture seule) ---"
    GOT=0
    NAVSTATE=""
    NAVCAPS=""
    for spec in $GETS; do
        origin=${spec%%:*}
        node=${spec#*:}
        body=$(curl -s -m 6 "${BASE}/GET/${node}?pin=${PIN}" 2>/dev/null)
        case "$body" in
            *"<fsapi"*) ;;
            *) printf '  %-8s %-42s refus ou rien (%s)\n' "$origin" "$node" "$(printf '%s' "$body" | head -c 24)"
               REFUSED=$((REFUSED + 1)); continue ;;
        esac
        status=$(printf '%s' "$body" | sed -n 's:.*<status>\([A-Z_]*\)</status>.*:\1:p')
        # La valeur est imbrigee : <value><c8_array>FRANCE INTER   </c8_array></value>
        # (mesure du 31 decembre sur les deux postes). Lire le texte directement sous
        # <value> rend une chaine vide sur un nœud qui repond, ce qui, a l'ecran, ne se
        # distingue pas d'une sonde muette : d'ou le retrait des balises de type et le
        # « (vide) » explicite. Les espaces de bourrage d'un c8_array sont enleves.
        #
        # Et une valeur ne se lit QUE s'il y a un <value> : sans ce garde, la reponse
        # d'un noeud inexistant (<status>FS_NODE_DOES_NOT_EXIST</status>, sans <value>)
        # traversait le sed non declenche et se recoverait en « valeur », ce qui faisait
        # annoncer « la navigation est armee » a un appareil qui n'a pas repondu (mesure
        # du 31 decembre sur la fausse radio, qui ne connait pas nav.state).
        value=""
        case "$body" in
            *"<value"*)
                value=$(printf '%s' "$body" | tr -d '\n' \
                        | sed -e 's:.*<value[^>]*>::' -e 's:</value>.*::' -e 's:<[^>]*>::g' \
                        | sed -e 's:[[:space:]]*$::') ;;
        esac
        log "GET ${node} : ${body}"
        case "$status" in
            FS_OK)
                GOT=$((GOT + 1))
                case "$node" in
                    netRemote.nav.state) NAVSTATE="$value" ;;
                    netRemote.nav.caps)  NAVCAPS="$value" ;;
                esac
                shown="$value"
                [ -n "$shown" ] || shown="(vide)"
                printf '  %-8s %-42s existe  valeur=%s\n' "$origin" "$node" "$(printf '%s' "$shown" | cut -c1-44)" ;;
            *)
                printf '  %-8s %-42s %s\n' "$origin" "$node" "$status" ;;
        esac
    done
    echo
    echo "noeuds existants : ${GOT} (sur $(echo "$GETS" | wc -w) candidats)"

    # Les deux nœuds de navigation ne se lisent pas comme les autres : ce sont eux qui
    # decident si les memoires sont accessibles. Le constructeur ecrit nav.state=1
    # avant de lister (common-1.0.3.js, « Ensure that the navigation nodes are
    # enabled ») et teste nav.caps & 0x2 pour savoir si le mode courant a des
    # memoires. Les rendre decoded evite au lecteur de faire le calcul des bits.
    case "$NAVCAPS" in
        ''|*[!0-9]*) ;;
        *)  echo "nav.caps = ${NAVCAPS} pour le mode courant :"
            if [ $((NAVCAPS & 2)) -ne 0 ]; then
                echo "  bit 0x2 leve  : ce mode a des memorisations"
            else
                echo "  bit 0x2 absent : ce mode n'a pas de memorisations"
            fi
            if [ $((NAVCAPS & 4)) -ne 0 ]; then
                echo "  bit 0x4 leve  : les memorisations sont reinscriptibles"
            else
                echo "  bit 0x4 absent : elles ne sont pas reinscriptibles"
            fi ;;
    esac
    case "$NAVSTATE" in
        0)  echo "nav.state = 0 : la navigation n'est PAS armee. C'est l'etape que le"
            echo "constructeur ecrit avant de lister les memorisations ; sans elle,"
            echo "nav.presets repond FS_NODE_BLOCKED (mesure du 30 decembre). L'armer"
            echo "est une ecriture : elle n'est pas faite par cette sonde." ;;
        '') ;;
        *)  echo "nav.state = ${NAVSTATE} : le constructeur ecrit 1 pour armer la"
            echo "navigation ; toute autre valeur est a interpreter avec prudence." ;;
    esac
    echo "journal brut (PIN masqué) : ${LOG}"
    if [ "$GOT" -eq 0 ] && [ "$REFUSED" -gt 0 ]; then
        echo "la sonde n'a rien vu parce que le code a été refusé : elle ne peut pas dire que ces nœuds n'existent pas"
        exit 1
    fi
    [ "$GOT" -gt 0 ] || exit 1
    exit 0
fi

for t in $TREES; do
    echo "--- ${t} ---"
    walk "$t"
done

echo
echo "arbres demandes   : $(echo "$TREES" | wc -w)"
echo "reponses recues   : ${ANSWERED} (sur ${ASKED} requetes)"
echo "pages avec champs : ${FOUND}"
echo
echo "champs evocant une image :"
if [ -n "$PICTURES" ]; then printf '%s\n' "$PICTURES" | tr ' ' '\n' | grep -v '^$' | sort -u | sed 's/^/  /'
else echo "  (rien dans les arbres parcourus)"; fi
echo "champs evocant une memoire :"
if [ -n "$PRESETS" ]; then printf '%s\n' "$PRESETS" | tr ' ' '\n' | grep -v '^$' | sort -u | sed 's/^/  /'
else echo "  (rien dans les arbres parcourus)"; fi

echo
echo "refus de lecture  : ${REFUSED}"
echo
echo "journal brut (PIN masqué) : ${LOG}"
if [ "$ANSWERED" -eq 0 ]; then
    echo "RIEN n'a répondu : la sonde refuse de conclure"
    exit 1
fi
if [ "$FOUND" -eq 0 ] && [ "$REFUSED" -gt 0 ]; then
    echo "la sonde n'a rien vu parce que le code a été refusé : elle ne peut pas dire qu'il n'y a rien"
    exit 1
fi
exit 0
