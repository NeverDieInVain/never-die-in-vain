extends Node
## The odd Fort-class in a Hive's big halls works as the surface's (the Developer 2026-12-27). HIVEFT lines, PASS / FAIL last. Headless:
##   godot --headless --audio-driver Dummy --path . res://tools/hive_fort_test.tscn -- --debug-scene=hive_spire_solo --hall=0
## --hall=<n>: which of the scene's (default 0). --die: shot dead at once, no watching. --fortshots=<dir> (a window): pictures.

const WALK := 12.0  # s it walks after the machine, out of its reach
const LONG := 40.0  # s at most till it's struck
var t := 0.0
var st := "wait"
var f: FortClass
var fails := 0
var states := {}
var hurt := 0.0
var hp0 := 0.0
var worst := INF
var off := 0.0
var far := 0.0
var walked := 0.0
var last := Vector3.ZERO
var stand := Vector3.ZERO
var away := Vector3.ZERO
var near := false
var shots := ""
var shot_at := {}
var hall := 0


func _ready() -> void:
	process_physics_priority = -20
	if get_tree().current_scene == self:
		_go.call_deferred()


func _go() -> void:
	var tr := get_tree()
	tr.root.add_child((get_script() as GDScript).new())
	tr.change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))


func _say(ok: bool, what: String) -> void:
	fails += 0 if ok else 1
	print("HIVEFT %s  %s" % ["ok " if ok else "BAD", what])


func _hp(p) -> float:
	var s := 0.0
	for k in p.parts:
		s += float(p.parts[k]) if not p.parts[k] is Dictionary else float((p.parts[k] as Dictionary).get("hp", 0.0))
	return s


func _physics_process(dt: float) -> void:
	if get_tree().current_scene == self or Game.player == null or TunnelSwarm.live == null or st == "done":
		return
	t += dt
	var p: PilotMech = Game.player
	var sp = Terrain.interior
	for w in Game.wing:
		if w is Wingman:
			w.story_park = true
	var tun := TunnelSwarm.live
	if tun.director != null:
		tun.director.phase = "quiet"
		tun.director.t_in = 0.0
	for i in tun.n:
		tun.nav.a_mode[i] = TunnelNav.M_OFF
		tun.released[i] = 0
	match st:
		"wait":
			if t < 3.0:
				return
			for a in OS.get_cmdline_user_args():
				if a.begins_with("--fortshots="):
					shots = a.substr(12)
				if a.begins_with("--hall="):
					hall = int(a.substr(7))
			f = null
			for q in FortClass.all:
				if q.net_id == TunnelSwarm.FORT_ID + hall:
					f = q
			_say(f != null, "%d Fort-class in the scene" % FortClass.all.size())
			if f == null:
				_end()
				return
			_say(not f.awake and absf(sp.floor_at(f.pos + Vector3(0, 12, 0)) - f.pos.y) < 1.0, "asleep at %s, on the floor, %.0f m of air over it" % [f.pos.snapped(Vector3.ONE),
				sp.ray(f.pos + Vector3(0, 8, 0), f.pos + Vector3(0, 700, 0)).y - f.pos.y])
			_say(f._walled(f.body_at(), p.pos + Vector3(0, 9, 0)), "the rock hides it from where you start")
			var fw := Basis(Vector3.UP, f.yaw) * Vector3.FORWARD
			away = _spot(sp, fw, 170.0)
			stand = away
			last = f.pos
			t = 0.0
			st = "watch"
			if "--die" in OS.get_cmdline_user_args():
				_rock(sp)
				_rounds()
				st = "dead"
				f._die()
		"watch":
			p.invuln = false
			p.pos = stand if t > WALK else away
			if t > WALK and not near:
				near = true
				stand = _spot(sp, Basis(Vector3.UP, f.yaw) * Vector3.FORWARD, 80.0)
			p.vel = Vector3.ZERO
			p.yaw = atan2(p.pos.x - f.pos.x, p.pos.z - f.pos.z)
			if hp0 == 0.0:
				hp0 = _hp(p)
			var h := _hp(p)
			if h < hp0 - 0.01:
				hurt += hp0 - h
			hp0 = h
			states[f.state] = float(states.get(f.state, 0.0)) + dt
			walked += Vector2(f.pos.x - last.x, f.pos.z - last.z).length()
			last = f.pos
			off = maxf(off, absf(sp.floor_at(f.pos + Vector3(0, 12, 0)) - f.pos.y))
			far = maxf(far, Vector2(f.pos.x - f.hall.x, f.pos.z - f.hall.z).length())
			for k in 12:
				var hit: Vector3 = sp.ray(f.pos + Vector3(0, 48, 0), f.pos + Vector3(0, 48, 0) + Vector3.FORWARD.rotated(Vector3.UP, k * TAU / 12.0) * 60.0)
				if hit.is_finite():
					worst = minf(worst, Vector2(hit.x - f.pos.x, hit.z - f.pos.z).length())
			if shots != "" and not shot_at.has(f.state) and f.st > 0.35:
				shot_at[f.state] = true
				_shot("%d_%s" % [hall, f.state])
			if t > LONG or f.state == "impale" or p.downed or p.phase != "mech":
				_say(f.awake and f.target != null or p.phase != "mech", "awake and after you")
				_say(off < 3.0 and far <= f.hall_r + 6.0 and worst > 24.0, "walked %.0f m: %.1f m off its floor at most, %.0f m from its place, rock %.0f m from its middle at the nearest" % [walked, off, far, worst])
				_say(states.size() > 2 and (hurt > 0.0 or f.state == "impale" or p.phase != "mech" or p.downed), "%.0f s: %s; %.0f of damage, you %s%s" % [t, str(states), hurt, p.phase, " (down)" if p.downed else ""])
				_rock(sp)
				_rounds()
				_end()
		"dead":
			p.pos = away
			p.vel = Vector3.ZERO
			if t > 9.0:
				_say(f.dead and absf(f.pos.y - sp.floor_at(f.hall + Vector3(0, 12, 0))) < 40.0, "dead, down on its hall's floor (%.0f m from it)" % absf(f.pos.y - sp.floor_at(Vector3(f.pos.x, f.hall.y + 12.0, f.pos.z))))
				if shots != "" and not shot_at.has("dead"):
					shot_at["dead"] = true
					_shot("%d_dead" % hall)
				_end()


