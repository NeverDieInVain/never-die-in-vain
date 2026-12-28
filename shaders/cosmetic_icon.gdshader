shader_type canvas_item;
// A WARDROBE tile's icon (scripts/wardrobe.gd): an atlas cell of palette indices (L = index * 8, the pixel
// heads' and the cosmetics' atlases) shown through a palette, or as a SILHOUETTE (a locked item: its shape,
// in shadow, so you know what to chase).
uniform vec4 palette[32];
uniform bool silhouette = false;
uniform vec4 shadow_col = vec4(0.16, 0.18, 0.24, 1.0);

void fragment() {
	vec4 s = texture(TEXTURE, UV);
	if (s.a < 0.75) {
		discard;
	}
	int i = clamp(int(round(s.r * 255.0 / 8.0)), 0, 31);
	if (i == 0) {
		discard;
	}
	if (silhouette) {
		COLOR = (i == 1 || i == 2) ? vec4(shadow_col.rgb * 0.5, 1.0) : shadow_col;
	} else {
		COLOR = palette[i];
	}
}
