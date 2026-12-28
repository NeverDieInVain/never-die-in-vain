extends Node3D
## OBSOLETE (the Developer 2026-10-26: "we are obsoleting the 3d bedroom"): your room is the painted hub's now
## (scripts/lounge_bedroom.gd, which owns user://bedroom.json from here: the chits, what you own, its "hub" layout). Kept
## for reference and Bedroom.bat; nothing in the game opens it. Its Blender build is still the intro's base bedroom.
##
## A PILOT'S BEDROOM (2026-10-24, the Developer: "make it into a military base bedroom ... I want the bedroom to be
## editable by the player simply, i.e. they can place their collectables like posters on the wall, a BETA-BASH box with
## their cards, a simple wardrobe for changing their appearance, some shelves they can move around"; and "add a
## commissary / base shop area where the player can spend their earned commissary on cosmetics for their bedroom").
## Built to the approved test room's standard (docs/design/room_art_reference.md). The shell: tools/blender/bedroom.py
## -> assets/lounge/bedroom/bedroom.glb; every item its own glb (assets/lounge/bedroom/items/); the items, prices and
## the starting layout: data/bedroom_catalog.json; the player's room and chits: user://bedroom.json.
##
## Keys: WASD walk, Shift run, F sit (the bed's side or end, the desk chair, a sofa) / get up, L lie on the bed, E use (the desk's computer, the wardrobe: flight suit / base casual, the card box), F sit on the bed, Tab EDIT MODE,
## Esc quit (or close what's open).
## EDIT MODE: click a piece to pick it up, move the mouse, R turn it, click to put it down (it won't go through a wall, onto
## another piece or across the doorway), Delete to put it in storage; the bar at the bottom holds what's in storage (click
## one to place it); click a frame on the north wall to change its poster.
## The computer: TSF-NET (the lobby terminal's desktop) with the ARCHIVE and the COMMISSARY (buy posters, plants, furniture with commissary chits:
## earning them isn't wired yet - the room starts with 1,250).
## Flags (after --): --demo  a scripted run (walk in, sit on the bed, buy a FROG SQUAD poster and a plant at the
## commissary, hang the poster, place the fridge, move the shelf), then quit. It runs on a scratch save, not yours.

const CAT_PATH := "res://data/bedroom_catalog.json"
const Gear = preload("res://scripts/commissary_gear.gd")
const ROOT := "res://assets/lounge/bedroom/"
const SCALE := 1.45
const WALK := 1.6
const RUN := 2.8
const GROW := 0.14       # the chibi's body round furniture
const DOOR_LANE := Rect2(-0.8, 2.2, 1.6, 0.8)  # (x, z): kept clear for the door

var cat: Dictionary
var save: Dictionary
var save_path := "user://bedroom.json"
var pieces := []          # [{item, node, x, z, yaw, rug}]
var poster_nodes := []    # per slot: MeshInstance3D (null if empty)
var slot_frames := []     # per slot: the edit mode's frame
var me: Chibi
var leaf: Node3D
var leaf_x := 0.0
var door := 0.0
var cam: Camera3D
var hud: Label
var bar: HBoxContainer
var toast: Label
var _toast_t := 0.0
var edit := false
var held = null           # the piece being moved
var _hold_off := Vector2.ZERO
var term = null  # the open TSF-NET (TsfNet)
var demo := false
var light := "evening"  # the time of day (RoomLight)
var _env: Environment
var _top: DirectionalLight3D
var _lamps := []  # [light, its own energy]
var _window_l: OmniLight3D
var poses := false  # --poses: the clipping check (every seat and the bed, close up from the game camera and from the side)
var room: Node3D
var _t := 0.0
var _steps: Array = []
var _target := Vector3.INF
var _models := {}


func _ready() -> void:
	demo = "--demo" in OS.get_cmdline_user_args()
	poses = "--poses" in OS.get_cmdline_user_args()
	demo = demo or poses
	if demo:
		save_path = "user://bedroom_demo.json"
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
	cat = Mods.read_json(CAT_PATH)
	_load_save()
	get_viewport().msaa_3d = Viewport.MSAA_4X
	_lights()
	room = (load(ROOT + "bedroom.glb") as PackedScene).instantiate()
	add_child(room)
	leaf = room.find_child("door_leaf", true, false) as Node3D
	if leaf != null:
		leaf_x = leaf.position.x
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.size = 7.4
	var t := deg_to_rad(38.0)
	cam.transform = Transform3D(Basis(Vector3.RIGHT, -t), Vector3(0, 1.25, -0.05) + Vector3(0, sin(t), cos(t)) * 20.0)
	cam.far = 60.0
	add_child(cam)
	cam.current = true
	_build_room()
	light = RoomLight.from_args()
	_apply_light()
	me = Chibi.new()
	add_child(me)
	me.setup(_my_look())
	me.scale = Vector3.ONE * SCALE
	_outline(me)
	me.position = Vector3(0, 0, 4.0) if demo else Vector3(0.2, 0, 1.6)
	me.rotation.y = 0.0 if demo else PI
	_ui()
	if poses:
		_pose_steps()
	elif demo:
		_demo_steps()


