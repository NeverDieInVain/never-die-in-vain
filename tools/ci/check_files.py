#!/usr/bin/env python3
"""Checks every tracked file: JSON parses, no keys, and nothing that belongs outside git.

  python tools/ci/check_files.py

What is held back comes from tools/public_snapshot.py. Prints a line per problem; exit 1 if any.
Never prints a key it finds.
"""
import json
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
sys.path.insert(0, str(ROOT / "tools"))
import public_snapshot as snapshot  # noqa: E402

PRIVATE = snapshot.HELD_BACK + snapshot.INTERNAL + (".godot/", "bugreports/")
KEYS = {
    "OpenRouter key": rb"sk-or-v1-[0-9a-f]{32}",
    "ElevenLabs key": rb"\bsk_[0-9a-f]{40}",
    "Meshy key": rb"\bmsy_[A-Za-z0-9]{20}",
    "GitHub token": rb"\bgh[pousr]_[A-Za-z0-9]{36}|\bgithub_pat_[A-Za-z0-9_]{40}",
    "AWS key": rb"\bAKIA[0-9A-Z]{16}\b",
    "private key": rb"-----BEGIN [A-Z ]*PRIVATE KEY-----",
    "Discord webhook": rb"discord(?:app)?\.com/api/webhooks/\d+/[\w-]{20}",
}
KEYS = {name: re.compile(pattern) for name, pattern in KEYS.items()}
FAKE_KEYS = {"scripts/bug_note_test.gd"}  # made-up keys: it tests that a bug report hides them


def problems(path, data):
    if path.startswith(PRIVATE) or path.endswith("export_credentials.cfg"):
        yield "is held back from the public repo (docs/handoff/ASSETS_AND_LICENCES.md)"
    if path.rsplit(".", 1)[-1].lower() in snapshot.BINARY and not path.startswith(snapshot.KEEP_IN_GIT):
        yield "is a binary asset: those go in the release zips, not in git"
    if path.endswith(".json"):
        try:
            json.loads(data.decode("utf-8-sig"))
        except ValueError as e:
            yield f"isn't valid JSON: {e}"
    if path not in FAKE_KEYS:
        for name, pattern in KEYS.items():
            m = pattern.search(data)
            if m:
                line = data.count(b"\n", 0, m.start()) + 1
                yield f"line {line} looks like it holds a {name}"


def main():
    listed = subprocess.run(["git", "-C", str(ROOT), "ls-files", "-z"], capture_output=True, check=True).stdout
    paths = [p for p in listed.decode("utf-8").split("\0") if p]
    bad = 0
    for path in paths:
        for what in problems(path, (ROOT / path).read_bytes()):
            print(f"{path}: {what}")
            bad += 1
    print(f"FILES {'FAIL' if bad else 'PASS'}: {len(paths)} files, {bad} problems")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
