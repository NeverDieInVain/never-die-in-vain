class_name IsoRoom
extends Node3D
## A base room in the isometric Warm Anime style (docs/art/iso_style/STYLE_GUIDE.md), put together from the iso kit's
## pieces by a layout file (data/iso_rooms/<room>.json): every wall run, floor slab, decal and prop is its own glb
## (tools/blender/iso_kit.py), so a room is edited by moving entries, never by repainting.
## Layout: {"size": [w, d] m, "pieces": [{"p": kit piece, "at": [x, z], "yaw": degrees}], "props": [... "seat": true
## for a chair]}. The room's floor is x 0..w, z 0..d, the north wall along z 0 and the west wall along x 0 (the two the
## iso camera sees); a piece's yaw turns it about its own origin.

const KIT := "res://assets/iso/kit/%s.glb"
const PROPS := "res://assets/iso/props/%s.glb"
## THE PROP STYLE (the Developer 2026-10-30: "a new class of assets via sunburst-->meshy, sliiightly more cartoonish and
## still pixely ... I may swap or keep what we have"): "toon" takes a prop's toon_<prop>.glb where there is one (the
## TAB menu's PROPS row, saved in PROP_CFG; --props=toon / --props=classic for one run)
const PROP_CFG := "user://iso_props.cfg"
static var prop_style := ""


static func style() -> String:
	if prop_style == "":
		# (the default: "authored" since 2026-11-30, the Developer of the Meshy sets: "blurry and mushy and not even 90
		# degreed": the props rebuilt square, tools/blender/authored_props.py, ap_<prop>.glb; where there is none yet, the
		# toon piece, then the classic. A saved "toon" from before is read as the new default: "set" 2 marks a choice made
		# since.)
		prop_style = "authored"
		var cf := ConfigFile.new()
		if cf.load(PROP_CFG) == OK and int(cf.get_value("props", "set", 1)) >= 2:
			prop_style = String(cf.get_value("props", "style", "authored"))
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--props="):
				prop_style = a.substr(8)
	return prop_style


static func set_style(s: String) -> void:
	prop_style = s
	var cf := ConfigFile.new()
	cf.set_value("props", "style", s)
	cf.set_value("props", "set", 2)
	cf.save(PROP_CFG)


## The props kept as they were under the "authored" style (the Developer 2026-11-30, of the remodel: "some rooms were
## mostly fine"): data/iso_rooms/prop_keep.json {"old": ["plant", "armchair", ...]}: those take their toon / classic
## model still. Empty: every prop that has an authored model uses it.
static var _keep_old: Array = []
static var _keep_read := false


static func keep_old() -> Array:
	if not _keep_read:
		_keep_read = true
		if FileAccess.file_exists("res://data/iso_rooms/prop_keep.json"):
			var d = Mods.read_json("res://data/iso_rooms/prop_keep.json")
			if d is Dictionary:
				_keep_old = d.get("old", [])
				_built = d.get("built", [])
	return _keep_old


## Props listed in prop_keep.json's "built" take the code-built ap_<prop>.glb over the Meshy hq_ one (the shower, rebuilt
## for the 2026-12-01 report "wall dividers in showers are low quality").
static var _built: Array = []


static func prop_path(p: String) -> String:
	# (the authored set: the Meshy model made from the code-built one where there is one, hq_<prop>.glb, the Developer
	# 2026-11-30: "any asset you replaced needed an equivalent high quality model from meshy not just code"; else the
	# code-built ap_<prop>.glb)
	if style() == "authored" and not keep_old().has(p) and ResourceLoader.exists(PROPS % ("hq_" + p)) and not _built.has(p):
		return PROPS % ("hq_" + p)
	if style() == "authored" and not keep_old().has(p) and ResourceLoader.exists(PROPS % ("ap_" + p)):
		return PROPS % ("ap_" + p)
	if style() != "classic" and ResourceLoader.exists(PROPS % ("toon_" + p)):
		return PROPS % ("toon_" + p)
	if not ResourceLoader.exists(PROPS % p) and ResourceLoader.exists(PROPS % ("ap_" + p)):
		return PROPS % ("ap_" + p)  # (a piece only the authored set has: the wall pipes)
	return PROPS % p
## Each seat prop's seat surface (m, at scale 1, measured off the models 2026-10-30): a chair's place sits the chibi ON
## it (her hips lifted to it, legs dangling: ChibiLobby / IsoWalker by seat_drop), not sunk into it at floor-chair height.
const SEAT_Y := {"bench": 0.45, "lsofa": 0.42, "sofa": 0.45, "armchair": 0.45, "chair": 0.35, "mess_chair": 0.42,
	"class_chair": 0.49, "office_chair": 0.52, "hh_bench": 0.32}