# ---------------------------------------------------------------- the save
func _load_save() -> void:
	var j = JSON.parse_string(FileAccess.get_file_as_string(save_path)) if FileAccess.file_exists(save_path) else null
	if j is Dictionary:
		save = j
		return
	var owned := []
	for k in ["furniture", "rugs", "posters"]:
		for id in cat[k]:
			if bool(cat[k][id].get("default", false)):
				owned.append(id)
	save = {"credits": int(cat["start_credits"]), "owned": owned, "layout": (cat["default_layout"] as Dictionary).duplicate(true)}
	_write()


func _write() -> void:
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	f.store_string(JSON.stringify(save, " "))


func _sync_layout() -> void:
	var fl := []
	var rl := []
	for p in pieces:
		(rl if p["rug"] else fl).append({"item": p["item"], "x": snappedf(p["x"], 0.01), "z": snappedf(p["z"], 0.01), "yaw": int(p["yaw"])})
	save["layout"]["furniture"] = fl
	save["layout"]["rugs"] = rl
	_write()


# ---------------------------------------------------------------- the room
func _lights() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.012, 0.016, 0.03)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.42, 0.47, 0.62)
	e.ambient_light_energy = 0.55
	e.ssao_enabled = true
	e.ssao_radius = 0.6
	e.ssao_intensity = 1.4
	env.environment = e
	add_child(env)
	_env = e
	var top := DirectionalLight3D.new()
	top.rotation_degrees = Vector3(-75, 15, 0)
	top.light_energy = 0.5
	top.light_color = Color(0.82, 0.88, 1.0)
	top.shadow_enabled = true
	top.directional_shadow_max_distance = 20.0
	add_child(top)
	_top = top
	for x in [-2.75, 2.75]:
		_lamps.append([_omni(Vector3(x, 2.2, -2.3), Color(1.0, 0.62, 0.3), 2.2, 5.0, true), 2.2])
	_lamps.append([_omni(Vector3(0.45, 1.3, -2.4), Color(1.0, 0.7, 0.4), 0.8, 2.2, false), 0.8])   # the desk lamp
	_window_l = _omni(Vector3(1.0, 1.7, -2.5), Color(0.55, 0.62, 0.95), 0.9, 3.0, false)  # the light through the window


## The time of day (RoomLight: N cycles it, --light= picks it): the lights, the window's light and its view.
func _apply_light() -> void:
	RoomLight.apply(light, _env, _top, 0.5, _lamps, [])
	var w: Array = {"day": [Color(1.0, 0.96, 0.88), 2.2], "evening": [Color(0.55, 0.62, 0.95), 0.9], "night": [Color(0.45, 0.55, 0.9), 0.3]}[light]
	_window_l.light_color = w[0]
	_window_l.light_energy = w[1]
	RoomLight.swap_view(self, "window_view", "bedroom", light)


func _omni(at: Vector3, col: Color, e: float, r: float, shadow: bool) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = at
	l.light_color = col
	l.light_energy = e
	l.omni_range = r
	l.omni_attenuation = 1.2
	l.shadow_enabled = shadow
	add_child(l)
	return l


func _build_room() -> void:
	for f in save["layout"]["furniture"]:
		_add_piece(String(f["item"]), float(f["x"]), float(f["z"]), int(f["yaw"]), false)
	for r in save["layout"]["rugs"]:
		_add_piece(String(r["item"]), float(r["x"]), float(r["z"]), 0, true)
	var slots: Array = cat["poster_slots"]
	for i in slots.size():
		poster_nodes.append(null)
		var fr := _frame_mesh(slots[i])
		fr.visible = false
		add_child(fr)
		slot_frames.append(fr)
		_set_poster(i, String(save["layout"]["posters"][i]) if i < save["layout"]["posters"].size() else "")


func _model(item: String) -> PackedScene:
	var file := "shelf" if item == "shelf2" else item
	if not _models.has(file):
		_models[file] = load(ROOT + "items/" + file + ".glb")
	return _models[file]


