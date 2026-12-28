extends SceneTree
## The skinned pilots (PilotFigure, the default outfit "meshy_gel_full": Meshy's clips + our pose on
## Meshy's skeleton, docs/pilot_skinned.md). Run windowed, muted (a few seconds):
##   godot --path . --resolution 1280x720 -s tools/preview_pilot_rig_mix.gd --audio-driver Dummy -- <out_dir> [all|vs]
## Writes to <out_dir>:
##  - rig_mix_<sex>.png: the figure in idle (x2), walk (0/25/50/75 %), run (x2), sit (Meshy's clips) and
##    climb, squirm with a leg and an arm bitten off, dead (ours), 3/4 from the front-side;
##  - rig_mix_closeups.png: per sex the hands, the boots (walking), the head's neck join (front, side,
##    the head turned in the squirm), the bitten stumps, and the other heads (ours: "meshy_gel"; a meme);
##  - rig_mix_vs_rigid.png: per sex, the skinned figure over the rigid pieces it replaces (--pilot-rigid).

const BG := Color("#565a63")
const CELL := Vector2i(240, 430)
const CCELL := Vector2i(260, 260)

var out_dir := "C:/Claude Code/Fourth Project/builds/trailer/pilots/rig_mix"
var what := "all"
var PF
var frames := 0
var sheets: Array = []


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0 and a[0] != "":
		out_dir = a[0]
	if a.size() > 1:
		what = a[1]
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
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(3, 3)
	floor_mi.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.4, 0.42, 0.45)
	floor_mi.material_override = fm
	vp.add_child(floor_mi)
	var lab := Label.new()
	lab.text = label
	lab.position = Vector2(8, 6)
	lab.add_theme_font_size_override("font_size", 14)
	lab.add_theme_color_override("font_color", Color(0.95, 0.95, 0.9))
	vp.add_child(lab)
	return vp


func _cam(vp: SubViewport, eye: Vector3, at: Vector3, fov: float) -> void:
	var cam := Camera3D.new()
	cam.fov = fov
	vp.add_child(cam)
	cam.look_at_from_position(eye, at)
	cam.current = true


func _look(sex: String, outfit := "meshy_gel_full", head := "") -> Dictionary:
	var lk: Dictionary = PF.look_for("01" if sex == "female" else "02").duplicate()
	lk["body"] = sex
	lk["outfit"] = outfit
	if head != "":
		lk["head"] = head
	return lk


func _fig(vp: SubViewport, lk: Dictionary, mode: String, u: float, yaw: float, bite := false) -> Node3D:
	var f = PF.make(lk)
	f.rotation.y = yaw
	vp.add_child(f)
	if bite:
		f.parts["leg_l"].visible = false
		f.parts["arm_r"].visible = false
	f.preview_pose(mode, u)
	return f


func _sheet(name: String, cols: int, cell: Vector2i) -> Dictionary:
	var s := {"name": name, "cols": cols, "cell": cell, "vps": []}
	sheets.append(s)
	return s


const POSES := [["idle", 0.2], ["idle", 0.6], ["walk", 0.0], ["walk", 0.25], ["walk", 0.5], ["walk", 0.75], ["run", 0.25], ["run", 0.75],
	["sit", 0.5], ["climb", 0.3], ["squirm", 0.45, true], ["dead", 0.0]]


