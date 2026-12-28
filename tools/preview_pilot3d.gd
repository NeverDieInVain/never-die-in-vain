extends SceneTree
## The 3D pilot figures (scripts/pilot_figure.gd) beside their lounge chibis: per pilot, the lobby
## sprite (ChibiSprite's rig, upscaled), the figure full length (3/4 front) and a head close-up
## (front and 3/4 back). Also a sheet of the animations and the far LOD.
## Usage: godot --path . --resolution 1280x720 -s tools/preview_pilot3d.gd -- <out_dir> [ids,...] [turn]
##   ids: s1..s8 (Hotaru), 01..03 (the Zero wing), gen0..gen3 (generated), me (the default look),
##   frog, apu, peepo, wojak, doomer, doge, chad (the meme heads on a default suit; adds a squirm cell),
##   fem / man (the default look, female / male); any id + ":harness" wears the generic/standby
##   flight harness instead of the fortified suit; ":hardsuit/<trim>/<RANK>" the hardsuit in a trim
##   (ChibiOutfits.TRIMS id, empty = the own colour) and rank (ChibiOutfits.RANK_MARKS).
## "heads": <out_dir>/pilot_heads.png, the head close per id (front, 3/4 left, 3/4 right, side).
## Writes <out_dir>/pilot_<id>.png, <out_dir>/pilots_sheet.png, <out_dir>/pilot_anims.png and
## prints each look's tris. "turn": instead <out_dir>/pilot_turnaround.png: the concept art
## (docs/art/pilots/fortified_suit_concept.png) beside a row per id: the lobby chibi, front, 3/4,
## side, back, a close 3/4 of the head and chest, a close shoulder plate from above; a height
## ruler (0.5 m marks) behind each.

const BG := Color("#565a63")
const CELL := Vector2i(260, 400)
const HEAD := Vector2i(260, 260)

var out_dir := "shots/pilots3d"
var ids: Array = ["s1", "s2", "s3", "s4", "s5", "s6", "s7", "s8", "01", "02", "03", "gen0", "gen1", "gen2", "gen3"]
var frames := 0
var jobs: Array = []  # [{id, vps: [SubViewport...], figs}]
var anim_vps: Array = []
var PF  # scripts/pilot_figure.gd (loaded once the autoloads are up)


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out_dir = a[0]
	if a.size() > 1:
		ids = Array(a[1].split(","))
	turn = a.size() > 2 and a[2] == "turn"
	bust_mode = a.size() > 2 and a[2] == "bust"
	cmp_mode = a.size() > 2 and a[2] == "cmp"
	anim_mode = a.size() > 2 and a[2] == "anim"
	heads_mode = a.size() > 2 and a[2] == "heads"
	DirAccess.make_dir_recursive_absolute(out_dir)


var turn := false
var bust_mode := false
var cmp_mode := false
var anim_mode := false
var heads_mode := false
const CELLH := Vector2i(260, 300)


## "heads" mode: a row per id, the head close: front, 3/4 left, 3/4 right, side. Writes <out_dir>/pilot_heads.png.
func _heads_setup() -> void:
	for id in ids:
		var lk := _look(id)
		var j := {"id": id, "vps": []}
		for yaw: float in [PI, PI + 0.75, PI - 0.75, PI * 1.5]:
			var v := _vp(CELLH)
			var f = _figure(v, lk, yaw)
			var hy: float = f.height * 0.9
			_cam(v, Vector3(0, hy + 0.02, 0.95), Vector3(0, hy - 0.01, 0), 20.0)
			j["vps"].append(v)
		jobs.append(j)


func _heads_save() -> void:
	var sheet := Image.create(CELLH.x * 4, CELLH.y * jobs.size(), false, Image.FORMAT_RGBA8)
	sheet.fill(BG)
	var y := 0
	for j in jobs:
		for i in (j["vps"] as Array).size():
			var im := _img(j["vps"][i])
			sheet.blit_rect(im, Rect2i(Vector2i.ZERO, im.get_size()), Vector2i(CELLH.x * i, y))
		y += CELLH.y
	sheet.save_png(out_dir + "/pilot_heads.png")
	print("PILOT3D wrote ", out_dir + "/pilot_heads.png")