func _add_piece(item: String, x: float, z: float, yaw: int, rug: bool) -> Dictionary:
	var n: Node3D
	if rug:
		var it: Dictionary = cat["rugs"][item]
		var mi := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(it["size"][0], it["size"][1])
		mi.mesh = pm
		var m := StandardMaterial3D.new()
		m.albedo_texture = load(ROOT + "tex/" + String(it["image"]) + ".png")
		m.roughness = 0.95
		mi.material_override = m
		n = Node3D.new()
		n.add_child(mi)
		mi.position.y = 0.008
	else:
		n = _model(item).instantiate()
	add_child(n)
	var p := {"item": item, "node": n, "x": x, "z": z, "yaw": yaw, "rug": rug}
	pieces.append(p)
	_place(p)
	return p


func _place(p: Dictionary) -> void:
	var n: Node3D = p["node"]
	n.position = Vector3(p["x"], 0.02 if held == p else 0.0, p["z"])
	n.rotation.y = deg_to_rad(float(p["yaw"]))


## A piece's footprint (x0, z0, w, d) where it stands.
func _foot(p: Dictionary) -> Rect2:
	var it: Dictionary = cat["rugs" if p["rug"] else "furniture"][p["item"]]
	var w: float = it["size"][0]
	var d: float = it["size"][1]
	if int(p["yaw"]) % 180 != 0:
		var tmp := w
		w = d
		d = tmp
	return Rect2(p["x"] - w / 2, p["z"] - d / 2, w, d)


func _frame_mesh(slot: Array) -> MeshInstance3D:
	var k: float = slot[2]
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.62 * k, 0.92 * k)
	mi.mesh = q
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.8, 0.3, 0.35)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = m
	mi.position = Vector3(slot[0], slot[1], -2.975)
	return mi


func _set_poster(i: int, pid: String) -> void:
	if poster_nodes[i] != null:
		(poster_nodes[i] as Node).queue_free()
		poster_nodes[i] = null
	while save["layout"]["posters"].size() <= i:
		save["layout"]["posters"].append("")
	save["layout"]["posters"][i] = pid
	if pid == "":
		return
	var slot: Array = cat["poster_slots"][i]
	var k: float = slot[2]
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.6 * k, 0.9 * k)
	mi.mesh = q
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(ROOT + "tex/" + String(cat["posters"][pid]["image"]) + ".png")
	m.roughness = 0.9
	mi.material_override = m
	mi.position = Vector3(slot[0], slot[1], -2.978)
	add_child(mi)
	poster_nodes[i] = mi


func _outline(c: Node3D) -> void:
	var ol := ShaderMaterial.new()
	ol.shader = preload("res://shaders/chibi_outline3d.gdshader")
	for n in c.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if not (mi.material_override is ShaderMaterial):
			mi.material_overlay = ol


# ---------------------------------------------------------------- walking
func _free(x: float, z: float) -> bool:
	if x < -2.8 or x > 2.8 or z < -2.78:
		return false
	if z > 2.8 and (absf(x) > 0.45 or door < 0.8):
		return false
	for p in pieces:
		if p["rug"] or p == held:
			continue
		if _foot(p).grow(GROW).has_point(Vector2(x, z)):
			return false
	return true


## The usable piece of this kind within reach, if it's the nearest usable piece (the desk and the wardrobe stand close).
func _piece_near(kind: String) -> Dictionary:
	var at := Vector2(me.position.x, me.position.z)
	var best := {}
	var best_d := 0.6
	for p in pieces:
		if p["rug"] or String(cat["furniture"][p["item"]].get("use", "")) == "":
			continue
		var r := _foot(p)
		var d := (at - at.clamp(r.position, r.end)).length()
		if d <= best_d:
			best = p
			best_d = d
	return best if not best.is_empty() and String(cat["furniture"][best["item"]]["use"]) == kind else {}


# ---------------------------------------------------------------- sitting and lying (2026-10-24: "laying on bed, sitting on
## bed (at the end), chairs ... no clipping"): every seat and the bed's lying place come from the catalogue (measured off the
## models); the chibi is lifted by its own seat_drop() so it sits ON the surface, and lies LIE_BACK over the mattress.
var seat := {}  # the seat (or lying place) in use, {} standing
var _stand_at := Vector3.ZERO


func _seated() -> bool:
	return me.sitting or me.lying


