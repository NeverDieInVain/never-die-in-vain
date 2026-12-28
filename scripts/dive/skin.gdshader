shader_type spatial;
render_mode cull_disabled;
varying vec3 local;
varying vec3 facing;

void vertex() {
	local = VERTEX;
	facing = abs(NORMAL);
}

void fragment() {
	// The largest projected face selects the plate plane. Fade seams before they alias.
	vec2 axis = facing.x>max(facing.y,facing.z) ? local.zy : (facing.y>facing.z ? local.zx : local.xy);
	vec2 p = axis*vec2(.204,.35);
	p.x += mod(floor(p.y),2.)*.5;
	vec2 tile = abs(fract(p)-.5);
	vec2 fw = max(fwidth(p),vec2(.0001));
	vec2 seam = smoothstep(vec2(.492)-fw*.48,vec2(.51)+fw*.48,tile);
	float fade = 1.-smoothstep(.08,.39,max(fw.x,fw.y));
	float line = max(seam.x,seam.y)*fade;
	float bolts = 1.-smoothstep(.014,.035,length(tile-vec2(.46,.42)));
	float wear = fract(dot(floor(p),vec2(.38147,.7431)));
	vec3 paint = COLOR.rgb*(.8+.23*wear);
	paint = mix(paint,vec3(.005,.009,.02),line*.64);
	paint += vec3(.063)*bolts*fade;
	// Narrow highlights on the upper surfaces and a dark belly.
	ALBEDO = paint*(.72+.26*facing.y);
	ROUGHNESS = .58+.16*wear;
	METALLIC = .32;
}
