#!/bin/bash
# hifi-transport-check.sh — sonde d'ECRITURE sur le nœud de transport d'un
# appareil Frontier Silicon (API fsapi) : ce que vaut chaque valeur de
# `netRemote.play.control`, et ce que l'appareil répond sur
# `play.status`, `play.caps` et `play.position` quand on la lui demande.
#
# Chantier docs/work/page-hifi/, tâche T38 (la barre de lecture des sources à
# playlist : CD, USB).
#
# POURQUOI UNE SONDE PLUTOT QU'UNE TABLE : `netRemote.play.control` existe sur
# les deux postes du mainteneur (mesuré le 31 décembre, en mode radio comme avec
# un CD), mais c'est un `u8` **numérique** : ses valeurs sont un enum dont aucun
# document lu ici ne donne la table, et le JavaScript que l'appareil sert
# (`/web/common-1.0.3.js`) ne le nomme même pas. Écrire « la valeur 1 est
# Lecture » sans l'avoir vu serait exactement ce que ce chantier s'interdit :
# une table inventée, envoyée sur du matériel réel. Cette sonde rend donc la
# table **observable** : elle écrit une valeur, relit l'état, et laisse le
# mainteneur juger ce que le poste a fait.
#
# ATTENTION, comme hifi-control-check.sh : CELLE-CI CHANGE L'ÉTAT D'UN APPAREIL
# RÉEL — elle pilote le lecteur (lecture, pause, arrêt, piste suivante…). Elle
# n'est lancée par AUCUNE CI, et elle ne s'adresse qu'à un poste dont le
# mainteneur a donné l'autorisation, devant lui autant que possible : seule une
# oreille confirme qu'une valeur « passe à la piste suivante » plutôt qu'elle ne
# remet la même au début.
#
# Le PIN n'est jamais affiché : toute réponse est journalisée après filtrage.
#
# Usage :
#   sh tools/debug/hifi-transport-check.sh <ip> <pin> [--values "0 1 2 ..."] [--hold <s>]
#
# Sortie : une ligne par valeur — la réponse du SET, puis l'état relu —, un
# bilan, exit 1 si l'appareil n'a répondu à rien (une sonde muette ne prouve
# rien) ou si aucune valeur n'a été acceptée (le poste n'a pas de transport par
# ce nœud, et la barre ne peut pas s'écrire dessus).

set -u

IP="${1:-}"
PIN="${2:-}"
VALUES="0 1 2 3 4 5 6 7"
HOLD=3
PREV=""
for arg in "$@"; do
    case "$PREV" in
        --values) VALUES="$arg" ;;
        --hold)   HOLD="$arg" ;;
    esac
    PREV="$arg"
done
[ -n "$IP" ] || { echo "usage: $0 <ip> <pin> [--values \"0 1 2 ...\"] [--hold <s>]"; exit 2; }

LOG="/tmp/hifi-transport-${IP}.log"
: > "$LOG"

# Le PIN retiré de tout ce qui est écrit.
log() { printf '%s\n' "$*" | sed "s/pin=${PIN}/pin=***/g" >> "$LOG"; }

BASE=$(curl -s -m 6 "http://${IP}/device" 2>/dev/null \
       | sed -n 's:.*<webfsapi>\(.*\)</webfsapi>.*:\1:p')
[ -n "$BASE" ] || { echo "endpoint fsapi ABSENT sur ${IP} : la sonde refuse de conclure"; exit 1; }
echo "endpoint : ${BASE}"

get() {
    curl -s -m 8 "${BASE}/GET/$1?pin=${PIN}" 2>/dev/null | tr -d '\n'
}

set_node() {
    curl -s -m 8 "${BASE}/SET/$1?pin=${PIN}&value=$2" 2>/dev/null | tr -d '\n'
}

# statut=<FS_...> valeur=<texte entre balises de type>
status_of() { printf '%s' "$1" | sed -n 's:.*<status>\([A-Z0-9_]*\)</status>.*:\1:p'; }
value_of() { printf '%s' "$1" | sed -n 's:.*<value><[a-z0-9_]*>\([^<]*\)<.*:\1:p'; }