## A piece's place (a seat / the lying place, item space) in the room: {at (x, h, z), face, name, piece, desk}.
func _place_of(p: Dictionary, d: Dictionary) -> Dictionary:
	var yaw := deg_to_rad(float(p["yaw"]))
	var o := Vector3(float(d["x"]), 0, float(d["z"])).rotated(Vector3.UP, yaw)
	return {"at": Vector3(p["x"] + o.x, float(d["h"]), p["z"] + o.z), "face": float(d["face"]) + yaw,
		"name": String(d.get("name", "")), "piece": p, "desk": bool(d.get("desk", false)), "legs_out": bool(d.get("legs_out", false))}


## Room in front of a seat for the legs (inside the walls, not into another piece).
func _seat_clear(pl: Dictionary) -> bool:
	var f := Vector2(-sin(pl["face"]), -cos(pl["face"]))
	var k := Vector2(pl["at"].x, pl["at"].z) + f * 0.45
	if absf(k.x) > 2.9 or absf(k.y) > 2.9:
		return false
	for q in pieces:
		if q != pl["piece"] and not q["rug"] and _foot(q).has_point(k):
			return false
	return true


## The nearest free seat within reach, or {}.
func _seat_near(reach := 1.0) -> Dictionary:
	var at := Vector2(me.position.x, me.position.z)
	var best := {}
	var bd := reach
	for p in pieces:
		if p["rug"]:
			continue
		for d in cat["furniture"][p["item"]].get("seats", []):
			var pl := _place_of(p, d)
			var dd := at.distance_to(Vector2(pl["at"].x, pl["at"].z))
			if dd < bd and _seat_clear(pl):
				best = pl
				bd = dd
	return best


## The bed's lying place when the pilot's at the bed (or sitting on it), or {}.
func _lie_near() -> Dictionary:
	for p in pieces:
		if p["rug"] or not cat["furniture"][p["item"]].has("lie"):
			continue
		if seat.get("piece", {}) == p or _foot(p).grow(0.6).has_point(Vector2(me.position.x, me.position.z)):
			return _place_of(p, cat["furniture"][p["item"]]["lie"])
	return {}


func _sit(pl: Dictionary) -> void:
	if not _seated():
		_stand_at = Vector3(me.position.x, 0, me.position.z)
	seat = pl
	me.lying = false
	me.sitting = true
	var lift: float = pl["at"].y - me.seat_drop() * SCALE
	me.dangle = lift > 0.03
	me.legs_out = bool(pl.get("legs_out", false))
	me.rotation.y = pl["face"]
	create_tween().tween_property(me, "position", Vector3(pl["at"].x, lift, pl["at"].z), 0.3)


func _lie(pl: Dictionary) -> void:
	if not _seated():
		_stand_at = Vector3(me.position.x, 0, me.position.z)
	seat = pl
	me.sitting = false
	me.dangle = false
	me.lying = true
	me.rotation.y = pl["face"]
	create_tween().tween_property(me, "position", pl["at"], 0.4)


func _stand() -> void:
	seat = {}
	me.sitting = false
	me.lying = false
	me.dangle = false
	me.legs_out = false
	create_tween().tween_property(me, "position", _stand_at, 0.3)


func _process(dt: float) -> void:
	_t += dt
	if _t > 1.5 and _shot_path() != "":  # --shot=<png>: the room settled, one screenshot, quit (the time-of-day sheets)
		get_viewport().get_texture().get_image().save_png(_shot_path())
		get_tree().quit()
		set_process(false)
		return
	while not _steps.is_empty() and _t >= float(_steps[0][0]):
		(_steps.pop_front()[1] as Callable).call()
	var dir := Vector3.ZERO
	var speed := WALK
	if demo and _target != Vector3.INF:
		var d := _target - me.position
		d.y = 0
		if d.length() > 0.05:
			dir = d.normalized()
		else:
			_target = Vector3.INF
	elif not demo and term == null and not _seated() and not edit:
		if Input.is_key_pressed(KEY_W): dir.z -= 1
		if Input.is_key_pressed(KEY_S): dir.z += 1
		if Input.is_key_pressed(KEY_A): dir.x -= 1
		if Input.is_key_pressed(KEY_D): dir.x += 1
		speed = RUN if Input.is_key_pressed(KEY_SHIFT) else WALK
		dir = dir.normalized()
	if dir != Vector3.ZERO and not _seated():
		var step := dir * speed * dt
		var np := me.position
		if demo or _free(np.x + step.x, np.z):
			np.x += step.x
		if demo or _free(np.x, np.z + step.z):
			np.z += step.z
		me.position = np
		me.rotation.y = atan2(-dir.x, -dir.z)
		me.move = lerpf(me.move, speed / RUN, minf(dt * 8.0, 1.0))
	else:
		me.move = lerpf(me.move, 0.0, minf(dt * 8.0, 1.0))
	var near_door := me.position.distance_to(Vector3(0, 0, 3.0)) < 1.6
	door = move_toward(door, 1.0 if near_door else 0.0, dt * 1.6)
	if leaf != null:
		leaf.position.x = leaf_x - smoothstep(0.0, 1.0, door) * 1.12
	if held != null and not demo:
		var hit := _mouse_floor()
		if hit != Vector3.INF:
			held["x"] = snappedf(hit.x + _hold_off.x, 0.05)
			held["z"] = snappedf(hit.z + _hold_off.y, 0.05)
			_place(held)
			_tint(held, Color(0.5, 1.0, 0.5) if _fits(held) else Color(1.0, 0.4, 0.4))
	_toast_t = maxf(0.0, _toast_t - dt)
	toast.visible = _toast_t > 0.0
	_hud_text()


