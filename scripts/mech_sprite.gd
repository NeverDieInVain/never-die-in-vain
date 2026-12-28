class_name MechSprite
extends Node2D
## Your TSF standing in the hangar bay: the 3D MechModel rendered into a small viewport from the
## lounge's top-down 3/4 angle, pixel-filtered with a dark outline so it sits in the pixel art.
## Node position = its feet.

const OUTLINE := preload("res://shaders/chibi_room.gdshader")  # (sprite_outline's outline, plus the 3D room's depth test)
## In a 3D room (scripts/hub3d_room.gd: the hangar), the TSF is depth-tested against the room like the chibis: a card
## CARD_R metres in front of its feet on the camera ray (its sprite reaches ~28 px below its feet, its shadow and boots).
const CARD_R := 2.0
var _room_tex: Texture2D = null

var mech: MechModel
var _vp: SubViewport
var _holder: Node3D
var _t := 0.0
## Turntable: the yaw the TSF turns to (0 = facing you), and whether it spins on its own.
var turn := 0.0
var spin := false
var _yaw := 0.0
var _liv := {}
var _num := 4
var _built_liv = null  # (set_livery: the livery the model was last built with, a deep copy; null after paint())
var _px := Vector2i(240, 330)
var _spr: Sprite2D
## At the TSF terminal the bay renders at twice the resolution (same framing): the armour's
## panel lines, rivets, wear and stencils (shaders/mech.gdshader) show while you paint it.
var hires := false:
	set(v):
		hires = v
		var k := 2 if v else 1
		_vp.size = _px * k
		_spr.scale = Vector2.ONE / k
		_spr.offset = Vector2(0, -_px.y * k * 0.5 + _px.y * k * 0.06)


func _init(px := Vector2i(240, 330), main_col := Color(0.84, 0.83, 0.78), trim_col := Color(0.17, 0.2, 0.28)) -> void:
	_px = px
	_vp = SubViewport.new()
	_vp.size = px
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_DISABLED
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	_holder = Node3D.new()
	_vp.add_child(_holder)
	_build(main_col, trim_col)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 25.0
	var tilt := deg_to_rad(30.0)
	cam.transform = Transform3D(Basis(Vector3.RIGHT, -tilt), Vector3(0, 9.5 + sin(tilt) * 60.0, cos(tilt) * 60.0))
	cam.far = 200.0
	_vp.add_child(cam)
	cam.current = true
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, -30, 0)
	_vp.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.75, 0.8)
	env.environment.ambient_light_energy = 0.6
	_vp.add_child(env)
	var spr := Sprite2D.new()
	spr.texture = _vp.get_texture()
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	spr.offset = Vector2(0, -px.y * 0.5 + px.y * 0.06)
	var mat := ShaderMaterial.new()
	mat.shader = OUTLINE
	spr.material = mat
	add_child(spr)
	_spr = spr


## Repaint (rebuilds the model with new colours).
func paint(main_col: Color, trim_col: Color) -> void:
	_liv = {}
	_built_liv = null
	_build(main_col, trim_col)


## Repaint with a full livery (colours, pattern, decals); number = the unit number decal.
## The same livery and number as the model already wears: nothing rebuilt (the lounge sets it on every hangar visit:
## a whole MechModel, ~18 ms).
func set_livery(liv: Dictionary, number := 4) -> void:
	if mech != null and _built_liv != null and number == _num and liv == _built_liv:
		return
	_liv = liv
	_num = number
	_built_liv = liv.duplicate(true)
	_build(Color.WHITE, Color.WHITE)


func _build(main_col: Color, trim_col: Color) -> void:
	if mech:
		mech.queue_free()
	mech = MechModel.new(main_col, trim_col, true, _liv, _num)
	mech.rotation.y = PI + _yaw  # the model faces -Z; the camera looks from +Z: turn it to face the pilot
	_holder.add_child(mech)


var _shown := true


func _process(dt: float) -> void:
	# Hidden (the lounge keeps the hangar's TSF out of every other room): its viewport isn't drawn and the model not
	# posed; shown again, both run from this frame on (perf audit 2026-10-19: it rendered and posed in every room).
	var shown := is_visible_in_tree()
	if shown != _shown:
		_shown = shown
		_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if shown else SubViewport.UPDATE_DISABLED
		_holder.process_mode = Node.PROCESS_MODE_INHERIT if shown else Node.PROCESS_MODE_DISABLED
	if not shown:
		return
	_t += dt
	_room_depth_test()
	if spin:
		turn = wrapf(turn + dt * 0.9, -PI, PI)
		_yaw = turn
	else:
		_yaw = lerp_angle(_yaw, turn, minf(dt * 6.0, 1.0))
	mech.rotation.y = PI + _yaw
	mech.throttle = 0.0
	mech.stance = 0.0


## The 3D room's depth test (ChibiSprite's statics, set by Hub3DRoom.set_active): the gantries and anything else of the
## room nearer than the TSF hide it; off in a painted room (--lobby2d).
func _room_depth_test() -> void:
	var mat := _spr.material as ShaderMaterial
	var on := ChibiSprite.room_depth != null and is_visible_in_tree()
	if on and _room_tex != ChibiSprite.room_depth:
		_room_tex = ChibiSprite.room_depth
		mat.set_shader_parameter("room_depth", ChibiSprite.room_depth)
		mat.set_shader_parameter("room_cam", ChibiSprite.room_cam)
		mat.set_shader_parameter("depth_base", ChibiSprite.room_depth_base)
		mat.set_shader_parameter("room_size", ChibiSprite.room_size)
		mat.set_shader_parameter("room_origin", ChibiSprite.room_origin)
		mat.set_shader_parameter("room_scale", ChibiSprite.room_scale)
		mat.set_shader_parameter("card_r", CARD_R)
	if on:
		mat.set_shader_parameter("feet_y", global_position.y)
	if not on:
		_room_tex = null
	mat.set_shader_parameter("room_on", on)
