class_name Prologue
extends Node3D
## The prologue's extras on the story sequencer (scripts/story.gd), kept apart so the story code
## only calls in (through scripts/tutorial.gd: Tutorial.cue / until / keys / autopilot pass on
## what they don't know):
##   * PROLOGUE I: FIRST STEPS (data/missions/prologue_01.json): Hotaru Flight's first session in
##     the real machines with Kirishima. One drill a beat (look, walk, ~, Shift, F1, hop, jump
##     mode, climb, C, X, Alt, the pivot burn, NOE, the safeties, the range, R, T, Z), each with
##     the key banner and the lenient drill (one nudge, then the flight moves on: story.gd _drill).
##     The rest of the flight does each drill alongside the player (scripts/drill_mimic.gd, the
##     story block's "mimic"); lines about something happening wait for it ("when:" cue times: when()).
##   * PROLOGUE II: WINGS (data/missions/tutorial_02.json): the paint exercise at Bravo, two teams
##     of the flight against plywood BETA (scripts/wood_targets.gd) with marker rounds: bright
##     splats (scripts/paint_splats.gd), no damage to anything, a scoreboard.
##   * THE INTRO'S PASSING-OUT EXERCISE (data/missions/intro_exercise.json): the paint block's "bout": the
##     two teams fight EACH OTHER (4 v 4 in Minamida village), no boards: OUT_HITS paint hits put a machine
##     out (it walks off to its team's edge and stands down), the last team with anyone standing wins (or
##     the most standing when the clock runs out). See the bout section below.
## Made on first use (Prologue.of): a node under the world root that ticks the range and the paint
## exercise; nothing exists for a story that never asks.
##
##   until  "look": {"yaw": deg, "pitch": deg}  the hull turned that much all told, the aim moved that much
##          "slow": m        walked m on the legs with ~ (the steady walk) on
##          "ran": s         on the legs, out of the steady walk, skimming on Shift for s
##          "card": s        the controls card (F1) up for s, then put away (or up s + 6: on anyway)
##          "hopped": true   a jump on the legs (Space once)
##          "climbed": m     up on the units (not NOE) at least m over the ground
##          "down": s        on the legs (not jump mode, not NOE) for s
##          "assisted": m    m flown in jump mode with the terrain assist on
##          "dodged": true   an Alt dash / jink / sidestep hop since the beat began
##          "pivoted": n     n pivot burns (Q+D / A+E) since the beat began
##          "armed": true    both weapon groups ARMED (1 / 2)
##          "tagged": [group, n]  n of the range group's targets down
##          "reloaded": true a rifle magazine change (R) since the beat began
##          "pintles": true  the shoulder cannons selected (T)
##          "he": [group, n] the Type 87's 120 mm HE fired (G) this beat, and n of the range group's targets down
##          "zoomed": s      the optical zoom (Z) up for s
##          "paint_over": true  the paint exercise is over (its clock ran out)
##          "arms_armed": true  the hand guns' group ARMED (1): the intro's switch to live rounds
##          "bout_ready": true  the bout's machines are on their start lines (the AI within 50 m of their posts, the
##                           player down near theirs), or 60 s since the setup
##   cues   [t, "range", group, from, toward, dist, gap, [kinds](, "winch")]: plywood targets in a
##            row `dist` m out from `from` towards `toward`, `gap` m apart; static (the range
##            crew just swings them up) unless "winch"
##          [t, "range_clear"]: every range target gone
##          [t, "safe", on]: both weapon groups SAFE (true) / ARMED
##          [t, "ppark", cs, on]: that pilot parked (standing idle) or not
##          [t, "ppost", cs, place(, alt m)]: unparked, off to a post (hovering alt m over it: jump mode)
##          [t, "paint", "setup" | "start" | "wave" | "oops" | "stop" | "result" ...]: the paint
##            exercise (the story block's "paint": see _paint_setup)
##   keys   a beat's "keys" may also carry "safe" / "armed" (the armed drill), "rifles" /
##            "pintles" (the cannon drill), "zoom" / "zoomed" (the zoom drill), "g36" / "g120" (the
##            Type 87's two modes, G: the 36 mm / the 120 mm in use): key_mode
##   when   "he": the player has fired the 120 mm HE this beat (the cue times' "when:he")
##   pilot  the --auto=story test pilot's drill modes (PILOT_MODES), see autopilot()
##   beat   "ground": true | "here"  a drill on the ground: --beat=<id> starts the player standing on the
##            beat's "start" point, not flying in (true: the flight back on its apron spots too)
##          "listen": true  the drill counts (and the test pilot acts) only once its first line,
##            the instruction, has been heard out (Prologue.heard; 25 s at most)

const PILOT_MODES := ["look", "slow", "run", "card", "hop", "climb", "descend", "assist", "dodge", "pivot", "fly", "arm", "shoot", "reload", "he", "pintle", "zoom", "paint"]
const UNTIL_KEYS := ["look", "slow", "ran", "card", "hopped", "climbed", "down", "assisted", "dodged", "pivoted", "armed", "tagged", "reloaded", "he", "pintles", "zoomed", "sim_over", "paint_over", "bout_ready", "arms_armed"]
const CUES := ["range", "range_clear", "safe", "ppark", "ppost", "pfree", "paint", "sfx", "simbout"]
const KEY_MODES := ["safe", "armed", "rifles", "pintles", "zoom", "zoomed", "g36", "g120"]

const TSF_R := 3.4  # the TSF hull as a capsule round its axis, 1.5 .. 16 m up
const TSF_LO := 1.5
const TSF_HI := 16.0
const Splats := preload("res://scripts/paint_splats.gd")

static var live: Prologue = null
static var _skip_fixed := false

var s  # Story
var m  # main.gd
var p: PilotMech
var _beat_id := ""
var _acc := {}  # this beat's drill progress
var wood: WoodTargets = null  # Prologue I's range (live fire)
var _range := {}  # group -> [targets]
var _shots := false  # --beatshots: a screenshot a few seconds into every beat
var _log := true
## Prologue I (the story block's "mimic": true): the rest of the flight doing the drills alongside
## the player (scripts/drill_mimic.gd); its events feed the "when:" cue times (Prologue.when).
var mimic: DrillMimic = null


## The prologue's node for this story (made on first use).
static func of(story) -> Prologue:
	if live == null or not is_instance_valid(live):
		live = Prologue.new()
		live.s = story
		live.m = story.m
		live.p = story.p
		story.m.world_root.add_child(live)
	return live


func _ready() -> void:
	_shots = "--beatshots" in OS.get_cmdline_user_args() and m.shots_dir != ""
	process_physics_priority = 10  # (after main.gd's tick: the story's beat is current)


func _exit_tree() -> void:
	if live == self:
		live = null


## --paintcam=lane | line | <cs> (tests: the paint exercise's screenshots): the main view close on
## the nearest board standing in the player's lane, over the teams' line looking down the lanes,
## or beside that pilot's machine (Fujimura's work on Tachibana's: --paintcam=S1).
var _pcam := ""


func _process(_dt: float) -> void:
	if _pcam == "":
		_pcam = "-"
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--paintcam="):
				_pcam = a.substr(11)
	if _pcam == "-" or field == null or m.sensor_cam == null:
		return
	process_priority = 1001  # (after main.gd and the story's cameras)
	var look := Vector3.ZERO
	var cam_at := Vector3.ZERO
	if _pcam == "lane":
		# (the nearest board that's up or on its way, from beside the line, a little closer in)
		var best := {}
		var bd := INF
		for t in field.targets:
			if float(t["goal"]) > 0.5 and (t["pos"] as Vector3).distance_to(p.pos) < bd:
				bd = (t["pos"] as Vector3).distance_to(p.pos)
				best = t
		if best.is_empty():
			return
		look = WoodTargets.aim_point(best)
		var back := (p.pos - (best["pos"] as Vector3))
		back.y = 0.0
		cam_at = look + back.normalized() * 45.0 + back.normalized().cross(Vector3.UP) * 14.0 + Vector3(0, 8.0, 0)
	elif _pcam == "line":
		look = _local(0.0, 140.0 * _dist_k) + Vector3(0, 4.0, 0)
		cam_at = _local(60.0, -110.0) + Vector3(0, 55.0, 0)
	elif s.flight.has(_pcam):
		var wm: Wingman = s.flight[_pcam]
		look = wm.pos + Vector3(0, 10.0, 0)
		cam_at = wm.pos + Basis(Vector3.UP, wm.yaw) * Vector3(26.0, 0, -14.0) + Vector3(0, 13.0, 0)
	else:
		return
	cam_at.y = maxf(cam_at.y, Terrain.height(cam_at.x, cam_at.z) + 2.0)
	m.sensor_cam.global_position = cam_at - Game.origin
	m.sensor_cam.look_at(look - Game.origin)


# --- the story's calls (through Tutorial) ---

static func cue(story, c: Array) -> bool:
	var what := String(c[1])
	if not (what in CUES):
		return false
	if what == "simbout":
		SimBout.cue(story, c)  # (the new intro's 4 v 4: scripts/sim_bout.gd)
		return true
	var pr := of(story)
	match what:
		"range":
			pr._range_add(String(c[2]), story.pt(c[3]), story.pt(c[4]), float(c[5]), float(c[6]), c[7], c.size() > 8 and String(c[8]) == "winch")
		"range_clear":
			if pr.wood != null:
				pr.wood.clear()
			pr._range.clear()
		"safe":
			story.m.weapons.safe["arms"] = bool(c[2])
			story.m.weapons.safe["pintles"] = bool(c[2])
		"ppark":
			if story.flight.has(String(c[2])):
				var wm: Wingman = story.flight[String(c[2])]
				wm.story_park = bool(c[3])
				if wm.story_park:
					wm.story_post = Vector3.INF
					wm.story_alt = -1.0
		"ppost":
			if story.flight.has(String(c[2])):
				var wm: Wingman = story.flight[String(c[2])]
				wm.story_park = false
				wm.story_post = story.pt(c[3])
				wm.story_face = wm.yaw
				wm.story_alt = float(c[4]) if c.size() > 4 else -1.0
				wm.hold_fire = true
		"pfree":
			# [t, "pfree", cs]: off its post and firing again (the intro's Shigure, unfrozen)
			if story.flight.has(String(c[2])):
				var wm: Wingman = story.flight[String(c[2])]
				wm.story_post = Vector3.INF
				wm.story_park = false
				wm.hold_fire = false
		"paint":
			pr._paint_cue(c)
		"sfx":
			# [t, "sfx", sound, dB]: a sound on the pilot (the base's alert siren)
			if Game.sfx:
				Game.sfx.play(String(c[2]), float(c[3]) if c.size() > 3 else 0.0)
	return true