func _hud_text() -> void:
	if edit:
		hud.text = "EDIT MODE  -  click a piece to move it, R turn, Del store, click a frame to change its poster, Tab done"
	elif term != null:
		hud.text = ""
	else:
		var s: String = "MY QUARTERS  -  WASD walk, Shift run, F sit, Tab edit the room, N light: " + RoomLight.NAMES[light] + ", Esc quit"
		if not _piece_near("computer").is_empty(): s += "\n[E] the computer: TSF-NET"
		elif not _piece_near("wardrobe").is_empty(): s += "\n[E] the wardrobe"
		elif not _piece_near("cards").is_empty(): s += "\n[E] your BETA-BASH cards"
		if _seated():
			s += "\n[F] get up" + ("    [L] lie down" if me.sitting and not _lie_near().is_empty() else "")
			if seat.get("desk", false): s += "    [E] the computer"
		else:
			var st := _seat_near()
			if not st.is_empty(): s += "\n[F] sit " + String(st["name"])
			if not _lie_near().is_empty(): s += ("    " if not st.is_empty() else "\n") + "[L] lie on the bed"
		hud.text = s
	hud.text += "" if term != null else "\nCOMMISSARY CREDITS  %d" % int(save["credits"])


func _say(t: String, secs := 2.6) -> void:
	toast.text = t
	_toast_t = secs


# ---------------------------------------------------------------- edit mode
func _mouse_floor() -> Vector3:
	var mp := get_viewport().get_mouse_position()
	var o := cam.project_ray_origin(mp)
	var d := cam.project_ray_normal(mp)
	if absf(d.y) < 1e-4:
		return Vector3.INF
	var t := -o.y / d.y
	return o + d * t


func _mouse_wall() -> Vector2:
	var mp := get_viewport().get_mouse_position()
	var o := cam.project_ray_origin(mp)
	var d := cam.project_ray_normal(mp)
	if absf(d.z) < 1e-4:
		return Vector2.INF
	var t := (-2.97 - o.z) / d.z
	var h := o + d * t
	return Vector2(h.x, h.y)


func _fits(p: Dictionary) -> bool:
	var r := _foot(p)
	if r.position.x < -3.0 or r.end.x > 3.0 or r.position.y < -3.0 or r.end.y > 3.0:
		return false
	if p["rug"]:
		return true
	if r.intersects(DOOR_LANE):
		return false
	for q in pieces:
		if q == p or q["rug"]:
			continue
		if r.intersects(_foot(q).grow(-0.02)):
			return false
	return true


func _tint(p: Dictionary, c: Color) -> void:
	for n in (p["node"] as Node).find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if c == Color.WHITE:
			mi.material_overlay = null
		else:
			var m := StandardMaterial3D.new()
			m.albedo_color = Color(c.r, c.g, c.b, 0.25)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mi.material_overlay = m


func _set_edit(on: bool) -> void:
	if not on and held != null:
		_drop()
		if held != null:
			return
	edit = on
	me.visible = not on
	for fr in slot_frames:
		(fr as Node3D).visible = on
	bar.get_parent().visible = on
	_refresh_bar()


func _pick(p: Dictionary) -> void:
	held = p
	var hit := _mouse_floor()
	_hold_off = Vector2(p["x"] - hit.x, p["z"] - hit.z) if hit != Vector3.INF else Vector2.ZERO
	_place(p)


func _drop() -> void:
	if held == null:
		return
	if not _fits(held):
		_say("It won't go there.")
		return
	_tint(held, Color.WHITE)
	var p: Dictionary = held
	held = null
	_place(p)
	_sync_layout()


func _store() -> void:
	if held == null:
		return
	(held["node"] as Node).queue_free()
	pieces.erase(held)
	held = null
	_sync_layout()
	_refresh_bar()


