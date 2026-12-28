class_name Battleship
extends Node3D
## A BATTLESHIP of the fleet (2026-10-18, the Developer: "add some battleships firing their main cannons at a beta
## filled shore"): the Blender model (tools/blender/battleship.py -> assets/naval/battleship/battleship.glb; the
## concept docs/art/concept/battleship-concept.png) with its guns working:
##   three triple 46 cm turrets (A, B forward, C aft) that train (yaw) and elevate on a target, fire (each barrel
##   recoils and runs out again), and hand their shells' muzzle positions and velocities to whoever flies them
##   (the bombardment: scripts/bombardment.gd); six twin secondary mounts that follow the same target.
## The surfaces are the TSF carrier's GPT-painted set, shared (the glTF carries no images: _materials()).
## Its frame: the origin at the waterline amidships, the bow toward -Z, starboard +X. number: the hull number (11..14).

signal fired(ship: Battleship, turret: int, shells: Array)  # shells: [{"pos": Vector3, "vel": Vector3}] world space

const GLB := "res://assets/naval/battleship/battleship.glb"
const TEX := "res://assets/naval/tsf_carrier/tex/"
const TURRETS := ["A", "B", "C"]
const YAW_RATE := 9.0  # deg/s the turrets train (quicker than the real 2-3: the trailer's pace)
const ELEV_RATE := 7.0  # deg/s
const ELEV_MAX := 45.0
const RECOIL := 1.6  # m a barrel slides back
const RECOIL_BACK := 0.08  # s to slam back
const RUN_OUT := 1.6  # s to run out again
const MUZZLE := 21.0  # m from the trunnion to the muzzle
const LOD_FAR := 1600.0

var number := 11
var turrets: Array = []  # per turret: {"node", "guns", "barrels", "rest", "yaw", "elev", "want_yaw", "want_elev", "kick": [s since each barrel fired]}
var secs: Array = []  # per secondary: {"node", "guns", "rest", "yaw", "elev"}
var radar: Node3D
var target := Vector3.INF  # world: what the guns are laid on
var tof := 7.0  # s: the shells' time of flight the guns are laid for
var g := 9.8 * 1.6  # the shells' gravity (a little heavy: snappier arcs on screen)
var snap_next := false  # the next frame puts every gun straight onto its lay (a scene that opens mid-action)
var silenced := false  # (crippled: scripts/fleet_damage.gd; her guns fall silent, the bombardment passes her by)
var dispersion := 0.005  # the barrels' scatter: rad off the bore, and the charge's spread (x 1.6) in speed

static var _mat_cache := {}
var _lod_near: Array = []  # (ZoomView.ship_lod)
var _lod_far: Array = []
var _lod_zoom := false


func _init(p_number := 11) -> void:
	number = p_number
	name = "Battleship_%d" % number


func _ready() -> void:
	var inst := (load(GLB) as PackedScene).instantiate() as Node3D
	add_child(inst)
	for t in TURRETS:
		var n := inst.find_child("Turret_" + t, true, false) as Node3D
		var guns := inst.find_child("Guns_" + t, true, false) as Node3D
		var barrels: Array = []
		for k in 3:
			barrels.append(inst.find_child("Barrel_%s%d" % [t, k + 1], true, false))
		turrets.append({"node": n, "guns": guns, "barrels": barrels, "rest": n.rotation.y, "yaw": 0.0, "elev": 0.0,
			"want_yaw": 0.0, "want_elev": 0.0, "kick": [99.0, 99.0, 99.0], "home": [barrels[0].position, barrels[1].position, barrels[2].position]})
	for k in 6:
		var n := inst.find_child("Sec_%d" % (k + 1), true, false) as Node3D
		var guns := inst.find_child("SecGuns_%d" % (k + 1), true, false) as Node3D
		secs.append({"node": n, "guns": guns, "rest": n.rotation.y, "yaw": 0.0, "elev": 0.0})
	radar = inst.find_child("Radar_1", true, false) as Node3D
	var lod := inst.find_child("Ship_LOD", true, false) as Node3D
	for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		_materials(mi)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi == lod or mi.get_parent() == lod:
			mi.visibility_range_begin = LOD_FAR
			mi.visibility_range_begin_margin = 60.0
			_lod_far.append(mi)
		else:
			mi.visibility_range_end = LOD_FAR
			_lod_near.append(mi)
			mi.visibility_range_end_margin = 60.0
			if mi.name == "Hull" or mi.get_parent().name == "Hull":
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