static func until(story, u: Dictionary, to: String) -> String:
	var mine := false
	for k in u:
		if k in UNTIL_KEYS:
			mine = true
			break
	if not mine:
		return ""
	var pr := of(story)
	if bool(story.beat.get("listen", false)) and not heard(story):
		return ""  # (a drill counts once its instruction has been heard out)
	return to if pr._until(u) else ""


## A "listen" beat's instruction (its first line) has gone out and finished (or never will: 25 s).
static func heard(story) -> bool:
	var first := ""
	for c in story.beat.get("cues", []):
		if String(c[1]) == "say":
			first = String(c[2])
			break
	if first == "" or story.beat_t > 25.0:
		return true
	var r = story.radio
	var t0: float = r.started.get(first, -1.0)
	if t0 < story._beat_radio_t:
		return false
	return r.current.is_empty() or String(r.current[0]) != first


## A "when:<cond>[&<cond>...]" cue time (Story._cue_due): every condition holds now.
##   noe / jump / legs / air   the player in NOE / on the units in the air / on the legs / off the ground
##   near:<place>:<m>          the player within m of that place
##   <cs>.<event>              that pilot of the flight did it since this beat began (scripts/drill_mimic.gd:
##                             "S7.thud", "S3.dash2", "S6.noe"...); ever:<cs>.<event>: at any time this run
static func when(story, cond: String) -> bool:
	var p: PilotMech = story.p
	for c in cond.split("&"):
		var ok := false
		match c:
			"noe":
				ok = p.noe and p.phase == "mech"
			"jump":
				ok = not p.grounded and not p.noe and (p.hover or p.jets_lit)
			"legs":
				ok = p.grounded and not p.noe and not p.hover
			"air":
				ok = not p.grounded
			"he":
				ok = live != null and bool(live._acc.get("he_fired", false))
			_:
				if c.begins_with("near:"):
					var q := c.split(":")
					ok = story._flat(p.pos, story.pt(q[1])) < float(q[2])
				elif c.begins_with("low:"):
					# "low:<cs>": that wingman's holed tank is nearly out, its units coughing (Wingman.SPUTTER_AT), or already out, or gone
					var lw = story.flight.get(c.substr(4))
					ok = lw == null or not lw.alive or bool(lw.flamed_out) or float(lw.propellant) < Wingman.SPUTTER_AT
				elif c.begins_with("dry:"):
					# "dry:<cs>": that wingman's holed tank has run dry, its units out (Wingman.flamed_out; gone: on)
					var dw = story.flight.get(c.substr(4))
					ok = dw == null or not dw.alive or bool(dw.flamed_out)
				elif c.begins_with("contact:"):
					# "contact:<m>": a living BETA (not the Laser-class) within m of the pilot, the lead or a
					# wingman: "we're in them" waits till they are (the Developer 2026-10-19, report #10)
					ok = contact(story, float(c.substr(8)))
				elif (c.begins_with("beta:") or c.begins_with("seen:")) and story.has_method("beta_nearest"):
					# "beta:<place>:<m>": the nearest BETA rolling in on that place (Story.beta_nearest) is within m
					# of it; "seen:<place>:<m>": and in sight of the pilot or the flight (the Developer 2026-10-21,
					# FIREFLIES report #2: "they're right there" / weapons free with the BETA still 600 m off)
					var q := c.split(":")
					if q.size() > 2:
						var bn: Array = story.beta_nearest(story.pt(q[1]))
						ok = float(bn[0]) <= float(q[2]) and (c.begins_with("beta:") or story.beta_seen(bn[1]))
				elif c == "landed":
					# the whole flight down on its posts (Story's "landed" cue time has fired this beat)
					var lt = story.get("_landed_t")
					ok = lt != null and float(lt) >= 0.0
				elif c.begins_with("behind:"):
					# "behind:<group>:<m>": the lead is past that group's columns, m behind their heads
					# (a "we're past them" call waits for it to be true)
					var q := c.split(":")
					ok = story.lead_behind(q[1]) >= float(q[2]) if q.size() > 2 else false
				else:
					var mm: DrillMimic = live.mimic if live != null else null
					if mm != null:
						ok = mm.ever(c.substr(5)) if c.begins_with("ever:") else mm.seen(c)
		if not ok:
			return false
	return true


## Is a living BETA (broken off, hunting: not the Laser-class) within r of the pilot, the lead or a
## living wingman?
static func contact(story, r: float) -> bool:
	var sw = story.swarm
	if sw == null:
		return false
	var at: Array = [story.lead.pos]
	if story.p.alive and story.p.phase == "mech":
		at.append(story.p.pos)
	for cs in story.flight:
		if story.flight[cs].alive:
			at.append(story.flight[cs].pos)
	for q in at:
		var c: Dictionary = sw.nearest_active(q, r)
		if not c.is_empty() and String(c.get("kind", "")) != "laser":
			return true
	return false


## True if a "when:" condition waits only on the flight (no player state): it may give up.
static func when_flight_only(cond: String) -> bool:
	for c in cond.split("&"):
		if not c.contains("."):
			return false
	return true


## The test pilot while it listens: standing (or holding the hover) where it is.
static func listen(story, a: Dictionary) -> Dictionary:
	var p: PilotMech = story.p
	a["noe"] = p.noe
	a["w"] = -0.5 if p.noe and Vector2(p.vel.x, p.vel.z).length() > 40.0 else 0.0
	a["turn"] = 0.0
	a["fire"] = false
	return a


## The banner key for a drill's own state ("" = the usual by-mode one).
static func key_mode(story, k: Dictionary) -> String:
	var mine := false
	for key in KEY_MODES:
		if k.has(key):
			mine = true
			break
	if not mine:
		return ""
	var w: Weapons = story.m.weapons
	if k.has("safe") and (w.safe["arms"] or w.safe["pintles"]):
		return "safe"
	if k.has("armed") and not (w.safe["arms"] or w.safe["pintles"]):
		return "armed"
	if k.has("pintles") and w.use_pintles:
		return "pintles"
	if k.has("rifles") and not w.use_pintles:
		return "rifles"
	if k.has("g120") and w.alt_mode:
		return "g120"
	if k.has("g36") and not w.alt_mode:
		return "g36"
	if k.has("zoomed") and story.m.zoom.level >= 0:
		return "zoomed"
	if k.has("zoom") and story.m.zoom.level < 0:
		return "zoom"
	return ""


# --- every tick ---

func _physics_process(dt: float) -> void:
	if s == null or not is_instance_valid(m):
		return
	var id := String(s.beat.get("id", ""))
	if id != _beat_id:
		_beat_id = id
		if _dry_test != "":
			m.weapons.lesson_drain(s.beat.get("until", {}).has("reloaded"))  # (before the tally: an emptied barrel isn't a shot)
		_acc = {"dash": p.dash_count + p.hop_count, "pivot": p.pivot_count, "yaw": p.yaw, "pitch": p.aim_pitch, "pos": p.pos, "reload": _reloading(), "t": 0.0, "he0": _he_left()}
		if _shots:
			m.shot_times.append(m.mission_t + 3.5)
		if not _skip_fixed and s.beat.has("ground") and s.beat_t < 1.0:
			_ground_start()
	_skip_fixed = true
	_acc["t"] = float(_acc["t"]) + dt
	_track(dt)
	_keep_shooting()
	if mimic != null:
		mimic.tick(dt)
	if wood != null:
		wood.update(dt)
	if paint_on or (not _lanes.is_empty() and not _paint_done):
		_paint_tick(dt)


## --beat=<id> into a drill on the ground: the player standing on the beat's start point (not
## flying in), the flight back on its spots.
func _ground_start() -> void:
	var skipped := false
	for a in OS.get_cmdline_user_args():
		skipped = skipped or a.begins_with("--beat=")
	if not skipped:
		return
	var at: Vector3 = s.pt(s.beat.get("start", "pad"))
	var head: Vector3 = s.pt(s.beat.get("start_heading", "runway_n"))
	p.set_noe(false)
	p.hover = false
	p.vel = Vector3.ZERO
	p.pos = Vector3(at.x, Terrain.height(at.x, at.z), at.z)
	p.prev_pos = p.pos
	p.grounded = true
	p.yaw = atan2(-(head - at).x, -(head - at).z)
	p.yaw_target = p.yaw
	LogBatch.out("PROLOGUE --beat: %s starts on the ground at %s" % [_beat_id, p.pos.round()])
	if not (s.beat["ground"] is bool):
		return  # ("ground": "here": the player only; the flight stays where the story put it)
	var base: Vector3 = s.pt("pad")
	var b := Basis(Vector3.UP, atan2(-(s.pt("runway_n") - base).x, -(s.pt("runway_n") - base).z))
	for f in s.data["flight"]:
		var wm: Wingman = s.flight.get(String(f["cs"]))
		if wm == null:
			continue
		var sp: Array = f.get("park", [0.0, 0.0])
		wm.pos = base + b * Vector3(float(sp[0]), 0, float(sp[1]))
		wm.pos.y = Terrain.height(wm.pos.x, wm.pos.z)
		wm.vel = Vector3.ZERO
		wm.yaw = b.get_euler().y
		wm.story_park = true


var _card_up := 0.0
var _card_was := false
var _zoom_t := 0.0
var _boost_t := 0.0
var _down_t := 0.0
var _last := Vector3.ZERO
var _reload_seen := false


## The drills' running tallies (this beat's: _acc).
func _track(dt: float) -> void:
	var moved := Vector2(p.pos.x - _last.x, p.pos.z - _last.z).length()
	if moved > 50.0:
		moved = 0.0  # (a teleport: a skip, a respawn)
	_last = p.pos
	var on_legs: bool = p.grounded and not p.noe and not p.hover
	_acc["turned"] = float(_acc.get("turned", 0.0)) + absf(wrapf(p.yaw - float(_acc.get("yaw_l", p.yaw)), -PI, PI))
	_acc["yaw_l"] = p.yaw
	_acc["aimed"] = float(_acc.get("aimed", 0.0)) + absf(p.aim_pitch - float(_acc.get("pitch_l", p.aim_pitch)))
	_acc["pitch_l"] = p.aim_pitch
	if on_legs and p.walk_slow:
		_acc["slow_m"] = float(_acc.get("slow_m", 0.0)) + moved
	_boost_t = _boost_t + dt if on_legs and p.boosting and not p.walk_slow else 0.0
	_acc["ran"] = maxf(float(_acc.get("ran", 0.0)), _boost_t)
	if m.hud.show_controls:
		_card_up += dt
		_acc["card_up"] = maxf(float(_acc.get("card_up", 0.0)), _card_up)
	else:
		if _card_was and _card_up > 0.0:
			_acc["card_closed"] = true
		_card_up = 0.0
	_card_was = m.hud.show_controls
	if p._leg_air or (not p.grounded and not p.jets_lit and not p.noe):
		_acc["hopped"] = true
	if p.hover and p.hover_assist and not p.grounded:
		_acc["assist_m"] = float(_acc.get("assist_m", 0.0)) + moved
	_down_t = _down_t + dt if on_legs else 0.0
	_zoom_t = _zoom_t + dt if m.zoom.level >= 0 else 0.0
	_acc["zoom"] = maxf(float(_acc.get("zoom", 0.0)), _zoom_t)
	if _he_left() < int(_acc.get("he0", 0)):
		_acc["he_fired"] = true  # (a 120 mm HE round out of a Type 87 this beat)
	_acc["he0"] = mini(int(_acc.get("he0", 0)), _he_left())
	if _reloading() and not bool(_acc.get("reload", false)):
		_acc["reloaded"] = true
	_acc["reload"] = _reloading()


