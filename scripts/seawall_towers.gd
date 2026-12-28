class_name SeawallTowers
extends Node3D
## THE SEAWALL's mountain installations (the Developer 2026-11-04: "add in defences like mountain gun batteries, radar
## toweres and comm towers etc, laser class can fire on these as per lore (they target advanced tech)", "as long as its
## LOS"): the zone's "defences" "ridge" sites (data/zones/seawall.json), each one of
##   battery   a gun pit with a twin-barrelled turret (tools/blender/seawall_towers.py) on a ridge shoulder, firing long
##             range on the BETA on the beach (the wall guns' rule, SeawallSite._guns_tick: a heavy shell at the nearest
##             active one every GUN_EVERY s, Swarm.splash_hit; its streak, flash and burst in the defences' fx);
##   radar     a lattice mast on a concrete hut, the air-search reflector turning on top (on a crest);
##   comm      a 64 m banded relay mast with its microwave drums (on a crest).
## Placed on the ground at load (Terrain.height; a crest site moved to the highest point within CREST_R, so it stands
## against the sky from the beach), one MultiMesh a part a kind (a few draws for the lot).
##
## THE LASER-CLASS ON THEM (lore: the BETA go for advanced technology): a LaserNet tech source (LaserNet.tech_srcs:
## tech_n / tech_ok / tech_top / tech_base / tech_hit): LaserNet's tech tick decides who's seen and fires (its sight
## line, its rate); each beam here is one hit; HITS of them and the site is gone: a mast falls over and is gone, a
## battery's turret is knocked askew and burns; fire and a smoke column where it stood. The host's; the clients follow
## ("ridge" fx). --tech-log: every hit.

const BATTERY := "res://assets/seawall/ridge_battery.glb"  # (loaded as the sites are built, not on every map: perf 2026-12-24)
const BATTERY_GUN := "res://assets/seawall/ridge_battery_gun.glb"
const RADAR := "res://assets/seawall/radar_tower.glb"
const RADAR_DISH := "res://assets/seawall/radar_dish.glb"
const COMM := "res://assets/seawall/comm_tower.glb"
const RADAR_AXIS := 37.0  # (tools/blender/seawall_towers.py: the dish's axis over the ground)
const K_BATTERY := 0
const K_RADAR := 1
const K_COMM := 2
const CODES := {"battery": K_BATTERY, "radar": K_RADAR, "comm": K_COMM}
const NAMES := ["gun battery", "radar", "relay tower"]
const HITS := [3, 2, 2]  # Laser-class beams to destroy one
const TOPS := [8.5, 43.0, 76.0]  # its top over its foot (the sight line has to clear the ground to here)
const CREST_R := 100.0
const FLAT_R := 200.0
const DISH_SPIN := 0.55  # rad/s (one turn in ~11 s)
const FALL_S := 3.2
const GUN_EVERY := Vector2(9.0, 15.0)
const GUN_R := 3800.0  # (round the beach's middle on its side: the whole half of the beach)
const GUN_SPLASH := 12.0
const GUN_DMG := 28.0
const GUN_SCATTER := 45.0
const GUN_SLEW := 0.35  # rad/s
const SHELL_V := 850.0

static var current: SeawallTowers = null

var kind := PackedByteArray()
var foot := PackedVector3Array()  # the ground at its middle (the footing's top)
var hp := PackedInt32Array()
var alive := PackedByteArray()
var sname := PackedStringArray()  # "the radar on the east ridge"
var inst := PackedInt32Array()  # its instance in its kind's MultiMeshes
var _xf: Array[Transform3D] = []
var _fall := PackedFloat32Array()  # s since it fell (-1 standing)
var _fall_ax := PackedVector3Array()  # the axis it falls about (site frame)
var _parts: Array = [[], [], []]  # by kind: [MultiMesh, local Transform3D, role] (role 0 fixed, 1 falls, 2 the gun, 3 the dish)
var _n := PackedInt32Array([0, 0, 0])
var _sites_of: Array = [[], [], []]  # by kind: site indices in instance order
var _gun_yaw := PackedFloat32Array()
var _gun_want := PackedFloat32Array()
var _gun_t := PackedFloat32Array()
var _gun_at := PackedVector3Array()  # the target it's laying on (_gun_has)
var _gun_has := PackedByteArray()
var _dish_a := 0.0
var _smoke_t := PackedFloat32Array()
var _fx  # the defences' fire (DefenceFx): Game.defences' own, else ours
var _log := "--tech-log" in OS.get_cmdline_user_args()
var lost := 0
## A zone's "defences" "ridge_front": [dx, dz] (THE SAKAIGAWA LINE, the Developer 2026-11-27: "more fortifications, gun
## emplacements, radar towers etc really sell the front line aesthetic"): the sites face that way and each battery fires on the
## BETA within GUN_R of the point "ridge_reach" m out that way from itself. Without it: THE SEAWALL's beach, as ever.
var _front := Vector2.ZERO
var _reach := 3000.0


