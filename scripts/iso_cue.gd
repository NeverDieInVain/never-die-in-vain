class_name IsoCue
extends Node3D
## A POOL CUE in a lobby pilot's hands (2026-12-01 report "the pushing against the pooltable looks wrong, is there a
## simple lean you can use with a pool cue"): a 1.45 m cue, its butt in the right hand, laid along the way she faces
## and tipped down to the table, followed each frame (the hand's bone, any rig: a set 4 pilot's or the old chibi's).
## IsoLife gives the shooter one for her shot (IsoCue.hold / IsoCue.drop) over SHOT_CLIP, both arms out over the table.

const SHOT_CLIP := "ual2/Bow_Aim_Down"  # (bent at the waist, both hands forward and low: a cue lined up)
const LEN := 1.45
const BACK := 0.35  # m of the cue behind the hand
const TIP_DOWN := 14.0  # degrees below level
const HANDS := ["hand_r", "Hand_R", "RightHand", "mixamorig_RightHand", "hand.R"]

var _sk: Skeleton3D
var _bone := -1
var _who: Node3D
var _mesh: MeshInstance3D


static func hold(w: Node3D) -> void:
	if w == null or w.get_node_or_null("IsoCue") != null:
		return
	var c := IsoCue.new()
	c.name = "IsoCue"
	c._who = w
	w.add_child(c)


static func drop(w: Node3D) -> void:
	var c := w.get_node_or_null("IsoCue") if w != null else null
	if c != null:
		c.queue_free()


func _ready() -> void:
	top_level = true
	for s: Skeleton3D in _who.find_children("*", "Skeleton3D", true, false):
		for n in HANDS:
			var b := s.find_bone(n)
			if b >= 0:
				_sk = s
				_bone = b
				break
		if _sk != null:
			break
	var m := CylinderMesh.new()
	m.top_radius = 0.008
	m.bottom_radius = 0.016
	m.height = LEN
	m.radial_segments = 6
	m.rings = 1
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.72, 0.55, 0.32)
	mat.roughness = 0.7
	m.material = mat
	_mesh = MeshInstance3D.new()
	_mesh.mesh = m
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh)
	var tip := MeshInstance3D.new()  # (the blue chalked tip)
	var tm := CylinderMesh.new()
	tm.top_radius = 0.009
	tm.bottom_radius = 0.009
	tm.height = 0.03
	tm.radial_segments = 6
	var tmat := StandardMaterial3D.new()
	tmat.albedo_color = Color(0.25, 0.45, 0.8)
	tm.material = tmat
	tip.mesh = tm
	tip.position = Vector3(0, LEN * 0.5, 0)
	_mesh.add_child(tip)
	_follow()


func _process(_d: float) -> void:
	_follow()


func _follow() -> void:
	if not is_instance_valid(_who):
		queue_free()
		return
	visible = _who.is_visible_in_tree()
	var hand := _who.global_position + Vector3(0, 0.75, 0)
	if _sk != null:
		hand = (_sk.global_transform * _sk.get_bone_global_pose(_bone)).origin
	var fwd := -_who.global_basis.z * Vector3(1, 0, 1)  # (IsoLife._face turns her -z to what she faces)
	fwd = fwd.normalized() if fwd.length() > 0.01 else Vector3(0, 0, 1)
	var dir := (fwd * cos(deg_to_rad(TIP_DOWN)) - Vector3.UP * sin(deg_to_rad(TIP_DOWN))).normalized()
	var mid := hand + dir * (LEN * 0.5 - BACK)
	var y := dir
	var x := y.cross(Vector3.UP).normalized()
	var z := x.cross(y)
	global_transform = Transform3D(Basis(x, y, z), mid)
