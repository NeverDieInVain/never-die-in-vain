#!/usr/bin/env python
"""CHANGES FOR MODDERS (the Developer 2026-12-26: a "what changed for modders" list with each update): tools/modkit/MOD_CHANGES.txt, in
the modding kit as mods/MODDING_KIT/MOD_CHANGES.txt. Made by comparing this tree with the last release's commit: the values in
the game's data files, the keys the game reads (tools/modkit/mod_reference.json), and the pictures, sounds and models moved,
taken out, added or changed. The newest version is on top; the older ones below it are kept as they were.

  python tools/mod_changes.py            writes the section for this version (project.godot's), over the one it had
  python tools/mod_changes.py --check    the file is up to date (exit 1 if not; tools/export_release.sh asks)
  python tools/mod_changes.py --released [commit]   once a version is out: the next list counts from that commit (HEAD), kept in
                                                    tools/release/last_release.json
  python tools/mod_changes.py --since <commit> --print   any two: prints it, writes nothing
"""
import argparse, fnmatch, json, os, re, subprocess, sys

sys.stdout.reconfigure(encoding="utf8")
os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
sys.path.insert(0, "tools")
from check_mod_reference import Patterns

OUT = "tools/modkit/MOD_CHANGES.txt"
LAST = "tools/release/last_release.json"
REF = "tools/modkit/mod_reference.json"
MEDIA = ["assets", "audio", "shaders"]
PER_FILE, PER_LIST = 40, 60
HEAD = """CHANGES FOR MODDERS

What changed in the game's own files with each version. If a mod of yours names a file or key
listed here, check it. Made automatically by comparing the two versions.
MODS in the main menu lists what the game left out of each mod you have on.
"""


def git(*a):
    return subprocess.run(["git", *a], capture_output=True, check=True).stdout


def old(commit, path):
    r = subprocess.run(["git", "show", "%s:%s" % (commit, path)], capture_output=True)
    return r.stdout if r.returncode == 0 else None


def new(path):
    return open(path, "rb").read() if os.path.exists(path) else None


def js(b):
    return None if b is None else json.loads(b.decode("utf-8-sig"))


def short(v):
    s = json.dumps(v, ensure_ascii=False)
    return s if len(s) <= 60 else s[:57] + "..."


def by_id(v):
    """A list of records each with its own "id", as {id: record}; else None."""
    if not isinstance(v, list) or not v or not all(isinstance(r, dict) and isinstance(r.get("id"), (str, int, float)) for r in v):
        return None
    d = {str(r["id"]): r for r in v}
    return d if len(d) == len(v) else None


def diff(a, b, at=""):
    """[(sign, key path, text)]: + added, - taken out, ~ changed."""
    ia, ib = by_id(a), by_id(b)
    if ia is not None and ib is not None:
        a, b = ia, ib
    if isinstance(a, dict) and isinstance(b, dict):
        out = []
        for k in list(a) + [k for k in b if k not in a]:
            if str(k).startswith("_") or k == "about":
                continue
            p = "%s.%s" % (at, k) if at else str(k)
            if k not in b:
                out.append(("-", p, short(a[k])))
            elif k not in a:
                out.append(("+", p, short(b[k])))
            else:
                out += diff(a[k], b[k], p)
        return out
    return [] if a == b else [("~", at or "(the whole file)", "%s -> %s" % (short(a), short(b)))]


def lines(rows, most, pad="    "):
    out = []
    for s, p, t in rows[:most]:
        out.append("%s%s %s%s" % (pad, s, p, ": " + t if t else ""))
    if len(rows) > most:
        out.append("%s  and %d more" % (pad, len(rows) - most))
    return out


def ref_rows(a, b):
    """The keys the game reads, by the reference: [(path, rows)]."""
    out = []
    fa = {f["path"]: f for f in a["files"] if f["status"] in ("mod", "content")}
    fb = {f["path"]: f for f in b["files"] if f["status"] in ("mod", "content")}
    for p in list(fa) + [p for p in fb if p not in fa]:
        if p not in fb:
            out.append((p, [("-", "(the file)", "no longer read")]))
            continue
        if p not in fa:
            out.append((p, [("+", "(the file)", fb[p]["title"])]))
            continue
        ka, kb = ({k["key"]: k for k in f[p]["keys"]} for f in (fa, fb))
        rows = [("-", k, "") for k in ka if k not in kb]
        rows += [("+", k, str(kb[k].get("meaning", ""))[:100]) for k in kb if k not in ka]
        for k in ka:
            if k in kb:
                for what in ("type", "min", "max", "default", "enum", "required"):
                    if ka[k].get(what) != kb[k].get(what):
                        rows.append(("~", k, "%s %s -> %s" % (what, short(ka[k].get(what)), short(kb[k].get(what)))))
        if rows:
            out.append((p, rows))
    return out