## What's owned but not in the room: furniture and rugs, by count.
func _in_storage() -> Array:
	var out := []
	for id in save["owned"]:
		var kind := "furniture" if cat["furniture"].has(id) else ("rugs" if cat["rugs"].has(id) else "")
		if kind == "":
			continue
		var used := false
		for p in pieces:
			if p["item"] == id:
				used = true
		if not used:
			out.append(id)
	return out


func _refresh_bar() -> void:
	for c in bar.get_children():
		c.queue_free()
	var l := Label.new()
	l.text = "STORAGE:"
	bar.add_child(l)
	var store := _in_storage()
	if store.is_empty():
		var e := Label.new()
		e.text = "  (empty - buy more at the COMMISSARY on your computer)"
		bar.add_child(e)
	for id in store:
		var b := Button.new()
		b.text = String((cat["furniture"] if cat["furniture"].has(id) else cat["rugs"])[id]["name"])
		b.pressed.connect(func(): _from_storage(id))
		bar.add_child(b)


func _from_storage(id: String) -> void:
	if held != null:
		return
	var p := _add_piece(id, 0.0, 0.5, 0, cat["rugs"].has(id))
	_pick(p)
	_hold_off = Vector2.ZERO
	_refresh_bar()


func _cycle_poster(i: int) -> void:
	var opts := [""]
	for id in save["owned"]:
		if cat["posters"].has(id):
			var hung := false
			for k in save["layout"]["posters"].size():
				if k != i and String(save["layout"]["posters"][k]) == id:
					hung = true
			if not hung:
				opts.append(id)
	var cur := String(save["layout"]["posters"][i])
	var n := opts.find(cur)
	var next: String = opts[(n + 1) % opts.size()]
	_set_poster(i, next)
	_write()
	_say(String(cat["posters"][next]["name"]) if next != "" else "(empty frame)", 1.4)


func _slot_at(w: Vector2) -> int:
	if w == Vector2.INF:
		return -1
	var slots: Array = cat["poster_slots"]
	for i in slots.size():
		var s: Array = slots[i]
		var k: float = s[2]
		if absf(w.x - s[0]) < 0.32 * k and absf(w.y - s[1]) < 0.47 * k:
			return i
	return -1


func _piece_at(hit: Vector3) -> Dictionary:
	var best := {}
	for p in pieces:  # furniture before rugs
		if _foot(p).has_point(Vector2(hit.x, hit.z)):
			if best.is_empty() or (best["rug"] and not p["rug"]):
				best = p
	return best


func _unhandled_input(ev: InputEvent) -> void:
	if demo:
		return
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT and edit:
		if held != null:
			_drop()
			return
		var s := _slot_at(_mouse_wall())
		if s >= 0:
			_cycle_poster(s)
			return
		var hit := _mouse_floor()
		if hit != Vector3.INF:
			var p := _piece_at(hit)
			if not p.is_empty():
				_pick(p)
		return
	if not (ev is InputEventKey) or not ev.pressed or ev.echo:
		return
	match ev.keycode:
		KEY_ESCAPE:
			if term != null:
				_close_term()
			elif edit:
				_set_edit(false)
			else:
				get_tree().quit()
		KEY_TAB:
			if term == null:
				_set_edit(not edit)
		KEY_R:
			if held != null:
				held["yaw"] = (int(held["yaw"]) + 90) % 360
				_place(held)
		KEY_DELETE, KEY_BACKSPACE:
			if held != null:
				_store()
		KEY_F:
			if edit or term != null:
				return
			if _seated():
				_stand()
			else:
				var st := _seat_near()
				if not st.is_empty():
					_sit(st)
		KEY_N:
			if term == null:
				light = RoomLight.next(light)
				_apply_light()
		KEY_L:
			if edit or term != null or me.lying:
				return
			var lp := _lie_near()
			if not lp.is_empty():
				_lie(lp)
		KEY_E:
			if edit or term != null:
				return
			if seat.get("desk", false):
				_open_term()
				return
			if _seated():
				return
			var pc := _piece_near("computer")
			if not pc.is_empty():
				for d in cat["furniture"][pc["item"]].get("seats", []):  # pull the chair in, then log on
					_sit(_place_of(pc, d))
				_open_term()
			elif not _piece_near("wardrobe").is_empty():
				_wardrobe()
			elif not _piece_near("cards").is_empty():
				_say("Your BETA-BASH collection: the box opens the card collection in the game.")


# ---------------------------------------------------------------- the wardrobe
const OUTFITS := ["hardsuit", "casual"]  # the flight suit, base casual (scripts/chibi_outfits.gd)


