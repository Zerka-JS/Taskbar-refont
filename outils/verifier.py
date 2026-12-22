"""Vérifie les réglages avant de fabriquer le paquet.

Usage : python outils/verifier.py [chemin ou URL du code source du mod]

Erreur   : JSON illisible, ou réglages différents entre le fichier et l'aperçu.
Attention : le mod a changé depuis (réglage ajouté, retiré, ou d'un autre type).
"""
import json
import pathlib
import re
import sys
import urllib.request

import yaml

RACINE = pathlib.Path(__file__).resolve().parent.parent
MOD = ("https://raw.githubusercontent.com/ramensoftware/windhawk-mods/main/"
       "mods/macos-style-dock.wh.cpp")


def aplatir(valeur, cle, sortie):
    """Met les réglages à plat, comme Windhawk : dockSize.size, dividers[0]..."""
    if isinstance(valeur, bool):
        sortie[cle] = int(valeur)
    elif isinstance(valeur, (int, float, str)):
        sortie[cle] = valeur
    elif isinstance(valeur[0], dict):
        for element in valeur:
            nom = next(k for k in element if not str(k).startswith("$"))
            aplatir(element[nom], f"{cle}.{nom}" if cle else nom, sortie)
    else:
        for i, element in enumerate(valeur):
            aplatir(element, f"{cle}[{i}]", sortie)
    return sortie


def reglages_du_mod(source):
    if source.startswith("https://"):
        with urllib.request.urlopen(source, timeout=30) as reponse:
            code = reponse.read().decode("utf-8")
    else:
        code = pathlib.Path(source).read_text(encoding="utf-8")
    bloc = re.search(r"==WindhawkModSettings==\s*/\*(.*?)\*/\s*// ==/WindhawkModSettings==",
                     code, re.S).group(1)
    version = re.search(r"@version\s+(\S+)", code).group(1)
    return version, aplatir(yaml.safe_load(bloc), "", {})


def main():
    fichier = json.loads((RACINE / "reglages-windhawk.json").read_text(encoding="utf-8"))
    page = (RACINE / "apercu.html").read_text(encoding="utf-8")
    apercu = json.loads(re.search(r"/\*REGLAGES\*/(.*?)/\*FIN\*/", page, re.S).group(1))
    if fichier != apercu:
        ecarts = sorted(k for k in fichier.keys() | apercu.keys()
                        if fichier.get(k) != apercu.get(k))
        print("::error::reglages-windhawk.json et apercu.html diffèrent :", ", ".join(ecarts))
        return 1
    print(f"{len(fichier)} réglages, identiques dans le fichier et dans l'aperçu.")

    try:
        version, mod = reglages_du_mod(sys.argv[1] if len(sys.argv) > 1 else MOD)
    except Exception as erreur:  # le mod n'est pas à nous : son absence ne bloque pas le paquet
        print(f"::warning::Comparaison avec le mod impossible : {erreur}")
        return 0
    soucis = [f"{k} manque (Windhawk le mettrait à zéro)" for k in mod.keys() - fichier.keys()]
    soucis += [f"{k} n'existe plus dans le mod" for k in fichier.keys() - mod.keys()]
    soucis += [f"{k} a changé de type" for k in mod.keys() & fichier.keys()
               if isinstance(mod[k], str) != isinstance(fichier[k], str)]
    for souci in sorted(soucis):
        print(f"::warning::MacOS Style Dock {version} : {souci}")
    if not soucis:
        print(f"Compatibles avec MacOS Style Dock {version}.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
