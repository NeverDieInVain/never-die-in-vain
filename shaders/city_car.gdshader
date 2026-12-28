shader_type spatial;
// THE CITY PLANNER's parked cars (scripts/city_build.gd CityBuild._cars; the Developer 2026-11-19: "they might need better
// textures to stop being so cartooniy"): the bought pack's palette models, made less toy-like. Its body colour (the palette
// colour covering the most of the model: body_col, found at load) repainted in a real 1990s Japanese car colour (the
// instance's colour: mostly white and silver), metallic and glossy; its pale blue windows dark tinted glass; the rest of the
// palette (chrome, lights, tyres) as made but toned down; road grime low down.
render_mode cull_disabled;

uniform sampler2D palette : source_color, filter_nearest;
uniform vec2 body_cell = vec2(0.0);  // (its body's palette cell: the 6 x 6 grid)
uniform sampler2D paint_tex : filter_linear_mipmap, repeat_enable;

uniform bool city_bus = false;
varying vec3 panel_pos;
varying vec3 panel_normal;

void vertex() {
	panel_pos = VERTEX;
	panel_normal = NORMAL;
}

void fragment() {
	vec3 c = texture(palette, UV).rgb;
	vec2 cell = floor(clamp(UV, 0.0, 0.999) * 6.0);
	bool body = !city_bus && cell.y == body_cell.y;
	bool glass = !body && cell.y == 1.0 && (city_bus ? cell.x == 2.0 : cell.x <= 1.0);
	float h = panel_pos.y;
	float lum = dot(c, vec3(0.30, 0.59, 0.11));
	// Project dirt in the vehicle's local frame so it stays on a moving car.
	vec2 sheet = vec2(panel_pos.z + 0.78 * panel_pos.x, h + panel_pos.x * 0.23);
	float proximity = 1.0 - smoothstep(24.0, 85.0, -VERTEX.z);
	float fleck = texture(paint_tex, sheet * vec2(0.75, 0.37)).a;
	float grit = mix(0.45, fleck, proximity);
	float sill = 1.0 - smoothstep(0.11, (city_bus ? 0.69 : 0.47) + 0.15 * grit, h);
	float dirt = sill * (0.15 + 0.36 * grit);
	float ambient = 0.61 + 0.39 * smoothstep(0.03, 0.47, h);
	if (glass) {
		float rim = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 3.0);
		vec3 ray = mat3(INV_VIEW_MATRIX) * reflect(-VIEW, NORMAL);
		float sky = smoothstep(-0.08, 0.32, ray.y);
		float top = smoothstep(city_bus ? 1.18 : 0.70, city_bus ? 2.18 : 1.28, h);
		vec3 tint = mix(vec3(0.013, 0.026, 0.036), vec3(0.096, 0.154, 0.19), sky * (0.54 + 0.46 * top));
		ALBEDO = tint + rim * vec3(0.09, 0.12, 0.14);
		ROUGHNESS = 0.17 + 0.065 * grit;
		METALLIC = 0.43;
		SPECULAR = 0.68;
	} else {
		vec3 base = mix(c, vec3(lum), city_bus ? 0.28 : 0.32) * 0.83;
		bool enamel = body || (city_bus && (cell.y > 0.0 || cell.x == 1.0));
		if (city_bus && enamel) { base *= 1.15; }
		if (body) {
			float ref = dot(texture(palette, (body_cell + 0.5) / 6.0).rgb, vec3(0.3, 0.59, 0.11));
			base = COLOR.rgb * clamp(lum / max(ref, 0.01), 0.45, 1.15);
		}
		if (enamel) {
			float stripe = abs(h - (city_bus ? 0.875 : 0.575));
			float aa = max(fwidth(h), 0.0002);
			float seam = 1.0 - smoothstep(0.004, 0.011 + aa, stripe);
			base *= 1.0 - 0.42 * seam * proximity * abs(panel_normal.x) * min(1.0, 0.016 / aa);
			base *= 0.96 + 0.08 * grit;
			CLEARCOAT = 0.45 * (1.0 - sill);
			CLEARCOAT_ROUGHNESS = 0.24;
			METALLIC = 0.29;
			ROUGHNESS = 0.33 + 0.22 * dirt;
		} else {
			METALLIC = lum > 0.58 ? 0.57 : 0.0;
			ROUGHNESS = lum < 0.1 ? 0.81 : 0.45;
		}
		ALBEDO = mix(base, vec3(0.093, 0.078, 0.063), dirt) * ambient;
	}
}
