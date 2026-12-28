"""Use an isolated profile and a loopback copy of the game's OpenRouter relay."""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import threading
from http.server import BaseHTTPRequestHandler, HTTPServer

project = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path(__file__).resolve().parents[1]
plan = (project / "data/ndiv_last_line.json").read_text(encoding="utf-8-sig")


class Router(BaseHTTPRequestHandler):
    def do_POST(self):
        assert self.path == "/api/v1/chat/completions"
        assert self.headers["Authorization"] == "Bearer only-for-local-transport-test"
        assert self.headers["Content-Type"] == "application/json"
        payload = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        assert payload["model"] and payload["max_tokens"] == 5600 and payload["temperature"] == .3
        assert payload["messages"][-1]["content"] == "Plan a defence"
        reply = json.dumps({"choices":[{"message":{"content":plan}, "finish_reason":"stop"}]}).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(reply)))
        self.end_headers()
        self.wfile.write(reply)


with HTTPServer(("127.0.0.1",0), Router) as server, tempfile.TemporaryDirectory() as prof:
    env = dict(os.environ,APPDATA=prof,LOCALAPPDATA=prof,XDG_DATA_HOME=prof,NDIV_CUSTOM_TEST=prof,NDIV_KIT_PORT=str(server.server_port))
    env.pop("OPENROUTER_API_KEY", None)
    threading.Thread(target=server.serve_forever,daemon=True).start()
    run = subprocess.run(["Godot_v4.7.2-stable_win64_console.exe" if os.name == "nt" else "godot","--headless","--path",str(project),
        "--audio-driver","Dummy","--script",str(Path(__file__).resolve().with_suffix(".gd")),
        "--quit-after","1600","--","--auto","--chat-nokey","--no-mods","--mods-dir="+(Path(prof)/"mods").as_posix()],
        env=env,timeout=300,stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
    log = run.stdout.decode("utf-8","replace")
    print(log)
    server.shutdown()
    if run.returncode or "SCRIPT ERROR:" in log or "PASS OpenRouter loopback" not in log:
        sys.exit(run.returncode or 1)
