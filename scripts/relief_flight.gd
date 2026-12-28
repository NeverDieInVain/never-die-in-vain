class_name ReliefFlight
extends Node
## THE RELIEF FLIGHT (the Developer's LASERJAGD notes 2026-10-22 #5): a hold beat after the hunt (ADDITIONAL
## ORDER: HELP THE LINE; the HOLD exit) cues [t, "relief", post, from]. CP says a relief flight is coming and
## when, the HUD counts its ETA (RELIEF ETA m:ss), and it really flies in: four AI Type-89s in slots
## SLOT0..SLOT0+3 (25-28) appear spawn_back m behind the post (on the friendly side, toward `from`) once the
## ETA is down to their flight time, and fly to the post; on station the beat's until "relief" moves on and
## they hold the line while the player's flight pulls back. Tied to the DIFFICULTY grade (the Developer: at B
## help must clearly come; S is brutal): data/sorties/<type>/relief.json (eta, delay, short, none per grade).
## The hold is never easier for it: nothing arrives early, and until it's on station the line is the flight's.
##
## Every machine runs the cue (StorySortie.CLIENT_CUES) and rolls the same plan from the sortie's seed: the
## radio, the ETA and the spawn happen everywhere at once; the host flies Wingman nodes, the clients put
## RemotePilot puppets on them (main.gd sends every AI Wingman's state). OtherWing.owns() covers these slots
## (not the player's flight: supply, the roster, the debrief's losses, the acting SL).
## Log: RELIEF lines.
##
## A TIMED HOLD (the shotdown / resupply exits: the flight holds the line on a clock till the bombers come; the
## Developer's LASERJAGD report 2026-10-25 #9: "NO TSFs deployed to also help us"): the cue's fifth item names a
## profile of relief.json ("profiles": {"<name>": {keys over the base}}): an ETA inside the hold, and no CP "pull
## back" on station (the flight stays on the line with them till the carpet). The hold is any beat that waits on
## "relief" or fights on a hold post (pilot "fight", lead mode "hold"); once the flight's off the line, a relief not
## there yet stands down. In a timed hold the ETA rides on the TIME note (note()).

const SLOT0 := 25
const N := 4
const CFG_PATH := "res://data/sorties/%s/relief.json"
const COL := Color(0.62, 0.6, 0.78)  # (the radar's other wings' violet: OtherWing.owns)
const RADIO_COL := Color(0.78, 0.7, 1.0)

var s: Story
var ss: StorySortie
var m
var cfg: Dictionary = {}
var host := true
var lead := Story.Lead.new()
var _nav: FlightNav = lead.navi("RELIEF", "the relief flight")  # HOW it moves: the shared layer (scripts/flight_nav.gd)
var pilots: Array = []
var members: Array = []
var cs := "OBORO"
var grade := "B"
var post := Vector3.ZERO
var spawn_at := Vector3.ZERO
var phase := "coming"  # (standby: on call ->) coming -> inbound (in the world) -> station; "none": nobody's coming
var t := 0.0
var eta := 0.0  # s from the cue to on station, as it stands (a delay adds to it)
var _eta0 := 0.0
var _delay := 0.0
var _delay_at := -1.0  # t CP says it's late
var _short := false
var _n := N
var _said30 := false
var on_station := false
var done := false  # (the hold is over: on station, every machine lost, or nobody's coming and the hold's run out)
var _hold_none := 240.0
var _log := true


static func cfg_of(type: String) -> Dictionary:
	var p := CFG_PATH % type
	if type == "" or not FileAccess.file_exists(p):
		return {}
	var d = Mods.read_json(p)
	return d if d is Dictionary else {}


static func owns(slot) -> bool:
	var sl := int(slot)
	return sl >= SLOT0 and sl < SLOT0 + N


