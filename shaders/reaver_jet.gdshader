shader_type spatial;
// The Reaver's nozzles (scripts/reaver_jet.gd): the flesh's colour, linear, in COLOR; its alpha, how much of it glows.
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.41;
	EMISSION = COLOR.rgb * COLOR.a * 1.25;
}
