class_name RoomsWorld
extends Node3D
## THE ROOMS, drawn for the lounge (2026-10-25, the Developer: "Wire the new 3D rooms into the game's lounge, with the doors
## as loading-screen transitions per my layout"): LobbyLayout variant "rooms" (--lobby=rooms), drawn by LoungeBase3D with
## this in place of Base3DWorld. One room at a time, the one the lounge is in (its layout file's "r3d", written by
## tools/rooms_export.py): the room's Blender build (assets/lounge/<room>/<room>.glb) with its floor's north-west corner
## at the world's origin (1 world px = 1 cm, as the lounge's), its lights (RoomLight's time of day), its doors' leaves
## sliding open for anyone near, the hangar's TSF, the Hall of Heroes' wall of names, the bedroom's furniture.
## The same interface as Base3DWorld where LoungeBase3D uses it (show_only, tick, rooms, tsfs, paint_tsf).

var rooms := {}  # (Base3DWorld's: none here; the briefing room's projector stays the lounge's own)
var tsfs := []
const ROOM_TILT := 55.0  # the rooms' camera, degrees down from the horizontal (LoungeBase3D.TILT; room3d.gd the same)
var light := "flat"  # (FLAT, the Developer 2026-10-26: bright even light to see the room clearly; was "day" permanently, 2026-10-25; --light= tests another)
var L: Node2D  # lounge.gd (the hall's wall of names reads its area)
var _here := ""
var _room: Node3D
var _r3d := {}
var _env: Environment
var _top: DirectionalLight3D
var _lamps := []
var _fills := []
var _flicker := []
var _leaves := {}  # door id -> [[node, axis, closed, slide]]
var _door_k := {}
var _gates := {}  # door id -> its gate's middle (world px)
var _t := 0.0
var _hall_vp: SubViewport


func _ready() -> void:
	var we := WorldEnvironment.new()
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.background_color = Color(0.012, 0.016, 0.03)
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color(0.42, 0.47, 0.62)
	_env.ambient_light_energy = 0.55
	_env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	_env.ssao_enabled = not (String(Game.quality) in ["potato", "low"])
	_env.ssao_radius = 0.6
	_env.ssao_intensity = 1.4
	we.environment = _env
	add_child(we)
	if "--light=" in " ".join(OS.get_cmdline_user_args()):
		light = RoomLight.from_args()  # (a test's pick; the default stays day)


## Draw only area file `file` (the lounge's area as its layout file: "lobby", "quarters"...).
func show_only(file: String) -> void:
	if file == _here:
		return
	_here = file
	if _room != null:
		_room.queue_free()
		_room = null
	if _hall_vp != null:
		_hall_vp.queue_free()
		_hall_vp = null
	tsfs.clear()
	var d := LobbyLayout.data(_area_of(file))
	_r3d = d.get("r3d", {})
	if _r3d.is_empty() or not ResourceLoader.exists(String(_r3d["glb"])):
		return
	var W := float(_r3d["W"])
	var D := float(_r3d["D"])
	_room = Node3D.new()
	_room.position = Vector3(W * 0.5, 0, D * 0.5)  # (the room's middle at its floor's middle: the NW corner at the origin)
	add_child(_room)
	var shell: Node3D = (load(String(_r3d["glb"])) as PackedScene).instantiate()
	_room.add_child(shell)
	crisp(shell)
	if screen_tex != null:  # (the briefing room: its wall screen shows the briefing display, LoungeBase3D's viewport)
		for mi: MeshInstance3D in shell.find_children("*", "MeshInstance3D", true, false):
			for si in mi.mesh.get_surface_count():
				var sm := mi.mesh.surface_get_material(si) as StandardMaterial3D
				if sm != null and sm.resource_name == "mission_screen":
					var scr := StandardMaterial3D.new()
					scr.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
					scr.albedo_texture = screen_tex
					scr.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
					mi.set_surface_override_material(si, scr)
	_lights_for(_r3d)
	_leaves.clear()
	_door_k.clear()
	_gates.clear()
	for did in (_r3d.get("leaves", {}) as Dictionary):
		var arr := []
		for l in _r3d["leaves"][did]:
			var n := shell.find_child(String(l[0]), true, false) as Node3D
			if n != null:
				arr.append([n, String(l[1]), n.position.x if String(l[1]) == "x" else n.position.z, float(l[2])])
		_leaves[did] = arr
		_door_k[did] = 0.0
	for dd in d.get("doors", []):
		var g = dd.get("gate")
		if g != null:
			_gates[String(dd["id"])] = Vector2(float(g[0]) + float(g[2]) * 0.5, float(g[1]) + float(g[3]) * 0.5)
	if _r3d.has("tsf"):
		_tsf(_r3d["tsf"])
	if bool(_r3d.get("names_wall", false)):
		_names_wall(shell)
	if String(_r3d.get("furniture", "")) == "default":
		_bedroom_furniture()
	set_light(light)