const CELLT := Vector2i(240, 440)


func _look(id: String) -> Dictionary:
	if id.contains("@"):  # (fem@1:meshy_gel: a look's bust 0..1 set)
		var parts := id.split("@")
		var tail := String(parts[1])
		var lkb := _look(String(parts[0]) + (":" + tail.get_slice(":", 1) if tail.contains(":") else "")).duplicate()
		lkb["bust"] = float(tail.get_slice(":", 0))
		return lkb
	if id.contains(":"):
		var lk := _look(id.get_slice(":", 0)).duplicate()  # (look_for's looks are read-only)
		var of := id.get_slice(":", 1)  # (hardsuit/<trim>/<RANK>: ChibiOutfits.TRIMS id or "" = own colour, RANK_MARKS)
		lk["outfit"] = of.get_slice("/", 0)
		if of.get_slice_count("/") > 1 and of.get_slice("/", 1) != "":
			lk["trim"] = of.get_slice("/", 1)
		if of.get_slice_count("/") > 2:
			lk["rank"] = of.get_slice("/", 2)
		return lk
	if id == "fem":  # (the concept's PILOT 01: the Zero wing's 01, a red bob, amber eyes)
		var lk: Dictionary = PF.look_for("01").duplicate()
		lk["body"] = "female"
		return lk
	if id == "man":  # (the concept's PILOT 02: short brown hair, blue eyes)
		var lk := Chibi.default_look()
		lk["body"] = "male"
		lk["hair"] = "#5a3a26"
		return lk
	if id.begins_with("s"):
		return PF.look_for(id.to_upper())
	if id.begins_with("gen"):
		var rng := RandomNumberGenerator.new()
		rng.seed = 1000 + int(id.substr(3)) * 77
		return Chibi.random_look(rng)
	if id == "me":
		return Chibi.default_look()
	if id in PF.MEME_HEADS:
		var lk := Chibi.default_look()
		lk["head"] = id
		lk["body"] = "male" if id in ["wojak", "doomer", "chad"] else "female"
		return lk
	return PF.look_for(id)


func _vp(sz: Vector2i) -> SubViewport:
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
	sun.light_energy = 1.0
	vp.add_child(sun)
	return vp


func _cam(vp: SubViewport, eye: Vector3, at: Vector3, fov: float) -> void:
	var cam := Camera3D.new()
	cam.fov = fov
	vp.add_child(cam)
	cam.look_at_from_position(eye, at)
	cam.current = true


func _figure(vp: SubViewport, lk: Dictionary, yaw: float, anim := "idle") -> Node3D:
	var f = PF.make(lk)
	f.anim = anim
	f.rotation.y = yaw
	vp.add_child(f)
	return f


## A height ruler at x (m): a pole with a mark every 0.1 m, longer every 0.5 m.
func _ruler(vp: SubViewport, x: float) -> void:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.85, 0.85, 0.8)
	for i in 19:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		var big := i % 5 == 0
		bm.size = Vector3(0.12 if big else 0.05, 0.006 if big else 0.004, 0.004)
		mi.mesh = bm
		mi.material_override = m
		mi.position = Vector3(x, i * 0.1, -0.4)
		vp.add_child(mi)
	var pole := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(0.006, 1.8, 0.004)
	pole.mesh = pm
	pole.material_override = m
	pole.position = Vector3(x, 0.9, -0.4)
	vp.add_child(pole)


func _chibi_vp(lk: Dictionary) -> SubViewport:
	var cv := SubViewport.new()
	var px := ChibiSprite.sprite_size(Vector2i(80, 104))
	cv.size = px
	cv.own_world_3d = true
	cv.transparent_bg = false
	cv.msaa_3d = Viewport.MSAA_DISABLED
	cv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(cv)
	var ch := Chibi.new()
	cv.add_child(ch)
	ch.setup(lk)
	ch.rotation.y = PI
	ChibiSprite.add_rig(cv, px)
	var bgc := WorldEnvironment.new()
	bgc.environment = Environment.new()
	bgc.environment.background_mode = Environment.BG_COLOR
	bgc.environment.background_color = BG
	bgc.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	bgc.environment.ambient_light_color = Color(0.85, 0.82, 0.8)
	bgc.environment.ambient_light_energy = 0.75
	cv.add_child(bgc)
	return cv


