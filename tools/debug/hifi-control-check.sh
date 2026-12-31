#!/bin/bash
# hifi-control-check.sh — sonde d'écriture sur un appareil Frontier Silicon
# (API fsapi) : ce que valent réellement SET/mute, SET/mode, SET/power, et le
# déblocage des préréglages. Chantier docs/work/page-hifi/, tâches T3 et T4bis.
#
# ATTENTION : contrairement aux autres sondes de ce répertoire, CELLE-CI CHANGE
# L'ÉTAT D'UN APPAREIL RÉEL. Elle éteint et rallume la radio avec --allow-power,
# et elle parcourt toutes les sources avec --allow-sources : le son change
# pendant l'exécution. Elle remet chaque valeur à ce qu'elle a lu avant, mais un
# appareil qui redémarre peut reprendre une autre station.
#
# Elle n'est lancée par aucune CI : le job verify de .github/workflows/main.yml
# ne cite que des scripts nommément désignés, et celui-ci n'en fait pas partie.
#
# Le PIN n'est jamais affiché : les réponses sont journalisées après filtrage.
#
# Usage :
#   sh tools/debug/hifi-control-check.sh <ip> <pin> [--allow-sources] [--allow-power]
#       [--allow-nav] [--arm-nav] [--select-preset <numéro de touche>]
# Sortie : une ligne "attendu … : OK|FAIL" par vérification, un bilan, exit 1 si
# rien n'a répondu, si un état n'est pas rendu, ou si aucune vérification n'a pu
# être menée.

set -u

IP="${1:-}"
PIN="${2:-}"
ALLOW_SOURCES=0
ALLOW_POWER=0
ALLOW_NAV=0
ARM_NAV=0
SELECT_PRESET=""
# --select-preset prend un numero, celui de la touche frontale : la radio range
# ses memorisations de 0 et son panneau les appelle a partir de 1 (le code du
# fabricant affiche la ligne et ecrit la cle, design §1.3bis). Le script prend
# donc le numero vu par l'utilisateur et ecrit la cle correspondante.
PREV=""
for arg in "$@"; do
    case "$PREV" in
        --select-preset) SELECT_PRESET="$arg" ;;
    esac
    PREV="$arg"
done
for arg in "$@"; do
    case "$arg" in
        --allow-sources) ALLOW_SOURCES=1 ;;
        --allow-power)   ALLOW_POWER=1 ;;
        --allow-nav)     ALLOW_NAV=1 ;;
        --arm-nav)       ARM_NAV=1 ;;
    esac
done
[ -n "$IP" ] || { echo "usage: $0 <ip> <pin> [--allow-sources] [--allow-power] [--allow-nav] [--arm-nav]"; exit 2; }

LOG="/tmp/hifi-control-check-${IP}.log"
: > "$LOG"
PASS=0
FAIL=0
SCORED=0

say()  { printf '%-52s %s\n' "$1" "$2"; }
check() { # <libellé> <ok|ko>
    SCORED=$((SCORED + 1))
    if [ "$2" = "ok" ]; then PASS=$((PASS + 1)); say "$1" "OK"
    else FAIL=$((FAIL + 1)); say "$1" "FAIL"; fi
}

# Le PIN est retiré de tout ce qui est écrit dans le journal.
log() { printf '%s\n' "$*" | sed "s/pin=${PIN}/pin=***/g" >> "$LOG"; }

get() { # <node> -> corps de la réponse sur stdout
    curl -s -m 5 "${BASE}/GET/${1}?pin=${PIN}" 2>/dev/null
}

status_of() { sed -n 's:.*<status>\([A-Z_]*\)</status>.*:\1:p' | head -1; }
value_of()  { sed -n 's:.*<value><[a-z0-9_]*>\(.*\)</[a-z0-9_]*></value>.*:\1:p' | head -1; }

setnode() { # <node> <value> -> corps
    curl -s -m 5 "${BASE}/SET/${1}?pin=${PIN}&value=${2}" 2>/dev/null
}

read_ok() { # <node> -> valeur, vide si le nœud ne répond pas bien
    body=$(get "$1")
    log "GET $1 -> $body"
    case "$body" in *FS_OK*) printf '%s' "$body" | value_of ;; *) printf '' ;; esac
}