func setup(story: Story, p_ss: StorySortie, c: Dictionary, p_post: Vector3, from: Vector3, profile := "") -> void:
	s = story
	ss = p_ss
	m = story.m
	cfg = c.duplicate(true)
	var pf: Dictionary = (c.get("profiles", {}) as Dictionary).get(profile, {})
	for k in pf:
		if not String(k).begins_with("_"):
			cfg[k] = pf[k]  # (the profile's keys over the base: a timed hold's ETA)
	host = Net.is_host()
	post = p_post
	var r: Dictionary = m.mission_data.get("sortie_roll", {})
	grade = String(r.get("grade", "B"))
	if grade == "":
		grade = "B"
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("relief:%d" % int(r.get("seed", 0)))  # (every machine the same plan)
	var none_p := float((cfg.get("none", {}) as Dictionary).get(grade, 0.0))
	var er: Array = (cfg.get("eta", {}) as Dictionary).get(grade, [200.0, 230.0])
	var dl: Array = (cfg.get("delay", {}) as Dictionary).get(grade, [0.0, 0.0, 0.0])
	var sh := float((cfg.get("short", {}) as Dictionary).get(grade, 0.0))
	var x_none := rng.randf()
	_eta0 = rng.randf_range(float(er[0]), float(er[1]))
	var x_delay := rng.randf()
	var dsec := rng.randf_range(float(dl[1]), float(dl[2])) if dl.size() > 2 else 0.0
	var x_short := rng.randf()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--relief-eta="):
			_eta0 = float(a.substr(13))  # (tests: sooner)
		elif a == "--relief=none":
			x_none = -1.0
		elif a.begins_with("--relief-send-at="):
			cfg["send_at_alive"] = int(a.substr(17))  # (tests: on call at this many TSFs)
	_hold_none = float(cfg.get("hold_none", 240.0))
	var oc := ""
	if ss.other != null:
		oc = ss.other.cs
	var fl := Radio.flight_for(m.mission_data, String(m.mission_data.get("id", "")))
	for k in cfg.get("callsigns", ["OBORO", "SHIDEN"]):
		if String(k) != oc and String(k) != fl:
			cs = String(k)
			break
	var dir := Vector3(from.x - post.x, 0, from.z - post.z)
	dir = dir.normalized() if dir.length() > 1.0 else Vector3(0, 0, 1)
	spawn_at = post + dir * float(cfg.get("spawn_back", 3800.0))
	spawn_at.y = Terrain.height(spawn_at.x, spawn_at.z)
	# The flight holds beside the post, not on top of the player's flight.
	var side := Vector3(-dir.z, 0, dir.x) * float(cfg.get("post_side", 320.0))
	post += side
	post.y = Terrain.height(post.x, post.z)
	_send_at = int(cfg.get("send_at_alive", -1))
	if x_none < none_p:
		phase = "none"
		eta = _hold_none
		_say("st_sj_cp_relief_none", true)
	else:
		_delay = dsec if x_delay < float(dl[0]) else 0.0
		_short = x_short < sh
		_n = N - 1 if _short else N
		if _send_at >= 0:
			# (ON CALL, the Developer 2026-10-30: "we already have 8 TSF's in the mission - only send one if we get to
			# the line and there are not enough TSFs left alive e.g. 4 or less": nothing said, nothing on the HUD,
			# till the TSFs on the line are down to send_at_alive; then CP sends it, the ETA from then: tick)
			phase = "standby"
		else:
			_dispatch()
	if _log:
		LogBatch.out("RELIEF %.1f %s FLIGHT (grade %s)%s: %s; post (%.0f, %.0f), in from (%.0f, %.0f)" % [m.mission_t, cs, grade, (" [%s]" % profile) if profile != "" else "",
			"NONE: hold %.0f s" % _hold_none if phase == "none" else "%sETA %.0f s%s%s" % ["ON CALL (sent at %d TSFs or fewer), then " % _send_at if phase == "standby" else "", _eta0,
			(", +%.0f s late" % _delay) if _delay > 0.0 else "", ", a machine short" if _short else ""],
			post.x, post.z, spawn_at.x, spawn_at.z])


## CP sends it: the ETA from now (t), the radio, the pilots' voice banks.
func _dispatch() -> void:
	phase = "coming"
	eta = t + _eta0
	if _delay > 0.0:
		_delay_at = t + clampf(_eta0 * 0.45, 40.0, _eta0 - 45.0)
	var _hq := Hitch.ts()
	_say("st_sj_cp_relief_%d" % clampi(roundi(_eta0 / 60.0), 1, 5), true)  # (_1 / _2: a timed hold's, a minute or two out)
	_hq = Hitch.lap2("relief.say", _hq)
	# The four pilots now, their voice banks (6-20 MB each) read on a worker thread over the minutes before they
	# fly in: loaded on the spawn's frame they were ~170 ms of the Developer's 700 ms hitch (playtest 2026-10-25 #3).
	members = (_pre_members if not _pre_members.is_empty() else _make_members(m, ss)).duplicate(true)
	_hq = Hitch.lap2("relief.members", _hq)
	var pre := Prefetch.new()
	add_child(pre)
	for mb in members:
		pre.request(PilotVoice.DIR + String(mb["voice"]) + ".wav")