var data: Dictionary
var seats: Array = []  # [Vector3 position, yaw (radians)] of each chair marked "seat"
var props: Array[Node3D] = []  # the furniture (the outline's targets: IsoTest)
## THE SLIDING DOOR (layout "door": {"at", "yaw", "centre"}, the Developer 2026-10-29: "the door could be a little nicer
## (slide open)"): over the door piece's own painted leaves, two leaves cut from the same texture slide apart into the
## wall (each shrinking from its middle edge, as a pocket door: the frame stays), a dark doorway behind. set_door(0..1).
const DOOR_TEX := "res://assets/iso/tex/door%s.png"  # (the room's kit: "" warm, "_cool" steel; layout "kit")
const LEAF_PX := Rect2(19, 44, 90, 131)  # the leaves' box on the 128 x 179 door texture (tools/iso/doors.py's door)
const DOOR_TEX_SIZE := Vector2(128, 179)
## The doorway's dark and the sliding leaves, this far out from the door piece's face (which has the shut door painted
## on it): 4 and 8 mm z-fought under the far orthographic camera, the painted door speckling through the dark of an
## open doorway (the Developer 2026-10-31: "doors have another door layer beneath when opened").
const DOOR_BACK_Z := 0.03
const DOOR_LEAF_Z := 0.045
## (2026-10-29, the Developer: "connect them": a room has any number of doors, layout "doors": [{"at", "yaw",
## "centre", "locked"}] (the old single "door" still read); each: {"root", "leaves", "centre" (local), "t", "locked"})
var doors: Array = []
var door_centre := Vector3.ZERO  # (the first door's: the single-room lobby's)
## THE CUT-AWAY (2026-10-29, the Developer: "consider Crusader: No Remorse type wall use and perspective"): the base is
## one continuous floor plan; a wall between her and the camera (south / east of her, or any wall of a room lying
## south / east of hers) drops to a low stub, as Crusader's, so the next room reads through it. Each wall piece, door
## and wall decal: [node, "n" (along z = c) / "w" (along x = c) / "c" (the corner), c, height, y, cut]
var _walls: Array = []
const STUB := 0.3  # m: a cut wall's height
## the low rim along the room's south and east edges (the walls you never see whole), skipping the metres another room's
## wall already stands on (the base fills rim_skip {"s": [metre, ...], "e": [...]} before the room is added)
var rim_skip := {"s": [], "e": []}
var rng := RandomNumberGenerator.new()  # (the walls' and floor's tints)
## THE SEATED-VIEW WALL (the Developer 2026-10-29: "build an east wall"): the iso view cuts the near walls away, but seated
## the camera turns north and the room's east side showed void; pieces / decals marked "seated": true sit under
## seated_only, hidden in the iso view, shown by show_seated()
var seated_only: Node3D


static func open(room: String) -> IsoRoom:
	var r := IsoRoom.new()
	r.name = "IsoRoom_" + room
	r.data = Mods.read_json("res://data/iso_rooms/%s.json" % room)
	return r


