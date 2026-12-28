"""Drive the installed game's built-in mission tools. Python 3.9+, standard library."""
import argparse
import json
import math
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import threading
import time

HERE = Path(__file__).resolve().parent
DEFAULT_EXE = HERE.parent / "NDIV.exe"
ACTIONS = ("catalogue", "template", "terrain", "validate", "review", "route",
           "simulate", "balance", "install", "verify", "package")


def command():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("action", choices=ACTIONS)
    p.add_argument("plan", type=Path, nargs="?", help="mission .json or .ndiv")
    p.add_argument("--out", type=Path, help="new plan, report, or .zip path")
    p.add_argument("--map", default="kitayama")
    p.add_argument("--template", default="Laserjagd")
    p.add_argument("--center", type=float, nargs=2, metavar=("EAST", "SOUTH"))
    p.add_argument("--grid", action="store_true", help="terrain only, show a compact labelled height and hazard grid")
    p.add_argument("--progress", action=argparse.BooleanOptionalAction, default=sys.stderr.isatty(),
                   help="report game launches and elapsed time to stderr (automatic in a terminal)")
    p.add_argument("--group", help="group ID to reroute")
    p.add_argument("--roads", action="store_true", help="prefer roads when rerouting")
    p.add_argument("--seconds", type=int, default=180)
    p.add_argument("--target", type=float, default=.25, help="target allied loss ratio")
    p.add_argument("--rounds", type=int, default=1, help="balance steps, each followed by a retest (1–4)")
    p.add_argument("--mod", help="mod ID, 1–40 lowercase letters, digits, underscore or hyphen")
    p.add_argument("--key", help="mission key inside a mod, for example crossing")
    p.add_argument("--replace", action="store_true", help="replace exactly --mod/--key on install")
    p.add_argument("--author", default="")
    p.add_argument("--mods-dir", type=Path, help="override mods directory for local testing")
    p.add_argument("--game", type=Path, default=DEFAULT_EXE, help="override game executable")
    p.add_argument("--project", type=Path, help="development only, use with a Godot executable")
    return p.parse_args()


def encode(obj):
    return json.dumps(obj, ensure_ascii=False, allow_nan=False, indent=2) + "\n"


def write_new(path, data):
    with path.open("x", encoding="utf-8", newline="\n") as output:
        output.write(encode(data))


def terrain_grid(samples):
    """Use the actual coordinates because the game clips samples near map edges."""
    east = sorted({x for x, _, _, _ in samples})
    rows = {}
    for x, z, height, hazard in samples:
        flag = {"water": "W", "steep ground": "S", "outside the map": "X", "": ""}.get(hazard, "?")
        rows.setdefault(z, {})[x] = f"{height}{flag}"
    return {
        "legend": "Metres. Columns east, rows south, cells elevation. W water, S steep, X outside, ? other, - unsampled.",
        "rows": [" S / E" + "".join(f"{x:7}" for x in east)] + [
            f"{z:6}" + "".join(f"{row.get(x, '-'):>7}" for x in east)
            for z, row in sorted(rows.items())
        ],
    }


def read_plan(path):
    obj = json.loads(path.read_text(encoding="utf-8-sig"))
    return obj["plan"] if obj.get("format") == "ndiv.package.1" else obj


def convoy_timing(plan):
    """Nominal initial tank routes, before any event can replace an order queue."""
    marks = json.loads((HERE / "maps.json").read_text(encoding="utf-8-sig"))[plan["map"]]["locations"]

    def point(mark):
        return marks[mark]["m"] if isinstance(mark, str) else mark

    routes = {}
    for name, group in plan["groups"].items():
        if group["unit"] != "mbt":
            continue
        at = point(group["at"])
        distance, wait = 0.0, 0
        for order in group["orders"]:
            if order["do"] == "wait":
                wait += order["seconds"]
            if "to" in order:
                for mark in [*order.get("via", []), order["to"]]:
                    dest = point(mark)
                    distance += math.dist(at, dest)
                    at = dest
        if distance:
            # Type 9X nominal top speed in the matching game build.
            speed = 13
            routes[name] = dict(distance_m=round(distance), speed_m_s=speed, waits_s=wait,
                                clock="from spawn" if group.get("reserve") else "from launch",
                                nominal_finish_s=round(group.get("arrival_s", 0) + wait + distance / speed, 1))
    # Include timed loading/defence phases chained directly to route completion.
    # Other conditions may delay or prevent them, so keep the estimates advisory.
    chained = {}
    for event in plan.get("events", []):
        if event["when"] == "route" and event["source"] in routes:
            name = event["source"]
            at = routes[name]["nominal_finish_s"]
        elif event["when"] == "time" and event.get("after") in chained:
            name, previous = chained[event["after"]]
            at = previous + event["value"]
        else:
            continue
        chained[event["id"]] = name, at
        if event["action"] == "win":
            routes[name].setdefault("nominal_win_s", {})[event["id"]] = at
    return routes