# ---------------------------------------------------------------- découverte ---
echo "=== hifi-control-check — $IP ==="
DEVICE=$(curl -s -m 5 "http://${IP}/device" 2>/dev/null)
log "GET /device -> $DEVICE"
BASE=$(printf '%s' "$DEVICE" | sed -n 's:.*<webfsapi>\(.*\)</webfsapi>.*:\1:p')
if [ -z "$BASE" ]; then
    say "endpoint fsapi" "ABSENT — rien à sonder"
    exit 1
fi
say "endpoint" "$BASE"

RADIO_ID=$(read_ok netRemote.sys.info.radioId)
VERSION=$(read_ok netRemote.sys.info.version)
say "radioId" "${RADIO_ID:-inconnu}"
say "firmware" "${VERSION:-inconnu}"

# ------------------------------------------------------------------- référence --
P_BASE=$(read_ok netRemote.sys.power)
MODE_BASE=$(read_ok netRemote.sys.mode)
VOL_BASE=$(read_ok netRemote.sys.audio.volume)
MUTE_BASE=$(read_ok netRemote.sys.audio.mute)
STEPS=$(read_ok netRemote.sys.caps.volumeSteps)
echo "état de départ : power=${P_BASE:-?} mode=${MODE_BASE:-?} volume=${VOL_BASE:-?} mute=${MUTE_BASE:-?} crans=${STEPS:-?}"

if [ -z "$MODE_BASE" ] && [ -z "$VOL_BASE" ]; then
    say "lecture de l'état de départ" "ÉCHEC — la radio ne répond pas aux GET"
    exit 1
fi