func _img(vp: SubViewport) -> Image:
	var im: Image = vp.get_texture().get_image()
	im.convert(Image.FORMAT_RGBA8)
	return im


func _turn_setup() -> void:
	for id in ids:
		var lk := _look(id)
		var j := {"id": id, "vps": [_chibi_vp(lk)]}
		for yaw: float in [PI, PI + 0.6, PI * 1.5, 0.0]:
			var v := _vp(CELLT)
			var f = _figure(v, lk, yaw)
			j["tris"] = [f.tris, f.far_tris]
			j["h"] = f.height
			_ruler(v, -0.42)
			_cam(v, Vector3(0, 0.88, 5.6), Vector3(0, 0.86, 0), 20.0)
			j["vps"].append(v)
		var c := _vp(CELLT)
		var fc = _figure(c, lk, PI + 0.45)
		var hy: float = fc.height * 0.8
		_cam(c, Vector3(0, hy + 0.05, 1.75), Vector3(0, hy - 0.08, 0), 24.0)
		j["vps"].append(c)
		# the shoulder plate (the hardsuit's RANK), close, from a little above
		var c2 := _vp(CELLT)
		var fs = _figure(c2, lk, PI + 1.0)
		var sy: float = fs.height * 0.82
		_cam(c2, Vector3(0.05, sy + 0.35, 1.0), Vector3(-0.12, sy - 0.02, 0), 22.0)
		j["vps"].append(c2)
		jobs.append(j)


func _turn_save() -> void:
	var rows := jobs.size()
	var H := CELLT.y * rows
	var con := Image.load_from_file(ProjectSettings.globalize_path("res://docs/art/pilots/fortified_suit_concept.png"))
	var cw := 0
	if con != null and not con.is_empty():
		con.convert(Image.FORMAT_RGBA8)
		cw = int(con.get_width() * float(H) / con.get_height())
		con.resize(cw, H, Image.INTERPOLATE_LANCZOS)
	var W := cw + CELLT.x * 7
	var sheet := Image.create(W, H, false, Image.FORMAT_RGBA8)
	sheet.fill(BG)
	if cw > 0:
		sheet.blit_rect(con, Rect2i(Vector2i.ZERO, con.get_size()), Vector2i.ZERO)
	var y := 0
	for j in jobs:
		var vps: Array = j["vps"]
		var chi := _img(vps[0])
		var k := mini(CELLT.x / chi.get_width(), CELLT.y / chi.get_height())
		chi.resize(chi.get_width() * k, chi.get_height() * k, Image.INTERPOLATE_NEAREST)
		sheet.blit_rect(chi, Rect2i(Vector2i.ZERO, chi.get_size()), Vector2i(cw + (CELLT.x - chi.get_width()) / 2, y + (CELLT.y - chi.get_height()) / 2))
		for i in range(1, vps.size()):
			var im := _img(vps[i])
			sheet.blit_rect(im, Rect2i(Vector2i.ZERO, im.get_size()), Vector2i(cw + CELLT.x * i, y))
		print("PILOT3D %-12s %.2f m  tris near %d far %d" % [j["id"], j["h"], j["tris"][0], j["tris"][1]])
		var tmp = PF.make(_look(j["id"]))
		var e: Dictionary = PF._entry(tmp.look)
		tmp.free()
		var br := []
		for lod in ["near", "far"]:
			for pn in e[lod]:
				var mesh: ArrayMesh = e[lod][pn]
				br.append("%s %s %d" % [lod, pn, mesh.surface_get_array_index_len(0) / 3])
		print("PILOT3D   ", ", ".join(br))
		y += CELLT.y
	sheet.save_png(out_dir + "/pilot_turnaround.png")
	print("PILOT3D wrote ", out_dir)


## "bust" mode: the female figure (the concept's PILOT 01) at look.bust 0, 0.5 and 1 (rows) in
## side, 3/4 front and front views (columns), the same lighting, each labelled with the value and
## the swell in cm (PilotFigure._body_dims: 4 + 5 x bust). Writes <out_dir>/bust_range.png.
const CELLB := Vector2i(300, 400)