func _ready() -> void:
	seated_only = Node3D.new()
	seated_only.name = "SeatedOnly"
	seated_only.visible = false
	add_child(seated_only)
	rng.seed = hash(name)
	if data.get("skin_trial", false):  # (the trial's cool set: steel trim and caps, a cold sun)
		var args := OS.get_cmdline_user_args()
		if "--skin-light=cool" in args:
			data["sun"] = {"color": [0.82, 0.9, 1.0], "energy": float((data.get("sun", {}) as Dictionary).get("energy", 0.6))}
		if "--skin-kit=_cool" in args:
			data["kit"] = "_cool"
			for e in data["pieces"]:
				if String(e["p"]) in ["wall_1", "corner"]:
					e["p"] = String(e["p"]) + "_cool"
	for e in data.get("pieces", []):
		var n := _place(KIT % String(e["p"]), e)
		var yaw := int(round(float(e.get("yaw", 0.0))))
		if not _unclip(n, String(e["p"]), yaw):
			continue  # (a floor slab wholly under another: not laid)
		if yaw == 90 and not String(e["p"]).begins_with("floor"):
			n.position.x += 0.006  # (a west wall a hair out from its line: where another room's north wall ends on it, the
			# two faces don't share a plane and flicker, the Developer 2026-10-30, the quarters corridor's door)
		elif yaw == 0 and not String(e["p"]).begins_with("floor"):
			n.position.z += 0.004  # (a north wall a hair forward: the end of a west wall standing on its line, the corridor's
			# door jamb, sat in the north wall's face and flickered there, the Developer 2026-10-30 "still flickering")
		_register_wall(n, e)
		# (the Developer 2026-10-29: "give the walls and floor a bit of texture variation": each wall / floor piece of a
		# room that asks for it a touch lighter or darker than its neighbours, so the repeats don't read as one stamp)
		if float(data.get("vary", 0.0)) > 0.0 and (String(e["p"]).begins_with("wall") or String(e["p"]).begins_with("floor_2x2")):
			# (the floor's slabs a quarter as much, the Developer 2026-10-30: "a lot of square lighting": each 2 m slab a
			# shade off its neighbours read as square pools of light)
			_tint(n, 1.0 + rng.randf_range(-1.0, 1.0) * float(data["vary"]) * (0.25 if String(e["p"]).begins_with("floor") else 1.0))
	if _trimmed and not data.has("floor_tex"):  # (a trimmed slab's own picture would be squeezed: the kit's floor laid in world metres)
		data["floor_tex"] = "res://assets/iso/kit/floor_2x2%s_floor%s.png" % [String(data.get("kit", "")), String(data.get("kit", ""))]
		data["floor_m"] = 2.0
	for e in data.get("decals", []):
		_decal(e)
	for e in data.get("props", []):
		var n := _place(String(e["src"]) if e.has("src") else prop_path(String(e["p"])), e)  # ("src": a model of its own, the bedrooms')
		props.append(n)
		var yw := deg_to_rad(float(e.get("yaw", 0.0)))
		var sy := float(SEAT_Y.get(String(e.get("p", "")), 0.0)) * float(e.get("scale", 1.0))  # (its seat's height)
		if e.has("seats"):  # (a sofa: its places, [x, z, yaw] in the prop's own metres and degrees)
			for st in e["seats"]:  # ([x, z, yaw, seat height]; the seat's place kept in the prop's own frame: "local")
				var h := float(st[3]) if st.size() > 3 else sy
				seats.append([n.position + Vector3(float(st[0]), 0.0, float(st[1])).rotated(Vector3.UP, yw) + Vector3(0, h, 0),
					yw + deg_to_rad(float(st[2])), n, Vector3(float(st[0]), h, float(st[1])), deg_to_rad(float(st[2]))])
		elif e.get("seat", false):
			seats.append([n.position + Vector3(0, sy, 0), yw, n, Vector3(0, sy, 0), 0.0])
	for d in data.get("doors", [data["door"]] if data.has("door") else []):
		_make_door(d)
	if not doors.is_empty():
		door_centre = doors[0]["centre"]
	_make_rim()
	_skin()
	_hole_doors()
	if data.has("tsf"):  # (the hangar: the TSF in its bay, the game's own model, at the room's scale)
		var t: Dictionary = data["tsf"]
		var mech := MechModel.new()
		var at: Array = t["at"]
		mech.position = Vector3(float(at[0]), 0.0, float(at[1]))
		mech.rotation.y = deg_to_rad(float(t.get("yaw", 0.0)))
		mech.scale = Vector3.ONE * float(t.get("scale", 0.42))
		add_child(mech)


## NO TWO SURFACES IN ONE PLANE (the Developer 2026-11-30: "when two rectangle textures are overlaid anywhere, there is Z
## clipping and its pretty endemic"; docs/lobby_audit/AUDIT.md: 104 m2 of floor slabs laid twice, wall tops and corner
## posts sharing a face where rooms meet, decals level with each other). As a piece is placed:
##   * a floor slab over ground an earlier slab covers is cut back to the ground left (an odd-sized room's last row), or
##     not laid at all (false);
##   * the walls stand in tiers, so two tops never meet level: a north wall its full height, a west wall TIER lower, a
##     corner post two; the hangar's west rails likewise; kept when the wall is cut to a stub (cut_walls, "dy");
##   * a corner post is set in CORNER_IN on every side: where another room's wall stands on its line its faces are
##     behind that wall's, not in it; a column stands a hair deeper than the rail that runs into it.
const TIER := 0.003
const CORNER_IN := 0.008  # (4 mm of it is given back to the south by the north walls' own 4 mm step forward, below)
var _floor_rects: Array[Rect2] = []
var _trimmed := false