# ------------------------------------------------- T31 : armer la navigation ---
# Un mode à part entière, et le seul morceau de ce script qui écrive nav.state.
# Il ne touche ni au son, ni à la source, ni à l'alimentation, et il rend
# nav.state à la valeur lue avant. La question qu'il tranche (tâche T31) tient en
# une phrase : écrire nav.state=1, comme le fait la page du fabricant avant de
# lister les mémorisations (common-1.0.3.js, « Ensure that the navigation nodes
# are enabled »), suffit-il à débloquer nav.presets, et les noms sortent-ils ?
#   exit 0  la liste est sortie — un clavier de mémorisations a une voie
#   exit 1  elle est restée bloquée, ou rien n'a été lisible — pas de voie
#   exit 2  refus sans écriture (radio éteinte) : ce n'est pas à cette sonde de
#           décider de rallumer un appareil
# ------------------------------------------- T34 : jouer une memorisation ---
# Le but du clavier : une touche, et la radio joue cette memorisation. C'est la
# derniere ecriture du chantier, la seule qui change ce que l'appareil diffuse.
# Elle est donc ecrite pour un poste reel, avec le code du mainteneur, et pour
# rien d'autre. Ce qu'elle rend :
#   exit 0  la cle a ete acceptee et la radio annonce autre chose qu'avant
#   exit 1  cle refusee, ou liste restee bloquee, ou rien de nouveau annonce
#   exit 2  refus sans ecrire (radio eteinte, numero invalide, memorisation
#           introuvable, ou deja en cours d'ecoute — un test qui ne peut rien
#           montrer n'est pas lance)
if [ -n "$SELECT_PRESET" ]; then
    echo "--- T34 : jouer une memorisation ---"
    case "$SELECT_PRESET" in
        ''|*[!0-9]*) say "  numero" "invalide ($SELECT_PRESET) — attendu 1, 2, 3…"
                     echo "journal (PIN masqué) : $LOG"; exit 2 ;;
    esac
    if [ "$P_BASE" != "1" ]; then
        say "  selection" "REFUSÉE — la radio dort (power=${P_BASE:-?})"
        echo "journal (PIN masqué) : $LOG"
        exit 2
    fi
    KEY=$((SELECT_PRESET - 1))
    say "  mémoire demandée (touche)" "$SELECT_PRESET, soit la clé $KEY"

    # Ce que la radio joue maintenant, pour que « ca a change » se lise au lieu
    # de s'apprecier a l'oreille. Le nom vient de l'appareil, jamais de la page.
    BEFORE=$(read_ok netRemote.play.info.name | sed -e 's:[[:space:]]*$::')
    say "  la radio annonce" "${BEFORE:-rien}"
    STATE_BEFORE=$(read_ok netRemote.nav.state)

    if [ "$STATE_BEFORE" != "1" ]; then
        body=$(setnode netRemote.nav.state 1); log "SET netRemote.nav.state=1 -> $body"
        say "  navigation armée (nav.state=1)" "$(printf '%s' "$body" | status_of)"
    fi

    # Le nom de la memorisation visee, relu sur l'appareil : ecrire une cle sans
    # savoir ce qu'elle nomme est exactement ce que ce chantier refuse.
    LIST=$(curl -s -m 8 "${BASE}/LIST_GET_NEXT/netRemote.nav.presets/4294967295?pin=${PIN}&maxItems=40" 2>/dev/null)
    log "LIST_GET_NEXT netRemote.nav.presets -> $LIST"
    say "  liste des mémoires" "$(printf '%s' "$LIST" | status_of)"
    WANT=$(printf '%s' "$LIST" | tr -d '\n' \
           | grep -oE "<item key=\"$KEY\"><field name=\"name\"><c8_array>[^<]*" \
           | sed -e 's:.*<c8_array>::' -e 's:[[:space:]]*$::')
    if [ -z "$WANT" ]; then
        say "  mémoire $SELECT_PRESET" "introuvable dans la liste — rien n'est écrit"
        if [ "$STATE_BEFORE" != "1" ] && [ -n "$STATE_BEFORE" ]; then
            body=$(setnode netRemote.nav.state "$STATE_BEFORE"); log "SET rendu -> $body"
        fi
        echo "journal (PIN masqué) : $LOG"
        exit 2
    fi
    say "  mémorisation visée" "$WANT"
    if [ "$(printf '%s' "$WANT" | tr 'a-z' 'A-Z')" = "$(printf '%s' "$BEFORE" | tr 'a-z' 'A-Z')" ]; then
        say "  sélection" "NON LANCÉE — cette mémoire joue déjà : le test ne pourrait rien montrer"
        echo "  Choisis une autre touche, une selection qui ne change rien ne prouve rien."
        if [ "$STATE_BEFORE" != "1" ] && [ -n "$STATE_BEFORE" ]; then
            body=$(setnode netRemote.nav.state "$STATE_BEFORE"); log "SET rendu -> $body"
        fi
        echo "journal (PIN masqué) : $LOG"
        exit 2
    fi

    body=$(setnode netRemote.nav.action.selectPreset "$KEY")
    log "SET netRemote.nav.action.selectPreset=$KEY -> $body"
    say "  SET selectPreset=$KEY" "$(printf '%s' "$body" | status_of)"
    case "$body" in
        *FS_OK*) ;;
        *)  echo "CONCLUSION : l'appareil a refusé la clé — le clavier n'a pas de voie."
            if [ "$STATE_BEFORE" != "1" ] && [ -n "$STATE_BEFORE" ]; then
                body=$(setnode netRemote.nav.state "$STATE_BEFORE"); log "SET rendu -> $body"
            fi
            echo "journal (PIN masqué) : $LOG"
            exit 1 ;;
    esac

    # S'accorder prend un instant sur le DAB comme sur une webradio : le nom est
    # relu jusqu'a ce qu'il bouge, pas une seule fois.
    T=0; AFTER=""
    while [ "$T" -lt 30 ]; do
        sleep 2; T=$((T + 2))
        AFTER=$(read_ok netRemote.play.info.name | sed -e 's:[[:space:]]*$::')
        [ "$AFTER" != "$BEFORE" ] && break
    done
    say "  la radio annonce après ($T s)" "${AFTER:-rien}"
    say "  attendu" "$WANT"

    if [ "$STATE_BEFORE" != "1" ] && [ -n "$STATE_BEFORE" ]; then
        body=$(setnode netRemote.nav.state "$STATE_BEFORE")
        log "SET netRemote.nav.state=$STATE_BEFORE (rendu) -> $body"
        echo "  nav.state rendu à ${STATE_BEFORE} : relu = $(read_ok netRemote.nav.state)"
    fi
    echo "journal (PIN masqué) : $LOG"
    if [ "$AFTER" != "$BEFORE" ]; then
        echo "CONCLUSION : la clé est passée et la radio annonce autre chose. Reste a"
        echo "confirmer a l'oreille qu'il s'agit bien de « $WANT » : le nom affiche par"
        echo "l'appareil n'est pas toujours celui de sa memorisation."
        exit 0
    fi
    echo "CONCLUSION : la cle a ete acceptee mais la radio annonce toujours « $BEFORE »"
    echo "apres $T s — soit elle ne joue pas la memorisation, soit elle ne change rien"
    echo "d'affiche. A confirmer a l'oreille avant de conclure."
    exit 1
