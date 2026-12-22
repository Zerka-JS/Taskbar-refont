# Taskbar-refont

La barre des tâches de Windows 11 transformée en Dock façon macOS, en Liquid Glass, en gardant le logo Windows, la flèche, les icônes de droite et l'heure.

![Aperçu du rendu](apercu.jpg)

C'est la vraie barre de Windows qui est restylée, pas une imitation posée par-dessus : applications épinglées, clic droit, glisser-déposer et notifications continuent de marcher. Le travail est fait par le mod [MacOS Style Dock](https://windhawk.net/mods/macos-style-dock) de Zach Vaughn, chargé par [Windhawk](https://windhawk.net/). Ce dépôt fournit les réglages adaptés et un aperçu pour les ajuster.

| Fichier | Rôle |
| --- | --- |
| `reglages-windhawk.json` | Les réglages à coller dans Windhawk |
| `apercu.html` | L'aperçu interactif : à ouvrir dans Edge ou Chrome, avec un bouton pour copier tes propres réglages |

## Avant de commencer

- Il faut Windows 11 24H2 ou 25H2 (`Win+R`, puis `winver`). Windows 10 et les versions Insider ne sont pas pris en charge.
- La barre doit être en bas, centrée, à sa taille normale. Désactive les autres outils qui la modifient (ExplorerPatcher, StartAllBack, autres mods Windhawk).
- Smart App Control bloque les mods Windhawk s'il est activé.

## Installation

1. Installe Windhawk depuis [windhawk.net](https://windhawk.net/), ou avec `winget install RamenSoftware.Windhawk`.
2. Dans Windhawk, ouvre **Explorer**, cherche **MacOS Style Dock** et installe-le.
3. Sur la page du mod, ouvre l'onglet **Avancé**. Dans **Paramètres du mod**, remplace tout le texte par le contenu de `reglages-windhawk.json`, puis clique sur **Sauvegarder**.
4. Pour un résultat plus net, masque Recherche, Vue des tâches et Widgets dans les paramètres de la barre des tâches de Windows.

Colle toujours le fichier entier : Windhawk remplace tous les réglages d'un coup, et un réglage absent compte comme zéro.

**Pour revenir en arrière**, désactive le mod dans Windhawk : la barre d'origine revient. Seul l'ordre des applications épinglées peut rester modifié, car l'Explorateur de fichiers est placé en premier.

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
| Lisibilité à droite | Limite de luminosité à 80 | 50, pour lire l'heure sur un fond blanc |

Le menu Démarrer s'ouvre au centre de l'écran. Pour le laisser à sa place habituelle, désactive **Control Start Menu** dans les paramètres du mod.

## Limites du Liquid Glass

- La barre n'apparaît pas dans les captures, enregistrements et partages d'écran. `Win+Ctrl+Maj+G` fige le verre et la rend visible ; refais-le pour revenir.
- Le verre suit l'écran avec une ou deux images de retard.
- En cas de souci, `Win+Ctrl+Maj+K` coupe le Liquid Glass tout de suite.

Si ces limites te gênent, mets **Edge Style** sur **Off** : tu gardes la même barre en verre dépoli.

## Build

À chaque envoi sur `main`, le workflow [Build](https://github.com/Zerka-JS/Taskbar-refont/actions/workflows/build.yml) vérifie que les réglages sont complets et compatibles avec la dernière version du mod, puis fabrique le paquet `taskbar-refont`. Pour le télécharger, ouvre le dernier build réussi et descends jusqu'à **Artifacts** (il faut être connecté à GitHub). Le bouton **Run workflow** le relance à la main.

Si tu modifies `reglages-windhawk.json`, reporte le changement dans `apercu.html` (entre `/*REGLAGES*/` et `/*FIN*/`), sinon le build échoue.

## État des vérifications

Le format des réglages a été contrôlé avec le code de Windhawk 1.7.3 et la version 1.2.7 du mod, et l'aperçu a été testé dans Chromium. L'ensemble n'a pas encore été essayé sur un PC Windows.

## Licence

`apercu.html` reprend la géométrie et l'optique du mod MacOS Style Dock : il est distribué, comme lui, sous [GPL-3.0](https://www.gnu.org/licenses/gpl-3.0.html). Les icônes et le fond d'écran de l'aperçu sont des dessins originaux.
