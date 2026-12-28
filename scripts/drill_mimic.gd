class_name DrillMimic
extends RefCounted
## PROLOGUE I (data/missions/prologue_01.json, the story block's "mimic"): the rest of Hotaru Flight
## doing each drill alongside the player, not standing about (the Developer: "can other rookies copy
## the actions you are doing if relevant, not just stand still"). Purely a show: nothing here
## touches the player's drills (their until conditions are the player's own), nobody is hurt.
##
## Each pilot of the story flight (Tachibana and the six rookies) is driven as a puppet
## (Wingman.puppet: its AI is off while this drives it): a small body of its own (on the legs, a leg
## jump, on the units, NOE), posed through its MechModel like the AI's. Every beat each pilot gets a
## short script of steps (_plan): walk / skim / walk backwards to a spot, turn, look, hop, light the
## units and hold a height, climb, come down (hard: the thud), fly the terrain assist, dash, the
## pivot burn, the NOE loop, raise the rifles, fire at their own boards, change magazines, swing
## the cannons out. Steps marked "pre" run at once (back to their place for the drill); the rest
## wait for the drill's instruction (GO_AFTER s into it, or heard out), plus the pilot's own stagger:
## eager Ogata first, careful Kurosawa, hesitant Iwasaki late and timid, Fujimura fumbling, Asakura
## overdoing it. A pilot done (or waiting on the player) idles: shifts its feet, looks about,
## glances at Tachibana or the player, stretches; on the units it bobs a little.
##
## Places: on the apron the flight keeps its line abreast (35 m apart, the player's lane in the
## middle), Tachibana ahead and to the left, facing them. On the range (from the dash drill) the
## rookies stand well out to either side of the player's lane (100-250 m: clear of the player's
## boards, ±75 m) and Tachibana behind the line. Nobody comes within SEP_R of the player or each
## other (they step / slide aside).
##
## The NOE loop: nobody goes before the player does (the Developer: the barks waited for nobody in
## the air). Once the player is in NOE, Tachibana lifts off and leads the loop (range -> TURN POINT
## -> range) a little ahead of the player's own progress along it (never running off: if the player
## hangs back, she waits for them), the rookies in a loose gaggle on her (Iwasaki low and wallowing);
## on the way back they land on their range spots.
##
## The range: each rookie gets plywood of its own (WoodTargets boards with an "owner": not the
## player's, their kills not the player's tally) out in front of its own spot: two rifle boards
## (the rifle drill), a Tank-class board for the cannons, and Kurosawa and Ogata a far one for the
## zoom. Their rounds are harmless tracers (damage 0: nothing they meet is hurt) and whether a burst
## hits is the pilot's own roll (HIT): the board is struck when the round would have got there.
## Cannons only in the cannon drill; rifles only from the rifle drill on.
##
## Events (for the story's "when:" cue times, Prologue.when): "<cs>.<step>" when a step starts
## ("S7.back", "S8.skim", "S3.lit", "S7.hop.done", "S7.thud", "S8.assist", "S3.dash2", "S7.pivot.done",
## "S6.noe.up", "S3.fire", "S3.miss", "S7.reload", "S6.cannon", "S5.farhit"...) and "player.noe".
## Logged: MIMIC lines (each step as it starts, with the beat time) and P1LINE lines (each of the
## prologue's lines as it goes out, with the player's state and who's in the air).

const LANE := {"S1": -3, "S2": -2, "S3": -1, "S5": 1, "S6": 2, "S7": 3, "S8": 4}
const APRON_GAP := 35.0
const RANGE_BEATS := ["dodge", "pivot", "noe", "noe_back", "rangeland", "safety", "fire", "reload", "alt", "kit", "pintles", "zoom", "stand_down"]
const LEG_G := 25.0  # a leg jump's fall (PilotMech.LEG_JUMP_V 15 m/s: ~4.5 m up, ~1.2 s)
const SEP_R := 26.0  # m: nobody closer than this to the player or each other (NOE: SEP_R * 1.7)
const RIFLE_GUN := {"dmg": 0.0, "cal": 1.0}  # (harmless: the tracer and the report, nothing hurt)
const CANNON_GUN := {"dmg": 0.0, "cal": 2.4, "splash": 3.0}
## The NOE gaggle: spots on Tachibana (x right, z behind; each on the side of the line it stands on,
## so nobody crosses another lifting off), loose; and how long after the player
## went NOE each lifts off.
const NOE_SPOT := {"S3": Vector3(-55, 0, 50), "S2": Vector3(-120, 0, 110), "S5": Vector3(55, 0, 45), "S6": Vector3(100, 0, 170), "S7": Vector3(150, 0, 110), "S8": Vector3(210, 0, 60)}
const NOE_GO := {"S1": 0.6, "S3": 0.9, "S8": 1.3, "S2": 1.8, "S5": 2.3, "S7": 3.1, "S6": 4.6}
const NOE_ALT := {"S1": 16.0, "S2": 17.0, "S3": 20.0, "S5": 16.0, "S6": 11.0, "S7": 18.0, "S8": 22.0}
const NOE_LEAD := 140.0  # m Tachibana keeps ahead of the player's progress round the loop
## A burst's chance of hitting the pilot's own board.
const HIT := {"S2": 0.55, "S3": 0.3, "S5": 0.85, "S6": 0.4, "S7": 0.45, "S8": 0.5}

var s  # Story
var pr  # Prologue
var p: PilotMech
var m
var st := {}  # cs -> that pilot's state
var _on := false
var _beat := ""
var _bt := 0.0
var _heard := -1.0  # beat time the drill's instruction was heard out (-1: not yet)
var _fr: Array = []  # this beat's frame: [origin, forward, right, yaw]
var _events := {}  # name -> mission time it last happened
var _beat_at := 0.0  # mission time this beat began
var _first := true
var _hits: Array = []  # [due mission time, board, owner cs, dmg, dir, "far"]
var _line := ""
var _boards_for := {}  # beat id -> done
var _prog := 0.0  # the NOE loop: the player's progress round it (m), never backwards
var _log := true
var _min_d := INF  # (the log) the closest any two machines (the flight and the player) came this beat
var _min_who := ""


func _init(story, prologue) -> void:
	s = story
	pr = prologue
	p = story.p
	m = story.m
	for cs in LANE:
		if s.flight.has(cs):
			var w: Wingman = s.flight[cs]
			w.puppet = self
			st[cs] = _fresh(w)


func _fresh(w: Wingman) -> Dictionary:
	return {"cs": String(w.callsign), "mode": "legs", "goal": Vector3.INF, "top": 0.0, "acc": 30.0, "gait": "", "arrive": 3.0,
		"alt": 0.0, "climb": 10.0, "drop": 0.0, "face": INF, "turn": 1.6, "aim": Vector2.ZERO, "aim_t": Vector2.ZERO, "arms": 0.0, "arms_t": 0.0,
		"steps": [], "si": 0, "t": 0.0, "new": true, "delay": 0.0, "home": w.pos, "home_yaw": w.yaw, "piv": {}, "crouch": 0.0,
		"idle_t": randf_range(2.0, 6.0), "idle_do": "", "idle_left": 0.0, "shuffle": Vector3.ZERO, "glance": INF, "smoke": 0.0, "struggle": 0.0,
		"launched": false, "noe_said": false, "boards": {}, "tgt": {}, "cool": 0.0, "burst": 0, "gun": 0, "miss": 0, "dashes": 0,
		"busy": false, "skim": false, "t_air": 0.0}


## Wingman.update: this pilot's body is ours (not before the first drill: the boarding beat is the hangar's).
func drives(_w: Wingman) -> bool:
	return _on


# --- the beat ---

