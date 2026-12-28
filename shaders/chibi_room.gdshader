shader_type canvas_item;
// The chibi sprite's shader: shaders/sprite_outline.gdshader's 1-pixel dark outline, plus (room_on) a depth test against
// a 3D room drawn as the lounge's picture (the hub: scripts/hub3d_room.gd, assets/lounge/hub3d/room_depth.png).
// The pilot is a card standing card_r metres in front of its feet on the camera ray (as in the 3D test scene): wherever
// the room's nearest opaque surface at a pixel is nearer than that card - a pillar, a plant, a wall, a chair's back -
// the pilot's pixel is not drawn. Picture coordinates = the lounge world's px (the picture's top-left at the origin).

uniform vec4 outline : source_color = vec4(0.07, 0.06, 0.09, 1.0);
uniform bool room_on = false;
uniform sampler2D room_depth : filter_nearest, repeat_disable;
uniform vec2 room_size = vec2(1536.0, 1024.0);
uniform vec4 room_cam = vec4(13833.79, 780.54, -11571.69, 306.0);  // f, cx, cy, camera height H (picture px / m)
uniform float feet_y = 0.0;   // the pilot's feet, world px
uniform float card_r = 0.4;   // m
uniform vec2 room_origin = vec2(0.0);  // the picture's top-left in the lounge world, and its scale
uniform float room_scale = 1.0;
uniform float depth_base = 300.0;  // m: the depth picture's zero (room3d.json "depth_base")

varying vec2 world_px;

float solid(vec4 c) {
	return c.a > 0.9 ? 1.0 : 0.0;
}

void vertex() {
	world_px = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	vec4 col;
	if (c.a < 0.5) {
		vec2 px = TEXTURE_PIXEL_SIZE;
		float a = solid(texture(TEXTURE, UV + vec2(px.x, 0))) + solid(texture(TEXTURE, UV - vec2(px.x, 0)))
			+ solid(texture(TEXTURE, UV + vec2(0, px.y))) + solid(texture(TEXTURE, UV - vec2(0, px.y)));
		col = a > 0.5 ? outline : vec4(0.0);
	} else {
		col = vec4(c.a < 0.9 ? outline.rgb : c.rgb, 1.0);
	}
	if (room_on && col.a > 0.0) {
		vec2 pic = (world_px - room_origin) / room_scale;
		vec2 uv = (floor(pic) + 0.5) / room_size;
		if (uv.x >= 0.0 && uv.x <= 1.0 && uv.y >= 0.0 && uv.y <= 1.0) {
			vec3 e = texture(room_depth, uv).rgb * 255.0;
			float room_d = depth_base + (round(e.r) * 256.0 + round(e.g)) / 1000.0;
			float card_d = room_cam.x * room_cam.w / ((feet_y - room_origin.y) / room_scale - room_cam.z) - card_r;
			if (room_d < card_d - 0.01) {
				col = vec4(0.0);
			}
		}
	}
	COLOR = col;
}
