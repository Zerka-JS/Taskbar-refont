//@ pragma IconTheme Adwaita
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import Quickshell.Wayland

// Le bureau : fond d'écran, Dock, menus, notifications, paramètres.
ShellRoot {
    PanelWindow {
        id: ecran
        anchors { left: true; right: true; top: true; bottom: true }
        exclusionMode: ExclusionMode.Ignore
        color: "#0b5b66"
        WlrLayershell.namespace: "fond"
        WlrLayershell.layer: WlrLayer.Background
        Fond { anchors.fill: parent }
    }
    Barre {}
    Menus { avis: serveur }
    Avis { id: avis; serveur: serveur }
    Parametres {}
    NotificationServer {
        id: serveur
        bodySupported: true; keepOnReload: true
        onNotification: n => { n.tracked = true; avis.montrer(n) }
    }
    IpcHandler {   // pour les raccourcis de niri
        target: "menu"
        function ouvrir(nom: string): void { Etat.ouvrir(nom, 0) }
        function parametres(): void { Etat.parametres = !Etat.parametres }
    }
    Component.onCompleted: Etat.apparence()
}
