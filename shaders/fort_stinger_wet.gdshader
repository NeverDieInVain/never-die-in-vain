shader_type spatial;
// The Fort-class's stinger through the cockpit (scripts/cockpit_death.gd, assets/beta/fort/fort_tentacle.glb, straight):
// the cord wet and acid-coated (as its old StandardMaterial3D: roughness 0.22, specular 0.7, rim 0.4, the acid's
// green glow), the barb (the mesh's UV u 1: tools/blender/fort_v1.py's mask) shaded exactly as the body's resting
// spike (shaders/fort.gdshader: roughness 0.55, specular 0.35, rim 0.12, no glow) so it reads the same deep red.

uniform vec4 acid_col : source_color = vec4(0.22, 0.45, 0.03, 1.0);
uniform float acid = 0.0;  // the acid glow's energy (cockpit_death.gd)
// The barb's hide (the Developer 2026-11-15: "can you texture the barb in the cockpit death sequence"): GPT's hard red
// chitin (assets/beta/fort/fort_barb.png, ~1 m a tile), wrapped round the barb (mesh -Z its length) with its grain along
// it, divided by its mean so the body's red stays and only the detail is added.
uniform sampler2D barb_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
const vec3 BARB_MEAN = vec3(0.387, 0.127, 0.109);

varying float vbarb;
varying vec3 vlocal;

void vertex() {
	vbarb = step(0.5, UV.x);
	vlocal = VERTEX;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	if (vbarb > 0.5) {
		vec2 buv = vec2(atan(vlocal.x, vlocal.y) / 6.2831853 * 6.0, -vlocal.z / 1.1);
		vec3 det = texture(barb_tex, buv).rgb / BARB_MEAN;
		ALBEDO = COLOR.rgb * det;
		ROUGHNESS = clamp(0.55 + 0.25 * (1.0 - dot(det, vec3(0.33))), 0.3, 0.85);  // (the grooves duller, the ridges a little sheen)
		SPECULAR = 0.35;
		float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
		EMISSION = COLOR.rgb * rim * 0.12;
	} else {
		ROUGHNESS = 0.22;
		SPECULAR = 0.7;
		RIM = 0.4;
		RIM_TINT = 0.5;
		EMISSION = acid_col.rgb * acid;
	}
}
