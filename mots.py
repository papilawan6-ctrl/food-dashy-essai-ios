# mots.py <version majeure d'iOS> : les libellés d'Apple que cite le guide, lus dans les fichiers de langue du simulateur, pour toutes les variantes
# d'anglais, de français, d'espagnol et d'arabe. Aucun simulateur n'est démarré.
import json, os, plistlib, re, subprocess, sys
version = sys.argv[1]
CIBLES = {"Add to Home Screen", "Share", "Share…", "View More", "More", "Add", "Cancel", "Open as Web App", "Edit Actions…", "Edit Actions"}
PROGRAMMES = re.compile(r"(MobileSafari|SafariShared|SafariViewService|WebUI|ShareSheet|SharingUI|SharingViewService|ActivityUI|WebApp|UIKitCore|HomeScreen|Safari)", re.I)
LANGUE = re.compile(r"^(en|fr|es|ar|English|French|Spanish|Arabic)([-_].*)?$")

def lire(chemin):
    try:
        with open(chemin, "rb") as f: return plistlib.load(f)
    except Exception:
        r = subprocess.run(["plutil", "-convert", "json", "-o", "-", chemin], capture_output=True, text=True)
        try: return json.loads(r.stdout)
        except Exception: return {}

for r in json.loads(subprocess.run(["xcrun", "simctl", "list", "runtimes", "-j"], capture_output=True, text=True).stdout)["runtimes"]:
    if not r["name"].startswith("iOS %s." % version) or not r.get("isAvailable"): continue
    racine = r.get("runtimeRoot") or os.path.join(r["bundlePath"], "Contents/Resources/RuntimeRoot")
    print("=====", r["name"], r["buildversion"]); vus = {}
    for dossier, _, fichiers in os.walk(racine):
        connu = bool(PROGRAMMES.search(dossier))
        for nom in fichiers:
            chemin = os.path.join(dossier, nom); base = os.path.basename(dossier); langues = {}
            if not connu:  # ailleurs dans le système : seulement les fichiers qui contiennent « View More » en clair
                if not nom.endswith((".loctable", ".strings")): continue
                try:
                    with open(chemin, "rb") as f: brut = f.read()
                except OSError: continue
                if b"View More" not in brut: continue
            if nom.endswith(".loctable"): langues = {k: v for k, v in lire(chemin).items() if LANGUE.match(k) and isinstance(v, dict)}
            elif nom.endswith(".strings") and base in ("en.lproj", "English.lproj"):
                parent = os.path.dirname(dossier)
                for autre in os.listdir(parent):
                    if autre.endswith(".lproj") and LANGUE.match(autre[:-6]) and os.path.exists(os.path.join(parent, autre, nom)): langues[autre[:-6]] = lire(os.path.join(parent, autre, nom))
            anglais = langues.get("en") or langues.get("English") or {}
            for cle, texte in anglais.items():
                if texte not in CIBLES: continue
                ligne = " | ".join("%s=%s" % (l, langues[l][cle]) for l in sorted(langues) if isinstance(langues[l].get(cle), str))
                vus.setdefault((texte, ligne), []).append("%s [%s]" % (os.path.relpath(chemin, racine), cle[:60]))
    for (texte, ligne), lieux in sorted(vus.items()):
        print("##", texte); print("  ", ligne)
        for l in lieux[:4]: print("      ", l)
