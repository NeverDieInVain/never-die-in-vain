extends Node
## Test (--dza-test, in the debug scene dza_strike): THE TALL BODY IN THE PATH (Wingman._dza_think; the Developer
## 2026-11-07, LASERJAGD report #4: "dont just have the AI ram them into destroyers", "its up to them, based on pilot
## experience and skill"). The AI wing (01-03) flies the strike's NOE formation behind you at 125 m/s, 14 m over the
## ground, with Destroyer-class standing in each wingman's line (two a pass, a few metres off it, held inert: the
## contact alone), first under a laser ceiling at 14 m (Wingman.dza_test_cap: the strike's floor height, under their
## 17 m backs), then with none. Each PILOT CLASS flies the same passes. Per class and condition: the answers taken
## (HOP over it with room, JINK round it under the cap, OVER the cap as the last resort), the rams (a damaging contact,
## Wingman.take_damage) and the clips (its feet inside a body's volume, measured here), and the seconds spent over the
## cap (the Laser-class's sight, which the real lasers fire on as ever). DZATEST lines; DZATEST SUMMARY at the end.
## --dza=old: the old flight (straight through). --dza-passes=N (default 5). Run with --wing-immortal (the wing
## never dies; the contacts still count). Quits when done.

const SPEED := 125.0  # m/s: KillDoctrine.STRIKE_V
const AGL := 14.0  # m: the lead's height (the laser floor over the herd in the playtest)
const CAP := 14.0  # m: the test's laser ceiling (feet)
const PASS_LEN := 1500.0
const AT := [650.0, 1150.0]  # m along the pass: the Destroyer-class in each wingman's line
const CLASSES := ["ROOKIE", "PILOT", "VETERAN", "ACE"]
const INERT_AT := 0.6  # s: brought, then held inert once the swarm's tick has put it in its grid (the body contact's lookup)

var m  # main.gd
var _p0 := Vector3.ZERO
var _yaw0 := 0.0
var _dir := Vector3.ZERO
var _side := Vector3.ZERO
var _passes := 5
var _conds: Array = [["ceiling", CAP], ["none", NAN]]
var _ci := 0
var _cl := 0
var _pi := 0
var _lane := 0
var _st := "start"
var _t := 0.0
var _start := Vector3.ZERO
var _ds: Array = []  # this pass's Destroyer-class
var _clip := {}  # "slot:id" -> true
var _res := {}  # cond -> class -> {enc, clip, over_s}
var _stats0 := {}


func setup(main_node) -> void:
	m = main_node
	process_physics_priority = -10  # (before main.gd's tick: the held lead is what it steps)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--dza-passes="):
			_passes = maxi(int(a.substr(13)), 1)
	_p0 = m.player.pos
	_yaw0 = m.player.yaw
	_dir = Vector3(-sin(_yaw0), 0.0, -cos(_yaw0))
	_side = Vector3(-_dir.z, 0.0, _dir.x)
	print("DZATEST THE TALL BODY IN THE PATH: %s, %d passes a class and condition, %s" % [", ".join(CLASSES), _passes,
		"OLD (--dza=old)" if Wingman._dza_old else "new"])
	_cond_start()


func _wing() -> Array:
	var out := []
	for s in [1, 2, 3]:
		var w: Wingman = m._wingman(s)
		if w != null:
			out.append(w)
	return out


func _cond_start() -> void:
	Wingman.dza_test_cap = float(_conds[_ci][1])
	_stats0 = Wingman.dza_stats.duplicate(true)
	_st = "start"


func _physics_process(dt: float) -> void:
	if m == null or _st == "done":
		return
	_t += dt
	match _st:
		"start":
			_pass_start()
		"run":
			_run(dt)


func _pass_start() -> void:
	var cls: String = CLASSES[_cl]
	_lane += 1
	_start = _p0 + _side * float(_lane % 9 - 4) * 260.0 - _dir * 200.0
	var p: PilotMech = m.player
	p.pos = Vector3(_start.x, Terrain.height(_start.x, _start.z) + AGL, _start.z)
	p.prev_pos = p.pos
	p.yaw = _yaw0
	p.yaw_target = _yaw0
	p.set_noe(true)
	p.grounded = false
	p.hover = false
	p.vel = _dir * SPEED
	var lb := Basis(Vector3.UP, _yaw0)
	var ids := []
	_ds = []
	_clip = {}
	for w: Wingman in _wing():
		_reset(w, cls)
		var sp: Vector3 = p.pos + lb * w.slot_offset
		w.pos = Vector3(sp.x, Terrain.height(sp.x, sp.z) + AGL, sp.z)
		w.vel = _dir * SPEED
		w.yaw = _yaw0
		w.position = w.pos
		w.reset_physics_interpolation()
		var lat := (w.pos - p.pos).dot(_side)
		for a: float in AT:
			var at: Vector3 = _start + _dir * a + _side * (lat + randf_range(-6.0, 6.0))
			var c: Dictionary = Game.swarm.story_bring("destroyer", at, -_dir, ids)
			if c.is_empty():
				continue
			Game.swarm.story_hold_attack(c, 999.0)  # (held inert after INERT_AT s, once it's in the swarm's grid: solid)
			ids.append(int(c["id"]))
			_ds.append(c)
			_count(cls, "enc", 1.0)
	_t = 0.0
	_st = "run"
	if Wingman._dza_log:
		LogBatch.out("DZATEST pass %s %s #%d from (%.0f, %.0f): %s" % [_conds[_ci][0], cls, _pi + 1, _start.x, _start.z,
			", ".join(_ds.map(func(c): return "%d (%.0f, %.0f)" % [int(c["id"]), Swarm.bpos(c).x, Swarm.bpos(c).z]))])


