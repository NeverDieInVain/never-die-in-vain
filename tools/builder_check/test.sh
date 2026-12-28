#!/usr/bin/env bash
# Whole missions made in the MISSION BUILDER (make.gd) and flown, headless and muted, each using several features at once. Saves go to
# OUT/appdata; run.gd refuses to run anywhere else.
#   tools/builder_check/test.sh [-o outdir] make | fly MISSION PLAYERS MINUTES WANT | lobby | wing MISSION N SECS      WANT: won, lost, over, time or any
cd "$(dirname "$0")/../.."
source tools/godot_path.sh
OUT="recordings/builder_check/missions"
[ "$1" = -o ] && { OUT="$2"; shift 2; }
mkdir -p "$OUT/appdata"
OUT="$(cd "$OUT" && pwd -W)"
case "$OUT" in ?:/*) ;; *) echo "no output folder"; exit 2;; esac
export APPDATA="$(cygpath -w "$OUT/appdata")" LOCALAPPDATA="$(cygpath -w "$OUT/appdata")"
case $1 in
	make) [ -f "$OUT/tone.wav" ] || ffmpeg -v error -nostdin -y -f lavfi -i "sine=f=440:d=2" "$OUT/tone.wav"
		timeout 280 "$G" --headless --audio-driver Dummy --path . -s tools/builder_check/run.gd -- --pilot-slots --bc-run=make "--bc-dir=$OUT" --no-mods < /dev/null > "$OUT/make.log" 2>&1
		grep -E "^BCHECK|SCRIPT ERROR|Parse Error" -A2 "$OUT/make.log" | grep -vE "^--" | cut -c1-260
		grep -q "^BCHECK MAKE: PASS" "$OUT/make.log" && ! grep -q "SCRIPT ERROR" "$OUT/make.log";;
	fly) L="$OUT/$2_$3"
		timeout 560 "$G" --headless --fixed-fps 60 --render-thread safe --audio-driver Dummy --path . res://main.tscn -- --pilot-slots "--op-file=$OUT/$2.json" --op-watch "--op-test=$L.json" --op-minutes=$4 --op-players=$3 --radiolog --no-mods < /dev/null > "$L.log" 2>&1
		python - "$L" "$2" "$3" "$5" <<'P'
import json, re, sys
L, name, n, want = sys.argv[1:]
log = open(L + ".log", encoding="utf8", errors="replace").read()
errs = re.findall(r"^SCRIPT ERROR.*", log, re.M)
try: r = json.load(open(L + ".json", encoding="utf8"))
except Exception as e: r = None
bad = bool(errs) or r is None or (want != "any" and r["ended"] != want)
print("%s  %s as %s: %s" % ("FAIL" if bad else "ok  ", name, n, "no report" if r is None else "%s after %.0f s (fight from %.0f), wanted %s" % (r["ended"], r["ran_s"], r["fight_starts_s"], want)))
for e in sorted(set(errs)): print("      ", errs.count(e), "x", e[:220])
for l in re.findall(r"^(?:PLAYERS|WEATHER|OWNRADIO this|OWNRADIO \d).*", log, re.M)[:5]: print("      ", l[:200])
if r:
    print("       killed %s, most awake %s, lost %s" % (r["beta"]["killed_by_flight"], r["beta"]["most_awake"], list(r["flight"]["lost"])))
    for e in r["events"]: print("       %-7s %s%s" % ("%.0fs" % e["at_s"][0] if e["fired"] else "never", e["text"][:130], "" if e["fired"] else "   <- " + str(e.get("waiting_for", ""))[:110]))
sys.exit(bad)
P
		;;
	lobby) for w in host flyer watcher; do timeout 330 "$G" --headless --audio-driver Dummy --path . --render-thread safe -s tools/builder_check/run.gd -- --pilot-slots --bc-run=lobby --bc-role=$w "--bc-dir=$OUT" --port=${PORT:-7861} --auto=story --invuln --radiolog --no-mods $LOBBY $([ $w = host ] && echo "$HOSTARGS") < /dev/null > "$OUT/lobby_$w.log" 2>&1 & done; wait
		F=0; for w in host flyer watcher; do grep -E "^BCHECK|SCRIPT ERROR|^WEATHER|^WATCHER|^PSNUM|^PLAYERS|OP:|OWNRADIO this" "$OUT/lobby_$w.log" | sort -u | cut -c1-210 | sed "s/^/$w | /"; grep -q "^BCHECK LOBBY $w: PASS" "$OUT/lobby_$w.log" && ! grep -q "SCRIPT ERROR" "$OUT/lobby_$w.log" || F=1; done
		[ $F = 0 ] && echo "BCHECK LOBBY: PASS" || { echo "BCHECK LOBBY: FAIL"; exit 1; };;
	wing) N=$3; for i in $(seq 1 $N); do if [ $i = 1 ]; then A="--host --wait=$N --timeout=200 --wing-size=8"; else A="--join=127.0.0.1"; fi
			Q=$4; [ $i = $N ] && [ -n "$DROP" ] && Q=$DROP  # (DROP=S: the last one leaves after S s)
			timeout $(($4 + 260)) "$G" --headless --audio-driver Dummy --path . -- --pilot-slots "--op-file=$OUT/$2.json" --auto=story --invuln --drop-headless --quit=$Q --port=${PORT:-7863} --no-mods $A < /dev/null > "$OUT/wing_$i.log" 2>&1 & sleep 4; done; wait
		F=0; for i in $(seq 1 $N); do e=$(grep -c "SCRIPT ERROR" "$OUT/wing_$i.log"); echo "$i | script errors $e | $(grep -m1 -oE "PLAYERS [0-9]+ launched.*" "$OUT/wing_$i.log") | $(grep -m1 "^WEATHER" "$OUT/wing_$i.log" | cut -c1-60) | $(grep "^ORBITAL DROP" "$OUT/wing_$i.log" | tail -3 | tr '\n' ';' | cut -c1-200)"; echo "$i | $(grep -m1 -o "PSNUM .*" "$OUT/wing_$i.log" | md5sum)"; [ $e = 0 ] && grep -q "PLAYERS $N launched" "$OUT/wing_$i.log" || F=1; done
		[ $F = 0 ] && echo "BCHECK WING: PASS" || { echo "BCHECK WING: FAIL"; exit 1; };;
esac
