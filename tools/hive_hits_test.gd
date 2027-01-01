extends Node
## A Hive's Grapplers and Destroyers strike as the surface's do (the Developer 2026-12-26): a machine held still at a height over one, stepping
## out of a swipe, beside a charge, in front of it, over it. HIVEHITS lines, PASS / FAIL last. Headless:
##   godot --headless --audio-driver Dummy --path . res://tools/hive_hits_test.tscn -- --debug-scene=hive_voxel_fight
## --hitshots=<dir> (a window): a picture of each swipe's wind-up and blow from outside.

# name, kind, height of the feet over it, m to its side, hit expected
const CASES := [["low", "grappler", 0.0, 0.0, true], ["hover8", "grappler", 8.0, 0.0, true], ["hover15", "grappler", 15.0, 0.0, true],
	["hover22", "grappler", 22.0, 0.0, true], ["hover32", "grappler", 32.0, 0.0, false], ["stepout", "grappler", 0.0, 0.0, false],
	["ram", "destroyer", 0.0, 0.0, true], ["hover7", "destroyer", 7.0, 0.0, true], ["back", "destroyer", 12.0, 0.0, true],
	["beside", "destroyer", 0.0, 19.0, false], ["over", "destroyer", 20.0, 0.0, false]]
var ci := -1
var t := 0.0
var st := ""
var p: PilotMech
var id := -1
var at := Vector3.ZERO
var start := Vector3.ZERO
var dir := Vector3.FORWARD
var off := 0.0
var fails := 0
var was := {}
var shots := ""
var note := ""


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
			start = p.pos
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
			w.pos = start + Vector3(20.0 * w.slot, 0, 0)  # (where they began: overhead they came down again and took the blows)
	var cs: Array = CASES[ci]
	var g: bool = cs[1] == "grappler"
	var side := Vector3(-dir.z, 0, dir.x)
	var here: Vector3 = at + Vector3(0, float(cs[2]), 0) + side * float(cs[3])
	if String(cs[0]) == "stepout" and tun.swings.on.has(id) and float(tun.swings.on[id]["t"]) > 0.15:
		here += -dir * 45.0
	p.pos = here
	p.vel = Vector3.ZERO
	p.invuln = false
	nav.a_mode[id] = TunnelNav.M_FREE
	nav.a_up[id] = Vector3.UP
	tun.hp[id] = 1.0e6
	tun._look[id] = 0
	if g:
		nav.a_pos[id] = at + dir * 13.0
		nav.a_fwd[id] = -dir if not tun.swings.on.has(id) else nav.a_fwd[id]
		nav.a_spd[id] = 0.0
		if tun.swings.on.has(id):
			var a: int = tun.swings.on[id]["a"]
			note = ["swipe", "slam", "dash", "high swipe", "pounce"][a]
			if shots != "":
				_shot(tun.swings.on[id])
	else:
		off -= 34.0 * dt
		nav.a_pos[id] = at + dir * off
		nav.a_fwd[id] = -dir
		nav.a_spd[id] = 34.0
	var hurt := _lost()
	if hurt or t > (3.0 if g else 4.5) or not p.alive:
		var ok: bool = hurt == bool(cs[4])
		fails += 0 if ok else 1
		print("HIVEHITS %s %-9s %-8s %2.0f m up, %2.0f m aside: %s at %.2f s %s%s" % ["ok " if ok else "BAD", cs[1], cs[0], cs[2], cs[3], "hit" if hurt else "no hit", t, note,
			"" if not hurt else " (%s)" % what()])
		_next()


func _lost() -> bool:
	return p.downed or p.pinned or not p.alive or was.hash() != p.parts.hash()


func what() -> String:
	var o := []
	for k in was:
		if float(was[k]) - float(p.parts[k]) > 0.5:
			o.append("%s -%d" % [k, int(float(was[k]) - float(p.parts[k]))])
	return ", ".join(o) + (", down" if p.downed or p.pinned else "") + ("" if p.alive else ", dead")


## A floor with room over and round it.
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
			for ray in [d * 75.0, -d * 55.0, Vector3(0, 55, 0), d.cross(Vector3.UP) * 30.0, d.cross(Vector3.DOWN) * 30.0]:
				var h: Vector3 = sp.ray(a + Vector3(0, 6, 0), a + Vector3(0, 6, 0) + ray)
				if h.is_finite():
					r = minf(r, h.distance_to(a) / (ray as Vector3).length())
			if r > best:
				best = r
				at = a
				dir = d
	print("HIVEHITS   at %s, room %.2f" % [at.round(), best])