func _bust_setup() -> void:
	for bv: float in [0.0, 0.5, 1.0]:
		var lk := _look(ids[0] if String(ids[0]).begins_with("fem") or String(ids[0]).begins_with("s") else "fem")
		lk["bust"] = bv
		for yaw: float in [PI * 1.5 - 0.3, PI + 0.6, PI]:  # (the side a little from the front: past the arm)
			var v := _vp(CELLB)
			var f = _figure(v, lk, yaw)
			var h: float = f.height
			_cam(v, Vector3(0, h * 0.78, 2.9), Vector3(0, h * 0.72, 0), 21.0)
			var lab := Label.new()
			# (a Meshy body's own base swell from its rig, meshy_pilot.py's bust_base_cm; else the 4 cm)
			var base: float = float((f._rig as Dictionary).get("bust_base_cm", 4.0))
			lab.text = "bust %.1f  (%.1f cm)" % [bv, base + 5.0 * bv]
			lab.position = Vector2(8, 6)
			lab.add_theme_font_size_override("font_size", 18)
			lab.add_theme_color_override("font_color", Color(0.95, 0.95, 0.9))
			v.add_child(lab)
			anim_vps.append(v)


func _bust_save() -> void:
	var sheet := Image.create(CELLB.x * 3, CELLB.y * 3, false, Image.FORMAT_RGBA8)
	for i in anim_vps.size():
		var im := _img(anim_vps[i])
		sheet.blit_rect(im, Rect2i(Vector2i.ZERO, im.get_size()), Vector2i((i % 3) * CELLB.x, (i / 3) * CELLB.y))
	sheet.save_png(out_dir + "/bust_range.png")
	print("PILOT3D wrote ", out_dir + "/bust_range.png")


## "cmp" mode: a row per id (fem / man): the concept's own pilot (PILOT 01 / 02: the full figure,
## the head and chest close-ups), then ours front, 3/4, side, a close 3/4 of the chest and
## shoulder, and a close side view of the forearm and hand. Writes <out_dir>/pilot_compare.png.
const CELLC := Vector2i(260, 470)


func _cmp_setup() -> void:
	for id in ids:
		var lk := _look(id)
		var j := {"id": id, "vps": [], "male": String(lk.get("body", "female")) == "male"}
		for yaw: float in [PI, PI + 0.6, PI * 1.5]:
			var v := _vp(CELLC)
			var f = _figure(v, lk, yaw)
			j["tris"] = [f.tris, f.far_tris]
			_cam(v, Vector3(0, 0.88, 5.0), Vector3(0, 0.84, 0), 21.0)
			j["vps"].append(v)
		var c := _vp(CELLC)
		var fc = _figure(c, lk, PI + 0.55)
		var hy: float = fc.height
		_cam(c, Vector3(0, hy * 0.82, 1.45), Vector3(0, hy * 0.74, 0), 26.0)
		j["vps"].append(c)
		var a := _vp(CELLC)
		var fa = _figure(a, lk, PI * 0.5 + 0.4)  # (its left side to the camera, a little of the front)
		var el := Vector3(0.07, hy * 0.47, 0.17)
		_cam(a, el + Vector3(0.0, 0.05, 1.05), el, 30.0)
		j["vps"].append(a)
		jobs.append(j)


func _cmp_save() -> void:
	var con := Image.load_from_file(ProjectSettings.globalize_path("res://docs/art/pilots/fortified_suit_concept.png"))
	con.convert(Image.FORMAT_RGBA8)
	var cw := 0
	var crops := []
	for j in jobs:
		var r := Rect2i(180, 0 if not j["male"] else 600, 507, 597)
		var im := con.get_region(r)
		var w := int(r.size.x * float(CELLC.y) / r.size.y)
		im.resize(w, CELLC.y, Image.INTERPOLATE_LANCZOS)
		cw = maxi(cw, w)
		crops.append(im)
	var sheet := Image.create(cw + CELLC.x * 5, CELLC.y * jobs.size(), false, Image.FORMAT_RGBA8)
	sheet.fill(BG)
	for i in jobs.size():
		var j: Dictionary = jobs[i]
		sheet.blit_rect(crops[i], Rect2i(Vector2i.ZERO, crops[i].get_size()), Vector2i(0, i * CELLC.y))
		for k in (j["vps"] as Array).size():
			var im := _img(j["vps"][k])
			sheet.blit_rect(im, Rect2i(Vector2i.ZERO, im.get_size()), Vector2i(cw + k * CELLC.x, i * CELLC.y))
		print("PILOT3D %-12s tris near %d far %d" % [j["id"], j["tris"][0], j["tris"][1]])
	sheet.save_png(out_dir + "/pilot_compare.png")
	print("PILOT3D wrote ", out_dir + "/pilot_compare.png")