## Prologue's tick (after main.gd's: the story's beat is current).
func tick(dt: float) -> void:
	var id := String(s.beat.get("id", ""))
	if id != _beat:
		_begin(id)
	_bt += dt
	if _heard < 0.0 and _on and (not bool(s.beat.get("listen", false)) or Prologue.heard(s) or _into_instruction() >= GO_AFTER):
		_heard = _bt
		if _log:
			LogBatch.out("MIMIC %.1f %s: %.1f s into the instruction (beat t %.1f): the flight goes" % [m.mission_t, _beat, _into_instruction(), _bt])
	if p.noe and not seen("player.noe"):
		emit("player.noe")
	if not _boards_for.has(_beat) and _bt > 0.3:
		_boards_for[_beat] = true
		_add_boards(_beat)
	var now: float = m.mission_t
	for i in range(_hits.size() - 1, -1, -1):
		var h: Array = _hits[i]
		if now < float(h[0]):
			continue
		_hits.remove_at(i)
		var bd: Dictionary = h[1]
		if pr.wood != null and bd["alive"]:
			pr.wood.hit(bd, float(h[3]), WoodTargets.aim_point(bd), h[4])
			if not bd["alive"]:
				emit("%s.kill" % h[2])
				if String(h[5]) == "far":
					emit("%s.farhit" % h[2])
	_line_log()
	if _on and Engine.get_physics_frames() % 6 == 0:
		var all: Array = [p]
		for cs in st:
			all.append(s.flight[cs])
		for i in all.size():
			for j in range(i + 1, all.size()):
				var a = all[i]
				var c = all[j]
				if absf(a.pos.y - c.pos.y) > 20.0:
					continue
				var dd := _flat(a.pos, c.pos)
				if dd < _min_d:
					_min_d = dd
					_min_who = "%s-%s at %.1f, %.0f m apart in height" % ["ME" if a == p else a.callsign, c.callsign, m.mission_t, absf(a.pos.y - c.pos.y)]


## Seconds the drill's instruction (the beat's first line) has been on the air (-1: not yet).
## The flight doesn't wait for Tachibana to finish: they're at it GO_AFTER s in (so what they're
## heard saying about it can go out while the player is still listening).
const GO_AFTER := 1.5


func _into_instruction() -> float:
	var first := ""
	for c in s.beat.get("cues", []):
		if String(c[1]) == "say":
			first = String(c[2])
			break
	if first == "":
		return 99.0
	var t0: float = s.radio.started.get(first, -1.0)
	if t0 < s._beat_radio_t:
		return -1.0
	return s.radio.t - t0


func _begin(id: String) -> void:
	if _log and _on:
		LogBatch.out("MIMIC %.1f %s over: closest two machines came %.0f m (%s)" % [m.mission_t, _beat, _min_d, _min_who])
	_min_d = INF
	_beat = id
	_bt = 0.0
	_heard = -1.0
	_beat_at = m.mission_t
	if id == String(s.order[0]):
		return  # (boarding: parked, the hangar's)
	_on = true
	var b: Dictionary = s.beat
	var rl: bool = id in RANGE_BEATS
	if b.has("start") or rl:
		# (the range's drills, the NOE loop's too: framed on the firing line, whatever the beat's start)
		var o: Vector3 = s.pt("range" if rl else b["start"])
		var h: Vector3 = s.pt("range_n" if rl else b.get("start_heading", "range_n"))
		var yaw := atan2(-(h - o).x, -(h - o).z)
		var bs := Basis(Vector3.UP, yaw)
		_fr = [o, bs * Vector3(0, 0, -1), bs * Vector3(1, 0, 0), yaw]
	for cs in st:
		var w: Wingman = s.flight[cs]
		var d: Dictionary = st[cs]
		if not _fr.is_empty():
			d["home"] = _home_at(cs, _fr[0], _fr[1], _fr[2], rl)
			d["home_yaw"] = float(_fr[3])
			if cs == "S1":
				var to: Vector3 = (_fr[0] as Vector3) - (d["home"] as Vector3)
				d["home_yaw"] = atan2(-to.x, -to.z)  # (the instructor faces her flight)
		if _first and w.pos.distance_to(d["home"]) > 300.0:
			_snap(w, d)  # (--beat=: skipped straight here)
		d["steps"] = _plan(id, cs, d)
		d["si"] = 0
		d["t"] = 0.0
		d["new"] = true
		d["delay"] = _stagger(id, cs)
		d["dashes"] = 0
		d["miss"] = 0
		d["tgt"] = {}
		d["face"] = INF
		d["glance"] = INF
	_first = false
	if _log:
		var line := "MIMIC %.1f beat %s:" % [m.mission_t, id]
		for cs in st:
			line += "  %s[%s]" % [cs, ", ".join((st[cs]["steps"] as Array).map(func(x): return _desc(x)))]
		print(line)


## Straight onto its place for this drill (a --beat= skip).
func _snap(w: Wingman, d: Dictionary) -> void:
	var h: Vector3 = d["home"]
	w.pos = Vector3(h.x, Terrain.height(h.x, h.z), h.z)
	w.vel = Vector3.ZERO
	w.yaw = float(d["home_yaw"])
	w.position = w.pos
	w.reset_physics_interpolation()
	d["mode"] = "legs"


## Where that pilot stands for a drill framed on o (forward f, right r): the apron's line abreast,
## or the range's wide line; Tachibana ahead and to the left (the apron) or behind the line.
func _home_at(cs: String, o: Vector3, f: Vector3, r: Vector3, range_line: bool) -> Vector3:
	var i := int(LANE[cs])
	var at: Vector3
	if range_line:
		if cs == "S1":
			at = o - f * 70.0 - r * 45.0
		else:
			at = o + r * (signf(i) * (50.0 + 50.0 * absf(i)))
	elif cs == "S1":
		at = o + f * 25.0 - r * 125.0
	else:
		at = o + r * (i * APRON_GAP)
	at.y = Terrain.height(at.x, at.z)
	return at


## Where that pilot will stand for the drill framed at place `o` toward `h` (the walk's and the
## skim's destinations: the next drill's spots).
func _home_for(cs: String, o_name, h_name, range_line: bool) -> Vector3:
	var o: Vector3 = s.pt(o_name)
	var h: Vector3 = s.pt(h_name)
	var bs := Basis(Vector3.UP, atan2(-(h - o).x, -(h - o).z))
	return _home_at(cs, o, bs * Vector3(0, 0, -1), bs * Vector3(1, 0, 0), range_line)


## How long after the instruction that pilot gets going (their character).
func _stagger(id: String, cs: String) -> float:
	var base := {"S1": 1.6, "S2": 0.6, "S3": 0.25, "S5": 1.1, "S6": 2.6, "S7": 1.8, "S8": 0.45}
	var k: float = float(base.get(cs, 1.0)) + randf_range(-0.15, 0.25)
	match id:
		"land":
			if cs == "S7":
				k = 0.2  # (Fujimura's already dropping)
		"reload":
			if cs == "S7":
				k = 0.4
		"pintles":
			if cs == "S6":
				k = 0.9  # (Iwasaki's shot is the one everyone hears)
	return k


# --- the drills, pilot by pilot ---

func _st(what: String, extra := {}) -> Dictionary:
	var d := {"do": what}
	d.merge(extra)
	return d


func _pre(what: String, extra := {}) -> Dictionary:
	var d := _st(what, extra)
	d["pre"] = true
	return d


