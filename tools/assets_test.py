#!/usr/bin/env python3
"""Tests tools/assets.py in a throwaway project, against a local web server. Nothing reaches GitHub.

  python tools/assets_test.py
"""
import contextlib
import hashlib
import http.server
import io
import subprocess
import sys
import tempfile
import threading
import unittest
import zipfile
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent))
import assets  # noqa: E402


class Ranges(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        data = (self.server.folder / self.path.lstrip("/")).read_bytes()
        first, last = self.headers["Range"].removeprefix("bytes=").split("-")
        body = data[int(first):int(last) + 1]
        self.send_response(206)
        self.send_header("Content-Range", f"bytes {first}-{last}/{len(data)}")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *_a):
        pass


class AssetsTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root, self.web = Path(temp.name) / "game", Path(temp.name) / "web"
        self.root.mkdir()
        self.web.mkdir()
        server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Ranges)
        server.folder = self.web
        threading.Thread(target=server.serve_forever, daemon=True).start()
        self.addCleanup(server.server_close)
        self.addCleanup(server.shutdown)
        for p in (mock.patch.object(assets, "ROOT", self.root), mock.patch.object(assets, "upload", self.upload),
                  mock.patch.object(assets.fetch_preloads, "RELEASE", f"http://127.0.0.1:{server.server_port}/")):
            p.start()
            self.addCleanup(p.stop)
        self.git("init", "-q")
        (self.root / assets.MANIFEST).write_text("# head\n", encoding="utf-8")
        self.commit()

    def upload(self, files):
        for f in files:
            self.assertFalse((self.web / f.name).exists(), "a zip was replaced")
            (self.web / f.name).write_bytes(f.read_bytes())

    def git(self, *a):
        subprocess.run(["git", "-C", str(self.root), "-c", "user.name=t", "-c", "user.email=t@t", *a], check=True, capture_output=True)

    def commit(self):
        self.git("add", assets.MANIFEST)
        self.git("commit", "-q", "--allow-empty", "-m", "x")

    def write(self, path, data):
        (self.root / path).parent.mkdir(parents=True, exist_ok=True)
        (self.root / path).write_bytes(data)

    def read(self, path):
        return (self.root / path).read_bytes()

    def run_it(self, do, *a, **k):
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            code = do(*a, **k)
        return code, out.getvalue()

    def put(self, *only):
        code, out = self.run_it(assets.put, list(only), yes=True)
        self.assertEqual(code, 0, out)
        self.commit()
        return out

    def test_put_then_get(self):
        self.write("assets/a.glb", b"model" * 1000)
        self.write("audio/b.wav", b"sound")
        self.put()
        (self.root / "assets/a.glb").unlink()
        (self.root / "audio/b.wav").unlink()
        self.assertEqual(self.run_it(assets.get, [])[0], 0)
        self.assertEqual((self.read("assets/a.glb"), self.read("audio/b.wav")), (b"model" * 1000, b"sound"))
        self.assertIn("nothing to upload", self.put())

    def test_update_replaces_an_old_upload_but_keeps_your_change(self):
        self.write("assets/a.glb", b"one")
        self.write("assets/b.glb", b"one")
        self.put()
        self.write("assets/a.glb", b"two")
        self.write("assets/b.glb", b"two")
        self.put()
        self.write("assets/a.glb", b"one")  # someone who hasn't run get since the first upload
        self.write("assets/b.glb", b"my own work")
        _code, out = self.run_it(assets.get, [])
        self.assertEqual((self.read("assets/a.glb"), self.read("assets/b.glb")), (b"two", b"my own work"))
        self.assertIn("Kept 1 files", out)
        self.run_it(assets.get, [], replace=True)
        self.assertEqual(self.read("assets/b.glb"), b"two")

    def test_an_old_upload_is_not_sent_back(self):
        self.write("assets/a.glb", b"one")
        self.put()
        self.write("assets/a.glb", b"two")
        self.put()
        self.write("assets/a.glb", b"one")
        self.assertIn("nothing to upload", self.put())

    def test_held_back_files_and_creators(self):
        self.write("assets/vehicles/car.glb", b"bought")
        self.write("assets/tsf/f15/x.glb", b"his")
        self.write("assets/tsf/new.blend", b"source")
        self.write("assets/new.glb", b"ours")
        self.write("assets/notes.txt", b"text")
        self.put()
        rows = assets.read_manifest()
        self.assertEqual({p: r[2].split("-update")[0] for p, r in rows.items()}, {
            "assets/tsf/f15/x.glb": "ndiv-by-excaliburk117", "assets/tsf/new.blend": "ndiv-sources", "assets/new.glb": "ndiv-assets"})

    def test_no_is_the_default(self):
        self.write("assets/a.glb", b"one")
        with mock.patch("builtins.input", return_value=""):
            self.assertEqual(self.run_it(assets.put, [])[0], 1)
        self.assertEqual((list(self.web.iterdir()), assets.read_manifest()), ([], {}))

    def test_failed_upload_leaves_the_manifest(self):
        self.write("assets/a.glb", b"one")
        with mock.patch.object(assets, "upload", side_effect=SystemExit("no")), self.assertRaises(SystemExit):
            self.run_it(assets.put, [], yes=True)
        self.assertEqual(assets.read_manifest(), {})

    def test_paths_outside_the_project_are_refused(self):
        for path in ("../evil.glb", ".git/hooks/x.res", "/evil.glb", "C:/evil.glb", "a\\..\\..\\evil.glb"):
            (self.root / assets.MANIFEST).write_text(f"# head\n{'0' * 64}  1  ndiv-x.zip  {path}\n", encoding="utf-8")
            with self.assertRaises(SystemExit, msg=path):
                self.run_it(assets.get, [])

    def test_wrong_bytes_are_not_written(self):
        with zipfile.ZipFile(self.web / "ndiv-x.zip", "w") as z:
            z.writestr("assets/a.glb", b"other")
        sha = hashlib.sha256(b"right").hexdigest()
        (self.root / assets.MANIFEST).write_text(f"# head\n{sha}  5  ndiv-x.zip  assets/a.glb\n", encoding="utf-8")
        self.assertEqual(self.run_it(assets.get, [])[0], 1)
        self.assertFalse((self.root / "assets/a.glb").exists())


if __name__ == "__main__":
    unittest.main()
