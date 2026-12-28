shader_type spatial;
render_mode cull_disabled, vertex_lighting, specular_disabled;

// The town wrecks keep the game's wall, roof and variant encoding. A single
// material across all cells, without the standing facade's windows or signs.
uniform sampler2D fracture : source_color, filter_linear_mipmap, repeat_enable;
const vec3 ROOFS[8] = vec3[8](
	vec3(0.26,0.27,0.30), vec3(0.22,0.27,0.36), vec3(0.45,0.20,0.14), vec3(0.24,0.34,0.27),
	vec3(0.36,0.28,0.20), vec3(0.17,0.17,0.18), vec3(0.46,0.46,0.44), vec3(0.40,0.31,0.24)
);
varying vec2 face;
varying vec3 pigment;
varying flat float tiles;
varying float height_m;

void vertex() {
	float a = INSTANCE_CUSTOM.a;
	if (abs(UV.x - 1.0 - floor(a)) > 0.5) {
		VERTEX = vec3(0.0);
	}
	vec3 p = VERTEX * vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	vec3 axis = abs(NORMAL);
	face = axis.y > max(axis.x,axis.z) ? p.xz : vec2(axis.x > axis.z ? p.z : p.x,p.y);
	height_m = p.y;
	tiles = step(0.25,COLOR.a) * (1.0 - step(0.66,COLOR.a));
	vec3 wall = mod(INSTANCE_CUSTOM.rgb,vec3(2.0));
	vec3 tile = ROOFS[int(mod(floor(a*16.0+0.5),8.0))];
	vec3 tint = COLOR.a > 0.66 ? wall : (tiles > 0.5 ? tile / 0.30 : vec3(1.0));
	pigment = COLOR.rgb * tint * mix(0.59,0.95,clamp(p.y*0.33,0.0,1.0));
}

void fragment() {
	// Reuse the sea wall's broken concrete. Recover light plaster along
	// chipped edges and leave smoke-darkened patches near the foundation.
	vec3 tex = texture(fracture,face / 3.6).rgb;
	float grit = dot(tex,vec3(0.33));
	float soot = 1.0 - smoothstep(0.07,0.22,grit + height_m*0.014);
	vec3 col = pigment * (0.28 + 3.5*tex);
	col = mix(col, vec3(0.044,0.036,0.032), soot*0.72);
	col += vec3(0.12,0.10,0.08) * smoothstep(0.19,0.34,grit);
	// The shallow lips of slipped tile courses fade before becoming subpixel.
	vec2 grid = face / vec2(0.34,0.28);
	vec2 px = fwidth(grid);
	vec2 phase = fract(grid);
	vec2 seam = (1.0-smoothstep(vec2(0.04),vec2(0.13)+px*0.5,phase)) * (1.0-smoothstep(vec2(0.2),vec2(0.8),px));
	float rim = smoothstep(0.70,0.97,phase.x) * (1.0-smoothstep(0.12,0.6,px.x));
	ALBEDO = col * (1.0-tiles*max(seam.x,seam.y)*0.66) + tiles*rim*vec3(0.047,0.045,0.043);
	ROUGHNESS = 0.96;
}
