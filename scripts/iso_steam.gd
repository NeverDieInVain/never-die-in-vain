class_name IsoSteam
extends CPUParticles3D
## STEAM in the iso base (the Developer 2026-10-31: "finish the lobby ... same level as the old lobby": the old lounge's
## ShowerFx / TubSteam): soft white puffs rising and spreading over a shower in use or the soaking tub with someone in
## it. A few dozen billboards, CPU-side, only emitting while on (cheap enough for the POTATO preset).
## (2026-12-01 report: "add a bigger more obscuring steam effect when showering": three times the puffs, twice the
## size, near opaque at their thickest, spreading out over the stall and up past its partitions.)

static var _tex: Texture2D


func _init(area := Vector3(0.8, 0.1, 0.8)) -> void:
	emitting = false
	amount = 54
	lifetime = 3.4
	preprocess = 0.0
	local_coords = false
	emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	emission_box_extents = area * 0.6 + Vector3(0, 0.8, 0)  # (from the knees to over the head)
	direction = Vector3.UP
	spread = 40.0
	gravity = Vector3(0, 0.06, 0)
	initial_velocity_min = 0.15
	initial_velocity_max = 0.35
	scale_amount_min = 0.8
	scale_amount_max = 1.2
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.6))
	grow.add_point(Vector2(1, 2.4))
	scale_amount_curve = grow
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.0))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	fade.add_point(0.2, Color(0.96, 0.98, 1.0, 0.6))
	fade.add_point(0.7, Color(0.94, 0.96, 1.0, 0.35))
	color_ramp = fade
	var q := QuadMesh.new()
	q.size = Vector2(0.9, 0.9)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _puff()
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	q.material = m
	mesh = q
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## A soft round puff, drawn once, in pixel-art steps (the base's look: a few hard rings, not a smooth blur).
static func _puff() -> Texture2D:
	if _tex != null:
		return _tex
	var n := 16
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var d := Vector2(x - n * 0.5 + 0.5, y - n * 0.5 + 0.5).length() / (n * 0.5)
			var a := 0.0 if d > 1.0 else (0.45 if d > 0.75 else (0.75 if d > 0.45 else 1.0))
			img.set_pixel(x, y, Color(1, 1, 1, a))
	_tex = ImageTexture.create_from_image(img)
	return _tex
