class_name VictoryMusic
extends RefCounted
## The debrief's victory music (the Developer 2026-10-20, LJ round 3 note #9: "two heroic victory type
## soundtracks, have them play for mission successes on the stats screen"): a clean VICTORY's debrief
## plays one of the two, taking turns (a random one first each session). Any other outcome (PYRRHIC
## VICTORY, a withdrawal, a loss) keeps what it had: the mission's music hushed with the world (MissionHush).
## Each track plays once to its own written ending (both close on a final chord; ~2.7 / 3 min), on the MUSIC setting's bus
## (the debrief's hush mutes every other bus), faded in under the debrief's fade-up. Levels: each track's
## trim brings it to the mission music's loudness (-15.4 LUFS integrated, ffmpeg ebur128).

## [path, trim dB (to -15.4 LUFS)]
const TRACKS := [["res://audio/music/victory_brave.mp3", 0.7], ["res://audio/music/victory_triumph.mp3", 0.1]]
const DB := -2.0  # (main.MUSIC_DB: the mission music's own level)
const DELAY := 1.2  # s after the debrief starts (the world's audio fading out under it)
const FADE_IN := 1.5

static var _next := -1


## The track a debrief of this grade id plays ("" = none: not a clean VICTORY). Takes turns.
static func pick(grade_id: String) -> String:
	if grade_id != MissionStatus.VICTORY:
		return ""
	if _next < 0:
		_next = randi() % TRACKS.size()
	var path := String(TRACKS[_next][0])
	_next = (_next + 1) % TRACKS.size()
	return path


static func trim_of(path: String) -> float:
	for t in TRACKS:
		if String(t[0]) == path:
			return float(t[1])
	return 0.0


## The debrief came up (main._show_results): the victory music under `host` (the HUD), if it's a VICTORY.
static func play(host: Node, grade_id: String) -> AudioStreamPlayer:
	if grade_id == MissionStatus.VICTORY and MyMusic.on_air("mission") != "game":
		MyMusic.debrief(host)  # (the player's own music carries on in its place, or none: the MUSIC CHANNEL)
		return null
	var path := pick(grade_id)
	if path == "" or not ResourceLoader.exists(path):
		return null
	var st := load(path) as AudioStreamMP3
	if st == null:
		return null
	st.loop = false
	var ap := AudioStreamPlayer.new()
	ap.stream = st
	ap.bus = Game.music_bus()  # (the debrief's hush leaves it be: MissionHush)
	ap.volume_db = -60.0
	host.add_child(ap)
	LogBatch.out("VICTORY MUSIC %s (grade %s)" % [path.get_file(), grade_id])
	var want := DB + trim_of(path)
	var ref: WeakRef = weakref(ap)  # (not the player itself: a debrief left inside DELAY freed it, "Lambda capture at index 0 was freed", list item 76)
	host.get_tree().create_timer(DELAY).timeout.connect(func():
		var p := ref.get_ref() as AudioStreamPlayer
		if p == null:
			return
		p.play()
		p.create_tween().tween_property(p, "volume_db", want, FADE_IN).set_trans(Tween.TRANS_SINE))
	return ap
