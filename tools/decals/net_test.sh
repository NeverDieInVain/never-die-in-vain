#!/usr/bin/env bash
# Players' own decals in co-op, on this PC, headless, test saves only: tools/decals/net_test.sh [both|fly|wing|wingtree|off|public|late|relay|abuse ...]
#   both    each side gets the other's image          off     the guest's setting NEVER: it asks for none
#   fly     ... then a sortie together with them on
#   wing    fly, with the host's AI wingmates in liveries of its own: the same on both (scripts/wing_liveries.gd)
#   wingtree  wing, with the host's wingmates in a research-tree TSF (Xinba's mod on; user folders of its own under OUT)
#   public  a game on the public list: nobody asks    late    ... till the guest turns the setting on
#   relay   three pilots, the host's setting NEVER: each guest gets the other's through it
#   custom  both fly the same custom TSF: decals and paint on it      custom_base  ... the guest hasn't got it: the base machine, plain
#           (CUSTOM_MODS=<folder> CUSTOM_MOD=<mod id> CUSTOM_TSF=<machine>: tools/tsf_livery_test.sh sets them; not in the default run)
#   abuse   a guest that breaks the rules             (default: all of them, about a minute each)
cd "$(dirname "$0")/../.."
source tools/godot_path.sh
OUT="${OUT:-recordings/decals}"
mkdir -p "$OUT"
PORT="${PORT:-7951}"
C="--mods-dir=${CUSTOM_MODS:-} --mods=${CUSTOM_MOD:-} --decal-tsf=${CUSTOM_TSF:-}"
ok=0
one() {  # one NAME ROLE ARGS...
	local name=$1 role=$2; shift 2
	timeout "${LIMIT:-130}" "$G" --headless --render-thread safe --audio-driver Dummy --path . res://scenes/chibi_lobby.tscn -- --decal-test=$role --port=$PORT "$@" < /dev/null > "$OUT/net_${name}_$role.log" 2>&1
}
for t in ${@:-both fly wing wingtree off public late relay abuse}; do
	PORT=$((PORT + 4)); n=2
	case $t in
		both) one $t host & one $t client & ;;
		fly) one $t host --decal-fly & one $t client --decal-fly & ;;
		wing) one $t host --decal-fly --decal-wing & one $t client --decal-fly --decal-wing & ;;
		wingtree) for r in host client; do
				d="$OUT/appdata_wingtree_$r"; mkdir -p "$d"; d="$(cygpath -aw "$d")"
				APPDATA="$d" LOCALAPPDATA="$d" one $t $r --decal-fly --decal-wing --xinba=on --decal-wing-tsf=type00a &
			done ;;
		off) one $t host & one $t client --others-decals=off --decal-want=none & ;;
		public) one $t host --master=http://127.0.0.1:9 --decal-want=none & one $t client --decal-want=none & ;;
		late) one $t host --master=http://127.0.0.1:9 --decal-want=none & one $t client --decal-want=none --decal-late=on & ;;
		relay) n=3; one $t host --others-decals=off --decal-want=relay --decal-players=3 & one $t client --decal-players=3 & one $t client2 --decal-players=3 & ;;
		custom) one $t host --decal-fly $C & one $t client --decal-fly $C & ;;
		custom_base) one $t host --decal-fly $C & one $t client --decal-fly --decal-without & ;;
		abuse) one $t host --decal-abuse & one $t client --decal-abuse & ;;
	esac
	wait
	echo "== $t"
	grep -hE "^DECAL NET|^DECALS |SCRIPT ERROR" "$OUT"/net_${t}_*.log
	[ "$(cat "$OUT"/net_${t}_*.log | grep -cE '^DECAL NET [a-z0-9]+: PASS')" = $n ] && ! grep -q "SCRIPT ERROR" "$OUT"/net_${t}_*.log || ok=1
	if [ $t = wing ] || [ $t = wingtree ]; then  # (what the two drew)
		a=$(grep -h '^DECAL WING' "$OUT/net_${t}_host.log"); echo "$a"
		[ -n "$a" ] && [ "$a" = "$(grep -h '^DECAL WING' "$OUT/net_${t}_client.log")" ] && echo "the same on both" || { echo "NOT the same on both"; ok=1; }
	fi
done
[ $ok = 0 ] && echo "DECAL NET TEST: PASS" || echo "DECAL NET TEST: FAIL"
exit $ok
