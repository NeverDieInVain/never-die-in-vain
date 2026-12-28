class_name GImpactTest
extends Node
## Test (--gimpact-test, in the debug scene noe_over_grapplers): NOE OVER GRAPPLERS. A TSF at NOE speed skims over and
## through Grappler-class at several heights and angles, through the real contact (Swarm.body_push, main.gd
## _beta_bodies / _body_hit): glancing or over its body it is DEFLECTED and flies on (main.gd _g_deflect: 15-35% of the
## speed lost, damage, still at NOE, not knocked down); square on into its body low it still CRASHES (stopped); into a
## mass of them it is knocked flat; clear over its crown, nothing. The AI wing (01) through the same _body_hit.
## The Grappler-class are brought in (Swarm.story_bring), let settle into the swarm's grid, then held inert (no
## attacks: the contact alone). Each case prints a GTEST line; GTEST SUMMARY PASS / FAIL at the end. Never real saves
## (a debug scene's run is a test). Quits when done. --gcontact=old (the A/B): the old contact, which must break the
## deflection cases (GTEST A/B: the old contact BREAKS ...).

var m  # main.gd
var _cases: Array = []
var _ci := -1
var _st := ""  # "settle" | "run" | "watch" | "done"
var _t := 0.0
var _case: Dictionary = {}
var _gs: Array = []  # this case's Grappler-class (the first: the one it's aimed at)
var _p0 := Vector3.ZERO
var _yaw0 := 0.0
var _dir := Vector3.ZERO
var _aim := Vector3.ZERO  # (the point it flies through, flat)
var _sp := 0.0
var _res := {}
var _rows: Array = []
var _was := {}
var _bump_prev := 0.0


func setup(main_node) -> void:
	m = main_node
	process_physics_priority = -10  # (before main.gd's tick: the held flight is what it steps)
	_p0 = m.player.pos
	_yaw0 = m.player.yaw
	# id, feet over the Grappler's (m), off its line (m), the angle off its facing (deg), speed, layout, want
	_cases = [
		{"id": "skim_crown_square", "ry": 13.0, "off": 0.0, "ang": 0.0, "v": 140.0, "lay": "one", "want": "skim"},
		{"id": "skim_shoulder_off6", "ry": 10.0, "off": 6.0, "ang": 0.0, "v": 140.0, "lay": "one", "want": "skim"},
		{"id": "skim_shoulder_side", "ry": 10.0, "off": 4.0, "ang": 70.0, "v": 120.0, "lay": "one", "want": "skim"},
		{"id": "glance_low_off9", "ry": 4.0, "off": 9.0, "ang": 0.0, "v": 140.0, "lay": "one", "want": "skim"},
		{"id": "glance_low_flank", "ry": 4.0, "off": 9.5, "ang": 90.0, "v": 100.0, "lay": "one", "want": "skim"},
		{"id": "clear_over_crown", "ry": 16.5, "off": 0.0, "ang": 0.0, "v": 140.0, "lay": "one", "want": "clear"},
		{"id": "line_pass_shoulder", "ry": 10.5, "off": 3.0, "ang": 30.0, "v": 140.0, "lay": "line", "want": "through"},
		{"id": "line_pass_crown", "ry": 13.5, "off": 0.0, "ang": 0.0, "v": 160.0, "lay": "line", "want": "through"},
		{"id": "wing01_skim_shoulder", "ry": 10.0, "off": 5.0, "ang": 0.0, "v": 130.0, "lay": "one", "want": "skim", "who": "wing"},
		{"id": "wing01_headon_low", "ry": 3.0, "off": 0.0, "ang": 0.0, "v": 130.0, "lay": "one", "want": "crash", "who": "wing"},
		{"id": "headon_low", "ry": 3.0, "off": 0.0, "ang": 0.0, "v": 140.0, "lay": "one", "want": "crash"},
		{"id": "headon_low_mass", "ry": 3.0, "off": 0.0, "ang": 0.0, "v": 140.0, "lay": "mass", "want": "flat"},
	]
	print("GTEST NOE OVER GRAPPLERS: %d cases" % _cases.size())
	_next()


func _fwd(yaw: float) -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


