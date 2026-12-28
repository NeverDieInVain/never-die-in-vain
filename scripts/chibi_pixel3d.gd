class_name ChibiPixel3D
extends Node3D
## A chibi drawn as real pixel art in a 3D room (the Developer 2026-10-28: "make the body pixelly", option 1): the 3D
## Chibi is rendered live into its own tiny viewport at sprite resolution (PPM pixels per metre: one pixel = one of
## the pixel head's texels, so head and body share one grid), from the room camera's pitch, and that picture is shown
## in the room on a camera-facing quad, nearest-filtered with a 1-pixel dark outline. Every look option and animation
## still plays (it's the same Chibi); only the drawing is pixels. Node origin = the feet; its yaw = where she faces.
## (ChibiSprite does the same for the 2D lounge.)

const PPM := 96.0            # picture pixels per metre of the ROOM (Chibi.HEAD_PPM: one pixel = one head texel)
const FEET := 0.08           # the feet this fraction of the picture up from its bottom
const SHADER := preload("res://shaders/pixel_billboard.gdshader")

var chibi: Chibi
var pitch_deg := -30.0       # the room camera's pitch (ChibiLobby's: -30)
var sun_rot := Vector3(-38, 70, 0)  # the room's sun (world), so her shading matches the room's light
var _vp: SubViewport
var _cam: Camera3D
var _sun: DirectionalLight3D
var _quad: MeshInstance3D
var _px: Vector2i
var _scale := 1.0


## look: the chibi's look; px: the picture's size; k: the chibi's scale in the room (the iso rooms: 1.3).
func _init(look: Dictionary, px := Vector2i(100, 170), k := 1.3) -> void:
	_px = px
	_scale = k
	_vp = SubViewport.new()
	_vp.size = px
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_DISABLED
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	chibi = Chibi.new()
	_vp.add_child(chibi)
	# (in the rooms the chibi is scaled k but its pixel head is not (1 texel = 1 cm of the world, whatever the scale): here
	# the whole picture is shown at the world's 1 pixel = 1 cm, the body drawn k bigger, the head at its room size)
	var lk := look.duplicate()
	lk["head_ppm_k"] = k
	chibi.setup(lk)
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.keep_aspect = Camera3D.KEEP_HEIGHT
	_cam.size = px.y / (PPM * k)  # (the chibi's own metres: one picture pixel = 1/PPM m of the room)
	_vp.add_child(_cam)
	_cam.current = true
	_sun = DirectionalLight3D.new()
	_sun.light_color = Color(1.0, 0.88, 0.7)
	_sun.light_energy = 0.75
	_vp.add_child(_sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(1.0, 0.93, 0.84)
	env.environment.ambient_light_energy = 0.42
	_vp.add_child(env)
	_quad = MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(px.x, px.y) / PPM
	qm.center_offset = Vector3(0, qm.size.y * (0.5 - FEET), 0)  # (the feet at the node's origin)
	_quad.mesh = qm
	_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("tex", _vp.get_texture())
	_quad.material_override = mat
	add_child(_quad)


func _ready() -> void:
	_place_cam()


## The viewport camera: the room camera's pitch, looking at the chibi so her feet land FEET up the picture.
func _place_cam() -> void:
	var p := deg_to_rad(pitch_deg)
	var b := Basis(Vector3.RIGHT, p)
	var feet_to_centre := (0.5 - FEET) * _cam.size  # (along the picture's up, in metres)
	var centre := b * Vector3(0, feet_to_centre, 0)
	_cam.transform = Transform3D(b, centre + b * Vector3(0, 0, 10.0))


func _process(_dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	var cam_yaw := cam.global_rotation.y if cam else 0.0
	# she turns inside her viewport as she faces in the room, relative to the room camera; the sun likewise
	chibi.rotation.y = global_rotation.y - cam_yaw
	_sun.rotation = Vector3(deg_to_rad(sun_rot.x), deg_to_rad(sun_rot.y) - cam_yaw, 0)
