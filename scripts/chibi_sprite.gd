class_name ChibiSprite
extends Node2D
## A pixel-art pilot for the 2D lounge: the 3D Chibi rendered live into a tiny viewport from a
## top-down 3/4 angle, drawn with nearest filtering and a dark outline, so it reads as a
## hand-made sprite but keeps every look option and animation. Node position = the feet.

const OUTLINE := preload("res://shaders/chibi_room.gdshader")  # (sprite_outline's outline + the 3D room's depth test)

## The lounge's 3D hub (Hub3DRoom, docs/hub3d_match_test.md): while set, every chibi's pixels are depth-tested against
## the room's depth picture (pillars, plants, walls and chair backs in front of a pilot hide it). Off: the plain outline.
static var room_depth: Texture2D = null
static var room_cam := Vector4.ZERO
static var room_depth_base := 300.0
static var room_size := Vector2(1536, 1024)
static var room_origin := Vector2.ZERO
static var room_scale := 1.0
## The briefing room's lectern (the lounge sets it while that room's 3D picture is up, lounge.gd _go_area): a briefer
## standing behind it is not depth-tested against the room (the 3D lectern, taller than a chibi, hid all of her: the
## Developer 2026-10-18, FIREFLIES' briefing, "LT Tachibana doesn't appear in the briefing room"); the 2D lectern prop
## drawn in front of her (Briefing.podium_front) hides her legs, as it always did.
static var podium_rect := Rect2()
var _room_on := false


## The room's depth test off for every chibi (a room leaving, or a scene that isn't the lounge: the funeral, the
## firing squad). Without this the lounge's last room (its depth picture, the briefing room's podium rect) stayed set
## after the lounge was gone, and a scene drawn at other coordinates had its people cut by a room that isn't there
## (the Developer 2026-10-21, FIREFLIES' funeral: the General, Col. Kuze and an honour guard partly hidden).
static func room_off() -> void:
	room_depth = null
	podium_rect = Rect2()
var _room_tex: Texture2D = null

## THE CONNECTED BASE (LobbyLayout "base", LoungeBase3D): while world3d is set, every pilot's own 3D chibi leaves its
## sprite's little viewport and stands in the base's 3D world (a holder node kept at the sprite's feet, to3d mapping
## the sprite's canvas position to the world), so every animation the lounge drives plays in 3D. The sprite keeps its
## node, its name tag and its logic, and draws nothing itself. LoungeBase3D clears world3d when the lounge goes.
static var world3d: Node3D = null
static var to3d: Callable
static var holders: Array = []  # every holder in the base (LoungeBase3D: who the doors open for)
static var scale_3d := 1.0  # (the rooms: the chibis at the rooms' human scale, 1.45)
static var seat_h: Callable  # (the rooms: canvas point -> the seat's height there, m; seated chibis sit ON it)
var _holder: Node3D
var _ol_t := 0.0

var chibi: Chibi
var facing := 0.0  # world yaw of the 3D chibi (0 = facing up the screen)
var no_room_depth := false  # drawn over the 3D room regardless (seated facing out of furniture the depth picture counts as in front: LoungeFollow's desk chair)
var _vp: SubViewport
var _spr: Sprite2D
var _shadow: Polygon2D
var _cam: Camera3D


const TILT_DEG := 38.0      # camera looks down at 38°
const PX_PER_M := 120.0 / 1.25  # sprite pixels per metre (a ~1.15 m pilot is ~100 px tall)
const BASE_PX := Vector2i(80, 120)
const FEET := 0.1           # feet sit this fraction of the sprite height above its bottom edge
const HEADROOM := 12        # extra sprite px above the requested size: the WARDROBE's tall hats, the halo, the raincloud


## Sprite (viewport) size for a requested size: callers written for the old 80x104 chibi pass that
## size; the anime-proportioned pilot is taller, so the height grows to keep a 2:3 aspect.
static func sprite_size(px: Vector2i) -> Vector2i:
	return Vector2i(maxi(px.x, 16), maxi(px.y, roundi(px.x * float(BASE_PX.y) / BASE_PX.x)))


## Adds the sprite camera, light and environment to a SubViewport of size px (also used by
## tools/preview_chibi.gd). ppm = pixels per metre; the feet (world origin) land FEET up from the bottom.
static func add_rig(vp: SubViewport, px: Vector2i, ppm := PX_PER_M, feet := FEET) -> Camera3D:
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.size = px.y / ppm  # vertical extent in metres
	var tilt := deg_to_rad(TILT_DEG)
	var c := (0.5 - feet) * cam.size / cos(tilt)  # look-at height that puts the feet FEET up the frame
	cam.transform = Transform3D(Basis(Vector3.RIGHT, -tilt), Vector3(0, c + sin(tilt) * 4.0, cos(tilt) * 4.0))
	vp.add_child(cam)
	cam.current = true
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -25, 0)
	sun.light_energy = 0.9
	vp.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.85, 0.82, 0.8)
	env.environment.ambient_light_energy = 0.75
	vp.add_child(env)
	return cam


