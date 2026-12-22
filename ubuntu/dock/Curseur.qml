import QtQuick

// Un curseur de 0 à 1.
MouseArea {
    id: curseur
    property real valeur
    property string nom
    property color teinte: "#0b5b66"
    property color rail: "#33000000"
    signal bouge(real v)
    height: 28
    Accessible.role: Accessible.Slider; Accessible.name: nom
    function va(x) { bouge(Math.max(0, Math.min(1, (x - 8) / (width - 16)))) }
    onPressed: e => va(e.x)
    onPositionChanged: e => { if (pressed) va(e.x) }
    onWheel: e => bouge(Math.max(0, Math.min(1, valeur + (e.angleDelta.y > 0 ? .05 : -.05))))
    preventStealing: true
    Rectangle { x: 8; width: parent.width - 16; height: 4; radius: 2; anchors.verticalCenter: parent.verticalCenter; color: curseur.rail }
    Rectangle { x: 8; width: (parent.width - 16) * curseur.valeur; height: 4; radius: 2; anchors.verticalCenter: parent.verticalCenter; color: curseur.teinte }
    Rectangle { width: 16; height: 16; radius: 8; x: (parent.width - 16) * curseur.valeur; anchors.verticalCenter: parent.verticalCenter; color: curseur.teinte; border { width: 2; color: "#fff" } }
}
