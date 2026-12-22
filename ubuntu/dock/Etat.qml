pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Ce que toutes les fenêtres du Dock partagent : réglages, applications, menu ouvert.
Singleton {
    id: etat

    /* ---- Réglages : ceux de Windows au départ, puis les choix faits ici ---- */
    readonly property string fichier: Quickshell.env("HOME") + "/.config/taskbar-refont/reglages.json"
    readonly property var depart: lire(origine.text())
    property var choix: lire(perso.text())
    readonly property var ici: ({
        "fond": "jour", "sombre": false,
        "epingles": ["org.gnome.Nautilus", "org.gnome.Epiphany", "org.gnome.Loupe", "org.gnome.TextEditor", "org.gnome.Calculator", "foot"]
    })
    function lire(t) { try { return JSON.parse(t) || {} } catch (e) { return {} } }
    function r(cle) { return cle in choix ? choix[cle] : cle in depart ? depart[cle] : ici[cle] }
    function regler(cle, valeur) {
        const c = Object.assign({}, choix), d = cle in depart ? depart[cle] : ici[cle]
        if (JSON.stringify(valeur) === JSON.stringify(d)) delete c[cle]; else c[cle] = valeur
        choix = c; ecrire.restart()
    }
    function remettre() { const e = choix.epingles; choix = e ? { epingles: e } : {}; ecrire.restart(); apparence() }
    Timer { id: ecrire; interval: 300; onTriggered: perso.setText(JSON.stringify(etat.choix, null, 2) + "\n") }
    FileView { id: origine; path: Quickshell.shellPath("reglages-windhawk.json"); blockLoading: true }
    FileView { id: perso; path: etat.fichier; blockLoading: true; printErrors: false; atomicWrites: true }

    readonly property bool clair: r("dockColor.background") !== "dark"
    readonly property color marque: clair ? "#c70d0d0d" : "#99e6e6e6"
    readonly property color accent: "#f0684a"
    readonly property bool cache: r("dockSize.autoHide") !== "never"
    // Le fond « jour » suit le mode sombre ; une photo choisie reste en place.
    readonly property string fondNom: r("fond")
    readonly property bool dessine: fondNom === "jour" || fondNom === "nuit"
    readonly property url fond: dessine ? Qt.resolvedUrl("fonds/" + fondNom + ".svg") : fondNom
    function sombre(oui) {
        regler("sombre", oui); regler("dockColor.background", oui ? "dark" : "light")
        if (dessine) regler("fond", oui ? "nuit" : "jour")
        apparence()
    }
    function apparence() {
        Quickshell.execDetached(["gsettings", "set", "org.gnome.desktop.interface", "color-scheme", r("sombre") ? "prefer-dark" : "default"])
    }

    /* ---- Applications ---- */
    readonly property var dessins: ({
        "org.gnome.Nautilus": "explorateur", "org.gnome.Epiphany": "navigateur", "org.gnome.Loupe": "photos",
        "org.gnome.TextEditor": "notes", "org.gnome.Calculator": "calculatrice", "foot": "terminal"
    })
    readonly property var toutes: DesktopEntries.applications.values
        .filter(e => !e.noDisplay && !/^(foot-server|footclient|org\.quickshell|qt6?-|assistant|designer|linguist|niri$)/.test(e.id))
        .sort((a, b) => nom(a.id).localeCompare(nom(b.id)))
    property var noms: ({})
    Process {
        running: true; command: ["sh", Quickshell.shellPath("noms.sh")]
        stdout: StdioCollector { onStreamFinished: { const n = {}; for (const l of text.trim().split("\n")) { const [id, nom] = l.split("\t"); n[id] = nom } etat.noms = n } }
    }
    function appli(id) { toutes; return DesktopEntries.byId(id) }
    // Une clé par application ouverte, pour réunir ses fenêtres sous une seule icône.
    function cle(fenetre) {
        const e = DesktopEntries.heuristicLookup(fenetre.appId) ?? toutes.find(a => a.command[0]?.split("/").pop() === fenetre.appId)
        return e ? e.id : fenetre.appId
    }
    readonly property var fenetres: ToplevelManager.toplevels.values.filter(t => !/^org\.quickshell/.test(t.appId))
    readonly property var ouvertes: {
        const o = {}
        for (const f of fenetres) { const c = cle(f); (o[c] = o[c] || []).push(f) }
        return o
    }
    readonly property var rangee: {
        const e = r("epingles").filter(id => appli(id))
        return ["demarrer", ...e, ...Object.keys(ouvertes).filter(c => !e.includes(c) && c !== "parametres"), "parametres", "corbeille"]
    }
    readonly property var speciales: ({ demarrer: "Démarrer", parametres: "Paramètres", corbeille: "Corbeille" })
    function nom(c) { return speciales[c] ?? noms[c] ?? (c === "foot" ? "Terminal" : undefined) ?? DesktopEntries.byId(c)?.name ?? c }
    function icone(c) {
        const d = dessins[c] ?? (c in speciales ? c : null)
        return d ? Qt.resolvedUrl("icones/" + d + ".svg") : Quickshell.iconPath(appli(c)?.icon ?? c, "application-x-executable")
    }
    function lancer(c) {
        const e = appli(c); if (!e) return
        if (e.runInTerminal) Quickshell.execDetached({ command: ["foot", ...e.command], workingDirectory: Quickshell.env("HOME") })
        else Quickshell.execDetached({ command: e.command, workingDirectory: e.workingDirectory || Quickshell.env("HOME") })
    }
    function epingler(c, oui) { const e = r("epingles").filter(i => i !== c); regler("epingles", oui ? [...e, c] : e) }
    function niri(...action) { Quickshell.execDetached(["niri", "msg", "action", ...action]) }

    /* ---- Menus ---- */
    property string menu: ""      // demarrer, cache, rapides, agenda, icone, "" si tout est fermé
    property string menuCle: ""   // l'icône visée par le menu du clic droit
    property real menuX: 0
    property bool parametres: false
    property real hauteurBarre: 80
    function ouvrir(nom, x, c) {
        if (menu === nom && menuCle === (c ?? "")) { menu = ""; return }
        menuX = x ?? 0; menuCle = c ?? ""; menu = nom
    }

    /* ---- Son : celui de Windows, à travers WSLg ---- */
    property real volume: -1
    property bool muet: false
    function regleVolume(v) { volume = v; Quickshell.execDetached(["pactl", "set-sink-volume", "@DEFAULT_SINK@", Math.round(v * 100) + "%"]) }
    function coupe(oui) { muet = oui; Quickshell.execDetached(["pactl", "set-sink-mute", "@DEFAULT_SINK@", oui ? "1" : "0"]) }
    Process {
        id: son; running: true
        command: ["sh", "-c", "LC_ALL=C pactl get-sink-volume @DEFAULT_SINK@ && LC_ALL=C pactl get-sink-mute @DEFAULT_SINK@"]
        stdout: StdioCollector {
            onStreamFinished: { const v = text.match(/(\d+)%/); etat.volume = v ? Math.min(1, v[1] / 100) : -1; etat.muet = /Mute: yes/.test(text) }
        }
    }
    onMenuChanged: if (menu === "rapides") son.running = true

    readonly property SystemClock horloge: SystemClock { precision: SystemClock.Minutes }
    readonly property var fr: Qt.locale()
}