static func attach(props: Node3D) -> void:
	var dfn = Terrain.zone_data.get("defences", {})
	if not dfn is Dictionary or (dfn.get("ridge", []) as Array).is_empty() or "--no-ridges" in OS.get_cmdline_user_args():
		return  # (--no-ridges: none, tests: a before / after)
	var s := SeawallTowers.new()
	s.name = "SeawallTowers"
	props.add_child(s)
	var rf = dfn.get("ridge_front")
	if rf is Array and (rf as Array).size() >= 2 and Vector2(float(rf[0]), float(rf[1])).length() > 0.1:
		s._front = Vector2(float(rf[0]), float(rf[1])).normalized()
		s._reach = float(dfn.get("ridge_reach", 3000.0))
	s._build(dfn["ridge"], props)


func _ready() -> void:
	current = self
	LaserNet.tech_srcs.append(self)
	Net.fx.connect(_on_fx)


func _exit_tree() -> void:
	LaserNet.tech_srcs.erase(self)
	if current == self:
		current = null


func _build(list: Array, props: Node3D) -> void:
	var scenes := [[load(BATTERY), 0], [load(BATTERY_GUN), 2], [load(RADAR), -1], [load(RADAR_DISH), 3], [load(COMM), -1]]
	var kinds := [K_BATTERY, K_BATTERY, K_RADAR, K_RADAR, K_COMM]
	for q in list:
		var k := int(CODES.get(String(Swarm.bkind_or(q, "")), -1))
		if k < 0:
			continue
		var at := Vector2(float(q["at"][0]), float(q["at"][1]))
		var r := 17.0 if k == K_BATTERY else 12.0
		# ("placed": the site is already where it goes, on its levelled pad (a "ridge <kind> pad" flatten in the zone,
		# the Developer 2026-11-04: they stood on bare concrete footings on the slopes); else found as before)
		if not bool(q.get("placed", false)):
			at = _flat(at, r) if k == K_BATTERY else _crest(at)
		var rim := _rim(at, r)
		var y := maxf(rim.x, rim.z - 1.5) - (1.5 if k == K_BATTERY else 0.4)  # (the footing's top: its rim's lowest, or a little under its mean on a slope, sunk into the pad (a battery dug in 1.5 m); the concrete runs 12 m down into it)
		var o3 := Vector3(at.x, y, at.y)
		# (facing: a battery to the beach's middle, a tower's hut to the sea side)
		var to := Vector2(0.0, -10300.0) - at if _front == Vector2.ZERO else _front
		var yaw := atan2(-to.x, -to.y)  # (the model's -z toward `to`)
		var i := kind.size()
		kind.append(k)
		foot.append(o3)
		hp.append(HITS[k])
		alive.append(1)
		var side := "east" if at.x > 0.0 else "west"
		sname.append("the %s on the %s ridge" % [NAMES[k], side] if _front == Vector2.ZERO else "the %s behind the line" % NAMES[k])
		inst.append(_n[k])
		_n[k] += 1
		_sites_of[k].append(i)
		_xf.append(Transform3D(Basis(Vector3.UP, yaw), o3))
		_fall.append(-1.0)
		var ax := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)).normalized()
		_fall_ax.append(ax if ax.length() > 0.1 else Vector3.RIGHT)
		_gun_yaw.append(0.0)
		_gun_want.append(0.0)
		_gun_t.append(randf_range(2.0, GUN_EVERY.y))
		_gun_at.append(Vector3.ZERO)
		_gun_has.append(0)
		_smoke_t.append(-1.0)
		if "solids" in props:
			var e := 17.0 if k == K_BATTERY else 8.0
			var h: float = 4.0 if k == K_BATTERY else float(TOPS[k]) * 0.5
			props.solids.append(AABB(Vector3(at.x - e, y - 2.0, at.y - e), Vector3(e * 2.0, h + 2.0, e * 2.0)))
	for si in scenes.size():
		var k: int = kinds[si]
		if _n[k] == 0:
			continue
		var sc: Node = (scenes[si][0] as PackedScene).instantiate()
		for n in sc.find_children("*", "MeshInstance3D", true, false):
			var mesh: Mesh = (n as MeshInstance3D).mesh
			_materials(mesh)
			var role: int = scenes[si][1]
			if role < 0:
				# (the towers: the concrete stays when it falls, the steel goes)
				var mat := mesh.surface_get_material(0)
				role = 0 if mat is BaseMaterial3D and (mat as BaseMaterial3D).albedo_texture != null else 1
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = mesh
			mm.instance_count = _n[k]
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm
			add_child(mi)
			_parts[k].append([mm, (n as Node3D).transform, role])
		sc.free()
	for i in kind.size():
		_place(i)
	LogBatch.out("SEAWALL: the ridges: %d gun batteries, %d radars, %d relay towers" % [_n[K_BATTERY], _n[K_RADAR], _n[K_COMM]])
	if _log:
		for i in kind.size():
			LogBatch.out("SEAWALL:   %s at (%.0f, %.0f, %.0f)" % [sname[i], foot[i].x, foot[i].y, foot[i].z])