func _setup() -> void:
	PF = load("res://scripts/pilot_figure.gd")
	var yaw := PI * 0.5 + 0.55
	if what == "all":
		for sex in ["female", "male"]:
			var s := _sheet("rig_mix_" + sex, POSES.size(), CELL)
			for p in POSES:
				var bite: bool = p.size() > 2
				var v := _vp(CELL, "%s %s %d%%%s" % [sex, p[0], int(p[1] * 100), " bitten" if bite else ""])
				var f := _fig(v, _look(sex), p[0], p[1], yaw, bite)
				if p[0] == "dead":
					f.rotation = Vector3(0, 0.5, PI * 0.5)  # (Wingman: what's left lies in the dirt)
					f.position.y = 0.2
				_cam(v, Vector3(0, 1.0, 4.4), Vector3(0, 0.8, 0), 27.0)
				s["vps"].append(v)
		# the close-ups
		var c := _sheet("rig_mix_closeups", 7, CCELL)
		for sex in ["female", "male"]:
			var lk := _look(sex)
			var h: float = 1.61 if sex == "female" else 1.7
			var shots := [
				["hands (idle)", "idle", 0.3, PI + 0.4, Vector3(0.0, h * 0.5, 0.0), 0.55, false],
				["boots (walk 25%)", "walk", 0.25, PI * 0.5 + 0.3, Vector3(0, 0.12, 0), 0.9, false],
				["head join (front)", "idle", 0.3, PI, Vector3(0, h * 0.86, 0), 0.6, false],
				["head join (side)", "idle", 0.3, PI * 0.5, Vector3(0, h * 0.86, 0), 0.6, false],
				["head join (squirm)", "squirm", 0.45, PI + 0.3, Vector3(0, h * 0.86, 0), 0.6, false],
				["stumps (squirm)", "squirm", 0.45, PI - 0.6, Vector3(0, h * 0.6, 0), 1.1, true],
			]
			for sh in shots:
				var v := _vp(CCELL, "%s %s" % [sex, sh[0]])
				var f := _fig(v, lk, sh[1], sh[2], sh[3], sh[6])
				var at: Vector3 = sh[4]
				if sh[0].begins_with("hands"):
					var sk: Skeleton3D = f._sk
					var hb := sk.find_bone("LeftHand")
					at = (sk.global_transform * sk.get_bone_global_pose(hb)).origin + Vector3(0, -0.05, 0)
				if sh[0].begins_with("head join (squirm)") or sh[0].begins_with("head join"):
					at = (f.parts["head"] as Node3D).global_position + Vector3(0, 0.03, 0)
				_cam(v, at + Vector3(0, 0.05, sh[5]), at, 30.0)
				c["vps"].append(v)
			# the other heads: ours (meshy_gel) and a meme, the neck join
			var v2 := _vp(CCELL, "%s meshy_gel (our head)" % sex)
			var f2 := _fig(v2, _look(sex, "meshy_gel"), "idle", 0.3, PI + 0.3)
			var a2: Vector3 = (f2.parts["head"] as Node3D).global_position + Vector3(0, 0.05, 0)
			_cam(v2, a2 + Vector3(0, 0.05, 0.7), a2, 30.0)
			c["vps"].append(v2)
		var v3 := _vp(CCELL, "meme head (frog)")
		var f3 := _fig(v3, _look("female", "meshy_gel_full", "frog"), "walk", 0.3, PI + 0.3)
		var a3: Vector3 = (f3.parts["head"] as Node3D).global_position + Vector3(0, 0.05, 0)
		_cam(v3, a3 + Vector3(0, 0.05, 0.8), a3, 30.0)
		c["vps"].append(v3)
	if what == "all" or what == "vs":
		var cols := [["idle", 0.3], ["walk", 0.25], ["run", 0.25], ["climb", 0.3], ["squirm", 0.45], ["dead", 0.0]]
		var s := _sheet("rig_mix_vs_rigid", cols.size(), CELL)
		for sex in ["female", "male"]:
			for rigid in [false, true]:
				PF.force_rigid = rigid
				for p in cols:
					var v := _vp(CELL, "%s %s %s" % ["RIGID" if rigid else "SKINNED", sex, p[0]])
					var f := _fig(v, _look(sex), p[0], p[1], yaw)
					if p[0] == "dead":
						f.rotation = Vector3(0, 0.5, PI * 0.5)
						f.position.y = 0.2
					_cam(v, Vector3(0, 1.0, 4.4), Vector3(0, 0.8, 0), 27.0)
					s["vps"].append(v)
		PF.force_rigid = false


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
		print("RIGMIX wrote ", p)


func _process(_dt: float) -> bool:
	frames += 1
	if frames == 2:
		_setup()
	elif frames >= 30:
		_save()
		return true
	return false
