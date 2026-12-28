extends Node2D
## Hub 3D test (docs/hub3d_match_test.md): the lobby's painted hub (hub.png) rebuilt as a real 3D room - a fixed
## shell plus separately movable props, each with its own texture and soft shadow (assets/lounge/hub3d/hub3d.glb,
## built in Blender) - rendered through the painting's own solved camera, so it looks exactly like the picture.
##
##   * the camera: a pinhole with a vertical image plane and a shifted principal point (Godot: PROJECTION_FRUSTUM
##     with a frustum offset), at camera.json's position, never rotated or moved;
##   * the lounge's follow-camera (zoom 1.35, on the pilot, held inside the picture) is reproduced by shifting the
##     frustum offset only: the 3D renders a window of the picture into a SubViewport at the picture's own pixel
##     size (whole pixels), drawn under the lounge's own Camera2D transform with nearest filtering
##     (--present=full: the whole picture rendered, drawn exactly like the lounge draws hub.png);
##   * unshaded materials, nearest, no mipmaps, no MSAA / FXAA / TAA / debanding, no mesh LOD. Shell: opaque.
##     Props: alpha-scissored. Shadows: quads multiplying what's under them (blend_mul, linear light);
##   * a chibi pilot (the lounge's own ChibiSprite, rendered into a small 2D viewport) on an upright card facing the
##     camera, the lounge's on-screen size everywhere, R metres in front of its feet on the camera ray: depth-sorted
##     against the room;
##   * --play / --run: the pilot walks with the lounge's own speeds (WALK 150, RUN 270 picture px / s, Shift runs),
##     its walk animation and facing; collision from the 3D model itself: the floor's walkable triangles and the
##     foot of every wall and prop face (the props where they stand now, so moved props collide where they are).
##
## Run (windowed: it renders): Godot --path . res://tools/hub3d_test.tscn --position 1900,600 -- --out=<dir> [mode]
##   (no mode)     full_1to1.png (the whole picture, 1:1), pan_<name>.png / screen_<name>.png (the follow-camera at
##                 the edges of its range), then quit
##   --walk        + a scripted walk (no collision) round the table, the sofa and behind a stair pillar, snapshots
##   --perf        + 600 frames of walking with vsync off: perf.json
##   --edit-demo   before.png, then: the sofa corner slid 1 tile east, the pool table moved, a plant duplicated:
##                 after.png (and after_screen.png)
##   --play        WASD / arrows to walk, Shift to run (no quitting by itself)
##   --run         --play with a scripted input path (the run-around video: record with --write-movie)

const HUB := "res://assets/lounge/hub3d/"
const ZOOM := 1.35          # the lounge camera's zoom in the hub
const PIC := Vector2(1536, 1024)
const R := 0.4              # the card's distance in front of the feet (m): the lounge's 14 px footprint radius
const SPEED := 270.0        # picture px / s (the lounge's RUN)
const WALK_SPEED := 150.0   # (the lounge's WALK)
const BODY := 0.32          # the pilot's collision radius (m)
const NEAR := 300.0
const FAR := 420.0
const WALK := [Vector2(590, 700), Vector2(930, 700), Vector2(930, 372), Vector2(600, 372), Vector2(590, 540),
	Vector2(205, 542), Vector2(190, 640), Vector2(195, 768), Vector2(500, 772), Vector2(640, 766), Vector2(735, 762)]
## The run-around (picture px waypoints, run or walk): past the mess table, behind the sofa, behind a stair pillar,
## round the pool table, up to the BRIEFING door.
const RUN := [[Vector2(770, 745), true], [Vector2(560, 745), true], [Vector2(560, 545), true], [Vector2(200, 545), false],
	[Vector2(190, 768), true], [Vector2(215, 788), true], [Vector2(560, 788), true], [Vector2(640, 764), false],
	[Vector2(700, 762), false], [Vector2(1000, 770), true], [Vector2(1100, 720), true], [Vector2(1300, 720), false],
	[Vector2(1320, 580), false], [Vector2(1100, 580), true], [Vector2(1000, 450), true], [Vector2(930, 365), false],
	[Vector2(610, 365), false], [Vector2(600, 520), true], [Vector2(600, 700), false], [Vector2(935, 700), true],
	[Vector2(935, 365), true], [Vector2(770, 300), true], [Vector2(770, 200), false], [Vector2(770, 188), false]]

