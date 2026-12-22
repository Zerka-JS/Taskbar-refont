import QtQuick

// Une plaque de verre posée sur le fond d'écran.
ShaderEffect {
    required property Item source      // la bande de fond d'écran, déjà dessinée
    property real reference: height    // hauteur du Dock, qui donne l'épaisseur des lumières
    property real rayon: Math.round((height - 2 * marge) * .3)
    property real limite: .8
    property point origine: Qt.point(x, y)

    readonly property real marge: 1
    readonly property bool lentille: Etat.r("liquidGlass.edgeStyle") !== "off"
    readonly property bool sombre: Etat.r("dockColor.background") === "dark"
    readonly property real l: sombre ? .2 : .8
    readonly property vector4d lueurs: Qt.vector4d(Etat.r("dockColor.topGlowOpacity") / 100, Etat.r("dockColor.bottomGlowOpacity") / 100,
                                                   Etat.r("dockColor.leftGlowOpacity") / 100, Etat.r("dockColor.rightGlowOpacity") / 100)
    readonly property vector4d epaisseurs: Qt.vector4d(Etat.r("dockColor.topGlowSize") / 100 * reference, Etat.r("dockColor.bottomGlowSize") / 100 * reference,
                                                       Etat.r("dockColor.leftGlowSize") / 100 * reference, Etat.r("dockColor.rightGlowSize") / 100 * reference)
    readonly property vector4d teinte: Qt.vector4d(l, l, l, Etat.r("dockColor.opacity") / 100)
    readonly property vector2d taille: Qt.vector2d(width, height)
    readonly property vector2d fond: Qt.vector2d(source.width, source.height)
    readonly property real bord: Math.min(Etat.r("liquidGlass.edgeDepth"), (height - 2 * marge) / 4)
    readonly property real force: lentille ? Etat.r("liquidGlass.edgeStrength") / 100 : 0
    readonly property real flou: (lentille ? Etat.r("liquidGlass.blur") : Etat.r("dockColor.blur")) * .6
    readonly property real clair: l + (1 - l) * .7
    readonly property real ligne: .2 + .45 * Math.min(1, Etat.r("dockColor.opacity") / 30)
    readonly property real finesse: Screen.devicePixelRatio

    fragmentShader: "verre.frag.qsb"
}