## "anim" mode: a row per id, the poses idle / walk / run / climb / sit / squirm / dead, 3/4 from the
## side, larger cells (seams at the joints show). Writes <out_dir>/pilot_anim_sheet.png.
const CELLA := Vector2i(280, 430)
const ANIMS := ["idle", "walk", "run", "climb", "sit", "squirm", "dead"]


func _anim_setup() -> void:
	for id in ids:
		for an: String in ANIMS:
			var v := _vp(CELLA)
			var f = _figure(v, _look(id), PI * 0.5 + 0.55, an)
			_cam(v, Vector3(0, 1.0, 4.4), Vector3(0, 0.8, 0), 27.0)
			var lab := Label.new()
			lab.text = "%s  %s" % [id, an]
			lab.position = Vector2(8, 6)
			lab.add_theme_font_size_override("font_size", 16)
			lab.add_theme_color_override("font_color", Color(0.95, 0.95, 0.9))
			v.add_child(lab)
			anim_vps.append(v)


func _anim_save() -> void:
	var n := ANIMS.size()
	var sheet := Image.create(CELLA.x * n, CELLA.y * ids.size(), false, Image.FORMAT_RGBA8)
	for i in anim_vps.size():
		var im := _img(anim_vps[i])
		sheet.blit_rect(im, Rect2i(Vector2i.ZERO, im.get_size()), Vector2i((i % n) * CELLA.x, (i / n) * CELLA.y))
	sheet.save_png(out_dir + "/pilot_anim_sheet.png")
	print("PILOT3D wrote ", out_dir + "/pilot_anim_sheet.png")