func _next() -> void:
	_ci += 1
	_clear()
	if _ci >= _cases.size():
		_finish()
		return
	_case = _cases[_ci]
	_st = "settle"
	_t = 0.0
	_res = {}
	_reset_me()
	_bring()


func _clear() -> void:
	for c in _gs:
		if Swarm.balive(c):
			Game.swarm.hit(c, 99999.0, Vector3.ZERO)
	_gs = []


## Your machine whole, back on the start spot, at rest.
func _reset_me() -> void:
	var p: PilotMech = m.player
	if not p.alive or p.phase != "mech":
		return
	m.last_resort.reset()
	p.parts = PilotMech.PART_MAX.duplicate()
	p.downed = false
	p.pinned = false
	p.stun_t = 0.0
	p.stun_rise = false
	p.rise_from_stun = false
	p.rise_t = 0.0
	p.jump_lost = false
	p.auto = {}
	p.vel = Vector3.ZERO
	p.pos = Vector3(_p0.x, Terrain.height(_p0.x, _p0.z) + 9.0, _p0.z)
	p.yaw = _yaw0
	p.yaw_target = _yaw0
	p.prev_pos = p.pos
	Game.swarm.shake_off(p.slot, 99)
	m._bump_t = 0.0


## The case's Grappler-class, 400 m ahead of the start, facing back down the approach (at its prey): one, a line of
## two staggered rows across the path, or the one with a mass close behind and beside it.
func _bring() -> void:
	var sw: Swarm = Game.swarm
	var centre: Vector3 = _p0 + _fwd(_yaw0) * 400.0
	var face := -_fwd(_yaw0)
	var spots: Array = [centre]
	match String(_case["lay"]):
		"line":
			spots = []
			var side := Vector3(-face.z, 0.0, face.x)
			for row in 2:
				for i in 7:
					spots.append(centre + side * (float(i - 3) * 15.0 + 7.5 * row) - face * 18.0 * row)
		"mass":
			var side2 := Vector3(-face.z, 0.0, face.x)
			for sx in [-1.0, 1.0]:
				for k in 3:
					spots.append(centre + side2 * sx * 16.5 - face * (2.0 + 13.0 * k))
			for k in 3:
				spots.append(centre - face * (18.0 + 14.0 * k))
	for s: Vector3 in spots:
		var c: Dictionary = sw.story_bring("grappler", s, face, _ids())
		if c.is_empty():
			print("GTEST FAIL: no Grappler-class to bring")
			continue
		sw.story_hold_attack(c, 999.0)
		_gs.append(c)


func _ids() -> Array:
	var out := []
	for c in _gs:
		out.append(int(c["id"]))
	return out


func _physics_process(dt: float) -> void:
	if m == null or _st == "done":
		return
	_t += dt
	match _st:
		"settle":
			if _t >= 0.6:
				_start()
		"run":
			_run(dt)
		"watch":
			_watch(dt)


func _start() -> void:
	var sw: Swarm = Game.swarm
	for c in _gs:
		sw.debug_inert(c)  # (in the grid now, where it stood: no AI, no attacks, still solid)
	if _gs.is_empty():
		_row("NO GRAPPLER")
		_next()
		return
	var g: Dictionary = _gs[0]
	var gp: Vector3 = Swarm.bpos(g)
	var gf := _fwd(float(Swarm.byaw(g)))
	# The approach: `ang` deg off straight into its face, `off` m beside its middle.
	_dir = (-gf).rotated(Vector3.UP, deg_to_rad(float(_case["ang"])))
	var side := Vector3(-_dir.z, 0.0, _dir.x)
	_aim = Vector3(gp.x, 0.0, gp.z) + side * float(_case["off"])
	_sp = float(_case["v"])
	_res = {"contact": false, "kept": 1.0, "pinned": false, "down": false, "dmg": 0.0, "noe": true, "v0": _sp, "v1": _sp, "hits": 0}
	if String(_case.get("who", "me")) == "wing":
		_wing_case(g)
		return
	var p: PilotMech = m.player
	_was = p.parts.duplicate()
	var start := _aim - _dir * 220.0
	p.pos = Vector3(start.x, gp.y + float(_case["ry"]), start.z)
	p.prev_pos = p.pos
	p.yaw = atan2(-_dir.x, -_dir.z)
	p.yaw_target = p.yaw
	p.set_noe(true)
	p.grounded = false
	p.hover = false
	p.vel = _dir * _sp
	m._bump_t = 0.0
	_st = "run"
	_t = 0.0


