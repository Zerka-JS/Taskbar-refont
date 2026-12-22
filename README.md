# Taskbar-refont

La barre des tâches de Windows 11 transformée en Dock façon macOS, en Liquid Glass, en gardant le logo Windows, la flèche, les icônes de droite et l'heure.

![Aperçu du rendu](apercu.jpg)

Le même installateur propose aussi, si tu veux, [un Ubuntu avec le bureau niri](#ubuntu-avec-niri) et le même Dock, à ouvrir depuis Windows.

C'est la vraie barre de Windows qui est restylée, pas une imitation posée par-dessus : applications épinglées, clic droit, glisser-déposer et notifications continuent de marcher. Le travail est fait par le mod [MacOS Style Dock](https://windhawk.net/mods/macos-style-dock) de Zach Vaughn, chargé par [Windhawk](https://windhawk.net/). Ce dépôt fournit les réglages adaptés et un aperçu pour les ajuster.

| Fichier | Rôle |
| --- | --- |
| `installateur/` | Le code de l'installateur en un clic |
| `reglages-windhawk.json` | Les réglages, appliqués par l'installateur ou à coller dans Windhawk |
| `ubuntu/` | Le bureau niri et son Dock pour Ubuntu |
| `apercu.html` | L'aperçu interactif : à ouvrir dans Edge ou Chrome, avec un bouton pour copier tes propres réglages |

## Avant de commencer

- Il faut Windows 11 24H2 ou 25H2 (`Win+R`, puis `winver`). Windows 10 et les versions Insider ne sont pas pris en charge.
- La barre doit être en bas, centrée, à sa taille normale. Désactive les autres outils qui la modifient (ExplorerPatcher, StartAllBack, autres mods Windhawk).
- Smart App Control bloque les mods Windhawk s'il est activé.

## Installation en un clic

1. Télécharge [Installer-Taskbar-refont.exe](https://github.com/Zerka-JS/Taskbar-refont/releases/latest/download/Installer-Taskbar-refont.exe).
2. Ouvre-le et clique sur **Installer**.

Windows peut afficher « Windows a protégé votre ordinateur », car le programme n'est pas signé (un certificat est payant). Clique sur **Informations complémentaires**, puis sur **Exécuter quand même**.

L'installateur :

- installe Windhawk 1.7.3 s'il n'y est pas, puis le mod MacOS Style Dock 1.2.7, téléchargés depuis leurs sites officiels et refusés si leur empreinte n'est pas la bonne ;
- applique les réglages de ce dépôt ;
- centre la barre, et masque Recherche et Vue des tâches.

**Pour revenir en arrière**, relance-le et clique sur **Retirer**. Il remet ces trois réglages de Windows comme avant, et désinstalle Windhawk si c'est lui qui l'avait installé et que tu n'y as pas ajouté d'autres mods. Si tu avais déjà le mod, tu retrouves tes réglages. Seul l'ordre des applications épinglées peut rester modifié, car l'Explorateur de fichiers est placé en premier.

## Ubuntu avec niri

Un vrai Ubuntu 26.04 qui s'ouvre en plein écran depuis Windows, avec le bureau [niri](https://github.com/niri-wm/niri) (les fenêtres se rangent côte à côte et défilent) et le Dock en Liquid Glass.

![Le bureau niri avec le Dock](ubuntu/bureau.jpg)

Le Dock garde le logo Windows, la flèche avec les icônes cachées, le son et l'heure. Les icônes grossissent au survol, le clic droit et les menus marchent, et la fenêtre **Paramètres** du Dock règle l'apparence, le fond d'écran, la taille et le verre.

### L'installer

1. Ouvre l'installateur et clique sur **Ubuntu avec niri…**, puis sur **Installer**. Il faut environ 700 Mo de téléchargement et 6 Go libres.
2. S'il te demande de redémarrer, c'est qu'il vient d'activer WSL, la partie de Windows qui fait tourner Linux. Redémarre, relance-le et recommence l'étape 1.
3. Clique sur **Ouvrir**, ou plus tard sur le raccourci **Ubuntu niri** du bureau ou du menu Démarrer.

Il s'installe à côté de Windows, dans sa propre distribution WSL nommée `Ubuntu-niri`. Tes autres distributions ne sont pas touchées.

Si l'installateur dit que la virtualisation est désactivée, active-la dans le BIOS du PC (« Intel VT-x », « AMD-V » ou « SVM »).

### S'en servir

Windows garde la touche Windows pour lui : dans niri, c'est **Alt** qui la remplace.

| Raccourci | Effet |
| --- | --- |
| `Alt+D` | Menu Démarrer |
| `Alt+O` | Voir toutes les fenêtres |
| `Alt+←` / `Alt+→` | Passer d'une fenêtre à l'autre |
| `Alt+Maj+←` / `Alt+Maj+→` | Déplacer la fenêtre |
| `Alt+R`, `Alt+F` | Changer la largeur, prendre toute la largeur |
| `Alt+V` | Rendre la fenêtre libre, ou la ranger |
| `Alt+Q` | Fermer la fenêtre |
| `Alt+F11` | Mettre Ubuntu dans une fenêtre, ou en plein écran |
| `Alt+Maj+E`, puis `Entrée` | Fermer Ubuntu |

- Pour ajouter un programme, ouvre le terminal : `sudo apt install gimp`, par exemple. Il apparaît ensuite dans le menu Démarrer du Dock.
- Tes fichiers Windows sont dans la colonne de gauche de l'explorateur de fichiers. Depuis Windows, ceux d'Ubuntu sont dans **Linux > Ubuntu-niri**.
- Pour changer niri lui-même, copie `/usr/share/taskbar-refont/niri/config.kdl` dans `~/.config/niri/`.

### À savoir

- niri ne réduit pas les fenêtres. Cliquer sur l'icône de l'application active passe à sa fenêtre suivante, ou revient à la fenêtre d'avant.
- Le verre du Dock courbe le fond d'écran, mais pas une fenêtre libre que tu glisserais derrière. Les menus, eux, floutent bien les fenêtres.
- Le compte Ubuntu porte ton nom Windows et n'a pas de mot de passe : `sudo` ne demande rien. WSL donne déjà les droits complets sur cet Ubuntu à ton compte Windows.
- **Mettre à jour**, dans l'installateur, remplace le bureau et garde tes fichiers. **Retirer** efface cet Ubuntu avec tout ce que tu y as enregistré, après une confirmation. WSL reste installé.

### D'où ça vient

L'image d'Ubuntu vient de [releases.ubuntu.com](https://releases.ubuntu.com/26.04.1/) et elle est refusée si son empreinte n'est pas la bonne. Le reste vient des serveurs d'Ubuntu, sauf trois programmes qui n'y sont pas. Le workflow les compile depuis leurs sources officielles, à une version précise :

| Programme | Version | Licence |
| --- | --- | --- |
| [niri](https://github.com/niri-wm/niri), avec [une petite modification](ubuntu/niri/plein-ecran.patch) pour le plein écran | 26.04 | GPL-3.0 |
| [Quickshell](https://github.com/quickshell-mirror/quickshell), qui affiche le Dock | 0.3.2 | LGPL-3.0 |
| [xwayland-satellite](https://github.com/Supreeeme/xwayland-satellite), pour les programmes X11 | 0.8.3 | MPL-2.0 |

## Installation à la main

1. Installe Windhawk depuis [windhawk.net](https://windhawk.net/), ou avec `winget install RamenSoftware.Windhawk`.
2. Dans Windhawk, ouvre **Explorer**, cherche **MacOS Style Dock** et installe-le.
3. Sur la page du mod, ouvre l'onglet **Avancé**. Dans **Paramètres du mod**, remplace tout le texte par le contenu de `reglages-windhawk.json`, puis clique sur **Sauvegarder**.
4. Pour un résultat plus net, masque Recherche, Vue des tâches et Widgets dans les paramètres de la barre des tâches de Windows.

Colle toujours le fichier entier : Windhawk remplace tous les réglages d'un coup, et un réglage absent compte comme zéro. Pour revenir en arrière, désactive le mod dans Windhawk.

## Thème clair ou sombre

Le verre de droite est plus beau avec le thème sombre de Windows, celui de l'aperçu. En thème clair, l'heure et les icônes sont noires : le mod éclaircit alors le verre pour qu'elles restent lisibles, ce qui le rend gris sur un fond d'écran foncé. Pour changer seulement la barre et le menu Démarrer : **Paramètres > Personnalisation > Couleurs > Personnalisé**, puis **Sombre** pour le mode Windows.

## Ce qui change par rapport au mod d'origine

| Réglage | Mod d'origine | Ici |
| --- | --- | --- |
| Logo Windows | Masqué | Visible, avec le logo de Windows |
| Flèche, icônes et heure | Cachées dans le coin de l'écran | Toujours visibles, dans le même verre |
| Verre | Dépoli | Liquid Glass, qui courbe ce qui est derrière |
| Reflets du bord | En haut et en bas, légers | Sur les quatre côtés, plus marqués |
| Fenêtre agrandie | La barre se cache | La barre reste visible |
| Aperçu des fenêtres au survol | Non | Oui, comme sous Windows |
| Point sous les applications | Neutre | Couleur d'accent pour l'application active, orange si elle demande ton attention |
| Coin en bas à gauche | Ouvre la Vue des tâches | Désactivé |
| Lisibilité à droite | Limite de luminosité à 80 | 50, pour lire l'heure sur tous les fonds |

Le menu Démarrer s'ouvre au centre de l'écran. Pour le laisser à sa place habituelle, désactive **Control Start Menu** dans les paramètres du mod.

## Limites du Liquid Glass

- La barre n'apparaît pas dans les captures, enregistrements et partages d'écran. `Win+Ctrl+Maj+G` fige le verre et la rend visible ; refais-le pour revenir.
- Le verre suit l'écran avec une ou deux images de retard.
- En cas de souci, `Win+Ctrl+Maj+K` coupe le Liquid Glass tout de suite.

Si ces limites te gênent, mets **Edge Style** sur **Off** : tu gardes la même barre en verre dépoli.

## Build

À chaque envoi sur `main`, le workflow [Build](https://github.com/Zerka-JS/Taskbar-refont/actions/workflows/build.yml) :

- vérifie que les réglages sont complets et compatibles avec la dernière version du mod, puis fabrique le paquet `taskbar-refont` (réglages, aperçu et guide) ;
- compile le bureau d'Ubuntu, et le garde en réserve tant que ses sources ne changent pas ;
- fabrique l'installateur et l'essaie sur Windows : il l'installe, contrôle la barre, redémarre l'Explorateur, puis retire tout. Il fait de même avec Ubuntu, ouvre le bureau niri et y lance des programmes. Les captures d'écran sont dans `captures-en-un-clic` et `captures-ubuntu`.

Le bouton **Run workflow** le relance à la main. Avec un numéro de version, il publie aussi l'installateur dans les [Releases](https://github.com/Zerka-JS/Taskbar-refont/releases), si tous les essais ont réussi. Pour passer à une version plus récente de Windhawk ou du mod, change ensemble la version et l'empreinte dans `installateur/Installation.cs`. Pour l'image d'Ubuntu, c'est dans `installateur/Ubuntu.cs`, et pour niri, Quickshell et xwayland-satellite, dans `ubuntu/paquet.sh`.

Si tu modifies `reglages-windhawk.json`, reporte le changement dans `apercu.html` (entre `/*REGLAGES*/` et `/*FIN*/`), sinon le build échoue.

## État des vérifications

L'installateur, le Dock et le retour en arrière sont essayés à chaque build sur Windows Server 2025, qui a la même barre des tâches que Windows 11 24H2 (build 26100). L'aperçu a été testé dans Chromium. Rien n'a encore été essayé sur un PC de tous les jours, ni sur Windows 11 25H2.

Ubuntu avec niri est essayé au même endroit : installation, ouverture depuis l'installateur et par le raccourci, touches `Alt+T`, `Alt+O`, `Alt+D`, `Alt+F11` et `Alt+Maj+E`, navigateur, programme X11, mise à jour et retrait. Pas encore essayé :

- un PC où WSL n'est pas déjà activé, donc l'étape du redémarrage ;
- une vraie carte graphique (l'essai dessine avec le processeur) et plusieurs écrans ;
- un clavier autre qu'américain : la disposition est lue dans Windows, mais l'AZERTY n'a pas été tapé pour de vrai ;
- le son entendu dans des haut-parleurs, et le Dock de Windows en même temps que le bureau d'Ubuntu.

## Licence

Le bureau d'Ubuntu (`ubuntu/`) est sous GPL-3.0. Les licences des programmes qu'il contient sont [plus haut](#doù-ça-vient).

`apercu.html` reprend la géométrie et l'optique du mod MacOS Style Dock : il est distribué, comme lui, sous [GPL-3.0](https://www.gnu.org/licenses/gpl-3.0.html). Les icônes et le fond d'écran de l'aperçu sont des dessins originaux.