func _plan(id: String, cs: String, d: Dictionary) -> Array:
	var out: Array = []
	var home: Vector3 = d["home"]
	var f: Vector3 = _fr[1] if not _fr.is_empty() else Vector3.FORWARD
	var air: bool = String(d["mode"]) in ["air", "noe"]
	# Down out of the air first where the drill is on the legs (a drill moved on without it).
	if air and not (id in ["jumpmode", "climb", "land", "noe", "noe_back", "rangeland"]):
		out.append(_pre("land", {"rate": 8.0}))
	if not (id in ["walk", "run", "assist", "noe", "noe_back", "rangeland", "climb", "land"]) and (not air or id in ["jumpmode"]) and _flat(home, s.flight[cs].pos) > 5.0:
		out.append(_pre("home"))
	match id:
		"look":
			match cs:
				"S2": out.append_array([_st("turn", {"deg": 60.0, "rate": 1.2}), _st("look", {"p": 14.0, "t": 1.2}), _st("turn", {"deg": -120.0, "rate": 1.2}), _st("look", {"p": -10.0, "t": 1.0}), _st("turn", {"deg": 60.0, "rate": 1.2})])
				"S3": out.append_array([_st("turn", {"deg": 360.0, "rate": 3.2}), _st("look", {"p": 22.0, "t": 1.0})])
				"S5": out.append_array([_st("turn", {"deg": -45.0, "rate": 1.0}), _st("turn", {"deg": 90.0, "rate": 1.0}), _st("turn", {"deg": -45.0, "rate": 1.0})])
				"S6": out.append_array([_st("turn", {"deg": 20.0, "rate": 0.5}), _st("wait", {"t": 1.2}), _st("turn", {"deg": -40.0, "rate": 0.5}), _st("look", {"p": 8.0, "t": 1.5})])
				"S7": out.append_array([_st("look", {"p": -22.0, "t": 1.5}), _st("turn", {"deg": -70.0, "rate": 0.9}), _st("wait", {"t": 0.8}), _st("turn", {"deg": 140.0, "rate": 0.9}), _st("turn", {"deg": -70.0, "rate": 0.9})])
				"S8": out.append_array([_st("turn", {"deg": 90.0, "rate": 2.6}), _st("turn", {"deg": -180.0, "rate": 2.6}), _st("turn", {"deg": 90.0, "rate": 2.6})])
		"walk":
			var to := _home_for(cs, "w_mark", "range_n", false)
			match cs:
				"S7":
					out.append_array([_st("go", {"to": home - f * 12.0, "speed": 5.0, "gait": "back", "ev": "S7.back"}), _st("wait", {"t": 1.6}), _st("go", {"to": to, "speed": 22.0})])
				"S6":
					out.append(_st("go", {"to": to, "speed": 16.0}))
				"S3", "S8":
					out.append(_st("go", {"to": to, "speed": 33.0}))
				_:
					out.append(_st("go", {"to": to, "speed": 26.0}))
		"slow":
			match cs:
				"S7":
					out.append_array([_st("go", {"to": home + f * 12.0, "speed": 26.0}), _st("go", {"to": home + f * 30.0, "speed": 13.0, "gait": "slow"})])
				"S6":
					out.append(_st("go", {"to": home + f * 20.0, "speed": 9.0, "gait": "slow"}))
				"S3":
					out.append(_st("go", {"to": home + f * 36.0, "speed": 13.0, "gait": "slow"}))
				_:
					out.append(_st("go", {"to": home + f * 28.0, "speed": 13.0, "gait": "slow"}))
		"run":
			var to := _home_for(cs, "r_mark", "range_n", false)
			var r: Vector3 = _fr[2]
			match cs:
				"S8":
					out.append_array([_st("go", {"to": to + r * 95.0 + f * 40.0, "speed": 72.0, "gait": "skim", "ev": "S8.skim", "arrive": 12.0}), _st("go", {"to": to, "speed": 40.0, "gait": "skim"})])
				"S7":
					var mid: Vector3 = (d["home"] as Vector3).lerp(to, 0.4)
					out.append_array([_st("go", {"to": mid, "speed": 40.0, "gait": "skim"}), _st("wait", {"t": 1.2}), _st("go", {"to": to, "speed": 38.0, "gait": "skim"})])
				"S6":
					out.append(_st("go", {"to": to, "speed": 32.0, "gait": "skim"}))
				"S3":
					out.append(_st("go", {"to": to, "speed": 62.0, "gait": "skim"}))
				_:
					out.append(_st("go", {"to": to, "speed": 50.0, "gait": "skim"}))
		"card":
			if cs != "S1":
				out.append(_st("look", {"p": -18.0, "t": 6.0 if cs == "S6" else randf_range(2.0, 3.0)}))
		"hop":
			match cs:
				"S3": out.append_array([_st("hop", {"vy": 17.0}), _st("wait", {"t": 0.5}), _st("hop", {"vy": 17.0})])
				"S6": out.append(_st("hop", {"vy": 10.0}))
				"S7": out.append_array([_st("hop", {"vy": 9.0}), _st("turn", {"deg": 18.0, "rate": 3.0}), _st("turn", {"deg": -18.0, "rate": 1.0})])
				"S8": out.append(_st("hop", {"vy": 18.0}))
				"S2", "S5": out.append(_st("hop", {"vy": 15.0}))
		"jumpmode":
			var alts := {"S2": 8.0, "S3": 14.0, "S5": 8.0, "S6": 6.0, "S7": 9.0, "S8": 10.0}
			if alts.has(cs):
				out.append(_st("light", {"alt": alts[cs], "smoke": cs == "S3"}))
		"climb":
			if cs != "S1":
				if not air:
					out.append(_st("light", {"alt": 6.0}))
				match cs:
					"S3": out.append(_st("alt", {"alt": 60.0, "rate": 14.0}))
					"S8": out.append(_st("alt", {"alt": 48.0, "rate": 12.0}))
					"S2": out.append(_st("alt", {"alt": 50.0, "rate": 10.0}))
					"S5": out.append(_st("alt", {"alt": 50.0, "rate": 9.0}))
					"S6": out.append_array([_st("alt", {"alt": 25.0, "rate": 5.0}), _st("wait", {"t": 2.5}), _st("alt", {"alt": 40.0, "rate": 6.0}), _st("wait", {"t": 1.0}), _st("alt", {"alt": 50.0, "rate": 6.0})])
					"S7": out.append(_st("alt", {"alt": 30.0, "rate": 7.0, "struggle": 9.0}))
		"land":
			if air:
				match cs:
					"S7": out.append(_st("land", {"rate": 24.0, "hard": true}))
					"S6": out.append(_st("land", {"rate": 4.0}))
					"S3": out.append(_st("land", {"rate": 11.0}))
					"S8": out.append(_st("land", {"rate": 9.0}))
					_: out.append(_st("land", {"rate": 7.0}))
		"assist":
			var to := _home_for(cs, "range", "range_n", true)
			var sp := {"S1": 38.0, "S2": 38.0, "S3": 45.0, "S5": 38.0, "S6": 26.0, "S7": 32.0, "S8": 42.0}
			out.append(_st("fly", {"to": to, "alt": 5.0, "speed": sp[cs], "ev": "%s.assist" % cs, "struggle": 5.0 if cs == "S7" else 0.0}))
			out.append(_st("land", {"rate": 5.0}))
		"dodge":
			match cs:
				"S2": out.append_array([_st("dash", {"dir": -1.0}), _st("wait", {"t": 0.8}), _st("home")])
				"S3": out.append_array([_st("dash", {"dir": -1.0}), _st("wait", {"t": 0.4}), _st("dash", {"dir": 1.0}), _st("wait", {"t": 0.6}), _st("home")])
				"S5": out.append_array([_st("dash", {"dir": 1.0}), _st("wait", {"t": 0.8}), _st("home")])
				"S6": out.append_array([_st("wait", {"t": 1.0}), _st("dash", {"dir": 1.0, "v": 26.0}), _st("wait", {"t": 1.2}), _st("home")])
				"S7": out.append_array([_st("dash", {"dir": 1.0}), _st("turn", {"deg": 25.0, "rate": 3.0}), _st("turn", {"deg": -25.0, "rate": 1.0}), _st("home")])
				"S8": out.append_array([_st("dash", {"dir": 1.0, "v": 44.0}), _st("wait", {"t": 1.2}), _st("home")])
		"pivot":
			match cs:
				"S7": out.append_array([_st("pivot", {"deg": 360.0}), _st("wait", {"t": 1.0}), _st("face_home")])
				"S6": out.append_array([_st("turn", {"deg": 90.0, "rate": 0.8}), _st("wait", {"t": 1.0}), _st("turn", {"deg": 90.0, "rate": 0.8}), _st("wait", {"t": 2.0}), _st("face_home", {"rate": 0.8})])
				"S1": pass
				_: out.append_array([_st("pivot", {"deg": 180.0 if cs != "S5" else -180.0}), _st("wait", {"t": randf_range(0.8, 1.6)}), _st("pivot", {"deg": 180.0 if cs != "S5" else -180.0})])
		"noe", "noe_back":
			out.append(_pre("noe"))
		"rangeland":
			out.append(_pre("noe_home"))
		"safety":
			if cs != "S1":
				out.append(_st("arms", {"v": 1.0}))
		"fire":
			if cs != "S1":
				out.append_array([_pre("arms", {"v": 0.7}), _st("fire", {"grp": "rifle", "max": 70.0})])
		"reload":
			if cs != "S1":
				out.append(_st("reload", {"fumble": cs == "S7"}))
		"alt":
			if cs != "S1":
				out.append(_st("look", {"p": 3.0, "t": 6.0}))  # (the flight watches Kirishima's 120 mm go in)
		"kit":
			# THE KIT (the Developer 2026-10-20): the positions named in passing; as she gives the cadets their own fit
			# (two Type 87s, one 57 on the left pylon) the flight swings its one pylon gun up to look at it, and down.
			# ("shield": a STORM VANGUARD's Type-92 raised, ShieldAI.show_t, for a flight that flies one.)
			if cs != "S1":
				if s.flight[cs].shield != null:
					out.append_array([_st("wait", {"t": 12.0}), _st("shield", {"t": 6.0})])
				elif s.flight[cs].pgun.any(func(g): return g != ""):
					out.append_array([_st("wait", {"t": 25.0 + randf_range(0.0, 1.5)}), _st("pintles", {"out": true}), _st("wait", {"t": 5.0}), _st("pintles", {"out": false})])
		"pintles":
			if cs != "S1":
				out.append_array([_st("pintles", {"out": true}), _st("wait", {"t": 1.2}), _st("fire", {"grp": "cannon", "max": 45.0})])
		"zoom":
			if cs != "S1":
				out.append(_pre("pintles", {"out": false}))
				if cs in ["S5", "S3"]:
					out.append(_st("fire", {"grp": "far", "max": 40.0}))
				else:
					out.append(_st("look", {"p": 3.0, "t": 5.0}))
		"stand_down":
			var far: Array = (d["boards"] as Dictionary).get("far", [])
			if not far.is_empty() and far[0]["alive"] and cs == "S5":
				out.append(_pre("fire", {"grp": "far", "max": 15.0}))  # (Kurosawa finishes her shot)
			out.append_array([_pre("pintles", {"out": false}), _pre("arms", {"v": 0.0}), _pre("face_s1")])
	return out