func _reset(w: Wingman, cls: String) -> void:
	w.pilot_class = cls
	w.set_skill(PilotRanks.skill(cls))
	w.parts = PilotMech.PART_MAX.duplicate()
	w.downed = false
	w.pinned = false
	w.stun_t = 0.0
	w.going_home = false
	w.home_safe = false
	w.panic = ""
	w.jump_lost = false
	w.flamed_out = false
	w.propellant = 100.0
	w.struggle = 0.0
	w.noe = true
	w.doctrine = "strike"
	w.hold_fire = true
	w.cease_fire = true
	w.story_park = false
	w._fight = false
	w._dza_end()
	w._dza_seen.clear()
	Game.swarm.shake_off(w.slot, 99)


func _run(dt: float) -> void:
	var p: PilotMech = m.player
	if _t >= INERT_AT and _t - dt < INERT_AT:
		for c: Dictionary in _ds:
			Game.swarm.debug_inert(c)
		if Wingman._dza_log:
			for w: Wingman in _wing():
				LogBatch.out("DZATEST   %s at (%.0f, %.0f) %.0f m/s, you at (%.0f, %.0f)" % [w.callsign, w.pos.x, w.pos.z, Vector2(w.vel.x, w.vel.z).length(), p.pos.x, p.pos.z])
	# (the lead held on her line at her speed whatever she touches: 01 flies straight ahead of her, in the same lane)
	var lp: Vector3 = _start + _dir * SPEED * _t
	p.pos = Vector3(lp.x, Terrain.height(lp.x, lp.z) + AGL, lp.z)
	p.vel = _dir * SPEED
	p.yaw = _yaw0
	p.yaw_target = _yaw0
	p.downed = false
	p.pinned = false
	p.stun_t = 0.0
	p.parts = PilotMech.PART_MAX.duplicate()
	var cls: String = CLASSES[_cl]
	var dh := 17.0
	var dr := 12.0
	for w: Wingman in _wing():
		var g := Terrain.height(w.pos.x, w.pos.z)
		if w._dza_mode == "over" and not is_nan(Wingman.dza_test_cap) and w.pos.y - g > Wingman.dza_test_cap + 0.5:
			_count(cls, "over_s", dt)
		for c: Dictionary in _ds:
			var cp: Vector3 = Swarm.bpos(c)
			if Vector2(w.pos.x - cp.x, w.pos.z - cp.z).length() < dr + 3.0 and w.pos.y < cp.y + dh:
				var key := "%d:%d" % [w.slot, int(c["id"])]
				if not _clip.has(key):
					_clip[key] = true
					_count(cls, "clip", 1.0)
	if (p.pos - _start).dot(_dir) >= PASS_LEN or _t > PASS_LEN / SPEED + 6.0:
		_pass_end()


func _count(cls: String, k: String, v: float) -> void:
	var cn: String = _conds[_ci][0]
	if not _res.has(cn):
		_res[cn] = {}
	if not _res[cn].has(cls):
		_res[cn][cls] = {"enc": 0.0, "clip": 0.0, "over_s": 0.0}
	_res[cn][cls][k] += v


func _pass_end() -> void:
	_pi += 1
	if _pi < _passes:
		_st = "start"
		return
	_pi = 0
	_cl += 1
	if _cl < CLASSES.size():
		_st = "start"
		return
	_report_cond()
	_cl = 0
	_ci += 1
	if _ci < _conds.size():
		_cond_start()
		return
	_finish()


func _report_cond() -> void:
	var cn: String = _conds[_ci][0]
	for cls: String in CLASSES:
		var now: Dictionary = Wingman.dza_stats.get(cls, {"hop": 0, "jink": 0, "over": 0, "ram": 0})
		var was: Dictionary = _stats0.get(cls, {"hop": 0, "jink": 0, "over": 0, "ram": 0})
		var r: Dictionary = _res.get(cn, {}).get(cls, {"enc": 0.0, "clip": 0.0, "over_s": 0.0})
		var d := {}
		for k in ["hop", "jink", "over", "ram"]:
			d[k] = int(now.get(k, 0)) - int(was.get(k, 0))
		r["d"] = d
		print("DZATEST %s %-7s %s: %d Destroyer-class in the line | hop %d  jink %d  over the cap %d | rams %d  clips %d | %.1f s over the cap" % [
			"OLD" if Wingman._dza_old else "NEW", cls, "under a 14 m ceiling" if cn == "ceiling" else "no ceiling", int(r["enc"]), d["hop"], d["jink"],
			d["over"], d["ram"], int(r["clip"]), float(r["over_s"])])


func _finish() -> void:
	_st = "done"
	Wingman.dza_test_cap = NAN
	var line := []
	for cn in ["ceiling", "none"]:
		for cls: String in CLASSES:
			var r: Dictionary = _res.get(cn, {}).get(cls, {})
			if r.is_empty():
				continue
			line.append("%s/%s %d/%d" % [cn, cls, int(r["clip"]), int(r["enc"])])
	print("DZATEST SUMMARY (%s) clips/encounters: %s" % ["OLD" if Wingman._dza_old else "NEW", "  ".join(line)])
	m.get_tree().quit()