def section(ver, last):
    commit = last["commit"]
    cfg = open("export_presets.cfg", encoding="utf8").read()
    skip = [s.strip() for s in re.search(r'^exclude_filter="([^"]*)"', cfg, re.M).group(1).split(",") if s.strip()]
    ref_new, ref_old = js(new(REF)), js(old(commit, REF))
    pats = Patterns(ref_new["files"])

    def shown(p):
        if p.endswith((".import", ".uid", ".gd", ".md", ".blend", ".gdignore")) or any(fnmatch.fnmatch(p, s) for s in skip):
            return False
        e = pats.entry_of(p)
        return e is None or e["status"] not in ("dev", "locked", "tool")

    # (tracked files, with the tree as it stands; -z: names as they are)
    raw = git("diff", "--name-status", "-M90%", "-z", commit, "--", "data", *MEDIA).decode("utf8").split("\0")
    data, gone, moved, added, changed = [], [], [], [], []
    i = 0
    while i < len(raw) - 1:
        st = raw[i][0]
        if st in "RC":
            a, b = raw[i + 1], raw[i + 2]
            i += 3
            if st == "R" and shown(a):
                moved.append(("~", a, "now " + b if shown(b) else "taken out"))
            continue
        p = raw[i + 1]
        i += 2
        if not shown(p):
            continue
        if st == "D":
            gone.append(("-", p, ""))
        elif p.startswith("data/") and p.endswith(".json"):
            (added if st == "A" else data).append(("+", p, ""))
        else:
            (added if st == "A" else changed).append(("+" if st == "A" else "~", p, ""))
    out = ["%s (since %s)" % (ver, last["version"]), ""]
    out[1] = "-" * len(out[0])
    body = []
    if gone or moved:
        body += ["Taken out or moved (a mod that replaces or uses one of these must change)"] + lines(gone + moved, 10 ** 6, "  ") + [""]
    keys = ref_rows(ref_old, ref_new) if ref_old else []
    if keys:
        body.append("What the game reads (MOD_REFERENCE.md)")
        for p, rows in keys:
            body += ["  " + p] + lines(rows, PER_FILE)
        body.append("")
    dl = []
    for _, p, _ in data:
        rows = diff(js(old(commit, p)), js(new(p)))
        if rows:
            dl += ["  " + p] + lines(rows, PER_FILE)
    if dl:
        body += ["Values changed in the game's data files (a mod with its own whole copy keeps the old ones)"] + dl + [""]
    if added:
        body += ["New files"] + lines(added, PER_LIST, "  ") + [""]
    if changed:
        body += ["Pictures, sounds and models changed (a mod's own still replace them)"] + lines(changed, PER_LIST, "  ") + [""]
    if not (gone or moved or keys):
        body = ["No file or key a mod can use was taken out, moved or renamed."] + ([""] if body else []) + body
    while body and body[-1] == "":
        body.pop()
    return "\n".join(out + body) + "\n"


def older(text, ver):
    """The sections of a written file but this version's, each as it was."""
    out = []
    for s in re.split(r"(?m)^(?=\S+ \(since [^)]+\)\n-+\n)", text)[1:]:
        if s.split(" ", 1)[0] != ver:
            out.append(s.strip("\n") + "\n")
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--check", action="store_true")
    ap.add_argument("--released", nargs="?", const="HEAD")
    ap.add_argument("--since")
    ap.add_argument("--print", action="store_true", dest="show")
    a = ap.parse_args()
    ver = re.search(r'^config/version="([^"]+)"', open("project.godot", encoding="utf8").read(), re.M).group(1)
    if a.released:
        c = git("rev-parse", "--short=12", a.released).decode().strip()
        v = re.search(r'^config/version="([^"]+)"', old(c, "project.godot").decode("utf8"), re.M).group(1)
        with open(LAST, "w", encoding="utf8", newline="\n") as f:
            f.write(json.dumps({"version": v, "commit": c}) + "\n")
        return print("MOD CHANGES: the next list counts from %s, %s" % (v, c))
    last = {"version": a.since, "commit": a.since} if a.since else json.load(open(LAST, encoding="utf8"))
    if last["version"] == ver and not a.since:
        sys.exit("MOD CHANGES: project.godot still has the last release's version, %s: raise it first" % ver)
    sec = section(ver, last)
    if a.show:
        return print(sec)
    was = open(OUT, encoding="utf8").read() if os.path.exists(OUT) else ""
    text = "\n\n".join([HEAD.strip("\n") + "\n"] + [sec] + older(was, ver))
    if a.check:
        if text != was:
            sys.exit("MOD CHANGES: %s is out of date: run python tools/mod_changes.py and commit it" % OUT)
        return print("MOD CHANGES: up to date")
    with open(OUT, "w", encoding="utf8", newline="\n") as f:
        f.write(text)
    print("MOD CHANGES: %s, %s since %s" % (OUT, ver, last["version"]))


if __name__ == "__main__":
    main()
