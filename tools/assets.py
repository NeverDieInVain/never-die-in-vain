#!/usr/bin/env python3
"""Downloads and uploads the models, textures and sounds, which are on the Releases page and not in git.

  python tools/assets.py get                 fetch what is missing or out of date here (after a clone, a pull, or on someone's branch)
  python tools/assets.py put                 upload what you added or changed, and list it in ASSET_MANIFEST.txt
  python tools/assets.py put assets/tsf/new  only these files or folders (get takes them too)

get --sources also fetches the Blender and other source files. get --replace gives up your own changes to a file.
put shows the list and asks first (--yes: don't ask). It needs GitHub's gh tool, signed in, and write access to the repo.
Then commit ASSET_MANIFEST.txt and the .import files with your code: whoever checks out that commit gets those assets with get.

A zip on the Releases page is never replaced, so older commits keep working. get never overwrites a file it doesn't
recognise as an uploaded version. To drop an asset, delete its line from ASSET_MANIFEST.txt.
"""
import argparse
import hashlib
import io
import json
import re
import subprocess
import sys
import tempfile
import threading
import time
import zipfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path, PurePosixPath

ROOT = Path(__file__).resolve().parent.parent
sys.path[:0] = [str(ROOT / "tools"), str(ROOT / "tools" / "ci")]
import fetch_preloads  # noqa: E402
import public_snapshot as snapshot  # noqa: E402

REPO, TAG = re.search(r"github\.com/([^/]+/[^/]+)/releases/download/([^/]+)/", fetch_preloads.RELEASE).groups()
MANIFEST = "ASSET_MANIFEST.txt"
FOLDERS = ("assets", "audio", "data", "scripts", "tools", "xinba")  # where put looks
OPTIONAL = ("ndiv-sources", "ndiv-extras", "ndiv-vroid")  # get leaves these out
ZIP_NAME = re.compile(r"ndiv-[\w.-]+\.zip")


def read_manifest():
    rows = {}
    for line in (ROOT / MANIFEST).read_text(encoding="utf-8").splitlines():
        if line and not line.startswith("#"):
            sha, size, archive, path = line.split("  ", 3)
            rows[path] = (sha, int(size), archive)
    return rows


def write_manifest(rows):
    head = (ROOT / MANIFEST).read_text(encoding="utf-8").split("\n", 1)[0]
    body = "".join(f"{sha}  {size}  {archive}  {path}\n" for path, (sha, size, archive) in sorted(rows.items()))
    temp = ROOT / (MANIFEST + ".part")
    temp.write_text(f"{head}\n{body}", encoding="utf-8", newline="\n")
    temp.replace(ROOT / MANIFEST)


def safe(path):
    """A manifest comes with someone's branch: it may only name files inside the project, and none in a hidden folder."""
    parts = PurePosixPath(path).parts
    return bool(parts) and not re.search(r'[\\:*?"<>|\x00-\x1f]', path) and not any(p.startswith((".", "/")) for p in parts)


