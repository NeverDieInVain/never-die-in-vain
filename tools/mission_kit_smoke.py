"""Headless planner and mod checks. Only loopback or the game's no-network mock."""
import argparse
import json
import os
from pathlib import Path
import subprocess
import tempfile
import threading
from http.server import BaseHTTPRequestHandler, HTTPServer

ROOT = Path(__file__).resolve().parents[1]


class Service(BaseHTTPRequestHandler):
    def do_POST(self):
        assert self.path == "/v1/chat/completions"
        payload = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        content = json.loads(payload["messages"][-1]["content"])
        assert payload["model"] == "local-test" and content["plan"]["title"] == "Laserjagd"
        assert content["map_evidence"]["nearby_road_segments_x_z_hazard"]
        assert content["instructions"] == "Rename this mission to Beacon"
        plan = dict(content["plan"], title="Beacon")
        reply = json.dumps({"choices": [{"message": {"content": json.dumps(plan)}, "finish_reason": "stop"}]}).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length",str(len(reply)))
        self.end_headers()
        self.wfile.write(reply)


def test(mode, port, args):
    with tempfile.TemporaryDirectory(prefix="ndiv-kit-test-") as d:
        env = dict(os.environ, APPDATA=d, LOCALAPPDATA=d, XDG_DATA_HOME=d, XDG_CACHE_HOME=d, XDG_CONFIG_HOME=d,
                   NDIV_CUSTOM_TEST=d, NDIV_KIT_PORT=str(port), NDIV_KIT_TEST=mode)
        env.pop("OPENROUTER_API_KEY", None)
        script = "mission_academy_test.gd" if mode == "academy" else "mission_kit_test.gd"
        cmd = [args.godot, "--path", str(args.project), "--headless", "--audio-driver", "Dummy",
               "--fixed-fps", "60", "--quit-after", "50000", "--script",
               str(Path(__file__).with_name(script).resolve()), "--", "--auto",
               "--no-mods", "--chat-nokey", "--mods-dir=" + (Path(d)/"mods").as_posix()]
        if mode == "router":
            cmd.append("--chat-relay-mock")
        run = subprocess.run(cmd, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=900 if mode == "academy" else 420)
        log = run.stdout.decode("utf-8","replace")
        print(log, flush=True)
        if run.returncode or "SCRIPT ERROR:" in log or f"MISSION KIT SMOKE {mode} errors=0" not in log:
            raise SystemExit("Mission kit smoke test failed")
        if mode == "router" and "CharChat relay: mock" not in log:
            raise SystemExit("OpenRouter relay never received request")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project", type=Path, default=ROOT)
    parser.add_argument("--godot", default="Godot_v4.7.2-stable_win64_console.exe" if os.name == "nt" else "godot")
    parser.add_argument("--case", choices=["router", "local", "share", "academy"])
    args = parser.parse_args()
    if args.case in (None, "academy"):
        test("academy", 0, args)
        if args.case == "academy":
            raise SystemExit(0)
    if args.case in (None, "share"):
        test("share", 0, args)
        if args.case == "share":
            raise SystemExit(0)
    with HTTPServer(("127.0.0.1", 0), Service) as service:
        threading.Thread(target=service.serve_forever, daemon=True).start()
        for mode in ([args.case] if args.case else ["router", "local"]):
            test(mode, service.server_port, args)
        service.shutdown()