## The kit's materials as meant (once a mesh): the steel's colours are its vertex colours (the importer leaves them
## off the albedo), the concrete's texture a shade darker (weathered: the kit's own is the wall's light new pour).
func _materials(mesh: Mesh) -> void:
	if mesh.has_meta("sw_mats"):
		return
	mesh.set_meta("sw_mats", true)
	for si in mesh.get_surface_count():
		var mat := mesh.surface_get_material(si)
		if not mat is BaseMaterial3D:
			continue
		var m2 := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
		if m2.albedo_texture != null:
			m2.albedo_color = Color(0.74, 0.73, 0.7)
		else:
			m2.vertex_color_use_as_albedo = true
			m2.vertex_color_is_srgb = false
			PropDetail.std(m2, "vehicle", 3.0)  # (GPT's painted steel, the colours as they were)
		(mesh as ArrayMesh).surface_set_material(si, m2)


## The rim's ground round p at radius r: (lowest, highest, mean).
func _rim(p: Vector2, r: float) -> Vector3:
	var lo := INF
	var hi := -INF
	var sum := Terrain.height(p.x, p.y)
	for a in 8:
		var o := Vector2(cos(a * PI / 4.0), sin(a * PI / 4.0)) * r
		var h := Terrain.height(p.x + o.x, p.y + o.y)
		lo = minf(lo, h)
		hi = maxf(hi, h)
		sum += h
	return Vector3(lo, hi, sum / 9.0)


## The levellest ground within FLAT_R of p (25 m steps; nearer wins a tie): a gun pit on the shoulder, not buried in it.
func _flat(p: Vector2, r: float) -> Vector2:
	var best := p
	var bs := INF
	for dz in range(-8, 9):
		for dx in range(-8, 9):
			var q := p + Vector2(dx, dz) * (FLAT_R / 8.0)
			var rim := _rim(q, r)
			var sc := rim.y - rim.x + q.distance_to(p) * 0.01
			if sc < bs:
				bs = sc
				best = q
	return best


## The highest ground within CREST_R of p (25 m steps): a mast on the crest, against the sky.
func _crest(p: Vector2) -> Vector2:
	var best := p
	var bh := Terrain.height(p.x, p.y)
	for dz in range(-4, 5):
		for dx in range(-4, 5):
			var q := p + Vector2(dx, dz) * (CREST_R / 4.0)
			var h := Terrain.height(q.x, q.y)
			if h > bh:
				bh = h
				best = q
	return best


