shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_mix;
global uniform vec4 wx_ground;  // z: how dark it is (Weather.dark)
// Smoke and dust puffs for the allied forces (rocket trails, muzzle smoke, impact dust, wreck
// smoke). A ring buffer of MultiMesh instances that are written ONCE, when born: the shader
// ages, grows, lifts and fades them from the time it was born, so a sky full of rocket trails
// costs no script time per frame. INSTANCE_CUSTOM: x birth time, y life (s), z start size,
// w end size. COLOR: rgb tint, a peak opacity. `now` is the manager's clock (set once a frame,
// so --fixed-fps movie runs stay in step).

uniform float now = 0.0;
uniform float rise = 1.6;
uniform sampler2D dot_tex : source_color, filter_linear;
varying float fade;

void vertex() {
	float age = now - INSTANCE_CUSTOM.x;
	float life = max(INSTANCE_CUSTOM.y, 0.001);
	float k = clamp(age / life, 0.0, 1.0);
	float live = step(0.0, age) * step(age, life);
	float size = mix(INSTANCE_CUSTOM.z, INSTANCE_CUSTOM.w, 1.0 - (1.0 - k) * (1.0 - k)) * live;
	// Carried along (a hot barrel's wisp on a walking machine): the instance basis' x column less
	// (1,0,0) is the velocity it was born with, eased off over CARRY s (identity: none, as every
	// other puff), so a moving gun's smoke stays at the muzzle a moment, then falls behind.
	vec3 vel = MODEL_MATRIX[0].xyz - vec3(1.0, 0.0, 0.0);
	float a = age * live;
	vec3 centre = MODEL_MATRIX[3].xyz + vec3(0.0, rise * a, 0.0) + vel * (1.2 * (1.0 - exp(-a / 1.2)));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * size, INV_VIEW_MATRIX[1] * size, INV_VIEW_MATRIX[2] * size, vec4(centre, 1.0));
	fade = COLOR.a * (1.0 - k) * min(age * 8.0 + 0.3, 1.0);
}

void fragment() {
	vec4 t = texture(dot_tex, UV);
	ALBEDO = COLOR.rgb * (1.0 - wx_ground.z);
	ALPHA = t.a * fade;
}
