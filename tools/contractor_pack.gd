extends Node3D
## The Kagerou for the outside contractor's reference pack (deliverables/tsf_rig_contractor_pack): its joints as a JSON and clean
## orthographic and three-quarter renders, unarmed, on the jump unit before the F-15J one. Run with --k89jump=old:
##   godot --path . --audio-driver Dummy --position 1900,600 res://tools/contractor_pack.tscn -- <out dir> --k89jump=old
## Out: <dir>/joints.json, <dir>/raw_*.png. Quits by itself.

const W := 2000
const H := 2400
const ORTHO := 26.0  # m the ortho views show top to bottom
const LOOK_Y := 11.0
const SHOTS := [  # name, from (direction from the look point), ortho?, fov or size, look y, distance
	["front", Vector3(0, 0, -1), true, ORTHO, LOOK_Y, 60.0], ["back", Vector3(0, 0, 1), true, ORTHO, LOOK_Y, 60.0],
	["left", Vector3(-1, 0, 0), true, ORTHO, LOOK_Y, 60.0], ["right", Vector3(1, 0, 0), true, ORTHO, LOOK_Y, 60.0],
	["top", Vector3(0, 1, 0.001), true, ORTHO, LOOK_Y, 60.0],
	["q_front", Vector3(-0.7, 0.18, -0.9), false, 32.0, 10.0, 46.0], ["q_back", Vector3(0.7, 0.3, 0.9), false, 32.0, 10.0, 46.0],
	["close_hips_side", Vector3(-1, 0.05, 0.1), false, 26.0, 9.5, 24.0], ["close_shoulder", Vector3(-0.6, 0.2, -0.8), false, 26.0, 15.0, 20.0],
	["close_unit", Vector3(0.9, 0.25, 0.8), false, 26.0, 10.5, 20.0], ["close_foot", Vector3(-0.8, 0.25, -0.7), false, 26.0, 2.0, 16.0],
]

var out := "."
var m: MechModel
var vp: SubViewport
var cam: Camera3D
var frames := 0
var rest := {}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--"):
			out = a
	vp = SubViewport.new()
	vp.size = Vector2i(W, H)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.msaa_3d = Viewport.MSAA_4X
	add_child(vp)
	var w := Node3D.new()
	vp.add_child(w)
	m = MechModel.new(Color.WHITE, Color.WHITE, true, Livery.normalize(Livery.DEFAULT), 4, "k89")
	m.throttle = 0.0
	m.thrust_dir = Vector3.ZERO
	m.grounded = true
	w.add_child(m)
	m.set_unarmed(true)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 145, 0)
	w.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-30, -35, 0)
	fill.light_energy = 0.45
	w.add_child(fill)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.72, 0.73, 0.75)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.7, 0.7, 0.74)
	env.environment.ambient_light_energy = 0.8
	w.add_child(env)
	cam = Camera3D.new()
	w.add_child(cam)
	cam.current = true
	rest = _joints()


func _labels() -> Dictionary:
	var l := {"hips": m.hips, "torso": m.torso, "head": m.head}
	var st := m.style_state
	for i in 2:
		var k := "l" if i == 0 else "r"
		l["arm" + k] = m.arms[i]
		l["fore" + k] = m.forearms[i]
		l["hand" + k] = m.hands[i] if i < m.hands.size() else null
		l["thigh" + k] = m.legs[i]
		l["shin" + k] = m.shins[i]
		l["foot" + k] = m.feet[i]
		l["unit" + k] = m.units[i]
		l["pad" + k] = (st.get("v3_pads", [null, null]) as Array)[i]
		l["tas" + k] = (st.get("v3_guards", [null, null]) as Array)[i]
	l["hipf"] = st.get("v3_front")
	l["hipb"] = st.get("v3_rear")
	l["hatch"] = m.hatch_pivot
	l["door"] = m.back_door
	if m.belly_doors.size() == 2:
		l["bdoorl"] = m.belly_doors[0]
		l["bdoorr"] = m.belly_doors[1]
	return l


func _v(a: Vector3) -> Array:
	return [snappedf(a.x, 0.001), snappedf(a.y, 0.001), snappedf(a.z, 0.001)]


func _joints() -> Dictionary:
	var l := _labels()
	var by := {}
	for k: String in l:
		if l[k] != null:
			by[l[k]] = k
	var d := {}
	for k: String in l:
		var n: Node3D = l[k]
		if n == null:
			continue
		var p := n.get_parent()
		while p != null and not by.has(p) and p != m:
			p = p.get_parent()
		var inv := m.global_transform.affine_inverse()
		d[k] = {"parent": by.get(p, ""), "local": _v(n.position), "rot_deg": _v(n.rotation_degrees), "model": _v((inv * n.global_transform).origin),
			"model_x": _v((inv * n.global_transform).basis.x), "model_y": _v((inv * n.global_transform).basis.y)}
	return d


func _process(_d: float) -> void:
	frames += 1
	if frames == 90:
		var f := FileAccess.open(out.path_join("joints.json"), FileAccess.WRITE)
		f.store_string(JSON.stringify({"at_build": rest, "standing": _joints(), "rig": {"hip_height": m.rig["hip_height"], "thigh_l": m.rig["thigh_l"], "shin_l": m.rig["shin_l"], "ankle_h": m.rig["ankle_h"], "toe": m.rig["toe"], "heel": m.rig["heel"]}}, " "))
		f.close()
	if frames < 90:
		return
	var idx := (frames - 90) / 6
	if idx >= SHOTS.size():
		get_tree().quit()
		return
	var s: Array = SHOTS[idx]
	var c := Vector3(0, s[4], 0)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL if s[2] else Camera3D.PROJECTION_PERSPECTIVE
	if s[2]:
		cam.size = s[3]
	else:
		cam.fov = s[3]
	cam.look_at_from_position(c + (s[1] as Vector3).normalized() * float(s[5]), c, Vector3.FORWARD if s[0] == "top" else Vector3.UP)
	if (frames - 90) % 6 == 5:
		vp.get_texture().get_image().save_png(out.path_join("raw_%s.png" % s[0]))