fi

if [ "$ARM_NAV" = "1" ]; then
    echo "--- T31 : armement de la navigation (une écriture, rendue ensuite) ---"
    STATE_BEFORE=$(read_ok netRemote.nav.state)
    CAPS_NAV=$(read_ok netRemote.nav.caps)
    say "  netRemote.nav.state (lu)" "${STATE_BEFORE:-illisible}"
    say "  netRemote.nav.caps (lu)"  "${CAPS_NAV:-illisible}"
    case "$CAPS_NAV" in
        ''|*[!0-9]*) say "  caps & 0x2 (des mémorisations)" "caps illisible" ;;
        *) say "  caps & 0x2 (des mémorisations)" \
               "$([ $((CAPS_NAV & 2)) -ne 0 ] && echo oui || echo non)" ;;
    esac

    if [ "$P_BASE" != "1" ]; then
        say "  armement" "REFUSÉ — la radio dort (power=${P_BASE:-?})"
        echo "  Cette sonde n'allume pas l'appareil : une radio qu'on réveille n'est"
        echo "  pas sans conséquence. Allume-la toi-même et relance."
        echo "journal (PIN masqué) : $LOG"
        exit 2
    fi

    # Une réponse de liste rendue en trois champs : le statut, les noms de champs
    # vus, les libellés. Les noms de champs sont rendus parce que personne ne sait
    # d'avance comment CES firmwares nomment une mémorisation : si le libellé
    # s'appelle autrement que « label », le voir vaut mieux qu'un « aucune » qui
    # serait lu comme une absence de mémorisations.
    list_nav() {
        lbody=$(curl -s -m 8 "${BASE}/LIST_GET_NEXT/netRemote.nav.presets/4294967295?pin=${PIN}&maxItems=12" 2>/dev/null)
        log "LIST_GET_NEXT netRemote.nav.presets -> $lbody"
        lstatus=$(printf '%s' "$lbody" | status_of)
        lfields=$(printf '%s' "$lbody" | grep -oE '<field name="[^"]*"' \
                  | sed 's/<field name="//;s/"$//' | sort -u | tr '\n' ' ')
        # Le nom du champ de libelle est une mesure, pas une convention : les deux
        # postes ont repondu « name », et « label » est celui de la table des
        # sources. Les deux sont lus, et un emplacement libre (les deux postes en
        # rendent : 10 items sur 12 a nom vide sur la source Internet du TechniSat)
        # est compte separement, pour qu'un « 2 libelles » ne se lise pas comme une
        # liste de deux memorisations sur un appareil qui en a douze cases.
        llabels=$(printf '%s' "$lbody" | tr -d '\n' \
                  | grep -oE '<field name="(label|name)"><[a-z0-9_]+>[^<]*<' \
                  | sed -e 's:.*>::' -e 's:<$::' -e 's:[[:space:]]*$::' \
                  | head -12 | paste -sd ';' -)
        lfree=$(printf '%s' "$lbody" | tr -d '\n' \
                | grep -oE '<field name="(label|name)"><[a-z0-9_]+>[[:space:]]*<' \
                | wc -l)
        printf '%s|%s|%s|%s' "$lstatus" "$lfields" "$llabels" "$lfree"
    }

    RES=$(list_nav)
    echo "  avant  : status=$(printf '%s' "$RES" | cut -d'|' -f1)"
    echo "         champs vus : $(printf '%s' "$RES" | cut -d'|' -f2)  (le nom du champ est une mesure : ces postes disent « name »)"

    case "$STATE_BEFORE" in
        1)  echo "  nav.state est déjà à 1 : aucune écriture nécessaire" ;;
        '') say "  armement" "REFUSÉ — nav.state illisible, la sonde n'écrit pas à l'aveugle"
            echo "journal (PIN masqué) : $LOG"
            exit 1 ;;
        *)  body=$(setnode netRemote.nav.state 1); log "SET netRemote.nav.state=1 -> $body"
            echo "  SET nav.state=1 : $(printf '%s' "$body" | status_of), relu = $(read_ok netRemote.nav.state)" ;;
    esac
    sleep 1

    RES2=$(list_nav)
    ST2=$(printf '%s' "$RES2" | cut -d'|' -f1)
    echo "  après  : status=$ST2"
    echo "         champs vus : $(printf '%s' "$RES2" | cut -d'|' -f2)"
    echo "         libellés   : $(printf '%s' "$RES2" | cut -d'|' -f3)"
    echo "         emplacements libres dans la page : $(printf '%s' "$RES2" | cut -d'|' -f4)"

    if [ "$STATE_BEFORE" != "1" ] && [ -n "$STATE_BEFORE" ]; then
        body=$(setnode netRemote.nav.state "$STATE_BEFORE")
        log "SET netRemote.nav.state=$STATE_BEFORE (rendu) -> $body"
        echo "  nav.state rendu à ${STATE_BEFORE} : relu = $(read_ok netRemote.nav.state)"
    fi

    echo "journal (PIN masqué) : $LOG"
    if [ "$ST2" = "FS_OK" ]; then
        echo "CONCLUSION : l'armement débloque la liste. Un clavier de mémorisations a"
        echo "une voie ; la choisir en est une autre, donc un autre feu vert."
        exit 0
    fi
    echo "CONCLUSION : la liste est restée $ST2 après armement — pas de voie pour un"
    echo "clavier de mémorisations sur cet appareil."
    exit 1
