#!/usr/bin/env python3
"""Makes the public copy of the project: a source tree for git, and zips of the binary assets for the Releases page.

  python tools/public_snapshot.py --ref HEAD --out DIR [--forbid FILE] [--repo-only]
  python tools/public_snapshot.py --verify-assets DIR     check unzipped assets against ASSET_MANIFEST.txt

Reads committed files only (git objects), so uncommitted work and ignored files can never get in. It leaves out what
docs/handoff/ASSETS_AND_LICENCES.md says is held back, empties the crash-report address, and blanks the user name in
home-folder paths inside .blend files (same length, so the file stays valid).
--forbid FILE: one word or phrase a line (your name, e-mail ...). Finding one, in text or binary, fails the run.
--out must be new or empty. Nothing is uploaded.
"""
import argparse
import fnmatch
import gzip
import hashlib
import io
import re
import subprocess
import sys
import zipfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
HELD_BACK = ("assets/vehicles/", "assets/sidearms/", "assets/anim/dance/", "docs/asset_packs/")
# A creator's own files get their own zips, so a withdrawn permission is one download to take down (PERMISSIONS.md).
CREATORS = {
    "by-excaliburk117": tuple(f"assets/tsf/{d}/" for d in ("f4", "f15", "f16", "t94", "j16", "j16f", "ws16c", "a10k")),
    "by-giovanni-rossi": ("assets/tsf/rossi/", "assets/cockpit/src/rossi"),
    "by-xinba": ("xinba/",),
    "by-depibon": ("assets/beta/fort_laser/",),
}
INTERNAL = (".claude/", ".mcp.json", "archive/", "mothball/", "gait-versions/", "deliverables/", "recordings/", "shots/",
            "docs/gpt/", "docs/rooms/", "docs/drafts/", "docs/bugs/", "tools/_dbg/", "tools/youtube/", "tools/mod_review/", "Black Marrow - ")
BINARY = set("glb gltf fbx obj blend png jpg jpeg webp gif tga exr hdr psd ico wav mp3 ogg ogv mp4 res scn bin pdf zip vrm "
             "ttf otf npy npz".split())
KEEP_IN_GIT = ("native/swarm/bin/", "assets/ui/icon")
ZIP_MAX = 1_900_000_000  # GitHub takes release files under 2 GiB
HOME = re.compile(rb"(?i)(users[\\/]+)([^\\/\x00\"'<>|:*?\r\n]{1,40})(?=[\\/])")
DSN = re.compile(rb'(?m)^(const DSN := )"[^"\r\n]*"')


def git(*a):
    return subprocess.run(["git", "-C", str(ROOT), *a], capture_output=True, check=True).stdout


def unpack(d):
    """A .blend's own bytes, and how to pack them again."""
    if d[:4] == b"\x28\xb5\x2f\xfd":
        import zstandard
        return zstandard.ZstdDecompressor().stream_reader(io.BytesIO(d), read_across_frames=True).read(), \
            lambda b: zstandard.ZstdCompressor(level=3).compress(b)
    if d[:2] == b"\x1f\x8b":
        return gzip.decompress(d), lambda b: gzip.compress(b, 6, mtime=0)
    return d, lambda b: b


def clean(path, d):
    """(the bytes to publish, the bytes to search for forbidden words)"""
    if path.endswith(".blend"):
        raw, pack = unpack(d)
        new = HOME.sub(lambda m: m.group(1) + b"x" * len(m.group(2)), raw)
        return (pack(new) if new != raw else d), new
    if path == "scripts/bug_send.gd":
        d, n = DSN.subn(rb'\1""', d)
        if n != 1:
            sys.exit("PUBLIC SNAPSHOT: FAIL the DSN line in scripts/bug_send.gd has changed")
    return d, d


def reader(items, job):
    p = subprocess.Popen(["git", "-C", str(ROOT), "cat-file", "--batch"], stdin=subprocess.PIPE, stdout=subprocess.PIPE)
    for sha, path in items:
        p.stdin.write(sha.encode() + b"\n")
        p.stdin.flush()
        n = int(p.stdout.readline().split()[2])
        d = p.stdout.read(n)
        p.stdout.read(1)
        job(path, d)
    p.stdin.close()
    p.wait()


def verify(folder):
    rows, have = [], set()
    for ln in (folder / "ASSET_MANIFEST.txt").read_text(encoding="utf-8").splitlines():
        if not ln or ln.startswith("#"):
            continue
        sha, _size, name, path = ln.split("  ", 3)
        rows.append((sha, name, path))
        if (folder / path).is_file():
            have.add(name)
    bad = n = 0
    for name in sorted({r[1] for r in rows} - have):
        print("NOT UNPACKED", name, "(only needed to edit models)" if name.startswith("ndiv-sources") else "(NEEDED)")
        bad += not name.startswith("ndiv-sources")
    for sha, name, path in rows:
        if name not in have:
            continue
        n += 1
        f = folder / path
        if not f.is_file() or hashlib.sha256(f.read_bytes()).hexdigest() != sha:
            bad += 1
            if bad <= 20:
                print("MISSING" if not f.is_file() else "DIFFERS", path)
    print(f"ASSETS: {'PASS' if not bad else 'FAIL'} {n} files checked, {bad} problems")
    return 1 if bad else 0