func _unclip(n: Node3D, p: String, yaw: int) -> bool:
	if p.begins_with("floor") and p != "floor_line":
		var r := Rect2(Vector2(n.position.x, n.position.z), Vector2.ZERO)
		for c in [Vector3(2, 0, 0), Vector3(2, 0, 2), Vector3(0, 0, 2)]:
			var w: Vector3 = n.transform * c
			r = r.expand(Vector2(w.x, w.z))
		var was := r
		for e in _floor_rects:
			var i := r.intersection(e)
			if i.size.x < 0.01 or i.size.y < 0.01:
				continue
			if i.size.x > r.size.x - 0.01 and i.size.y > r.size.y - 0.01:
				n.queue_free()
				return false
			if i.size.y > r.size.y - 0.01:  # (a strip its whole depth: the ground left along x)
				r = Rect2(i.end.x, r.position.y, r.end.x - i.end.x, r.size.y) if i.position.x <= r.position.x + 0.01 else Rect2(r.position.x, r.position.y, i.position.x - r.position.x, r.size.y)
			elif i.size.x > r.size.x - 0.01:
				r = Rect2(r.position.x, i.end.y, r.size.x, r.end.y - i.end.y) if i.position.y <= r.position.y + 0.01 else Rect2(r.position.x, r.position.y, r.size.x, i.position.y - r.position.y)
		if r != was:
			var k := Vector2(r.size.x / was.size.x, r.size.y / was.size.y)
			n.transform = Transform3D(Basis.from_scale(Vector3(k.x, 1.0, k.y)), Vector3(r.position.x - was.position.x * k.x, 0.0, r.position.y - was.position.y * k.y)) * n.transform
			_trimmed = true
		_floor_rects.append(r)
		return true
	var dy := 0.0
	if p.begins_with("corner"):
		dy = TIER * 2.0
		var k := 1.0 - CORNER_IN / 0.1  # (the post is 0.2 m square, about (-0.1, -0.1) of its origin)
		n.position += n.basis * Vector3(-0.1 * (1.0 - k), 0.0, -0.1 * (1.0 - k))
		n.scale = Vector3(k, 1.0, k)
	elif p.begins_with("wall") or p.begins_with("door") or p.begins_with("screen") or p == "divider":
		dy = TIER if yaw != 0 else 0.0
	elif p == "rail" and yaw != 0:
		n.scale.y = 1.0 - TIER / 7.38
	elif p == "column":
		n.position += n.basis.z * 0.002  # (its back off the wall's line, where the rail's back is)
	if dy > 0.0:
		var h := WALL_H * 3.0 if ("tall" in p or "hangar" in p) else WALL_H
		n.set_meta("dy", dy)
		n.scale.y = (h - dy) / h
	return true


## A room's own floor / wall skin (the hub lobby's trial, the Developer 2026-10-30: "polished marble or something"):
## "floor_tex" / "wall_tex" (assets/iso/skin/<name>.png) laid over the kit's floor slabs and plain walls in world space,
## so the pattern runs on across the pieces with no seam at each slab; "floor_m" metres a repeat, "wall_m" [wide, tall];
## "floor_rough" under 1 a polished sheen (the lamps glint in it). "skin_trial": --skin-floor= / --skin-wall= swap them.
func _skin() -> void:
	var ft := String(data.get("floor_tex", ""))
	var wt := String(data.get("wall_tex", ""))
	if data.get("skin_trial", false):
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--skin-floor="):
				ft = a.substr(13)
			elif a.begins_with("--skin-wall="):
				wt = a.substr(12)
	var fm: StandardMaterial3D = null
	var wm: StandardMaterial3D = null
	if ft != "":
		var fs := float(data.get("floor_m", 4.0))
		fm = _skin_mat(ft, Vector3(1.0 / fs, 1.0, 1.0 / fs), float(data.get("floor_rough", 1.0)))
	if wt != "":
		var ws: Array = data.get("wall_m", [2.0, 2.8])
		wm = _skin_mat(wt, Vector3(1.0 / float(ws[0]), 1.0 / float(ws[1]), 1.0 / float(ws[0])), 1.0)
	if fm == null and wm == null:
		return
	var dm: StandardMaterial3D = null  # (a door in a skinned wall: the same door over that wall, tools/iso/doors.py)
	if wm != null and not wt.begins_with("res://") and ResourceLoader.exists("res://assets/iso/skin/%s.png" % wt.replace("wall_", "door_")):
		dm = StandardMaterial3D.new()
		dm.albedo_texture = load("res://assets/iso/skin/%s.png" % wt.replace("wall_", "door_"))
		dm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
		dm.roughness = 1.0
		dm.metallic_specular = 0.1
	for mi: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		for si in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(si) as StandardMaterial3D
			if m == null or m.albedo_texture == null:
				continue
			var tp := m.albedo_texture.resource_path
			if fm != null and tp.contains("floor_2x2"):
				mi.set_surface_override_material(si, fm)
			elif wm != null and tp.get_file().begins_with("wall_1"):
				mi.set_surface_override_material(si, wm)
			elif dm != null and tp.get_file().begins_with("door_2"):
				mi.set_surface_override_material(si, dm)


