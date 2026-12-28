shader_type canvas_item;
// The chibi sprite in the painted lobby prototype (2026-10-23): sprite_outline's 1 px dark outline, plus a REAL depth
// test against the room. The room's nearness map (tools/blender/lobby_room.py --depth) holds, per picture pixel,
// n = y + z (world px) of the nearest surface: the bigger, the closer to the camera. The pilot is a card standing at
// its feet, so its pixel at picture row v is at height feet_y - v and its nearness is 2 * feet_y - v (plus its body's
// depth). Wherever the room is nearer - a chair back, a table's edge, a door frame - the pilot's pixel is not drawn.

uniform vec4 outline : source_color = vec4(0.07, 0.06, 0.09, 1.0);
uniform sampler2D near_map : filter_nearest, repeat_disable;
uniform vec2 pic_origin = vec2(0.0);   // the picture's top-left in the world (world px)
uniform vec2 pic_size = vec2(1560.0, 1150.0);
uniform float feet_y = 0.0;            // the pilot's feet (world px)
uniform float body = 12.0;             // px: the pilot's own depth in front of its feet
uniform bool depth_on = true;
uniform bool room_on = false;          // (ChibiSprite sets it; unused here)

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
	if (depth_on && col.a > 0.0) {
		vec2 uv = (floor(world_px - pic_origin) + 0.5) / pic_size;
		if (uv.x >= 0.0 && uv.x <= 1.0 && uv.y >= 0.0 && uv.y <= 1.0) {
			vec3 e = texture(near_map, uv).rgb * 255.0;
			float code = round(e.r) * 256.0 + round(e.g);
			if (code > 0.5) {
				float room_n = code / 10.0;
				float me_n = 2.0 * feet_y - world_px.y + body;
				if (room_n > me_n) {
					col = vec4(0.0);
				}
			}
		}
	}
	COLOR = col;
}
