# ranger.py <pièces exportées par Xcode> <dossier publié> : donne aux pièces jointes le nom choisi par le test, et passe les images en JPEG.
import json, os, re, shutil, subprocess, sys
pieces, d = sys.argv[1], sys.argv[2]
manifeste = os.path.join(pieces, "manifest.json")
if not os.path.exists(manifeste): sys.exit("pas de pièces jointes")
for test in json.load(open(manifeste)):
    for a in test.get("attachments", []):
        src = os.path.join(pieces, a["exportedFileName"]); nom = a.get("suggestedHumanReadableName") or a["exportedFileName"]
        nom = re.sub(r"_\d+_[0-9A-F-]{36}(?=\.\w+$)", "", nom, flags=re.I)
        if not os.path.exists(src) or not re.match(r"\d\d-", nom): continue
        base = os.path.join(d, os.path.splitext(nom)[0])
        if nom.lower().endswith((".png", ".heic", ".jpg", ".jpeg")):
            subprocess.run(["sips", "-s", "format", "jpeg", "-s", "formatOptions", "82", "-Z", "1500", src, "--out", base + ".jpg"], capture_output=True)
        else:
            shutil.copy(src, base + ".txt")
print("\n".join(sorted(os.listdir(d))))