func _process(_dt: float) -> bool:
	frames += 1
	if heads_mode:
		if frames == 1:
			PF = load("res://scripts/pilot_figure.gd")
			_heads_setup()
		elif frames >= 40:
			_heads_save()
			return true
		return false
	if anim_mode:
		if frames == 1:
			PF = load("res://scripts/pilot_figure.gd")
			_anim_setup()
		elif frames >= 50:
			_anim_save()
			return true
		return false
	if cmp_mode:
		if frames == 1:
			PF = load("res://scripts/pilot_figure.gd")
			_cmp_setup()
		elif frames >= 40:
			_cmp_save()
			return true
		return false
	if bust_mode:
		if frames == 1:
			PF = load("res://scripts/pilot_figure.gd")
			_bust_setup()
		elif frames >= 40:
			_bust_save()
			return true
		return false
	if turn:
		if frames == 1:
			PF = load("res://scripts/pilot_figure.gd")
			_turn_setup()
		elif frames >= 40:
			_turn_save()
			return true
		return false
	if frames == 1:
		PF = load("res://scripts/pilot_figure.gd")
		for id in ids:
			var lk := _look(id)
			var j := {"id": id, "vps": []}
			# the lobby chibi
			var cv := SubViewport.new()
			var px := ChibiSprite.sprite_size(Vector2i(80, 104))
			cv.size = px
			cv.own_world_3d = true
			cv.transparent_bg = false
			cv.msaa_3d = Viewport.MSAA_DISABLED
			cv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
			root.add_child(cv)
			var ch := Chibi.new()
			cv.add_child(ch)
			ch.setup(lk)
			ch.rotation.y = PI
			ChibiSprite.add_rig(cv, px)
			var bgc := WorldEnvironment.new()
			bgc.environment = Environment.new()
			bgc.environment.background_mode = Environment.BG_COLOR
			bgc.environment.background_color = BG
			bgc.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
			bgc.environment.ambient_light_color = Color(0.85, 0.82, 0.8)
			bgc.environment.ambient_light_energy = 0.75
			cv.add_child(bgc)
			j["vps"].append(cv)
			# full length, 3/4 front
			var v1 := _vp(CELL)
			var f = _figure(v1, lk, PI + 0.5)
			j["ms"] = PF.build_ms
			_cam(v1, Vector3(0, 1.15, 4.6), Vector3(0, 0.86, 0), 26.0)
			j["vps"].append(v1)
			j["tris"] = [f.tris, f.far_tris]
			# the head, front
			var v2 := _vp(HEAD)
			_figure(v2, lk, PI + 0.15)
			var hh: float = f.height  # (the head at the figure's own height)
			_cam(v2, Vector3(0, hh - 0.08, 0.8), Vector3(0, hh - 0.15, 0), 22.0)
			j["vps"].append(v2)
			# the head, 3/4 back
			var v3 := _vp(HEAD)
			_figure(v3, lk, -0.9)
			_cam(v3, Vector3(0, hh - 0.03, 0.95), Vector3(0, hh - 0.17, 0), 24.0)
			j["vps"].append(v3)
			jobs.append(j)
		# the animations (the first id), and the far LOD
		var lk0 := _look(ids[0])
		for an in ["idle", "walk", "run", "climb", "sit", "squirm", "dead", "far"]:
			var v := _vp(CELL)
			var f = _figure(v, lk0, PI * 0.5 + 0.3 if an != "far" else PI + 0.5, an if an != "far" else "idle")
			if an == "far":
				_cam(v, Vector3(0, 1.15, 4.6) * 7.0, Vector3(0, 0.86, 0), 26.0 / 7.0)
			else:
				_cam(v, Vector3(0, 1.15, 4.6), Vector3(0, 0.86, 0), 26.0)
			anim_vps.append(v)
		return false
	if frames < 40:
		return false
	var sheet := Image.create(CELL.x * 2 + HEAD.x * 2, CELL.y * jobs.size(), false, Image.FORMAT_RGBA8)
	sheet.fill(BG)
	var y := 0
	for j in jobs:
		var row := Image.create(CELL.x * 2 + HEAD.x * 2, CELL.y, false, Image.FORMAT_RGBA8)
		row.fill(BG)
		var vps: Array = j["vps"]
		var chi: Image = (vps[0] as SubViewport).get_texture().get_image()
		chi.convert(Image.FORMAT_RGBA8)
		var k := mini(CELL.x / chi.get_width(), CELL.y / chi.get_height())
		chi.resize(chi.get_width() * k, chi.get_height() * k, Image.INTERPOLATE_NEAREST)
		row.blit_rect(chi, Rect2i(Vector2i.ZERO, chi.get_size()), Vector2i((CELL.x - chi.get_width()) / 2, (CELL.y - chi.get_height()) / 2))
		var x := CELL.x
		for i in range(1, 4):
			var im: Image = (vps[i] as SubViewport).get_texture().get_image()
			im.convert(Image.FORMAT_RGBA8)
			row.blit_rect(im, Rect2i(Vector2i.ZERO, im.get_size()), Vector2i(x, 0))
			x += im.get_width()
		row.save_png("%s/pilot_%s.png" % [out_dir, j["id"]])
		sheet.blit_rect(row, Rect2i(Vector2i.ZERO, row.get_size()), Vector2i(0, y))
		y += CELL.y
		print("PILOT3D %-5s %-8s tris near %d far %d  built in %.1f ms" % [j["id"], PF.hair_kind(_look(j["id"])), j["tris"][0], j["tris"][1], j["ms"]])
	sheet.save_png(out_dir + "/pilots_sheet.png")
	var an := Image.create(CELL.x * anim_vps.size(), CELL.y, false, Image.FORMAT_RGBA8)
	for i in anim_vps.size():
		var im: Image = (anim_vps[i] as SubViewport).get_texture().get_image()
		im.convert(Image.FORMAT_RGBA8)
		an.blit_rect(im, Rect2i(Vector2i.ZERO, im.get_size()), Vector2i(i * CELL.x, 0))
	an.save_png(out_dir + "/pilot_anims.png")
	print("PILOT3D wrote ", out_dir)
	return true
