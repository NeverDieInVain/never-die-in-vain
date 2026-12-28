class_name ArmyNet
extends Node
## The army net: soldiers on the ground being overrun, heard faint UNDER the radio (FIREFLIES' Kamiyama
## depot troops: scripts/depot.gd). Its own player on the Radio bus, quiet, ducked further whenever
## anything is on the main radio; never in the Radio queue, so it never holds up, delays or drops a
## line there (and isn't dropped itself just because others are talking: it plays under them).
## Paced by what happens on the ground: each trooper's death (depot.gd _troop_tick), a position
## going up (the ammo cook-off, the tank farm), each a chance of a transmission, throttled to a
## sporadic GAP_MIN..GAP_MAX s apart so it stays a horror in the background, not a wall of noise.
## Once the Grapplers are on the line (siege(): depot.gd, the "siege" cue) it doesn't wait for a
## death to be heard: men are being overrun all along the perimeter, a transmission every gap
## (SIEGE_DEATH_P of them a man dying on the net), through to the withdrawal.
## The takes: data/radio_lines.json an_* (tools/voice/lines.mjs) and data/radio_lines_armynet.json (men and
## women, one take per speaker), put far off and cut short by tools/voice/armynet.py into
## audio/army_net/<id>.wav. --radiolog prints each one.
## Which takes: pool_for() (every net builds its pool there): an_* plain lines go anywhere, an_<ctx>_* only
## where the place calls for them (CTX: a beach landing, a Hive), from the zone (ctx_of_zone) or the
## mission's own "ctx". No repeats: the last RECENT takes heard on ANY net (a static memory shared by every
## net, across stages and missions) are never picked again until they've dropped out of it.
## The fleet net (fleet(): OPERATION: BEACHHEAD's ship sequence, a story's [t, "army_net", "fleet"]): the fleet's channels
## instead, fn_* (ships' captains, the flagship's operations officer, the carrier's air boss and deck control, landing-craft
## control, the A-6 battalion), a steady bed of orders and reports that doesn't wait for anything to happen; army(ctx)
## puts it back to the army's takes. Only one net talks at a time (_air_until, shared by every net), and while one's the
## fleet's the others hold off (_fleet_net: on the ship, the line's net far off isn't heard).

const DIR := "res://audio/army_net/"
const CTX := ["beach", "hive"]  # the an_<ctx>_* sets (data/radio_lines_armynet.json)
const RECENT := 24  # takes heard lately that won't come round again (capped to most of a small pool)
static var _recent: Array = []  # every net's last takes, newest last
static var _air_until := 0.0  # radio.t: another net's take is on the air till then (nets never talk over each other)
static var _fleet_net: ArmyNet = null  # the net on the fleet's channels, if one is: the others hold off meanwhile
const FLEET_GAP_K := 0.3  # the fleet net's pace: x the gap (a busy CIC, one call on the heels of the last)
const VOL := -12.0  # under the radio
const DUCK := -21.0  # under a line on the main radio
const GAP_MIN := 6.0
const GAP_MAX := 14.0
const DEATH_P := 0.45  # each trooper's death: the chance it's heard
const SIEGE_DEATH_P := 0.55  # under siege: the share of transmissions that are a man dying
var radio: Radio
var ids: Array = []  # (the death screams among them: death_N, the shared male death-scream pool, audio/sfx/intense_male_death_N.wav put far off)
var _want_death := false
var _player: AudioStreamPlayer
var _next := 0.0  # radio.t: the earliest the next one goes out
var _pending := 0.0  # radio.t when something worth hearing happened (0: nothing)
var on := true
## A net's own pace (Story Mission 2's line: busier, more of it men dying): x the gap between
## transmissions, and the share of a siege's that are a man dying.
var gap_k := 1.0
var siege_death_p := SIEGE_DEATH_P
var sieged := false  # the Grapplers are on the line: it keeps coming (siege())
var chatter := false  # the fleet net: it keeps coming, no deaths (fleet())
var _gap_k0 := 1.0  # (the net's own pace, back after the fleet)
var _pre: Prefetch
var _was_under := false
var _under_s := 0.0  # s of the take on the air so far that played under a line on the main radio
var _id := ""  # (--radiolog: the take on the air, till _end_at by its length)
var _end_at := 0.0
var _rlog := "--radiolog" in OS.get_cmdline_user_args()


func _init(r: Radio, pool: Array = []) -> void:
	radio = r
	ids = VoiceMute.net_filter(pool) if not pool.is_empty() else pool_for(["an_", "death_"])
	_player = AudioStreamPlayer.new()
	_player.bus = "Radio"
	_player.volume_db = VOL
	add_child(_player)
	# Every take starts loading in the background now (held by the Prefetch for the mission), so
	# a transmission's first play doesn't load its WAV from disk mid-fight (in _process: a frame
	# spike on each new take, the moment a position is overrun).
	_pre = Prefetch.new()
	add_child(_pre)
	_fetch()