## The boards a drill puts up for the rookies (their own, in front of their own spots).
func _add_boards(id: String) -> void:
	if not (id in ["fire", "pintles", "zoom"]) or _fr.is_empty():
		return
	if pr.wood == null:
		pr._ensure_wood()
	var f: Vector3 = _fr[1]
	var r: Vector3 = _fr[2]
	for cs in st:
		if cs == "S1":
			continue
		var d: Dictionary = st[cs]
		var h: Vector3 = d["home"]
		var face: Vector3 = h
		var list: Array = []
		match id:
			"fire":
				list.append(pr.wood.add("warrior", h + f * 130.0 - r * 9.0, face))
				list.append(pr.wood.add("tank", h + f * 130.0 + r * 9.0, face))
				d["boards"]["rifle"] = list
			"pintles":
				list.append(pr.wood.add("tank", h + f * 170.0, face))
				d["boards"]["cannon"] = list
			"zoom":
				if cs in ["S5", "S3"]:
					list.append(pr.wood.add("warrior", h + f * 600.0, face))
					d["boards"]["far"] = list
		for t in list:
			t["owner"] = cs
			t["moving"] = false
	if _log:
		LogBatch.out("MIMIC %.1f %s: the rookies' own boards up (in front of their own spots)" % [m.mission_t, id])


# --- every tick, every pilot ---

func drive(w: Wingman, dt: float) -> void:
	var b: Dictionary = st.get(String(w.callsign), {})
	if b.is_empty():
		return
	_script(w, b, dt)
	if not b["busy"]:
		_idle(w, b, dt)
	_move(w, b, dt)
	_pose(w, b, dt)


func _script(w: Wingman, b: Dictionary, dt: float) -> void:
	var steps: Array = b["steps"]
	b["busy"] = false
	if int(b["si"]) >= steps.size():
		return
	var stp: Dictionary = steps[int(b["si"])]
	if not bool(stp.get("pre", false)) and (_heard < 0.0 or _bt - _heard < float(b["delay"])):
		return
	b["busy"] = true
	if b["new"]:
		b["new"] = false
		b["t"] = 0.0
		_start(w, b, stp)
	b["t"] = float(b["t"]) + dt
	if _run(w, b, stp, dt):
		if stp["do"] in ["hop", "pivot", "land"]:
			emit("%s.%s.done" % [b["cs"], stp["do"]])
		b["si"] = int(b["si"]) + 1
		b["new"] = true
		b["goal"] = Vector3.INF if not (stp["do"] in ["noe", "fly"]) else b["goal"]


