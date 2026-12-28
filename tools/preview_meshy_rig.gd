extends SceneTree
## Meshy's auto-rigged pilot (assets/pilots/rig_proto/meshy_female_rigged.glb, skinned, Meshy's
## library animations) beside our PilotFigure (outfit "meshy": rigid pieces, procedural animation).
## docs/pilot_meshy_rig.md. Run windowed (a few seconds):
##   godot --path . --resolution 1280x720 -s tools/preview_meshy_rig.gd --audio-driver Dummy -- <out_dir>
## Writes <out_dir>/meshy_rig_vs_procedural.png: two rows (the skinned Meshy rig, PilotFigure), the
## columns the walk at 0 / 25 / 50 / 75 % of its cycle, idle at two moments, run, sit, climb (Meshy's
## ladder); <out_dir>/meshy_rig_anims.png: every Meshy clip at a few moments (front 3/4), and
## <out_dir>/meshy_rig_joints.png: close-ups of the shoulders, elbows, hips and knees at the deepest
## bends (the skinning's deformation).

const RIGGED := "res://assets/pilots/rig_proto/meshy_female_rigged.glb"
const BG := Color("#565a63")
const CELL := Vector2i(240, 430)
const JCELL := Vector2i(300, 300)

var out_dir := "C:/Claude Code/Fourth Project/builds/trailer/pilots/meshy_rig"
var PF
var frames := 0
var sheets: Array = []  # [{name, cols, cell, vps: []}]


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0 and a[0] != "":
		out_dir = a[0]
	DirAccess.make_dir_recursive_absolute(out_dir)


func _vp(sz: Vector2i, label: String) -> SubViewport:
	var vp := SubViewport.new()
	vp.size = sz
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = BG
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.8, 0.82, 0.88)
	env.environment.ambient_light_energy = 0.55
	vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, -30, 0)
	vp.add_child(sun)
	var lab := Label.new()
	lab.text = label
	lab.position = Vector2(8, 6)
	lab.add_theme_font_size_override("font_size", 15)
	lab.add_theme_color_override("font_color", Color(0.95, 0.95, 0.9))
	vp.add_child(lab)
	return vp


func _cam(vp: SubViewport, eye: Vector3, at: Vector3, fov: float) -> void:
	var cam := Camera3D.new()
	cam.fov = fov
	vp.add_child(cam)
	cam.look_at_from_position(eye, at)
	cam.current = true


## The skinned figure posed at `anim` time `u` (0..1 of the clip), turned to face -Z as PilotFigure
## (Meshy's figures face +Z), its hips held over the origin (Meshy's clips carry root motion).
func _skinned(vp: SubViewport, anim: String, u: float, yaw: float) -> Node3D:
	var n := (load(RIGGED) as PackedScene).instantiate() as Node3D
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		if mi.name.ends_with("_far"):
			mi.visible = false
	var holder := Node3D.new()
	holder.rotation.y = yaw + PI
	vp.add_child(holder)
	holder.add_child(n)
	var ap := n.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	ap.play(anim)
	ap.seek(ap.current_animation_length * u, true)
	var sk := n.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	sk.force_update_all_bone_transforms()
	var hb := sk.find_bone("Hips")
	if hb >= 0 and anim != "sit" and anim != "ladder":
		var hp: Vector3 = (sk.global_transform * sk.get_bone_global_pose(hb)).origin - holder.global_position
		n.position -= holder.global_basis.inverse() * Vector3(hp.x, 0, hp.z)
	return holder


func _procedural(vp: SubViewport, mode: String, u: float, yaw: float) -> Node3D:
	var lk: Dictionary = PF.look_for("01").duplicate()
	lk["body"] = "female"
	lk["outfit"] = "meshy"
	var f = PF.make(lk)
	f.anim = mode
	f.rotation.y = yaw
	vp.add_child(f)
	f.set_process(false)
	f.set("_ph", TAU * u)
	f.set("_t", 6.0 * u)
	for i in 4:
		f._pose(mode, 1.0)
	return f


func _sheet(name: String, cols: int, cell: Vector2i) -> Dictionary:
	var s := {"name": name, "cols": cols, "cell": cell, "vps": []}
	sheets.append(s)
	return s


