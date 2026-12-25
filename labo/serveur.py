# serveur.py <dossier servi> <fichier de notes> : sert la page d'essai et écrit, avec l'heure du Mac, chaque demande et chaque note reçue.
import http.server, sys, time, functools
DOSSIER, NOTES = sys.argv[1], sys.argv[2]
def ecris(t):
    with open(NOTES, "a", encoding="utf-8") as f: f.write(t + "\n")
class Serveur(http.server.SimpleHTTPRequestHandler):
    def do_POST(self):
        corps = self.rfile.read(int(self.headers.get("Content-Length") or 0)).decode("utf-8", "replace")
        for ligne in corps.split("\n"): ecris("page   " + ligne)
        self.send_response(204); self.end_headers()
    def do_GET(self):
        ecris(f"demande {time.time():.2f} {self.path} | {self.headers.get('User-Agent','')[:60]}"); super().do_GET()
    def log_message(self, *a): pass
http.server.ThreadingHTTPServer(("127.0.0.1", 8123), functools.partial(Serveur, directory=DOSSIER)).serve_forever()