var screen_tex: Texture2D = null  # the briefing display (LoungeBase3D._place_projector's SubViewport)


## The rooms read crisp (the Developer 2026-10-26: "everything fuzzier and looks less readable", "the pilots clip behind
## the logo that should be on the floor"): every surface's textures sampled nearest (with mipmaps: the paintings' hard
## pixels, not a blur), and anything alpha-blended (the floor's emblem and lines, the decals) made a hard cut-out, so it's
## drawn with the solid floor and never sorted over the people standing on it.
static func crisp(root: Node) -> void:
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		for si in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(si) as StandardMaterial3D
			if m == null:
				continue
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
			if m.transparency in [BaseMaterial3D.TRANSPARENCY_ALPHA, BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS, BaseMaterial3D.TRANSPARENCY_ALPHA_HASH]:
				m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				m.alpha_scissor_threshold = 0.5


## The ink-line pass (shaders/room_edges.gdshader) on a camera: a quad in front of it, never culled. UNUSED since
## 2026-10-26: it drew grey squiggles over the chibis' faces and hair (their mesh creases at ~90 px).
static func add_edges(cam: Camera3D) -> MeshInstance3D:
	var q := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(1, 1)
	q.mesh = qm
	var sm := ShaderMaterial.new()
	sm.shader = preload("res://shaders/room_edges.gdshader")
	sm.set_shader_parameter("depth_k", cam.far * 0.6)
	q.material_override = sm
	q.extra_cull_margin = 16384.0
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	q.position = Vector3(0, 0, -1)
	cam.add_child(q)
	return q


static func _area_of(file: String) -> String:
	for a in LobbyLayout.FILES:
		if String(LobbyLayout.FILES[a]) == file:
			return a
	return file


func _lights_for(r: Dictionary) -> void:
	for n in [_top]:
		if n != null:
			n.queue_free()
	_lamps.clear()
	_fills.clear()
	_flicker.clear()
	_top = DirectionalLight3D.new()
	_top.rotation_degrees = Vector3(-75, 15, 0)
	_top.light_energy = 0.5 if float(r["H"]) < 3.4 else 0.32
	_top.shadow_enabled = not (String(Game.quality) in ["potato"])
	_top.directional_shadow_max_distance = 30.0
	_room.add_child(_top)
	for s in r.get("sconces", []):
		var l := _omni(Vector3(s[0], s[1], s[2]), Color(1.0, 0.62, 0.3), float(r.get("sconce_e", 2.2)), 5.0, true)
		_lamps.append([l, l.light_energy])
	for li in r.get("lights", []):
		var o := _omni(Vector3(li[0][0], li[0][1], li[0][2]), Color(String(li[1])), float(li[2]), float(li[3]), false)
		if li.size() > 4 and li[4]:
			_flicker.append(o)
		else:
			_fills.append([o, o.light_energy])
	for x in r.get("spots", []):
		var sp := SpotLight3D.new()
		sp.position = Vector3(float(x), 2.55, -float(r["D"]) * 0.5 + 0.35)
		sp.rotation_degrees = Vector3(-70, 0, 0)
		sp.light_color = Color(1.0, 0.78, 0.5)
		sp.light_energy = 2.2
		sp.spot_range = 2.6
		sp.spot_angle = 32.0
		_room.add_child(sp)
		_lamps.append([sp, sp.light_energy])


func _omni(at: Vector3, col: Color, e: float, r: float, shadow: bool) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = at
	l.light_color = col
	l.light_energy = e
	l.omni_range = r
	l.omni_attenuation = 1.2
	l.shadow_enabled = shadow and not (String(Game.quality) in ["potato", "low"])
	_room.add_child(l)
	return l


## The time of day (RoomLight): day / evening / night.
func set_light(p: String) -> void:
	light = p
	if _top == null:
		return
	RoomLight.apply(p, _env, _top, _top.light_energy if not _top.has_meta("e0") else float(_top.get_meta("e0")), _lamps, _fills)
	for v in _r3d.get("views", []):
		RoomLight.swap_view(_room, String(v[0]), String(v[1]), p)


