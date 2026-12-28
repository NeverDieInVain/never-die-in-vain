extends Node
## A Hive's Grapplers slam, dash and pounce as the surface's do, and their claws shield them (the Developer 2026-12-27). HIVEGRAP lines,
## PASS / FAIL last. Headless:
##   godot --headless --audio-driver Dummy --path . res://tools/hive_grapple_test.tscn -- --debug-scene=hive_voxel_fight
## --hitshots=<dir> (a window): pictures from outside.

# name, how far off it starts, what's forced (-1: its own choice), what the machine does
const CASES := [["slam", 14.0, 1, "stand"], ["slam_miss", 14.0, 1, "leave"], ["pounce_held", 60.0, 4, "stand"], ["pounce_shaken", 60.0, 4, "shake"],
	["pounce_plate", 60.0, 4, "plate"], ["pounce_dodged", 60.0, 4, "aside"], ["pounce_own", 60.0, -1, "stand"], ["dash_downed", 45.0, 2, "down"], ["wing_pounce", 60.0, 4, "wing"],
	["parried", 14.0, 1, "parry"], ["claws", 60.0, -2, "stand"]]
var ci := -1
var t := 0.0
var st := ""
var p: PilotMech
var id := -1
var at := Vector3.ZERO
var dir := Vector3.FORWARD
var fails := 0
var was := {}
var shots := ""
var seen := {}
var d0 := 0.0
var far := Vector3.ZERO
var mate: Wingman = null


func _ready() -> void:
	process_physics_priority = -20
	if get_tree().current_scene == self:
		_go.call_deferred()


func _go() -> void:
	var tr := get_tree()
	tr.root.add_child((get_script() as GDScript).new())
	tr.change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))


func _physics_process(dt: float) -> void:
	if get_tree().current_scene == self or Game.player == null or TunnelSwarm.live == null or st == "done":
		return
	t += dt
	p = Game.player
	var tun := TunnelSwarm.live
	var nav := tun.nav
	if st == "":
		if t > 4.0:
			for a in OS.get_cmdline_user_args():
				if a.begins_with("--hitshots="):
					shots = a.substr(11)
			far = p.pos
			_find()
			_next()
		return
	if tun.director != null:
		tun.director.phase = "quiet"
		tun.director.t_in = 0.0
	for i in tun.n:
		if i != id and nav.a_mode[i] != TunnelNav.M_OFF:
			nav.a_mode[i] = TunnelNav.M_OFF
			tun.released[i] = 0
	for w in Game.wing:
		if w is Wingman:
			w.story_park = true
			w.cease_fire = true
			w.hold_fire = true
			if w != mate:
				w.pos = far + Vector3(20.0 * w.slot, 0, 0)
	var cs: Array = CASES[ci]
	var how := String(cs[3])
	var sw := tun.swings
	var s: Dictionary = sw.on.get(id, {})
	p.invuln = false
	p.vel = Vector3.ZERO
	var stand := at
	if how == "leave" and float(s.get("t", 0.0)) > 0.9:
		stand = at - dir * 45.0
	elif how == "aside" and float(s.get("t", 0.0)) > 1.0:
		stand = at + dir.cross(Vector3.UP) * 34.0
	if how == "wing":
		p.pos = far
		if mate != null:
			mate.pos = at
			mate.vel = Vector3.ZERO
	elif not p.downed or how == "down":
		p.pos = stand
	tun.hp[id] = maxf(tun.hp[id], 500.0) if how != "plate" else tun.hp[id]
	tun._look[id] = 0
	if t < 0.05:
		nav.a_mode[id] = TunnelNav.M_FREE
		nav.a_up[id] = Vector3.UP
		nav.a_pos[id] = at + dir * float(cs[1])
		nav.a_pos[id].y = Terrain.interior.floor_at(nav.a_pos[id] + Vector3(0, 6, 0))
		nav.a_fwd[id] = -dir
		tun.cd[id] = 9.0 if int(cs[2]) != -1 else 0.0
	elif int(cs[2]) >= 0 and s.is_empty() and not seen.has("go"):
		seen["go"] = true
		sw.start(id, mate if how == "wing" else p, int(cs[2]))
		s = sw.on.get(id, {})
	if int(cs[2]) == -1:
		sw._bound[id] = 0.0 if s.is_empty() and not seen.has("ph_w") else 1.0e9
	if not s.is_empty():
		seen["a%d" % int(s["a"])] = true
		if s.has("ph"):
			seen["ph_" + String(s["ph"])] = true
			if s["ph"] == "w" and how == "shake":
				Game.swarm.shake_off(p.slot, 0)
			if s["ph"] == "w" and how == "wing":
				s["wb"] = INF
			if s["ph"] == "w" and how == "plate" and not seen.has("plate"):
				seen["plate"] = true
				var c := tun.pounced(p.slot)
				tun.hit(int(c.get("tun", id)), 9999.0, Vector3.INF, dir, p.slot, Swarm.CAUSE_BLAST)
		if s["miss"] and sw.exposed(id) and not seen.has("exposed"):
			seen["exposed"] = true
			var h0 := tun.hp[id]
			tun.hit(id, 10.0, Vector3.INF, -dir, 0, -1)
			seen["took"] = h0 - tun.hp[id]
		if how == "parry" and float(s["t"]) > 0.6:
			Game.swarm.parry_stun(TunnelSwarm.grapplers(p.pos, 40.0)[0], p.pos, 1.2)
			seen["reel"] = not sw.on.has(id) and sw.stunned(id)
		if shots != "" and sw.on.has(id):
			_shot(s)
	if how == "stand" and int(cs[2]) == -2 and t > 0.2 and not seen.has("claws"):
		_claws(tun)
	var nd := nav.a_pos[id].distance_to(at)
	d0 = minf(d0, nd)
	var over := seen.has("go") and not sw.on.has(id) and t > 0.4 or (int(cs[2]) == -1 and seen.has("ph_p")) or seen.has("claws")
	if over or t > 5.0:
		_judge(tun)
		_next()