var C: Dictionary           # camera.json
var OBJ: Dictionary         # objects.json (object -> textures, kind)
var world: World3D
var room: Node3D
var pan_vp: SubViewport     # the follow-camera's window, picture pixels
var pan_cam: Camera3D
var full_vp: SubViewport    # the whole picture 1:1 (evidence)
var full_cam: Camera3D
var screen: Sprite2D        # pan_vp, placed at its window's picture position: the lounge's own Camera2D draws it
var cam2d: Camera2D         # the lounge's camera (zoom 1.35, on the pilot): the very same 2D transform as today
var ref_vp: SubViewport     # evidence: the 2D lounge's way (the target picture under the same Camera2D)
var ref_cam: Camera2D
var card_vp: SubViewport    # the 2D chibi sprite (80 x 132)
var chibi: ChibiSprite
var card: MeshInstance3D    # the upright quad (80 x 132 texels) carrying card_vp, hub3d_card.gdshader
var feet := Vector2(590, 700)       # picture px (the scripted walk)
var foot := Vector3.ZERO            # world (--play / --run)
var cam_pos := Vector2.ZERO
var out_dir := ""
var mode := ""
var walking := false
var seg := 0
var frame := 0
var walk_shots := 0
var holding := false
var perf := false
var present_full := false
var frame_us: Array = []
var last_us := 0
var times: Array = []
var floor_tris: Array = []          # walkable: [a, b, c] Vector2 (X, Z)
var blockers: Array = []            # [a, b] Vector2: the foot of a wall / prop face, with the node that owns it
var run_i := 0
var stuck := 0


func _ready() -> void:
	C = JSON.parse_string(FileAccess.get_file_as_string(HUB + "camera.json"))
	OBJ = JSON.parse_string(FileAccess.get_file_as_string(HUB + "objects.json"))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.substr(6)
		elif a == "--walk":
			walking = true
		elif a == "--present=full":
			present_full = true
		elif a == "--perf":
			walking = true
			perf = true
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		elif a in ["--edit-demo", "--play", "--run"]:
			mode = a.substr(2)
	if out_dir != "":
		DirAccess.make_dir_recursive_absolute(out_dir)
	get_window().size = Vector2i(1280, 720)
	world = World3D.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0)
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.tonemap_exposure = 1.0
	env.glow_enabled = false
	env.ssao_enabled = false
	env.ssr_enabled = false
	env.sdfgi_enabled = false
	env.fog_enabled = false
	env.adjustment_enabled = false
	world.environment = env
	pan_vp = _viewport(Vector2i(PIC) if present_full else Vector2i(int(ceil(1280.0 / ZOOM)) + 1, int(ceil(720.0 / ZOOM)) + 1))
	pan_cam = _camera(pan_vp)
	full_vp = _viewport(Vector2i(PIC))
	full_cam = _camera(full_vp)
	_frame(full_cam, Vector2.ZERO, Vector2(PIC))
	room = load(HUB + "hub3d.glb").instantiate()
	pan_vp.add_child(room)
	_bind_materials(room)
	_make_chibi()
	screen = Sprite2D.new()
	screen.centered = false
	screen.texture = pan_vp.get_texture()
	screen.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(screen)
	cam2d = Camera2D.new()
	cam2d.zoom = Vector2(ZOOM, ZOOM)
	add_child(cam2d)
	cam2d.make_current()
	if mode == "":
		_make_ref()
	cam_pos = _clamp_cam(feet)
	RenderingServer.viewport_set_measure_render_time(pan_vp.get_viewport_rid(), true)
	if mode == "edit-demo":
		_edit_demo()
	elif mode in ["play", "run"]:
		_start_play()
	else:
		_run()


func _viewport(size: Vector2i) -> SubViewport:
	var vp := SubViewport.new()
	vp.size = size
	vp.world_3d = world
	vp.own_world_3d = false
	vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	vp.use_taa = false
	vp.use_debanding = false
	vp.mesh_lod_threshold = 0.0
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = 1.0
	vp.positional_shadow_atlas_size = 0
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	return vp


func _camera(vp: SubViewport) -> Camera3D:
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_FRUSTUM
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.near = NEAR
	cam.far = FAR
	cam.position = Vector3(C["C"][0], C["C"][1], C["C"][2])  # never rotated: looks north (-Z), image plane vertical
	vp.add_child(cam)
	cam.current = true
	return cam