## Site i's instances in its kind's MultiMeshes, as it stands (or falls) now.
func _place(i: int) -> void:
	var k := kind[i]
	var xf := _xf[i]
	var fall := Transform3D.IDENTITY
	var gone := false
	if _fall[i] >= 0.0:
		var t := clampf(_fall[i] / FALL_S, 0.0, 1.0)
		if k == K_BATTERY:
			fall = Transform3D(Basis(Vector3.RIGHT, -0.22).rotated(Vector3.UP, 0.4), Vector3(0.0, -1.2, 0.0))
		else:
			# (a mast topples about its foot, faster as it goes, and sinks into the ground at the end)
			fall = Transform3D(Basis(_fall_ax[i], t * t * 1.5), Vector3(0.0, -maxf(t - 0.75, 0.0) * 40.0, 0.0))
			gone = t >= 1.0
	for p in _parts[k]:
		var mm: MultiMesh = p[0]
		var local: Transform3D = p[1]
		var role: int = p[2]
		var w: Transform3D
		match role:
			0:
				w = xf * local
			1:
				w = xf * fall * local
			2:
				w = xf * fall * Transform3D(Basis(Vector3.UP, _gun_yaw[i]), Vector3(0.0, 0.3, 0.0)) * local
			_:
				w = xf * fall * Transform3D(Basis(Vector3.UP, _dish_a), Vector3(0.0, RADAR_AXIS, 0.0)) * local
		if gone and role != 0:
			w = Transform3D(Basis.from_scale(Vector3.ZERO), xf.origin)
		mm.set_instance_transform(inst[i], w)


func _process(dt: float) -> void:
	if _fx == null:
		# (the defences' own fire when the zone's line is built, after the props: else one of ours)
		if Game.defences != null and is_instance_valid(Game.defences) and Game.defences.get("fx") != null:
			_fx = Game.defences.fx
		else:
			_fx = preload("res://scripts/defence_fx.gd").new()
			add_child(_fx)
	_dish_a = wrapf(_dish_a + DISH_SPIN * dt, 0.0, TAU)
	for i in kind.size():
		var k := kind[i]
		if _fall[i] >= 0.0:
			if _fall[i] <= FALL_S:
				_fall[i] += dt
				_place(i)
			_smoke_tick(i, dt)
			continue
		if k == K_RADAR:
			_place(i)
		elif k == K_BATTERY:
			var d := angle_difference(_gun_yaw[i], _gun_want[i])
			if absf(d) > 0.001:
				_gun_yaw[i] += clampf(d, -GUN_SLEW * dt, GUN_SLEW * dt)
				_place(i)
			if Net.is_host():
				_gun_tick(i, dt)


## A battery's fire (the host's: the shells' damage; every machine draws the streak and the burst: "ridgegun" fx). It
## picks its target, lays the turret on it (GUN_SLEW), then fires.
func _gun_tick(i: int, dt: float) -> void:
	if _gun_has[i] != 0:
		if absf(angle_difference(_gun_yaw[i], _gun_want[i])) > 0.03:
			return
		_gun_has[i] = 0
		var at := _gun_at[i]
		var fly := _shot_fx(i, at)
		get_tree().create_timer(fly).timeout.connect(func() -> void:
			if Game.swarm != null:
				Game.swarm.splash_hit(at, GUN_SPLASH, GUN_DMG))
		if Net.online():
			Net.send_fx("ridgegun", Vector3(i, 0.0, 0.0), at)
		return
	_gun_t[i] -= dt
	if _gun_t[i] > 0.0 or Game.swarm == null:
		return
	_gun_t[i] = randf_range(GUN_EVERY.x, GUN_EVERY.y)
	var o := foot[i]
	var c: Dictionary = Game.swarm.nearest_active(Vector3(signf(o.x) * 3200.0, 0.0, -10300.0) if _front == Vector2.ZERO else Vector3(o.x + _front.x * _reach, 0.0, o.z + _front.y * _reach), GUN_R)
	if c.is_empty():
		return
	var at: Vector3 = Swarm.bpos(c)
	at += Vector3(randf_range(-GUN_SCATTER, GUN_SCATTER), 0.0, randf_range(-GUN_SCATTER, GUN_SCATTER))
	at.y = Terrain.height(at.x, at.z)
	_aim(i, at)
	_gun_at[i] = at
	_gun_has[i] = 1


func _aim(i: int, at: Vector3) -> void:
	var l := _xf[i].affine_inverse() * at
	_gun_want[i] = atan2(-l.x, -l.z)


