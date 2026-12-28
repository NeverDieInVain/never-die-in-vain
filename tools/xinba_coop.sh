#!/usr/bin/env bash
# XINBA'S MOD, BUILT IN: two copies of the game on this machine, or one, headless and muted (tools/xinba_coop.gd). Saves go to
# OUT/appdata_<role>: APPDATA points there, and the probe refuses to run anywhere else. Only its own processes are stopped.
#   tools/xinba_coop.sh NAME "HOST OR SOLO ARGS" ["GUEST ARGS"]      (no guest args: solo)       SECS=200 PORT=7931 MOD_H=on MOD_G=on WAIT=9 (pilots before the menu starts it; the probe does once it has the other's machine)
cd "$(dirname "$0")/.."
source tools/godot_path.sh
NAME=$1; HA=$2; GA=$3
SECS=${SECS:-200}; PORT=${PORT:-7931}
mkdir -p recordings/xinba_coop/"$NAME"
OUT="$(cd recordings/xinba_coop/"$NAME" && pwd -W)"
go() { # ROLE MOD ARGS...
	local r=$1 mod=$2; shift 2
	rm -rf "$OUT/appdata_$r"; mkdir -p "$OUT/appdata_$r"
	APPDATA="$(cygpath -w "$OUT/appdata_$r")" LOCALAPPDATA="$(cygpath -w "$OUT/appdata_$r")" timeout "$SECS" "$G" --headless --audio-driver Dummy --path . res://tools/xinba_coop.tscn -- \
		--xinba=$mod --xc-role=$r --port=$PORT --shell-log --reward-log --pod-log --special-log --sonic-log "$@" < /dev/null > "$OUT/$r.log" 2>&1
	echo "$r exit=$? script errors=$(grep -cE 'SCRIPT ERROR|Parse Error' "$OUT/$r.log")"
}
if [ -z "$GA" ]; then
	go solo ${MOD_H:-on} $HA
else
	go host ${MOD_H:-on} --host --wait=${WAIT:-9} --timeout=999 $HA & sleep 4
	go guest ${MOD_G:-on} --join=127.0.0.1 $GA; wait
fi
for r in host guest solo; do [ -f "$OUT/$r.log" ] && [ "$OUT/$r.log" -nt "$0" ] && { echo "--- $r"; grep -E "^XCOOP|SCRIPT ERROR|Parse Error" "$OUT/$r.log" | cut -c1-420 | tail -${TAIL:-40}; }; done
exit 0
