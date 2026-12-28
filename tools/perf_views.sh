#!/usr/bin/env bash
# Frame cost at fixed free-camera views in a debug scene, per graphics preset: one windowed Godot at a time (muted), the
# PROF lines from 14 s on averaged (CPU passes, world GPU, draws, triangles, objects, video memory) and the zone's build time.
#   tools/perf_views.sh OUTDIR SCENE "name:x,y,z,yaw,pitch ..." "retro potato"
# (written for Shiomi's cost check, 2026-11-21)
set -u
OUT=$1; SCENE=$2; VIEWS=$3; PRESETS=${4:-"retro potato"}
G=$(bash -c 'source tools/godot_path.sh 2>/dev/null; echo "${GODOT:-}"')
[ -z "$G" ] && G="$HOME/AppData/Local/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.7.2-stable_win64_console.exe"
mkdir -p "$OUT"
for q in $PRESETS; do
  for v in $VIEWS; do
    n=${v%%:*}; fa=${v#*:}
    log="$OUT/${q}_${n}.txt"
    timeout 300 "$G" --path . --audio-driver Dummy --quit-after 2200 -- --debug-scene="$SCENE" --quality="$q" --freecam-at="$fa" --prof ${PERF_EXTRA:-} > "$log" 2>&1
    python - "$log" "$q" "$n" <<'EOF'
import re, sys
log, q, n = sys.argv[1:]
L = open(log, encoding="utf-8", errors="replace").read().split("\n")
rows = []
for l in L:
    if l.startswith("PROF fps") and "passes:" in l:
        m = {k: float(v) for k, v in re.findall(r"(process|physics|render\+wait) ([0-9.]+)", l)}
        g = re.search(r"world ([0-9.]+)ms \| passes", l)
        d = re.search(r"draws (\d+)\s+objs (\d+)\s+prims (\d+)", l)
        vm = re.search(r"video (\d+) MB", l)
        ob = re.search(r"objects (\d+)", l)
        rows.append([m.get("process", 0), m.get("physics", 0), m.get("render+wait", 0), float(g.group(1)) if g else 0,
                     int(d.group(1)), int(d.group(3)), int(vm.group(1)) if vm else 0, int(ob.group(1)) if ob else 0])
rows = rows[len(rows) // 3:]  # (past the load and the first seconds)
zp = [l for l in L if l.startswith("ZONE props")]
vt = re.search(r"villages (\d+)", zp[0]).group(1) if zp else "?"
if not rows:
    print("%-7s %-4s no PROF lines" % (q, n)); sys.exit()
a = [sum(r[i] for r in rows) / len(rows) for i in range(8)]
print("%-7s %-4s process %5.2f  physics %5.2f  render+wait %5.2f  GPU world %5.2f  draws %4d  tris %5.2fM  video %4d MB  objects %5d  towns built %s ms" % (
    q, n, a[0], a[1], a[2], a[3], a[4], a[5] / 1e6, a[6], a[7], vt))
EOF
  done
done