## The TSFs still in the fight: the player's flight and the other flight (not this one). Game.wing holds the AI
## machines and the other humans; this machine's own pilot is Game.player.
func _tsf_alive() -> int:
	var n := 1 if Game.player != null and is_instance_valid(Game.player) and bool(Game.player.alive) else 0
	for w in Game.wing:
		if is_instance_valid(w) and bool(w.alive) and not owns(w.slot):
			n += 1
	return n


## The relief's paint scheme built at the mission's load (StorySortie.setup, when a beat cues a relief): the first
## machine in a new livery bakes its merged part meshes and their LODs (~300 ms on one frame; the next ones ~7 ms).
## Built on the spawn's frame it was most of the Developer's 700 ms hitch at T+7:25 (playtest 2026-10-25 #3).
## (Livery.as_ai, as Wingman.setup builds them: the AI's markings are part of the livery the bake is kept by. Without it
## since the AI markings of 2026-11-11 the prewarm baked a livery nobody flew: 373 ms at the spawn again, the Developer's
## report 2026-11-12 #4, 470-520 ms here)
static func prewarm(c: Dictionary) -> void:
	var mm := MechModel.new(COL, Color(0.17, 0.2, 0.28), false, Livery.as_ai(Livery.normalize(c.get("livery", {}))), SLOT0, MechModel.style_for({"slot": SLOT0, "flight": "relief", "role": "wingman"}))
	mm.free()


func _say(id: String, urgent := false) -> void:
	if s.radio.EVENTS.has(id):
		s._say(id, urgent)
	elif _log:
		LogBatch.out("RELIEF no radio line %s" % id)


func tick(dt: float) -> void:
	t += dt
	var lm := s.beat.get("lead", {}) as Dictionary
	# (a hold post: lead mode "hold", or the plan's fight post: Story's lead mode "plan" with "end": "post")
	var holding := (s.beat.get("until", {}) as Dictionary).has("relief") or (String(s.beat.get("pilot", "")) == "fight" and (String(lm.get("mode", "")) == "hold" or (String(lm.get("mode", "")) == "plan" and String(lm.get("end", "")) == "post" and not str(s.beat.get("waypoint", "")).begins_with("lasers:"))))
	if holding:
		_seen_hold = true
	elif _seen_hold and not done:
		# (the hold's over without them: the wave thrown back, or the flight recalled dry; they're stood down,
		# nobody on the radio about a line that no longer needs them)
		done = true
		if phase == "inbound":
			phase = "station"
		else:
			phase = "stood_down"
		s.hud.objective_note = ""
		if _log:
			LogBatch.out("RELIEF %.1f stood down: the hold ended before they got there (%s)" % [m.mission_t, s.beat.get("id", "?")])
	_hud()
	if done:
		if phase == "station" and host:
			_land()
		return
	if phase == "standby":
		if holding and _tsf_alive() <= _send_at:
			if _log:
				LogBatch.out("RELIEF %.1f sent: %d TSFs left on the line (%d or fewer), ETA %.0f s" % [m.mission_t, _tsf_alive(), _send_at, _eta0])
			_dispatch()
		return
	if phase == "none":
		if t >= _hold_none:
			done = true
			if _log:
				LogBatch.out("RELIEF %.1f nobody came: the hold's run out (%.0f s)" % [m.mission_t, t])
		return
	if _delay_at >= 0.0 and t >= _delay_at:
		_delay_at = -1.0
		eta += _delay
		_say("st_sj_cp_relief_late", true)
		if _log:
			LogBatch.out("RELIEF %.1f held up: ETA now %.0f s" % [m.mission_t, eta])
	if _short and phase == "inbound" and not _said_short:
		_said_short = true
		_say("st_sj_cp_relief_short", false)
	if not _said30 and eta - t <= 30.0:
		_said30 = true
		_say("st_sj_ln_relief30", true)
	if phase == "coming" and _banked < members.size():
		# (one bank a tick once its file is in: the index parse and the sample copy, a few ms each, off the spawn)
		var key := String(members[_banked]["voice"])
		var wav := PilotVoice.DIR + key + ".wav"
		if ResourceLoader.has_cached(wav) and ResourceLoader.load_threaded_get_status(wav) != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			PilotVoice.preload_bank(key)
			_banked += 1
	var fly_s := float(cfg.get("spawn_back", 3800.0)) / float(cfg.get("speed", 140.0))
	if phase == "coming" and t >= eta - fly_s:
		_spawn()
	if phase == "inbound":
		if host:
			var d := _fly(post, float(cfg.get("speed", 140.0)), dt)
			if d < float(cfg.get("station_r", 220.0)) and t >= eta - 5.0:
				_on_station()
			elif _alive_n() == 0:
				done = true
				if _log:
					LogBatch.out("RELIEF %.1f every machine lost on the way in" % m.mission_t)
		elif t >= eta + 2.0:
			on_station = true  # (a client's HUD: the host's beat moves on)
			phase = "station"
			done = true


