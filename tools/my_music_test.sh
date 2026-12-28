#!/usr/bin/env bash
# MY MUSIC and the MUSIC CHANNEL (scripts/my_music.gd), headless and muted, test saves only. The songs are made here (ffmpeg).
#
#   tools/my_music_test.sh [-o outdir] [test ...]      (none named: all of them)
#
# Tests: files mission saved default empty empty_base base sim fireflies funeral load load_base hitch  (tools/my_music_test.gd says what each does)
# Prints each one's MYMUSIC lines and any script error; MY MUSIC TEST: PASS / FAIL last.
cd "$(dirname "$0")/.."
source tools/godot_path.sh
OUT="recordings/my_music_$(date +%Y%m%d_%H%M%S)"
[ "$1" = -o ] && { OUT="$2"; shift 2; }
mkdir -p "$OUT"
OUT="$(cd "$OUT" && pwd -W)"
export APPDATA="$(cygpath -w "$OUT/appdata")" LOCALAPPDATA="$(cygpath -w "$OUT/appdata")"  # (never the player's own saves: "saved" reads the settings "mission" left)
mkdir -p "$OUT/appdata"
export MYMUSIC_KEEP=1
TESTS="${*:-files mission saved default empty empty_base base sim fireflies funeral load load_base hitch}"
ff() { ffmpeg -v error -nostdin -y "$@"; }
tone() { ff -f lavfi -i "sine=f=$1:d=$2" -af volume=8dB -b:a 192k "$3"; }

rm -rf "$OUT/all" "$OUT/few" "$OUT/none" "$OUT/big"
mkdir -p "$OUT/all/album" "$OUT/few" "$OUT/none" "$OUT/big"
A="$OUT/all"
tone 330 12 "$A/01 plain.mp3"
ff -f lavfi -i "sine=f=440:d=9" -af volume=-18dB -q:a 5 "$A/02 quiet, variable rate.mp3"
ff -f lavfi -i "anoisesrc=c=pink:d=9:a=1" -b:a 320k "$A/03 loud.mp3"
tone 392 9 "$A/04 夜明けの歌 — Früh.mp3"
tone 494 9 "$A/05 [b]brackets[b] %s %d $(printf '\xe2\x80\xae')gnp.exe, and a name that goes on and on and on.mp3"
ff -f lavfi -i "sine=f=523:d=9" -c:a libvorbis "$A/06 ogg.ogg"
ff -f lavfi -i "sine=f=587:d=9" "$A/07 wav.wav"
ff -f lavfi -i "sine=f=587:d=9" -ar 22050 -ac 1 -b:a 48k "$A/08 low rate.mp3"
tone 659 9 "$A/album/09 in an album.mp3"
: > "$A/10 empty.mp3"
head -c 400000 /dev/urandom > "$A/11 noise bytes.mp3"
cp "$A/07 wav.wav" "$A/12 a wav called.mp3"
ff -f lavfi -i "sine=f=587:d=9" -c:a libopus "$A/13 opus.ogg"
head -c 9000 "$A/06 ogg.ogg" > "$A/14 cut short.ogg"
{ head -c 60000 "$A/01 plain.mp3"; head -c 40000 /dev/urandom; tail -c +100000 "$A/01 plain.mp3"; } > "$A/15 damaged in the middle.mp3"
head -c 110000000 /dev/zero > "$A/16 too big.mp3"
tone 700 0.3 "$A/17 a third of a second.mp3"
echo "not music" > "$A/notes.txt"
for f in "01 plain.mp3" "04 夜明けの歌 — Früh.mp3" "11 noise bytes.mp3" "06 ogg.ogg"; do cp "$A/$f" "$OUT/few/"; done
ff -f lavfi -i "anoisesrc=c=pink:d=260:a=0.6" -ac 2 -b:a 320k "$OUT/big/ten megabytes.mp3"

FAIL=0
run() {  # run NAME WHAT FOLDER GODOT_ARGS... -- USER_ARGS...
	local name="$1" what="$2" dir="$3"; shift 3
	case " $TESTS " in *" $name "*) ;; *) return;; esac
	echo "--- $name"
	timeout 400 "$G" ${HEAD:---headless} --audio-driver Dummy --path . "$@" --my-music-test="$what" --my-music-dir="$dir" < /dev/null > "$OUT/$name.log" 2>&1
	grep -E "^MYMUSIC|^MY MUSIC|SCRIPT ERROR|Parse Error|^ERROR" "$OUT/$name.log" | cut -c1-260
	grep -q "^MYMUSIC TEST $what: PASS" "$OUT/$name.log" && ! grep -qE "SCRIPT ERROR|Parse Error" "$OUT/$name.log" || { FAIL=1; echo "FAIL  $name"; }
}
F="--fixed-fps 60"
run files files "$A" $F res://menu.tscn --
for n in mission saved; do
	tone 494 9 "$OUT/few/dropped.part.mp3"; rm -f "$OUT/few/zz new one.mp3"; mv "$OUT/few/dropped.part.mp3" "$OUT/few/dropped.part"
	run $n $n "$OUT/few" $F -- --debug-scene=dogfight_1v1 --invuln $([ $n = saved ] && echo --settings-from-player)
done
run default default "$OUT/few" $F -- --debug-scene=dogfight_1v1
rm -rf "$OUT/none"  # (no folder: made at the start)
run empty empty "$OUT/none" $F -- --debug-scene=dogfight_1v1
run empty_base empty_base "$OUT/none" $F res://scenes/chibi_lobby.tscn --
run base base "$OUT/few" $F res://scenes/chibi_lobby.tscn --
run sim scene "$OUT/few" $F -- --debug-scene=play_intro_sim --music-channel=mine
run fireflies scene "$OUT/few" $F -- --debug-scene=ff_laststand --music-channel=mine
MYMUSIC_SECS=150 run funeral scene "$OUT/few" $F -- --debug-scene=ff_end --music-channel=mine
# (a small window: headless, the loading screen waits for a frame that is never drawn)
HEAD="--resolution 640x360" run load load "$OUT/few" -- --debug-scene=dogfight_1v1 --music-channel=mine --loadscreen
run load_base load_base "$OUT/few" $F res://scenes/chibi_lobby.tscn -- --music-channel=mine
run hitch hitch "$OUT/big" -- --debug-scene=play_laserjagd --invuln
if [ "$FAIL" = 0 ]; then echo "MY MUSIC TEST: PASS   logs: $OUT"; exit 0; fi
echo "MY MUSIC TEST: FAIL   logs: $OUT"
exit 1
