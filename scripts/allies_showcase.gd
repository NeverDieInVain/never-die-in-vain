class_name AlliesShowcase
extends Node
## The allied ground forces test scene (data/missions/dev/allies.json, `-- --allies-test`): a
## column of every vehicle drives up and deploys at Kamiyama; the artillery opens on a distant
## herd; a close wave rolls in on the line. Not on the mission board (data/missions/dev/ isn't
## listed). The player's TSF stands beside the line for scale and isn't BETA prey
## ("allies_spectator"); fly it about to look around, or use the cameras:
##   --skycam               high over the line, looking out at the wave
##   --allycam=<type>[:n]   chase the n-th vehicle of a type (mbt, ifv, jeep, truck, mlrs, howitzer, spg, a6)
##   --allycamoff=x,y,z@lx,ly,lz   the chase camera's offset and look point (the vehicle's frame, -z its front)
##   --allycam=tour         the scripted shots in the mission's "allies_showcase.tour" (for the clip)
##   --allycam=gallery      a close three-quarter view of each type in turn, 3 s each (model stills)
##   --allyhud              keep the HUD (it's hidden under the cameras)
##   --allydown=id@s,...    tests: destroy vehicle `id` at `s` seconds (wrecks, fires, the net sync)
##   --allyheat=p,w         tests: hold the walkers' barrels at this heat (pods, wrists: 0-1), to see the glow and smoke
##   --prof                 also prints each group's centre, orders and losses every 10 s (ALLYGROUP)
## The mission's "allies_showcase" block: "player": [x, z, yaw], "waves": [{"formation": i,
## "to": place, "speed": m/s, "at": s}] rolled in with Swarm.move_formation, "orders": [{"at": s,
## "group": name, "order": what, "target": place}], "tour": [{"t": seconds, "kind": "chase" |
## "fixed" | "sky", "unit": "type:n", "off": [x, y, z] / "look": [x, y, z] (in the vehicle's
## frame), "from" / "at": [x, y over the ground, z] (world), "fov": deg}].

var m  # main.gd
var cfg := {}
var t := 0.0
var _cam := ""
var _cam_off := []  # (--allycamoff: [off, look])
var _tour: Array = []
var _cam_pos := Vector3.INF
var _cam_look := Vector3.INF
var _shot := -1
var _waves: Array = []
var _orders: Array = []
var _roll_dt := 0.0
var _downs: Array = []  # --allydown: [vehicle id, when]
var _heat_hold := Vector2(-1.0, -1.0)  # --allyheat
var _sum_t := 0.0


func setup(main, mission: Dictionary) -> void:
	m = main
	cfg = mission.get("allies_showcase", {})
	process_priority = 1000  # after main.gd has placed its cameras
	for a in OS.get_cmdline_user_args():
		if a == "--skycam":
			_cam = "sky"
		elif a.begins_with("--allycam="):
			_cam = a.substr(10)
		elif a.begins_with("--allycamoff="):
			var q := a.substr(13).split("@")
			_cam_off = [Array(q[0].split_floats(",")), Array(q[1].split_floats(","))]
		elif a.begins_with("--allyheat="):
			var hv := a.substr(11).split_floats(",")
			_heat_hold = Vector2(hv[0], hv[1])
		elif a.begins_with("--allydown="):
			for e in a.substr(11).split(","):
				_downs.append([int(e.get_slice("@", 0)), float(e.get_slice("@", 1)) if e.contains("@") else 10.0])
	_tour = cfg.get("tour", [])
	for w in cfg.get("waves", []):
		_waves.append((w as Dictionary).duplicate())
	for o in cfg.get("orders", []):
		_orders.append(o)
	# No sortie chatter: the mission's scripted radio is skipped.
	m.radio.SCRIPT = []
	# The pilot stands beside the line, on foot, engines idle.
	var pp: Array = cfg.get("player", [])
	var p = m.player
	if pp.size() >= 2:
		p.pos = Vector3(float(pp[0]), 0.0, float(pp[1]))
		p.yaw = deg_to_rad(float(pp[2])) if pp.size() > 2 else 0.0
		p.yaw_target = p.yaw
	p.set_noe(false)
	p.vel = Vector3.ZERO
	p.pos.y = Terrain.height(p.pos.x, p.pos.z)
	p.grounded = true
	Game.origin = Vector3(p.pos.x, 0, p.pos.z)
	Game.world_root.position = -Game.origin
	RenderingServer.global_shader_parameter_set("origin_xz", Vector2(Game.origin.x, Game.origin.z))
	LogBatch.out("ALLIES showcase: %d vehicles in %d groups; camera %s" % [Game.allies.vehicles.size(), Game.allies.groups.size(), _cam if _cam != "" else "cockpit"])