func _fetch() -> void:
	for id in ids:
		_pre.queue(DIR + String(id) + ".wav")  # (a few a frame: Prefetch.queue)


## The fleet's channels (fn_*) from now on: a steady bed of orders and reports, every gap, nothing needed to set it off.
func fleet() -> void:
	var pool := pool_for(["fn_"])
	if pool.is_empty():
		return
	if not chatter:
		_gap_k0 = gap_k
	ids = pool
	_fetch()
	chatter = true
	_fleet_net = self
	gap_k = FLEET_GAP_K
	on = true
	poke()
	if _rlog:
		LogBatch.out("RADIOLOG %.2f army net  FLEET: the fleet's channels, a steady bed (%d takes)" % [radio.t, ids.size()])


## Back to the army's takes (from the fleet): ctx's (CTX: "beach", "hive"), paced by what happens on the ground again.
func army(ctx: Array) -> void:
	var pool := pool_for(["an_", "death_"], ctx)
	if pool.is_empty():
		return
	ids = pool
	_fetch()
	if chatter:
		gap_k = _gap_k0
	_off_fleet()
	on = true
	if _rlog:
		LogBatch.out("RADIOLOG %.2f army net  ARMY %s: the army's takes again (%d)" % [radio.t, str(ctx), ids.size()])


## The takes a net plays: those starting with one of prefixes; an_<ctx>_* (CTX) only where ctx has it.
## (perf 2026-11-05: the radio folder's thousands of files listed once a run, not at every net's start: a 7 ms stall as
## THE SEAWALL's hold began)
static var _dir_names := PackedStringArray()
static var _pools := {}  # str(prefixes)|str(ctx) -> the names


static func pool_for(prefixes: Array, ctx: Array = []) -> Array:
	var out: Array = []
	if _dir_names.is_empty():
		var d := DirAccess.open(DIR)
		if d == null:
			return out
		var seen := {}
		for f in d.get_files():
			var nm0 := f.trim_suffix(".import").trim_suffix(".remap")
			if nm0.ends_with(".wav") and not seen.has(nm0):
				seen[nm0] = true
				_dir_names.append(nm0.get_basename())
	var key := str(prefixes) + "|" + str(ctx)
	if _pools.has(key):
		return VoiceMute.net_filter((_pools[key] as Array).duplicate())  # (each pool worked out once a run: no lambda per name per net)
	var have := {}
	for nm in _dir_names:
		if have.has(nm):
			continue
		var hit := false
		for pf in prefixes:
			if nm.begins_with(String(pf)):
				hit = true
				break
		if not hit:
			continue
		have[nm] = true
		var c := nm.get_slice("_", 1)
		if nm.begins_with("an_") and CTX.has(c) and not ctx.has(c):
			continue
		out.append(nm)
	_pools[key] = out.duplicate()
	# (the Developer 2026-11-19: "cull them, so their voices will be blank for now. I cant assess acting when its a constant mix
	# of both v3 and v4": in a sortie only the v4 speakers' takes, VoiceMute; an empty pool: the net stays quiet)
	return VoiceMute.net_filter(out)


## The context a zone gives the net: the Hive's zones a Hive assault, the naval Hive landing a beach as well.
static func ctx_of_zone(zone: String) -> Array:
	var out: Array = []
	if zone.begins_with("hive"):
		out.append("hive")
	if zone.contains("naval"):
		out.append("beach")
	return out


## One take from these, never one of this pool's last ones heard on any net (RECENT of them, or two
## thirds of a smaller pool, so there's always a choice left).
func _pick(pool: Array) -> String:
	var mine := _recent.filter(func(x): return pool.has(x))
	var k := mini(RECENT, pool.size() * 2 / 3)
	var shut := mine.slice(maxi(0, mine.size() - k))
	var fresh := pool.filter(func(x): return not shut.has(x))
	return String(fresh[randi() % fresh.size()])


static func _heard(id: String) -> void:
	_recent.erase(id)
	_recent.append(id)
	while _recent.size() > RECENT:
		_recent.pop_front()


## A trooper died (or near enough to the mic to be heard): maybe a transmission. sure: a death
## that's heard (a Grappler-class's kill: the men round him on the net, screaming).
func death(sure := false) -> void:
	if sure or randf() < DEATH_P:
		poke()
		_want_death = randf() < (0.75 if sure else 0.6)  # (a man dying on the net: more often a scream than words)