## THE RANGE NEVER RUNS DRY (Weapons' lesson_*): a beat that waits on shooting, the 120 mm or a magazine change, and the player
## has nothing left to do it with (spent early): filled, there and then. Not a beat with its own clock ("t": the intro's
## live magazines, "that's all you have").
func _keep_shooting() -> void:
	var u: Dictionary = s.beat.get("until", {})
	if u.has("t") or _dry_test == "nofill" or p.phase != "mech" or not p.alive:
		return
	var did := ""
	if (u.has("tagged") or u.has("he")) and m.weapons.lesson_fill():
		did = "the 36 mm"
	if u.has("he") and m.weapons.lesson_fill_alt():
		did = "the 120 mm"
		_acc["he0"] = _he_left()  # (counted from the full load again: the next shot out of it is this beat's)
	if u.has("reloaded") and m.weapons.lesson_reloadable():
		did = "a magazine to change"
	if did != "":
		LogBatch.out("PROLOGUE %.1f %s: the range gives back %s" % [m.mission_t, _beat_id, did])


## Tests: --range-dry: each range beat begins with everything it needs spent (R pressed early: full guns, no spares);
## --range-dry=nofill: and nothing given back (the drill's own way on: story.gd _drill).
var _dry_test := dry_arg()


static func dry_arg() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--range-dry"):
			return a.get_slice("=", 1) if a.contains("=") else "on"
	return ""


## The 120 mm HE rounds left in the hand guns (the Type 87's other barrel, G).
func _he_left() -> int:
	var n := 0
	for g: Dictionary in m.weapons.guns["arms"]:
		var b: Dictionary = m.weapons.alt_barrel(g)
		if not b.is_empty():
			n += Weapons.rounds_total(b)
	return n


func _reloading() -> bool:
	return m.weapons.reload_bits() != 0


func _until(u: Dictionary) -> bool:
	if u.has("look"):
		var lk: Dictionary = u["look"]
		if rad_to_deg(float(_acc.get("turned", 0.0))) >= float(lk.get("yaw", 120.0)) and rad_to_deg(float(_acc.get("aimed", 0.0))) >= float(lk.get("pitch", 10.0)):
			return true
	if u.has("slow") and float(_acc.get("slow_m", 0.0)) >= float(u["slow"]):
		return true
	if u.has("ran") and (float(_acc.get("ran", 0.0)) >= float(u["ran"]) or (p.grounded and not p.noe and not p.hover and p.speed_kmh() > 200.0)):
		return true
	if u.has("card") and ((bool(_acc.get("card_closed", false)) and float(_acc.get("card_up", 0.0)) >= float(u["card"])) or float(_acc.get("card_up", 0.0)) >= float(u["card"]) + 6.0):
		return true
	if u.has("hopped") and bool(_acc.get("hopped", false)) and p.grounded:
		return true
	if u.has("climbed") and not p.noe and not p.grounded and p.agl >= float(u["climbed"]):
		return true
	if u.has("down") and _down_t >= float(u["down"]):
		return true
	if u.has("assisted") and float(_acc.get("assist_m", 0.0)) >= float(u["assisted"]):
		return true
	if u.has("dodged") and p.dash_count + p.hop_count > int(_acc.get("dash", 0)):
		return true
	if u.has("pivoted") and p.pivot_count - int(_acc.get("pivot", 0)) >= int(u["pivoted"]) and p.pivot_t < 0.0:
		return true
	if u.has("armed") and not m.weapons.safe["arms"] and not m.weapons.safe["pintles"]:
		return true
	if u.has("tagged"):
		var tg: Array = u["tagged"]
		var list: Array = _range.get(String(tg[0]), [])
		if not list.is_empty() and list.size() - wood.alive_count(list) >= int(tg[1]):
			return true
	if u.has("he") and bool(_acc.get("he_fired", false)):
		var hg: Array = u["he"]
		var hl: Array = _range.get(String(hg[0]), [])
		if not hl.is_empty() and hl.size() - wood.alive_count(hl) >= int(hg[1]):
			return true
	if u.has("reloaded") and bool(_acc.get("reloaded", false)):
		return true
	if u.has("pintles") and m.weapons.use_pintles:
		return true
	if u.has("zoomed") and float(_acc.get("zoom", 0.0)) >= float(u["zoomed"]):
		return true
	if u.has("arms_armed") and not m.weapons.safe["arms"]:  # (the hand guns' group ARMED: 1)
		return true
	if u.has("bout_ready") and _bout_ready():
		return true
	if u.has("paint_over") and _paint_over:
		return true
	if u.has("sim_over") and SimBout.live != null and SimBout.live.over:
		return true
	return false


# --- Prologue I's range: live fire on plywood BETA ---

func _range_add(group: String, from: Vector3, toward: Vector3, dist: float, gap: float, kinds: Array, winch: bool) -> void:
	_ensure_wood()
	var f := Vector3(toward.x - from.x, 0, toward.z - from.z).normalized()
	var r := Vector3(-f.z, 0, f.x)
	var list: Array = _range.get(group, [])
	for i in kinds.size():
		var at := from + f * (dist + (i % 2) * 14.0) + r * (float(i) - (kinds.size() - 1) * 0.5) * gap
		var t := wood.add(String(kinds[i]), at, from)
		t["moving"] = winch
		list.append(t)
	_range[group] = list
	if _log:
		LogBatch.out("PROLOGUE %.1f range %s: %d targets %.0f m out (%s)" % [m.mission_t, group, kinds.size(), dist, "winched" if winch else "static"])


## The range's boards (made on first use).
func _ensure_wood() -> void:
	if wood != null:
		return
	wood = WoodTargets.new()
	wood.pilot = p
	wood.size_k = float(s.data.get("range_size", 1.0))  # (the story block's: the boards that much bigger)
	m.world_root.add_child(wood)
	wood.killed.connect(func(t: Dictionary) -> void:
		if t.has("owner"):
			return  # (a rookie's own board: scripts/drill_mimic.gd; not the player's tally)
		m.kills += 1  # (the debrief's tally: plywood, but the player's own)
		m.hud.kills = m.kills
		Game.add_stat(p.slot, "kills", 1))


## The nearest standing target of a range group (or of any, group ""): {} if none.
func range_target(group: String) -> Dictionary:
	if wood == null:
		return {}
	var best := {}
	var bd := INF
	for g in _range:
		if group != "" and g != group:
			continue
		for t in _range[g]:
			if t["alive"] and float(t["rise"]) >= 1.0:
				var d := (t["pos"] as Vector3).distance_to(p.pos)
				if d < bd:
					bd = d
					best = t
	return best


# --- Prologue II's paint exercise ---
#
# The Developer's rules: two teams; a target pops up, the first team to tag it gets the point, the
# target drops and resets (it pops up again later). One minute on the clock. Every board is out on
# the range from the start, lying flat on its pop-up rig (the frames always in sight); the crew raise
# them at random, several at a time, a few running on rails: tracking and target priority.
#
# The story block's "paint": {"at": place, "heading": place (the field lies out ahead of the teams'
#   line), "duration": s, "size": k (the boards k times their kind's size: WoodTargets.size_k),
#   "field": {"n": boards, "x": [from, to] (m across), "z": [near, far] (m out), "rails": n (that
#   many run on rails), "kinds": [kind...] (picked in turn), "up": n (at most that many up at once),
#   "every": [s, s] (a board raised that often), "hold": s (up that long untagged: it drops),
#   "rest": s (down at least that long before it can rise again)},
#   "teams": {key: {"name", "colour": "#rrggbb", "members": [cs | "ME"], "x": m (its line's
#   middle)}}, "spacing": m, "referee": [cs, x, z], "me": point name (the player's post, added to the
#   story's points), "skill": {cs: {"react": [s, s], "spread": rad}}, "result": {key | "tie":
#   [lines]}, "hit_lines": {cs: line} (the player paints that pilot's machine: once a run),
#   "tag_lines": {cs | "ME": line} ("Mine!"), "steal_lines": {team: line} (a board the other team
#   had paint on), "quick_lines": [lines] (the player tags one: the other side notices),
#   "bark_gap": s (at most one tag bark that often)}

const TAG_HITS := {"warrior": 2, "tank": 3, "grappler": 5}  # paint hits from one team to tag it
const TAG_PTS := {"warrior": 1, "tank": 1, "grappler": 3}

var paint_on := false
var _paint := {}
var _lanes := {}  # team key -> {members, score, tags, hits, col, name, x}  (the teams)
var _members := {}  # cs -> team key ("ME" too)
var field: WoodTargets = null  # the pop-up range both teams shoot at
var _paint_t := 0.0
var _paint_over := false
var _raise_t := 0.0
var _ai := {}  # cs -> {target, cool, i}
var splats: Splats = null
var _board: CanvasLayer = null
var _board_lbl: Array = []
var _hit_said := {}
var _oops := {}
var hits_log := 0
var _bark_t := -100.0
var _steal_said := {}  # team -> its "Too slow!" is out
var _quick_n := 0
var _dist_k := 1.0  # --paint-close: the field at half the distance (close-up screenshots)
var _final := {}
## A paint-exercise story (its story block has "paint": Prologue II): the training flight carries
## marker rounds only, start to finish (Weapons.paint_mode), and the guns stay locked SAFE
## (Weapons.arms_lock / pintle_lock) except the arms for the match itself.
var marker_only := false
var _paint_done := false  # the match is over and stood down ("stop"): nothing left to tick
const TRAINING_LOCK := "TRAINING - NO LIVE ROUNDS"


