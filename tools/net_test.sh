#!/usr/bin/env bash
# Internet-hosting test on one PC: a password-protected host in the menu, then (one after the
# other) the status query, LAN discovery, a wrong-password join (screenshot), a right one, and
# the wrong-password lockout. No UPnP and no DuckDNS (test runs never touch the router or DuckDNS).
#
#   tools/net_test.sh [-p port] [-o outdir]
#
# Prints PASS/FAIL per step. Logs in outdir (default recordings/net_<time>). Never kills Godot
# by image name: only the host it started, by its own PID.

G="${G:-$HOME/AppData/Local/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.7.2-stable_win64_console.exe}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PORT=7811
OUT=""
while getopts "p:o:" o; do
	case $o in
		p) PORT=$OPTARG ;;
		o) OUT=$OPTARG ;;
		*) sed -n 2,10p "$0"; exit 1 ;;
	esac
done
[ -x "$G" ] || { echo "Godot not found: $G"; exit 1; }
OUT="${OUT:-$ROOT/recordings/net_$(date +%Y%m%d_%H%M%S)}"
mkdir -p "$OUT"
PW=sesame
FAILS=0

"$G" --path "$ROOT" --resolution 640x360 --position 1900,600 -- \
	--net-test=host:300 --host-password=$PW --port=$PORT > "$OUT/host.log" 2>&1 &
HOST=$!
winpid() { cat "/proc/$1/winpid" 2>/dev/null || echo "$1"; }
stop() { kill -0 "$HOST" 2>/dev/null && { taskkill //PID "$(winpid "$HOST")" //T //F > /dev/null 2>&1 || kill -9 "$HOST" 2>/dev/null; }; }
trap stop INT TERM
sleep 4

client() {  # client NAME ARGS... : one client run, foreground, with a timeout
	local name=$1; shift
	timeout 40 "$G" --path "$ROOT" --resolution 960x540 --position 1900,600 -- "$@" > "$OUT/$name.log" 2>&1
}
check() {  # check NAME PATTERN DESCRIPTION
	if grep -qE "$2" "$OUT/$1.log"; then echo "PASS  $3"; else echo "FAIL  $3   (see $OUT/$1.log)"; FAILS=$((FAILS + 1)); fi
}

client query --net-test=query:127.0.0.1:$PORT --net-shot="$OUT/shots"
check query "TEST query: saved 127.0.0.1:$PORT online .*host 'HOSTY' 1/4 lounge .*pw=true" "status query: online, ping, 1/4, lounge, password"
client lan --net-test=lan --net-shot="$OUT/shots"
check lan "TEST lan: lan .*:$PORT online .*host 'HOSTY'" "LAN discovery finds the host"
client right1 --net-test=join:127.0.0.1:$PORT:$PW
check right1 "TEST join: OK slot 3" "right password joins (slot 03)"
# (the three wrong ones back to back: the lockout counts 3 within a minute, and a client takes ~20 s to start)
client wrong1 --net-test=join:127.0.0.1:$PORT:nope --net-shot="$OUT/shots"
check wrong1 "TEST join: REJECTED Wrong password" "wrong password is turned away (\"Wrong password\")"
client nopw --net-test=join:127.0.0.1:$PORT:-
check nopw "TEST join: REJECTED Wrong password" "no password is turned away"
client wrong3 --net-test=join:127.0.0.1:$PORT:nope2
check wrong3 "TEST join: REJECTED Wrong password" "third wrong password"
client locked --net-test=join:127.0.0.1:$PORT:$PW
check locked "TEST join: REJECTED Too many wrong passwords" "after 3 wrong in a minute: locked out, even with the right one"
client fakever --net-test=join:127.0.0.1:$PORT:$PW --fakeversion=0.0.1
check fakever "TEST join: REJECTED Version mismatch" "another version is turned away with the reason"

stop
wait 2>/dev/null
check host "NET rejected a pilot: Wrong password" "host logged the rejection (no password in the log)"
if grep -q "$PW" "$OUT/host.log" "$OUT"/right1.log "$OUT"/locked.log; then echo "FAIL  the password appears in a log"; FAILS=$((FAILS + 1)); else echo "PASS  the password is in no log"; fi
echo "--- host"
grep -E "^(TEST|NET|HOST)|SCRIPT ERROR" "$OUT/host.log" | tail -n 14
echo "$FAILS failure(s). logs + shots: $OUT"
exit $FAILS