func _next() -> void:
	ci += 1
	t = 0.0
	note = ""
	var tun := TunnelSwarm.live
	if id >= 0:
		tun.nav.a_mode[id] = TunnelNav.M_OFF
		tun.released[id] = 0
		tun.alive[id] = 0
	if ci >= CASES.size() or not p.alive:
		st = "done"
		_gone()
		print("HIVEHITS %s" % ("PASS" if fails == 0 and ci >= CASES.size() else "FAIL (%d, %d run)" % [fails, ci]))
		get_tree().quit()
		return
	st = "run"
	id = tun.kind.find(String(CASES[ci][1]))
	tun._whole(id)
	tun.released[id] = 1
	tun._come_in(id)
	tun.nav.a_em[id] = 0.0
	tun.cd[id] = 0.2
	for q: int in tun.swings.on.keys():
		(tun.swings.on[q]["mi"] as Node).queue_free()
	tun.swings.on.clear()
	off = 72.0
	p.downed = false
	p.pinned = false
	p.stun_t = 0.0
	p._dimp_t = 0.0
	p.rise_t = 0.0
	p.jump_lost = false
	TunnelSwarm.live.m.last_resort.reset()
	p.parts = PilotMech.PART_MAX.duplicate()
	p.parts["torso"] = 6000.0
	was = p.parts.duplicate()


## One attack ends another in the same tick, as a shield's bash does to every Grappler-class near (NDIV-AN, a crash in BLACK MARROW): the
## ones after it must still be stepped.
class Basher:
	var ends := -1
	var alive := true
	var slot := 0
	var yaw := 0.0
	var vel := Vector3.ZERO
	var at := Vector3.ZERO
	var pos: Vector3:
		get:
			TunnelSwarm.live.swings.stun(ends, at, 1.0)
			return at


func _gone() -> void:
	var tun := TunnelSwarm.live
	var g := []
	for i in tun.n:
		if tun.kind[i] == "grappler" and g.size() < 3:
			g.append(i)
	for i: int in tun.swings.on.keys():
		tun.swings._end(i)
	for i: int in g:
		tun.alive[i] = 1
		tun._stale[i] = 0
		tun.released[i] = 1
		tun.nav.a_up[i] = Vector3.UP
		tun.nav.a_pos[i] = at
		tun.swings.start(i, null, Swarm.ATK_SWIPE, 1.0)
	var b := Basher.new()
	b.at = at + dir * 60.0
	b.ends = g[1]
	tun.swings.on[g[0]]["p"] = b
	tun.swings.tick(0.05)
	var ok: bool = not tun.swings.on.has(g[1]) and tun.swings.on.has(g[2]) and float(tun.swings.on[g[2]]["t"]) > 0.04
	fails += 0 if ok else 1
	print("HIVEHITS %s an attack ended by another's in the same tick: the rest go on" % ["ok " if ok else "BAD"])


var _took := {}
func _shot(s: Dictionary) -> void:
	var f: float = s["t"]
	var k := "%s_%s" % [CASES[ci][0], "wind" if f > 0.4 and f < 0.65 else ("blow" if f > 0.55 else "")]
	if k.ends_with("_") or _took.has(k) or (k.ends_with("blow") and f < Swarm.swing_t(int(s["a"])).x + 0.06):
		return
	_took[k] = true
	var vp := SubViewport.new()
	vp.size = Vector2i(800, 600)
	vp.world_3d = Game.world_root.get_world_3d()
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var cam := Camera3D.new()
	vp.add_child(cam)
	var lamp := OmniLight3D.new()
	lamp.omni_range = 160.0
	lamp.light_energy = 6.0
	lamp.omni_attenuation = 0.4
	cam.add_child(lamp)
	var mid := at + dir * 7.0 + Vector3(0, 13, 0) - Game.origin
	cam.fov = 60.0
	cam.current = true
	cam.global_position = mid + Vector3(-dir.z, 0.12, dir.x) * 40.0
	cam.look_at(mid)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_jpg("%s/hit_%s.jpg" % [shots, k])
	vp.queue_free()
