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
#   sh tools/debug/hifi-control-check.sh <ip> <pin> [--allow-sources] [--allow-power] [--allow-nav]
# Sortie : une ligne "attendu … : OK|FAIL" par vérification, un bilan, exit 1 si
# rien n'a répondu, si un état n'est pas rendu, ou si aucune vérification n'a pu
# être menée.

set -u

IP="${1:-}"
PIN="${2:-}"
ALLOW_SOURCES=0
ALLOW_POWER=0
ALLOW_NAV=0
for arg in "$@"; do
    case "$arg" in
        --allow-sources) ALLOW_SOURCES=1 ;;
        --allow-power)   ALLOW_POWER=1 ;;
        --allow-nav)     ALLOW_NAV=1 ;;
    esac
done
[ -n "$IP" ] || { echo "usage: $0 <ip> <pin> [--allow-sources] [--allow-power] [--allow-nav]"; exit 2; }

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