## Ground in reach of it, its middle in plain sight, the way fw points.
func _spot(sp, fw: Vector3, d: float) -> Vector3:
	for a in 24:
		var q: Vector3 = f.pos + fw.rotated(Vector3.UP, (a / 2 + a % 2) * (1.0 if a % 2 == 0 else -1.0) * TAU / 24.0) * d
		q.y = sp.floor_at(q + Vector3(0, 12, 0))
		if absf(q.y - f.pos.y) < 12.0 and not sp.ray(q + Vector3(0, 9, 0), f.body_at()).is_finite():
			return q
	return f.pos + fw * d


## The barb goes no further than the rock.
func _rock(sp) -> void:
	var from := f.poise
	var ap := f.aim_pt
	f.poise = f.pos + Vector3(0, 40, 0)
	var way := Vector3(1, 0.1, 0)
	var wall: Vector3 = sp.ray(f.poise, f.poise + way * 900.0)
	f.aim_pt = f.poise + way * 900.0
	f._strike_line()
	_say(wall.is_finite() and f.strike_end.distance_to(wall) < 6.0 and f.aim_pt.distance_to(wall) < 6.0, "the barb stops at the rock, %.0f m off" % f.poise.distance_to(wall))
	f.poise = from
	f.aim_pt = ap


## A machine's rounds find its body.
func _rounds() -> void:
	var b := f.body_at()
	var r := FortClass.trace_all(b + Vector3(90, 5, 0), b - Vector3(90, 5, 0))
	_say(not r.is_empty(), "a round through its body: %s" % str(r).left(90))


## Lit, side on; and as the machine's own eyes have it (its own lamps).
func _shot(nm: String) -> void:
	var s := (stand - f.pos).normalized().cross(Vector3.UP)
	var mid := f.pos.lerp(stand, 0.2) + Vector3(0, 34, 0)
	var e := mid + s * 135.0 + Vector3(0, 12, 0)
	var rk: Vector3 = Terrain.interior.ray(mid, e)
	if rk.is_finite():
		e = rk.lerp(mid, 0.1)
	for k in 2:
		var vp := SubViewport.new()
		vp.size = Vector2i(1000, 700)
		vp.world_3d = Game.world_root.get_world_3d()
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(vp)
		var cam := Camera3D.new()
		cam.far = 3000.0
		cam.fov = 65.0
		vp.add_child(cam)
		if k == 0:
			var lamp := OmniLight3D.new()
			lamp.omni_range = 600.0
			lamp.light_energy = 6.0
			lamp.omni_attenuation = 0.3
			cam.add_child(lamp)
		cam.current = true
		cam.global_position = (e if k == 0 else (Game.player.pos as Vector3) + Vector3(0, 17, 0)) - Game.origin
		cam.look_at((mid if k == 0 else f.pos + Vector3(0, 34, 0)) - Game.origin)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_jpg("%s/fort_%s_%s.jpg" % [shots, nm, ["side", "eyes"][k]])
		vp.queue_free()


func _end() -> void:
	print("HIVEFT %s (%d)" % ["PASS" if fails == 0 else "FAIL", fails])
	st = "done"
	await get_tree().create_timer(0.5).timeout
	get_tree().quit()