func _judge(tun: TunnelSwarm) -> void:
	var cs: Array = CASES[ci]
	var ok := false
	match String(cs[0]):
		"slam":
			ok = seen.has("a1") and _hurt() != ""
		"slam_miss":
			ok = _hurt() == "" and seen.has("exposed") and absf(float(seen["took"]) - 10.0 * Swarm.EXPOSED_MULT) < 0.2
		"pounce_held", "pounce_own":
			ok = seen.has("ph_w") and seen.has("ph_p") and p.downed
		"pounce_shaken":
			ok = seen.has("ph_w") and seen.has("ph_b") and not p.downed
		"pounce_plate":
			ok = seen.has("plate") and tun.alive[id] == 0 and not p.downed
		"pounce_dodged":
			ok = seen.has("ph_m") and not seen.has("ph_w") and _hurt() == ""
		"dash_downed":
			ok = seen.has("a2") and seen.has("a0") and _hurt() != ""
		"wing_pounce":
			ok = mate != null and seen.has("ph_p") and mate.downed
		"parried":
			ok = seen.get("reel", false) and _hurt() == ""
		"claws":
			ok = bool(seen["claws"])
	fails += 0 if ok else 1
	print("HIVEGRAP %s %-14s %.2f s, came to %.0f m, %s; %s %s" % ["ok " if ok else "BAD", cs[0], t, d0, seen.keys(), _hurt(), seen.get("why", "")])


## Rounds from ahead on its right claw: little through, the guard up, the claw off in the end; from behind, and a blade: all of it.
func _claws(tun: TunnelSwarm) -> void:
	var why := []
	var fw := tun.nav.a_fwd[id]
	var claw: Vector3 = tun.nav.a_pos[id] + fw.cross(Vector3.UP) * 6.5 + Vector3(0, 7, 0)
	var took := func(d: float, where: Vector3, way: Vector3, cause: int) -> float:
		var h0 := tun.hp[id]
		tun.hit(id, d, where, way, 0, cause)
		return h0 - tun.hp[id]
	why.append(["front", took.call(1.0, claw, -fw, Swarm.CAUSE_RIFLE), Swarm.CLAW_PASS_RIFLE])
	why.append(["behind", took.call(1.0, claw, fw, Swarm.CAUSE_RIFLE), 1.0])
	why.append(["blade", took.call(1.0, claw, -fw, -1), 1.0])
	var good := tun.claws.guarding(id)
	why.append(["guard", good])
	for k in 13:
		took.call(1.0, claw, -fw, Swarm.CAUSE_RIFLE)
	why.append(["lost", tun.claws.lost(id)])
	good = good and tun.claws.lost(id) == Swarm.CLAW_BIT_R
	for w in why.slice(0, 3):
		good = good and absf(float(w[1]) - float(w[2])) < 0.02
	seen["claws"] = good
	seen["why"] = why


