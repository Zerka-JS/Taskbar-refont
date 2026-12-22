import QtQuick

// Le fond d'écran, cadré comme « couvrir », calé en bas pour les fonds dessinés.
Item {
    id: racine
    property real ecranL: width
    property real ecranH: height
    readonly property real dessinL: Math.max(ecranL, ecranH * 1.6)
    Image {
        visible: Etat.dessine
        source: Etat.dessine ? Etat.fond : ""
        width: racine.dessinL; height: width / 1.6
        x: (racine.ecranL - width) / 2; y: racine.height - height
        sourceSize: Qt.size(width, height)
        asynchronous: true
    }
    Image {
        visible: !Etat.dessine
        source: Etat.dessine ? "" : Etat.fond
        width: racine.ecranL; height: racine.ecranH; y: racine.height - height
        sourceSize.width: width
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
    }
}
