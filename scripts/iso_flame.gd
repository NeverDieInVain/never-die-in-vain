class_name IsoFlame
extends MeshInstance3D
## The fire in a brazier (the HALL OF HEROES' two): a looping pixel-art sheet (tools/iso/flame_sheet.py) on one card that
## turns to the camera about its upright, at the room's 112 px a metre, hard pixels. The prop's own flame, two crossed
## cards with one still picture, is hidden (the Developer 2026-12-13: "the HoH flame looks a bit dodgy too").

const SHEET := "res://assets/iso/fx/brazier_flame.png"
const FRAMES := 24
const FPS := 12.0
const PX_M := 112.0
const FOOT := 0.93  # m: the bowl's floor (hh_brazier.glb)
const CODE := "shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
uniform sampler2D sheet : source_color, filter_nearest;
uniform float frames = 24.0;
uniform float fps = 12.0;
uniform float start = 0.0;

void vertex() {  // (turned to the camera about its own upright)
	vec3 side = normalize(vec3(INV_VIEW_MATRIX[0].x, 0.0, INV_VIEW_MATRIX[0].z));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(side, 0.0), vec4(0.0, 1.0, 0.0, 0.0), vec4(cross(side, vec3(0.0, 1.0, 0.0)), 0.0), MODEL_MATRIX[3]);
}

void fragment() {
	float f = floor(mod(TIME * fps + start, frames));
	vec4 c = texture(sheet, vec2((UV.x + f) / frames, UV.y));
	if (c.a < 0.5) {
		discard;
	}
	ALBEDO = c.rgb;
}"
static var _shader: Shader


## Put one in a brazier just placed, its painted flame hidden.
static func light(brazier: Node3D, start := 0.0) -> void:
	for mi: MeshInstance3D in brazier.find_children("*", "MeshInstance3D", true, false):
		for si in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(si)
			if m != null and m.resource_name == "hh_fire":
				var none := ShaderMaterial.new()
				none.shader = Shader.new()
				none.shader.code = "shader_type spatial;\nrender_mode unshaded, shadows_disabled;\nvoid vertex() { VERTEX = vec3(0.0); }"
				mi.set_surface_override_material(si, none)
	if _shader == null:
		_shader = Shader.new()
		_shader.code = CODE
	var f := IsoFlame.new()
	var tex: Texture2D = load(SHEET)
	var q := QuadMesh.new()
	q.size = Vector2(tex.get_width() / float(FRAMES), tex.get_height()) / PX_M
	q.center_offset = Vector3(0, q.size.y * 0.5, 0)
	f.mesh = q
	var sm := ShaderMaterial.new()
	sm.shader = _shader
	sm.set_shader_parameter("sheet", tex)
	sm.set_shader_parameter("frames", float(FRAMES))
	sm.set_shader_parameter("fps", FPS)
	sm.set_shader_parameter("start", start)
	f.material_override = sm
	f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	f.position.y = FOOT
	brazier.add_child(f)