func update(dt: float) -> void:
	t += dt
	var swarm: Swarm = Game.swarm
	_roll_dt += dt
	# Waves rolling in on the line (only the mass moves: the ones that broke off hunt). Host only
	# (clients get the formations' positions from it); every third tick (re-placing a formation's
	# fallen and broken-off is the expensive part).
	if not swarm.authority or Engine.get_physics_frames() % 3 != 0:
		_orders_tick()
		return
	var rdt := _roll_dt
	_roll_dt = 0.0
	for w in _waves:
		if t < float(w.get("at", 0.0)) or w.get("done", false):
			continue
		var fi := int(w.get("formation", 0))
		if fi >= swarm.blobs.size():
			continue
		var b: Dictionary = swarm.blobs[fi]
		var to := Allies.point(w.get("to"))
		var bp: Vector3 = b["pos"]
		var d := Vector3(to.x - bp.x, 0, to.z - bp.z)
		if d.length() < 30.0:
			w["done"] = true
			continue
		swarm.move_formation(b, bp + d.normalized() * minf(float(w.get("speed", 12.0)) * rdt, d.length()))
	_orders_tick()


func _orders_tick() -> void:
	var al: Allies = Game.allies
	if _heat_hold.x >= 0.0:
		for u in al.vehicles:
			if u.walker:
				u.walk_heat = _heat_hold
	for d in _downs:
		if t >= float(d[1]) and int(d[0]) < al.vehicles.size() and al.vehicles[int(d[0])].alive and al.authority:
			al._destroy(al.vehicles[int(d[0])], "test")
	if OS.get_cmdline_user_args().has("--prof") and t - _sum_t >= 10.0:
		_sum_t = t
		for gi in al.groups.size():
			var g: Dictionary = al.groups[gi]
			var c := Vector3.ZERO
			var n := 0
			for u in g["units"]:
				if u.alive:
					c += u.pos
					n += 1
			var ammo := ""  # (weapons with a magazine: the rounds left, unit by unit)
			for u in g["units"]:
				if not (u.ammo as PackedInt32Array).is_empty() and Array(u.ammo).max() >= 0:
					ammo += " " + str(Array(u.ammo))
			LogBatch.out("ALLYGROUP %.0f %s (%s): %d/%d alive, centre %s%s" % [t, g["name"], g["orders"], n, (g["units"] as Array).size(), (c / maxi(n, 1)).round(), (" ammo" + ammo) if ammo != "" else ""])
	for o in _orders:
		if not o.get("done", false) and t >= float(o.get("at", 0.0)):
			o["done"] = true
			Game.allies.order(o.get("group", ""), String(o.get("order", "hold")), o.get("target"))
			LogBatch.out("ALLIES %.1f order %s -> %s" % [t, o.get("group", ""), o.get("order", "")])