func _init(px := Vector2i(80, 104), look := {}) -> void:
	px = sprite_size(px)
	var feet_px := px.y * FEET
	px.y += HEADROOM  # (the feet stay where they were: the extra rows are all above the head)
	_vp = SubViewport.new()
	_vp.size = px
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_DISABLED
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	chibi = Chibi.new()
	_vp.add_child(chibi)
	chibi.setup(look if not look.is_empty() else Chibi.default_look())
	_cam = add_rig(_vp, px, PX_PER_M, feet_px / px.y)
	_spr = Sprite2D.new()
	_spr.texture = _vp.get_texture()
	_spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_spr.offset = Vector2(0, -px.y * 0.5 + feet_px)  # feet at the node origin
	var mat := ShaderMaterial.new()
	mat.shader = OUTLINE
	_spr.material = mat
	add_child(_spr)
	# A soft shadow under the feet.
	var sh := Polygon2D.new()
	var pts := PackedVector2Array()
	for i in 12:
		var a := TAU * i / 12.0
		pts.append(Vector2(cos(a) * px.x * 0.28, sin(a) * px.x * 0.1))
	sh.polygon = pts
	sh.color = Color(0, 0, 0, 0.3)
	sh.show_behind_parent = true
	add_child(sh)
	move_child(sh, 0)
	_shadow = sh


func setup(look: Dictionary) -> void:
	chibi.setup(look)


func _process(dt: float) -> void:
	chibi.rotation.y = facing
	if world3d != null:
		_in_base(dt)
		return
	var mat := _spr.material as ShaderMaterial
	var on := room_depth != null and is_visible_in_tree() and not podium_rect.has_point(global_position) and not no_room_depth
	if on:
		if _room_tex != room_depth:
			_room_tex = room_depth
			mat.set_shader_parameter("room_depth", room_depth)
			mat.set_shader_parameter("room_cam", room_cam)
			mat.set_shader_parameter("depth_base", room_depth_base)
			mat.set_shader_parameter("room_size", room_size)
			mat.set_shader_parameter("room_origin", room_origin)
			mat.set_shader_parameter("room_scale", room_scale)
		mat.set_shader_parameter("feet_y", global_position.y)
	if _room_on != on:
		_room_on = on
		mat.set_shader_parameter("room_on", on)
	_shadow.visible = not chibi.sitting  # seated: the seat under them has the shadow
	# Seated (the lobby build: sofas and benches side-on or facing south): the sprite settles back into the seat,
	# away from the way they face, so the hips sit on the cushion, not on its front edge.
	var back := Vector2(sin(facing), cos(facing)) * SIT_BACK * chibi._sit if cos(facing) < 0.5 and _settle else Vector2.ZERO  # (facing north, in a chair the room draws over them: as they were)
	if _spr.position != back:
		_spr.position = back


const SIT_BACK := 8.0  # px the seated sprite settles back into its seat
static var _settle := not LobbyLayout.is_hub()  # (the lobby build's seats only: the original hub's chairs and sofa seat them as they always did)


## Show or hide, and stop rendering the sprite's 3D viewport while it is hidden (lounge NPCs in another
## room cost nothing).
func set_active(on: bool) -> void:
	if _holder != null:
		_holder.visible = on
	if visible == on and (_vp.render_target_update_mode == SubViewport.UPDATE_ALWAYS) == on:
		return
	visible = on
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED


## In the base: the chibi in the 3D world at this sprite's feet, the sprite's own pixels off.
func _in_base(dt: float) -> void:
	if _holder == null or not is_instance_valid(_holder):
		_holder = Node3D.new()
		_holder.name = "Pilot3D"
		world3d.add_child(_holder)
		holders.append(_holder)
		chibi.get_parent().remove_child(chibi)
		_holder.add_child(chibi)
		chibi.position = Vector3.ZERO
		_holder.add_child(_blob3d())
		_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_spr.visible = false
		_shadow.visible = false
		_ol_t = 0.0
	_holder.global_position = to3d.call(global_position)
	var sc := get_global_transform().x.length() * scale_3d
	_holder.scale = Vector3.ONE * sc
	if seat_h.is_valid() and chibi._sit > 0.01:
		var h: float = seat_h.call(global_position)
		if h > 0.0:
			_holder.position.y += (h - chibi.seat_drop() * sc) * chibi._sit
	_holder.visible = is_visible_in_tree()
	_ol_t -= dt
	if _ol_t <= 0.0:  # (a new look rebuilds the meshes: the outline put back on them)
		_ol_t = 0.5
		var ol: ShaderMaterial = _OL3D
		for n in chibi.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			if mi.material_overlay == null and not (mi.material_override is ShaderMaterial):
				mi.material_overlay = ol


static var _OL3D: ShaderMaterial = _make_ol3d()


static func _make_ol3d() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/chibi_outline3d.gdshader")
	return m


func _blob3d() -> MeshInstance3D:
	var sh := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.22; disc.bottom_radius = 0.22; disc.height = 0.002; disc.radial_segments = 20
	sh.mesh = disc
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.albedo_color = Color(0, 0, 0, 0.28)
	sh.material_override = sm
	sh.position = Vector3(0, 0.004, 0)
	sh.scale = Vector3(1, 1, 0.55)
	sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return sh


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _holder != null and is_instance_valid(_holder):
		holders.erase(_holder)
		_holder.queue_free()


## A point of the 3D chibi (its viewport's world) in this node's 2D space (the funeral's muzzle flashes).
func point_2d(p3: Vector3) -> Vector2:
	if _cam == null:
		return Vector2.ZERO
	var px: Vector2 = _cam.unproject_position(p3)
	return px - Vector2(_vp.size) * 0.5 + _spr.offset


## Face a direction on screen (x right, y down).
func face(dir: Vector2) -> void:
	if dir.length() > 0.01:
		facing = atan2(-dir.x, -dir.y)