## Lay every gun on a world point for a time of flight (the shells' arc: CarrierLaunch-free maths, _solve).
func lay(world_target: Vector3, p_tof := 7.0) -> void:
	target = world_target
	tof = p_tof


## True once turret i is on its bearing and elevation (within a degree).
func laid(i: int) -> bool:
	var t: Dictionary = turrets[i]
	return absf(angle_difference(t["yaw"], t["want_yaw"])) < deg_to_rad(1.0) and absf(t["elev"] - t["want_elev"]) < deg_to_rad(1.0)


## Turret i would bear on the target (inside its arc: not across its own superstructure).
func bears(i: int) -> bool:
	if target == Vector3.INF:
		return false
	var t: Dictionary = turrets[i]
	var local := global_transform.affine_inverse() * (target + render_off(self))
	var bearing := atan2(-local.x, -local.z)  # 0 dead ahead, + to port
	var off := angle_difference(t["rest"], bearing)
	return absf(off) < deg_to_rad(150.0)


## Fire turret i (every barrel, staggered by `ripple` s): the recoil here; the shells go out by the fired signal.
func fire(i: int, ripple := 0.06) -> void:
	var t: Dictionary = turrets[i]
	var shells: Array = []
	var off := render_off(self)  # (a mission's floating origin: the shells fly in the world's absolute frame)
	for k in 3:
		var b: Node3D = t["barrels"][k]
		var muzzle := b.global_transform * Vector3(0, 0, -MUZZLE) - off
		var dir := -b.global_transform.basis.z.normalized()
		var v := _solve(muzzle, target, tof)
		# The shell leaves along the barrel at the solved speed (the barrel is laid on the solution already), with
		# the gun's scatter: a fall of shot, not one hole.
		var j := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * dispersion
		var sv := (dir + j).normalized() * v.length() * (1.0 + randf_range(-1.6, 1.6) * dispersion)
		shells.append({"pos": muzzle, "vel": sv, "dir": dir, "delay": ripple * k, "barrel": b})
		t["kick"][k] = -ripple * k
	fired.emit(self, i, shells)


func _process(dt: float) -> void:
	_lod_zoom = ZoomView.ship_lod(self, _lod_near, _lod_far, LOD_FAR, _lod_zoom)
	if radar != null:
		radar.rotation.y += dt * 1.1
	var inv := global_transform.affine_inverse()
	var off := render_off(self)
	for i in turrets.size():
		var t: Dictionary = turrets[i]
		if target != Vector3.INF:
			var piv: Node3D = t["node"]
			var guns: Node3D = t["guns"]
			var origin := guns.global_position - off
			var v := _solve(origin, target, tof)
			var lv := inv.basis * v
			var bearing := atan2(-lv.x, -lv.z)
			t["want_yaw"] = clampf(angle_difference(t["rest"], bearing), -deg_to_rad(150.0), deg_to_rad(150.0))
			t["want_elev"] = clampf(atan2(lv.y, Vector2(lv.x, lv.z).length()), deg_to_rad(-2.0), deg_to_rad(ELEV_MAX))
		if snap_next:
			t["yaw"] = t["want_yaw"]
			t["elev"] = t["want_elev"]
		t["yaw"] = _slew(t["yaw"], t["want_yaw"], deg_to_rad(YAW_RATE) * dt)
		t["elev"] = move_toward(t["elev"], t["want_elev"], deg_to_rad(ELEV_RATE) * dt)
		(t["node"] as Node3D).rotation.y = t["rest"] + t["yaw"]
		(t["guns"] as Node3D).rotation.x = t["elev"]
		# Recoil: slam back, then run out (the hydraulic return), per barrel.
		for k in 3:
			var kick: float = t["kick"][k] + dt
			t["kick"][k] = kick
			var s := 0.0
			if kick >= 0.0:
				s = clampf(kick / RECOIL_BACK, 0.0, 1.0) if kick < RECOIL_BACK else 1.0 - MechModel.servo_ease(clampf((kick - RECOIL_BACK - 0.25) / RUN_OUT, 0.0, 1.0))
			(t["barrels"][k] as Node3D).position = (t["home"][k] as Vector3) + Vector3(0, 0, RECOIL * s)
	# The secondaries follow the target too (they don't fire here: the main battery's show).
	var snap := snap_next
	snap_next = false
	for sdict: Dictionary in secs:
		if target == Vector3.INF:
			break
		var n: Node3D = sdict["node"]
		var lp := inv * (target + off)
		var np := inv * n.global_position
		var d := lp - np
		var want := clampf(angle_difference(sdict["rest"], atan2(-d.x, -d.z)), -deg_to_rad(120.0), deg_to_rad(120.0))
		sdict["yaw"] = want if snap else _slew(sdict["yaw"], want, deg_to_rad(15.0) * dt)
		n.rotation.y = sdict["rest"] + sdict["yaw"]
		sdict["elev"] = move_toward(sdict["elev"], deg_to_rad(18.0), deg_to_rad(10.0) * dt)
		(sdict["guns"] as Node3D).rotation.x = sdict["elev"]


