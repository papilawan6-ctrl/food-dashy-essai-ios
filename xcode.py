# xcode.py [version] : écrit le chemin du Xcode de cette version, ou du plus récent hors bêta et hors « Release Candidate ».
import glob, os, plistlib, re, sys
voulu = sys.argv[1] if len(sys.argv) > 1 else ""
choix = []
for chemin in {os.path.realpath(p) for p in glob.glob("/Applications/Xcode*.app")}:
    if not voulu and re.search(r"beta|release_candidate|_rc", os.path.basename(chemin), re.I): continue
    with open(os.path.join(chemin, "Contents/Info.plist"), "rb") as f: version = plistlib.load(f)["CFBundleShortVersionString"]
    if voulu and version != voulu and not version.startswith(voulu + "."): continue
    choix.append(([int(n) for n in version.split(".")], chemin))
print(max(choix)[1])