fi

# ------------------------------------------------------------ SET/netRemote.sys.audio.mute
echo "--- mute (aller-retour) ---"
if [ "$MUTE_BASE" = "0" ] || [ "$MUTE_BASE" = "1" ]; then
    TARGET=$([ "$MUTE_BASE" = "0" ] && echo 1 || echo 0)
    body=$(setnode netRemote.sys.audio.mute "$TARGET"); log "SET mute=$TARGET -> $body"
    MID=$(read_ok netRemote.sys.audio.mute)
    check "SET mute=${TARGET} est lu ${TARGET}" "$([ "$MID" = "$TARGET" ] && echo ok || echo ko)"
    body=$(setnode netRemote.sys.audio.mute "$MUTE_BASE"); log "SET mute=${MUTE_BASE} (rendu) -> $body"
    sleep 0.4
    BACK=$(read_ok netRemote.sys.audio.mute)
    check "mute rendu à sa valeur de départ" "$([ "$BACK" = "$MUTE_BASE" ] && echo ok || echo ko)"
else
    say "mute" "valeur de départ illisible, test skipped"
fi

# ----------------------------------------------------------- SET/netRemote.sys.mode
echo "--- sources ---"
MODES=$(curl -s -m 8 "${BASE}/LIST_GET_NEXT/netRemote.sys.caps.validModes/4294967295?pin=${PIN}&maxItems=16" 2>/dev/null)
log "LIST_GET_NEXT validModes -> $MODES"
KEYS=$(printf '%s' "$MODES" | tr '>' '>\n' | sed -n 's:.*<item key="\([0-9]*\)".*:\1:p' | tr '\n' ' ')
echo "sources annoncées : ${KEYS:-aucune}"

