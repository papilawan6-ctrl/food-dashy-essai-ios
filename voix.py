# voix.py : la voix française d'Apple lit-elle « collez-le » de la même façon avec et sans la jonction invisible (U+2060) qui empêche la coupure en fin de
# ligne ? Même famille de voix que VoiceOver. Écrit seulement des durées et des écarts ; aucun son n'est gardé.
import array, hashlib, re, subprocess, sys, wave
TEXTES = {"sans jonction": "Copiez le lien, puis collez-le dans Safari.", "avec jonction": "Copiez le lien, puis collez-\u2060le dans Safari.", "témoin, une syllabe de moins": "Copiez le lien, puis collez dans Safari.", "sans jonction, deuxième fois": "Copiez le lien, puis collez-le dans Safari."}
def court(*c): return subprocess.run(["perl", "-e", "alarm 60; exec @ARGV", *c], capture_output=True, text=True)
voix = [re.split(r"\s{2,}|\s+(?=fr_)", l)[0].strip() for l in court("say", "-v", "?").stdout.splitlines() if re.search(r"\sfr_(FR|CA)\s", l)]
print("voix françaises :", ", ".join(voix)); sys.stdout.flush()
for v in voix:
    sons = {}
    for nom, t in TEXTES.items():
        open("t.txt", "w", encoding="utf-8").write(t)
        r = court("say", "-v", v, "-f", "t.txt", "-o", "t.aiff"); court("afconvert", "-f", "WAVE", "-d", "LEI16", "t.aiff", "t.wav")
        try:
            with wave.open("t.wav") as w: sons[nom] = (w.getnframes() / w.getframerate(), w.readframes(w.getnframes()))
        except Exception as e: print("  raté", v, nom, e, r.stderr[:120])
    if "sans jonction" not in sons: continue
    ref = array.array("h", sons["sans jonction"][1])
    for nom, (duree, brut) in sons.items():
        a = array.array("h", brut); n = min(len(a), len(ref)); ecart = max((abs(a[i] - ref[i]) for i in range(0, n, 7)), default=0)
        print(f"  {v:34} {nom:30} {duree:5.2f} s  son {hashlib.sha256(brut).hexdigest()[:10]}  écart le plus grand avec « sans jonction » : {ecart}{' (longueur différente)' if len(a) != len(ref) else ''}")
    sys.stdout.flush()