func _start(w: Wingman, b: Dictionary, stp: Dictionary) -> void:
	var cs := String(b["cs"])
	var what := String(stp["do"])
	if _log and not (what in ["wait"]):
		LogBatch.out("MIMIC %.1f %s t%.1f %s %s (agl %.0f, %s)" % [m.mission_t, _beat, _bt, cs, _desc(stp), w.agl, b["mode"]])
	emit(String(stp.get("ev", "%s.%s" % [cs, what])))
	b["face"] = INF
	match what:
		"go":
			b["goal"] = stp["to"]
			b["top"] = float(stp["speed"])
			b["gait"] = String(stp.get("gait", ""))
			b["arrive"] = float(stp.get("arrive", 3.0))
			b["acc"] = 60.0 if b["gait"] == "skim" else 30.0
		"home":
			b["goal"] = b["home"]
			b["top"] = 20.0
			b["gait"] = ""
			b["arrive"] = 3.0
			b["acc"] = 30.0
		"turn":
			# (counted round, not to a heading: a full turn is a full turn)
			b["turn"] = float(stp.get("rate", 1.6))
			b["turn_left"] = absf(deg_to_rad(float(stp["deg"])))
			b["turn_dir"] = signf(float(stp["deg"]))
		"face_home":
			b["face"] = float(b["home_yaw"])
			b["turn"] = float(stp.get("rate", 1.6))
		"face_s1":
			if cs != "S1" and s.flight.has("S1"):
				var to: Vector3 = (s.flight["S1"] as Wingman).pos - w.pos
				b["face"] = atan2(-to.x, -to.z)
			else:
				var to2: Vector3 = p.pos - w.pos
				b["face"] = atan2(-to2.x, -to2.z)
			b["turn"] = 1.2
		"look":
			b["aim_t"] = Vector2(deg_to_rad(float(stp.get("p", 0.0))), deg_to_rad(float(stp.get("y", 0.0))))
		"hop":
			b["crouch"] = 1.0
		"light":
			if b["mode"] == "legs":
				b["crouch"] = 1.0
			else:
				b["mode"] = "air"  # (already up: just to its height)
				b["alt"] = float(stp["alt"])
				b["climb"] = 7.0
		"alt":
			b["mode"] = "air"
			b["alt"] = float(stp["alt"])
			b["climb"] = float(stp["rate"])
			b["struggle"] = float(stp.get("struggle", 0.0))
		"land":
			if b["mode"] == "noe":
				b["mode"] = "air"
			b["drop"] = float(stp["rate"])
		"fly":
			b["mode"] = "air"
			b["alt"] = float(stp["alt"])
			b["climb"] = 6.0
			b["struggle"] = float(stp.get("struggle", 0.0))
		"dash":
			var r := Basis(Vector3.UP, w.yaw) * Vector3(1, 0, 0)
			w.vel = r * float(stp["dir"]) * float(stp.get("v", 36.0)) + Vector3(0, 6.0, 0)
			b["mode"] = "leap"
			b["dashing"] = true
			b["dashes"] = int(b["dashes"]) + 1
			emit("%s.dash%d" % [cs, b["dashes"]])
		"pivot":
			var deg := float(stp["deg"])
			b["piv"] = {"from": w.yaw, "rad": deg_to_rad(deg), "T": PilotMech.PIVOT_T * absf(deg) / 180.0}
		"arms":
			b["arms_t"] = float(stp["v"])
		"pintles":
			w.model.pintles_out = bool(stp["out"])
		"shield":
			if w.shield != null:
				w.shield.show_t = float(stp["t"])  # (raised for the flight to see: ShieldAI.show_t)
		"reload":
			w.model.start_reload(0, 2.8)
		"fire":
			b["arms_t"] = 1.0
			b["cool"] = randf_range(0.1, 0.5)
			b["burst"] = 1 if stp["grp"] == "cannon" else randi_range(3, 7)  # (the first burst as soon as it's on)


## One tick of the step; true: it's done.
func _run(w: Wingman, b: Dictionary, stp: Dictionary, dt: float) -> bool:
	var t := float(b["t"])
	match String(stp["do"]):
		"wait":
			return t >= float(stp["t"])
		"go", "home":
			var g: Vector3 = b["goal"]
			if b["gait"] == "back" and g != Vector3.INF:
				var tv := g - w.pos
				b["face"] = atan2(tv.x, tv.z)  # (facing away from where it's going: backwards)
			return g == Vector3.INF or (_flat(w.pos, g) < float(b["arrive"]) + 0.5 and Vector2(w.vel.x, w.vel.z).length() < 4.0) or t > 40.0
		"turn":
			if float(b.get("turn_left", 0.0)) <= 0.0 or t > 12.0:
				b["turn_left"] = 0.0
				return true
			return false
		"face_home", "face_s1":
			if absf(angle_difference(w.yaw, float(b["face"]))) < 0.05 or t > 6.0:
				b["home_yaw"] = float(b["face"]) if stp["do"] == "face_s1" else b["home_yaw"]
				return true
			return false
		"look":
			if t >= float(stp["t"]):
				b["aim_t"] = Vector2.ZERO
				return true
			return false
		"hop":
			if b["mode"] == "legs" and t >= 0.25 and not b.get("hopped", false):
				b["hopped"] = true
				w.vel.y = float(stp["vy"])
				b["mode"] = "leap"
				emit("%s.hop.up" % b["cs"])
			if b.get("hopped", false) and b["mode"] == "legs":
				b["hopped"] = false
				return true
			return t > 5.0
		"light":
			# A hop, and the units at the top of it: up to its height on the units.
			if b["mode"] == "legs" and t >= 0.25 and not b.get("hopped", false):
				b["hopped"] = true
				w.vel.y = 13.0
				b["mode"] = "leap"
			if b["mode"] == "leap" and w.vel.y < 6.0:
				b["hopped"] = false
				b["mode"] = "air"
				b["alt"] = float(stp["alt"])
				b["climb"] = 7.0
				emit("%s.lit" % b["cs"])
				if bool(stp.get("smoke", false)):
					b["smoke"] = 6.0
			return b["mode"] == "air" and w.agl > float(stp["alt"]) - 1.5 or t > 8.0
		"alt":
			return absf(w.agl - float(b["alt"])) < 1.5 or t > 20.0
		"land":
			if b["mode"] == "legs":
				b["drop"] = 0.0
				return true
			return t > 30.0
		"fly":
			var g: Vector3 = stp["to"]
			if w.agl > float(stp["alt"]) - 2.0 or t > 3.0:
				b["goal"] = g
				b["top"] = float(stp["speed"])
				b["acc"] = 18.0
				b["arrive"] = 5.0
			if Vector2(w.vel.x, w.vel.z).length() > 15.0 and w.agl > 2.0 and not b.get("flying", false):
				b["flying"] = true
				emit("%s.assist.moving" % b["cs"])
			if _flat(w.pos, g) < 7.0 and Vector2(w.vel.x, w.vel.z).length() < 6.0:
				b["flying"] = false
				b["goal"] = Vector3.INF
				return true
			return t > 60.0
		"dash":
			if b["mode"] == "legs" and t > 0.3:
				b["dashing"] = false
				return true
			return t > 4.0
		"pivot":
			var pv: Dictionary = b["piv"]
			if t >= float(pv["T"]):
				w.yaw = float(pv["from"]) + float(pv["rad"])
				b["piv"] = {}
				return true
			return false
		"arms", "event":
			return true
		"pintles":
			return t > 1.0
		"reload":
			if bool(stp.get("fumble", false)) and t > 1.4 and not b.get("refumbled", false):
				b["refumbled"] = true
				w.model.start_reload(0, 3.2)  # (the magazine on the apron: start again)
			if t > 0.5 and not b.get("r2", false):
				b["r2"] = true
				w.model.start_reload(1, 2.8)
			if t > 4.5:
				b["r2"] = false
				b["refumbled"] = false
				return true
			return false
		"fire":
			return _fire_step(w, b, stp, dt)
		"noe":
			_noe_step(w, b, dt)
			return false
		"noe_home":
			return _noe_home(w, b)
	return true


# --- the range ---

func _fire_step(w: Wingman, b: Dictionary, stp: Dictionary, dt: float) -> bool:
	var grp := String(stp["grp"])
	var list: Array = (b["boards"] as Dictionary).get(grp, [])
	var tg: Dictionary = b["tgt"]
	if tg.is_empty() or not tg["alive"]:
		tg = {}
		for x in list:
			if x["alive"]:
				tg = x
				break
		b["tgt"] = tg
	if tg.is_empty():
		b["arms_t"] = 0.4
		return float(b["t"]) > 1.0  # (all theirs down: guns lowered, waiting)
	var heavy := grp == "cannon"
	# (the pylons' drill on a GUN SWEEPER / STORM VANGUARD: its 87-P machine guns, fired in bursts like the hands')
	var mgp := heavy and not (String(w.pgun[0]) in ["ac57", "cannon"] or String(w.pgun[1]) in ["ac57", "cannon"])
	var tp := WoodTargets.aim_point(tg)
	var to := tp - w.pos
	b["face"] = atan2(-to.x, -to.z)
	b["turn"] = 1.4
	var eye := w.pos + Vector3(0, 15.0, 0)
	b["aim_t"] = Vector2(clampf(atan2(tp.y - eye.y, Vector2(to.x, to.z).length()), deg_to_rad(-30), deg_to_rad(25)), 0.0)
	if float(b["t"]) < 0.6 or absf(angle_difference(w.yaw, float(b["face"]))) > 0.12:
		return false
	if heavy and w.model.pintle_deploy.x < 0.9:
		return false  # (still swinging the cannons up)
	b["cool"] = float(b["cool"]) - dt
	if float(b["cool"]) > 0.0:
		return float(b["t"]) > float(stp["max"])
	if int(b["burst"]) <= 0:
		b["burst"] = 1 if heavy and not mgp else randi_range(3, 7) + (4 if b["cs"] == "S3" else 0)  # (Ogata: long bursts)
		b["cool"] = randf_range(1.6, 2.6) if heavy and not mgp else randf_range(0.6, 1.3)
		return float(b["t"]) > float(stp["max"])
	b["burst"] = int(b["burst"]) - 1
	b["cool"] = 1.0 / (2.4 if heavy and not mgp else 9.0)
	_shoot(w, b, tg, heavy, grp)
	return float(b["t"]) > float(stp["max"])


