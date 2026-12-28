"""Exercise the public Mission Kit through the adjacent encrypted game, without player saves."""
import argparse
import json
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory
import zipfile


def read(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def check(condition, message):
    if not condition:
        raise RuntimeError(message)


def run(kit, *args, reject=None):
    command = [sys.executable, "-B", str(kit / "mission.py"), *map(str, args)]
    result = subprocess.run(command, capture_output=True, encoding="utf-8", timeout=2100)
    check(result.stdout, result.stderr)
    data = json.loads(result.stdout)
    if reject is None:
        check(result.returncode == 0 and data.get("ok"), result.stdout[-600:])
    else:
        check(result.returncode == 2 and not data.get("ok") and reject in data["error"], result.stdout[-600:])
    print("PASS", args[0], "(expected rejection)" if reject else "", flush=True)
    return data


def smoke(kit, _work):
    example = kit / "examples/asagiri.ndiv"
    info = run(kit, "validate", example)
    check(info["map"] == "asagiri" and info["takeover"], "Package did not offer a TSF")
    convoy = run(kit, "validate", kit / "examples/five-lanterns.json")
    check(convoy["map"] == "sakaigawa" and convoy["takeover"], "Five Lanterns could not be flown")
    hold = run(kit, "validate", kit / "examples/thirty-minute-hold.json")
    check(hold["map"] == "kitayama" and hold["objectives"] == 1, "Missing wave defence")
    rising = run(kit, "validate", kit / "examples/rising-tide.json")
    check(rising["map"] == "kitayama" and rising["objectives"] == 1, "Missing progressive defence")
    pdf = (kit / "PLAYER_MANUAL.pdf").read_bytes()
    check(pdf.startswith(b"%PDF-") and pdf.rstrip().endswith(b"%%EOF"), "Invalid illustrated guide")
    manual = (kit / "PLAYER_MANUAL.txt").read_text(encoding="utf-8-sig")
    source = Path(__file__).resolve().parents[1] / "data/mission_builder_manual.txt"
    check(manual == source.read_text(encoding="utf-8-sig") and manual.count("\n## ") == 12,
          "Player manual missing or out of date")
    catalogue = run(kit, "catalogue")
    schema = read(kit / "plan.schema.json")
    interval = schema["$defs"]["group"]["properties"]["repeat_s"]
    check(catalogue["waves"]["repeat_s"] == [interval["minimum"], interval["maximum"]],
          "Wave interval limits differ from the game")
    ramp = schema["$defs"]["ramp"]["properties"]
    check(set(catalogue["waves"]["mixes"]) == set(ramp["mix"]["enum"]), "Wave types differ")
    check(catalogue["cues"] == read(kit / "cp.json"), "CP lines out of date")
    maps = set(catalogue["maps"])
    check(maps == set(read(kit / "maps.json")) == set(schema["properties"]["map"]["enum"]), "Map IDs out of date")
    check(set(catalogue["units"]) == set(schema["$defs"]["group"]["properties"]["unit"]["enum"]), "Unit IDs out of date")
    print("Checked public catalogue against the game", flush=True)


def author(kit, work):
    draft, routed = work / "draft.json", work / "routed.json"
    run(kit, "template", "--map", "asagiri", "--template", "Convoy escort", "--out", draft)
    context = run(kit, "terrain", "--map", "asagiri", "--center", "0", "0")
    check(len(context["east_south_elevation_hazard"]) == 121, "Missing terrain samples")
    result = run(kit, "route", draft, "--group", "steel", "--roads", "--out", routed)
    check("Undo" not in result["route"] and "steel • leg" not in result["terrain"], "Unsafe or misleading CLI route")
    check(run(kit, "review", routed)["map"] == "asagiri", "Rerouted on wrong map")
    bad = read(routed)
    bad["start"]["takeover"] = ["steel"]
    path = work / "invalid.json"
    path.write_text(json.dumps(bad), encoding="utf-8")
    run(kit, "validate", path, reject="Takeover")


def crossing(kit, work):
    # Regression from a blind agent test. The original coarse grid skipped the
    # Sakaigawa river between path nodes and suggested a route through water.
    area = run(kit, "terrain", "--map", "sakaigawa", "--center", "-1000", "-300", "--grid")
    check(any(r["segments"] for r in area["waterways"]), "Missing Sakaigawa river")
    check(len(area["grid"]["rows"]) == 12, "Expected headings and eleven height rows")
    plan = read(kit / "examples/first-stand.json")
    plan.update(map="sakaigawa", start={"view":"spectator", "takeover":[]}, objectives=[],
                groups={"steel":dict(unit="mbt", count=8, at=[-1300,-300], heading_deg=90,
                                     spacing_m=22, formation="column",
                                     orders=[{"do":"wait","seconds":26}, {"do":"move","to":"extract_1"}])},
                events=[dict(id="dock", when="route", source="steel", action="stage", text="Load"),
                        dict(id="clear", when="time", after="dock", value=24, action="win"),
                        dict(id="deadline", when="time", value=360, action="lose")])
    path, output = work / "cross.json", work / "unsafe.json"
    path.write_text(json.dumps(plan), encoding="utf-8")
    result = run(kit, "review", path)
    check("water" in result["terrain"] and any("deadline" in s for s in result["notes"]), "Missing crossing or deadline risk")
    run(kit, "route", path, "--group", "steel", "--roads", "--out", output, reject="No dry route")
    check(not output.exists(), "Rejected route was written")


def trial(kit, work):
    best = work / "tested.json"
    data = run(kit, "balance", kit / "examples/first-stand.json", "--seconds", "8", "--out", best)
    check(data["status"] == "passed" and len(data["trials"]) == 2, "Expected two scored trials")
    first, second = data["trials"]
    check("line" in first["events_s"] and "center_m" in first["groups"]["steel"], "Missing playtest diagnostics")
    check(first["groups"]["north"]["total"] == 40 and second["groups"]["north"]["total"] == 48,
          "Suggested adjustment was not retested")
    selected = data["trials"][data["selected_index"]]
    check(read(best)["groups"]["north"]["count"] == selected["groups"]["north"]["total"], "Saved wrong trial")
    rear = run(kit, "simulate", kit / "examples/rear-guard.json", "--seconds", "80")
    check(rear["status"] in ("passed", "failed") and "hold" in rear["events"], "Timed defence did not resolve")
    print(rear["summary"], flush=True)
    ramp = run(kit, "simulate", kit / "examples/rising-tide.json", "--seconds", "220")
    herd = ramp["groups"]["assault"]
    check(herd["wave_no"] == 8 and herd["target_alive"] == 60 and herd["alive"] <= 60,
          "Wrong wave clock or target")
    check(herd["laser_deployments"] >= 1 and herd["fort_deployments"] >= 1,
          "Expected both specialist classes")


def mods(kit, work):
    folder = work / "folder mods"
    archive = work / "zip mods"
    folder.mkdir()
    archive.mkdir()
    source = kit / "examples/rear-guard.json"
    flags = ["--mod", "kit_test", "--key", "guard"]
    install = ["install", source, *flags, "--mods-dir", folder]
    saved = run(kit, *install)
    before = Path(saved["path"]).read_bytes()
    run(kit, "install", kit / "examples/last-line.json", *flags, "--mods-dir", folder, reject="already installed")
    check(Path(saved["path"]).read_bytes() == before, "Collision overwrote a mission")
    package = archive / "kit_test.zip"
    run(kit, "package", source, *flags, "--out", package)
    with zipfile.ZipFile(package) as z:
        # Godot may also emit a directory record for the path passed to start_file().
        prefix = "data/custom_missions/kit_test/"
        paths = [i.filename for i in z.infolist() if not i.is_dir()]
        check(sorted(paths) == sorted(["mod.json", prefix + "guard.json"]), "Unexpected ZIP files")
        check(all(prefix.startswith(i.filename) and i.file_size == 0 for i in z.infolist() if i.is_dir()),
              "Unexpected ZIP directory")
        check(z.testzip() is None and json.loads(z.read(prefix + "guard.json")) == read(source),
              "Damaged ZIP or altered mission")
    for location in (folder, archive):
        loaded = run(kit, "verify", "--mod", "kit_test", "--mods-dir", location)
        check([m["title"] for m in loaded["missions"]] == [read(source)["title"]], "Wrong mounted mission")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--kit", type=Path, required=True)
    parser.add_argument("--case", choices=("smoke", "author", "crossing", "trial", "mods", "all"), default="smoke")
    args = parser.parse_args()
    for test in (smoke, author, crossing, trial, mods):
        if args.case in ("all", test.__name__):
            with TemporaryDirectory(prefix="mission-test-") as temp:
                test(args.kit.resolve(), Path(temp))
