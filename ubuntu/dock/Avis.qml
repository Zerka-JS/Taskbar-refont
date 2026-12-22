import QtQuick
import Quickshell
import Quickshell.Wayland

// Les notifications, en bas à droite comme dans Windows.
PanelWindow {
    id: avis
    required property var serveur
    property var recents: []
    function montrer(n) { recents = [...recents.filter(a => a.id !== n.id), { id: n.id, titre: n.summary, texte: n.body, nom: n.appName }].slice(-3) }
    function oublier(id) { recents = recents.filter(a => a.id !== id) }
    visible: recents.length > 0
    anchors { right: true; bottom: true }
    margins { right: 8; bottom: 10 }
    implicitWidth: 340; implicitHeight: Math.max(1, col.height)
    color: "transparent"
    WlrLayershell.namespace: "avis"
    WlrLayershell.layer: WlrLayer.Overlay
    BackgroundEffect.blurRegion: Region { item: col; radius: 14 }
    Column {
        id: col
        width: parent.width
        Repeater {
            model: ScriptModel { values: avis.recents; objectProp: "id" }
            delegate: Rectangle {
                id: carte
                required property var modelData
                width: col.width; height: textes.height + 28; radius: 14; color: "#b81b3036"; border { width: 1; color: "#26ffffff" }
                Timer { running: true; interval: 6000; onTriggered: avis.oublier(carte.modelData.id) }
                Column {
                    id: textes; x: 18; y: 14; width: parent.width - 36; spacing: 3
                    Text { width: parent.width; text: carte.modelData.nom; visible: text; color: "#c9d8d9"; elide: Text.ElideRight; font { family: "Inter"; pixelSize: 12 } }
                    Text { width: parent.width; text: carte.modelData.titre; color: "#fff"; elide: Text.ElideRight; font { family: "Inter"; pixelSize: 14; weight: Font.DemiBold } }
                    Text { width: parent.width; text: carte.modelData.texte; visible: text; textFormat: Text.PlainText; color: "#fff"; wrapMode: Text.Wrap; maximumLineCount: 3; elide: Text.ElideRight; font { family: "Inter"; pixelSize: 13 } }
                }
                MouseArea { anchors.fill: parent; onClicked: avis.oublier(carte.modelData.id) }
            }
        }
    }
}
