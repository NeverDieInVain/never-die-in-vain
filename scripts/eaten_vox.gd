class_name EatenVox
extends RefCounted
## The generic being-eaten vocal pool (audio/sfx/eaten_m_*, eaten_f_* screams of horror; gurgle_m_*,
## gurgle_f_* the scream choking off into gargling at the bite): nobody's own voice, so any pilot
## can use them, picked by the pilot's body (look "body": male / female). Made by
## tools/eaten_vox_gen.sh + tools/sfx_deaths.py, QC'd in the gpt-room.
##
## Used by the Soldier-class squeeze-in (CockpitDeath for you, SoldierInCam for a wingmate), and
## layered under the existing breach bite and the caught-on-foot death.

static var _players: Array[AudioStreamPlayer] = []
static var _next := 0
static var _last := {}  # pool -> the take played last (never twice running)


## "m" or "f" for a pilot (the player, a Wingman, a RemotePilot): their look's body.
static func gender_of(v) -> String:
	var lk: Dictionary = PilotFigure.look_of(v) if v != null else {}
	return "m" if String(lk.get("body", "female")) == "male" else "f"


## Play one take of `what` ("eaten" | "gurgle") for pilot `v` on `bus` ("ExplNear": in your own
## ears; "Radio": a wingmate's open mic). Returns its length (0: nothing to play).
static func play(v, what: String, db := 0.0, bus := "ExplNear") -> float:
	var sfx = Game.sfx
	if sfx == null:
		return 0.0
	var pool := "%s_%s" % [what, gender_of(v)]
	var takes: Array = []
	if bus == "Radio":  # a wingmate's open mic: the takes carry the radio treatment baked in
		takes = sfx._takes("radio_" + pool)
		if not takes.is_empty():
			pool = "radio_" + pool
	if takes.is_empty():
		takes = sfx._takes(pool)
	if takes.is_empty():
		return 0.0
	var i := randi() % takes.size()
	if takes.size() > 1 and i == int(_last.get(pool, -1)):
		i = (i + 1) % takes.size()
	_last[pool] = i
	if _players.is_empty() or not is_instance_valid(_players[0]):
		_players.clear()
		for k in 3:
			var p := AudioStreamPlayer.new()
			sfx.add_child(p)
			_players.append(p)
	var p := _players[_next]
	_next = (_next + 1) % _players.size()
	p.bus = Game.voice_bus() if bus == "ExplNear" else bus  # (VOICE ACTING: your own ears too: muted with the setting; "Radio" is already under it)
	p.stream = takes[i]
	p.pitch_scale = randf_range(0.96, 1.04)
	p.volume_db = db
	p.play()
	DevFlags.note("eaten_vox", pool, p, {"speaker_name": "(scream pool %s)" % pool})
	return (takes[i] as AudioStream).get_length()


## Cut every pool voice dead (the bite, the black).
static func stop() -> void:
	for p in _players:
		if is_instance_valid(p):
			p.stop()
