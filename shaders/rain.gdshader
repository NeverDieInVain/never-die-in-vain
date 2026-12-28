shader_type spatial;
// Rain (scripts/weather.gd): every streak's four corners share its home point in a BOX; here the
// point falls, wraps round the camera (so the box always surrounds whoever is looking), and the
// quad is stretched along the rain's velocity relative to the camera (rel_vel, set each frame).
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, world_vertex_coords;
global uniform vec4 wx_ground;  // z: how dark it is (Weather.dark)

uniform vec3 box = vec3(90.0, 60.0, 90.0);
uniform float alpha = 0.3;
uniform float fall = 30.0;
uniform vec3 rel_vel = vec3(0.0, -30.0, 0.0);
uniform vec2 wind = vec2(1.5, 0.8);  // m/s the rain drifts (world xz): the mission's wind at SKY / WEATHER FX MEDIUM+

varying float fade;
varying float along;

void vertex() {
	vec3 cam = CAMERA_POSITION_WORLD;
	vec3 p = VERTEX + vec3(wind.x, -fall, wind.y) * TIME; // (the same drift as Weather.set_view_velocity)
	p = mod(p - cam + box * 0.5, box) - box * 0.5 + cam;
	float sp = length(rel_vel);
	vec3 dir = rel_vel / max(sp, 0.001);
	float len = clamp(sp * 0.03, 0.9, 7.0);
	vec3 to_cam = normalize(cam - p);
	vec3 side = normalize(cross(dir, to_cam) + vec3(1e-4, 0.0, 0.0)) * 0.022;
	VERTEX = p + side * UV.x - dir * len * UV.y;
	float d = length(p - cam);
	fade = smoothstep(box.x * 0.5, box.x * 0.2, d) * smoothstep(1.0, 4.0, d);
	along = UV.y;
}

void fragment() {
	ALBEDO = vec3(0.72, 0.75, 0.8) * (1.0 - wx_ground.z);
	ALPHA = alpha * fade * (0.4 + 0.6 * along);
}