## Point `cam` at the picture window whose top-left is `tl` (whole picture pixels) and size `sz`: only the frustum
## (its size and offset on the near plane) changes; the camera itself stays put.
func _frame(cam: Camera3D, tl: Vector2, sz: Vector2) -> void:
	var f: float = C["f"]
	var k := NEAR / f
	cam.size = sz.y * k
	cam.frustum_offset = Vector2((tl.x + sz.x * 0.5 - float(C["cx"])) * k, -(tl.y + sz.y * 0.5 - float(C["cy"])) * k)


## Materials by object name (objects.json): shell / void opaque, props alpha-scissored, shadows multiplying.
func _bind_materials(n: Node) -> void:
	for c in n.get_children():
		_bind_materials(c)
	var mi := n as MeshInstance3D
	if mi == null:
		return
	var info: Dictionary = OBJ["objects"].get(String(mi.name), {})
	if info.is_empty():
		push_warning("hub3d: no texture for " + mi.name)
		return
	var tex: Texture2D = load(HUB + "tex/%s.png" % info["textures"][0])
	var m: Material
	if info["kind"] == "shadow":
		var sm := ShaderMaterial.new()
		sm.shader = load("res://shaders/hub3d_shadow.gdshader")
		sm.set_shader_parameter("k_tex", tex)
		m = sm
	else:
		var s := StandardMaterial3D.new()
		s.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		s.albedo_texture = tex
		s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		s.cull_mode = BaseMaterial3D.CULL_BACK
		s.disable_fog = true
		if info["kind"] == "prop":
			s.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			s.alpha_scissor_threshold = 0.5
		m = s
	for i in mi.mesh.get_surface_count():
		mi.set_surface_override_material(i, m)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## The 2D lounge's drawing for comparison: the target picture (hub.png + the prop sprites, from the pipeline's
## src/) as a Sprite2D at the origin under a Camera2D at zoom 1.35, like lounge.gd's bg and cam.
func _make_ref() -> void:
	ref_vp = SubViewport.new()
	ref_vp.size = Vector2i(1280, 720)
	ref_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(ref_vp)
	var img := Image.load_from_file(ProjectSettings.globalize_path(HUB + "src/target.png"))
	var bg := Sprite2D.new()
	bg.centered = false
	bg.texture = ImageTexture.create_from_image(img)
	bg.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ref_vp.add_child(bg)
	ref_cam = Camera2D.new()
	ref_cam.zoom = Vector2(ZOOM, ZOOM)
	ref_vp.add_child(ref_cam)
	ref_cam.make_current()


func _make_chibi() -> void:
	card_vp = SubViewport.new()
	card_vp.size = Vector2i(80, 132)
	card_vp.transparent_bg = true
	card_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(card_vp)
	chibi = ChibiSprite.new()
	chibi.position = Vector2(40, 120)  # its feet: 12 px above the sprite's bottom edge
	card_vp.add_child(chibi)
	card = MeshInstance3D.new()
	var q := QuadMesh.new()  # in texel units (the node is scaled to metres per texel); faces +Z, the camera
	q.size = Vector2(80, 132)
	q.center_offset = Vector3(0, 132.0 * 0.5 - 12.0, 0)  # the feet (12 texels up from the bottom) at the origin
	card.mesh = q
	var sm := ShaderMaterial.new()
	sm.shader = load("res://tools/hub3d_card.gdshader")
	sm.set_shader_parameter("card_tex", card_vp.get_texture())
	card.material_override = sm
	card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	card.visible = false
	pan_vp.add_child(card)


# ------------------------------------------------------------------ picture <-> floor
func _to_pic(w: Vector3) -> Vector2:
	var d: float = float(C["C"][2]) - w.z
	return Vector2(float(C["cx"]) + float(C["f"]) * w.x / d, float(C["cy"]) + float(C["f"]) * (float(C["C"][1]) - w.y) / d)


func _to_floor(p: Vector2) -> Vector3:
	var f: float = C["f"]
	var d := f * float(C["C"][1]) / (p.y - float(C["cy"]))
	return Vector3((p.x - float(C["cx"])) * d / f, 0.0, float(C["C"][2]) - d)


## The card for feet at picture pixel p: on the camera ray through the feet, R metres nearer, sized so one texel
## is one picture pixel there (the 2D lounge's size, whatever the depth).
func _place_card(p: Vector2) -> void:
	p = p.round()
	var f: float = C["f"]
	var Hc: float = C["C"][1]
	var Dc: float = C["C"][2]
	var d := f * Hc / (p.y - float(C["cy"]))         # depth of the floor point under the feet
	var ft := Vector3((p.x - float(C["cx"])) * d / f, 0.0, Dc - d)
	var camp := Vector3(C["C"][0], Hc, Dc)
	var dc := d - R
	card.position = camp + (ft - camp) * (dc / d)
	card.scale = Vector3.ONE * (dc / f)


