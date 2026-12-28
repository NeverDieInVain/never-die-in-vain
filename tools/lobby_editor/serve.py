"""The lobby layout editor's little server: serves the project read-only, and saves designs.

usage: python tools/lobby_editor/serve.py [port]      (default 5190; opens the editor in the browser)

  GET  /...                    any project file (the editor reads assets/lounge/{hub,h3c}/<room>.json and the room art)
  GET  /api/designs            {"sources": {name: [rooms]}}: the game's two lobbies (read-only templates) + saved designs
  POST /api/save?design=N&room=R   body = the room JSON -> docs/lobby_designs/N/R.json (the only place it writes)
  POST /api/png?design=N&room=R&view=V   body = a PNG data URL -> docs/lobby_designs/N/R_V.png

Designs never overwrite the game's own files: docs/lobby_designs/<design>/<room>.json are in the game's room format
(scripts/lobby_layout.gd), ready to copy into assets/lounge/<variant>/ once a layout is signed off.
"""
import base64, http.server, json, os, re, sys, urllib.parse, webbrowser

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
DESIGNS = os.path.join(ROOT, "docs", "lobby_designs")
TEMPLATES = {"game: hub": "assets/lounge/hub", "game: h3c": "assets/lounge/h3c"}
NAME = re.compile(r"^[A-Za-z0-9_\-]{1,40}$")


def rooms_in(d):
    if not os.path.isdir(d):
        return []
    return sorted(f[:-5] for f in os.listdir(d)
                  if f.endswith(".json") and not f.endswith(("_artcheck.json", "_tall.json", "_fronts.json")))


class H(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *a, **k):
        super().__init__(*a, directory=ROOT, **k)

    def log_message(self, fmt, *args):
        if args and "/api/" in str(args[0]):
            sys.stderr.write("%s\n" % (fmt % args))

    def end_headers(self):
        self.send_header("Cache-Control", "no-store")
        super().end_headers()

    def _json(self, code, obj):
        b = json.dumps(obj).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(b)))
        self.end_headers()
        self.wfile.write(b)

    def do_GET(self):
        u = urllib.parse.urlparse(self.path)
        if u.path == "/":
            self.send_response(302)
            self.send_header("Location", "/tools/lobby_editor/index.html")
            self.end_headers()
            return
        if u.path == "/api/designs":
            src = {}
            for k, rel in TEMPLATES.items():
                src[k] = {"dir": rel, "rooms": rooms_in(os.path.join(ROOT, rel)), "readonly": True}
            if os.path.isdir(DESIGNS):
                for n in sorted(os.listdir(DESIGNS)):
                    p = os.path.join(DESIGNS, n)
                    if os.path.isdir(p) and rooms_in(p):  # (a folder of PNG exports only is no design)
                        src[n] = {"dir": "docs/lobby_designs/" + n, "rooms": rooms_in(p), "readonly": False}
            return self._json(200, {"sources": src})
        return super().do_GET()

    def do_POST(self):
        u = urllib.parse.urlparse(self.path)
        if u.path not in ("/api/save", "/api/png"):
            return self._json(404, {"error": "no such endpoint"})
        q = urllib.parse.parse_qs(u.query)
        design, room = q.get("design", [""])[0], q.get("room", [""])[0]
        if not NAME.match(design) or not NAME.match(room) or design.startswith("game"):
            return self._json(400, {"error": "design and room names: letters, digits, _ and - only"})
        n = int(self.headers.get("Content-Length", "0"))
        if u.path == "/api/png":  # body = a data: URL of the full-size render
            view = q.get("view", ["plan"])[0]
            if not NAME.match(view):
                return self._json(400, {"error": "bad view name"})
            raw = self.rfile.read(n).decode("ascii")
            d = os.path.join(DESIGNS, design)
            os.makedirs(d, exist_ok=True)
            path = os.path.join(d, "%s_%s.png" % (room, view))
            with open(path, "wb") as f:
                f.write(base64.b64decode(raw.split(",", 1)[1]))
            return self._json(200, {"saved": os.path.relpath(path, ROOT).replace("\\", "/")})
        try:
            data = json.loads(self.rfile.read(n).decode("utf-8"))
        except ValueError as e:
            return self._json(400, {"error": "bad JSON: %s" % e})
        d = os.path.join(DESIGNS, design)
        os.makedirs(d, exist_ok=True)
        path = os.path.join(d, room + ".json")
        with open(path, "w", encoding="utf-8", newline="\n") as f:
            json.dump(data, f, indent=1)
            f.write("\n")
        return self._json(200, {"saved": os.path.relpath(path, ROOT).replace("\\", "/")})


def main():
    nums = [a for a in sys.argv[1:] if a.isdigit()]
    port = int(nums[0]) if nums else 5190
    srv = http.server.ThreadingHTTPServer(("127.0.0.1", port), H)
    url = "http://127.0.0.1:%d/" % port
    print("Lobby layout editor: %s   (Ctrl+C to stop)" % url)
    if "--no-browser" not in sys.argv:
        webbrowser.open(url)
    try:
        srv.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