## Held on its line at its height and speed (before main.gd's tick) until a blow lands (main.gd _bump_t), or it's
## 120 m past the point with none.
func _run(_dt: float) -> void:
	var p: PilotMech = m.player
	if m._bump_t > 0.5:
		_contact(Vector2(p.vel.x, p.vel.z).length())
		return
	var g: Dictionary = _gs[0]
	var gy: float = Swarm.bpos(g).y
	p.vel = _dir * _sp
	p.pos.y = maxf(gy + float(_case["ry"]), Terrain.height(p.pos.x, p.pos.z) + 1.0)
	p.yaw = atan2(-_dir.x, -_dir.z)
	p.yaw_target = p.yaw
	if not p.noe:
		p.set_noe(true)
	var past := Vector3(p.pos.x - _aim.x, 0.0, p.pos.z - _aim.z).dot(_dir)
	if past > 120.0 or _t > 6.0:
		_res["v1"] = Vector2(p.vel.x, p.vel.z).length()
		_row("")
		_next()


func _contact(v1: float) -> void:
	var p: PilotMech = m.player
	_res["contact"] = true
	_res["hits"] = 1
	_res["v1"] = v1
	_res["kept"] = v1 / _sp
	_res["fwd"] = Vector3(p.vel.x, 0.0, p.vel.z).dot(_dir) / _sp
	_bump_prev = m._bump_t
	_st = "watch"
	_t = 0.0
	p.auto = {}


## 1.5 s after the first blow, flying on its own (more of a line may hit it): knocked flat, down, still at NOE, its height.
func _watch(dt: float) -> void:
	var p: PilotMech = m.player
	if m._bump_t > _bump_prev + 0.001:
		_res["hits"] = int(_res["hits"]) + 1
	_bump_prev = m._bump_t
	if p.pinned:
		_res["pinned"] = true
	if p.downed:
		_res["down"] = true
	if _t >= 1.5 or not p.alive:
		_res["noe"] = p.noe
		_res["agl"] = p.agl
		_res["vend"] = Vector2(p.vel.x, p.vel.z).length()
		_res["dmg"] = _dmg(p.parts)
		_row("")
		_next()


## The AI wing's machine (01, parked: no AI moving it) put just into the Grappler on the case's line and height, at
## its speed, and the shared contact run on it once (main.gd _body_hit, as _beta_bodies does for the wing).
func _wing_case(g: Dictionary) -> void:
	var w: Wingman = m._wingman(1)
	if w == null:
		_row("NO WINGMAN")
		_next()
		return
	w.parts = PilotMech.PART_MAX.duplicate()
	w.downed = false
	w.pinned = false
	w.stun_t = 0.0
	_was = w.parts.duplicate()
	var gp: Vector3 = Swarm.bpos(g)
	var ry := float(_case["ry"])
	var reach: float = Swarm.g_solid_r(ry) + float(m.BODY_R)
	var off := float(_case["off"])
	var into := sqrt(maxf(reach * reach - off * off, 0.0)) - 0.6
	var at: Vector3 = _aim - _dir * into
	w.pos = Vector3(at.x, gp.y + ry, at.z)
	w.agl = ry
	w.noe = true
	w.vel = _dir * _sp
	var sw: Swarm = Game.swarm
	if sw.body_push(w.pos, m.BODY_R, LaserNet.body_top(1.0)):
		w.pos += sw.push_out
		m._body_hit(w, w.slot, sw.push_c, sw.push_out.normalized(), true)
		_res["contact"] = true
		_res["hits"] = 1
	_res["v1"] = Vector2(w.vel.x, w.vel.z).length()
	_res["kept"] = float(_res["v1"]) / _sp
	_res["fwd"] = Vector3(w.vel.x, 0.0, w.vel.z).dot(_dir) / _sp
	_res["pinned"] = w.pinned
	_res["down"] = w.downed
	_res["dmg"] = _dmg(w.parts)
	_res["noe"] = true
	_res["agl"] = ry
	_row("")
	w.pinned = false
	w.stun_t = 0.0
	w.pos = Vector3(_p0.x + 400.0, Terrain.height(_p0.x + 400.0, _p0.z), _p0.z)
	w.vel = Vector3.ZERO
	_next()


