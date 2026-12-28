class_name Destroyer
extends Node3D
## An escort DESTROYER of the fleet (OPERATION: BEACHHEAD scenery): the Blender model (tools/blender/destroyer.py ->
## assets/naval/destroyer/destroyer.glb), ~140 m, the same fleet paint as the Battleship (its materials and texture
## cache are reused: Battleship._make). Scenery only: the radar spins and the hull idles in a slow bob and roll.
## Frame: origin at the waterline amidships, bow toward -Z. Nodes: Hull, Turret_A / Guns_A (static unless a caller
## trains them: yaw about y / elevation about x), Radar_1, HullNumber, Ship_LOD.

const GLB := "res://assets/naval/destroyer/destroyer.glb"
const LOD_FAR := 1200.0
const BOB := 0.25  # m
const ROLL := 0.012  # rad

var number := 101
var radar: Node3D
var turret: Node3D  # Turret_A: a caller may yaw it (rotation.y)
var guns: Node3D  # Guns_A: elevation (rotation.x)
var _t := 0.0
var _phase := 0.0
var _inst: Node3D


func _init(p_number := 101) -> void:
	number = p_number
	name = "Destroyer_%d" % number
	_phase = float(number % 17) * 0.7


func _ready() -> void:
	_inst = (load(GLB) as PackedScene).instantiate() as Node3D
	add_child(_inst)
	radar = _inst.find_child("Radar_1", true, false) as Node3D
	turret = _inst.find_child("Turret_A", true, false) as Node3D
	guns = _inst.find_child("Guns_A", true, false) as Node3D
	var lod := _inst.find_child("Ship_LOD", true, false) as Node3D
	for mi: MeshInstance3D in _inst.find_children("*", "MeshInstance3D", true, false):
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
			if mi.name == "Hull":
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_t = _phase


var _lod_near: Array = []  # (ZoomView.ship_lod)
var _lod_far: Array = []
var _lod_zoom := false


func _process(dt: float) -> void:
	_lod_zoom = ZoomView.ship_lod(self, _lod_near, _lod_far, LOD_FAR, _lod_zoom)
	_t += dt
	if radar != null:
		radar.rotation.y += dt * 1.4
	_inst.position.y = sin(_t * 0.6) * BOB
	_inst.rotation.z = sin(_t * 0.45 + 1.0) * ROLL


## The battleship's texture set onto this ship's materials, by name (bship_<name>), through its static helpers.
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
		if not Battleship._mat_cache.has(key):
			Battleship._mat_cache[key] = Battleship._make(nm, key)
		mi.set_surface_override_material(s, Battleship._mat_cache[key])
