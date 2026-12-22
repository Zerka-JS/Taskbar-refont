import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Services.UPower
import Quickshell.Wayland

// Le menu Démarrer, les icônes cachées, les réglages rapides, le calendrier et le clic droit.
PanelWindow {
    id: menus
    required property var avis        // le serveur de notifications
    readonly property bool ouvert: Etat.menu !== ""
    visible: ouvert || fondu.running
    anchors { left: true; right: true; top: true; bottom: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.namespace: "menus"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: ouvert ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    // Un clic sur la barre doit atteindre la barre, pour passer d'un menu à l'autre.
    mask: Region { width: menus.ouvert ? menus.width : 0; height: menus.height - Etat.hauteurBarre }
    // niri floute vraiment ce qui est derrière cette zone.
    BackgroundEffect.blurRegion: Region {
        readonly property Item m: menus.ouvert ? menus.montre : null
        x: m?.x ?? 0; y: m?.y ?? 0; width: m?.width ?? 0; height: m?.height ?? 0; radius: 14
    }

    readonly property real bas: height - Etat.hauteurBarre - 10
    property Item montre: null
    property string dernier: ""
    readonly property var parNom: ({ demarrer, cache, rapides, agenda, icone })
    Connections {
        target: Etat
        function onMenuChanged() {
            if (!Etat.menu) return
            menus.dernier = Etat.menu; menus.montre = menus.parNom[Etat.menu]
            chercher.text = ""; if (Etat.menu === "demarrer") chercher.forceActiveFocus(); else clavier.forceActiveFocus()
        }
    }
    Timer { id: fondu; interval: 120; running: false }
    onOuvertChanged: if (!ouvert) fondu.restart()
    Item { id: clavier; focus: true; Keys.onEscapePressed: Etat.menu = "" }
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onPressed: Etat.menu = "" }

    component Panneau: Rectangle {
        property string nom
        readonly property bool ici: menus.ouvert && Etat.menu === nom
        default property alias dedans: contenu.data
        property alias marge: contenu.anchors.margins
        radius: 14; color: "#b81b3036"; border { width: 1; color: "#26ffffff" }
        opacity: ici ? 1 : 0; visible: opacity > 0; scale: ici ? 1 : .92
        Behavior on opacity { NumberAnimation { duration: 100 } }
        Behavior on scale { NumberAnimation { duration: 100; easing.type: Easing.OutCubic } }
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }
        Item { id: contenu; anchors { fill: parent; margins: 18 } }
    }
    component Texte: Text { color: "#fff"; font { family: "Inter"; pixelSize: 14 } }
    component Bouton: MouseArea {
        id: bouton
        property string texte
        property string signe
        property bool actif: false
        property bool dessous: false     // le texte sous le bouton, comme dans Windows
        property real rayon: 8
        hoverEnabled: true
        Accessible.role: Accessible.Button; Accessible.name: texte
        implicitWidth: ligne.implicitWidth + 24; implicitHeight: 36
        Rectangle {
            width: parent.width; height: bouton.dessous ? 44 : parent.height; radius: bouton.rayon
            color: bouton.actif ? "#7fd0cf" : bouton.dessous ? (bouton.containsMouse ? "#33ffffff" : "#1fffffff") : bouton.containsMouse ? "#1fffffff" : "transparent"
            Image {
                visible: bouton.dessous; anchors.centerIn: parent; width: 19; height: 19; source: bouton.dessous ? bouton.signe : ""
                sourceSize: Qt.size(38, 38); layer.enabled: bouton.actif; layer.effect: MultiEffect { colorization: 1; colorizationColor: "#07211f" }
            }
        }
        Texte {
            id: ligne; text: bouton.texte; font.pixelSize: bouton.dessous ? 12 : 14; elide: Text.ElideRight
            x: bouton.dessous ? 0 : 12; width: bouton.dessous ? parent.width : Math.min(implicitWidth, parent.width - 24)
            horizontalAlignment: bouton.dessous ? Text.AlignHCenter : Text.AlignLeft
            y: bouton.dessous ? 49 : (parent.height - height) / 2
        }
    }

    /* ---- Démarrer ---- */
    Panneau {
        id: demarrer
        nom: "demarrer"
        width: 560; height: Math.min(menus.bas - 16, 138 + 98 * Math.max(3, Math.min(5, Math.ceil(Etat.toutes.length / 5))))
        x: (menus.width - width) / 2; y: menus.bas - height
        transformOrigin: Item.Bottom
        Rectangle {
            width: parent.width; height: 38; radius: 19; color: "#33000000"; border { width: 1; color: chercher.activeFocus ? "#7fd0cf" : "#33ffffff" }
            TextInput {
                id: chercher
                anchors { fill: parent; leftMargin: 16; rightMargin: 16 } verticalAlignment: TextInput.AlignVCenter
                color: "#fff"; font { family: "Inter"; pixelSize: 14 } clip: true; selectByMouse: true; selectionColor: Etat.accent
                Accessible.name: "Chercher une application"
                Keys.onEscapePressed: Etat.menu = ""
                Keys.onReturnPressed: grille.lancer(grille.currentIndex)
                Keys.onEnterPressed: grille.lancer(grille.currentIndex)
                Keys.onDownPressed: grille.moveCurrentIndexDown()
                Keys.onUpPressed: grille.moveCurrentIndexUp()
                Keys.onRightPressed: grille.moveCurrentIndexRight()
                Keys.onLeftPressed: grille.moveCurrentIndexLeft()
            }
            Texte { visible: !chercher.text; text: "Chercher une application"; color: "#c9d8d9"; x: 16; anchors.verticalCenter: parent.verticalCenter }
        }
        GridView {
            id: grille
            readonly property string demande: chercher.text.trim().toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "")
            readonly property var liste: Etat.toutes.filter(e => [Etat.nom(e.id), e.name, e.genericName, ...e.keywords].join(" ").toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "").includes(demande))
            function lancer(i) { const e = liste[i]; if (e) { Etat.lancer(e.id); Etat.menu = "" } }
            anchors { fill: parent; topMargin: 54; bottomMargin: 48 }
            clip: true; cellWidth: width / 5; cellHeight: 98; boundsBehavior: Flickable.StopAtBounds
            model: ScriptModel { values: grille.liste; objectProp: "id" }
            onListeChanged: currentIndex = 0
            delegate: MouseArea {
                id: case_
                required property var modelData
                required property int index
                width: grille.cellWidth; height: grille.cellHeight; hoverEnabled: true
                Accessible.role: Accessible.Button; Accessible.name: Etat.nom(modelData.id)
                onClicked: grille.lancer(index)
                Rectangle { anchors { fill: parent; margins: 3 } radius: 8; color: "#1fffffff"; visible: parent.containsMouse || (grille.demande !== "" && grille.currentIndex === parent.index) }
                Image { source: Etat.icone(case_.modelData.id); width: 40; height: 40; sourceSize: Qt.size(80, 80); mipmap: true; asynchronous: true; anchors.horizontalCenter: parent.horizontalCenter; y: 13 }
                Texte { text: Etat.nom(case_.modelData.id); font.pixelSize: 12; width: parent.width - 14; x: 7; y: 60; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight }
            }
        }
        Texte { visible: grille.count === 0; anchors.centerIn: grille; text: "Aucune application ne porte ce nom."; color: "#c9d8d9" }
        Texte { text: Quickshell.env("USER") ?? ""; anchors { left: parent.left; leftMargin: 6; bottom: parent.bottom; bottomMargin: 9 } }
        Bouton { texte: "Fermer Ubuntu"; anchors { right: parent.right; bottom: parent.bottom } onClicked: Etat.niri("quit", "--skip-confirmation") }
    }

    /* ---- Icônes cachées ---- */
    Panneau {
        id: cache
        nom: "cache"
        readonly property var liste: SystemTray.items.values
        marge: 10
        width: liste.length ? Math.min(4, liste.length) * 44 + 20 : 250; height: liste.length ? Math.ceil(liste.length / 4) * 44 + 20 : 64
        x: Math.max(8, Math.min(menus.width - width - 8, Etat.menuX - width / 2)); y: menus.bas - height
        transformOrigin: Item.Bottom
        Texte { visible: !cache.liste.length; anchors { fill: parent } verticalAlignment: Text.AlignVCenter; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; color: "#c9d8d9"; font.pixelSize: 13; text: "Aucune application en arrière-plan." }
        Grid {
            columns: 4
            Repeater {
                model: SystemTray.items
                delegate: MouseArea {
                    id: jeton
                    required property var modelData
                    width: 44; height: 44; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                    Accessible.role: Accessible.Button; Accessible.name: modelData.tooltipTitle || modelData.title || modelData.id
                    onClicked: e => {
                        if (e.button === Qt.MiddleButton) modelData.secondaryActivate()
                        else if (modelData.hasMenu && (e.button === Qt.RightButton || modelData.onlyMenu)) { const p = mapToItem(null, e.x, e.y); modelData.display(menus, p.x, p.y) }
                        else { modelData.activate(); Etat.menu = "" }
                    }
                    Rectangle { anchors { fill: parent; margins: 2 } radius: 6; color: "#1fffffff"; visible: parent.containsMouse }
                    Image { anchors.centerIn: parent; width: 20; height: 20; source: jeton.modelData.icon; sourceSize: Qt.size(40, 40) }
                }
            }
        }
    }

    /* ---- Réglages rapides ---- */
    Panneau {
        id: rapides
        nom: "rapides"
        readonly property var pile: UPower.displayDevice?.isLaptopBattery ? UPower.displayDevice : null
        width: 330; height: rapideCol.height + 36; x: menus.width - width - 8; y: menus.bas - height
        transformOrigin: Item.BottomRight
        Column {
            id: rapideCol
            width: parent.width; spacing: 14
            Row {
                spacing: 8
                Repeater {
                    model: [
                        { t: "Mode sombre", s: "zone-lune", a: () => Etat.r("sombre"), f: () => Etat.sombre(!Etat.r("sombre")) },
                        { t: "Dock masqué", s: "zone-cacher", a: () => Etat.cache, f: () => Etat.regler("dockSize.autoHide", Etat.cache ? "never" : "always") },
                        { t: "Vue d'ensemble", s: "zone-vue", a: () => false, f: () => { Etat.menu = ""; Etat.niri("open-overview") } }
                    ]
                    delegate: Bouton {
                        required property var modelData
                        width: (rapideCol.width - 16) / 3; height: 66; dessous: true
                        texte: modelData.t; signe: "icones/" + modelData.s + ".svg"; actif: modelData.a(); onClicked: modelData.f()
                    }
                }
            }
            Row {
                spacing: 12; visible: Etat.volume >= 0
                MouseArea {
                    width: 28; height: 28; anchors.verticalCenter: parent.verticalCenter; onClicked: Etat.coupe(!Etat.muet)
                    Accessible.role: Accessible.Button; Accessible.name: Etat.muet ? "Remettre le son" : "Couper le son"
                    Image { anchors.centerIn: parent; width: 19; height: 19; sourceSize: Qt.size(38, 38); source: Etat.muet ? "icones/zone-muet.svg" : "icones/zone-son.svg" }
                }
                Curseur { width: rapideCol.width - 40; valeur: Etat.volume; teinte: "#7fd0cf"; rail: "#33ffffff"; nom: "Volume"; onBouge: v => Etat.regleVolume(v) }
            }
            Texte { visible: Etat.volume < 0; text: "Aucune sortie audio détectée."; color: "#c9d8d9"; font.pixelSize: 13 }
            Texte { visible: rapides.pile !== null; font.pixelSize: 13; text: rapides.pile ? "Batterie : " + Math.round(rapides.pile.percentage * 100) + " %" : "" }
        }
    }

    /* ---- Calendrier et notifications ---- */
    Panneau {
        id: agenda
        nom: "agenda"
        property int ecart: 0          // mois affiché, compté depuis le mois en cours
        readonly property date jour: Etat.horloge.date
        readonly property date debut: new Date(jour.getFullYear(), jour.getMonth() + ecart, 1)
        readonly property int premier: Etat.fr.firstDayOfWeek % 7
        readonly property int vide: (debut.getDay() - premier + 7) % 7
        readonly property int nb: new Date(debut.getFullYear(), debut.getMonth() + 1, 0).getDate()
        onIciChanged: if (ici) ecart = 0
        function maj(t) { return t.charAt(0).toUpperCase() + t.slice(1) }
        width: 274; height: agendaCol.height + 36; x: menus.width - width - 8; y: menus.bas - height
        transformOrigin: Item.BottomRight
        Column {
            id: agendaCol
            width: parent.width; spacing: 10
            Repeater {
                model: ScriptModel { values: [...menus.avis.trackedNotifications.values].slice(-4) }
                delegate: Rectangle {
                    id: ligneAvis
                    required property var modelData
                    width: agendaCol.width; height: avisTexte.height + 18; radius: 8; color: "#1fffffff"
                    Column {
                        id: avisTexte; x: 10; y: 9; width: parent.width - 44
                        Texte { width: parent.width; text: ligneAvis.modelData.summary; font { pixelSize: 13; weight: Font.DemiBold } elide: Text.ElideRight }
                        Texte { width: parent.width; text: ligneAvis.modelData.body; visible: text; textFormat: Text.PlainText; font.pixelSize: 12; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight; color: "#c9d8d9" }
                    }
                    Bouton { texte: "×"; width: 30; height: 30; anchors { right: parent.right; top: parent.top; margins: 3 } onClicked: ligneAvis.modelData.dismiss() }
                }
            }
            Item {
                width: parent.width; height: 30
                Texte { anchors.verticalCenter: parent.verticalCenter; font.weight: Font.DemiBold; text: agenda.maj(agenda.ecart ? agenda.debut.toLocaleDateString(Etat.fr, "MMMM yyyy") : agenda.jour.toLocaleDateString(Etat.fr, "dddd d MMMM yyyy")); width: parent.width - 60; fontSizeMode: Text.HorizontalFit; minimumPixelSize: 11 }
                Bouton { texte: "‹"; width: 28; height: 30; anchors.right: apres.left; onClicked: agenda.ecart--; Accessible.name: "Mois précédent" }
                Bouton { id: apres; texte: "›"; width: 28; height: 30; anchors.right: parent.right; onClicked: agenda.ecart++; Accessible.name: "Mois suivant" }
            }
            Grid {
                columns: 7
                Repeater {
                    model: 7
                    delegate: Texte { required property int index; width: 34; height: 30; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; font.weight: Font.DemiBold; color: "#c9d8d9"; text: Etat.fr.dayName((index + agenda.premier) % 7, Locale.NarrowFormat) }
                }
                Repeater {
                    model: agenda.vide + agenda.nb
                    delegate: Rectangle {
                        required property int index
                        readonly property int d: index - agenda.vide + 1
                        readonly property bool auj: agenda.ecart === 0 && d === agenda.jour.getDate()
                        width: 34; height: 34; radius: 17; color: auj ? Etat.accent : "transparent"
                        Texte { anchors.centerIn: parent; text: parent.d > 0 ? parent.d : ""; color: parent.auj ? "#2a0d05" : "#fff"; font { weight: parent.auj ? Font.Bold : Font.Normal; features: { "tnum": 1 } } }
                    }
                }
            }
        }
    }

    /* ---- Clic droit sur une icône ---- */
    Panneau {
        id: icone
        nom: "icone"
        readonly property string c: Etat.menuCle
        readonly property bool vraie: !(c in Etat.speciales) && Etat.appli(c) !== null
        readonly property var fenetres: Etat.ouvertes[c] ?? []
        readonly property bool epinglee: Etat.r("epingles").includes(c)
        readonly property var lignes: {
            const l = fenetres.map(f => ({ t: f.title || Etat.nom(c), f: () => f.activate() }))
            if (c === "demarrer") l.push({ t: "Vue d'ensemble", f: () => Etat.niri("open-overview") }, { t: "Raccourcis clavier", f: () => Etat.niri("show-hotkey-overlay") }, { t: "Fermer Ubuntu", f: () => Etat.niri("quit", "--skip-confirmation") })
            else if (c === "parametres") l.push({ t: "Ouvrir les paramètres", f: () => Etat.parametres = true })
            else if (c === "corbeille") l.push({ t: "Ouvrir la corbeille", f: () => Quickshell.execDetached(["nautilus", "--new-window", "trash:///"]) })
            if (vraie) {
                l.push({ t: fenetres.length ? "Nouvelle fenêtre" : "Ouvrir", f: () => Etat.lancer(c), trait: fenetres.length > 0 })
                l.push({ t: epinglee ? "Retirer du Dock" : "Garder dans le Dock", f: () => Etat.epingler(c, !epinglee) })
            }
            if (fenetres.length) l.push({ t: fenetres.length > 1 ? "Fermer les " + fenetres.length + " fenêtres" : "Fermer la fenêtre", f: () => fenetres.forEach(f => f.close()) })
            return l
        }
        marge: 6
        width: 240; height: iconeCol.height + 12
        x: Math.max(8, Math.min(menus.width - width - 8, Etat.menuX - width / 2)); y: menus.bas - height
        transformOrigin: Item.Bottom
        Column {
            id: iconeCol
            width: parent.width
            Repeater {
                model: icone.lignes
                delegate: Column {
                    id: ligneIcone
                    required property var modelData
                    width: iconeCol.width
                    Item { visible: ligneIcone.modelData.trait ?? false; width: parent.width; height: 9; Rectangle { width: parent.width - 16; height: 1; color: "#26ffffff"; anchors.centerIn: parent } }
                    Bouton { width: parent.width; height: 34; texte: ligneIcone.modelData.t; onClicked: { const f = ligneIcone.modelData.f; Etat.menu = ""; f() } }
                }
            }
        }
    }
}
