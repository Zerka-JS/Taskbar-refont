#!/bin/bash
# Lancé en root dans l'Ubuntu tout neuf par l'installateur Windows : installer.sh <nom> <langue> <dossier Windows>
# Les lignes « ETAPE … » et « ECHEC … » sont montrées dans la fenêtre d'installation. Peut être relancé sans risque.
set -euo pipefail
nom=$1 langue=$2 windows=${3:-}
export DEBIAN_FRONTEND=noninteractive LC_ALL=C.UTF-8
etape() { echo "ETAPE $*"; }
rate() { echo "ECHEC $*"; exit 3; }

# Le nom Windows devient un nom Linux : minuscules, sans accents ni espaces.
nom=$(printf %s "$nom" | iconv -f utf-8 -t ascii//TRANSLIT 2>/dev/null | tr '[:upper:]' '[:lower:]' | tr -cd 'a-z0-9_-' | sed 's/^[^a-z]*//' | cut -c1-31) || true
# Un nom déjà pris par le système ne peut pas servir.
if [ -z "$nom" ] || { getent passwd "$nom" >/dev/null && [ "$(id -u "$nom")" -ne 1000 ]; }; then nom=ubuntu; fi

essayer() {   # le réseau d'un Ubuntu qui vient de naître met parfois un moment à répondre
    local i
    for i in 1 2 3; do "$@" && return 0; sleep $((i * 5)); done
    return 1
}
apt_calme() { apt-get -o APT::Status-Fd=1 -o DPkg::Lock::Timeout=120 -o Acquire::Retries=3 -y -q "$@"; }

etape "Recherche des mises à jour d'Ubuntu…"
# Sans cette option, apt se dit content même quand il n'a rien pu télécharger.
essayer apt_calme -o APT::Update::Error-Mode=any update || rate "Ubuntu n'arrive pas à joindre ses serveurs. Vérifie ta connexion à Internet, ton VPN ou ton pare-feu, puis réessaie."

etape "Installation de niri, du Dock et des applications…"
cp "$(dirname "$0")/bureau-niri.deb" /var/cache/apt/archives/bureau-niri.deb
chmod 644 /var/cache/apt/archives/bureau-niri.deb
essayer apt_calme install --reinstall --no-install-recommends /var/cache/apt/archives/bureau-niri.deb || rate "Ubuntu n'a pas pu installer le bureau niri. Vérifie ta connexion à Internet et la place sur le disque, puis réessaie."
rm -f /var/cache/apt/archives/bureau-niri.deb

etape "Réglage de la langue et du compte…"
case $langue in
    [a-z][a-z]-[A-Z][A-Z]) court=${langue%-*}; locale=${langue/-/_}.UTF-8 ;;
    *) court=en; locale=en_US.UTF-8 ;;
esac
paquets=
for p in "language-pack-$court" "language-pack-gnome-$court"; do
    apt-cache show "$p" >/dev/null 2>&1 && paquets="$paquets $p"
done
# shellcheck disable=SC2086
[ -z "$paquets" ] || essayer apt_calme install --no-install-recommends $paquets
locale -a | grep -qi "^${locale%.UTF-8}\.utf-\?8$" || { localedef -i "${locale%.UTF-8}" -f UTF-8 "$locale" 2>/dev/null || locale=C.UTF-8; }
update-locale LANG="$locale"

if ! getent passwd 1000 >/dev/null; then
    useradd --create-home --uid 1000 --shell /bin/bash --user-group "$nom"
fi
nom=$(getent passwd 1000 | cut -d: -f1)
usermod -aG sudo "$nom"
# Pas de mot de passe à inventer : « wsl -u root » donne de toute façon les droits root à ce compte Windows.
echo "$nom ALL=(ALL) NOPASSWD:ALL" >/etc/sudoers.d/ubuntu-niri
chmod 440 /etc/sudoers.d/ubuntu-niri

maison=$(getent passwd "$nom" | cut -d: -f6)
if [ -n "$windows" ] && dossier=$(wslpath -u "$windows" 2>/dev/null) && [ -d "$dossier" ]; then
    # Tes fichiers Windows, à un clic dans l'explorateur de fichiers.
    install -d -o "$nom" -g "$nom" "$maison/.config" "$maison/.config/gtk-3.0"
    marque="file://$(printf %s "$dossier" | sed 's/%/%25/g; s/ /%20/g') Windows"
    grep -qxF "$marque" "$maison/.config/gtk-3.0/bookmarks" 2>/dev/null || echo "$marque" >>"$maison/.config/gtk-3.0/bookmarks"
    chown "$nom:$nom" "$maison/.config/gtk-3.0/bookmarks"
fi

cat >/etc/wsl.conf <<CONF
[boot]
systemd=true

[user]
default=$nom
CONF
apt-get clean
etape "Ubuntu est prêt."
