#!/bin/bash
# Fabrique bureau-niri.deb, à lancer en root dans un Ubuntu 26.04 : paquet.sh <dossier de sortie>
# niri, Quickshell et xwayland-satellite n'existent pas dans Ubuntu 26.04 : ils sont compilés ici
# depuis leurs sources officielles, à une version précise.
set -euo pipefail
ici=$(cd "$(dirname "$0")" && pwd)
sortie=$(mkdir -p "$1" && cd "$1" && pwd)
travail=${TRAVAIL:-/var/tmp/bureau-niri}
version=1.0
export DEBIAN_FRONTEND=noninteractive LANG=C.UTF-8

# nom, dépôt, étiquette, commit attendu
sources() {
    echo niri https://github.com/niri-wm/niri v26.04 8ed0da44d974c32c6877d2f4630c314da0717ecb
    echo quickshell https://github.com/quickshell-mirror/quickshell v0.3.2 4f508be500dea6e5732cc3d50382a0048b17e7b1
    echo xwayland-satellite https://github.com/Supreeeme/xwayland-satellite v0.8.3 b83eab900644e4c7c77982ce3d44cb490f0c5e1d
}

outils() {
    apt-get update -q
    apt-get install -y -q --no-install-recommends ca-certificates git build-essential clang cmake ninja-build pkg-config \
        rustc cargo dpkg-dev libudev-dev libgbm-dev libxkbcommon-dev libegl1-mesa-dev libwayland-dev libinput-dev libdbus-1-dev \
        libsystemd-dev libseat-dev libpipewire-0.3-dev libpango1.0-dev libdisplay-info-dev libxcb1-dev libxcb-cursor-dev \
        qt6-base-dev qt6-base-private-dev qt6-declarative-dev qt6-declarative-private-dev qt6-shadertools-dev qt6-svg-dev \
        qt6-wayland-dev wayland-protocols spirv-tools libcli11-dev libjemalloc-dev libdrm-dev libpipewire-0.3-dev
}

chercher() {
    mkdir -p "$travail"
    sources | while read -r nom depot etiquette commit; do
        [ -d "$travail/$nom" ] || git -c advice.detachedHead=false clone -q --depth 1 -b "$etiquette" "$depot" "$travail/$nom"
        [ "$(git -C "$travail/$nom" rev-parse HEAD)" = "$commit" ] || { echo "$nom : le commit de $etiquette a changé." >&2; exit 1; }
    done
    git -C "$travail/niri" diff --quiet && git -C "$travail/niri" apply "$ici/niri/plein-ecran.patch"
    return 0
}

compiler_niri() { cd "$travail/niri" && NIRI_BUILD_COMMIT=8ed0da4 cargo build --release --locked; }
compiler_satellite() { cd "$travail/xwayland-satellite" && cargo build --release --locked; }
compiler_quickshell() {
    cd "$travail/quickshell"
    cmake -GNinja -B build -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr -DDISTRIBUTOR="Taskbar refont" \
        -DCRASH_HANDLER=OFF -DX11=OFF -DI3=OFF -DHYPRLAND=OFF -DSERVICE_PAM=OFF -DSERVICE_POLKIT=OFF -DSERVICE_GREETD=OFF
    cmake --build build
}

emballer() {
    local r=$travail/paquet
    rm -rf "$r"
    install -d "$r"/usr/{bin,lib/taskbar-refont,share/{taskbar-refont,applications,doc/bureau-niri,icons/hicolor/scalable/apps}} "$r/DEBIAN"
    strip -o "$r/usr/lib/taskbar-refont/niri" "$travail/niri/target/release/niri"
    strip -o "$r/usr/lib/taskbar-refont/xwayland-satellite" "$travail/xwayland-satellite/target/release/xwayland-satellite"
    strip -o "$r/usr/lib/taskbar-refont/quickshell" "$travail/quickshell/build/src/quickshell"
    install -m 755 "$ici/ubuntu-niri" "$r/usr/bin/"
    install -m 755 "$ici/demarrage" "$r/usr/share/taskbar-refont/"
    cp -rL "$ici/dock" "$ici/niri" "$ici/xdg" "$r/usr/share/taskbar-refont/"
    /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" -o "$r/usr/share/taskbar-refont/dock/verre.frag.qsb" "$ici/dock/verre.frag"
    cp "$ici/niri.desktop" "$r/usr/share/applications/"
    cp "$ici/dock/icones/demarrer.svg" "$r/usr/share/icons/hicolor/scalable/apps/ubuntu-niri.svg"
    {
        printf 'Le Dock, ses réglages et ce paquet : GPL-3.0, https://github.com/Zerka-JS/Taskbar-refont\n'
        printf 'niri : GPL-3.0-or-later, modifié par plein-ecran.patch (dans /usr/share/taskbar-refont/niri)\n'
        printf 'Quickshell : LGPL-3.0-only ou GPL-3.0-only. xwayland-satellite : MPL-2.0\n\nSources exactes :\n'
        sources | while read -r nom depot etiquette commit; do echo "  $nom : $depot, $etiquette ($commit)"; done
    } >"$r/usr/share/doc/bureau-niri/copyright"

    # Les bibliothèques nécessaires, lues dans les programmes eux-mêmes.
    mkdir -p "$travail/debian"; printf 'Source: bureau-niri\n\nPackage: bureau-niri\nArchitecture: amd64\n' >"$travail/debian/control"
    local biblios
    biblios=$(cd "$travail" && dpkg-shlibdeps -O --ignore-missing-info paquet/usr/lib/taskbar-refont/* 2>/dev/null | sed 's/^shlibs:Depends=//')
    cat >"$r/DEBIAN/control" <<CONTROLE
Package: bureau-niri
Version: $version
Architecture: amd64
Maintainer: Taskbar refont <noreply@github.com>
Homepage: https://github.com/Zerka-JS/Taskbar-refont
Depends: $biblios, libwayland-server0, libwayland-client0, libwayland-egl1, libegl1, libgles2, libgl1-mesa-dri, libegl-mesa0, libxcursor1, libxkbcommon-x11-0, dbus-user-session, xdg-user-dirs, gettext-base, xwayland, fonts-inter, adwaita-icon-theme, qml6-module-qtquick, qml6-module-qtquick-window, qml6-module-qtquick-effects, qt6-svg-plugins, qt6-wayland, xdg-desktop-portal-gtk, pulseaudio-utils, zenity, foot, nautilus, gnome-text-editor, gnome-calculator, loupe, epiphany-browser
Section: x11
Priority: optional
Description: Bureau niri avec un Dock en verre, pour WSL
 niri, un Dock en Liquid Glass et leurs réglages, à ouvrir depuis Windows avec « ubuntu-niri ».
CONTROLE
    dpkg-deb --root-owner-group -Zxz --build "$r" "$sortie/bureau-niri.deb"
    dpkg-deb -I "$sortie/bureau-niri.deb" | sed -n 's/^ \(Depends\|Version\|Installed\)/\1/p'
    ls -l "$sortie/bureau-niri.deb"
}

# Sans autre argument, tout est fait ; sinon, seulement les étapes nommées.
shift
for etape in "${@:-tout}"; do
    case $etape in
        tout) outils; chercher; compiler_quickshell; compiler_satellite; compiler_niri; emballer ;;
        *) $etape ;;
    esac
done