def main():
    a = argparse.ArgumentParser()
    a.add_argument("--ref", default="HEAD")
    a.add_argument("--out", type=Path)
    a.add_argument("--forbid", type=Path)
    a.add_argument("--repo-only", action="store_true")
    a.add_argument("--verify-assets", type=Path)
    o = a.parse_args()
    if o.verify_assets:
        return verify(o.verify_assets)
    if not o.out:
        a.error("--out is needed")
    if o.out.exists() and any(o.out.iterdir()):
        sys.exit(f"PUBLIC SNAPSHOT: FAIL {o.out} isn't empty")
    words = [w.strip() for w in o.forbid.read_text(encoding="utf-8").splitlines() if w.strip()] if o.forbid else []
    forbid = re.compile("|".join(re.escape(w) for w in words).encode(), re.I) if words else None
    preset = git("show", f"{o.ref}:export_presets.cfg").decode("utf-8")
    unused = [p.strip() for p in re.search(r'exclude_filter="([^"]*)"', preset).group(1).split(",")]
    unused = re.compile("|".join(fnmatch.translate(p) for p in unused if p.startswith("assets/")))
    text, zips, left = [], {"assets": [], "sources": [], **{c: [] for c in CREATORS}}, 0
    for row in git("ls-tree", "-r", "-l", "-z", o.ref).decode("utf-8").split("\0"):
        if not row:
            continue
        meta, path = row.split("\t", 1)
        _m, _t, sha, size = meta.split()
        ext = path.rsplit(".", 1)[-1].lower() if "." in path.rsplit("/", 1)[-1] else ""
        binary = ext in BINARY and not path.startswith(KEEP_IN_GIT)
        source = binary and (ext == "blend" or "/src/" in path or path.startswith("tools/"))
        if path.startswith(HELD_BACK + INTERNAL) or path == "png" or (binary and path.startswith("docs/")) \
                or (unused.match(path.removesuffix(".import")) and not source):
            left += 1
        elif binary:
            who = next((c for c, dirs in CREATORS.items() if path.startswith(dirs)), None)
            zips[who or ("sources" if source else "assets")].append((sha, path, int(size)))
        else:
            text.append((sha, path))
    repo = o.out / "repo"
    repo.mkdir(parents=True)
    hits, manifest = [], []

    def look(path, d):
        m = forbid.search(d) if forbid else None
        if m:
            hits.append(f"{path}: ...{d[max(0, m.start() - 30):m.end() + 30]!r}")

    def write(path, d):
        d, seen = clean(path, d)
        look(path, seen)
        if path == ".gitignore":
            d = d.rstrip() + b"\n\n# Binary assets come from the Releases page (docs/handoff/SETUP.md)\nASSET_MANIFEST.local.txt\n" + b"".join(
                b"*.%s\n" % e.encode() for e in sorted(BINARY)) + b"!/native/swarm/bin/*\n!/assets/ui/icon*\n"
        f = repo / path
        f.parent.mkdir(parents=True, exist_ok=True)
        f.write_bytes(d)

    reader(text, write)
    print(f"source: {len(text)} files; left out: {left}", flush=True)

    def make_zip(name, items):
        rows = []
        with zipfile.ZipFile(o.out / name, "w", zipfile.ZIP_STORED, allowZip64=True) as z:
            def add(path, d):
                d, seen = clean(path, d)
                look(path, seen)
                z.writestr(zipfile.ZipInfo(path, (2026, 1, 1, 0, 0, 0)), d)
                rows.append((path, f"{hashlib.sha256(d).hexdigest()}  {len(d)}  {name}  {path}"))
            reader([(s, p) for s, p, _ in items], add)
        print(f"{name}: {len(items)} files, {(o.out / name).stat().st_size / 1e9:.2f} GB", flush=True)
        return rows

    if not o.repo_only:
        parts = []
        for kind, items in zips.items():
            cur, size = [], 0
            for it in items:
                if cur and size + it[2] > ZIP_MAX:
                    parts.append((kind, cur))
                    cur, size = [], 0
                cur.append(it)
                size += it[2] + 300
            if cur:
                parts.append((kind, cur))
        count = {}
        jobs = []
        for kind, items in parts:
            count[kind] = count.get(kind, 0) + 1
            jobs.append((f"ndiv-{kind}-{count[kind]:02d}.zip", items))
        with ThreadPoolExecutor(4) as ex:
            for rows in ex.map(lambda j: make_zip(*j), jobs):
                manifest += rows
        body = "# sha256  bytes  zip  path (made by tools/public_snapshot.py)\n" + "\n".join(r for _, r in sorted(manifest)) + "\n"
        (repo / "ASSET_MANIFEST.txt").write_text(body, encoding="utf-8", newline="\n")
    if hits:
        print(f"PUBLIC SNAPSHOT: FAIL {len(hits)} files hold a forbidden word")
        print("\n".join(hits[:40]))
        return 1
    print("PUBLIC SNAPSHOT: PASS", o.out)
    return 0


if __name__ == "__main__":
    sys.exit(main())
