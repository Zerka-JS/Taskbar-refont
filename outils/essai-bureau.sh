#!/bin/bash
# Contrôle le bureau niri depuis l'intérieur d'Ubuntu, une fois ouvert : essai-bureau.sh <dossier des captures>
# Lancé par essai.ps1, sur la machine jetable du workflow.
export PATH=/usr/lib/taskbar-refont:$PATH XDG_RUNTIME_DIR=/run/user/$(id -u)
export DBUS_SESSION_BUS_ADDRESS=unix:path=$XDG_RUNTIME_DIR/bus
captures=$1 echecs=0
journal=~/.local/state/taskbar-refont/ubuntu-niri.log
verifier() {   # texte, commande…
    local quoi=$1; shift
    if "$@" >/dev/null 2>&1; then echo "  OK     $quoi"; else echo "::error::$quoi"; echecs=$((echecs + 1)); fi
}
attendre() {   # secondes, commande… : vrai dès que la commande réussit
    local fin=$((SECONDS + $1)); shift
    while [ $SECONDS -lt $fin ]; do "$@" >/dev/null 2>&1 && return 0; sleep .5; done
    return 1
}
capturer() { niri msg action screenshot-screen --path "$HOME/$1.png"; sleep 2; cp "$HOME/$1.png" "$captures/"; }
fenetre() { niri msg windows | grep -q "App ID: \"$1\""; }
couche() { niri msg layers | grep -q "\"$1\""; }
prise() { NIRI_SOCKET=$(ls "$XDG_RUNTIME_DIR"/niri*.sock | head -n 1); export NIRI_SOCKET; [ -S "$NIRI_SOCKET" ]; }

verifier 'niri est ouvert' attendre 60 prise
verifier 'le Dock est affiché' attendre 30 couche dock
verifier 'le fond d'\''écran est affiché' couche fond
sleep 3
echo "  Écran : $(niri msg outputs | grep -E 'Current mode|Scale' | tr -s ' ' | paste -sd,)"
echo "  Clavier : $(tail -n 1 ~/.config/taskbar-refont/clavier.kdl)"
echo "  Dossier X11 : $(stat -c '%U %a' /tmp/.X11-unix)"
echo "  Langue : $LANG, compte : $(whoami), dossiers : $(ls ~ | paste -sd' ')"
echo "  Son : $(PULSE_SERVER=unix:/mnt/wslg/PulseServer pactl get-sink-volume @DEFAULT_SINK@ 2>&1 | head -n 1)"
capturer niri-1-bureau

# essai.ps1 tape alors ces touches côté Windows, comme une personne.
echo 'TOUCHES Alt+Espace'
verifier 'Alt+Espace, tapé dans Windows, ouvre le menu Démarrer' attendre 8 couche menus
quickshell ipc -p /usr/share/taskbar-refont/dock call menu ouvrir ''

niri msg action spawn -- nautilus --new-window
niri msg action spawn -- foot
verifier 'les fichiers s'\''ouvrent dans le bureau' attendre 30 fenetre org.gnome.Nautilus
verifier 'le terminal s'\''ouvre dans le bureau' attendre 15 fenetre foot
sleep 2
capturer niri-2-fenetres
quickshell ipc -p /usr/share/taskbar-refont/dock call menu ouvrir demarrer; sleep 1.5
capturer niri-3-demarrer
quickshell ipc -p /usr/share/taskbar-refont/dock call menu ouvrir demarrer
niri msg action spawn -- epiphany https://ubuntu.com
verifier 'le navigateur s'\''ouvre dans le bureau' attendre 40 fenetre org.gnome.Epiphany
sleep 6
capturer niri-4-navigateur
sudo -n apt-get install -y -q --no-install-recommends x11-apps >/dev/null 2>&1
niri msg action spawn -- xclock
verifier 'un vieux programme X11 s'\''ouvre dans le bureau' attendre 20 fenetre XClock

niri msg action quit --skip-confirmation
ferme() { ! pgrep -x niri; }
verifier 'le bureau se ferme' attendre 15 ferme
echo '::group::Journal du bureau'
sed 's/\x1b\[[0-9;]*m//g' "$journal" | grep -vE 'portal|dconf|GVFS|Tracker|upower' | tail -n 80 | cut -c1-300
echo '::endgroup::'
exit $((echecs > 0))