## Story.setup (the load): a story with a paint exercise builds its whole range now, the cleared
## ground, its dressing and every board flat on its rig, so it's there from the first frame (no pop
## as the flight comes up the valley, no hitch mid-flight), and locks the guns for the training flight.
static func prebuild(story) -> void:
	if bool(story.data.get("mimic", false)):
		var mp := of(story)
		mp.mimic = DrillMimic.new(story, mp)
	var pd: Dictionary = story.data.get("paint", {})
	if pd.is_empty():
		return
	var pr := of(story)
	pr._paint = pd
	pr.marker_only = true
	pr._lock_guns()
	if bool(pd.get("bout", false)):  # (the intro's bout: a village, no range, no boards)
		pr.splats = Splats.new()
		pr.m.world_root.add_child(pr.splats)
		return
	var t0 := Time.get_ticks_usec()
	if "--paint-close" in OS.get_cmdline_user_args():
		pr._dist_k = 0.5
	pr._range_ground()
	if pr.field == null:
		pr._build_field()
	if pr.splats == null:
		# (the splats too, empty, so the first frames' warm-up draws their materials: made at the paint
		# setup, their shaders and pipelines cost a 218 ms frame mid-mission; perf 2026-10-20)
		pr.splats = Splats.new()
		pr.m.world_root.add_child(pr.splats)
	LogBatch.out("PROLOGUE paint range built at load: %d boards, %.1f ms" % [pr.field.targets.size(), (Time.get_ticks_usec() - t0) / 1000.0])


## Both weapon groups SAFE and locked there (T, 1 and 2 refused), the shoulder cannons stowed.
func _lock_guns() -> void:
	var w: Weapons = m.weapons
	w.arms_lock = TRAINING_LOCK
	w.pintle_lock = TRAINING_LOCK
	w.safe["arms"] = true
	w.safe["pintles"] = true
	w.use_pintles = false


## What the rigs "face" (WoodTargets.pilot: anything with a pos): the middle of the teams' line.
class Anchor extends Node:
	var pos := Vector3.ZERO


func _frame() -> Array:
	var at: Vector3 = s.pt(_paint["at"])
	var head: Vector3 = s.pt(_paint["heading"])
	var f := Vector3(head.x - at.x, 0, head.z - at.z).normalized()
	return [at, f, Vector3(-f.z, 0, f.x)]


## A point in the exercise's frame: x metres right of `at`, z metres out ahead (toward `heading`).
func _local(x: float, z: float) -> Vector3:
	var fr := _frame()
	var w: Vector3 = fr[0] + (fr[2] as Vector3) * x + (fr[1] as Vector3) * z
	w.y = Terrain.height(w.x, w.z)
	return w


func _paint_cue(c: Array) -> void:
	var what := String(c[2])
	if what in ["start", "oops"] and _lanes.is_empty() and not _paint_over:
		_paint_setup()  # (--beat= past the setup: the teams and the range now)
	match what:
		"ground":
			_range_ground()
		"setup":
			_paint_setup()
		"start":
			paint_on = true
			_paint_t = float(c[3]) if c.size() > 3 else float(_paint.get("duration", 60.0))
			_paint_over = false
			_raise_t = 0.0
			m.weapons.pintle_lock = "EXERCISE OVERRIDE"
			m.weapons.arms_lock = ""  # (the match: the arms only, marker rounds)
			m.weapons.safe["pintles"] = true
			m.weapons.safe["arms"] = false
			if m.weapons.use_pintles:
				m.weapons.use_pintles = false
			if _log:
				LogBatch.out("PROLOGUE %.1f paint: the match is on, %.0f s" % [m.mission_t, _paint_t])
		"oops":
			_oops = {"by": String(c[3]), "at": String(c[4]), "n": int(c[5]) if c.size() > 5 else 7, "t": 0.0}
		"stop":
			_paint_over = true
			_paint_done = true
			paint_on = false
			# The rest of the flight is training too: SAFE and locked again (never live rounds).
			# The range stays where it is (boards flat on their rigs), it just stops ticking.
			_lock_guns()
			for cs in s.flight:
				var wm: Wingman = s.flight[cs]
				wm.story_post = Vector3.INF
				wm.hold_fire = false
			if _board != null:
				_board.queue_free()
				_board = null
		"result":
			_paint_result()
		"live":
			# The bout's over and it's real: live rounds (the hip racks' magazines), every lock off.
			marker_only = false
			paint_on = false
			_paint_done = true
			# The pilot does it by hand (the cockpit's switches): 1 to ARM the hand guns, R to eject the marker
			# magazine and seat a live one. A training machine carries one live magazine a gun on its hips (2,000 rounds; two of 1,000 before 0.7.6):
			# that's all there is (the Developer 2026-10-25: scarce ammo forces the move-or-stand trade-off).
			m.weapons.arms_lock = ""
			m.weapons.pintle_lock = ""
			m.weapons.safe["arms"] = true
			for g in m.weapons.guns["arms"]:
				if (g as Dictionary).has("mag"):
					g["left"] = 0
					g["spare"] = int(c[3]) if c.size() > 3 else 1
			for cs in s.flight:
				var wm: Wingman = s.flight[cs]
				wm.hold_fire = false
				wm.story_post = Vector3.INF
				if cs != "KU":
					wm.spare_mags = [1, 1]


func _paint_setup() -> void:
	if not _lanes.is_empty():
		return
	_paint = s.data.get("paint", {})
	if _paint.is_empty():
		push_warning("prologue: no paint block")
		return
	if "--paint-close" in OS.get_cmdline_user_args():
		_dist_k = 0.5
	if bool(_paint.get("bout", false)):
		_bout_setup()
		return
	_range_ground()
	if splats == null:
		splats = Splats.new()
		m.world_root.add_child(splats)
	var sp := float(_paint.get("spacing", 30.0))
	var teams: Dictionary = _paint["teams"]
	var fr := _frame()
	var face: float = atan2(-(fr[1] as Vector3).x, -(fr[1] as Vector3).z)
	for k in teams:
		var td: Dictionary = teams[k]
		var mem: Array = td["members"]
		var x := float(td.get("x", 0.0))
		_lanes[k] = {"members": mem, "score": 0, "tags": 0, "hits": 0, "col": Color(String(td.get("colour", "#ff4fa8"))), "name": String(td.get("name", k)), "x": x}
		for i in mem.size():
			var cs := String(mem[i])
			_members[cs] = k
			var post := _local(_post_x(cs, x + (float(i) - (mem.size() - 1) * 0.5) * sp), 0.0)
			if cs == "ME":
				s.points[String(_paint.get("me", "paint_me"))] = post
			elif s.flight.has(cs):
				var wm: Wingman = s.flight[cs]
				wm.story_park = false
				wm.story_post = post
				wm.story_face = face
				wm.story_alt = -1.0
				wm.hold_fire = true
				_ai[cs] = {"target": {}, "cool": 0.0, "i": 0}
	var ref: Array = _paint.get("referee", [])
	if ref.size() == 3 and s.flight.has(String(ref[0])):
		var wm: Wingman = s.flight[String(ref[0])]
		wm.story_park = false
		wm.story_post = _local(float(ref[1]), float(ref[2]))
		wm.story_face = face
		wm.hold_fire = true
	if field == null:
		_build_field()  # (normally built at the load: prebuild)
	_make_board()
	if _log:
		LogBatch.out("PROLOGUE %.1f paint: teams %s, %d pop-up boards on the range" % [m.mission_t, str(_members), field.targets.size()])


var _ground_done := false
const DM := preload("res://scripts/defence_meshes.gd")


## The range itself (the Developer: "a bare field, not farmed crops"): the crops cleared off a
## levelled patch (Terrain.clear_land), an earth berm behind the boards, red range flags on poles
## at the corners and the berm, distance boards down both sides, sandbag lines in front of the
## teams and a ring for the referee. One merged mesh, one draw.
func _range_ground() -> void:
	if _ground_done:
		return
	if _paint.is_empty():
		_paint = s.data.get("paint", {})
	if _paint.is_empty():
		return
	_ground_done = true
	var t0 := Time.get_ticks_usec()
	var gr: Dictionary = _paint.get("ground", {})
	var xr: Array = gr.get("x", [-300.0, 300.0])
	var zr: Array = gr.get("z", [-160.0, 240.0])
	var c0 := _local(float(xr[0]), float(zr[0]))
	var c1 := _local(float(xr[1]), float(zr[1]))
	Terrain.clear_land(c0.x, c0.z, c1.x, c1.z, 50.0)
	var b := DM.MB.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var fr := _frame()
	var yaw: float = atan2(-(fr[1] as Vector3).x, -(fr[1] as Vector3).z)
	var earth := Color(0.47, 0.39, 0.29)
	var bz := float(gr.get("berm", 215.0))
	# The berm: a long bank of piled earth behind the far boards (stops what misses).
	for k in 12:
		var x := lerpf(float(xr[0]) + 30.0, float(xr[1]) - 30.0, (k + 0.5) / 12.0)
		var p := _local(x, bz + rng.randf_range(-3.0, 3.0))
		b.block(p - Vector3(0, 1.5, 0), yaw + rng.randf_range(-0.04, 0.04), Vector3(50.0, rng.randf_range(7.0, 9.5), rng.randf_range(12.0, 16.0)), earth.darkened(rng.randf_range(0.0, 0.12)))
	# Red range flags on tall poles: the corners and along the berm.
	var flags := [[float(xr[0]) + 20.0, -20.0], [float(xr[1]) - 20.0, -20.0], [float(xr[0]) + 20.0, bz - 20.0], [float(xr[1]) - 20.0, bz - 20.0], [0.0, bz + 10.0]]
	for f in flags:
		var p := _local(float(f[0]), float(f[1]))
		b.beam(p, p + Vector3(0, 14.0, 0), 0.3, Color(0.75, 0.75, 0.72))
		b.box(Transform3D(Basis(Vector3.UP, yaw + 1.2), p + Vector3(1.8, 12.6, 0)), Vector3(3.4, 2.2, 0.08), Color(0.85, 0.12, 0.08))
	# Distance boards down both sides: posts and a white board, a black band per 50 m.
	for d in [50.0, 100.0, 150.0, 200.0]:
		for sd in [-1.0, 1.0]:
			var p := _local(sd * (float(xr[1]) - 8.0), d)
			b.beam(p, p + Vector3(0, 5.0, 0), 0.25, Color(0.35, 0.28, 0.2))
			b.box(Transform3D(Basis(Vector3.UP, yaw), p + Vector3(0, 5.6, 0)), Vector3(3.2, 2.0, 0.15), Color(0.9, 0.9, 0.86))
			for n in int(d / 50.0):
				b.box(Transform3D(Basis(Vector3.UP, yaw), p + Vector3(-1.2 + n * 0.8, 5.6, -0.1)), Vector3(0.4, 1.6, 0.05), Color(0.08, 0.08, 0.08))
	# Sandbags in front of each team's line, a ring for the referee.
	var teams: Dictionary = _paint.get("teams", {})
	var line: Array = _paint.get("line", [])
	if not line.is_empty():
		# (one mixed line: one sandbag wall the length of it)
		var half := (line.size() - 1) * 0.5 * float(_paint.get("spacing", 30.0)) + 40.0
		b.bag_wall(_local(-half, 14.0), _local(half, 14.0), 1.4, rng, 0.8)
	for k in ({} if not line.is_empty() else teams):
		var x := float(teams[k].get("x", 0.0))
		b.bag_wall(_local(x - 75.0, 14.0), _local(x + 75.0, 14.0), 1.4, rng, 0.8)
	var ref: Array = _paint.get("referee", [])
	if ref.size() == 3:
		b.bag_ring(_local(float(ref[1]), float(ref[2])), 14.0, 1.3, 0.0, TAU * 0.8, rng, 0.8)
	var mi := MeshInstance3D.new()
	mi.mesh = b.commit()
	mi.material_override = DM.material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = WoodTargets.VIEW_R
	m.world_root.add_child(mi)
	LogBatch.out("PROLOGUE %.1f paint range: the ground cleared and dressed in %.1f ms" % [m.mission_t, (Time.get_ticks_usec() - t0) / 1000.0])


