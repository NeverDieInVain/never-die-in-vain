shader_type spatial;
render_mode cull_disabled;
// tools/terminal_plates.gd: a VAT-pack mesh (Fort-class, Heavy Laser-class) at rest, textured by its CUSTOM0 uv, for a still plate.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
varying vec2 tuv;
void vertex() { tuv = CUSTOM0.xy; }
void fragment() { ALBEDO = texture(albedo_tex, tuv).rgb; ROUGHNESS = 0.7; }