func _process(dt: float) -> void:
	if _cam == "" or m == null:
		return
	if not m.chase:
		m._toggle_chase()
	if not "--allyhud" in OS.get_cmdline_user_args():
		m.hud.visible = false
		m.comms.visible = false
	var cam: Camera3D = m.chase_cam
	var from := Vector3.INF
	var look := Vector3.INF
	var fov := 62.0
	var snap := false
	if _cam == "tour":
		var acc := 0.0
		var si := -1
		for i in _tour.size():
			acc += float(_tour[i].get("t", 6.0))
			if t < acc:
				si = i
				break
		if si < 0:
			si = _tour.size() - 1
		if si != _shot:
			_shot = si
			snap = true
			LogBatch.out("ALLIES %.1f shot %d: %s" % [t, si, _tour[si].get("name", _tour[si].get("kind", ""))])
		if si >= 0:
			var r := _frame(_tour[si])
			from = r[0]
			look = r[1]
			fov = r[2]
	elif _cam == "gallery":
		var types := ["mbt", "ifv", "spg", "howitzer", "mlrs", "truck", "jeep", "a6"]
		var ty: String = types[int(t / 3.0) % types.size()]
		var u = _unit(ty)
		if u != null:
			var r: float = u.radius
			var yb := Basis(Vector3.UP, u.yaw)
			from = u.pos + yb * Vector3(r * 1.7, r * 0.75, -r * 1.9)
			look = u.pos + Vector3(0, r * 0.3, 0)
			fov = 50.0
			snap = int(t / 3.0) != _shot
			_shot = int(t / 3.0)
	elif _cam == "sky":
		var r := _frame({"kind": "sky"})
		from = r[0]
		look = r[1]
		fov = r[2]
	else:
		var r := _frame({"kind": "chase", "unit": _cam, "off": _cam_off[0], "look": _cam_off[1]} if not _cam_off.is_empty() else {"kind": "chase", "unit": _cam})
		from = r[0]
		look = r[1]
		fov = r[2]
	if from == Vector3.INF:
		return
	if snap or _cam_pos == Vector3.INF:
		_cam_pos = from
		_cam_look = look
	else:
		var k := 1.0 - exp(-dt * 4.0)
		_cam_pos = _cam_pos.lerp(from, k)
		_cam_look = _cam_look.lerp(look, k)
	var g := Terrain.height(_cam_pos.x, _cam_pos.z) + 1.5
	if _cam_pos.y < g:
		_cam_pos.y = g
	cam.global_position = Game.to_render(_cam_pos)
	if _cam_look.distance_to(_cam_pos) > 0.5:
		cam.look_at(Game.to_render(_cam_look))
	cam.fov = fov


## [camera, look-at, fov] for a shot.
func _frame(s: Dictionary) -> Array:
	var fov := float(s.get("fov", 62.0))
	match String(s.get("kind", "chase")):
		"fixed":
			var a := _wp(s.get("from", [0, 50, 0]))
			var b := _wp(s.get("at", [0, 0, -100]))
			return [a, b, fov]
		"sky":
			# High behind the line's middle, looking out over it at what's coming.
			var c := Vector3.ZERO
			var n := 0
			for u in Game.allies.vehicles:
				if u.alive and u.type in ["mbt", "ifv"]:
					c += u.pos
					n += 1
			if n == 0:
				c = m.player.pos
			else:
				c /= n
			var threat: Vector3 = Game.allies._threat_point(c)
			var dir := Vector3(0, 0, -1)
			if threat != Vector3.INF:
				dir = Vector3(threat.x - c.x, 0, threat.z - c.z).normalized()
			var up := float(s.get("height", 150.0))
			return [c - dir * float(s.get("back", 230.0)) + Vector3(0, Terrain.height(c.x, c.z) + up, 0) - Vector3(0, c.y, 0),
				c + dir * float(s.get("ahead", 420.0)), fov]
		_:
			var u = _unit(String(s.get("unit", "mbt")))
			if u == null:
				return [Vector3.INF, Vector3.INF, fov]
			var yb := Basis(Vector3.UP, u.yaw)
			var sk := maxf(float(u.radius) / 4.6, 1.0) if not s.has("off") else 1.0  # (a big one, the A-6: the chase pulled back)
			var off := _v(s.get("off", [-7.0, 6.0, 22.0])) * sk
			var lk := _v(s.get("look", [0.0, 2.0, -25.0])) * sk
			return [u.pos + yb * off, u.pos + yb * lk, fov]


func _unit(spec: String):
	var type := spec.get_slice(":", 0)
	var n := int(spec.get_slice(":", 1)) if spec.contains(":") else 0
	var k := 0
	var last = null
	for u in Game.allies.vehicles:
		if u.type == type:
			last = u
			if k == n:
				return u
			k += 1
	return last


func _v(a) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2])) if a is Array and (a as Array).size() >= 3 else Vector3.ZERO


## A world point whose y is over the ground there.
func _wp(a) -> Vector3:
	var v := _v(a)
	return Vector3(v.x, Terrain.height(v.x, v.z) + v.y, v.z)