## A shooter's place on the firing line (x m right of `at`): the paint block's "line" (every
## shooter in order, left to right, the teams alternating: the Developer's "1 2 1 2", so neither
## team has its own half of the range), `spacing` apart and centred; else its team's own block.
func _post_x(cs: String, team_x: float) -> float:
	var line: Array = _paint.get("line", [])
	var i := line.find(cs)
	if i < 0:
		return team_x
	return (float(i) - (line.size() - 1) * 0.5) * float(_paint.get("spacing", 30.0))


## For main.gd's warm-up: the paint splats' materials (a story with a paint exercise; [] otherwise).
static func warm_items() -> Array:
	if live == null or not is_instance_valid(live) or live.splats == null:
		return []
	return live.splats.warm_items()


## Every board out on the range, flat on its rig: a staggered spread across the front of both
## teams, near to far, a few on rails running across.
func _build_field() -> void:
	var fd: Dictionary = _paint.get("field", {})
	var anchor := Anchor.new()
	anchor.pos = _local(0.0, 0.0)
	field = WoodTargets.new()
	field.pilot = anchor
	field.size_k = float(_paint.get("size", 1.0))
	field.add_child(anchor)
	m.world_root.add_child(field)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1997
	var n := int(fd.get("n", 14))
	var xr: Array = fd.get("x", [-200.0, 200.0])
	var zr: Array = fd.get("z", [80.0, 170.0])
	var kinds: Array = fd.get("kinds", ["warrior", "tank", "warrior", "warrior", "tank", "grappler"])
	var rails := int(fd.get("rails", 3))
	var fr := _frame()
	for i in n:
		var x := lerpf(float(xr[0]), float(xr[1]), (float(i) + 0.5) / n) + rng.randf_range(-8.0, 8.0)
		var z := lerpf(float(zr[0]), float(zr[1]), 0.5 + 0.5 * sin(i * 2.4)) * _dist_k
		var kind := String(kinds[i % kinds.size()])
		var rail: Array = []
		if i % maxi(n / maxi(rails, 1), 1) == 1 and rails > 0 and kind != "grappler":
			rail = [fr[2], rng.randf_range(18.0, 30.0), rng.randf_range(6.0, 11.0)]
		var at := _local(x, z)
		var t := field.add_popup(kind, at, _local(x, -40.0), rail)
		t["since"] = -100.0  # (mission time it last went down)
		t["th"] = {}


## Raise one more board (not one that's only just gone down), if there's room.
func _raise_one() -> void:
	var fd: Dictionary = _paint.get("field", {})
	if field.up_count() >= int(fd.get("up", 4)):
		return
	var cand: Array = []
	for t in field.targets:
		if float(t["goal"]) < 0.5 and float(t["rise"]) < 0.05 and m.mission_t - float(t["since"]) > float(fd.get("rest", 3.0)):
			cand.append(t)
	if cand.is_empty():
		return
	var t: Dictionary = cand[randi() % cand.size()]
	t["th"] = {}
	t["up_at"] = INF
	t["raised"] = m.mission_t
	field.pop(t, true)


func _drop(t: Dictionary) -> void:
	field.pop(t, false)
	t["since"] = m.mission_t


func _paint_tick(dt: float) -> void:
	if field == null and _bout.is_empty():
		return
	if field == null:
		if paint_on:
			_bout_tick(dt)
		else:
			_update_board()
		return
	field.update(dt)
	for t in field.targets:
		if float(t["goal"]) > 0.5 and float(t["rise"]) >= 1.0 and float(t.get("up_at", INF)) == INF:
			t["up_at"] = m.mission_t  # (fully up: now it can be shot, the AI's reaction clock starts)
		if t.has("drop_at") and m.mission_t >= float(t["drop_at"]):
			t.erase("drop_at")
			_drop(t)
	if not paint_on:
		_update_board()
		return
	if not _bout.is_empty():
		_bout_tick(dt)
		return
	_paint_t -= dt
	if _paint_t <= 0.0:
		paint_on = false
		_paint_over = true
		_lock_guns()  # (time: cease fire, the guns SAFE and locked at once)
		_final = {"winner": winner(), "text": _score_text()}
		for t in field.targets:
			if float(t["goal"]) > 0.5:
				_drop(t)
		LogBatch.out("PROLOGUE %.1f paint: time. %s" % [m.mission_t, _score_text()])
		_update_board()
		return
	var fd: Dictionary = _paint.get("field", {})
	# The crew raise boards at random: a constant flow, several up at once.
	_raise_t -= dt
	if _raise_t <= 0.0:
		var ev: Array = fd.get("every", [0.6, 1.3])
		_raise_t = randf_range(float(ev[0]), float(ev[1]))
		_raise_one()
	# Up too long untagged: the crew drop it (nobody scores).
	for t in field.targets:
		if t["alive"] and float(t["goal"]) > 0.5 and m.mission_t - float(t.get("raised", m.mission_t)) > float(fd.get("hold", 8.0)):
			_drop(t)
	for cs in _ai:
		_ai_fire(cs, dt)
	if not _oops.is_empty():
		_oops_tick(dt)
	_update_board()


## An AI member: picks a board that's up (nearest, a little at random, staying on one until it's
## gone), reacts at its own speed after it's fully up, and fires marker balls at it, aimed high for
## the drop. Its skill: "react" [s, s] after the board is up, "spread" (rad).
func _ai_fire(cs: String, dt: float) -> void:
	var wm: Wingman = s.flight.get(cs)
	if wm == null or not wm.alive or (not _oops.is_empty() and String(_oops.get("by", "")) == cs):
		return
	if wm.story_post == Vector3.INF or wm.pos.distance_to(wm.story_post) > 40.0:
		return
	var st: Dictionary = _ai[cs]
	var sk: Dictionary = (_paint.get("skill", {}) as Dictionary).get(cs, {})
	var tg: Dictionary = st["target"]
	if tg.is_empty() or not tg["alive"]:
		tg = {}
		var bd := INF
		for t in field.targets:
			if t["alive"] and float(t["goal"]) > 0.5:
				var d := (t["pos"] as Vector3).distance_to(wm.pos) * randf_range(0.8, 1.25)
				if d < bd:
					bd = d
					tg = t
		st["target"] = tg
		var rr: Array = sk.get("react", [0.6, 1.4])
		st["react"] = randf_range(float(rr[0]), float(rr[1]))
	if tg.is_empty():
		return
	var tp := WoodTargets.aim_point(tg)
	var to := tp - wm.pos
	wm.story_face = atan2(-to.x, -to.z)
	if m.mission_t - float(tg.get("up_at", INF)) < float(st["react"]):
		return
	st["cool"] = float(st["cool"]) - dt
	if float(st["cool"]) > 0.0:
		return
	st["cool"] = 1.0 / (Weapons.PAINT_RATE * 2.0) * randf_range(0.95, 1.1)
	var i := int(st["i"])
	st["i"] = 1 - i
	_fire_from(wm, i, tp, float(sk.get("spread", 0.012)))


## A marker ball from that machine's rifle at `at`: aimed over it for the drop on the way.
func _fire_from(wm: Wingman, i: int, at: Vector3, spread: float) -> void:
	var from: Vector3 = wm.pos + Basis(Vector3.UP, wm.yaw) * Vector3(-5.5 if i == 0 else 5.5, 11.0, -6.0)
	if wm.model != null and wm.model.is_inside_tree():
		from = wm.model.rifle_muzzle(i) + Game.origin
		wm.model.fire_rifle(i, false)  # (a marker gun: no flame)
	var tof := from.distance_to(at) / Weapons.PAINT_SPEED
	var aim := at + Vector3(0, 0.5 * 9.8 * tof * tof, 0)
	var dir := ((aim - from).normalized() + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * spread).normalized()
	var wp: Weapons = m.weapons
	wp._spawn(from, dir * Weapons.PAINT_SPEED + wm.vel, 1.5, 0.0, 1.0, false, wm.slot)
	if Game.sfx:
		Game.sfx.play("paint_shot", -3.0, 0.08, from.distance_to(p.pos), 1.0, 120.0)


## Fujimura's moment: a burst meant for the range goes into Tachibana's machine.
func _oops_tick(dt: float) -> void:
	var by: Wingman = s.flight.get(String(_oops["by"]))
	var at: Wingman = s.flight.get(String(_oops["at"]))
	if by == null or at == null:
		_oops = {}
		return
	_oops["t"] = float(_oops["t"]) + dt
	var to := at.pos - by.pos
	by.story_face = atan2(-to.x, -to.z)
	if float(_oops["t"]) < 0.9:
		return
	if int(_oops["n"]) <= 0:
		_oops = {}
		return
	if fmod(float(_oops["t"]), 0.2) < dt:
		_oops["n"] = int(_oops["n"]) - 1
		_fire_from(by, int(_oops["n"]) % 2, at.pos + Vector3(randf_range(-2, 2), randf_range(6.0, 12.0), randf_range(-2, 2)), 0.004)


## The team of whoever fired (a wing slot): "" for nobody's.
func _team_of_slot(slot: int) -> String:
	if slot == p.slot:
		return String(_members.get("ME", ""))
	for cs in s.flight:
		if (s.flight[cs] as Wingman).slot == slot:
			return String(_members.get(cs, ""))
	return ""


