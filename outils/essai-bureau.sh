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
taille() { niri msg outputs | sed -n 's/.*Current mode: \([0-9x]*\).*/\1/p'; }
taille_autre() { [ "$(taille)" != "$plein" ]; }
taille_pleine() { [ "$(taille)" = "$plein" ]; }
vue() { niri msg overview-state | grep -q 'is open'; }
prise() {   # la prise porte le nom de l'écran de niri : niri.wayland-1.507.sock
    NIRI_SOCKET=$(ls "$XDG_RUNTIME_DIR"/niri*.sock | head -n 1)
    WAYLAND_DISPLAY=$(basename "$NIRI_SOCKET" | cut -d. -f2)
    export NIRI_SOCKET WAYLAND_DISPLAY
    [ -S "$NIRI_SOCKET" ]
}
menu() { quickshell ipc -p /usr/share/taskbar-refont/dock call menu ouvrir "$1"; }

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
echo 'TOUCHES T'
verifier 'Alt+T ouvre un terminal' attendre 15 fenetre foot
echo 'TOUCHES O'
verifier 'Alt+O ouvre la vue d'\''ensemble' attendre 8 vue
niri msg action close-overview
echo 'TOUCHES D'
verifier 'Alt+D ouvre le menu Démarrer' attendre 8 couche menus
menu ''
plein=$(taille)
echo 'TOUCHES F11'
verifier 'Alt+F11 passe Ubuntu dans une fenêtre' attendre 10 taille_autre
echo "  En fenêtre : $(taille)"
echo 'TOUCHES F11'
verifier 'Alt+F11 revient au plein écran' attendre 10 taille_pleine

niri msg action spawn -- nautilus --new-window
verifier 'les fichiers s'\''ouvrent dans le bureau' attendre 30 fenetre org.gnome.Nautilus
sleep 2
capturer niri-2-fenetres
menu demarrer
verifier 'le menu Démarrer s'\''ouvre' attendre 8 couche menus
sleep 1
capturer niri-3-demarrer
echo 'MONTRER'; sleep 4   # essai.ps1 photographie l'écran de Windows, avec le bureau ouvert
menu ''
niri msg action spawn -- epiphany https://ubuntu.com
verifier 'le navigateur s'\''ouvre dans le bureau' attendre 40 fenetre org.gnome.Epiphany
sleep 6
capturer niri-4-navigateur
sudo -n apt-get install -y -q --no-install-recommends x11-apps >/dev/null 2>&1
niri msg action spawn -- xclock
verifier 'un vieux programme X11 s'\''ouvre dans le bureau' attendre 20 fenetre XClock

ferme() { ! pgrep -x niri; }
echo 'TOUCHES E'   # niri demande de confirmer avec Entrée
sleep 2; capturer niri-5-fermer
echo 'TOUCHES Entree'
verifier 'Alt+Maj+E puis Entrée ferme le bureau' attendre 15 ferme
ferme || niri msg action quit --skip-confirmation
echo '::group::Journal du bureau'
sed 's/\x1b\[[0-9;]*m//g' "$journal" | grep -vE 'portal|dconf|GVFS|Tracker|upower' | tail -n 80 | cut -c1-300
echo '::endgroup::'
exit $((echecs > 0))
