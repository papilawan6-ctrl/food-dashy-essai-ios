# Lit « simctl list runtimes -j » et écrit les systèmes iOS de la version demandée, du plus récent au plus ancien, qui acceptent le modèle.
import json, sys
version, modele = sys.argv[1], sys.argv[2]
bons = []
for r in json.load(sys.stdin)["runtimes"]:
    if not r.get("isAvailable") or not r["name"].startswith("iOS %s." % version): continue
    modeles = [d.get("name") for d in r.get("supportedDeviceTypes", [])]
    if modeles and modele not in modeles: continue
    bons.append(([int(n) for n in r["version"].split(".")], r["identifier"]))
vus = []
for _, identifiant in sorted(bons, reverse=True):
    if identifiant not in vus: vus.append(identifiant)
print("\n".join(vus))