## One round at that pilot's own board: a harmless tracer and the report; a hit (its roll) strikes
## the board when the round would get there.
func _shoot(w: Wingman, b: Dictionary, tg: Dictionary, heavy: bool, grp: String) -> void:
	var cs := String(b["cs"])
	var i := int(b["gun"])
	b["gun"] = 1 - i
	# (only a side with that gun: not the Type-92's hand, not the sword's pylon; a 57 mm before an 87-P)
	var ok_i := func(k: int) -> bool:
		if heavy:
			var hv: bool = String(w.pgun[0]) in ["ac57", "cannon"] or String(w.pgun[1]) in ["ac57", "cannon"]
			return String(w.pgun[k]) in (["ac57", "cannon"] if hv else ["t87"])
		return k != int(w.shield_arm)
	if not ok_i.call(i):
		i = 1 - i
	var from := w.pos + Basis(Vector3.UP, w.yaw) * Vector3(-5.5 if i == 0 else 5.5, 11.0, -6.0)
	if w.model != null and w.model.is_inside_tree():
		from = (w.model.pintle_muzzle(i) if heavy else w.model.rifle_muzzle(i)) + Game.origin
		if heavy:
			w.model.fire_pintle(i)
		else:
			w.model.fire_rifle(i)
	var tp := WoodTargets.aim_point(tg)
	var pk := float(HIT.get(cs, 0.5))
	if grp == "far":
		pk = 0.35 if cs == "S5" else 0.0  # (Kurosawa gets it; Ogata never does)
	var hit := randf() < pk
	var aim := tp
	if not hit:
		var r := Basis(Vector3.UP, w.yaw) * Vector3(1, 0, 0)
		aim += r * randf_range(4.0, 9.0) * (1.0 if randf() < 0.5 else -1.0) + Vector3(0, randf_range(-2.0, 5.0), 0)
	var spd := Weapons.launch((aim - from).normalized(), Vector3.ZERO).length() if m.weapons != null else 900.0
	var tof := from.distance_to(aim) / maxf(spd, 1.0)
	aim.y += 0.5 * 9.8 * tof * tof  # (held over for the drop)
	var dir := (aim - from).normalized()
	if m.weapons != null:
		m.weapons.ai_fire(from, dir, CANNON_GUN if heavy else RIFLE_GUN, w.slot, [], Vector3.ZERO)
	if not seen("%s.fire" % cs):
		emit("%s.fire" % cs)
	if heavy and not seen("%s.cannon" % cs):
		emit("%s.cannon" % cs)
	if hit:
		_hits.append([m.mission_t + tof, tg, cs, 20.0 if heavy else 1.5, dir, grp])
	else:
		b["miss"] = int(b["miss"]) + 1
		if int(b["miss"]) == 3:
			emit("%s.miss" % cs)


# --- the NOE loop ---

## The loop (range, TURN POINT, range) and the player's progress round it.
func _route() -> Array:
	return [s.pt("range"), s.pt("noe_mark"), s.pt("range")]


func _route_at(d: float) -> Vector3:
	var r := _route()
	var l1 := _flat(r[0], r[1])
	if d <= l1:
		return (r[0] as Vector3).lerp(r[1], clampf(d / maxf(l1, 1.0), 0.0, 1.0))
	var l2 := _flat(r[1], r[2])
	return (r[1] as Vector3).lerp(r[2], clampf((d - l1) / maxf(l2, 1.0), 0.0, 1.0))


func _player_prog() -> float:
	var r := _route()
	var l1 := _flat(r[0], r[1])
	var a: Vector3 = r[0]
	var bb: Vector3 = r[1]
	var q := 0.0
	if _beat == "noe":
		var ab := Vector3(bb.x - a.x, 0, bb.z - a.z)
		q = clampf(Vector3(p.pos.x - a.x, 0, p.pos.z - a.z).dot(ab.normalized()), 0.0, l1)
	else:
		var c: Vector3 = r[2]
		var bc := Vector3(c.x - bb.x, 0, c.z - bb.z)
		q = l1 + clampf(Vector3(p.pos.x - bb.x, 0, p.pos.z - bb.z).dot(bc.normalized()), 0.0, bc.length())
	_prog = maxf(_prog, q)
	return _prog


func _noe_step(w: Wingman, b: Dictionary, _dt: float) -> void:
	var cs := String(b["cs"])
	if not b["launched"]:
		# (nobody goes before the player does: till then they wait about)
		if not _events.has("player.noe") or m.mission_t - float(_events["player.noe"]) < float(NOE_GO.get(cs, 2.0)) or not p.noe and m.mission_t - float(_events["player.noe"]) > 30.0:
			b["busy"] = false
			return
		b["launched"] = true
		b["mode"] = "noe"
		b["alt"] = float(NOE_ALT.get(cs, 16.0))
		b["struggle"] = 14.0 if cs == "S6" else 0.0  # (Iwasaki: low, wallowing, fighting it)
		if _log:
			LogBatch.out("MIMIC %.1f %s t%.1f %s lifts off into NOE (%.1f s after the player)" % [m.mission_t, _beat, _bt, cs, m.mission_t - float(_events["player.noe"])])
	if b["mode"] != "noe":
		return
	if w.agl > 5.0 and not b["noe_said"]:
		b["noe_said"] = true
		emit("%s.noe.up" % cs)
	var lead: Wingman = s.flight["S1"]
	if cs == "S1":
		var lim := float(_flat(_route()[0], _route()[1])) if _beat == "noe" else INF
		b["goal"] = _route_at(minf(_player_prog() + NOE_LEAD, lim))
		b["top"] = 115.0
		b["acc"] = 30.0
		b["arrive"] = 4.0
	else:
		# (framed on the leg of the loop, not her heading: no swinging through her as she turns about;
		# on the way back the spots are mirrored, so each keeps its own side of her)
		var rt := _route()
		var back := _beat != "noe"
		var lv: Vector3 = ((rt[2] as Vector3) - (rt[1] as Vector3)) if back else ((rt[1] as Vector3) - (rt[0] as Vector3))
		var hy: float = atan2(-lv.x, -lv.z)
		var tt: float = m.mission_t + int(LANE[cs]) * 3.1
		var spot: Vector3 = (NOE_SPOT[cs] as Vector3) + Vector3(sin(tt * 0.37) * 12.0, 0, cos(tt * 0.29) * 15.0)
		if back:
			spot.x = -spot.x
		b["goal"] = lead.pos + Basis(Vector3.UP, hy) * spot
		b["top"] = 135.0
		b["acc"] = 32.0 if cs != "S6" else 22.0
		b["arrive"] = 2.0
	b["face"] = INF