func _clamp_cam(p: Vector2) -> Vector2:
	var half := Vector2(640, 360) / ZOOM
	return Vector2(clampf(p.x, half.x, PIC.x - half.x), clampf(p.y, half.y, PIC.y - half.y))


## The follow-camera: the lounge's Camera2D (on the pilot, smoothing 8, inside the picture), as a frustum shift.
func _show(target: Vector2, dt: float, snap := false) -> void:
	var t := _clamp_cam(target)
	cam_pos = t if snap else cam_pos + (t - cam_pos) * minf(8.0 * dt, 1.0)
	var tl := cam_pos - Vector2(640, 360) / ZOOM
	var ti := tl.floor()
	if present_full:
		ti = Vector2.ZERO  # the whole picture, drawn where the lounge draws hub.png
	_frame(pan_cam, ti, Vector2(pan_vp.size))
	# (at zoom 1.35 = 27/20 some screen pixel centres fall exactly on a texel edge; the GPU breaks those ties
	#  its own way per quad, so the lounge's picture-sized Sprite2D and this window-sized one can pick the two
	#  neighbouring picture pixels there: see the write-up's pass log, passes 3-5)
	screen.position = ti
	cam2d.position = cam_pos
	if ref_cam != null:
		ref_cam.position = cam_pos


func _save(vp: SubViewport, name: String) -> void:
	if out_dir == "":
		return
	vp.get_texture().get_image().save_png(out_dir.path_join(name + ".png"))


# ------------------------------------------------------------------ evidence run (static camera, pans, walk)
func _run() -> void:
	for i in 4:
		await RenderingServer.frame_post_draw
	_save(full_vp, "full_1to1")
	var half := Vector2(640, 360) / ZOOM
	for e in [["nw", Vector2(0, 0)], ["ne", Vector2(PIC.x, 0)], ["sw", Vector2(0, PIC.y)], ["se", PIC], ["mid", PIC * 0.5]]:
		_show(e[1], 0.0, true)
		for i in 2:
			await RenderingServer.frame_post_draw
		_save(pan_vp, "pan_" + e[0])
		if out_dir != "":
			get_viewport().get_texture().get_image().save_png(out_dir.path_join("screen_%s.png" % e[0]))
			ref_vp.get_texture().get_image().save_png(out_dir.path_join("screen2d_%s.png" % e[0]))
			var tl: Vector2 = Vector2.ZERO if present_full else (cam_pos - half).floor()
			var tlf: Vector2 = cam_pos - half
			FileAccess.open(out_dir.path_join("pan_%s.json" % e[0]), FileAccess.WRITE).store_string(JSON.stringify({"window": [tl.x, tl.y, pan_vp.size.x, pan_vp.size.y], "tl": [tlf.x, tlf.y], "zoom": ZOOM, "screen_offset": [screen.position.x, screen.position.y]}))
	if not walking:
		get_tree().quit()
		return
	card.visible = true
	_place_card(feet)
	_show(feet, 0.0, true)


func _process(dt: float) -> void:
	if mode in ["play", "run"]:
		_play(dt)
		return
	if not walking or not card.visible or holding:
		return
	frame += 1
	times.append(RenderingServer.viewport_get_measured_render_time_gpu(pan_vp.get_viewport_rid()))
	var now := Time.get_ticks_usec()
	if last_us > 0:
		frame_us.append(now - last_us)
	last_us = now
	if seg + 1 < WALK.size():
		var to: Vector2 = WALK[seg + 1]
		var step := SPEED * dt
		var dv := to - feet
		if dv.length() <= step:
			feet = to
			seg += 1
		else:
			feet += dv.normalized() * step
		chibi.face(dv.normalized())
		chibi.chibi.move = 1.0
	else:
		chibi.chibi.move = 0.0
	_place_card(feet)
	_show(feet, dt)
	if frame % 12 == 0 and out_dir != "" and not perf:
		_shot_walk()
	if (seg + 1 >= WALK.size() and frame > 0) or (perf and frame >= 600):
		walking = false
		_finish()


