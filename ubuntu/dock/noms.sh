#!/bin/sh
# Ubuntu range la traduction des noms d'applications à part, dans ses paquets de langue.
# Ce script écrit une ligne « identifiant<tabulation>nom traduit » par application.
for f in /usr/share/applications/*.desktop; do
    domaine=$(sed -n 's/^X-Ubuntu-Gettext-Domain=//p' "$f" | head -n 1)
    [ -n "$domaine" ] || continue
    nom=$(sed -n '/^\[Desktop Entry\]/,/^\[Desktop Action/s/^Name=//p' "$f" | head -n 1)
    id=${f##*/}
    printf '%s\t%s\n' "${id%.desktop}" "$(gettext -d "$domaine" "$nom")"
done
