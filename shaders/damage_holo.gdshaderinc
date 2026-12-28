// THE DAMAGE HOLOGRAM (scripts/damage_holo.gd): the player's own machine in the HUD's corner, one
// material per part tinted by its state. Unshaded and cheap: a dim faceted fill, bright edges
// (the hard edges' normals changing inside a pixel: a wireframe look on the low-poly armour) and a
// fresnel rim, faint scanlines and a slow scan band up the body. flash: the pop-up's pulse on the
// part it shows; flicker: a critical part's stutter. damage_holo.gdshader: the solid parts;
// damage_holo_ghost.gdshader: a lost part, its outline alone.
uniform vec3 tint : source_color = vec3(0.35, 0.85, 1.0);
uniform float flash = 0.0;
uniform float flicker = 0.0;
uniform float band_h = 18.0;  // the body's height (hologram units, the feet at 0): the scan band climbs it

float holo_stutter(float time) {
	return 1.0 - flicker * step(0.55, fract(sin(floor(time * 14.0) * 12.9898) * 43758.5453));
}

// [colour, rim + edge]
vec4 holo(vec3 normal, vec3 view, vec3 vertex, mat4 inv_view, vec4 fragcoord, float time) {
	vec3 n = normalize(normal);
	float rim = pow(1.0 - clamp(dot(n, view), 0.0, 1.0), 3.0);
	float edge = clamp(length(fwidth(normal)) * 3.0, 0.0, 1.0);
	float facet = clamp(dot(n, normalize(vec3(-0.35, 0.55, 0.75))), 0.0, 1.0);
	float wy = (inv_view * vec4(vertex, 1.0)).y;
	float band = exp(-pow((wy - (mod(time * 3.2, band_h + 8.0) - 4.0)) * 0.9, 2.0));
	float scan = 0.88 + 0.12 * step(0.5, fract(fragcoord.y / 3.0));
	// Contour slices up the body (every 1.4 m, a pixel or so wide at any distance): the form reads in 3D.
	float sl = abs(fract(wy / 1.4) - 0.5) * 1.4;
	float slice = 1.0 - smoothstep(0.0, fwidth(wy) * 1.3, sl);
	vec3 c = tint * (0.02 + 0.2 * facet * facet) + tint * (0.6 * rim + 1.0 * edge + 0.16 * slice) + tint * band * 0.15;
	c = c * (1.0 + 1.2 * clamp(flash, 0.0, 1.0)) + vec3(0.06) * flash;
	return vec4(c * scan * holo_stutter(time), clamp(rim + edge + slice * 0.5, 0.0, 1.0));
}