var _said_short := false
var _seen_hold := false
var _send_at := -1  # (relief.json send_at_alive: on call till the TSFs alive are down to this; -1 sent at the cue)
var _banked := 0  # members whose voice bank is built (tick, before the spawn)


## On station, the lead's down on the line (the Developer 2026-10-29, "instead of hovering on the line they can land and
## rest fuel"): its NOE flag off, so its four drop into jump mode on its flanks as the flight does on a hold (Wingman's
## want_fight: on their feet, walking and hopping, fighting what comes), not hovering in formation 28 m up burning fuel.
func _land() -> void:
	lead.noe = false
	lead.agl = 0.0
	lead.vel = Vector3.ZERO
	lead.pos = Vector3(post.x, Terrain.height(post.x, post.z), post.z)


func _on_station() -> void:
	on_station = true
	done = true
	phase = "station"
	var on_line := String(cfg.get("on_line", "st_sj_cp_relief_on"))  # (a timed hold: "": the flight stays on the line with them)
	if on_line != "":
		_say(on_line, true)
	if _log:
		LogBatch.out("RELIEF %.1f on station at (%.0f, %.0f): %d of %d machines" % [m.mission_t, lead.pos.x, lead.pos.z, _alive_n(), _n])


func _hud() -> void:
	if s.timer > 0.0 or done or phase == "standby":
		return
	var left := maxi(ceili(eta - t), 0)
	if phase == "none":
		s.hud.objective_note = "NO RELIEF - HOLD  %d:%02d" % [left / 60, left % 60]
	elif phase != "station":
		s.hud.objective_note = "RELIEF ETA  %d:%02d" % [left / 60, left % 60]


## A timed hold's HUD (Story writes "TIME m:ss" every frame and adds this): "   RELIEF m:ss", or "".
func note() -> String:
	if done or phase in ["none", "station", "stood_down", "standby"]:
		return ""
	var left := maxi(ceili(eta - t), 0)
	return "   RELIEF %d:%02d" % [left / 60, left % 60]


func _spawn() -> void:
	phase = "inbound"
	var t0 := Hitch.t()
	if members.is_empty():
		members = _make_members(m, ss)
	for mb in members:
		PilotVoice.preload_bank(String(mb["voice"]))  # (fetched in the background since the cue: from the cache now)
	t0 = Hitch.lap2("relief.voices", t0)
	var dv := Vector3(post.x - spawn_at.x, 0, post.z - spawn_at.z)
	var yaw := atan2(-dv.x, -dv.z)
	var b := Basis(Vector3.UP, yaw)
	var agl := float(cfg.get("agl", 28.0))
	lead.pos = spawn_at + Vector3(0, agl, 0)
	lead.yaw = yaw
	lead.noe = true
	lead.agl = agl
	_nav.alt = agl
	_nav.log = _log
	var liv := Livery.normalize(cfg.get("livery", {}))
	var classes: Array = (cfg.get("classes", {}) as Dictionary).get(grade, ["VETERAN", "PILOT", "ROOKIE", "ROOKIE"])
	for i in _n:
		var slot := SLOT0 + i
		var at := spawn_at + b * _off("slots", i)
		at.y = Terrain.height(at.x, at.z) + agl
		var label := "%s-%d" % [cs, i + 1]
		var mb: Dictionary = members[i]
		m.hud.names[slot] = [label, String(mb["callsign"])]
		Radio.CAST[str(slot)] = {"name": "%s  %s" % [label, String(mb["callsign"])], "col": RADIO_COL, "look": mb["look"], "gen": true, "voice": String(mb["voice"])}  # ("voice": VoiceMute, the Developer 2026-11-19: "cull them... I cant assess acting when its a constant mix of both v3 and v4")
		if host:
			var wm := Wingman.new()
			wm.slot = slot
			wm.flight = "relief"  # (THE TSF CHOICE: MechModel.style_for)
			wm.died.connect(_on_died)
			wm.setup(str(slot), _off("slots", i), at, COL, liv.duplicate(true))
			wm.yaw = yaw
			wm.label = label
			wm.flank = _off("flanks", i)
			var cl := String(classes[mini(i, classes.size() - 1)])
			if cl in PilotRanks.ids():
				wm.set_skill(PilotRanks.skill(cl))
				wm.pilot_class = cl
			m.world_root.add_child(wm)
			Game.wing.append(wm)
			pilots.append(wm)
		else:
			var rp := RemotePilot.new()
			rp.flight = "relief"
			rp.setup(slot, COL, liv.duplicate(true))
			rp.callsign = str(slot)
			rp.pos = at
			rp.position = at
			m.world_root.add_child(rp)
			Game.wing.append(rp)
			m.remotes[slot] = rp
			pilots.append(rp)
	Hitch.lap_s("relief.machines", t0)
	if _log:
		LogBatch.out("RELIEF %.1f %s FLIGHT inbound: %d machines at (%.0f, %.0f), %.0f s out" % [m.mission_t, cs, _n, spawn_at.x, spawn_at.z, eta - t])