func _my_look() -> Dictionary:
	var look := Chibi.default_look()
	look["outfit"] = String(save.get("outfit", "hardsuit"))
	look["rank"] = "CADET"
	return look


## The next outfit on (the save keeps it).
func _wardrobe() -> void:
	var i := OUTFITS.find(String(save.get("outfit", "hardsuit")))
	save["outfit"] = OUTFITS[(i + 1) % OUTFITS.size()]
	_write()
	me.setup(_my_look())
	_outline(me)
	_say("Changed into: " + String(ChibiOutfits.get_outfit(save["outfit"])["name"]).to_upper(), 1.8)


# ---------------------------------------------------------------- the computer: TSF-NET (the ARCHIVE, the COMMISSARY)
## The desk's computer is the lobby terminal's TSF-NET desktop (scripts/tsf_net.gd: the Archimedes-style early windows
## OS, the Developer 2026-10-24); this room is its `shop`, so its icon bar gets the COMMISSARY.
func _open_term() -> void:
	var t := TsfNet.new()
	t.shop = self
	t.closed.connect(_close_term)
	$UI.add_child(t)
	term = t


func _close_term() -> void:
	if term != null:
		term.queue_free()
		term = null


const SHOP_KINDS := [["posters", "POSTERS"], ["furniture", "FURNITURE"], ["rugs", "RUGS"]]


func shop_items() -> Array:
	var out := []
	for kc in SHOP_KINDS:
		for id in cat[kc[0]]:
			var it: Dictionary = cat[kc[0]][id]
			var price := int(it.get("price", 0))
			var owned := (save["owned"] as Array).has(id)
			var thumb := (ROOT + "tex/" + String(it["image"]) + ".png") if kc[0] != "furniture" else ""
			out.append({"id": id, "name": String(it["name"]), "cat": kc[1], "price": price, "owned": owned,
				"can": price <= int(save["credits"]), "thumb": thumb, "note": String(it.get("note", ""))})
	out.append(Gear.listing(cat, save))
	return out


func shop_credits() -> int:
	return int(save["credits"])


func shop_buy(id: String) -> bool:
	if id == Gear.WEEV:
		return Gear.buy(cat, save, save_path)
	var kind := "posters" if cat["posters"].has(id) else ("furniture" if cat["furniture"].has(id) else "rugs")
	var it: Dictionary = cat[kind][id]
	var price := int(it.get("price", 0))
	if (save["owned"] as Array).has(id) or price > int(save["credits"]):
		return false
	save["credits"] = int(save["credits"]) - price
	save["owned"].append(id)
	_write()
	_say("Bought: %s. %s" % [it["name"], "Hang it in EDIT MODE (Tab)." if kind == "posters" else "It's in storage: place it in EDIT MODE (Tab)."], 3.0)
	return true


# ---------------------------------------------------------------- UI
func _ui() -> void:
	var layer := CanvasLayer.new()
	layer.name = "UI"
	add_child(layer)
	hud = Label.new()
	hud.position = Vector2(14, 10)
	hud.add_theme_font_size_override("font_size", 16)
	hud.add_theme_color_override("font_outline_color", Color.BLACK)
	hud.add_theme_constant_override("outline_size", 5)
	layer.add_child(hud)
	toast = Label.new()
	toast.add_theme_font_size_override("font_size", 18)
	toast.add_theme_color_override("font_color", Color(1.0, 0.85, 0.5))
	toast.add_theme_color_override("font_outline_color", Color.BLACK)
	toast.add_theme_constant_override("outline_size", 6)
	toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	toast.position = Vector2(-300, 80)
	toast.size = Vector2(600, 30)
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layer.add_child(toast)
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	panel.position.y = -46
	panel.offset_top = -46
	layer.add_child(panel)
	bar = HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	panel.add_child(bar)
	panel.visible = false