func _dmg(parts: Dictionary) -> float:
	var tot := 0.0
	for pn in parts:
		tot += maxf(float(_was.get(pn, 0.0)) - float(parts[pn]), 0.0)
	return tot


func _row(note: String) -> void:
	var want := String(_case["want"])
	var r := _res
	var ok := false
	var why := ""
	var contact := bool(r.get("contact", false))
	var kept := float(r.get("kept", 1.0))
	var flat := bool(r.get("pinned", false)) or bool(r.get("down", false))
	var alive: bool = m.player.alive
	match want:
		"skim":
			ok = contact and kept >= 0.6 and kept <= 0.88 and float(r.get("fwd", 0.0)) >= 0.4 and not flat and bool(r.get("noe", false)) 				and float(r.get("dmg", 0.0)) > 0.0
			why = "deflected: kept 60-88% of its speed, 40%+ of it on along its line, flying on at NOE, hurt, not knocked down"
		"through":
			ok = contact and kept >= 0.6 and float(r.get("fwd", 0.0)) >= 0.4 and not flat and bool(r.get("noe", false)) and alive
			why = "through the line: deflected (kept 60%+ at the first, 40%+ on along its line), flying on at NOE, not knocked down"
		"clear":
			ok = not contact and kept >= 0.95
			why = "clear over its crown: no contact"
		"crash":
			ok = contact and float(r.get("fwd", 1.0)) < 0.4 and float(r.get("dmg", 0.0)) >= 20.0
			why = "square on into its body low: stopped (under 40% of its speed on along its line, or thrown back), hurt"
		"flat":
			ok = contact and float(r.get("fwd", 1.0)) < 0.4 and flat
			why = "square on into a mass of them low: stopped and knocked flat"
	if note != "":
		ok = false
	print("GTEST %-22s %s %s  feet %4.1f m over its, %4.1f m off, %3.0f deg, %3.0f m/s -> %3.0f m/s (kept %3.0f%%, on along its line %+4.0f%%)  hits %d  damage %3.0f  flat %s  noe %s  agl %.1f%s  (%s)" % [
		_case["id"], ("holds" if ok else "BREAKS") if Swarm.G_OLD else ("PASS" if ok else "FAIL"), "wing01" if String(_case.get("who", "me")) == "wing" else "me", float(_case["ry"]), float(_case["off"]),
		float(_case["ang"]), _sp, float(r.get("v1", 0.0)), kept * 100.0, float(r.get("fwd", kept)) * 100.0, int(r.get("hits", 0)), float(r.get("dmg", 0.0)),
		"yes" if flat else "no", "yes" if r.get("noe", false) else "no", float(r.get("agl", 0.0)), (" " + note) if note != "" else "", why])
	_rows.append({"id": _case["id"], "ok": ok})


func _finish() -> void:
	_st = "done"
	var bad := []
	for r in _rows:
		if not bool(r["ok"]):
			bad.append(String(r["id"]))
	if _rows.size() < _cases.size():
		bad.append("%d cases not run" % (_cases.size() - _rows.size()))
	if Swarm.G_OLD:
		# (the A/B, --gcontact=old: the old contact must break the deflection cases)
		if bad.is_empty():
			print("GTEST A/B FAIL: the old contact passes every case (the test proves nothing)")
		else:
			print("GTEST A/B: the old contact BREAKS %d of %d cases: %s" % [bad.size(), _rows.size(), ", ".join(bad)])
	else:
		print("GTEST SUMMARY %s: %d cases%s" % ["PASS" if bad.is_empty() else "FAIL", _rows.size(), ("; failed: " + ", ".join(bad)) if not bad.is_empty() else ""])
	get_tree().create_timer(1.0).timeout.connect(func() -> void: get_tree().quit())