func _on_died(slot: int, why: String) -> void:
	if _log:
		LogBatch.out("RELIEF %.1f %s-%d KIA: %s (%s, %d left)" % [m.mission_t, cs, slot - SLOT0 + 1, why, phase, _alive_n()])


func _alive_n() -> int:
	var n := 0
	for w in pilots:
		if is_instance_valid(w) and w.alive:
			n += 1
	return n


func _off(key: String, i: int) -> Vector3:
	var a: Array = (cfg.get(key, {}) as Dictionary).get(str(i), [0.0, 0.0, 0.0])
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


## The lead toward `to` at `speed` on the deck: FlightNav.fly (the herd guard, the banked turn). The post is the
## line it's come to hold: a fight, not a wait (no standoff).
func _fly(to: Vector3, speed: float, dt: float) -> float:
	return _nav.fly(to, speed, dt, true, float(cfg.get("agl", 28.0)), 1.5, 5.0, false, "dir", phase)


## Four generated pilots (PilotGen, seeded: every machine the same), clear of the flight's and the other flight's.
## The relief's four pilots drawn at the load (StorySortie._prewarm_relief): PilotGen.generate's voice and portrait
## picks were 12.5 ms on the cue's frame (the drift mouth's hold, BEACHHEAD's bench 2026-11-03). The same draw: the
## flight's pilots and the other flight's are known by then.
static var _pre_members: Array = []


static func prewarm_members(p_m, p_ss) -> void:
	_pre_members = _make_members(p_m, p_ss)


## (salt, also: another flight's four (OrbitalDivers): their own draw, clear of `also`'s as well)
static func _make_members(m, ss, salt := 11, also: Array = []) -> Array:
	var taken := {"callsign": {}, "portrait": {}, "voice": {}}
	for sl in range(1, Net.MAX_PILOTS + 1):
		var fm := PilotGen.flying(sl)
		if not fm.is_empty():
			taken["callsign"][String(fm.get("callsign", ""))] = true
			taken["voice"][String(fm.get("voice", ""))] = true
	if ss.other != null:
		for mb in ss.other.members:
			taken["callsign"][String(mb["callsign"])] = true
			taken["voice"][String(mb["voice"])] = true
	for mb in also:
		taken["callsign"][String(mb["callsign"])] = true
		taken["voice"][String(mb["voice"])] = true
	var out := []
	var seed := int(m.mission_data.get("sortie_roll", {}).get("seed", 1)) * 53 + salt
	var k := 0
	while out.size() < N and k < 40:
		var mb := PilotGen.generate(seed, k, taken)
		k += 1
		if taken["callsign"].has(mb["callsign"]) or taken["voice"].has(mb["voice"]):
			continue
		taken["callsign"][mb["callsign"]] = true
		taken["voice"][mb["voice"]] = true
		out.append(mb)
	while out.size() < N:
		out.append(PilotGen.generate(seed, 100 + out.size(), {}))
	return out


func _exit_tree() -> void:
	for i in N:
		Radio.CAST.erase(str(SLOT0 + i))
