"""Run the shipped MISSION_KIT's check-operation.cmd and test-operation.cmd against the game beside it, as an AI assistant
would: an example operation passes and gets its picture, a broken copy (in a folder with spaces) is refused with both its
problems named and placed, and a one-minute test flight writes its report."""
import argparse
import json
from pathlib import Path
import shutil
import subprocess
import tempfile


def call(kit, script, *args):
    # (cmd /s /c ""script" "arg"": the quoting that survives spaces in every path)
    line = f'cmd /s /c ""{kit / script}" ' + " ".join(f'"{a}"' for a in args) + '"'
    run = subprocess.run(line, capture_output=True, encoding="utf-8", errors="replace", timeout=900, shell=False)
    at = run.stdout.find("\n{") + 1 if not run.stdout.startswith("{") else 0
    if not run.stdout[at:].startswith("{"):
        raise SystemExit(f"{script} gave no result (exit {run.returncode}): {run.stdout[-800:]} {run.stderr[-300:]}")
    return run.returncode, json.JSONDecoder().raw_decode(run.stdout[at:])[0]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--kit", type=Path, required=True, help="the MISSION_KIT folder next to NDIV.exe")
    kit = parser.parse_args().kit.resolve()
    example = kit / "examples" / "seawall-hold-out.json"
    pic = Path(tempfile.mkdtemp(prefix="ndiv op picture ")) / "the map.png"
    rc, data = call(kit, "check-operation.cmd", example, pic)
    drawn = pic.is_file() and pic.read_bytes()[:4] == b"\x89PNG"
    shutil.rmtree(pic.parent, ignore_errors=True)
    if not drawn:
        raise SystemExit(f"no picture of the example operation: {data}")
    if rc != 0 or not data.get("ok") or "no breach" not in data.get("orders", ""):
        raise SystemExit(f"the example operation didn't pass: {data}")
    print("PASS example:", data["orders"])
    with tempfile.TemporaryDirectory(prefix="ndiv op check ") as work:
        broken = Path(work) / "my broken operation.json"
        doc = json.loads(example.read_text(encoding="utf-8-sig"))
        doc.setdefault("changes", {})["events"] = [{"id": "bad", "when": {"t": 5}, "do": [["ally_order", "op_nobody", "hold"]]}]
        doc["changes"]["weather"] = "sunny spells"
        broken.write_text(json.dumps(doc), encoding="utf-8")
        rc, data = call(kit, "check-operation.cmd", broken)
        paths = [p.get("path", "") for p in data.get("problems", [])]
        if rc == 0 or data.get("ok") or "op_nobody" not in json.dumps(data) \
                or "changes.weather" not in paths or not any(p.startswith("changes.events[0]") for p in paths):
            raise SystemExit(f"a broken operation's two problems weren't both named: {data}")
        print("PASS broken file refused:", ", ".join(paths))
        report = Path(work) / "the report.json"
        rc, data = call(kit, "test-operation.cmd", example, "1", report)
        if rc != 0 or data.get("schema") != "ndiv.test.1" or data.get("ran_s", 0) < 50 or json.loads(report.read_text(encoding="utf-8")) != data:
            raise SystemExit(f"the test flight gave no report (exit {rc}): {str(data)[:600]}")
        print("PASS test flight:", data["ended"], data["ran_s"], "s;", len(data["log"]), "log lines")


if __name__ == "__main__":
    main()