func tint(by: int) -> Color:
	var k := _team_of_slot(by)
	var c: Color = _lanes[k]["col"] if _lanes.has(k) else Color(1.0, 0.95, 0.3)
	return Color(c.r, c.g, c.b, 0.55)


## Weapons._move_tracers: a paint round's step from a to b (instead of the rest: nothing it hits
## is hurt). True: it burst (on a board, a machine, a wall or the ground).
func step_round(t: Dictionary, a: Vector3, b: Vector3) -> bool:
	if splats == null:
		splats = Splats.new()
		m.world_root.add_child(splats)
	var by := int(t.get("by", 0))
	var col := tint(by)
	col.a = 1.0
	var best := 2.0
	var hit := {}
	if field != null:
		var r: Array = field.trace(a, b)
		if not r.is_empty():
			best = a.distance_to(r[1]) / maxf(a.distance_to(b), 0.001)
			hit = {"kind": "wood", "t": r[0], "at": r[1]}
	# The machines (never the shooter's own).
	var who: Array = [p] + s.flight.values()
	for x in who:
		if not x.alive or int(x.slot) == by:
			continue
		var base: Vector3 = x.pos + Vector3(0, TSF_LO, 0)
		if Vector2(base.x - b.x, base.z - b.z).length() > a.distance_to(b) + 30.0:
			continue
		var cp := Geometry3D.get_closest_points_between_segments(a, b, base, x.pos + Vector3(0, TSF_HI, 0))
		if (cp[0] as Vector3).distance_to(cp[1]) < TSF_R:
			var f: float = a.distance_to(cp[0]) / maxf(a.distance_to(b), 0.001)
			if f < best:
				best = f
				hit = {"kind": "tsf", "x": x, "at": cp[0], "axis": cp[1]}
	var gh := Terrain.height(b.x, b.z)
	if hit.is_empty():
		if b.y < gh:
			splats.ground(Vector3(b.x, gh, b.z), col, randf_range(2.6, 4.2))
			if Game.sfx and randf() < 0.3:
				Game.sfx.play("paint_splat", -14.0, 0.15, b.distance_to(p.pos), 0.9)
			return true
		if b.y < gh + Props.tallest and Game.props:
			var bh: Array = Game.props.trace_building(a, b)
			if not bh.is_empty():
				splats.ground(bh[1], col, 2.0)  # (on the ground at its foot: the wall's paint isn't drawn)
				return true
		return false
	var hp: Vector3 = hit["at"]
	if hit["kind"] == "wood":
		var wt: Dictionary = hit["t"]
		_stick_board(wt, hp, a, col, 1.6)
		_wood_hit(wt, by, hp)
	else:
		var x = hit["x"]
		if x is Wingman:
			var wm: Wingman = x
			var lb := Basis(Vector3.UP, wm.yaw).inverse()
			var lp: Vector3 = lb * (hp - wm.pos)
			var n: Vector3 = lb * Vector3(hp.x - (hit["axis"] as Vector3).x, 0, hp.z - (hit["axis"] as Vector3).z)
			splats.stick(wm, lp, n, col, 3.2, Splats.PER_TSF)
			_tsf_hit(wm, by)
		elif x == p and m.player_model != null:  # (your own machine wears the paint too: the chase view, the shadow)
			var plb := Basis(Vector3.UP, p.yaw).inverse()
			var pn: Vector3 = plb * Vector3(hp.x - (hit["axis"] as Vector3).x, 0, hp.z - (hit["axis"] as Vector3).z)
			splats.stick(m.player_model, plb * (hp - p.pos), pn, col, 3.2, Splats.PER_TSF)
		if not _bout.is_empty():
			_bout_hit("ME" if x == p else String(x.callsign), by)
		splats.ground(Vector3(hp.x, gh, hp.z) + Vector3(randf_range(-3, 3), 0, randf_range(-3, 3)), col, 1.6)
	if Game.sfx:
		Game.sfx.play("paint_splat", -6.0, 0.15, hp.distance_to(p.pos), 1.0, 150.0)  # (the wet smack)
	return true


## A splat on a board's face (or back), in its own frame: it rides the rig up and down.
func _stick_board(wt: Dictionary, hp: Vector3, from: Vector3, col: Color, size: float) -> void:
	var board: MeshInstance3D = wt["board"]
	var xf: Transform3D = (wt["node"] as Node3D).transform * board.transform
	var lp := xf.affine_inverse() * hp
	var front := (xf.basis * Vector3(0, 0, -1)).dot(from - hp) > 0.0
	lp.z = (-WoodTargets.THICK * 0.5 - 0.01) if front else (WoodTargets.THICK * 0.5 + 0.01)
	splats.stick(board, lp, Vector3(0, 0, -1 if front else 1), col, size * (1.5 if wt["kind"] == "grappler" else 1.0))


## A paint hit on a board that's up: the first team to land its TAG_HITS tags it: the point, a
## flash of that team's paint all over it, and down it goes (to rise again later).
func _wood_hit(wt: Dictionary, by: int, hp: Vector3) -> void:
	if not wt["alive"] or not paint_on:
		return
	var team := _team_of_slot(by)
	if team == "":
		return
	hits_log += 1
	wt["shake"] = minf(float(wt["shake"]) + 0.3, 1.0)
	_lanes[team]["hits"] = int(_lanes[team]["hits"]) + 1
	var th: Dictionary = wt["th"]
	th[team] = int(th.get(team, 0)) + 1
	var who := "ME" if by == p.slot else _cs_of(by)
	if int(th[team]) < int(TAG_HITS.get(String(wt["kind"]), 2)):
		return
	wt["alive"] = false
	var pts := int(TAG_PTS.get(String(wt["kind"]), 1))
	_lanes[team]["score"] = int(_lanes[team]["score"]) + pts
	_lanes[team]["tags"] = int(_lanes[team]["tags"]) + 1
	var col: Color = _lanes[team]["col"]
	for k in 3:  # (the flash: the tagging team's colour all over it)
		var q := WoodTargets.aim_point(wt) + Vector3(randf_range(-0.4, 0.4) * float(wt["w"]), randf_range(-0.35, 0.35) * float(wt["h"]), 0)
		_stick_board(wt, q, p.pos, col, 3.0)
	wt["drop_at"] = m.mission_t + 0.35
	if Game.sfx:
		Game.sfx.play("paint_splat", 0.0, 0.1, hp.distance_to(p.pos), 0.8, 200.0)
	var stolen := false
	for k in th:
		stolen = stolen or (k != team and int(th[k]) > 0)
	if who == "ME":
		m.kills += 1
		m.hud.kills = m.kills
	LogBatch.out("PAINT %.1f TAG %s by %s (team %s)%s +%d  [%.1f s after it was up]   %s" % [m.mission_t, wt["kind"], who, team, " STOLEN" if stolen else "", pts,
		m.mission_t - float(wt.get("up_at", m.mission_t)), _score_text()])
	_tag_bark(who, team, stolen)


## Trash talk on a tag (at most one every bark_gap s, only when the air's clear): the player's
## tags get the other side's grudging respect (twice a match), a board the other team had paint
## on is a steal ("Too slow!"), the rest "Mine!".
func _tag_bark(who: String, team: String, stolen: bool) -> void:
	if m.mission_t - _bark_t < float(_paint.get("bark_gap", 5.0)) or not s._queue.is_empty() or not s.radio.queue.is_empty():
		return
	var id := ""
	if who == "ME" and _quick_n < 2 and randf() < 0.6:
		var q: Array = _paint.get("quick_lines", [])
		if _quick_n < q.size():
			id = String(q[_quick_n])
			_quick_n += 1
	if id == "" and stolen and not _steal_said.has(team):  # (once a match each: the same taunt twice in 4 s)
		id = String((_paint.get("steal_lines", {}) as Dictionary).get(team, ""))
		_steal_said[team] = true
	if id == "":
		id = String((_paint.get("tag_lines", {}) as Dictionary).get(who, ""))
	if id == "" or not s.radio.EVENTS.has(id):
		return
	_bark_t = m.mission_t
	s._queue.push_front([m.mission_t, id, false])


func _cs_of(slot: int) -> String:
	for cs in s.flight:
		if (s.flight[cs] as Wingman).slot == slot:
			return String(cs)
	return "?"


## A machine painted: the player's rounds on a flightmate get that pilot's line (once a run).
func _tsf_hit(wm: Wingman, by: int) -> void:
	LogBatch.out("PAINT %.1f TSF %s painted by %s" % [m.mission_t, wm.callsign, "ME" if by == p.slot else _cs_of(by)])
	if by != p.slot or _hit_said.has(wm.callsign):
		return
	_hit_said[wm.callsign] = true
	var id := String((_paint.get("hit_lines", {}) as Dictionary).get(wm.callsign, ""))
	if id != "" and s.radio.EVENTS.has(id):
		s._queue.push_front([m.mission_t + 0.4, id, false])


func _score_text() -> String:
	var out := []
	for k in _lanes:
		out.append("%s %d (%d hits)" % [_lanes[k]["name"], int(_lanes[k]["score"]), int(_lanes[k]["hits"])])
	return ", ".join(out)


func winner() -> String:
	if not _bout.is_empty():
		return _bout_winner()
	var best := ""
	var bs := -1
	var tie := false
	for k in _lanes:
		var sc := int(_lanes[k]["score"])
		if sc > bs:
			bs = sc
			best = k
			tie = false
		elif sc == bs:
			tie = true
	return "tie" if tie else best


func _paint_result() -> void:
	var w := String(_final.get("winner", winner()))
	if not _bout.is_empty():
		StoryFront.mark = w  # (the bout's result, remembered: the intercept's callbacks, say_marked {A, B, tie})
		_bout_card(w)
	var lines: Array = (_paint.get("result", {}) as Dictionary).get(w, [])
	LogBatch.out("PAINT RESULT %s: %s" % [w, _score_text()])
	for id in lines:
		s._queue.append([m.mission_t + 0.3, String(id), false])  # (after the cease-fire call)


func _make_board() -> void:
	if _board != null:
		return
	_board = CanvasLayer.new()
	_board.layer = 6
	m.add_child(_board)
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.04, 0.05, 0.78)
	sb.border_color = Color(0.45, 0.85, 1.0, 0.6)
	sb.set_border_width_all(1)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	panel.add_theme_stylebox_override("panel", sb)
	panel.offset_left = 30  # (under the flight roster: clear of the radio pane and the key banner)
	panel.offset_top = 204
	_board.add_child(panel)
	var box := VBoxContainer.new()
	panel.add_child(box)
	var title := Label.new()
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 14)
	title.add_theme_color_override("font_color", Color(1.0, 0.75, 0.3))
	box.add_child(title)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 28)
	box.add_child(row)
	_board_lbl = [title]
	for k in _lanes:
		var l := Label.new()
		l.add_theme_font_size_override("font_size", 20)
		l.add_theme_color_override("font_color", _lanes[k]["col"])
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0))
		l.add_theme_constant_override("outline_size", 4)
		row.add_child(l)
		_board_lbl.append(l)