func _skin_mat(tex: String, uv_scale: Vector3, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(tex if tex.begins_with("res://") else "res://assets/iso/skin/%s.png" % tex)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_triplanar_sharpness = 40.0
	m.uv1_scale = uv_scale
	m.roughness = rough
	m.metallic_specular = 0.1 if rough >= 1.0 else 0.6
	return m


func _place(path: String, e: Dictionary) -> Node3D:
	var n: Node3D = preload("res://scripts/game_files.gd").model(path)  # (a damaged file: an empty prop, not a crash)
	var at: Array = e["at"]
	n.position = Vector3(float(at[0]), float(e.get("y", 0.0)), float(at[1]))
	n.rotation.y = deg_to_rad(float(e.get("yaw", 0.0)))
	n.scale = Vector3.ONE * float(e.get("scale", 1.0))  # (a prop made smaller: the benches)
	(seated_only if e.get("seated", false) else self).add_child(n)
	crisp(n)
	if path.get_file() == "hh_brazier.glb":
		IsoFlame.light(n, n.position.x * 5.0)  # (the two out of step)
	return n


## Hard pixels on every surface (the kit's textures are drawn at its texel density; no blur, no blend sorting).
static func crisp(root: Node) -> void:
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for si in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(si) as StandardMaterial3D
			if m == null:
				continue
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
			m.metallic = 0.0
			m.roughness = 1.0
			m.metallic_specular = 0.1
			if m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				m.alpha_scissor_threshold = 0.5


func _make_door(d: Dictionary) -> void:
	var at: Array = d["at"]
	var root := Node3D.new()
	root.position = Vector3(float(at[0]), 0.0, float(at[1]))
	root.rotation.y = deg_to_rad(float(d.get("yaw", 0.0)))
	add_child(root)
	var c: Array = d.get("centre", at)
	# the doorway's dark behind the leaves
	var r := _leaf_rect(0.0, 1.0, 0.0)
	var back := MeshInstance3D.new()
	back.mesh = _quad(r[0], r[1], Vector2.ZERO, Vector2.ZERO, DOOR_BACK_Z)
	var bm := StandardMaterial3D.new()
	bm.albedo_color = Color(0.07, 0.08, 0.1)
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	back.material_override = bm
	root.add_child(back)
	var lm := StandardMaterial3D.new()
	lm.albedo_texture = load(DOOR_TEX % String(data.get("kit", "_cool")))
	lm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	lm.roughness = 1.0
	lm.metallic_specular = 0.1
	var leaves: Array[MeshInstance3D] = []
	for k in 2:
		var leaf := MeshInstance3D.new()
		leaf.material_override = lm
		root.add_child(leaf)
		leaves.append(leaf)
	var yaw := int(round(float(d.get("yaw", 0.0))))
	_walls.append([root, "w" if yaw == 90 else "n", float(at[0]) if yaw == 90 else float(at[1]), 0.0, 0.0, false])
	doors.append({"root": root, "leaves": leaves, "back": back, "centre": Vector3(float(c[0]), 0.0, float(c[1])), "t": -1.0,
		"locked": bool(d.get("locked", false)), "yaw": yaw, "side": String(d.get("side", ""))})
	set_door(0.0, doors.size() - 1)


## A real doorway through each door's wall piece (the Developer 2026-11-02: "when a door opens, can it show the room
## rather than being black?"): the piece's painted leaves (LEAF_PX, the same on every door texture) cut out of its
## texture, alpha-scissored. Shut, the dark back and the leaves cover the hole as before; open, the back goes
## (set_door) and the room beyond shows through, lit as ChibiLobby.PEEK has it.
static var _holed := {}  # a door texture's path -> its copy with the leaves cut out
func _hole_doors() -> void:
	for dd in doors:
		hole_piece_at((dd["root"] as Node3D).position, dd["root"])


## A door piece of this room's at `at` (its own coordinates) with its painted leaves cut out: its own door's, or another
## room's door in the same doorway (a bedroom's, in its wing corridor's wall: the corridor has the piece, the bedroom
## the leaves; 2026-12-01 report "quarters 01 door is buggy, opens but shows as closed": the piece's painted shut door
## stood over the open leaves).
func hole_piece_at(at: Vector3, skip: Node = null) -> void:
	for n: Node3D in get_children() + seated_only.get_children():
		if n == skip or Vector2(n.position.x - at.x, n.position.z - at.z).length() > 0.05:
			continue
		for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
			for si in mi.mesh.get_surface_count():
				var m := mi.get_active_material(si) as StandardMaterial3D
				if m == null or m.albedo_texture == null or Vector2(m.albedo_texture.get_size()) != DOOR_TEX_SIZE:
					continue
				var h := m.duplicate() as StandardMaterial3D
				h.albedo_texture = _holed_tex(m.albedo_texture)
				h.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				h.alpha_scissor_threshold = 0.5
				mi.set_surface_override_material(si, h)


## Door i handed to room `to`, whose wall holds its piece (a bedroom's door in its wing corridor's wall): the piece's
## painted door cut out, the leaves and the dark drawn with the corridor and cut away by its walls, not this room's
## (this room is hidden while it's dark, and cut whole while it lies east of hers). set_door goes on working on them.
func hand_door(i: int, to: IsoRoom) -> void:
	var root: Node3D = doors[i]["root"]
	to.hole_piece_at(position + root.position - to.position)
	for w in _walls.duplicate():
		if w[0] == root:
			_walls.erase(w)
	root.reparent(to)
	var yaw := int(doors[i]["yaw"])
	to._walls.append([root, "w" if yaw == 90 else "n", root.position.x if yaw == 90 else root.position.z, 0.0, 0.0, false])


static func _holed_tex(t: Texture2D) -> Texture2D:
	var k := t.resource_path
	if _holed.has(k):
		return _holed[k]
	var img := t.get_image()
	if img.is_compressed():
		img.decompress()
	img.clear_mipmaps()
	img.convert(Image.FORMAT_RGBA8)
	img.fill_rect(Rect2i(LEAF_PX.position.x + 1, LEAF_PX.position.y + 1, LEAF_PX.size.x - 2, LEAF_PX.size.y - 1), Color(0, 0, 0, 0))
	img.generate_mipmaps()
	var it := ImageTexture.create_from_image(img)
	_holed[k] = it
	return it


## Door i open by t (0 shut .. 1 open): each leaf's visible part, from the frame to its middle edge, shrinks.
func set_door(t: float, i := 0) -> void:
	t = clampf(t, 0.0, 1.0)
	if i >= doors.size() or is_equal_approx(t, float(doors[i]["t"])):
		return
	doors[i]["t"] = t
	(doors[i]["back"] as MeshInstance3D).visible = t < 0.15  # (open: the room beyond seen through the hole, _hole_doors)
	var leaves: Array = doors[i]["leaves"]
	for k in 2:
		var lo := 0.0 if k == 0 else 0.5 + 0.5 * t
		var hi := 0.5 - 0.5 * t if k == 0 else 1.0
		var r := _leaf_rect(lo, hi, 0.0)
		var u0 := (LEAF_PX.position.x + LEAF_PX.size.x * (lo + (0.5 * t if k == 0 else -0.5 * t))) / DOOR_TEX_SIZE.x
		var u1 := (LEAF_PX.position.x + LEAF_PX.size.x * (hi + (0.5 * t if k == 0 else -0.5 * t))) / DOOR_TEX_SIZE.x
		leaves[k].visible = hi - lo > 0.01
		leaves[k].mesh = _quad(r[0], r[1], Vector2(u0, LEAF_PX.position.y / DOOR_TEX_SIZE.y),
			Vector2(u1, LEAF_PX.end.y / DOOR_TEX_SIZE.y), DOOR_LEAF_Z)


## The leaves' box (fractions lo..hi of its width) on the 2 m x 2.8 m door piece: [min corner, max corner] (x, height).
func _leaf_rect(lo: float, hi: float, _z: float) -> Array:
	var ppm := DOOR_TEX_SIZE.x / 2.0
	var x0 := (LEAF_PX.position.x + LEAF_PX.size.x * lo) / ppm
	var x1 := (LEAF_PX.position.x + LEAF_PX.size.x * hi) / ppm
	var top := 2.8 - LEAF_PX.position.y / ppm
	var bot := 2.8 - LEAF_PX.end.y / ppm
	return [Vector2(x0, bot), Vector2(x1, top)]


## A quad on the wall's face (local z = z, facing +z), a..b in (x, height), its texture's uv0 (top left) .. uv1.
static func _quad(a: Vector2, b: Vector2, uv0: Vector2, uv1: Vector2, z: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3(0, 0, 1))
	var pts := [Vector3(a.x, a.y, z), Vector3(b.x, a.y, z), Vector3(b.x, b.y, z), Vector3(a.x, b.y, z)]
	var uvs := [Vector2(uv0.x, uv1.y), Vector2(uv1.x, uv1.y), Vector2(uv1.x, uv0.y), Vector2(uv0.x, uv0.y)]
	for i in [0, 2, 1, 0, 3, 2]:
		st.set_uv(uvs[i])
		st.add_vertex(pts[i])
	return st.commit()


## A piece's own materials, copied and darkened / lightened by k.
static func _tint(root: Node, k: float) -> void:
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for si in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(si) as StandardMaterial3D
			if m == null:
				continue
			m = m.duplicate()
			m.albedo_color = Color(m.albedo_color.r * k, m.albedo_color.g * k, m.albedo_color.b * k, m.albedo_color.a)
			mi.set_surface_override_material(si, m)


## THE ROOM'S DECOR (layout "decals", the Developer 2026-10-29: "decorate the room a bit more so it's not so sparse"):
## flat pixel-art fittings (tools/iso/decor_cut.py, assets/iso/decor/<tex>.png at 64 texels a metre) on a wall or the
## floor: {"tex", "on": "north" (the wall along z 0) / "west" (x 0) / "floor", "at": [along the wall, height] or
## [x, z] on the floor, its centre; "yaw" on the floor; "glow": true for a lamp (unshaded)}.
const DECOR := "res://assets/iso/decor/%s.png"


func _decal(e: Dictionary) -> void:
	var tex: Texture2D = load(DECOR % String(e["tex"]))
	var size := Vector2(tex.get_width(), tex.get_height()) / 64.0
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = size
	mi.mesh = qm
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	m.roughness = 1.0
	m.metallic_specular = 0.1
	var img := tex.get_image()
	var faint := img != null and img.get_pixel(img.get_width() / 2, img.get_height() / 2).a < 0.9 and img.get_pixel(img.get_width() / 2, img.get_height() / 2).a > 0.0
	if faint:  # (the soft marks: see-through)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	else:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.5
	if e.get("glow", false):
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var at: Array = e["at"]
	# (a decal over another on the same surface stands a layer further out: the hangar's floodlight over its shutter and
	# its chevrons over the tape were level, and flickered; a layer 4 mm on a wall, 2 mm on the floor)
	var on := String(e.get("on", "floor"))
	var fy := int(round(float(e.get("yaw", 0.0)))) if on == "floor" else 0
	var ds := Vector2(size.y, size.x) if posmod(fy, 180) == 90 else (size * 1.42 if posmod(fy, 90) != 0 else size)
	var dr := Rect2(Vector2(float(at[0]), float(at[1])) - ds * 0.5, ds)
	var layer := 0
	if not _dec_rects.has(on):
		_dec_rects[on] = []
	for o in _dec_rects[on]:
		if (o[0] as Rect2).intersects(dr):
			layer = maxi(layer, int(o[1]) + 1)
	(_dec_rects[on] as Array).append([dr, layer])
	var out := 0.012 + 0.004 * layer
	match on:
		"north":
			mi.position = Vector3(float(at[0]), float(at[1]), out)
		"west":
			mi.position = Vector3(out, float(at[1]), float(at[0]))
			mi.rotation.y = PI * 0.5
		"east":  # (the seated view's wall, along x = size[0])
			mi.position = Vector3(float((data["size"] as Array)[0]) - out, float(at[1]), float(at[0]))
			mi.rotation.y = -PI * 0.5
		_:
			mi.position = Vector3(float(at[0]), 0.006 + 0.002 * mini(layer, 2), float(at[1]))  # (over the floor's emblem, 4 mm; under the thresholds, 12)
			mi.rotation = Vector3(-PI * 0.5, deg_to_rad(float(e.get("yaw", 0.0))), 0)
	(seated_only if e.get("seated", false) or String(e.get("on", "")) == "east" else self).add_child(mi)
	if String(e.get("on", "")) in ["north", "west"] and not e.get("seated", false):
		_walls.append([mi, "n" if String(e["on"]) == "north" else "w", 0.0, 0.0, 0.0, false])


## The seated view's own pieces (the east wall) shown or hidden.
func show_seated(on: bool) -> void:
	seated_only.visible = on


## A wall piece (or a column / the crane rail on one) into the cut-away's list: which wall it stands on from its yaw.
var _dec_rects := {}  # a surface ("north" / "west" / "east" / "floor") -> [[its decal's Rect2, layer]]


## TWO DOORS IN ONE DOORWAY (the lobby's south door and the entrance's north door: each room had its own leaves, dark
## and door piece in the same place): this room's door i drawn no more (its nodes kept, under a hidden holder: the
## other room's door is the one seen; set_door and the cut-away go on working on these).
func hide_door(i: int) -> void:
	var holder := Node3D.new()
	holder.name = "TwinDoor"
	holder.visible = false
	add_child(holder)
	var root: Node3D = doors[i]["root"]
	var at := root.position
	for n in get_children():
		if n is Node3D and n != holder and n != seated_only and Vector2(n.position.x - at.x, n.position.z - at.z).length() < 0.05 and (n == root or n.scene_file_path.get_file().begins_with("door_2")):
			n.reparent(holder)


func _register_wall(n: Node3D, e: Dictionary) -> void:
	var p := String(e["p"])
	if e.get("seated", false) or p.begins_with("floor") or p in ["emblem", "floor_line"] or p.begins_with("screen"):
		if p.begins_with("screen") and not e.get("seated", false):
			_walls.append([n, "n", float((e["at"] as Array)[1]), 0.0, 0.0, false])
		return
	var at: Array = e["at"]
	var yaw := int(round(float(e.get("yaw", 0.0))))
	var h := WALL_H * 3.0 if ("tall" in p or "hangar" in p) else WALL_H
	if p in ["column", "rail"] or p.begins_with("door"):
		h = 0.0  # (hidden when cut; a door's frame too: the doorway a clear gap in the stubs, the Developer 2026-10-29)
	if p.begins_with("corner"):
		_walls.append([n, "c", 0.0, h, n.position.y, false])
	else:
		_walls.append([n, "w" if yaw == 90 else "n", float(at[0]) if yaw == 90 else float(at[1]), h, n.position.y, false])
const WALL_H := 2.8
const TALL := 1.0  # m: a front room's furniture this tall is hidden
var _front := false


## The cut-away for her at p (this room's own coordinates); front: the whole room lies south / east of hers.
func cut_walls(p: Vector3, front: bool) -> void:
	for w in _walls:
		var cut := front
		match String(w[1]):
			"n":
				cut = cut or float(w[2]) > p.z + 0.05
			"w":
				cut = cut or float(w[2]) > p.x + 0.05
			_:
				cut = cut or p.z < -0.05 or p.x < -0.05
		if cut == bool(w[5]):
			continue
		w[5] = cut
		var n: Node3D = w[0]
		var h := float(w[3])
		if h <= 0.0 or float(w[4]) > 0.1:  # (decals, doors' leaves, columns, the pieces above a door: gone)
			n.visible = not cut
		else:
			n.scale.y = ((STUB if cut else h) - float(n.get_meta("dy", 0.0))) / h  # (its tier kept: _unclip)
	# (a room in front of hers, seen only through a door's glimpse: its tall furniture hidden too, or it stands black over
	# her room)
	if front != _front:
		_front = front
		for n in props:
			n.visible = (not front or _prop_h(n) < TALL) and not bool(n.get_meta("stored", false))


## A prop's height (its meshes' boxes), worked out once.
func _prop_h(n: Node3D) -> float:
	if not n.has_meta("h"):
		var top := 0.0
		for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
			var bb := mi.global_transform * mi.get_aabb()
			top = maxf(top, bb.end.y - global_position.y)
		n.set_meta("h", top)
	return float(n.get_meta("h"))


## The rim: the south and east edges' walls, always cut (the room's own wall pieces at a stub's height, their faces out,
## so they read as the cut walls they meet, the Developer 2026-10-30: the old plain dark kerb looked like a beam on the
## floor), skipping the metres another room's wall already stands on.
func _make_rim() -> void:
	var sz: Array = data["size"]
	var w := int(sz[0])
	var d := int(sz[1])
	var piece := KIT % ("wall_1" + String(data.get("kit", "_cool")))  # (no "kit": the cool steel, the briefing room's)
	for side in ["s", "e"]:
		var skip: Array = rim_skip[side]
		for a in (w if side == "s" else d):
			if float(a) in skip or a in skip:
				continue
			var n := _place(piece, {"at": [a, d + 0.006] if side == "s" else [w + 0.006, a + 1], "yaw": 0 if side == "s" else 90})
			n.scale.y = (STUB - (TIER if side == "e" else 0.0)) / WALL_H  # (the east rim a tier under the south: their tops cross at the corner)
			if float(data.get("vary", 0.0)) > 0.0:
				_tint(n, 1.0 + rng.randf_range(-1.0, 1.0) * float(data["vary"]))
