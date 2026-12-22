import QtQuick
import Quickshell
import Quickshell.Io

// La fenêtre « Paramètres » : les mêmes réglages que l'aperçu et que Windhawk.
FloatingWindow {
    id: fen
    visible: Etat.parametres
    onVisibleChanged: if (!visible) Etat.parametres = false
    title: "Paramètres du Dock"
    implicitWidth: 520; implicitHeight: 620
    minimumSize: Qt.size(420, 420)
    readonly property bool nuit: Etat.r("sombre")
    readonly property color encre: nuit ? "#f2f5f5" : "#1d2b2e"
    readonly property color doux: nuit ? "#a9babc" : "#55676a"
    readonly property color champ: nuit ? "#26343a" : "#e4ecea"
    readonly property color fort: nuit ? "#7fd0cf" : "#0b5b66"
    readonly property color surfort: nuit ? "#07211f" : "#ffffff"
    color: nuit ? "#162227" : "#fbfbf8"

    component Texte: Text { color: fen.encre; font { family: "Inter"; pixelSize: 15 } }
    component Choix: Column {
        id: choix
        property string nom
        property var options       // [[valeur, texte], …]
        property var valeur
        signal pris(var v)
        width: parent.width; spacing: 7
        Texte { text: choix.nom; font.weight: Font.DemiBold }
        Rectangle {
            width: parent.width; height: 44; radius: 10; color: fen.champ
            Row {
                anchors { fill: parent; margins: 4 }
                Repeater {
                    model: choix.options
                    delegate: MouseArea {
                        id: option
                        required property var modelData
                        readonly property bool choisi: choix.valeur === modelData[0]
                        width: parent.width / choix.options.length; height: 36
                        Accessible.role: Accessible.RadioButton; Accessible.name: modelData[1]
                        onClicked: choix.pris(modelData[0])
                        Rectangle { anchors.fill: parent; radius: 7; color: option.choisi ? fen.fort : "transparent" }
                        Texte { anchors.centerIn: parent; text: option.modelData[1]; font { pixelSize: 14; weight: option.choisi ? Font.DemiBold : Font.Normal } color: option.choisi ? fen.surfort : fen.encre }
                    }
                }
            }
        }
    }
    component Reglage: Column {
        id: reglage
        property string nom
        property string cle
        property int min: 0
        property int max: 100
        width: parent.width
        Item {
            width: parent.width; height: 20
            Texte { text: reglage.nom; font.weight: Font.DemiBold }
            Texte { anchors.right: parent.right; text: Etat.r(reglage.cle); color: fen.doux; font.features: { "tnum": 1 } }
        }
        Curseur {
            width: parent.width; nom: reglage.nom; teinte: fen.fort; rail: fen.champ
            valeur: (Etat.r(reglage.cle) - reglage.min) / (reglage.max - reglage.min)
            onBouge: v => Etat.regler(reglage.cle, Math.round(reglage.min + v * (reglage.max - reglage.min)))
        }
    }
    Process {
        id: photo
        command: ["zenity", "--file-selection", "--title=Choisir un fond d'écran", "--file-filter=Images | *.jpg *.jpeg *.png *.webp *.svg"]
        stdout: StdioCollector { onStreamFinished: { const f = text.trim(); if (f) Etat.regler("fond", "file://" + f.split("/").map(encodeURIComponent).join("/")) } }
    }

    Flickable {
        anchors.fill: parent; contentHeight: col.height + 56; boundsBehavior: Flickable.StopAtBounds
        Column {
            id: col
            x: 28; y: 28; width: parent.width - 56; spacing: 20
            Choix { nom: "Apparence"; options: [[false, "Claire"], [true, "Sombre"]]; valeur: Etat.r("sombre"); onPris: v => Etat.sombre(v) }
            Choix {
                nom: "Fond d'écran"; options: [["jour", "Jour"], ["nuit", "Nuit"], ["photo", "Une photo…"]]
                valeur: Etat.dessine ? Etat.fondNom : "photo"
                onPris: v => { if (v === "photo") photo.running = true; else Etat.regler("fond", v) }
            }
            Choix { nom: "Matière"; options: [["lens", "Liquid Glass"], ["off", "Verre dépoli"]]; valeur: Etat.r("liquidGlass.edgeStyle"); onPris: v => Etat.regler("liquidGlass.edgeStyle", v) }
            Choix { nom: "Dock"; options: [["never", "Toujours visible"], ["always", "Masqué"]]; valeur: Etat.cache ? "always" : "never"; onPris: v => Etat.regler("dockSize.autoHide", v) }
            Reglage { nom: "Taille"; cle: "dockSize.size"; min: 30; max: 100 }
            Reglage { nom: "Grossissement au survol"; cle: "dockSize.magnification" }
            Reglage { nom: "Opacité"; cle: "dockColor.opacity"; max: 70 }
            Reglage { nom: "Déformation du bord"; cle: "liquidGlass.edgeStrength"; max: 150 }
            MouseArea {
                width: remettre.width + 40; height: 44; Accessible.role: Accessible.Button; Accessible.name: remettre.text; onClicked: Etat.remettre()
                Rectangle { anchors.fill: parent; radius: 10; color: "transparent"; border { width: 1; color: fen.doux } }
                Texte { id: remettre; anchors.centerIn: parent; text: "Remettre comme au départ"; font.weight: Font.DemiBold }
            }
        }
    }
}