func _update_board() -> void:
	if _board == null or _board_lbl.is_empty():
		return
	if not _bout.is_empty():
		var lft := maxi(ceili(_paint_t), 0)
		(_board_lbl[0] as Label).text = ("PAINT BOUT  -  %d:%02d" % [lft / 60, lft % 60]) if paint_on else ("PAINT BOUT  -  CEASE FIRE" if _paint_over else "PAINT BOUT  -  STAND BY")
		var j := 1
		for k in _lanes:
			if j < _board_lbl.size():
				var marks := ""
				for cs in _lanes[k]["members"]:
					marks += " O" if not _bout[cs]["out"] else " x"
				(_board_lbl[j] as Label).text = "%s %s" % [_lanes[k]["name"], marks]
			j += 1
		return
	var left := maxi(ceili(_paint_t), 0)
	(_board_lbl[0] as Label).text = ("PAINT MATCH  -  %d:%02d" % [left / 60, left % 60]) if paint_on else ("PAINT MATCH  -  CEASE FIRE" if _paint_over else "PAINT MATCH  -  1:00  STAND BY")
	var i := 1
	for k in _lanes:
		if i < _board_lbl.size():
			(_board_lbl[i] as Label).text = "%s  %d" % [_lanes[k]["name"], int(_lanes[k]["score"])]
		i += 1


# --- the --auto=story test pilot's drill modes ---

static func autopilot(story, a: Dictionary, mode: String) -> Dictionary:
	var pr := of(story)
	return pr._autopilot(a, mode)


var _ap_t := 0.0
var _ap_beat := ""
var _ap_did := {}


func _autopilot(a: Dictionary, mode: String) -> Dictionary:
	var id := String(s.beat.get("id", ""))
	if id != _ap_beat:
		_ap_beat = id
		_ap_t = 0.0
		_ap_did = {}
	_ap_t += 1.0 / Engine.physics_ticks_per_second
	var wp: Vector3 = s.hud.waypoint
	var steer := wp
	var d: float = s._flat(p.pos, wp)
	var hs := Vector2(p.vel.x, p.vel.z).length()
	a["noe"] = mode == "fly"
	match mode:
		"look":
			steer = p.pos + Basis(Vector3.UP, p.yaw + (0.6 if _ap_t < 2.5 else -0.6)) * Vector3(0, 0, -100)
			p.aim_pitch = sin(_ap_t * 2.0) * deg_to_rad(18.0)
		"slow":
			p.walk_slow = true
			a["w"] = 1.0
		"run":
			p.walk_slow = false
			a["w"] = 1.0 if d > 30.0 else 0.4
			a["boost"] = true
		"card":
			steer = p.pos + p.flat_forward() * 100.0
			m.hud.show_controls = _ap_t > 0.8 and _ap_t < 3.2
		"hop":
			steer = p.pos + p.flat_forward() * 100.0
			a["jump"] = p.grounded and _ap_t > 1.0 and _ap_t < 1.3
		"climb":
			steer = p.pos + p.flat_forward() * 100.0
			if not p.hover and not p.jets_lit:
				a["jump"] = p.grounded or (p._leg_air and p.vel.y < 9.0 and p.vel.y > 0.0)
			else:
				a["jump"] = p.agl < 60.0
		"descend":
			steer = p.pos + p.flat_forward() * 100.0
			a["descend"] = not p.grounded
		"assist":
			if not (p.hover and p.hover_assist):
				p.set_hover(true)  # X
			a["w"] = 1.0 if d > 25.0 and hs < 40.0 else 0.0
		"dodge":
			steer = p.pos + p.flat_forward() * 100.0
			a["d"] = 1.0
			a["dodge"] = fmod(_ap_t, 1.5) < 0.1 and _ap_t > 1.0
		"pivot":
			steer = p.pos + p.flat_forward() * 100.0
			var on := _ap_t > 1.0 and _ap_t < 1.25
			a["roll"] = 1.0 if on else 0.0
			a["d"] = 1.0 if on else 0.0
			a["turn"] = 0.0
			if p.pivot_t >= 0.0:
				return a  # (the burn turns the hull: no steering into it)
		"fly":
			# NOE out to the waypoint (and on to the next), low over what's in the way.
			var want := clampf(d * 0.3, 30.0, 120.0)
			a["w"] = 1.0 if hs < want - 5.0 else (-0.8 if hs > want + 15.0 else 0.0)
			var hv := Vector3(p.vel.x, 0, p.vel.z)
			var top: float = m._obstacle_top(hv, 500.0)
			var need: float = top - p.ground_h + 10.0
			a["jump"] = p.agl < need
			a["descend"] = need <= 0.0 and p.agl > 14.0
		"arm":
			steer = p.pos + p.flat_forward() * 100.0
			for g in ["arms", "pintles"]:
				if m.weapons.safe[g] and _ap_t > 1.5 + (0.6 if g == "pintles" else 0.0):
					m.weapons.toggle_safety(g)  # 1 / 2
		"shoot", "he", "pintle", "zoom", "reload":
			if mode == "he" and not m.weapons.alt_mode and _ap_t > 1.0:
				m.weapons.toggle_alt()  # G: the 120 mm
			if mode != "he" and m.weapons.alt_mode and _ap_t > 0.6:
				m.weapons.toggle_alt()  # G: back to the 36 mm
			if mode == "pintle" and not m.weapons.use_pintles and _ap_t > 1.2:
				m.weapons.toggle()  # T
			if mode != "pintle" and m.weapons.use_pintles:
				m.weapons.toggle()
			if mode == "zoom" and m.zoom.level < 0 and _ap_t > 1.2 and not _ap_did.has("z"):
				_ap_did["z"] = true
				m.zoom.cycle()  # Z
			if mode == "reload":
				if _ap_t > 1.0 and not _ap_did.has("r"):
					_ap_did["r"] = true
					m.weapons.manual_reload()  # R
				a["fire"] = false
			else:
				var grp := String(s.beat.get("range", ""))
				steer = _ap_shoot(a, range_target(grp))
		"paint":
			if s._flat(p.pos, wp) > 30.0:
				a["w"] = 1.0
			else:
				var best := {}
				var bd := INF
				if field != null:
					for t in field.targets:
						if t["alive"] and float(t.get("up_at", INF)) + 0.6 < m.mission_t and (t["pos"] as Vector3).distance_to(p.pos) < bd:
							bd = (t["pos"] as Vector3).distance_to(p.pos)
							best = t
				steer = _ap_shoot(a, best)
				a["fire"] = bool(a.get("fire", false)) and paint_on
	if not a.has("turn"):
		var d2 := steer - p.pos
		a["turn"] = clampf(wrapf(atan2(-d2.x, -d2.z) - p.yaw, -PI, PI), -0.6, 0.6)
	if m.shots_dir != "" and fmod(m.mission_t, 3.0) < 1.0 / 60.0:
		LogBatch.out("PRO %.1f %s: %.0f m to waypoint, %d km/h, agl %.1f, noe %s hover %s grounded %s" % [m.mission_t, mode, d, roundi(p.speed_kmh()), p.agl, p.noe, p.hover, p.grounded])
	if s.hud.results.size() > 0 and m.quit_at <= 0.0:
		m.quit_at = m.mission_t + 6.0
	return a


## Stand and shoot at t (a plywood target): turn on to it, lay the aim, fire when it's on.
func _ap_shoot(a: Dictionary, t: Dictionary) -> Vector3:
	a["noe"] = false
	a["w"] = 0.0
	if t.is_empty():
		a["fire"] = false
		return p.pos + p.flat_forward() * 100.0
	var tp := WoodTargets.aim_point(t)
	if Weapons.paint_mode():
		var tof := tp.distance_to(p.pos + Vector3(0, 12.0, 0)) / Weapons.PAINT_SPEED
		tp.y += 0.5 * 9.8 * tof * tof  # (a marker ball drops: hold over)
	var d := tp - p.pos
	var err := wrapf(atan2(-d.x, -d.z) - p.yaw, -PI, PI)
	var eye := p.pos + Vector3(0, 15.0, 0)
	var dd := tp - eye
	p.aim_pitch = clampf(atan2(dd.y, Vector2(dd.x, dd.z).length()), deg_to_rad(-40), deg_to_rad(30))
	a["fire"] = absf(err) < 0.03 and not m._hold_fire
	return tp



# --- the intro's passing-out exercise: the paint BOUT ---
#
# The paint block's "bout": true (data/missions/intro_exercise.json): two flights in Minamida village with marker rounds,
# fighting each other. "teams": {key: {"name", "colour", "members": [cs | "ME"], "z": m (its start line, m ahead of
# `at` toward `heading`), "x": [m, ...] (each member's start, m right)}}, "out_hits": n (paint hits to put a machine
# out), "radius": m (the bout's ground round `at`: the AI keeps inside it), "skill": {cs: {"spread": rad, "react": s,
# "burst": n}}, "flank": {cs: [x, z]} (a member's first move: Shirasagi round the east side), "out_lines": {cs: line}
# (range control calls it), "hit_lines": {cs: line} (the player paints one, once), "me_hit": [lines] (the player is
# painted: the wing's warnings, in turn), "result": {key | "tie": [lines]}.
# A machine OUT walks to its team's edge (z out past its start line) and stands down; its paint no longer counts and it's
# never a target. The player out: the guns locked ("PAINTED OUT"), the bout goes on round them. Friendly paint never counts.

var _bout := {}  # cs | "ME" -> {team, hits, out, cool, burst, move_t, target, last}
var _bout_set_t := -1.0
var _outs: Array = []  # [victim, shooter] in order (the result card)
const BOUT_HIT_GAP := 1.8  # s: one counted hit per machine at most this often (a burst's balls land as one mark)


func _bout_ready() -> bool:
	if _bout.is_empty():
		return false
	if m.mission_t - _bout_set_t > 60.0:
		return true
	for cs in _bout:
		if cs == "ME":
			var me_at: Vector3 = s.points.get(String(_paint.get("me", "paint_me")), p.pos)
			if not p.grounded or Vector2(p.pos.x - me_at.x, p.pos.z - me_at.z).length() > 120.0:
				return false
		elif s.flight.has(cs):
			var wm: Wingman = s.flight[cs]
			if wm.story_post != Vector3.INF and Vector2(wm.pos.x - wm.story_post.x, wm.pos.z - wm.story_post.z).length() > 50.0:
				return false
	return true