## Back on the range: in low and slow to its spot, then down onto the legs.
func _noe_home(w: Wingman, b: Dictionary) -> bool:
	var home: Vector3 = b["home"]
	var d := _flat(w.pos, home)
	if b["mode"] == "legs":
		if d > 4.0:
			b["goal"] = home
			b["top"] = 20.0
			b["acc"] = 30.0
			b["arrive"] = 3.0
			return false
		b["goal"] = Vector3.INF
		b["face"] = float(b["home_yaw"])
		return true
	if b["mode"] == "noe" and d < 40.0:
		b["mode"] = "air"
		b["alt"] = 6.0
		b["climb"] = 8.0
	b["goal"] = home
	b["top"] = clampf(d * 0.45, 8.0, 100.0)
	b["acc"] = 30.0
	b["arrive"] = 2.0
	if b["mode"] == "air" and d < 6.0 and Vector2(w.vel.x, w.vel.z).length() < 6.0:
		b["drop"] = 6.0
	return false


# --- idle ---

## Waiting about: the feet shift, the head turns, a glance at Tachibana or the player, a stretch.
func _idle(w: Wingman, b: Dictionary, dt: float) -> void:
	b["idle_t"] = float(b["idle_t"]) - dt
	if String(b["idle_do"]) != "":
		b["idle_left"] = float(b["idle_left"]) - dt
		if float(b["idle_left"]) <= 0.0:
			b["idle_do"] = ""
			b["aim_t"] = Vector2.ZERO
			b["shuffle"] = Vector3.ZERO
			b["face"] = float(b["home_yaw"]) if b["mode"] == "legs" else INF
			b["turn"] = 0.9
	if float(b["idle_t"]) > 0.0 or String(b["idle_do"]) != "":
		if b["mode"] == "legs" and String(b["idle_do"]) == "" and b["goal"] == Vector3.INF:
			b["face"] = float(b["home_yaw"])
			b["turn"] = 0.7
		return
	b["idle_t"] = randf_range(3.0, 8.0) * (0.7 if b["cs"] in ["S3", "S8"] else 1.0)
	var r := randf()
	var cs := String(b["cs"])
	if r < 0.3 and b["mode"] == "legs" and cs != "S1":
		b["idle_do"] = "shuffle"
		b["idle_left"] = randf_range(0.6, 1.2)
		var a := randf() * TAU
		b["shuffle"] = Vector3(cos(a), 0, sin(a)) * randf_range(1.5, 3.0)
	elif r < 0.55:
		b["idle_do"] = "glance"
		b["idle_left"] = randf_range(2.0, 4.0)
		var at: Vector3 = p.pos if (cs == "S1" or randf() < 0.4 or not s.flight.has("S1")) else (s.flight["S1"] as Wingman).pos
		var to := at - w.pos
		var want := atan2(-to.x, -to.z)
		if b["mode"] == "legs":
			b["face"] = lerp_angle(float(b["home_yaw"]), want, 0.6)  # (a half turn of the hull, the head the rest)
			b["turn"] = 0.9
		b["aim_t"] = Vector2(0.0, clampf(angle_difference(lerp_angle(float(b["home_yaw"]), want, 0.6), want), -0.6, 0.6))
	elif r < 0.75 and cs != "S1":
		b["idle_do"] = "stretch"
		b["idle_left"] = randf_range(1.2, 2.0)
		b["aim_t"] = Vector2(deg_to_rad(24.0), deg_to_rad(randf_range(-15.0, 15.0)))
	else:
		b["idle_do"] = "look"
		b["idle_left"] = randf_range(1.5, 3.0)
		b["aim_t"] = Vector2(deg_to_rad(randf_range(-8.0, 10.0)), deg_to_rad(randf_range(-30.0, 30.0)))


# --- the body ---

func _move(w: Wingman, b: Dictionary, dt: float) -> void:
	var ground := Terrain.height(w.pos.x, w.pos.z)
	var mode := String(b["mode"])
	var hv := Vector3(w.vel.x, 0, w.vel.z)
	var want := Vector3.ZERO
	var g: Vector3 = b["goal"]
	if g != Vector3.INF and mode != "leap":
		var to := Vector3(g.x - w.pos.x, 0, g.z - w.pos.z)
		var d := to.length()
		if d > float(b["arrive"]):
			var gain := 1.5 if mode == "legs" else 0.8
			want = to / d * minf(float(b["top"]), d * gain + 2.0)
	want += b["shuffle"] as Vector3
	want += _separate(w, mode == "noe")
	if mode == "leap":
		# (a leg jump or a dash: ballistic, the sideways kick dying away)
		w.vel.x = move_toward(w.vel.x, 0.0, (40.0 if b.get("dashing", false) else 4.0) * dt)
		w.vel.z = move_toward(w.vel.z, 0.0, (40.0 if b.get("dashing", false) else 4.0) * dt)
		w.vel.y -= LEG_G * dt
		w.pos += w.vel * dt
		if w.pos.y <= ground and w.vel.y < 0.0:
			w.pos.y = ground
			w.vel.y = 0.0
			b["mode"] = "legs"
			b["crouch"] = 0.8
	else:
		var acc := float(b["acc"]) * (0.6 if float(b["struggle"]) > 0.0 else 1.0)
		var dv := (want - hv).limit_length(acc * dt)
		w.vel.x += dv.x
		w.vel.z += dv.z
		w.pos.x += w.vel.x * dt
		w.pos.z += w.vel.z * dt
		ground = Terrain.height(w.pos.x, w.pos.z)
		match mode:
			"legs":
				w.pos.y = ground
				w.vel.y = 0.0
			"air":
				var vy: float
				if float(b["drop"]) > 0.0:
					vy = -float(b["drop"])
				else:
					b["t_air"] = float(b["t_air"]) + dt
					var bob := sin(float(b["t_air"]) * 1.3 + int(LANE.get(b["cs"], 0))) * 0.4
					vy = clampf((ground + float(b["alt"]) + bob - w.pos.y) * 1.5, -float(b["climb"]), float(b["climb"]))
				if float(b["struggle"]) > 0.0:
					vy += sin(m.mission_t * 3.4) * 3.0
				w.vel.y = lerpf(w.vel.y, vy, minf(dt * 4.0, 1.0)) if float(b["drop"]) <= 0.0 else vy
				w.pos.y += w.vel.y * dt
				if w.pos.y <= ground + 0.05 and (float(b["drop"]) > 0.0 or float(b["alt"]) <= 0.0):
					_touchdown(w, b)
				w.pos.y = maxf(w.pos.y, ground)
			"noe":
				var ahead := ground
				for k in [0.5, 1.0]:
					var q: Vector3 = w.pos + hv * k
					ahead = maxf(ahead, Terrain.height(q.x, q.z))
				var want_y := ahead + float(b["alt"]) + (18.0 if _bump else 0.0)
				if float(b["struggle"]) > 0.0:
					want_y += sin(m.mission_t * 3.4) * 4.0 + sin(m.mission_t * 1.3) * 2.0 - 3.0  # (bobbing, scraping the treetops)
				var vy2 := clampf((want_y - w.pos.y) * 2.0, -25.0, 40.0 if _bump else 25.0)
				w.vel.y = lerpf(w.vel.y, vy2, minf(dt * 4.0, 1.0))
				w.pos.y = maxf(w.pos.y + w.vel.y * dt, ground + 1.0)
	if mode != "noe":
		w._solids()  # (round the hangars and the base's props, never through)
	w.agl = w.pos.y - Terrain.height(w.pos.x, w.pos.z)
	w.noe = String(b["mode"]) == "noe"
	# Heading: a pivot burn; a turn it's been told; else where it's going (a walk backwards: away from it).
	var pv: Dictionary = b["piv"]
	if not pv.is_empty():
		var k := clampf(float(b["t"]) / float(pv["T"]), 0.0, 1.0)
		w.yaw = float(pv["from"]) + float(pv["rad"]) * (1.0 - cos(PI * k)) * 0.5
	elif float(b.get("turn_left", 0.0)) > 0.0:
		var stp := minf(float(b["turn"]) * dt, float(b["turn_left"]))
		w.yaw += float(b["turn_dir"]) * stp
		b["turn_left"] = float(b["turn_left"]) - stp
	elif float(b["face"]) != INF:
		var diff := angle_difference(w.yaw, float(b["face"]))
		var step := float(b["turn"]) * dt
		w.yaw += clampf(diff, -step, step)
	elif hv.length() > 4.0 and not b.get("dashing", false):
		w.yaw = lerp_angle(w.yaw, atan2(-hv.x, -hv.z), minf(dt * 3.0, 1.0))
	if b["smoke"] > 0.0:
		b["smoke"] = float(b["smoke"]) - dt
		if float(b["smoke"]) < 5.0 and fmod(float(b["smoke"]), 0.14) < dt and Game.bombing:
			Game.bombing._add_fx(Game.bombing._smoke_mat, w.pos + Basis(Vector3.UP, w.yaw) * Vector3(-2.4, 9.5, 2.5), 0.9, 1.0, 2.6, 0.5)  # (Ogata's left unit, smoking)
	if float(b["struggle"]) > 0.0:
		b["struggle"] = float(b["struggle"]) - dt