## Doors: a door's leaves slide open while anyone stands near its gate (figs: world px, LoungeBase3D.figures()).
func tick(dt: float, figs: Array, _me: Vector2, _toward: Vector3, _here_room: String) -> void:
	_t += dt
	if _top != null and not _top.has_meta("e0"):
		_top.set_meta("e0", _top.light_energy)
	for i in _flicker.size():
		(_flicker[i] as OmniLight3D).light_energy = 0.9 + sin(_t * 9.0 + i * 2.1) * 0.08 + sin(_t * 23.0 + i) * 0.05
	for did in _leaves:
		var near := false
		var g: Vector2 = _gates.get(did, Vector2.INF)
		for f in figs:
			if (f as Vector2).distance_to(g) < 190.0:
				near = true
				break
		_door_k[did] = move_toward(float(_door_k[did]), 1.0 if near else 0.0, dt * 1.6)
		var k := smoothstep(0.0, 1.0, float(_door_k[did]))
		for l in _leaves[did]:
			var n: Node3D = l[0]
			if not is_instance_valid(n):
				continue
			if l[1] == "x":
				n.position.x = l[2] + l[3] * k
			else:
				n.position.z = l[2] + l[3] * k


## The hangar's TSF: your machine (MechModel), scaled to t.h metres (deliberately not to scale).
func _tsf(t: Dictionary) -> void:
	var mech := MechModel.new()
	var holder := Node3D.new()
	holder.position = Vector3(t["at"][0], t["at"][1], t["at"][2])
	holder.rotation.y = float(t.get("yaw", 0.0))
	_room.add_child(holder)
	holder.add_child(mech)
	var top := 0.0
	for n in mech.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh != null and mi.is_visible_in_tree():
			top = maxf(top, (mi.global_transform * mi.mesh.get_aabb()).end.y - holder.global_position.y)
	if top > 0.1:
		holder.scale = Vector3.ONE * (float(t["h"]) / top)
	tsfs.append(mech)


func paint_tsf(i: int, liv: Dictionary) -> void:
	if i < tsfs.size() and tsfs[i].has_method("set_livery"):
		tsfs[i].set_livery(liv)


## The Hall of Heroes' wall of names: the lounge's own HallWall drawn into the room's plaque field.
func _names_wall(shell: Node3D) -> void:
	var field := shell.find_child("plaque_field", true, false) as MeshInstance3D
	if field == null or L == null:
		return
	_hall_vp = SubViewport.new()
	_hall_vp.size = Vector2i(870, 228)
	_hall_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_hall_vp)
	var hw := HallWall.new(L)
	hw.position = -HallWall.PATCH_AT
	_hall_vp.add_child(hw)
	hw.refresh()
	var m := StandardMaterial3D.new()
	m.albedo_texture = _hall_vp.get_texture()
	m.roughness = 0.8
	field.material_override = m


## A bedroom: the catalogue's default furniture (data/bedroom_catalog.json) where the default layout puts it.
func _bedroom_furniture() -> void:
	var cat = Mods.read_json("res://data/bedroom_catalog.json")
	if not (cat is Dictionary):
		return
	for f in cat["default_layout"]["furniture"]:
		var id := String(f["item"])
		var path := "res://assets/lounge/bedroom/items/%s.glb" % ("shelf" if id == "shelf2" else id)
		if not ResourceLoader.exists(path):
			continue
		var n: Node3D = (load(path) as PackedScene).instantiate()
		n.position = Vector3(float(f["x"]), 0, float(f["z"]))
		n.rotation.y = deg_to_rad(float(f.get("yaw", 0)))
		_room.add_child(n)


## A seat's height (m) near world px p in this room (0: none): seated chibis sit ON it (ChibiSprite.seat_h).
func seat_h_at(p: Vector2) -> float:
	var best := 0.0
	var bd := 45.0
	var dat := LobbyLayout.data(_area_of(_here))
	for s in dat.get("seats", []):
		var d := Vector2(float(s["at"][0]), float(s["at"][1])).distance_to(p)
		if d < bd and s.has("h"):
			bd = d
			best = float(s["h"])
	for hh in dat.get("heights", []):  # (seat heights that aren't seats: the captain's chair)
		var d2 := Vector2(float(hh[0]), float(hh[1])).distance_to(p)
		if d2 < bd:
			bd = d2
			best = float(hh[2])
	return best