if [ "$ALLOW_SOURCES" = "1" ] && [ -n "$KEYS" ]; then
    CHANGED=0
    TRIED=0
    for k in $KEYS; do
        [ "$k" = "$MODE_BASE" ] && continue
        TRIED=$((TRIED + 1))
        body=$(setnode netRemote.sys.mode "$k"); log "SET mode=$k -> $body"
        sleep 3
        NOW=$(read_ok netRemote.sys.mode)
        NAME=$(read_ok netRemote.play.info.name)
        [ "$NOW" = "$k" ] && CHANGED=$((CHANGED + 1))
        say "  source ${k} demandée, relue ${NOW:-rien}" "$([ "$NOW" = "$k" ] && echo ok || echo ko)"
    done
    say "sources réellement changées" "${CHANGED}/${TRIED}"
    body=$(setnode netRemote.sys.mode "$MODE_BASE"); log "SET mode=${MODE_BASE} (rendu) -> $body"
    sleep 3
    NOW=$(read_ok netRemote.sys.mode)
    check "source rendue à la valeur de départ" "$([ "$NOW" = "$MODE_BASE" ] && echo ok || echo ko)"
    check "au moins une source change" "$([ "$CHANGED" -gt 0 ] && echo ok || echo ko)"
else
    say "SET mode" "non autorisé (ajouter --allow-sources)"
fi

# --------------------------------------------------------- le déblocage des presets
echo "--- préréglages (expérience T4bis) ---"
PREV=$(curl -s -m 6 "${BASE}/LIST_GET_NEXT/netRemote.nav.presets/4294967295?pin=${PIN}&maxItems=5" 2>/dev/null)
log "LIST_GET_NEXT presets -> $PREV"
say "  avant toute tentative" "$(printf '%s' "$PREV" | status_of)"
NAV_CAPS=$(read_ok netRemote.nav.caps)
say "  netRemote.nav.caps (lu)" "${NAV_CAPS:-illisible}"

if [ "$ALLOW_NAV" = "1" ]; then
    # Les préréglages sont-ils bloqués parce que la radio dort ? C'est l'hypothèse
    # la moins coûteuse, et la seule façon d'en sortir. On allume, on tente, et on
    # rend l'état d'alimentation trouvé au départ.
    if [ "$P_BASE" != "1" ]; then
        say "  la radio dort : rallumage pour l'expérience" "…"
        body=$(setnode netRemote.sys.power 1); log "SET power=1 (pour nav) -> $body"
        T=0
        while [ "$T" -lt 120 ]; do
            sleep 3; T=$((T + 3))
            P=$(read_ok netRemote.sys.power)
            [ "$P" = "1" ] && break
        done
        say "  allumée après (s)" "${T}"
        sleep 5
        NOW=$(curl -s -m 6 "${BASE}/LIST_GET_NEXT/netRemote.nav.presets/4294967295?pin=${PIN}&maxItems=5" 2>/dev/null)
        log "LIST_GET_NEXT presets (radio allumée) -> $NOW"
        say "  presets, radio allumée, source ${MODE_BASE}" "$(printf '%s' "$NOW" | status_of)"
    fi
    # On ne touche PAS à nav.caps (écrire une valeur inventée pourrait priver la
    # radio d'une fonction). On cherche d'abord les nœuds d'action de chargement,
    # en lecture : un nœud qui existe répond autre chose que DOES_NOT_EXIST.
    for node in netRemote.nav.action.loadPresetsList netRemote.nav.action.loadStationList \
                netRemote.nav.action.loadPresetList netRemote.nav.action.selectPreset; do
        body=$(get "$node"); log "GET $node -> $body"
        printf '  %-46s %s\n' "$node" "$(printf '%s' "$body" | status_of)"
    done
    for node in netRemote.nav.action.loadPresetsList netRemote.nav.action.loadStationList; do
        body=$(get "$node")
        case "$body" in *DOES_NOT_EXIST*) continue ;; esac
        echo "  -> tentative : SET ${node} value=1"
        sb=$(setnode "$node" 1); log "SET $node=1 -> $sb"
        sleep 4
        AFTER=$(curl -s -m 8 "${BASE}/LIST_GET_NEXT/netRemote.nav.presets/4294967295?pin=${PIN}&maxItems=8" 2>/dev/null)
        log "LIST_GET_NEXT presets (après) -> $AFTER"
        say "  presets après ${node}" "$(printf '%s' "$AFTER" | status_of)"
        NL=$(curl -s -m 8 "${BASE}/LIST_GET_NEXT/netRemote.nav.list/4294967295?pin=${PIN}&maxItems=5" 2>/dev/null)
        log "LIST_GET_NEXT nav.list -> $NL"
        say "  nav.list après le même nœud" "$(printf '%s' "$NL" | status_of)"
    done
    # La source DAB+ est celle où des préréglages existent forcément : dernière
    # tentative, sur cette source seule, sans rien écrire d'autre.
    PSTATE=$(read_ok netRemote.sys.power)
    if [ "$PSTATE" = "1" ]; then
        for k in $KEYS; do
            sb=$(get netRemote.sys.mode)
            [ "$(printf '%s' "$sb" | value_of)" = "$k" ] || continue
            sleep 3
            DABL=$(curl -s -m 8 "${BASE}/LIST_GET_NEXT/netRemote.nav.presets/4294967295?pin=${PIN}&maxItems=8" 2>/dev/null)
            log "LIST_GET_NEXT presets (source courante $k) -> $DABL"
            say "  presets, source ${k} active" "$(printf '%s' "$DABL" | status_of)"
        done
    fi
    if [ "$P_BASE" != "1" ]; then
        body=$(setnode netRemote.sys.power 0); log "SET power=0 (état de départ rendu) -> $body"
        say "  alimentation rendue à son état de départ (veille)" "$(read_ok netRemote.sys.power)"
    fi