## The shot drawn: the muzzle flash, the shell's streak, the burst where it lands, the boom near the pilot. Its flight time.
func _shot_fx(i: int, at: Vector3) -> float:
	var mz := _xf[i] * (Basis(Vector3.UP, _gun_yaw[i]) * Vector3(0.0, 4.3, -29.0) + Vector3(0.0, 0.3, 0.0))
	if _fx == null:
		return 1.0
	_fx.flash(mz, 4.0, 12.0, 0.18, Color(1.0, 0.8, 0.45, 1.0))
	_fx.smoke(mz, 4.0, 16.0, 3.0, Color(0.6, 0.58, 0.55, 0.5))
	var fly: float = _fx.tracer(mz, at, SHELL_V, 40.0, Color(1.0, 0.75, 0.4, 1.0))
	_fx.explosion(at, 14.0, fly)
	var pl = Game.player
	if pl != null and is_instance_valid(pl):
		var sc = get_tree().current_scene
		var d := Vector2((pl.pos as Vector3).x - mz.x, (pl.pos as Vector3).z - mz.z).length()
		if d < 2500.0 and sc != null and sc.get("sfx") != null:
			if Game.gun_audio != null:
				Game.gun_audio.play(5, "ally_howitzer", 6.0, mz, 700.0)  # ("def_heavy" isn't a Sfx sound: these fired silently)
	return fly


func _smoke_tick(i: int, dt: float) -> void:
	# (the wreck burns: a smoke column for a minute, a puff every second and a half, born on the defences' fx)
	if _smoke_t[i] < 0.0 or _smoke_t[i] > 60.0 or _fx == null:
		return
	var was := _smoke_t[i]
	_smoke_t[i] += dt
	if floori(was / 1.5) != floori(_smoke_t[i] / 1.5):
		var o := foot[i] + Vector3(randf_range(-6.0, 6.0), 4.0, randf_range(-6.0, 6.0))
		_fx.smoke(o, 8.0, 40.0, 9.0, Color(0.12, 0.11, 0.1, 0.65))
		if randf() < 0.5:
			_fx.flash(o, 3.0, 7.0, 0.5, Color(1.0, 0.5, 0.15, 0.7))


# --- LaserNet's tech source -------------------------------------------------------------------------------------

func tech_n() -> int:
	return kind.size()


func tech_ok(k: int) -> bool:
	return alive[k] != 0


func tech_top(k: int) -> Vector3:
	return foot[k] + Vector3(0.0, TOPS[kind[k]], 0.0)


func tech_base(k: int) -> float:
	return foot[k].y


## A Laser-class beam on site k (the host's, LaserNet._tech_tick): a hit; at 0 it's destroyed.
func tech_hit(k: int, _eye: Vector3, at: Vector3) -> void:
	if not Net.is_host() or alive[k] == 0:
		return
	hp[k] -= 1
	_hit_fx(k, at)
	if _log:
		LogBatch.out("TECH %s hit by a Laser-class (%d left)" % [sname[k], hp[k]])
	if hp[k] <= 0:
		_destroy(k)
	if Net.online():
		Net.send_fx("ridge", Vector3(k, hp[k], 0.0), at)


func _hit_fx(k: int, at: Vector3) -> void:
	if _fx == null:
		return
	_fx.flash(at, 3.0, 9.0, 0.35, Color(1.0, 0.6, 0.25, 1.0))
	_fx.smoke(at, 3.0, 14.0, 4.0, Color(0.3, 0.28, 0.25, 0.6))


func _destroy(k: int) -> void:
	if alive[k] == 0:
		return
	alive[k] = 0
	hp[k] = 0
	lost += 1
	_fall[k] = 0.0
	_smoke_t[k] = 0.0
	if _fx != null:
		var top := tech_top(k)
		_fx.explosion(foot[k] + Vector3(0.0, 3.0, 0.0), 16.0)
		_fx.explosion(foot[k].lerp(top, 0.6), 10.0, 0.25)
	LogBatch.out("SEAWALL: the Laser-class burn out %s (%d of %d installations lost)" % [sname[k], lost, kind.size()])
	var ws: SeawallSite = SeawallSite.current
	if ws != null and kind[k] == K_BATTERY:
		ws._lines("ridge_battery", ["st_sw_bat_lost", "st_sw_cp_silent"])  # (the wall's radio: the first ridge battery lost)


func _on_fx(fk: String, a: Vector3, b: Vector3) -> void:
	if Net.is_host():
		return
	var i := int(a.x)
	if i < 0 or i >= kind.size():
		return
	if fk == "ridgegun":
		_aim(i, b)
		_gun_yaw[i] = _gun_want[i]
		_place(i)
		_shot_fx(i, b)
		return
	if fk != "ridge" or alive[i] == 0:
		return
	hp[i] = int(a.y)
	_hit_fx(i, b)
	if hp[i] <= 0:
		_destroy(i)