## Render space minus the absolute world (a mission's floating origin, Game.origin): the world root's own offset
## when n is under it, else nothing. target and the shells are ABSOLUTE world; the nodes' globals are render space.
static func render_off(n: Node) -> Vector3:
	var wr = Game.world_root
	if wr != null and is_instance_valid(wr) and (wr as Node).is_ancestor_of(n):
		return (wr as Node3D).global_position
	return Vector3.ZERO


func _slew(a: float, b: float, step: float) -> float:
	var d := angle_difference(a, b)
	return a + clampf(d, -step, step)


## The launch velocity that carries a shell from a to b in t seconds under g.
func _solve(a: Vector3, b: Vector3, t: float) -> Vector3:
	var d := b - a
	return Vector3(d.x / t, d.y / t + 0.5 * g * t, d.z / t)


## The carrier's texture set onto this ship's materials, by name (bship_<name>), shared between all the ships.
func _materials(mi: MeshInstance3D) -> void:
	if mi.mesh == null:
		return
	for s in mi.mesh.get_surface_count():
		var m := mi.mesh.surface_get_material(s)
		if m == null:
			continue
		var nm := String(m.resource_name).trim_prefix("bship_")
		var key := nm
		if nm == "marks" and mi.name.begins_with("HullNumber"):
			key = "number%d" % number
		if not _mat_cache.has(key):
			_mat_cache[key] = _make(nm, key)
		mi.set_surface_override_material(s, _mat_cache[key])


static func _make(nm: String, key: String) -> Material:
	var files := {"hull": "hull", "hfloor": "hangar_floor", "grey": "grey", "dark": "dark", "deck": "deck"}
	if files.has(nm):
		var f: String = files[nm]
		var sm := ShaderMaterial.new()
		sm.shader = preload("res://shaders/carrier_surface.gdshader")
		sm.set_shader_parameter("albedo_tex", load(TEX + f + ".png"))
		sm.set_shader_parameter("normal_tex", load(TEX + f + "_n.png"))
		sm.set_shader_parameter("macro_tex", load(TEX + "ripple.png"))
		sm.set_shader_parameter("macro_k", 0.16)
		sm.set_shader_parameter("rough", 0.82)
		return sm
	var m := StandardMaterial3D.new()
	if nm == "lights":
		m.albedo_texture = load(TEX + "lights.png")
		m.emission_enabled = true
		m.emission_texture = m.albedo_texture
		m.emission_energy_multiplier = 3.0
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	elif nm == "marks":
		m.albedo_texture = load("res://assets/naval/battleship/tex/marks.png")
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.5
		m.roughness = 0.9
		if key.begins_with("number"):
			m.uv1_offset = Vector3(0.25 * clampi(int(key.substr(6)) - 11, 0, 3), 0.0, 0.0)  # (the atlas' cells 0..3: 11..14)
	return m
