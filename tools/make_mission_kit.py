"""Assemble the public mission data and helpers next to the Windows release executable."""
import argparse
import json
from pathlib import Path
import shutil
import tempfile

ROOT = Path(__file__).resolve().parents[1]
KIT = ROOT / "tools" / "mission_kit"
# Only ship public files, even when developers have local drafts next to the helper.
# 0.7.9 ships GAME OPERATIONS as the game's custom missions (the Developer 2026-12-19: "make sure your version is what
# will eventually be in game for 0.7.9"), so the kit is the operations kit: its guide, the per-mission sheets, two
# examples, check-operation.cmd and test-operation.cmd. The MISSION BUILDER's kit (mission.py, plans, manual) stays in the project.
FILES = {
    "README.md": "kit_README.md", "AGENTS.md": "kit_AGENTS.md", "CLAUDE.md": "kit_AGENTS.md",
    "OPERATIONS.md": "OPERATIONS.md", "check-operation.cmd": "check-operation.cmd",
    "test-operation.cmd": "test-operation.cmd", "operation.schema.json": "operation.schema.json",
}


def matches(expected, existing):
    # A repeated --no-export may reuse a clean kit, never ship local drafts or stale files.
    if not existing.is_dir() or existing.is_symlink():
        return False
    entries = {p.relative_to(existing): p for p in existing.rglob("*")}
    if entries.keys() != {p.relative_to(expected) for p in expected.rglob("*")}:
        return False
    for name, item in entries.items():
        public = expected / name
        if item.is_symlink() or item.is_dir() != public.is_dir():
            return False
        if public.is_file() and (not item.is_file() or item.read_bytes() != public.read_bytes()):
            return False
    return True


def build(directory):
    directory.mkdir(parents=True, exist_ok=True)
    destination = directory / "MISSION_KIT"
    sources = {name: KIT / source for name, source in FILES.items()}
    for sheet in sorted((KIT / "operations").glob("*.json")):
        sources["operations/" + sheet.name] = sheet  # (GAME OPERATIONS' per-mission sheets: tools/mission_kit_sheets.gd)
    sources["examples/sado-orbital-drop.json"] = ROOT / "data/operations/sado_orbital_drop.json"
    sources["examples/seawall-hold-out.json"] = ROOT / "data/operations/seawall_hold_out.json"
    sources["examples/line-twenty-minutes.json"] = ROOT / "data/operations/line_cull_twenty.json"
    sources["examples/seawall-no-end.json"] = ROOT / "data/operations/seawall_no_end.json"  # (list item 54: the one with no clock)
    for ex in sorted((KIT / "op_examples").glob("*.json")):
        sources["examples/" + ex.name] = ex  # (kit-only examples: placed units and events, not in the game's list)
    with tempfile.TemporaryDirectory(dir=directory) as work:
        tree = Path(work) / "MISSION_KIT"
        for name, source in sources.items():
            if source.is_symlink() or not source.is_file():
                raise SystemExit(f"Missing public mission file {source}")
            out = tree / name
            out.parent.mkdir(parents=True, exist_ok=True)
            if source.suffix == ".json":
                obj = json.loads(source.read_text(encoding="utf-8-sig"))
                if name.startswith("examples/") and obj.get("format") != "ndiv.variant.1":
                    raise SystemExit(f"Unexpected example format in {source}")
            if name.endswith(".cmd"):
                out.write_bytes(source.read_text(encoding="ascii").replace("\r\n", "\n").replace("\n", "\r\n").encode("ascii"))
            else:
                shutil.copyfile(source, out)
        if destination.exists() or destination.is_symlink():
            if not matches(tree, destination):
                raise SystemExit(f"{destination} differs from the public kit. Use a clean output folder.")
        else:
            tree.rename(destination)
    print(f"{destination} ({len(sources)} files)")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, required=True, help="clean release folder")
    build(parser.parse_args().out)
