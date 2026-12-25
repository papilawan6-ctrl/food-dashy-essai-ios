# serveur-session.py <dossier servi> <fichier de notes> <certificat> <clé> : page d'essai de la copie des cookies vers l'app installée.
# https sur 443, à l'adresse https://essai.example.com (nom réservé aux essais, dirigé vers le Mac lui-même) : en iOS 17.5, rien n'est copié depuis localhost,
# qui n'est pas un vrai nom de domaine (passage 106). 8443 et http 8123 en secours. Chaque demande est notée avec les cookies reçus.
# « ?pose=N » : le serveur pose les cookies avec la valeur N. L'app installée (« ?app=1 ») n'en reçoit aucun nouveau, sauf « app », pour elle seule.
import http.server, json, sys, time, functools, ssl, threading
from urllib.parse import urlsplit, parse_qs
DOSSIER, NOTES, CERTIFICAT, CLE = sys.argv[1:5]
VERROU = threading.Lock()
def ecris(t):
    with VERROU, open(NOTES, "a", encoding="utf-8") as f: f.write(f"{time.time():.2f} {t}\n")
class Serveur(http.server.SimpleHTTPRequestHandler):
    def cookies(self):
        recus = dict(c.strip().split("=", 1) for c in (self.headers.get("Cookie") or "").split(";") if "=" in c)
        return " ".join(f"{n}={recus.get(n, '-')}" for n in ("lax", "strict", "sansfin", "__Host-hote", "chemin", "js", "app"))
    def note(self): ecris(f"{self.command} {self.path} | {self.cookies()} | {self.headers.get('Sec-Fetch-Dest', '')} {self.headers.get('Sec-Fetch-Site', '')} | {'https' if self.server.sur else 'http'} {self.headers.get('Host', '')} | {self.headers.get('User-Agent', '')[13:75]}")
    def end_headers(self):
        q = parse_qs(urlsplit(self.path).query); s = "; Secure" if self.server.sur else ""
        self.send_header("Cache-Control", "no-store")
        if self.command == "GET" and self.path.startswith("/session.html") and "pose" in q:
            n = q["pose"][0][:3]
            self.send_header("Set-Cookie", f"lax={n}; Path=/; Max-Age=86400; HttpOnly; SameSite=Lax{s}")
            self.send_header("Set-Cookie", f"strict={n}; Path=/; Max-Age=86400; HttpOnly; SameSite=Strict{s}")
            self.send_header("Set-Cookie", f"sansfin={n}; Path=/; HttpOnly; SameSite=Lax{s}")
            self.send_header("Set-Cookie", f"chemin={n}; Path=/etat; Max-Age=86400; HttpOnly; SameSite=Strict{s}")
            if s: self.send_header("Set-Cookie", f"__Host-hote={n}; Path=/; Max-Age=86400; HttpOnly; SameSite=Strict; Secure")
        if self.path.startswith("/etat") and q.get("qui") == ["APP"]: self.send_header("Set-Cookie", f"app=oui; Path=/; Max-Age=86400; HttpOnly; SameSite=Lax{s}")
        super().end_headers()
    def do_POST(self):
        ecris("NOTE " + self.rfile.read(int(self.headers.get("Content-Length") or 0)).decode("utf-8", "replace")); self.send_response(204); self.end_headers()
    def do_GET(self):
        self.note()
        if self.path.startswith("/etat"):
            corps = self.cookies().encode(); self.send_response(200); self.send_header("Content-Type", "text/plain; charset=utf-8"); self.send_header("Content-Length", str(len(corps))); self.end_headers(); self.wfile.write(corps)
        elif self.path.startswith("/manifeste-vivant.json"):
            # Manifeste écrit à la demande, d'après les cookies de Safari : m dans l'adresse, f après le dièse (jamais envoyé au serveur).
            r = dict(c.split("=", 1) for c in self.cookies().split(" "))
            corps = json.dumps({"name": "Session", "short_name": "Session", "start_url": f"/session.html?app=1&m={r['lax']}#f={r['strict']}", "display": "standalone", "icons": [{"src": "icone.png", "sizes": "192x192", "type": "image/png"}]}).encode()
            self.send_response(200); self.send_header("Content-Type", "application/manifest+json"); self.send_header("Content-Length", str(len(corps))); self.end_headers(); self.wfile.write(corps)
        else: super().do_GET()
    def log_message(self, *a): pass
def sers(port, sur):
    s = http.server.ThreadingHTTPServer(("127.0.0.1", port), functools.partial(Serveur, directory=DOSSIER)); s.sur = sur; s.daemon_threads = True
    if sur:
        c = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER); c.load_cert_chain(CERTIFICAT, CLE)
        s.socket = c.wrap_socket(s.socket, server_side=True, do_handshake_on_connect=False) # poignée de main dans le fil de la demande, jamais dans la boucle
    threading.Thread(target=s.serve_forever, daemon=True).start()
sers(8123, False)
for port in (443, 8443):
    try: sers(port, True); ecris(f"https prêt, port {port}")
    except Exception as e: ecris(f"https impossible, port {port} : {e}")
while True: time.sleep(60)
