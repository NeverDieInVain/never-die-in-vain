#!/usr/bin/env python3
"""Summarise the Developer's DEV FLAG log (docs/dev_flags.md).

    python tools/dev_flags_report.py [path/to/dev_flags.jsonl] [--since YYYY-MM-DD] [--all]

Default path: %APPDATA%/Godot/app_userdata/NDIV/dev_flags.jsonl (the Developer's real
log; tests write test_dev_flags.jsonl beside it). Each flag can name several lines (everything on
the air, or ended within 3 s); the line most likely meant is the first one that was still audible
(else the newest). Prints: flags by voice, by line id (with file, where, text), by reason, and the
"no line" flags with their context. --all counts every line in a flag, not just the likely one.
"""
import json
import os
import sys
from collections import Counter, defaultdict


def default_path():
    base = os.environ.get("APPDATA") or os.path.expanduser("~/.local/share")
    return os.path.join(base, "Godot", "app_userdata", "NDIV", "dev_flags.jsonl")


def likely(entry):
    lines = entry.get("lines") or []
    for ln in lines:
        if ln.get("audible"):
            return ln
    return lines[0] if lines else None


def main(argv):
    args = [a for a in argv if not a.startswith("--")]
    since = ""
    if "--since" in argv:
        i = argv.index("--since")
        since = argv[i + 1] if i + 1 < len(argv) else ""
        if since in args:
            args.remove(since)
    count_all = "--all" in argv
    path = args[0] if args else default_path()
    if not os.path.exists(path):
        print("no log at %s" % path)
        return 1
    entries = []
    with open(path, encoding="utf-8") as f:
        for n, raw in enumerate(f, 1):
            raw = raw.strip()
            if not raw:
                continue
            try:
                e = json.loads(raw)
            except json.JSONDecodeError:
                print("(line %d unreadable, skipped)" % n)
                continue
            if since and str(e.get("wall", "")) < since:
                continue
            entries.append(e)
    try:
        sys.stdout.reconfigure(encoding="utf-8")
    except AttributeError:
        pass
    print("DEV FLAGS: %d flags in %s" % (len(entries), path))
    if not entries:
        return 0
    print("  %s .. %s" % (entries[0].get("wall", "?"), entries[-1].get("wall", "?")))
    by_voice = Counter()
    by_id = defaultdict(list)
    reasons = Counter()
    no_line = []
    for e in entries:
        reasons[e.get("reason") or "-"] += 1
        picked = (e.get("lines") or []) if count_all else ([likely(e)] if likely(e) else [])
        if not picked:
            no_line.append(e)
            continue
        for ln in picked:
            by_voice["%s (%s)" % (ln.get("voice") or "?", ln.get("speaker_name") or ln.get("speaker") or "?")] += 1
            by_id[ln.get("id", "?")].append((e, ln))

    print("\nBY VOICE (flags)")
    for v, c in by_voice.most_common():
        print("  %3d  %s" % (c, v))

    print("\nBY LINE (most flagged first)")
    for lid, hits in sorted(by_id.items(), key=lambda kv: (-len(kv[1]), kv[0])):
        e, ln = hits[-1]
        files = ", ".join(ln.get("files") or []) or "(no file)"
        rs = Counter(h[0].get("reason") or "-" for h in hits)
        where = sorted({h[1].get("where", "?") for h in hits})
        text = (ln.get("subtitle") or ln.get("en") or "").replace("\n", " / ")
        print("  %3d  %-28s %-10s %s" % (len(hits), lid, ln.get("voice") or "?", "/".join(where)))
        print("       %s" % files)
        if text:
            print("       \"%s\"" % (text[:110] + ("..." if len(text) > 110 else "")))
        if ln.get("generated"):
            g = ln["generated"]
            print("       generated pilot: voice %s, line %s" % (g.get("voice_key"), g.get("lid")))
        if any(k != "-" for k in rs):
            print("       reasons: %s" % ", ".join("%s x%d" % kv for kv in rs.most_common()))
        ctx = e.get("context", {})
        print("       last: %s  %s%s  build %s" % (e.get("wall", "?"), ctx.get("mission", ""),
              (" beat " + ctx["beat"]) if ctx.get("beat") else (" area " + ctx["area"]) if ctx.get("area") else "",
              e.get("commit", "?")))

    print("\nBY REASON")
    for r, c in reasons.most_common():
        print("  %3d  %s" % (c, r))

    if no_line:
        print("\nNO LINE ON THE AIR (%d): flagged something else?" % len(no_line))
        for e in no_line:
            ctx = e.get("context", {})
            bits = ["%s=%s" % (k, ctx[k]) for k in ("scene", "mission", "beat", "area", "phase", "mission_t", "radio_t") if k in ctx]
            print("  %s  %s  %s" % (e.get("wall", "?"), e.get("reason") or "", "  ".join(bits)))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
