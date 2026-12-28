class_name A10Rack
extends Node3D
## THE A-10's RELOADING STAND (the Developer 2026-11-08: "reaching forward to a reloading area to grab another drum"; "it wouldn't
## carry a spare, it's just if it's near a reloading frame"): a steel stand holding four plain drums at the A-10's hands' height
## (tools/blender/a10_drum_rack.py; its arms never reach lower than ~13 m). An A-10 standing at its +z side (stand_spot, facing -z)
## with a rotary low changes that drum here (A10Reload; Allies._mech_reload). Placed by an A-10 group's "a10_rack": true (one in front
## of each machine, at spawn: host and clients alike); the convoy's reloading frame puts one beside its bays for the A-10s it serves
## (Resupply._a10_stand: THE SEAWALL's Thunderbolts), the trucks restocking it.

const GLB := "res://assets/tsf/a10/a10_drum_rack.glb"
const DRUM_X := [-6.4, -3.3, 3.3, 6.4]  # (a10_drum_rack.py: two each side, the A-10's left hand the -x pair)
const DRUM_Y := 16.22  # the drums' middle (a10_drum_rack.py prints it)
const DRUM_L := 5.47
const DRUM_R := 1.47
const STAND_Z := 6.2  # m: the A-10's feet this far off the stand's middle (its +z), facing -z
const NEAR := 14.0  # m from the stand spot it counts as at the stand
## THE A-10 is the kitbash from 2026-11-15 (MechModel.is_a10, "a10k"): its drums are 0.824 of the old build's (a10k_kitbash.py PAD_K
## 0.792 x 17.8/17.1) and its hands lower, so the whole stand (its drums too) is built at that scale; the numbers above stay the old
## build's, in the stand's own frame
const SCALE := 0.824

static var all: Array = []
static var _meshes := {}

var drums: Array[MeshInstance3D] = []
var abs_pos := Vector3.ZERO  # (absolute: it sits under Allies, in world_root)
var yaw := 0.0


static func meshes() -> Dictionary:
	if _meshes.is_empty() and ResourceLoader.exists(GLB):
		var root := (load(GLB) as PackedScene).instantiate()
		for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			_meshes[String(mi.name)] = mi.mesh
		root.free()
	return _meshes


## A stand with its middle at `at` (absolute, on the ground) whose A-10 faces `face` (Allies' yaw: 0 faces -z).
static func make(at: Vector3, face: float) -> A10Rack:
	var r := A10Rack.new()
	r.abs_pos = at
	r.yaw = face
	r.position = at
	r.basis = Basis(Vector3.UP, face).scaled(Vector3.ONE * SCALE)
	var ms := meshes()
	if ms.has("rack"):
		var mi := MeshInstance3D.new()
		mi.mesh = ms["rack"]
		mi.visibility_range_end = 2500.0
		r.add_child(mi)
	for x: float in DRUM_X:
		var d := MeshInstance3D.new()
		d.mesh = ms.get("drum")
		d.position = Vector3(x, DRUM_Y, 0.0)
		d.visibility_range_end = 2500.0
		d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		r.add_child(d)
		r.drums.append(d)
	all.append(r)
	return r


func _exit_tree() -> void:
	all.erase(self)


## Where its A-10 stands (absolute).
func stand_spot() -> Vector3:
	var p := abs_pos + Basis(Vector3.UP, yaw) * Vector3(0.0, 0.0, STAND_Z * SCALE)
	p.y = Terrain.height(p.x, p.z)
	return p


## The drum slot side i's hand takes next (0 left, 1 right; the inner one first), or -1: none left that side.
func slot_for(i: int) -> int:
	for k in ([1, 0] if i == 0 else [2, 3]):
		if drums[k].visible:
			return k
	return -1


## Its drums all back (the convoy's crews filled it: Resupply, the drums off the trucks).
func restock() -> void:
	for d in drums:
		d.visible = true


func has_drum(i: int) -> bool:
	return slot_for(i) >= 0


## The stand nearest `p` (absolute) whose stand spot is within NEAR, or null.
static func near(p: Vector3) -> A10Rack:
	var best: A10Rack = null
	var bd := NEAR
	for r: A10Rack in all:
		if not is_instance_valid(r):
			continue
		var d := Vector2(r.stand_spot().x - p.x, r.stand_spot().z - p.z).length()
		if d < bd:
			bd = d
			best = r
	return best