# ---------------------------------------------------------------- the demo
func _demo_steps() -> void:
	var at := func(t: float, f: Callable): _steps.append([t, f])
	at.call(0.5, func(): _target = Vector3(0.0, 0, 1.5))                     # in through the door
	at.call(2.0, func(): _target = Vector3(-2.1, 0, -0.3))                   # to the end of the bed: sit, then lie down
	at.call(3.6, func(): _sit(_seat_near(1.2)))
	at.call(5.6, func(): _lie(_lie_near()))
	at.call(8.0, func(): _stand())
	at.call(8.5, func(): _target = Vector3(0.5, 0, -1.2))                    # to the desk: the chair, the computer
	at.call(9.8, func():
		var pc := _piece_near("computer")
		_sit(_place_of(pc, cat["furniture"]["desk"]["seats"][0])))
	at.call(10.4, func(): _open_term())
	at.call(11.0, func(): term.open_shop())
	at.call(13.0, func(): shop_buy("croaka"); term.refresh_shop())
	at.call(14.2, func(): shop_buy("croaka_fridge"); term.refresh_shop())
	at.call(15.6, func(): _close_term(); _stand())
	at.call(16.2, func(): _set_edit(true))
	at.call(17.2, func(): _cycle_poster(1))                                   # hang FROG SQUAD
	at.call(18.6, func():                                                     # the plant from storage, by the bed
		var p := _add_piece("croaka_fridge", 2.5, -1.95, 0, false)
		_refresh_bar())
	at.call(20.0, func():                                                     # move the shelf over to the east wall
		for p in pieces:
			if p["item"] == "shelf":
				held = p
				_tint(p, Color(0.5, 1.0, 0.5)))
	at.call(20.6, func():
		var p: Dictionary = held
		var tw := create_tween()
		tw.tween_method(func(v: Vector2): p["x"] = v.x; p["z"] = v.y; _place(p), Vector2(p["x"], p["z"]), Vector2(2.55, 0.4), 1.6)
		tw.tween_callback(func(): p["yaw"] = 270; _place(p)))
	at.call(23.0, func(): _drop())
	at.call(24.0, func(): _set_edit(false))
	at.call(24.4, func(): _target = Vector3(1.95, 0, -2.2))                  # to the wardrobe: change into base casual
	at.call(26.4, func(): me.rotation.y = 0.0; _wardrobe())
	at.call(28.0, func(): _target = Vector3(0.0, 0, 1.4))
	at.call(29.8, func(): _target = Vector3(0.0, 0, 4.2))
	at.call(32.5, func(): get_tree().quit())


# ---------------------------------------------------------------- the clipping check (--poses)
## Each place in turn: the pose settles, then a close shot from the game camera and one from the east side with the room's
## shell and the other pieces hidden (no wall in the way). Saves shots/poses/bed_*.png, desk_chair_*, sofa_*.
func _pose_steps() -> void:
	var sofa := _add_piece("sofa", 0.6, 1.2, 0, false)  # (not in the default room: placed for the check)
	var bed: Dictionary = pieces[0]
	var desk: Dictionary = pieces[1]
	var fc: Dictionary = cat["furniture"]
	var list := [["bed_side", _place_of(bed, fc["bed"]["seats"][0]), false], ["bed_end", _place_of(bed, fc["bed"]["seats"][2]), false],
		["bed_lie", _place_of(bed, fc["bed"]["lie"]), true], ["desk_chair", _place_of(desk, fc["desk"]["seats"][0]), false],
		["sofa", _place_of(sofa, fc["sofa"]["seats"][1]), false]]
	var t := 0.5
	for e in list:
		var nm: String = e[0]
		var pl: Dictionary = e[1]
		var lie: bool = e[2]
		_steps.append([t, func(): _lie(pl) if lie else _sit(pl)])
		_steps.append([t + 1.6, func(): _shot_cam(pl["at"], false)])
		_steps.append([t + 1.8, func(): _save_shot(nm + "_game")])
		_steps.append([t + 1.9, func(): _shot_cam(pl["at"], true, pl["piece"])])
		_steps.append([t + 2.1, func(): _save_shot(nm + "_side"); _shot_cam(Vector3.ZERO, false, {}, true); _stand()])
		t += 3.0
	_steps.append([t, func(): get_tree().quit()])


func _shot_cam(at: Vector3, side: bool, keep: Dictionary = {}, reset := false) -> void:
	room.visible = not side
	for p in pieces:
		(p["node"] as Node3D).visible = (not side) or p == keep
	hud.visible = reset
	var tgt := Vector3(at.x, 0.55, at.z)
	var t := deg_to_rad(38.0)
	if reset:
		cam.size = 7.4
		cam.transform = Transform3D(Basis(Vector3.RIGHT, -t), Vector3(0, 1.25, -0.05) + Vector3(0, sin(t), cos(t)) * 20.0)
	elif side:
		cam.size = 2.0
		cam.transform = Transform3D(Basis(Vector3.UP, PI * 0.5), tgt + Vector3(20, 0, 0))
	else:
		cam.size = 2.0
		cam.transform = Transform3D(Basis(Vector3.RIGHT, -t), tgt + Vector3(0, sin(t), cos(t)) * 20.0)


func _save_shot(nm: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots/poses"))
	get_viewport().get_texture().get_image().save_png("res://shots/poses/" + nm + ".png")


func _shot_path() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			return a.substr(7)
	return ""
