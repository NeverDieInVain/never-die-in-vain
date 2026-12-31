#!/usr/bin/env python3
"""Downloads the few binary assets that scripts preload, so that every script parses in a clone without the asset zips.

  python tools/ci/fetch_preloads.py

A script whose preload() is missing doesn't parse. The asset zips are about 12 GB, so this reads only the needed files out
of them, with HTTP range requests, and checks each against ASSET_MANIFEST.txt. Files already here are left alone.
"""
import hashlib
import io
import re
import sys
import time
import urllib.request
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
RELEASE = "https://github.com/NeverDieInVain/never-die-in-vain/releases/download/assets-0.8.0-alpha/"
PRELOAD = re.compile(r"""\bpreload\(\s*["']res://([^"']+)["']\s*\)""")


class RemoteFile(io.RawIOBase):
    """A seekable file over HTTP range requests."""

    def __init__(self, url):
        self.url, self.pos = url, 0
        self.size = int(self._get(0, 0)[1].rsplit("/", 1)[1])

    def _get(self, first, last):
        for attempt in range(4):
            try:
                req = urllib.request.Request(self.url, headers={"Range": f"bytes={first}-{last}"})
                with urllib.request.urlopen(req, timeout=60) as r:
                    if r.status != 206:
                        raise OSError(f"no range support (HTTP {r.status})")
                    return r.read(), r.headers["Content-Range"]
            except OSError:
                if attempt == 3:
                    raise
                time.sleep(2 ** attempt)

    def readable(self):
        return True

    def seekable(self):
        return True

    def tell(self):
        return self.pos

    def seek(self, offset, whence=io.SEEK_SET):
        self.pos = offset + {io.SEEK_SET: 0, io.SEEK_CUR: self.pos, io.SEEK_END: self.size}[whence]
        return self.pos

    def readinto(self, buf):
        last = min(self.pos + len(buf), self.size) - 1
        if last < self.pos:
            return 0
        data = self._get(self.pos, last)[0]
        buf[:len(data)] = data
        self.pos += len(data)
        return len(data)


def main():
    manifest = {}
    for line in (ROOT / "ASSET_MANIFEST.txt").read_text(encoding="utf-8").splitlines():
        if line and not line.startswith("#"):
            sha, _size, archive, path = line.split("  ", 3)
            manifest[path] = (sha, archive)
    wanted = {p for f in (ROOT / "scripts").rglob("*.gd") for p in PRELOAD.findall(f.read_text(encoding="utf-8-sig"))}
    by_zip = {}
    for path in sorted(p for p in wanted if not (ROOT / p).exists()):
        if path in manifest:
            by_zip.setdefault(manifest[path][1], []).append(path)
        else:
            print(f"NOT IN ASSET_MANIFEST.txt: {path} (scripts that preload it won't parse)")
    count = 0
    for archive, paths in by_zip.items():
        with zipfile.ZipFile(io.BufferedReader(RemoteFile(RELEASE + archive), 1 << 20)) as z:
            for path in paths:
                data = z.read(path)
                if hashlib.sha256(data).hexdigest() != manifest[path][0]:
                    sys.exit(f"PRELOADS FAIL: {path} in {archive} doesn't match ASSET_MANIFEST.txt")
                (ROOT / path).parent.mkdir(parents=True, exist_ok=True)
                (ROOT / path).write_bytes(data)
                count += 1
    print(f"PRELOADS: {count} files fetched")


if __name__ == "__main__":
    main()