func _touchdown(w: Wingman, b: Dictionary) -> void:
	var hard := float(b["drop"]) > 15.0
	b["mode"] = "legs"
	b["drop"] = 0.0
	b["alt"] = 0.0
	b["crouch"] = 1.0 if hard else 0.5
	w.vel = Vector3(w.vel.x * 0.2, 0.0, w.vel.z * 0.2)
	if hard:
		Tutorial.cue(s, [0.0, "thud", String(b["cs"])])  # (the slam, the dust)
		emit("%s.thud" % b["cs"])
		if _log:
			LogBatch.out("MIMIC %.1f %s t%.1f %s lands hard (thud)" % [m.mission_t, _beat, _bt, b["cs"]])


## Out of the way of the player and each other.
func _separate(w: Wingman, noe: bool) -> Vector3:
	var r := SEP_R * (1.7 if noe else 1.0)
	var push := Vector3.ZERO
	var others: Array = [p]
	for cs in st:
		if s.flight[cs] != w:
			others.append(s.flight[cs])
	_bump = false
	for o in others:
		var dv := Vector3(w.pos.x - o.pos.x, 0, w.pos.z - o.pos.z)
		if o == p and noe:
			# (the player at NOE speed: out of the way of where they'll be in the next second and a
			# half, sideways off their line and up over it)
			var pv := Vector3(p.vel.x, 0, p.vel.z)
			if pv.length() > 5.0:
				var tt := clampf(dv.dot(pv) / pv.length_squared(), 0.0, 2.5)
				dv = Vector3(w.pos.x - (p.pos.x + pv.x * tt), 0, w.pos.z - (p.pos.z + pv.z * tt))
			if dv.length() < 70.0 and absf(w.pos.y - p.pos.y) < 30.0:
				push += (dv / maxf(dv.length(), 0.5)) * (70.0 - dv.length()) * 4.0
				_bump = true
			continue
		var d := dv.length()
		if d < r and absf(w.pos.y - o.pos.y) < 20.0:
			push += (dv / maxf(d, 0.5)) * (r - d) * ((3.0 if o == p else 2.0) * (2.0 if noe else 1.0))
	return push


var _bump := false  # (_separate: the player's coming through: up out of their way too)


func _pose(w: Wingman, b: Dictionary, dt: float) -> void:
	var mo: MechModel = w.model
	var mode := String(b["mode"])
	var hv := Vector3(w.vel.x, 0, w.vel.z)
	var skim: bool = mode == "legs" and String(b["gait"]) == "skim" and b["goal"] != Vector3.INF and hv.length() > 10.0
	mo.stance = move_toward(mo.stance, 1.0 if mode == "noe" else 0.0, dt * 2.5)
	mo.haf = 0.0
	match mode:
		"legs":
			mo.throttle = 0.9 if skim else 0.0
		"leap":
			mo.throttle = 0.45 if b.get("dashing", false) else 0.05
		"air":
			mo.throttle = clampf(0.45 + hv.length() / 200.0 + (0.2 if w.vel.y > 2.0 else 0.0), 0.0, 1.0)
		"noe":
			mo.throttle = clampf(0.3 + hv.length() / 200.0, 0.0, 1.0)
	if not b["piv"].is_empty():
		mo.throttle = maxf(mo.throttle, 0.7)
	var acc := (w.vel - w._prev_vel) / maxf(dt, 0.001) + Vector3(0, 11.0, 0)
	w._prev_vel = w.vel
	var local := Basis(Vector3.UP, w.yaw).inverse() * acc
	mo.thrust_dir = mo.thrust_dir.lerp(local / 30.0 if w.agl > 1.0 or mode == "noe" or skim else Vector3.ZERO, minf(dt * 4.0, 1.0))
	mo.grounded = mode == "legs"
	if mo.grounded and not skim:
		mo.stride += hv.length() * dt / 7.0
	b["crouch"] = move_toward(float(b["crouch"]), 0.0, dt * 2.5)
	mo.crouch = float(b["crouch"])
	b["aim"] = (b["aim"] as Vector2).lerp(b["aim_t"], minf(dt * 3.0, 1.0))
	mo.aim = b["aim"]
	b["arms"] = move_toward(float(b["arms"]), float(b["arms_t"]), dt * 1.5)
	mo.arms_up = float(b["arms"])
	mo.unit_health = [1.0, 1.0]
	w.position = w.pos
	w.rotation = Vector3(0, w.yaw, 0)
	if float(b["struggle"]) > 0.0:
		w.rotation.z = (sin(m.mission_t * 6.3) * 0.22 + sin(m.mission_t * 2.1) * 0.12)  # (wallowing, over-correcting)
		w.rotation.x = sin(m.mission_t * 4.7) * 0.08


# --- events, conditions, the log ---

func emit(name: String) -> void:
	_events[name] = m.mission_t


## That happened since this beat began.
func seen(name: String) -> bool:
	return _events.has(name) and float(_events[name]) >= _beat_at


## That happened at all this run.
func ever(name: String) -> bool:
	return _events.has(name)


## Each of the prologue's lines as it goes out, against what the player is doing (and who's up).
func _line_log() -> void:
	if not _log:
		return
	var cur: Array = s.radio.current
	var id := String(cur[0]) if not cur.is_empty() else ""
	if id == _line:
		return
	_line = id
	if id == "" or not (id.begins_with("p1_") or id.begins_with("tu2_")):
		return
	var up := []
	for cs in st:
		var w: Wingman = s.flight[cs]
		if w.agl > 3.0:
			up.append("%s:%s%.0f" % [cs, "NOE " if w.noe else "", w.agl])
	LogBatch.out("P1LINE %.1f %s t%.1f %s  | player %s agl %.0f %.0f km/h  | flight up: %s" % [m.mission_t, _beat, _bt, id,
		"NOE" if p.noe else ("JUMP" if p.hover or (p.jets_lit and not p.grounded) else ("LEGS" if p.grounded else "AIR")), p.agl, p.speed_kmh(),
		", ".join(up) if not up.is_empty() else "nobody"])


func _desc(stp: Dictionary) -> String:
	var x := String(stp["do"])
	for k in ["deg", "alt", "rate", "speed", "gait", "grp", "dir", "vy", "p"]:
		if stp.has(k):
			x += " %s=%s" % [k, str(stp[k]) if not (stp[k] is float) else "%.0f" % float(stp[k])]
	if stp.get("pre", false):
		x = "pre:" + x
	return x


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
