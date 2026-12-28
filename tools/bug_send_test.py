#!/usr/bin/env python
"""Sending bug reports: its test (scripts/bug_send.gd, bug_quit.gd): a stand-in Sentry on this PC, the game headless against it.

    python tools/bug_send_test.py            headless
    python tools/bug_send_test.py --window   in a small window: user://bug_snapshots_test/send_*.png (how it looks)

Starts a server on 127.0.0.1 that answers 503, 200 (two bug notes in one upload), 400, 429, 200 (one each), 503, 200 (a crash report), runs --bugnote-test=send (scripts/bug_note_test.gd)
and checks what arrived: the envelope's framing, the message, the files, the picture, and that nothing secret got in.
Never the real Sentry project. Prints BUG SEND TEST: PASS | FAIL; exit 1 on a failure. ~30 s."""
import gzip, http.server, json, os, re, subprocess, sys, threading

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ANSWERS = [503, 200, 400, 429, 200, 503, 200]
FORBIDDEN = ["sk-or-v1-0123456789", "sk_9f8e7d6c5b4a", "hunter2-Zx9qWw", "a1b2c3d4-0000-4000-8000", "203.0.113.77", "198.51.100.4",
             "fe80:1:2:3", "2a00:23c7", "myname.duckdns.org", os.path.basename(os.path.expanduser("~")) + "\\", "Users\\\\", "Users/"]
got, fails = [], []


def check(what, ok, detail=""):
    print(f"BUG SEND TEST {'ok  ' if ok else 'FAIL'} {what} {detail}")
    if not ok:
        fails.append(what)


class H(http.server.BaseHTTPRequestHandler):
    def do_POST(self):
        body = self.rfile.read(int(self.headers.get("Content-Length", 0)))
        code = ANSWERS[len(got)] if len(got) < len(ANSWERS) else 200
        got.append((self.path, dict(self.headers), body))
        out = b'{"id":"0"}'
        self.send_response(code)
        if code == 429:
            self.send_header("Retry-After", "1")
        self.send_header("Content-Length", str(len(out)))
        self.end_headers()
        self.wfile.write(out)

    def log_message(self, *a):
        pass


def parse(raw):
    """A Sentry envelope, strictly: one-line JSON headers, each payload exactly its length then a newline."""
    i = raw.index(b"\n")
    head, items, i = json.loads(raw[:i]), [], i + 1
    while i < len(raw):
        j = raw.index(b"\n", i)
        h = json.loads(raw[i:j])
        data = raw[j + 1:j + 1 + h["length"]]
        assert len(data) == h["length"], "short payload"
        i = j + 1 + h["length"]
        assert raw[i:i + 1] in (b"\n", b""), "no newline after a payload"
        i += 1
        items.append((h, data))
    return head, items


srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), H)
threading.Thread(target=srv.serve_forever, daemon=True).start()
godot = re.search(r'G="/c/(.*)"', open(os.path.join(ROOT, "tools/godot_path.sh"), encoding="utf8").read()).group(1)
look = ["--resolution", "1280x720", "--position", "1900,600"] if "--window" in sys.argv else ["--headless"]
p = subprocess.run(["C:/" + godot, *look, "--audio-driver", "Dummy", "--path", ROOT, "--", "--bugnote-test=send", *[a for a in sys.argv[1:] if a.startswith("--bugnote-home=")],
                    f"--bugsend-dsn=http://testkey@127.0.0.1:{srv.server_port}/42"], capture_output=True, text=True, encoding="utf8", errors="replace", timeout=180)
out = p.stdout + p.stderr
for line in out.splitlines():
    if line.startswith(("BUGNOTE TEST", "BUGSEND", "SCRIPT ERROR", "ERROR")) or "Parse Error" in line or line.strip().startswith("at:"):
        print("  " + line)