## A walk snapshot: the pilot held still for a few frames (pose frozen, so the sprite viewport and the 3D frame
## show the same pose), the whole picture saved with the sprite and its feet for the 2D reference.
func _shot_walk() -> void:
	walk_shots += 1
	var n := "walk_%02d" % walk_shots
	holding = true
	chibi.process_mode = Node.PROCESS_MODE_DISABLED
	var fp := feet.round()
	for i in 3:
		await RenderingServer.frame_post_draw
	_save(full_vp, n)
	card_vp.get_texture().get_image().save_png(out_dir.path_join(n + "_card.png"))
	FileAccess.open(out_dir.path_join(n + ".json"), FileAccess.WRITE).store_string(JSON.stringify({"feet": [fp.x, fp.y]}))
	chibi.process_mode = Node.PROCESS_MODE_INHERIT
	holding = false


func _mean(a: Array) -> float:
	var s := 0.0
	for v in a:
		s += float(v)
	return s / maxf(1.0, a.size())


func _p95(a: Array) -> float:
	if a.is_empty():
		return 0.0
	var b := a.duplicate()
	b.sort()
	return float(b[int(b.size() * 0.95)])


func _finish() -> void:
	for i in 3:
		await RenderingServer.frame_post_draw
	if not perf:
		_shot_walk()
	await RenderingServer.frame_post_draw
	if out_dir != "":
		var s := 0.0
		for t in times:
			s += float(t)
		var cpu := RenderingServer.viewport_get_measured_render_time_cpu(pan_vp.get_viewport_rid())
		FileAccess.open(out_dir.path_join("perf.json"), FileAccess.WRITE).store_string(JSON.stringify({
			"frames": times.size(), "pan_view_gpu_ms_mean": s / maxf(1.0, times.size()), "pan_view_cpu_ms_last": cpu,
			"fps": Engine.get_frames_per_second(), "frame_ms_mean": _mean(frame_us) / 1000.0,
			"frame_ms_p95": _p95(frame_us) / 1000.0, "vsync_off": perf, "renderer": RenderingServer.get_current_rendering_method(),
			"adapter": RenderingServer.get_video_adapter_name()}))
	get_tree().quit()


# ------------------------------------------------------------------ editing the room: the proof that it's easy
func _node(name: String) -> Node3D:
	return room.find_child(name, true, false) as Node3D


## Before / after: the sofa corner (its set: sofa, armchair, coffee table and their shadows) slid one floor tile
## east, the pool table moved 1.5 m west and 1 m north, the plant west of the BRIEFING door duplicated onto open floor.
func _edit_demo() -> void:
	for i in 4:
		await RenderingServer.frame_post_draw
	_save(full_vp, "before")
	_node("set_sofa_corner").position += Vector3(1.0, 0, 0)
	_node("set_pool_table").position += Vector3(-1.5, 0, -1.0)
	var src := _node("set_plant_briefing_w")
	var dup := src.duplicate()
	dup.name = "set_plant_briefing_w_copy"
	src.get_parent().add_child(dup)
	dup.position = src.position + Vector3(-3.85, 0, 7.75)
	for i in 4:
		await RenderingServer.frame_post_draw
	_save(full_vp, "after")
	if out_dir != "":
		FileAccess.open(out_dir.path_join("edits.json"), FileAccess.WRITE).store_string(JSON.stringify({
			"set_sofa_corner": "+1.0 m X (one floor tile east)", "set_pool_table": "-1.5 m X, -1.0 m Z",
			"set_plant_briefing_w_copy": "a duplicate of set_plant_briefing_w, -3.85 m X, +7.75 m Z (open floor west of the mess mat)"}))
	get_tree().quit()


# ------------------------------------------------------------------ playable: collision from the model
## Walkable = the floor object's triangles (Y = 0); blocked = within BODY of the foot of any (near-)vertical face of
## the shell or of a prop, read from the meshes as they stand now (global transforms).
func _build_collision() -> void:
	floor_tris.clear()
	blockers.clear()
	for mi in room.find_children("*", "MeshInstance3D", true, false):
		var nm := String(mi.name)
		var info: Dictionary = OBJ["objects"].get(nm, {})
		var kind: String = info.get("kind", "")
		if kind in ["shadow", "void", ""]:
			continue
		var xf: Transform3D = mi.global_transform
		var faces: PackedVector3Array = mi.mesh.get_faces()
		var base := 0.0  # (a prop pulled toward the camera to stay in front of the wall it was painted over floats a
		if kind == "prop":  #  little: its own lowest point is its floor)
			base = INF
			for v in faces:
				base = minf(base, (xf * v).y)
		for i in range(0, faces.size(), 3):
			var a: Vector3 = xf * faces[i]
			var b: Vector3 = xf * faces[i + 1]
			var c: Vector3 = xf * faces[i + 2]
			if nm.begins_with("shell_floor"):
				floor_tris.append([Vector2(a.x, a.z), Vector2(b.x, b.z), Vector2(c.x, c.z)])
				continue
			var n := (b - a).cross(c - a)
			if n.length() < 1e-9 or absf(n.normalized().y) > 0.2:
				continue  # (tops and bottoms don't block)
			var lo := minf(a.y, minf(b.y, c.y))
			if lo > base + 0.05 or maxf(a.y, maxf(b.y, c.y)) < base + 0.02:
				continue  # (only faces that stand on the room's floor)
			var pts: Array = []
			for v in [a, b, c]:
				if v.y <= lo + 0.01:
					pts.append(Vector2(v.x, v.z))
			if pts.size() >= 2:
				blockers.append([pts[0], pts[1]])