func _setup() -> void:
	PF = load("res://scripts/pilot_figure.gd")
	var yaw := PI * 0.5 + 0.55  # (3/4 from the side, as tools/preview_pilot3d.gd's anim sheet)
	# 1. side by side
	var cols := [["walk", 0.0], ["walk", 0.25], ["walk", 0.5], ["walk", 0.75], ["idle", 0.2], ["idle", 0.6],
		["run", 0.25], ["sit", 0.5], ["ladder", 0.3]]
	var s1 := _sheet("meshy_rig_vs_procedural", cols.size(), CELL)
	for row in 2:
		for c in cols:
			var anim: String = c[0]
			var u: float = c[1]
			var mode := "climb" if anim == "ladder" else anim
			var lab := "%s %s %d%%" % ["MESHY RIG" if row == 0 else "PilotFigure", anim if row == 0 else mode, int(u * 100)]
			var v := _vp(CELL, lab)
			if row == 0:
				_skinned(v, anim, u, yaw)
			else:
				_procedural(v, mode, u, yaw)
			_cam(v, Vector3(0, 1.0, 4.4), Vector3(0, 0.8, 0), 27.0)
			s1["vps"].append(v)
	# 2. every Meshy clip, front 3/4, at three moments
	var clips := ["walk", "walk_woman", "casual_walk", "run_basic", "run", "idle", "sit", "ladder"]
	var s2 := _sheet("meshy_rig_anims", 6, CELL)
	for clip in clips:
		for u in [0.1, 0.45]:
			var v := _vp(CELL, "%s %d%%" % [clip, int(u * 100)])
			_skinned(v, clip, u, PI + 0.6)
			_cam(v, Vector3(0, 1.0, 4.4), Vector3(0, 0.8, 0), 27.0)
			s2["vps"].append(v)
		var v3 := _vp(CELL, "%s side" % clip)
		_skinned(v3, clip, 0.7, PI * 0.5)
		_cam(v3, Vector3(0, 1.0, 4.4), Vector3(0, 0.8, 0), 27.0)
		s2["vps"].append(v3)
	# 3. the joints at their deepest bends
	var s3 := _sheet("meshy_rig_joints", 4, JCELL)
	var J := [
		["shoulder (run)", "run", 0.25, PI + 0.5, "LeftArm", "arm_l"],
		["elbow (run)", "run", 0.25, PI * 0.5, "LeftForeArm", "elbow_l"],
		["hip + groin (run)", "run", 0.25, PI * 0.5, "LeftUpLeg", "leg_l"],
		["knee (run)", "run", 0.75, PI * 0.5, "LeftLeg", "knee_l"],
		["shoulder (ladder, arm up)", "ladder", 0.3, PI + 0.6, "LeftArm", "arm_l"],
		["hip (sit)", "sit", 0.5, PI * 0.5, "LeftUpLeg", "leg_l"],
		["knee (sit)", "sit", 0.5, PI * 0.5, "LeftLeg", "knee_l"],
		["groin (sit, front)", "sit", 0.5, PI + 0.2, "Hips", "hips"],
	]
	for row in 2:
		for j in J:
			var lab: String = ("MESHY " if row == 0 else "PilotFigure ") + String(j[0])
			var v := _vp(JCELL, lab)
			var anim: String = j[1]
			var at := Vector3.ZERO
			if row == 0:
				var h := _skinned(v, anim, j[2], j[3])
				var sk := h.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
				at = (sk.global_transform * sk.get_bone_global_pose(sk.find_bone(j[4]))).origin
			else:
				var fg := _procedural(v, "climb" if anim == "ladder" else anim, j[2], j[3])
				at = (fg.parts[j[5]] as Node3D).global_position
			_cam(v, at + Vector3(0, 0.1, 1.3), at, 30.0)
			s3["vps"].append(v)
	s3["cols"] = J.size()


func _save() -> void:
	for s in sheets:
		var vps: Array = s["vps"]
		var cols: int = s["cols"]
		var cell: Vector2i = s["cell"]
		var rows := int(ceil(float(vps.size()) / cols))
		var sheet := Image.create(cell.x * cols, cell.y * rows, false, Image.FORMAT_RGBA8)
		sheet.fill(BG)
		for i in vps.size():
			var im := (vps[i] as SubViewport).get_texture().get_image()
			im.convert(Image.FORMAT_RGBA8)
			sheet.blit_rect(im, Rect2i(Vector2i.ZERO, im.get_size()), Vector2i((i % cols) * cell.x, (i / cols) * cell.y))
		var p: String = out_dir + "/" + s["name"] + ".png"
		sheet.save_png(p)
		print("MESHYRIG wrote ", p)


func _process(_dt: float) -> bool:
	frames += 1
	if frames == 1:
		_setup()
	elif frames >= 30:
		_save()
		return true
	return false