func _bout_setup() -> void:
	var teams: Dictionary = _paint["teams"]
	var fr := _frame()
	for k in teams:
		var td: Dictionary = teams[k]
		var mem: Array = td["members"]
		_lanes[k] = {"members": mem, "score": 0, "tags": 0, "hits": 0, "col": Color(String(td.get("colour", "#ff4fa8"))), "name": String(td.get("name", k)), "x": 0.0}
		var z := float(td.get("z", 0.0))
		var xs: Array = td.get("x", [])
		var face: float = atan2((fr[1] as Vector3).x * signf(z), (fr[1] as Vector3).z * signf(z))  # (facing the other start line)
		for i in mem.size():
			var cs := String(mem[i])
			_members[cs] = k
			_bout[cs] = {"team": k, "hits": 0, "out": false, "cool": randf_range(4.0, 7.0), "burst": 0, "move_t": randf_range(0.0, 2.0), "target": "", "first": true, "last": -10.0}
			var x := float(xs[i]) if i < xs.size() else (float(i) - (mem.size() - 1) * 0.5) * float(_paint.get("spacing", 40.0))
			var post := _local(x, z)
			if cs == "ME":
				s.points[String(_paint.get("me", "paint_me"))] = post
			elif s.flight.has(cs):
				var wm: Wingman = s.flight[cs]
				wm.story_park = false
				wm.story_post = post
				wm.story_face = face
				wm.story_alt = -1.0
				wm.hold_fire = true
	_make_board()
	_bout_set_t = m.mission_t
	LogBatch.out("PROLOGUE %.1f bout: %s" % [m.mission_t, str(_members)])


func _bout_pos(cs: String) -> Vector3:
	if cs == "ME":
		return p.pos
	var wm = s.flight.get(cs)
	return wm.pos if wm != null else Vector3.INF


func _bout_alive(cs: String) -> bool:
	if not _bout.has(cs) or _bout[cs]["out"]:
		return false
	if cs == "ME":
		return p.alive
	var wm = s.flight.get(cs)
	return wm != null and wm.alive


func _bout_tick(dt: float) -> void:
	_paint_t -= dt
	var left := {}
	for k in _lanes:
		left[k] = 0
		for cs in _lanes[k]["members"]:
			if _bout_alive(String(cs)):
				left[k] = int(left[k]) + 1
	var done := _paint_t <= 0.0
	for k in left:
		done = done or int(left[k]) == 0
	if done:
		paint_on = false
		_paint_over = true
		_lock_guns()
		_final = {"winner": _bout_winner(), "text": _bout_text()}
		LogBatch.out("PROLOGUE %.1f bout over: %s" % [m.mission_t, _bout_text()])
		_update_board()
		return
	for cs in _bout:
		if cs != "ME" and _bout_alive(cs):
			_bout_ai(cs, dt)
	_update_board()


## An AI in the bout: every few seconds a new post (toward the nearest enemy, at its preferred range, off to one side,
## inside the ground), facing them; and bursts of marker balls at whoever it can see (led for their motion).
func _bout_ai(cs: String, dt: float) -> void:
	var wm: Wingman = s.flight[cs]
	var st: Dictionary = _bout[cs]
	var sk: Dictionary = (_paint.get("skill", {}) as Dictionary).get(cs, {})
	var me_out: bool = _bout.has("ME") and _bout["ME"]["out"]
	# the nearest enemy still in
	var best := ""
	var bd := INF
	for o in _bout:
		if _bout[o]["team"] != st["team"] and _bout_alive(o):
			var d := _bout_pos(o).distance_to(wm.pos)
			if d < bd:
				bd = d
				best = o
	st["target"] = best
	if best == "":
		return
	var tp := _bout_pos(best)
	st["move_t"] = float(st["move_t"]) - dt
	if float(st["move_t"]) <= 0.0:
		st["move_t"] = randf_range(4.0, 8.0)
		var at: Vector3 = s.pt(_paint["at"])
		var post: Vector3
		var fl: Dictionary = _paint.get("flank", {})
		if st["first"] and fl.has(cs):
			post = _local(float(fl[cs][0]), float(fl[cs][1]))
			st["move_t"] = 14.0
		else:
			var away := wm.pos - tp
			away.y = 0.0
			away = away.normalized() if away.length() > 1.0 else Vector3(1, 0, 0)
			var side := Vector3(-away.z, 0, away.x) * randf_range(-70.0, 70.0)
			post = tp + away * randf_range(110.0, 190.0) + side
			var off := post - at
			off.y = 0.0
			var r := float(_paint.get("radius", 330.0))
			if off.length() > r:
				post = at + off.normalized() * r
		st["first"] = false
		wm.story_post = Vector3(post.x, Terrain.height(post.x, post.z), post.z)
		wm.story_alt = -1.0
	var to := tp - wm.pos
	wm.story_face = atan2(-to.x, -to.z)
	# fire: bursts at the target when it's in reach and in sight
	st["cool"] = float(st["cool"]) - dt
	if float(st["cool"]) > 0.0 or bd > 380.0:
		return
	var eye: Vector3 = wm.pos + Vector3(0, 12.0, 0)
	var aim := tp + Vector3(0, 9.0, 0)
	if not Wingman._sight(eye, aim) or (Game.props != null and not Game.props.trace_building(eye, aim).is_empty()):
		st["cool"] = 0.4  # (a hill or a house in the way: the houses are cover)
		return
	var tv: Vector3 = p.vel if best == "ME" else (s.flight[best] as Wingman).vel
	var tof := bd / Weapons.PAINT_SPEED
	var spread := float(sk.get("spread", 0.03)) * (0.6 if me_out else 1.0)  # (the player out: it settles quicker)
	st["burst"] = int(st["burst"]) + 1
	if int(st["burst"]) >= int(sk.get("burst", 3)):
		st["burst"] = 0
		st["cool"] = randf_range(3.2, 6.0) * float(sk.get("pause", 1.0))
	else:
		st["cool"] = 1.0 / (Weapons.PAINT_RATE * 2.0)
	_fire_from(wm, int(st["burst"]) % 2, aim + tv * tof * randf_range(0.7, 1.0), spread)


## A paint hit on a machine in the bout (who: its cs, "ME" the player; by: the shooter's slot).
func _bout_hit(who: String, by: int) -> void:
	if not paint_on or not _bout.has(who) or _bout[who]["out"]:
		return
	var shooter := "ME" if by == p.slot else _cs_of(by)
	if not _bout.has(shooter) or _bout[shooter]["team"] == _bout[who]["team"]:
		return  # (friendly paint: a laugh, not a point)
	var st: Dictionary = _bout[who]
	if m.mission_t - float(st["last"]) < BOUT_HIT_GAP:
		return  # (the same burst: one mark)
	st["last"] = m.mission_t
	st["hits"] = int(st["hits"]) + 1
	_lanes[_bout[shooter]["team"]]["hits"] = int(_lanes[_bout[shooter]["team"]]["hits"]) + 1
	LogBatch.out("PAINT %.1f BOUT %s painted by %s (%d/%d)" % [m.mission_t, who, shooter, int(st["hits"]), int(_paint.get("out_hits", 4))])
	if who == "ME":
		var warn: Array = _paint.get("me_hit", [])
		var n := int(st["hits"]) - 1
		if n < warn.size() and int(st["hits"]) < int(_paint.get("out_hits", 4)):
			s._queue.push_front([m.mission_t + 0.2, String(warn[n]), false])
		if m.hud and m.hud.has_method("toast"):
			m.hud.toast("PAINTED  %d / %d" % [int(st["hits"]), int(_paint.get("out_hits", 4))])
	if int(st["hits"]) < int(_paint.get("out_hits", 4)):
		return
	st["out"] = true
	_lanes[_bout[shooter]["team"]]["score"] = int(_lanes[_bout[shooter]["team"]]["score"]) + 1
	if shooter == "ME":
		m.kills += 1
		m.hud.kills = m.kills
	var ol := String((_paint.get("out_lines", {}) as Dictionary).get(who, ""))
	if ol != "" and s.radio.EVENTS.has(ol):
		s._queue.push_front([m.mission_t + 0.3, ol, false])
	var td: Dictionary = _paint["teams"][st["team"]]
	var z := float(td.get("z", 0.0))
	if who == "ME":
		m.weapons.arms_lock = "PAINTED OUT"
		m.weapons.safe["arms"] = true
		if m.hud and m.hud.has_method("toast"):
			m.hud.toast("PAINTED OUT - HOLD FIRE")
	else:
		var wm: Wingman = s.flight[who]
		var edge := _local(clampf(_local_x(wm.pos), -250.0, 250.0), z + signf(z) * 140.0)
		wm.story_post = edge
		wm.story_alt = -1.0
	_outs.append([who, shooter])
	LogBatch.out("PAINT %.1f BOUT %s OUT (by %s)   %s" % [m.mission_t, who, shooter, _bout_text()])


func _local_x(w: Vector3) -> float:
	var fr := _frame()
	return (w - (fr[0] as Vector3)).dot(fr[2])


func _bout_text() -> String:
	var out := []
	for k in _lanes:
		var n := 0
		for cs in _lanes[k]["members"]:
			if _bout_alive(String(cs)):
				n += 1
		out.append("%s %d left" % [_lanes[k]["name"], n])
	return ", ".join(out)


func _bout_winner() -> String:
	var best := ""
	var bn := -1
	var tie := false
	for k in _lanes:
		var n := 0
		for cs in _lanes[k]["members"]:
			if _bout_alive(String(cs)):
				n += 1
		if n > bn:
			bn = n
			best = k
			tie = false
		elif n == bn:
			tie = true
	return "tie" if tie else best


## The bout's result card under the board: who won, then who painted whom, in order.
func _bout_card(w: String) -> void:
	if _board == null or _board_lbl.is_empty():
		return
	var box := (_board_lbl[0] as Label).get_parent() as VBoxContainer
	var head := Label.new()
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_theme_font_size_override("font_size", 16)
	head.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))
	head.text = "A DRAW" if w == "tie" else "%s WINS" % String(_lanes[w]["name"])
	box.add_child(head)
	for o in _outs:
		var l := Label.new()
		l.add_theme_font_size_override("font_size", 13)
		l.text = "%s  painted out by  %s" % [_bout_name(String(o[0])), _bout_name(String(o[1]))]
		box.add_child(l)


func _bout_name(cs: String) -> String:
	if cs == "ME":
		return "YOU"
	for f in s.data.get("flight", []):
		if String(f.get("cs", "")) == cs:
			return String(f.get("name", cs))
	return cs