func _on_floor(p: Vector2) -> bool:
	for t in floor_tris:
		if Geometry2D.point_is_inside_triangle(p, t[0], t[1], t[2]):
			return true
	return false


func _free(p: Vector2) -> bool:
	if not _on_floor(p):
		return false
	for s in blockers:
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, s[0], s[1])) < BODY:
			return false
	return true


func _start_play() -> void:
	for i in 3:
		await RenderingServer.frame_post_draw
	_build_collision()
	foot = _to_floor(RUN[0][0] if mode == "run" else Vector2(770, 745))
	card.visible = true
	feet = _to_pic(foot)
	_place_card(feet)
	_show(feet, 0.0, true)
	print("hub3d: %d walkable triangles, %d blocking face feet" % [floor_tris.size(), blockers.size()])


## One step: the input as on screen (up = north), at the lounge's speed in picture px / s, turned into metres at
## the pilot's depth; the whole step if free, else slide along X or Z (lounge.gd _slide).
func _play(dt: float) -> void:
	if not card.visible:
		return
	var input := Vector2.ZERO
	var run := false
	if mode == "run":
		frame += 1
		if run_i + 1 < RUN.size():
			var to: Vector2 = RUN[run_i + 1][0]
			var dv := to - feet
			if dv.length() < 6.0 or stuck > 20:  # (reached, or held by a wall for 2/3 s: on to the next)
				run_i += 1
				stuck = 0
			else:
				input = dv.normalized()
				run = RUN[run_i + 1][1]
		elif frame > 30:
			if frame > 30 + RUN.size() * 0:
				_end_run()
	else:
		input = Vector2(Input.get_action_strength("ui_right") - Input.get_action_strength("ui_left"),
			Input.get_action_strength("ui_down") - Input.get_action_strength("ui_up"))
		if Input.is_key_pressed(KEY_D): input.x += 1
		if Input.is_key_pressed(KEY_A): input.x -= 1
		if Input.is_key_pressed(KEY_S): input.y += 1
		if Input.is_key_pressed(KEY_W): input.y -= 1
		run = Input.is_key_pressed(KEY_SHIFT)
	var speed := SPEED if run else WALK_SPEED
	if input.length() > 0.1:
		input = input.limit_length(1.0)
		var f: float = C["f"]
		var d: float = float(C["C"][2]) - foot.z
		var v := input * speed * dt  # picture px this frame
		var step := Vector2(v.x * d / f, v.y * d * d / (f * float(C["C"][1])))  # -> metres (X, Z) at this depth
		var p := Vector2(foot.x, foot.z)
		if _free(p + step):
			p += step
		elif _free(p + Vector2(step.x, 0)):
			p += Vector2(step.x, 0)
		elif _free(p + Vector2(0, step.y)):
			p += Vector2(0, step.y)
		stuck = stuck + 1 if p.distance_to(Vector2(foot.x, foot.z)) < 1e-4 else 0
		foot = Vector3(p.x, 0, p.y)
		chibi.face(input)
		chibi.chibi.move = lerpf(chibi.chibi.move, speed / SPEED, minf(dt * 8.0, 1.0))
	else:
		chibi.chibi.move = lerpf(chibi.chibi.move, 0.0, minf(dt * 8.0, 1.0))
	feet = _to_pic(foot)
	if mode == "run" and frame % 30 == 0:
		print("run t=%.1f wp=%d feet=%s" % [frame / 30.0, run_i, feet.round()])
	_place_card(feet)
	_show(feet, dt)


var _ending := false


func _end_run() -> void:
	if _ending:
		return
	_ending = true
	for i in 45:  # (a moment at the door)
		await RenderingServer.frame_post_draw
	get_tree().quit()