# `play.status` est un nœud **u8** : ce que l'appareil dit de son lecteur est la
# VALEUR qu'il rend, pas le `<status>` de la réponse (celui-ci ne dit que « la
# lecture a réussi » — mesuré le 31 décembre, il répond FS_OK y compris quand le
# lecteur est arrêté, d'où une première version de cette sonde qui imprimait
# FS_OK partout et ne distinguait rien).
read_state() {
    st=$(value_of "$(get netRemote.play.status)")
    ctl=$(value_of "$(get netRemote.play.control)")
    pos=$(value_of "$(get netRemote.play.position)")
    nm=$(value_of "$(get netRemote.play.info.name)")
    tx=$(value_of "$(get netRemote.play.info.text)")
    printf 'status=%-12s control=%-4s position=%-8s name="%s" text="%s"' \
           "${st:-rien}" "${ctl:-?}" "${pos:-?}" "${nm}" "${tx}"
}

echo "--- avant : la source et l'état du lecteur ---"
MODE=$(value_of "$(get netRemote.sys.mode)")
CAPS=$(value_of "$(get netRemote.play.caps)")
BEFORE=$(read_state)
CTRL_BEFORE=$(printf '%s' "$BEFORE" | sed -n 's:.*control=\([^ ]*\).*:\1:p')
echo "mode=${MODE:-?} caps=${CAPS:-?}"
echo "$BEFORE"
log "mode=${MODE:-?} caps=${CAPS:-?}"
log "avant : $BEFORE"

# Les bits de caps sont la seule indication que l'appareil donne de ce que la
# SOURCE peut faire. Leur sens n'est pas connu ici : ils sont imprimés pour que
# la table des valeurs soit confrontée à eux, pas pour être interprétés.
if [ -n "$CAPS" ]; then
    BITS=""
    for b in 0 1 2 3 4 5 6 7 8 9 10 11 12; do
        [ $(( CAPS >> b & 1 )) -eq 1 ] && BITS="$BITS $b"
    done
    echo "caps ${CAPS} = bits${BITS}"
fi

ASKED=0
ACCEPTED=0
MOVED=0
CHANGED=""

echo "--- une écriture, puis l'état relu ${HOLD} s après ---"
for v in $VALUES; do
    ASKED=$((ASKED + 1))
    ans=$(set_node netRemote.play.control "$v")
    st=$(status_of "$ans")
    [ "$st" = "FS_OK" ] && ACCEPTED=$((ACCEPTED + 1))
    sleep "$HOLD"
    after=$(read_state)
    if [ "$after" != "$BEFORE" ]; then
        MOVED=$((MOVED + 1))
        CHANGED="$CHANGED $v"
    fi
    printf 'valeur %-3s SET=%-18s %s\n' "$v" "${st:-rien}" "$after"
    log "SET netRemote.play.control value=$v -> $ans"
    log "apres $v : $after"
done

echo "--- rendu de l'état lu avant ---"
if [ -n "$CTRL_BEFORE" ] && [ "$CTRL_BEFORE" != "?" ]; then
    back=$(status_of "$(set_node netRemote.play.control "$CTRL_BEFORE")")
    sleep 2
    echo "control=$CTRL_BEFORE -> ${back:-rien} ; $(read_state)"
    log "retabli control=$CTRL_BEFORE -> $back"
fi

echo "--- bilan ---"
echo "valeurs tentées : $ASKED · acceptées : $ACCEPTED · ayant changé l'état relu : $MOVED ($CHANGED)"
echo "journal : $LOG (PIN filtré)"
if [ "$ASKED" -eq 0 ]; then
    echo "aucune valeur tentée : la sonde n'a rien appris"
    exit 1
fi
if [ "$ACCEPTED" -eq 0 ]; then
    echo "aucune valeur acceptée : ce poste ne se pilote pas par netRemote.play.control"
    exit 1
fi