check("the game's own checks", "BUGNOTE TEST send: PASS" in out)
check("no script errors", "SCRIPT ERROR" not in out and "Parse Error" not in out)
check("7 sends, no more (SAVE and QUIT WITHOUT SENDING send nothing)", len(got) == 7, f"{len(got)}")
envs = []
for n, (path, hd, body) in enumerate(got):
    check(f"#{n + 1} path", path == "/api/42/envelope/", path)
    check(f"#{n + 1} headers", hd.get("Content-Type") == "application/x-sentry-envelope" and hd.get("Content-Encoding") == "gzip"
          and "sentry_key=testkey" in hd.get("X-Sentry-Auth", "") and "sentry_version=7" in hd.get("X-Sentry-Auth", ""), str(hd.get("X-Sentry-Auth")))
    try:
        raw = gzip.decompress(body)
        envs.append(parse(raw))
    except Exception as e:
        check(f"#{n + 1} a valid envelope", False, repr(e))
        continue
    head, items = envs[-1]
    files = {h["filename"]: d for h, d in items if h["type"] == "attachment"}
    fb = json.loads(items[0][1])
    if n >= 5:  # the crash report: an error, with the one file
        check(f"#{n + 1} the crash item", items[0][0]["type"] == "event" and fb["event_id"] == head["event_id"] and fb["level"] == "fatal"
              and fb["message"] == "Crash: line_cull" and fb["release"] == "ndiv@0.6.9-alpha" and fb["fingerprint"] == ["crash", "0.6.9-alpha", "line_cull"], json.dumps(fb)[:400])
        check(f"#{n + 1} the crash report's the only file", set(files) == {"crash_report.txt"} and b"[REDACTED]" in files["crash_report.txt"]
              and b"<HOME>" in files["crash_report.txt"], str({k: len(v) for k, v in files.items()}))
        text = raw.decode("utf8")
        leaks = [x for x in FORBIDDEN if x in text]
        check(f"#{n + 1} nothing secret", not leaks, str(leaks))
        continue
    check(f"#{n + 1} the feedback item", items[0][0]["type"] == "feedback" and fb["event_id"] == head["event_id"] and re.fullmatch("[0-9a-f]{32}", head["event_id"])
          and 0 < len(fb["contexts"]["feedback"]["message"]) <= 4096 and fb["release"].startswith("ndiv@"), json.dumps(fb["contexts"])[:200])
    check(f"#{n + 1} tags", all(isinstance(v, str) and len(v) < 200 for v in fb["tags"].values()), json.dumps(fb["tags"])[:300])
    want = {"note.txt", "state.json", "log_tail.txt"}
    if n < 2:  # the two in one: every file of both, every note in the message
        m = fb["contexts"]["feedback"]["message"]
        check(f"#{n + 1} both notes in it", m.startswith("2 bug reports") and "#1 " in m and "send one" in m and "#2 " in m and "send two" in m and fb["tags"]["reports"] == "2", m[:300])
        want = {f"{w.split('.')[0]}-{i}.{w.split('.')[1]}" for w in want for i in (1, 2)}
    check(f"#{n + 1} files", want <= set(files), f"{ {k: len(v) for k, v in files.items()} }, sent {len(body) // 1024} KB")
    for d in [files[f] for f in files if f.startswith("screenshot")]:
        check(f"#{n + 1} the picture is a JPEG", d[:3] == b"\xff\xd8\xff")
        try:
            import io
            from PIL import Image
            check(f"#{n + 1} at most 1920 wide", Image.open(io.BytesIO(d)).size in ((1920, 1080), (1280, 720)))
        except ImportError:
            pass
    text = b"".join(d for h, d in items if not str(h.get("filename")).endswith(".jpg")).decode("utf8", "replace")
    leaks = [x for x in FORBIDDEN if x in text]
    check(f"#{n + 1} nothing secret", not leaks, str(leaks))
if len(envs) == 7:
    check("the crash report's try again is the same one", envs[5][0]["event_id"] == envs[6][0]["event_id"])
    check("try again is the same report (Sentry won't count it twice)", envs[0][0]["event_id"] == envs[1][0]["event_id"] and envs[3][0]["event_id"] == envs[4][0]["event_id"])
    check("a picture where there was one", [[h["filename"] for h, _ in e[1] if h.get("filename", "").endswith(".jpg")] for e in envs[:5]]
          == [["screenshot-2.jpg"]] * 2 + [["screenshot.jpg"]] * 3 or "--window" in sys.argv)
    check("nothing typed is said", json.loads(envs[3][1][0][1])["contexts"]["feedback"]["message"] == "(nothing typed)")
print("BUG SEND TEST: " + ("PASS" if not fails else "FAIL " + str(fails)))
sys.exit(1 if fails else 0)
