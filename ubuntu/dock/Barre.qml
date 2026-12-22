import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Services.UPower
import Quickshell.Wayland

// Le Dock et la zone de droite. Les mesures et les mouvements suivent apercu.html.
PanelWindow {
    id: barre
    anchors { left: true; right: true; bottom: true }
    color: "transparent"
    implicitHeight: Math.ceil(dims.haut + dims.ic * grossir + 52)
    exclusiveZone: Etat.cache ? 0 : dims.haut
    WlrLayershell.namespace: "dock"
    WlrLayershell.layer: WlrLayer.Top

    /* ---- Tailles, comme dans le mod ---- */
    readonly property real grossir: Etat.r("dockSize.magnification") / 100
    readonly property int n: Etat.rangee.length
    readonly property int margeZone: Etat.r("trayColor.padding")
    function tailles(ic) {
        const k = ic / 44, g = Math.round(Etat.r("dockSize.iconSpacing") * k), px = Math.round(Etat.r("dockSize.paddingHorizontal") * k)
        const py = Math.round(Etat.r("dockSize.paddingVertical") * k), v = 1.25 * g, t = {
            ic, g, px, py, pas: ic + g, hd: ic + 2 * py, bas: Math.round(ic / 7), v, div: 2 * v + 1,
            rayon: ic * (1 + Etat.r("dockSize.magnificationRange") / 20) }
        t.l = n * t.pas - g + 2 * px + t.div
        return t
    }
    function largeurMax(t) {   // place que prend le grossissement, au pire
        let m = 0
        for (let e = 0; e < 8; e++) {
            const x = n * t.pas / 2 + e * t.pas / 8; let s = 0
            for (let i = 0; i < n; i++) { const d = Math.abs(x - (i + .5) * t.pas); if (d < t.rayon) s += (Math.cos(d / t.rayon * Math.PI) + 1) / 2 }
            m = Math.max(m, s)
        }
        return grossir * m * t.pas
    }
    // Le Dock rétrécit plutôt que de toucher la zone de droite.
    readonly property var dims: {
        const place = zone.width + 2 * margeZone + 4; let t
        for (let ic = Math.round(44 * Math.pow(2, (Etat.r("dockSize.size") - 60) / 50)); ic >= 24; ic--) {
            t = tailles(ic); if (t.l / 2 + largeurMax(t) / 2 <= width / 2 - place - t.bas) break
        }
        t.x = (width - t.l) / 2; t.haut = Math.max(t.bas + t.hd, 48 + 2 * margeZone - 4)
        return t
    }
    readonly property real haut: height - dims.bas - dims.hd      // le haut du Dock, au repos
    onDimsChanged: { Etat.hauteurBarre = dims.haut; reveiller() }
    function centre(i) { return dims.x + dims.px + i * dims.pas + dims.ic / 2 + (i === n - 1 ? dims.div : 0) }

    /* ---- Mouvement : grossissement, étirement, rebond, masquage ---- */
    property bool tourne: true
    property real cacheY: 0
    property bool ancreG: false
    property real crueMax: 0
    property real crueAvant: 0
    property real glisse: 0
    property real decale: 0
    property real total: 0
    property bool revele: false
    property int vise: -1
    readonly property bool occupe: Etat.menu !== ""
    readonly property real souris: survol.hovered ? survol.point.position.x : -1
    onSourisChanged: reveiller()
    onOccupeChanged: reveiller()
    onReveleChanged: reveiller()
    function reveiller() { tourne = true }
    function image(dt) {
        const a = 1 - Math.exp(-Math.max(dt, .001) / (Math.max(1, Etat.r("dockSize.animationSpeed")) / 3000))
        let fini = true
        const but = Etat.cache && !revele && !occupe ? dims.haut + 2 : 0
        cacheY += (but - cacheY) * Math.min(1, a * .6); if (Math.abs(but - cacheY) < .3) cacheY = but; else fini = false
        const y = survol.point.position.y, sur = souris >= 0 && !occupe && cacheY < 1 && souris > plaque.x && souris < plaque.x + plaque.width
            && y >= haut - (vise >= 0 ? dims.ic * grossir : 0)
        let somme = 0
        for (let i = 0; i < icones.count; i++) {
            const o = icones.itemAt(i); if (!o) continue
            const d = Math.abs(souris - centre(i)), k = sur && d < dims.rayon ? (Math.cos(d / dims.rayon * Math.PI) + 1) / 2 : 0, v = 1 + grossir * k
            o.s += (v - o.s) * a; if (Math.abs(v - o.s) < .001) o.s = v; else fini = false
            somme += (o.s - 1) * dims.pas
        }
        // Le bout le plus loin de la souris reste en place, comme sur un Mac.
        const etait = ancreG, crue = g => g ? crueMax / 2 : somme - crueMax / 2
        if (sur) { ancreG = souris > width / 2; crueMax = Math.max(crueMax, somme) } else crueMax = crueAvant > 0 ? crueMax * somme / crueAvant : somme
        crueAvant = somme; if (ancreG !== etait) glisse += crue(etait) - crue(ancreG)
        glisse *= 1 - a; if (Math.abs(glisse) < .05) glisse = 0; else fini = false
        decale = crue(ancreG) + glisse; total = somme
        let av = 0, cible = -1
        for (let i = 0; i < icones.count; i++) {
            const o = icones.itemAt(i); if (!o) continue
            const e = (o.s - 1) * dims.pas; o.dx = av + e / 2 - decale; av += e
            if (o.sauter(dt)) fini = false
            if (sur && Math.abs(souris - (centre(i) + o.dx)) <= dims.pas * o.s / 2) cible = i
        }
        vise = cible; tourne = !fini
    }
    FrameAnimation { running: barre.tourne; onTriggered: barre.image(Math.min(frameTime, .1)) }

    // La souris n'est prise que sur le Dock et sur la zone de droite.
    mask: Region {
        Region { item: prise }
        Region { item: priseZone }
        Region { item: bordBas }
    }
    Item { id: bordBas; x: plaque.x; width: Etat.cache ? plaque.width : 0; height: 3; y: barre.height - height }
    Item {
        id: prise
        readonly property real plus: barre.vise >= 0 ? barre.dims.ic * barre.grossir : 0
        x: plaque.x; width: plaque.width; y: barre.haut - plus + barre.cacheY; height: barre.height - y
    }
    Item { id: priseZone; x: plaqueZone.x; y: plaqueZone.y; width: plaqueZone.width; height: barre.height - y }
    HoverHandler { id: survol; onHoveredChanged: hovered ? (attente.stop(), barre.revele = true) : attente.restart() }
    Timer { id: attente; interval: 400; onTriggered: barre.revele = false }

    /* ---- Le verre ---- */
    Item {
        id: derriere
        width: barre.width; height: barre.height; clip: true; visible: false; layer.enabled: true
        Fond { width: parent.width; height: parent.height; ecranL: barre.width; ecranH: barre.screen?.height ?? 800 }
    }
    ShaderEffectSource { id: bande; sourceItem: derriere; width: barre.width; height: barre.height; visible: false }
    Verre {
        id: plaque
        source: bande
        x: barre.dims.x - barre.decale - marge; y: barre.haut + barre.cacheY - marge
        width: barre.dims.l + barre.total + 2 * marge; height: barre.dims.hd + 2 * marge
        reference: barre.dims.hd; limite: Etat.r("dockColor.brightnessLimit") / 100
    }
    Verre {
        id: plaqueZone
        source: bande
        x: zone.x - barre.margeZone - marge; y: zone.y - barre.margeZone + 4 - marge
        width: zone.width + 2 * barre.margeZone - 4 + 2 * marge; height: 48 + 2 * (barre.margeZone - 4) + 2 * marge
        reference: barre.dims.hd; limite: Etat.r("trayColor.brightnessLimit") / 100
    }

    /* ---- Les icônes ---- */
    Repeater {
        id: icones
        model: ScriptModel { values: Etat.rangee }
        onCountChanged: barre.reveiller()
        delegate: Item {
            id: icone
            required property string modelData
            required property int index
            property real s: 1
            property real dx: 0
            property real leve: 0
            property real saut: -1       // temps écoulé dans le saut en cours, -1 au repos
            property int sauts: 0
            readonly property var fenetres: Etat.ouvertes[modelData] ?? []
            readonly property bool active: fenetres.some(f => f.activated) || (modelData === "parametres" && Etat.parametres)
            readonly property bool ouverte: fenetres.length > 0 || (modelData === "parametres" && Etat.parametres)

            // Une application qui se lance rebondit jusqu'à ce que sa fenêtre arrive.
            function sauter(dt) {
                if (saut < 0) return false
                const pose = sauts > 0 && (ouverte || sauts >= 5) ? .4 : 1, duree = .6 * Math.sqrt(pose)
                saut += dt; const u = saut / duree
                if (u < 1) leve = Math.max(0, barre.dims.ic * .4 * pose * 4 * u * (1 - u))
                else if (pose < 1) { saut = -1; sauts = 0; leve = 0 }
                else { saut = 0; sauts++ }
                return true
            }
            function rebondir() { if (saut < 0) { saut = 0; sauts = 0; barre.reveiller() } }
            function cliquer() {
                Etat.menu = Etat.menu === "demarrer" ? "" : Etat.menu
                if (modelData === "demarrer") return Etat.ouvrir("demarrer")
                Etat.menu = ""
                if (modelData === "parametres") { Etat.parametres = !Etat.parametres; return }
                if (modelData === "corbeille") { rebondir(); return Quickshell.execDetached(["nautilus", "--new-window", "trash:///"]) }
                if (!fenetres.length) { rebondir(); return Etat.lancer(modelData) }
                const i = fenetres.findIndex(f => f.activated)
                // Déjà devant : fenêtre suivante de l'application, sinon la fenêtre d'avant.
                if (i >= 0 && fenetres.length === 1) Etat.niri("focus-window-previous"); else fenetres[(i + 1) % fenetres.length].activate()
            }

            width: barre.dims.ic; height: barre.dims.ic
            x: barre.centre(index) - width / 2 + dx; y: barre.haut + barre.dims.py + barre.cacheY - leve
            Image {
                anchors.fill: parent
                source: Etat.icone(icone.modelData)
                sourceSize: Qt.size(Math.ceil(barre.dims.ic * (1 + barre.grossir)) * Screen.devicePixelRatio, Math.ceil(barre.dims.ic * (1 + barre.grossir)) * Screen.devicePixelRatio)
                mipmap: true; smooth: true; asynchronous: true
                scale: icone.s; transformOrigin: Item.Bottom
                layer.enabled: clic.pressed; layer.effect: MultiEffect { brightness: -.3 }
            }
            Rectangle {
                visible: icone.ouverte
                width: 4; height: 4; radius: 2
                x: (parent.width - 4) / 2; y: barre.dims.ic + barre.dims.py * .6 - 2 + icone.leve
                color: icone.active ? Etat.accent : Etat.marque
            }
            MouseArea {
                id: clic
                width: barre.dims.pas * icone.s; height: barre.dims.ic * icone.s + barre.dims.py + barre.dims.bas
                x: (parent.width - width) / 2; y: barre.dims.ic * (1 - icone.s)
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                Accessible.role: Accessible.Button; Accessible.name: Etat.nom(icone.modelData)
                onClicked: e => {
                    if (e.button === Qt.RightButton) Etat.ouvrir("icone", icone.x + icone.width / 2, icone.modelData)
                    else if (e.button === Qt.MiddleButton && !(icone.modelData in Etat.speciales)) { icone.rebondir(); Etat.lancer(icone.modelData) }
                    else icone.cliquer()
                }
            }
        }
    }
    Rectangle {   // le trait avant la corbeille
        readonly property int ecart: Math.round(barre.dims.py * .7)
        readonly property var bac: icones.count === barre.n ? icones.itemAt(barre.n - 1) : null
        width: 1; height: barre.dims.hd - 2 * ecart; color: Etat.marque
        x: barre.centre(barre.n - 1) - barre.dims.ic / 2 - barre.dims.v - .5 + (bac ? bac.dx - (bac.s - 1) * barre.dims.pas / 2 : 0)
        y: barre.haut + ecart + barre.cacheY
    }
    Item {   // le nom de l'icône survolée
        id: bulle
        readonly property var o: barre.vise >= 0 && !barre.occupe ? icones.itemAt(barre.vise) : null
        property string texte: ""
        onOChanged: if (o) texte = Etat.nom(o.modelData)
        visible: o !== null
        width: Math.min(260, ecrit.implicitWidth) + 22; height: 30
        x: o ? Math.max(4, Math.min(barre.width - width - 4, o.x + o.width / 2 - width / 2)) : 0
        y: o ? Math.min(o.y + barre.dims.ic * (1 - o.s) - 6, barre.haut - 3) - 38 : 0
        Rectangle { width: 12; height: 12; rotation: 45; x: parent.width / 2 - 6; y: 21; color: fondBulle.color }
        Rectangle { id: fondBulle; anchors.fill: parent; radius: 15; color: Etat.clair ? "#bfbfbf" : "#404040" }
        Text { id: ecrit; x: 11; width: parent.width - 22; elide: Text.ElideRight; anchors.verticalCenter: parent.verticalCenter; text: bulle.texte; color: Etat.clair ? "#0a0a0a" : "#f5f5f5"; font { family: "Inter"; pixelSize: 14 } }
    }

    /* ---- La zone de droite : flèche, son, batterie, horloge ---- */
    component Touche: MouseArea {
        id: touche
        property string menu
        property string nom
        default property alias dedans: ligne.data
        readonly property bool ouverte: menu !== "" && Etat.menu === menu
        width: ligne.width + 12; height: 40; anchors.verticalCenter: parent?.verticalCenter
        hoverEnabled: true
        Accessible.role: Accessible.Button; Accessible.name: nom
        onClicked: Etat.ouvrir(menu, zone.x + x + width / 2)
        Rectangle { anchors.fill: parent; radius: 6; color: "#33ffffff"; visible: touche.containsMouse || touche.ouverte }
        Row { id: ligne; anchors.centerIn: parent; spacing: 9 }
    }
    component Signe: Image {
        width: 17; height: 17; anchors.verticalCenter: parent?.verticalCenter
        sourceSize: Qt.size(17 * Screen.devicePixelRatio, 17 * Screen.devicePixelRatio)
    }
    Item {
        id: zone
        width: rang.width; height: 48
        x: barre.width - barre.margeZone - width; y: barre.height - barre.margeZone - 48 + barre.cacheY
        layer.enabled: true
        layer.effect: MultiEffect { shadowEnabled: true; shadowColor: "#99000000"; shadowBlur: .25; shadowVerticalOffset: 1 }
        Row {
            id: rang
            height: 48
            Touche {
                menu: "cache"; nom: "Afficher les icônes cachées"
                Signe { source: "icones/zone-fleche.svg"; rotation: Etat.menu === "cache" ? 180 : 0; Behavior on rotation { NumberAnimation { duration: 120 } } }
            }
            Touche {
                menu: "rapides"; nom: "Son et réglages rapides"
                Signe { source: "icones/zone-reseau.svg" }
                Signe { source: Etat.muet || Etat.volume === 0 ? "icones/zone-muet.svg" : "icones/zone-son.svg" }
                Signe {
                    source: "icones/zone-pile.svg"; visible: UPower.displayDevice?.isLaptopBattery ?? false
                }
            }
            Touche {
                menu: "agenda"; nom: "Horloge, calendrier et notifications"
                Column {
                    Text { anchors.right: parent.right; text: Etat.horloge.date.toLocaleTimeString(Etat.fr, Locale.ShortFormat); color: "#fff"; font { family: "Inter"; pixelSize: 13; features: { "tnum": 1 } } }
                    Text { anchors.right: parent.right; text: Etat.horloge.date.toLocaleDateString(Etat.fr, Locale.ShortFormat); color: "#fff"; font { family: "Inter"; pixelSize: 13; features: { "tnum": 1 } } }
                }
            }
        }
    }
}
