extends Node3D
## The 57 mm pylon autocannon on the Kagerou (k89), close up (the Developer 2026-10-16: the feed, the barrel's
## run-out and recoil, clear of the shoulders and head): for each state (stowed, deployed, mid-recoil, full
## recoil) at a few aims: the whole machine side on, the left pylon gun's feed and barrel close, and from above.
## Windowed, self-quitting; run as a scene (the models read the Game autoload):
##   godot --path . --position 1900,600 --resolution 960x600 --audio-driver Dummy res://tools/preview_ac57.tscn -- <out_dir> [tag]
## -> <out_dir>/<tag>_<state>_<aim>_<view>.png

var out := "shots/ac57"
var tag := "ac57"
var m: MechModel
var cam: Camera3D
var frames := 0
const STATES := [["stowed", 0.0, -1.0], ["deployed", 1.0, 0.0], ["recoil_mid", 1.0, 0.5], ["recoil_full", 1.0, 1.0]]
const AIMS := {"level": Vector2(0, 0), "up_left": Vector2(25, 30), "down_right": Vector2(-15, -40)}
var jobs: Array = []
var job := -1
var wait := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	if args.size() > 1:
		tag = args[1]
	DirAccess.make_dir_recursive_absolute(out)
	var liv: Dictionary = Livery.normalize(Livery.DEFAULT)
	liv["pintle"] = "ac57"
	var root := Node3D.new()
	add_child(root)
	m = MechModel.new(Color.WHITE, Color.WHITE, true, liv, 4, "k89")
	m.auto_pose = false
	m.throttle = 0.0
	m.thrust_dir = Vector3.ZERO
	root.add_child(m)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(400, 400)
	ground.mesh = plane
	root.add_child(ground)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, 200, 0)
	root.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.6, 0.66, 0.72)
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.65)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	root.add_child(env)
	cam = Camera3D.new()
	cam.fov = 30.0
	root.add_child(cam)
	cam.current = true
	for st: Array in STATES:
		for ak: String in AIMS:
			if st[0] == "stowed" and ak != "level":
				continue
			jobs.append([st, ak])


func _process(_d: float) -> void:
	frames += 1
	if frames < 5:
		return
	if job >= 0:
		var st: Array = jobs[job][0]
		if float(st[2]) >= 0.0:
			m._pkick[0] = float(st[2])  # (held at that point of the stroke)
			m._pkick[1] = float(st[2])
		wait -= 1
		if wait > 0:
			return
		if wait == 0:
			_aim_cam(String(jobs[job][2]) if jobs[job].size() > 2 else "side")
			return
		if wait > -4:  # (a few frames drawn from the new camera first)
			return
		var img := get_viewport().get_texture().get_image()
		var vname := String(jobs[job][2]) if jobs[job].size() > 2 else "side"
		var path := "%s/%s_%s_%s_%s.png" % [out, tag, st[0], jobs[job][1], vname]
		img.save_png(path)
		print("AC57 SHOT: %s" % path)
		# the next view of this job, else the next job
		var views := ["side", "feed", "barrel", "top", "rside", "capl", "capr"]
		var vi := views.find(vname)
		if vi < views.size() - 1:
			if jobs[job].size() > 2:
				jobs[job][2] = views[vi + 1]
			else:
				jobs[job].append(views[vi + 1])
			wait = 3
			return
	job += 1
	if job >= jobs.size():
		get_tree().quit()
		return
	var st2: Array = jobs[job][0]
	var a: Vector2 = AIMS[jobs[job][1]]
	m.pintles_out = float(st2[1]) > 0.0
	m.arms_up = 1.0 if m.pintles_out else 0.0
	m.pintle_hold = float(st2[1])
	m.aim = Vector2(deg_to_rad(a.x), deg_to_rad(a.y))
	m._aim_y = Vector2(m.aim.y, 0.0)
	m._aim_p = Vector2(m.aim.x, 0.0)
	wait = 150
	return


func _aim_cam(v: String) -> void:
	var ys: Array = m.style_state.get("v3_t87", [])
	var g := ys[0] as Node3D  # (the left pylon's gun: its drum outboard)
	var head := m.global_position + Vector3(0, 16.0, 0)
	var tgt := g.global_position.lerp(head, 0.35)
	if OS.get_cmdline_user_args().has("--dbg"):
		print("AC57 gun at %s bore %s model %s" % [g.global_position, -g.global_basis.z, m.global_position])
	var gn := g.get_node("gun") as Node3D
	var gb := gn.global_basis.orthonormalized()
	var K := MechV3.PYLON_T87_K
	# (in the gun's own frame: the mesh's rifle units less the pins, times K; the left gun is mirrored, its drum at -x)
	var feed := gn.to_global((Vector3(-0.6, 2.55, 2.1) - WeaponMeshes.T87P_PINS) * K)
	var brl := gn.to_global((Vector3(0.0, 1.35, -4.2) - WeaponMeshes.T87P_PINS) * K)
	cam.fov = 30.0
	match v:
		"side":
			cam.look_at_from_position(tgt + Vector3(-22, 1.5, 0), tgt)
		"feed":  # the feed chute close, from outboard, above and behind the drum
			cam.look_at_from_position(feed + gb * Vector3(-2.6, 2.2, 2.4), feed, gb.y)
		"barrel":  # the barrel close, side on from outboard
			cam.look_at_from_position(brl + gb * Vector3(-7.5, 0.6, 0.0), brl, gb.y)
		"top":
			cam.look_at_from_position(tgt + Vector3(0.5, 24, 2), tgt)
		"capl", "capr":  # the "57" on each drum's cap, close, square on from outboard
			var gg := (ys[0] if v == "capl" else ys[1]) as Node3D
			var gnn := gg.get_node("gun") as Node3D
			var sx := -1.0 if v == "capl" else 1.0
			var cap := gnn.to_global((Vector3(sx * 1.28, 0.95, 2.35) - WeaponMeshes.T87P_PINS) * K)
			cam.fov = 5.0
			for L: Node in find_children("*", "DirectionalLight3D", true, false):
				(L as DirectionalLight3D).shadow_enabled = false  # (the strokes' own soft shadows muddy the digits)
			cam.look_at_from_position(cap + gnn.global_basis.orthonormalized() * Vector3(sx * 12.0, 0.0, 0.0), cap, gnn.global_basis.y)
		"rside":  # the RIGHT pylon gun from outboard: its "57" the right way round, as the left one's is from the left
			var gr := ys[1] as Node3D
			var tr := gr.global_position.lerp(head, 0.35)
			cam.look_at_from_position(tr + Vector3(22, 1.5, 0), tr)
