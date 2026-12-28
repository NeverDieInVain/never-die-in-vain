#!/usr/bin/env bash
# Joining without open ports (scripts/punch.gd) on one PC, headless: a local public list (tools/master_server/local.mjs)
# with a simulated strict router in front of host and guest, a host, then a guest that joins through the list.
#
#   tools/punch_test.sh [-o outdir]
#
# 1 nat: introduced by the list, with a password. 2 stranger: the same port with no introduction is dropped (so 1 proves
# something). 3 ip6: the IPv6 way, over ::1. 4 symmetric: a router it can't work with; the host isn't offered it.
# 5 relay: that router again, and one that passes nothing in, through a relay. Skipped unless TURN_DIR is set (see there).
# 6 direct: ports open, the ordinary join. The list gives names only: JOIN asks for the address (/ask). 7 oldlist: the list as it was before introductions (git show, commit OLD).
cd "$(dirname "$0")/.." || exit 1
source tools/godot_path.sh 2>/dev/null
G="${G:-${GODOT:-$HOME/AppData/Local/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.7.2-stable_win64_console.exe}}"
OLD=a1429c65f
OUT="recordings/punch_$(date +%Y%m%d_%H%M%S)"
[ "$1" = "-o" ] && OUT=$2
mkdir -p "$OUT"
FAILS=0 P=8801 GP=7901
PIDS=()
stop() { for p in "${PIDS[@]}"; do taskkill //PID "$(cat "/proc/$p/winpid" 2>/dev/null || echo "$p")" //T //F > /dev/null 2>&1; done; PIDS=(); }
trap stop EXIT
check() { if grep -qE "$2" "$OUT/$1.log"; then echo "PASS  $3"; else echo "FAIL  $3   (see $OUT/$1.log)"; FAILS=$((FAILS + 1)); fi; }
check_not() { if grep -qE "$2" "$OUT/$1.log"; then echo "FAIL  $3   (see $OUT/$1.log)"; FAILS=$((FAILS + 1)); else echo "PASS  $3"; fi; }

begin() {  # begin NAME "LIST ARGS" "HOST ARGS": the list and a host
	P=$((P + 10)) GP=$((GP + 10))
	NET=(--master=http://localhost:$P --stun=127.0.0.1:$((P + 1)),127.0.0.1:$((P + 2)))
	node "${LIST:-tools/master_server/local.mjs}" $P $2 > "$OUT/$1_list.log" 2>&1 &
	PIDS+=($!)
	sleep 1
	"$G" --headless --path . -- --net-test=host:170 --port=$GP "${NET[@]}" $3 > "$OUT/$1_host.log" 2>&1 &
	PIDS+=($!)
	for _ in $(seq 70); do grep -q "HOST public list: listed" "$OUT/$1_host.log" && break; sleep 1; done
	sleep 1
}
guest() {  # guest NAME ARGS...
	local n=$1; shift
	timeout 80 "$G" --headless --path . -- "$@" "${NET[@]}" > "$OUT/$n.log" 2>&1
}

begin nat "nat" "--host-password=sesame"
guest nat --net-test=knock:sesame --no-direct
check nat "TEST knock: listed, info .*\"pw\": true" "nat: the row says LISTED, with the list's word on pilots and password"
check nat "TEST join: OK slot" "nat: joined through two strict routers, no port open"
check nat_host "a pilot is knocking \\(IPv4\\)" "nat: the host was told who is knocking"
check nat_list "let the first packet in" "nat: ... and it went through the simulated routers"
check nat_list "GET /list.*\"sid\"" "nat: the list named the game ..."
check_not nat_list "GET /list.*\"(ip|mport)\"" "nat: ... and not where it is"
check nat_list "POST /ask.*\"ip\"" "nat: JOIN was told"
M=$(grep -oE '"mport":[0-9]+' "$OUT/nat_list.log" | head -1 | cut -d: -f2)
guest stranger --net-test=join:127.0.0.1:$M:sesame
check stranger "TEST join: (TIMEOUT|FAILED|REJECTED)" "stranger: the same port without an introduction stays shut"
stop

begin ip6 "" "--ip6=::1"
guest ip6 --net-test=knock --no-direct --ip6=::1
check ip6 "TEST join: OK slot" "ip6: joined over IPv6"
check ip6_host "a pilot is knocking \\(IPv6\\)" "ip6: the host was told, by its IPv6 address"
guest ip6q --net-test=knock --ip6=::1
check ip6q "BROWSER public: online" "ip6: the status query answers too"
stop

begin symmetric "nat symmetric" ""
guest symmetric --net-test=knock --no-direct
check symmetric_host "HOST port check: changes per destination" "symmetric: the host sees its router changes ports"
check symmetric "Couldn.t get through to" "symmetric: JOIN says so"
stop

if [ -z "$TURN_DIR" ]; then
	echo "SKIP  relay, shut: set TURN_DIR to a folder with the npm package node-turn in it (this script downloads nothing)"
else
begin relay "nat symmetric turn=$TURN_DIR" "--host-password=sesame"
guest relay --net-test=knock:sesame --no-direct
check relay "TEST knock: listed" "relay: the row says LISTED again, now there's a way"
check relay "BROWSER knock \\(relay\\): open" "relay: the way opened"
check relay "TEST join: OK slot" "relay: joined through it, password and all"
check relay_host "a pilot is knocking \\(relay\\)" "relay: the host was told"
guest relaypw --net-test=knock:wrong --no-direct
check relay_host "rejected a pilot: Wrong password" "relay: a wrong password is still turned away"
stop

begin shut "nat shut turn=$TURN_DIR" ""
guest shut --net-test=knock --no-direct
check shut "BROWSER knock \\(IPv4\\): no way through" "shut: the direct way fails ..."
check shut "TEST join: OK slot" "shut: ... and JOIN goes on to the relay by itself"
stop
fi

begin noway "nat shut" ""
guest noway --net-test=knock --no-direct
check noway "Couldn't get through to" "noway: no relay either: JOIN says so"
stop

begin direct "" ""
guest direct --net-test=knock
check direct "TEST knock: listed" "direct: the row has the list's word"
check direct "BROWSER public: online" "direct: ports open: JOIN finds it answers"
check direct "TEST join: OK slot" "direct: the ordinary join"
check_not direct_host "knocking" "direct: no introduction needed"
stop

mkdir -p "$OUT/old" && cp tools/master_server/local.mjs "$OUT/old/" && git show $OLD:tools/master_server/worker.js > "$OUT/old/worker.js"
LIST="$OUT/old/local.mjs"
begin oldlist "" ""
guest oldlist --net-test=knock
check oldlist "TEST join: OK slot" "oldlist: the list that's live now still works with this version"
guest oldlist2 --net-test=knock --no-direct
check oldlist2 "TEST knock: offline" "oldlist: ... and a host nobody can reach reads OFFLINE as before"
stop

for f in "$OUT"/*.log; do grep -HE "SCRIPT ERROR" "$f" | head -3; done
grep -lE "SCRIPT ERROR" "$OUT"/*.log > /dev/null && { echo "FAIL  script errors"; FAILS=$((FAILS + 1)); }
echo "$FAILS failure(s). logs: $OUT"
exit $FAILS