def game_job(args, spec):
    """One isolated native session. Only explicitly requested mods are loaded."""
    with tempfile.TemporaryDirectory(prefix="ndiv-kit-") as temp:
        folder = Path(temp)
        request, result = folder / "request.json", folder / "result.json"
        write_new(request, dict(spec, write_result=True))
        env = os.environ.copy()
        for key in ("APPDATA", "LOCALAPPDATA", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME"):
            env[key] = temp
        env.pop("OPENROUTER_API_KEY", None)
        exe = args.game.resolve(strict=True)
        cmd = [str(exe), "--headless", "--audio-driver", "Dummy", "--render-thread", "safe",
               "--fixed-fps", "60", "--quit-after", "300000", "--log-file", str(folder / "game.log")]
        if args.project:
            cmd.extend(["--path", str(args.project.resolve(strict=True))])
        cmd.extend(["--", "--mission-kit", "--mk-request=" + str(request), "--auto", "--loadscreen"])
        if args.mods_dir:
            cmd.append("--mods-dir=" + str(args.mods_dir.resolve()))
        cmd.append("--mods=" + spec["mod"] if spec["action"] == "verify" else "--no-mods")
        start = time.monotonic()
        if args.progress:
            duration = f" up to {spec['seconds']} simulated seconds" if "seconds" in spec else ""
            print(f"Starting NDIV headlessly for {spec['action']}{duration}. Loading can take a minute or more.",
                  file=sys.stderr, flush=True)
        done = threading.Event()

        def heartbeat():
            while not done.wait(20):
                print(f"Waiting for NDIV {spec['action']} after {time.monotonic() - start:.0f}s of real time.",
                      file=sys.stderr, flush=True)

        if args.progress:
            reporter = threading.Thread(target=heartbeat, daemon=True)
            reporter.start()
        try:
            run = subprocess.run(cmd, cwd=exe.parent, env=env, stdout=subprocess.PIPE,
                                 stderr=subprocess.STDOUT, timeout=1830,
                                 creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
        finally:
            done.set()
            if args.progress:
                reporter.join()
        if args.progress:
            print(f"NDIV exited after {time.monotonic() - start:.1f} seconds.", file=sys.stderr, flush=True)
        log = run.stdout.decode("utf-8", "replace")
        if not result.is_file():
            raise ValueError("No mission result. Use the matching game build. " + log[-800:])
        data = json.loads(result.read_text(encoding="utf-8-sig"))
        if data.get("format") != "ndiv.result.1" or data.get("action") != spec["action"]:
            raise ValueError("Unexpected game response.")
        if not data.get("ok"):
            raise ValueError(data.get("error", "Rejected by game"))
        if run.returncode or "SCRIPT ERROR:" in log:
            raise ValueError(f"Game error {run.returncode}. " + log[-800:])
        if spec["action"] in ("simulate", "balance") and data.get("events"):
            data["events_s"] = {key: round(tick / data["hz"], 3) for key, tick in data["events"].items()}
        return data


def balance(args, spec):
    """Bound the search and keep the best *tested* plan, including the original."""
    with tempfile.TemporaryDirectory(prefix="ndiv-balance-") as temp:
        samples, best, best_score = [], None, None
        path = Path(spec["plan"])
        selected = 0
        for index in range(args.rounds + 1):
            if args.progress:
                print(f"Testing plan {index + 1} of at most {args.rounds + 1}.", file=sys.stderr, flush=True)
            trial = game_job(args, dict(spec, plan=str(path)))
            candidate = trial.pop("plan")
            samples.append(trial)
            current = read_plan(path)
            # A win beats a timed-out trial, which beats a defeat. Break ties on losses.
            score = (2 if trial["status"] == "failed" else int(trial["balance"]["incomplete"]),
                     abs(trial["ratio"] - args.target))
            if best is None or score < best_score:
                best, best_score, selected = current, score, index
            if not trial["balance"]["retest"] or index == args.rounds:
                break
            path = Path(temp) / f"proposal{index}.json"
            write_new(path, candidate)
        return dict(format="ndiv.result.1", action="balance", ok=True, plan=best,
                    selected_index=selected, trials=samples, status=samples[selected]["status"],
                    note="Review all trials. A running timed objective needs a longer horizon.")


def run(args):
    action = args.action
    if args.grid and action != "terrain":
        raise ValueError("--grid is for terrain only.")
    spec = dict(action=action)
    if action not in ("template", "catalogue", "terrain", "verify"):
        if not args.plan or not args.plan.is_file():
            raise ValueError("Give a readable .json or .ndiv plan.")
        spec["plan"] = str(args.plan.resolve())
    elif args.plan:
        raise ValueError("This command does not take a mission file.")
    if args.out and (args.out.exists() or args.out.is_symlink()):
        raise ValueError("Output already exists. Choose a new filename.")
    if action == "package":
        if not args.out or args.out.suffix.lower() != ".zip":
            raise ValueError("Choose a new ZIP with --out.")
        spec["zip"] = str(args.out.resolve())
    elif args.out and args.out.suffix.lower() != ".json":
        raise ValueError("Choose a .json output file.")
    if args.out and not args.out.parent.is_dir():
        raise ValueError("Create the output directory first.")
    if action in ("install", "verify", "package"):
        if not args.mod or not re.fullmatch(r"[a-z0-9-][a-z0-9_-]{0,39}", args.mod):
            raise ValueError("Choose a lowercase --mod ID up to 40 characters long.")
        spec.update(mod=args.mod, author=args.author)
        if args.key:
            spec["key"] = args.key
    if args.replace:
        if action != "install" or not args.key:
            raise ValueError("--replace requires install, --mod and an explicit --key.")
        spec["replace"] = True
    if action in ("template", "terrain"):
        spec.update(map=args.map, template=args.template)
        if args.center:
            spec["center"] = args.center
    if action == "route":
        if not args.group:
            raise ValueError("Name a group with --group.")
        spec.update(group=args.group, roads=args.roads)
    if action in ("simulate", "balance"):
        if not (1 <= args.seconds <= 3600 and 1 <= args.rounds <= 4 and 0 <= args.target <= 1):
            raise ValueError("Use 1–3600 seconds, 1–4 rounds, target 0–1.")
        spec.update(seconds=args.seconds, target=args.target)
    data = balance(args, spec) if action == "balance" else game_job(args, spec)
    if args.grid:
        data["grid"] = terrain_grid(data.pop("east_south_elevation_hazard"))
    if action == "review":
        plan = read_plan(args.plan)
        try:
            timings = convoy_timing(plan)
        except (KeyError, FileNotFoundError):
            timings = {}
            data["notes"].append("Missing map marks for timing. Use the matching version of maps.json.")
        if timings:
            data["tank_routes"] = timings
            data["timing_assumptions"] = (
                "Initial queues at top speed including waits. Win estimates include timers chained to route completion. "
                "Allow for turns, acceleration, obstacles, fighting and event gates. Redirects replace the queue.")
            for event in plan.get("events", []):
                if event["when"] == "time" and event["action"] == "lose" and "after" not in event:
                    for key, timing in timings.items():
                        if timing["nominal_finish_s"] >= event["value"]:
                            data["notes"].append(f"Check {key}. Its initial route may exceed the {event['id']} deadline.")
                        for win, at in timing.get("nominal_win_s", {}).items():
                            if at >= event["value"]:
                                data["notes"].append(
                                    f"{win} via {key} takes about {at:g}s. Check {event['id']} at {event['value']:g}s.")
    if args.out and action != "package":
        if "plan" in data:
            plan = data.pop("plan")
            write_new(args.out, plan)
        else:
            write_new(args.out, data)
            data = dict(action=action, ok=True)
        data["output"] = str(args.out.resolve())
    return data


if __name__ == "__main__":
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    try:
        print(encode(run(command())), end="")
    except (OSError, ValueError, subprocess.TimeoutExpired) as exc:
        print(encode(dict(ok=False, error=str(exc))), end="")
        sys.exit(2)