func _hurt() -> String:
	var o := []
	for k in was:
		if float(was[k]) - float(p.parts[k]) > 0.5:
			o.append("%s -%d" % [k, int(float(was[k]) - float(p.parts[k]))])
	return ", ".join(o) + (", down" if p.downed else "") + ("" if p.alive else ", dead")


func _find() -> void:
	var sp = Terrain.interior
	var nav := TunnelSwarm.live.nav
	var best := -1.0
	for v in nav.vp.size():
		var a: Vector3 = nav.vp[v]
		a.y = sp.floor_at(a + Vector3(0, 3, 0))
		for q in 8:
			var d := Vector3.FORWARD.rotated(Vector3.UP, q * TAU / 8.0)
			var r := 1000.0
			for ray in [d * 80.0, -d * 60.0, Vector3(0, 55, 0), d.cross(Vector3.UP) * 45.0, d.cross(Vector3.DOWN) * 30.0]:
				var h: Vector3 = sp.ray(a + Vector3(0, 6, 0), a + Vector3(0, 6, 0) + ray)
				if h.is_finite():
					r = minf(r, h.distance_to(a) / (ray as Vector3).length())
			for k in 12:
				var f: float = sp.floor_at(a + d * 6.0 * k + Vector3(0, 6, 0))
				if absf(f - a.y) > 9.0:
					r = 0.0
			if r > best:
				best = r
				at = a
				dir = d
	print("HIVEGRAP   at %s, room %.2f" % [at.round(), best])


func _next() -> void:
	ci += 1
	t = 0.0
	seen = {}
	d0 = 999.0
	var tun := TunnelSwarm.live
	if id >= 0:
		tun.swings._end(id)
		tun.nav.a_mode[id] = TunnelNav.M_OFF
		tun.released[id] = 0
		tun.alive[id] = 0
	if ci >= CASES.size() or not p.alive:
		st = "done"
		print("HIVEGRAP %s" % ("PASS" if fails == 0 and ci >= CASES.size() else "FAIL (%d, %d run)" % [fails, ci]))
		get_tree().quit()
		return
	st = "run"
	id = tun.kind.find("grappler")
	tun._whole(id)
	tun.released[id] = 1
	tun._come_in(id)
	tun.nav.a_em[id] = 0.0
	tun.swings._stun.clear()
	p.downed = String(CASES[ci][3]) == "down"
	p.pinned = false
	p.stun_t = 0.0
	p._dimp_t = 0.0
	p.rise_t = 0.0
	p.jump_lost = false
	TunnelSwarm.live.m._wrestle_t = 0.0
	TunnelSwarm.live.m.last_resort.reset()
	p.parts = PilotMech.PART_MAX.duplicate()
	p.parts["torso"] = 6000.0
	was = p.parts.duplicate()
	mate = null
	if String(CASES[ci][3]) == "wing":
		for w in Game.wing:
			if w is Wingman and w.alive:
				mate = w
				w.downed = false
				break


var _took := {}
func _shot(s: Dictionary) -> void:
	var f: float = s["t"]
	var part := ""
	match String(CASES[ci][0]):
		"slam":
			part = "wind" if f > 1.0 and f < 1.2 else ("blow" if f > 1.47 else "")
		"pounce_held":
			part = "tell" if f > 0.4 and f < 0.55 and s["ph"] == "j" else ("air" if f > 1.05 and s["ph"] == "j" else ("on" if s["ph"] == "w" and float(s["pt"]) > 0.4 else ""))
	if part == "" or _took.has(CASES[ci][0] + part):
		return
	_took[CASES[ci][0] + part] = true
	var vp := SubViewport.new()
	vp.size = Vector2i(800, 600)
	vp.world_3d = Game.world_root.get_world_3d()
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var cam := Camera3D.new()
	vp.add_child(cam)
	var lamp := OmniLight3D.new()
	lamp.omni_range = 200.0
	lamp.light_energy = 6.0
	lamp.omni_attenuation = 0.4
	cam.add_child(lamp)
	var mid := at.lerp(TunnelSwarm.live.nav.a_pos[id], 0.5) + Vector3(0, 9, 0) - Game.origin
	cam.fov = 60.0
	cam.current = true
	cam.global_position = mid + (Vector3(-dir.z, 0.25, dir.x)).normalized() * (28.0 + TunnelSwarm.live.nav.a_pos[id].distance_to(at) * 0.5)
	cam.look_at(mid)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_jpg("%s/grap_%s_%s.jpg" % [shots, CASES[ci][0], part])
	vp.queue_free()
