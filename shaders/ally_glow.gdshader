shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_add, fog_disabled;
// Additive flashes and flames for the allied forces (muzzle blasts, rocket motors, airbursts):
// the same write-once ring buffer as ally_puff.gdshader (INSTANCE_CUSTOM: birth, life, start
// size, end size; COLOR: rgb, a strength), but it burns out fast and adds light.

uniform float now = 0.0;
uniform sampler2D dot_tex : source_color, filter_linear;
varying float fade;

void vertex() {
	float age = now - INSTANCE_CUSTOM.x;
	float life = max(INSTANCE_CUSTOM.y, 0.001);
	float k = clamp(age / life, 0.0, 1.0);
	float live = step(0.0, age) * step(age, life);
	float size = mix(INSTANCE_CUSTOM.z, INSTANCE_CUSTOM.w, k) * live;
	// (thrown: the basis' x column less (1,0,0) is its velocity, Allies' sparks; with one it falls, as a spark does: none, it stays)
	vec3 vel = MODEL_MATRIX[0].xyz - vec3(1.0, 0.0, 0.0);
	float a = age * live;
	vec3 centre = MODEL_MATRIX[3].xyz + vel * a - vec3(0.0, 4.9 * step(0.001, dot(vel, vel)) * a * a, 0.0);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * size, INV_VIEW_MATRIX[1] * size, INV_VIEW_MATRIX[2] * size, vec4(centre, 1.0));
	fade = COLOR.a * (1.0 - k);
}

void fragment() {
	vec4 t = texture(dot_tex, UV);
	ALBEDO = COLOR.rgb * t.a * fade;
}
