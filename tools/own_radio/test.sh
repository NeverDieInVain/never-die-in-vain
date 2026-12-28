#!/usr/bin/env bash
# A mission maker's own radio lines, speakers and CP (scripts/custom_missions/own_radio.gd), headless and muted. Saves, missions and
# sounds all go to OUT/appdata: APPDATA points there, and the ones with a script of their own (run.gd) refuse to run anywhere else.
#   tools/own_radio/test.sh [-o outdir] [unit page fly stock two late lobby lobby_guest level]   (none named: unit; shots and hud open a window). unit first: it makes the missions
cd "$(dirname "$0")/../.."
source tools/godot_path.sh
OUT="recordings/own_radio"
[ "$1" = -o ] && { OUT="$2"; shift 2; }
mkdir -p "$OUT/files" "$OUT/appdata"
OUT="$(cd "$OUT" && pwd -W)"
case "$OUT" in ?:/*) ;; *) echo "no output folder"; exit 2;; esac
export APPDATA="$(cygpath -w "$OUT/appdata")" LOCALAPPDATA="$(cygpath -w "$OUT/appdata")"
F="$OUT/files"
if [ ! -f "$F/nofile.wav" ]; then
	ff() { ffmpeg -v error -nostdin -y "$@"; }
	t() { ff -f lavfi -i "sine=f=$1:d=$2" "${@:3}"; }
	t 440 3 -ac 2 "$F/tone16.wav"; t 440 3 -c:a pcm_u8 "$F/tone8.wav"; t 440 3 -c:a pcm_s24le "$F/tone24s.wav"; t 440 3 -c:a pcm_f32le "$F/tonef32.wav"
	t 440 3 -ar 96000 "$F/tone48k.wav"; t 500 3 -ac 2 -c:a pcm_s32le "$F/ext.wav"; ff -f lavfi -i "sine=f=600:d=3" -f wav - > "$F/stream.wav"
	t 330 3 -b:a 128k "$F/tone.mp3"; t 550 3 -q:a 6 "$F/vbr.mp3"; t 392 3 -ar 16000 -ac 1 -b:a 24k "$F/low.mp3"
	ff -ss 40 -t 3 -i audio/music/rescue_1.mp3 -b:a 192k "$F/game.mp3"; cp "$F/tone16.wav" "$F/wav_called.mp3"; cp "$F/tone.mp3" "$F/mp3_called.wav"
	t 440 30 "$F/s30.wav"; t 440 31 "$F/long.wav"; t 440 40 "$F/long.mp3"; t 440 0.03 "$F/short.wav"; head -c 90000 "$F/tone16.wav" > "$F/cut.wav"; head -c 9000 "$F/tone.mp3" > "$F/cut.mp3"
	head -c 200000 /dev/urandom > "$F/noise.wav"; head -c 200000 /dev/urandom > "$F/noise.mp3"; echo "not a sound" > "$F/text.mp3"; : > "$F/empty.wav"
	ff -f lavfi -i "anullsrc=d=3" "$F/silent.wav"; t 440 3 -c:a libvorbis -f ogg "$F/ogg.mp3"; { cat "$F/tone16.wav"; head -c 21000000 /dev/zero; } > "$F/big.wav"
	{ head -c 24 "$F/tone16.wav"; printf '\0\0\0\0'; tail -c +29 "$F/tone16.wav"; } > "$F/badrate.wav"; { head -c 12 "$F/tone16.wav"; head -c 60 /dev/zero; } > "$F/riffonly.wav"
	t 440 3 -af volume=16dB "$F/loud.wav"; t 440 3 -af volume=-20dB "$F/quiet.wav"
fi
FAIL=0
PORT=${PORT:-7985}
fly() { timeout $(($2 + 150)) "$G" --headless --audio-driver Dummy --path . -- "--op-file=$OUT/$3" --auto=story --invuln --radiolog --quit=$2 --port=$PORT "${@:4}" < /dev/null > "$OUT/$1.log" 2>&1; }  # fly LOG SECS OP ARGS...
has() { grep -qE "$2" "$OUT/$1.log" && echo "ok    $1: $3" || { FAIL=1; echo "FAIL  $1: $3"; }; }
hasnt() { grep -qE "$2" "$OUT/$1.log" && { FAIL=1; echo "FAIL  $1: $3"; } || echo "ok    $1: $3"; }
heard() {  # the test mission's first six lines (op.gd)
	has $1 "RADIOLOG .* clip  st_pack_1 3\.00" "a WAV plays"
	has $1 "RADIOLOG .* clip  st_pack_2 3\.00" "an MP3 plays"
	has $1 "RADIOLOG .* text  st_pack_2 \(OP:mori\): Two\." "under the maker's speaker, with its words"
	has $1 "RADIOLOG .* text  st_pack_3 \(OP:mori\): Three\." "a line without a sound shows its words"
	hasnt $1 "RADIOLOG .* clip  st_pack_3" "and plays nothing"
	has $1 "RADIOLOG .* clip  st_pack_4 3\.00" "a ready-made speaker's line plays"
	hasnt $1 "SCRIPT ERROR" "no script errors"
}
R="--headless --audio-driver Dummy --path ."
judge() {  # judge NAME LOG WANT
	grep -E "^OWNRADIO|^PACKAUDIO|SCRIPT ERROR|Parse Error" "$OUT/$2.log" | cut -c1-230 | grep -v "TEST ok" | head -${LINES_MAX:-60}
	grep -qE "$3" "$OUT/$2.log" && ! grep -qE "SCRIPT ERROR|Parse Error" "$OUT/$2.log" || { FAIL=1; echo "FAIL  $1"; }
}
for n in ${*:-unit}; do
	echo "--- $n"
	case $n in
		level) timeout 200 "$G" $R -s tools/own_radio/run.gd -- --pilot-slots --or-run=level --or-dir="$OUT" < /dev/null > "$OUT/level.log" 2>&1; judge level level "^OWNRADIO LEVEL";;
		page) timeout 200 "$G" $R -s tools/own_radio/run.gd -- --pilot-slots --or-run=page --or-dir="$OUT" < /dev/null > "$OUT/page.log" 2>&1; judge page page "^OWNRADIO PAGE: PASS";;
		shots) timeout 200 "$G" --audio-driver Dummy --path . --resolution ${RES:-1280x720} -s tools/own_radio/run.gd -- --pilot-slots --or-run=page --or-dir="$OUT" --or-shots="$OUT" < /dev/null > "$OUT/shots.log" 2>&1; judge shots shots "^OWNRADIO PAGE: PASS";;  # (a window: one Godot at a time)
		fly) fly fly 165 op_full.json
			heard fly
			has fly "clip  cp_op_hold_position 3\.00" "the maker's CP says a call in the maker's sound"
			has fly "text  cp_op_success_held" "a call without one shows its words"
			hasnt fly "clip  cp_op_success_held" "and the game's CP doesn't say it"
			for k in civ_man civ_woman civ_elder civ_child bus_driver police infantry tank_crew artillery medic tsf_pilot duty_officer evac_control fleet unknown; do has fly "text  st_pack_[0-9]+ \\(OP:$k\\): This is $k" "$k"; done;;
		stock) fly stock 45 op_stock.json; heard stock
			has stock "clip  cp_op_success_held" "the game's CP says its call"
			hasnt stock "clip  cp_op_hold_position 3\.00" "in its own take";;
		two) fly host 60 op_full.json --host --wait=2 --timeout=120 & sleep 3; fly guest 60 op_bare.json --join=127.0.0.1; wait
			has guest "OWNRADIO 0 of 4 sounds here" "the guest starts with none"
			has guest "OWNRADIO got .*4 of 4" "and gets all four"
			heard host; heard guest
			for w in host guest; do echo "$w: $(grep -E "RADIOLOG .* on air  (st_pack_[1-4]|cp_op)" "$OUT/$w.log" | awk '{print $2, $5}' | tr '\n' ';')"; done;;
		late) python tools/join_test.py --op "$OUT/op_late.json" --at 15 --for 50 --port $PORT --auto story --host="--radiolog --wing-size=8" --guest=--radiolog --out "$OUT/late" > "$OUT/late.log" 2>&1; cp "$OUT/late/guest1.log" "$OUT/latecomer.log"
			has late "I'm in|got in|PASS|nothing differs" "joined"; tail -4 "$OUT/late.log"
			has latecomer "OWNRADIO got .*sounds here" "the late one gets the sounds"
			has latecomer "RADIOLOG .* clip  st_pack_[0-9]+ 3\\.00" "and hears them"
			hasnt latecomer "text .*: Late [0-3]\\." "but none from before it came"
			hasnt latecomer "SCRIPT ERROR" "no script errors";;
		lobby|lobby_guest) W=host; [ $n = lobby_guest ] && W=guest
			for w in host guest; do timeout 220 "$G" $R --render-thread safe -s tools/own_radio/run.gd -- --pilot-slots --or-run=lobby --or-role=$w --or-leader=$W --or-dir="$OUT" --port=$PORT --auto=story --invuln --radiolog < /dev/null > "$OUT/${n}_$w.log" 2>&1 & done; wait
			for w in host guest; do judge "$n $w" ${n}_$w "^OWNRADIO LOBBY $w: PASS"; heard ${n}_$w; done;;
		hud) timeout 280 "$G" --audio-driver Dummy --path . --resolution ${RES:-1280x720} -s tools/own_radio/run.gd -- --pilot-slots --or-run=hud --or-dir="$OUT" --auto=story --invuln < /dev/null > "$OUT/hud.log" 2>&1; judge hud hud "^OWNRADIO HUD: PASS";;  # (a window)
		unit) timeout 200 "$G" $R -s tools/own_radio/run.gd -- --pilot-slots --or-run=unit --or-dir="$OUT" < /dev/null > "$OUT/unit.log" 2>&1; judge unit unit "^OWNRADIO UNIT: PASS";;
	esac
done
[ $FAIL = 0 ] && echo "OWN RADIO TEST: PASS" || echo "OWN RADIO TEST: FAIL"
exit $FAIL