else
    say "  expérience nav" "non autorisée (ajouter --allow-nav)"
fi

# ------------------------------------------------------------ SET/netRemote.sys.power
echo "--- power (extinction / rallumage) ---"
if [ "$ALLOW_POWER" = "1" ] && [ "$P_BASE" = "1" ]; then
    body=$(setnode netRemote.sys.power 0); log "SET power=0 -> $body"
    T=0; OFF="?"
    while [ "$T" -lt 40 ]; do
        sleep 2; T=$((T + 2))
        P=$(read_ok netRemote.sys.power)
        if [ "$P" = "0" ]; then OFF="$T"; break; fi
    done
    say "  éteinte après (s)" "${OFF}"
    [ "$OFF" = "?" ] && say "  extinction constatée par une lecture power=0" "FAIL"

    START=$(date +%s)
    body=$(setnode netRemote.sys.power 1); log "SET power=1 -> $body"
    T=0; ON="?"
    while [ "$T" -lt 120 ]; do
        sleep 3; T=$((T + 3))
        P=$(read_ok netRemote.sys.power)
        if [ "$P" = "1" ]; then ON="$T"; break; fi
    done
    say "  rallumée après (s)" "${ON}"
    check "SET power suivi d'un rallumage constaté" "$([ "$ON" != "?" ] && echo ok || echo ko)"

    # Le redémarrage peut avoir repris une autre station, un autre volume, un
    # autre muet : on rend ce qu'on a lu, et on le dit si ce n'était pas nécessaire.
    for pair in "netRemote.sys.mode:$MODE_BASE" "netRemote.sys.audio.volume:$VOL_BASE" "netRemote.sys.audio.mute:$MUTE_BASE"; do
        node="${pair%%:*}"; want="${pair##*:}"
        now=$(read_ok "$node")
        if [ -n "$want" ] && [ "$now" != "$want" ]; then
            body=$(setnode "$node" "$want"); log "SET $node=$want (rétabli après power) -> $body"
            sleep 0.5
            again=$(read_ok "$node")
            check "  ${node} rendu à ${want}" "$([ "$again" = "$want" ] && echo ok || echo ko)"
        fi
    done
else
    say "  SET power" "non autorisé (ajouter --allow-power, et radio déjà allumée)"
fi

# ------------------------------------------------------------------------ bilan ---
echo "=== bilan ${IP} : ${PASS} OK, ${FAIL} FAIL sur ${SCORED} vérifications ==="
echo "journal brut (PIN masqué) : ${LOG}"
[ "$SCORED" -gt 0 ] || exit 1
[ "$FAIL" -eq 0 ] || exit 1