## The Grapplers are on the line: from now on the net doesn't fall quiet for long.
func siege() -> void:
	if sieged or not on:
		return
	sieged = true
	poke()
	_want_death = false  # (the first: the line breaking, in words)
	if _rlog:
		LogBatch.out("RADIOLOG %.2f army net  SIEGE: the Grapplers are on the line, the net keeps coming (%d takes)" % [radio.t, ids.size()])


## Something went badly on the ground (a position overrun, an explosion among them): a transmission soon.
func poke() -> void:
	if on and _pending <= 0.0:
		_pending = radio.t


func _process(dt: float) -> void:
	var under := not radio.current.is_empty()
	_player.volume_db = move_toward(_player.volume_db, DUCK if under else VOL, dt * 30.0)
	if _rlog and _id != "":
		if radio.t < _end_at:
			if under:
				_under_s += dt
			if under != _was_under:
				LogBatch.out("RADIOLOG %.2f army net  %s %s %.0f dB" % [radio.t, _id, "under " + String(radio.current[0]) + ": ducks to" if under else "in the clear: back up to", DUCK if under else VOL])
			_was_under = under
		else:
			LogBatch.out("RADIOLOG %.2f army net  %s ends (%.1f s of it under the main radio)" % [radio.t, _id, _under_s])
			_id = ""
	if on and (sieged or chatter) and _pending <= 0.0 and not _player.playing and radio.t >= _next:
		poke()  # (the line's being overrun, the fleet's busy: the next transmission's already coming)
		_want_death = sieged and randf() < siege_death_p
	if not on or _pending <= 0.0 or _player.playing or radio.t < _next or ids.is_empty():
		return
	if _fleet_net != null and _fleet_net != self and is_instance_valid(_fleet_net) and _fleet_net.on:
		_pending = 0.0
		return  # (the fleet's channels are on: this net isn't heard)
	if radio.t < _air_until and _air_until - radio.t < 30.0:
		return  # (another net's on the air: this one waits its turn; a stale one from another mission's radio doesn't count)
	if under and radio.tier(String(radio.current[0])) >= 3:
		return  # (never starts over a critical line: a death, a scream, the grief; it waits for it to end)
	if radio.t - _pending > 8.0:
		_pending = 0.0  # (stale: let the next death bring it)
		return
	var deaths := ids.filter(func(x): return String(x).begins_with("death_"))
	var words := ids.filter(func(x): return not String(x).begins_with("death_"))
	var id := _pick(deaths if (_want_death and not deaths.is_empty()) or words.is_empty() else words)
	_want_death = false
	_heard(id)
	var path := DIR + id + ".wav"
	if not ResourceLoader.exists(path):
		return
	var st = load(path)
	if st == null:  # (a dropped take whose .import lingers)
		return
	_player.stream = st
	_player.volume_db = DUCK if under else VOL
	_player.play()
	_air_until = radio.t + st.get_length()
	DevFlags.note("army_net", id, _player)
	_pending = 0.0
	_next = radio.t + _player.stream.get_length() + randf_range(GAP_MIN, GAP_MAX) * gap_k
	_id = id
	_end_at = radio.t + _player.stream.get_length()
	_under_s = 0.0
	_was_under = under
	if _rlog:
		LogBatch.out("RADIOLOG %.2f army net  %s %.1f s at %.0f dB (under %s)%s" % [radio.t, id, _player.stream.get_length(), _player.volume_db,
			"nothing" if not under else String(radio.current[0]), " [siege]" if sieged else " [fleet]" if chatter else ""])


## One take now, then the net goes dead (REFUGEE EXTRACTION, every convoy burned: a scream on the net
## and then nothing; the crowd's "get on the bus!" never heard again over a town with no buses left).
func last(id: String) -> void:
	var path := DIR + id + ".wav"
	if on and ResourceLoader.exists(path) and not VoiceMute.net_filter([id]).is_empty():  # (VoiceMute: a v3 take, silence)
		var st = load(path)
		if st != null:
			_player.stream = st
			_player.volume_db = VOL
			_player.play()
			_air_until = radio.t + st.get_length()
			_heard(id)
			DevFlags.note("army_net", id, _player)
			if _rlog:
				LogBatch.out("RADIOLOG %.2f army net  %s %.1f s, the last: then silence" % [radio.t, id, st.get_length()])
	on = false
	_pending = 0.0
	sieged = false
	_off_fleet()


func stop() -> void:
	on = false
	_off_fleet()
	if _player.playing:
		_air_until = 0.0
	_player.stop()


func _off_fleet() -> void:
	chatter = false
	if _fleet_net == self:
		_fleet_net = null


func _exit_tree() -> void:
	_off_fleet()