class Hashes:
    """Each file's SHA-256, remembered by size and time so that a second run doesn't read gigabytes again."""

    def __init__(self):
        self.file = ROOT / ".godot" / "asset_hashes.json"
        try:
            self.known = json.loads(self.file.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            self.known = {}

    def of(self, path):
        stat = (ROOT / path).stat()
        key = [stat.st_size, stat.st_mtime_ns]
        old = self.known.get(path)
        if old and old[:2] == key:
            return old[2]
        sha = hashlib.sha256()
        with open(ROOT / path, "rb") as f:
            while block := f.read(1 << 20):
                sha.update(block)
        self.known[path] = [*key, sha.hexdigest()]
        return sha.hexdigest()

    def save(self):
        self.file.parent.mkdir(exist_ok=True)
        self.file.write_text(json.dumps(self.known), encoding="utf-8")


def uploaded_versions(paths):
    """Of these paths, every version any commit's manifest has listed: {(sha, path)}."""
    if not paths:
        return set()
    log = subprocess.run(["git", "-C", str(ROOT), "log", "--all", "--format=", "-p", "-U0", "--", MANIFEST],
                         capture_output=True, check=True).stdout.decode("utf-8", "replace")
    found = set()
    for line in log.splitlines():
        part = line[1:].split("  ", 3)
        if line[:1] in "+-" and len(part) == 4 and part[3] in paths:
            found.add((part[0], part[3]))
    return found


def chosen(path, only):
    return not only or any(path == o or path.startswith(o + "/") for o in only)


def project_paths(given):
    out = []
    for g in given:
        full = Path(g).resolve()
        if not full.is_relative_to(ROOT):
            sys.exit(f"ASSETS FAIL: {g} isn't in the project folder")
        out.append(full.relative_to(ROOT).as_posix())
    return [] if "." in out else out


def megabytes(n):
    return f"{n / 1e6:,.1f} MB"


def get(only, sources=False, replace=False):
    rows = {p: r for p, r in read_manifest().items() if chosen(p, only)
            and (not r[2].startswith(OPTIONAL) or sources and r[2].startswith("ndiv-sources"))}
    if only and not rows:
        sys.exit(f"ASSETS FAIL: {MANIFEST} lists nothing there (Blender files need --sources)")
    bad = [p for p, r in rows.items() if not safe(p) or not ZIP_NAME.fullmatch(r[2])]
    if bad:
        sys.exit(f"ASSETS FAIL: {MANIFEST} has a line that isn't allowed: {bad[0]}")
    hashes = Hashes()
    here = [p for p in rows if (ROOT / p).is_file()]
    print(f"Checking {len(rows)} files ...", flush=True)
    with ThreadPoolExecutor(4) as pool:
        differ = {p: sha for p, sha in zip(here, pool.map(hashes.of, here)) if sha != rows[p][0]}
    old = set(differ) if replace else {p for _sha, p in uploaded_versions(set(differ)) & {(s, p) for p, s in differ.items()}}
    yours = sorted(set(differ) - old)
    want = {}
    for p in set(rows) - set(here) | old:
        want.setdefault(rows[p][2], []).append(p)
    total, count = sum(rows[p][1] for ps in want.values() for p in ps), sum(map(len, want.values()))
    if count:
        print(f"Downloading {count} files, {megabytes(total)}", flush=True)
    lock, done, shown = threading.Lock(), [0, 0], [time.monotonic()]

    def fetch(archive):
        size = sum(rows[p][1] for p in want[archive])
        remote = io.BufferedReader(fetch_preloads.RemoteFile(fetch_preloads.RELEASE + archive), 1 << (23 if size > 5e7 else 18))
        with zipfile.ZipFile(remote) as z:
            for path in sorted(want[archive], key=lambda p: z.getinfo(p).header_offset):  # in order: neighbours share a request
                data = z.read(path)
                if hashlib.sha256(data).hexdigest() != rows[path][0]:
                    raise ValueError(f"{path} in {archive} doesn't match {MANIFEST}")
                to = ROOT / path
                to.parent.mkdir(parents=True, exist_ok=True)
                part = to.with_name(to.name + ".part")
                part.write_bytes(data)
                part.replace(to)
                with lock:
                    done[0] += 1
                    done[1] += len(data)
                    if time.monotonic() - shown[0] > 5:
                        shown[0] = time.monotonic()
                        print(f"  {done[0]} of {count} files, {megabytes(done[1])}", flush=True)

    failed = []
    with ThreadPoolExecutor(4) as pool:
        for archive, job in [(a, pool.submit(fetch, a)) for a in sorted(want)]:
            try:
                job.result()
            except (OSError, KeyError, ValueError, zipfile.BadZipFile) as e:
                failed.append(f"{archive}: {e}")
    hashes.save()
    if yours:
        print(f"Kept {len(yours)} files you changed (put uploads them, get --replace takes the uploaded version):")
        print("\n".join(f"  {p}" for p in yours[:20]) + ("\n  ..." if len(yours) > 20 else ""))
    for f in failed:
        print("FAILED", f)
    print(f"ASSETS {'FAIL' if failed else 'PASS'}: {done[0]} downloaded, {len(rows) - count - len(yours)} already right"
          + (". Run it again to carry on" if failed else ""))
    return 1 if failed else 0


def kind(path):
    """Which zip it goes in. A creator's work stays in zips of its own, so it can be taken down alone (PERMISSIONS.md)."""
    for creator, folders in snapshot.CREATORS.items():
        if path.startswith(folders):
            return creator + "-update"
    if path.endswith(".blend") or "/src/" in path or path.startswith("tools/"):
        return "sources-update"
    return "assets-update"


def upload(files):
    """Attaches the zips to the release, and checks that GitHub got them whole."""
    try:
        subprocess.run(["gh", "release", "upload", TAG, "-R", REPO, *map(str, files)], check=True)
        out = subprocess.run(["gh", "api", f"repos/{REPO}/releases/tags/{TAG}"], check=True, capture_output=True).stdout
    except FileNotFoundError:
        sys.exit("ASSETS FAIL: GitHub's gh tool isn't installed (winget install GitHub.cli, then gh auth login). Nothing was uploaded")
    except subprocess.CalledProcessError:
        sys.exit(f"ASSETS FAIL: GitHub refused. It needs gh auth login and write access to {REPO}. {MANIFEST} is unchanged")
    sizes = {a["name"]: a["size"] for a in json.loads(out)["assets"]}
    for f in files:
        if sizes.get(f.name) != f.stat().st_size:
            sys.exit(f"ASSETS FAIL: {f.name} didn't arrive whole. {MANIFEST} is unchanged: run put again")


def put(only, yes=False):
    rows, hashes = read_manifest(), Hashes()
    listed = subprocess.run(["git", "-C", str(ROOT), "ls-files", "-z", "--others", "--", *(only or FOLDERS)],
                            capture_output=True, check=True).stdout.decode("utf-8").split("\0")
    found = [p for p in listed if p.rsplit(".", 1)[-1].lower() in snapshot.BINARY and p.startswith(tuple(f + "/" for f in FOLDERS))
             and not p.startswith(snapshot.KEEP_IN_GIT)]
    held = [p for p in found if p.startswith(snapshot.HELD_BACK + snapshot.INTERNAL) or snapshot.NOT_OURS.match(p) or not safe(p)]
    found = sorted(set(found) - set(held))
    with ThreadPoolExecutor(4) as pool:
        changed = {p: s for p, s in zip(found, pool.map(hashes.of, found)) if p not in rows or rows[p][0] != s}
    hashes.save()
    old = {p for s, p in uploaded_versions(set(changed)) if changed[p] == s}
    send = [p for p in changed if p not in old]
    if held:
        print(f"Left out {len(held)} files that may not be public (docs/handoff/ASSETS_AND_LICENCES.md), e.g. {held[0]}")
    if old:
        print(f"Left out {len(old)} files that are an earlier upload, not a change of yours: run get, e.g. {min(old)}")
    if not send:
        print("ASSETS PASS: nothing to upload")
        return 0
    ready, zips, size = {}, {}, {}
    for p in send:
        raw = (ROOT / p).read_bytes()
        data, plain = snapshot.clean(p, raw)  # (blanks the user name in a .blend's paths)
        name = None if p.endswith(".blend") else snapshot.HOME.search(plain)
        ready[p] = (hashlib.sha256(data).hexdigest(), len(data))
        note = "changed" if p in rows else "new"
        if name:
            note += f", HOLDS A FOLDER PATH WITH A USER NAME: {name.group(2).decode('latin-1')}"
        print(f"  {note:8} {megabytes(len(data)):>10}  {p}")
        k = kind(p)
        if k not in zips or size[k] + len(data) > snapshot.ZIP_MAX:
            zips.setdefault(k, []).append([])
            size[k] = 0
        zips[k][-1].append(p)
        size[k] += len(data) + 300
    print(f"{len(send)} files, {megabytes(sum(n for _s, n in ready.values()))}. They become PUBLIC at github.com/{REPO}, for good.\n"
          "Only upload what you made or may share, and record who made it in docs/handoff/ASSETS_AND_LICENCES.md.")
    if not yes:
        try:
            answer = input("Upload them? [y/N] ")
        except EOFError:
            answer = ""
        if answer.strip().lower() not in ("y", "yes"):
            print("Nothing uploaded")
            return 1
    with tempfile.TemporaryDirectory() as temp:
        files = []
        for k, parts in zips.items():
            for paths in parts:
                mark = hashlib.sha256("".join(ready[p][0] + p for p in paths).encode()).hexdigest()[:8]
                f = Path(temp) / f"ndiv-{k}-{time.strftime('%Y%m%d-%H%M%S')}-{mark}.zip"  # (sorts after the numbered ones)
                with zipfile.ZipFile(f, "w", zipfile.ZIP_STORED) as z:
                    for p in paths:
                        data = snapshot.clean(p, (ROOT / p).read_bytes())[0]
                        if hashlib.sha256(data).hexdigest() != ready[p][0]:
                            sys.exit(f"ASSETS FAIL: {p} changed while it was being packed. Nothing was uploaded")
                        z.writestr(zipfile.ZipInfo(p, (2026, 1, 1, 0, 0, 0)), data)
                        rows[p] = (*ready[p], f.name)
                files.append(f)
        upload(files)
        write_manifest(rows)
        for f in files:  # a cleaned .blend: keep the uploaded bytes here too, or it would look changed for ever
            with zipfile.ZipFile(f) as z:
                for p in z.namelist():
                    if p.endswith(".blend") and hashes.of(p) != rows[p][0]:
                        (ROOT / p).write_bytes(z.read(p))
    bare = [p for p in send if not (ROOT / (p + ".import")).exists() and p.endswith((".glb", ".png", ".jpg", ".wav", ".ogg", ".mp3"))]
    print(f"ASSETS PASS: {len(send)} files uploaded. Now commit {MANIFEST} and the .import files with your code")
    if bare:
        print(f"  {len(bare)} have no .import file yet: open the project in Godot once first, e.g. {bare[0]}")
    return 0


def main():
    a = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = a.add_subparsers(dest="do", required=True)
    g = sub.add_parser("get", help="download what is missing or out of date")
    g.add_argument("--sources", action="store_true", help="the Blender and other source files too")
    g.add_argument("--replace", action="store_true", help="take the uploaded version of files you changed")
    p = sub.add_parser("put", help="upload what you added or changed")
    p.add_argument("--yes", action="store_true", help="don't ask")
    for s in (g, p):
        s.add_argument("paths", nargs="*", help="only these files or folders")
    o = a.parse_args()
    only = project_paths(o.paths)
    return get(only, o.sources, o.replace) if o.do == "get" else put(only, o.yes)


if __name__ == "__main__":
    sys.exit(main())
