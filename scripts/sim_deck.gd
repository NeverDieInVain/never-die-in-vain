class_name SimDeck
extends Node
## THE SIMULATOR DECK (2026-11-05, the Developer: "a sim environment map ... so players KNOW it's in a sim").
## Kurenai's simulator runs (Training.is_sim: training, training_moves, training_cqb) are drawn as a plain
## terrain model instead of the grassy corridor they run on: the same ground (same heights, so every step's
## hills, the NOE run and the range are where they were) in flat matte colours with soft shading and faint
## contours (shaders/sim_deck_ground.gdshader, look 6), a smooth dusky sky with no sun or clouds
## (shaders/sim_deck_sky.gdshader), a grey-blue haze, and nothing grown or
## built on it: no trees, poles, towns, bridge or ruins (Props.bare, set before the props build), no
## grass, ground detail or farm items, no clouds, horizon ridges or weather. The BETA, the mechs, the
## plywood targets and the laser ceiling's hologram are drawn as ever. Cosmetic and per machine:
## every player in the lobby runs the same mission, so everyone sees it; nothing networked.
## main.gd: on set before the props build; apply() at the end of every _apply_quality (the graphics
## page rebuilds the sky, the fog and the ground's materials: this goes over them each time).

static var on := false
## THE LOOK (--simlook=N to preview the others): 6 the terrain model is the default (2026-11-05, the Developer:
## "pseudo real but without clouds, a sun, etc, obviously not real but not holodeck style"; holodeck looks
## rejected as the BETA's graphics are better than that). Previews: 0 the amber holodeck, 1 green wireframe,
## 2 white room, 3 holodeck on a CRT (the chase view's picture filtered), 4 threat colours, 5 glitch edge,
## 6 the terrain model (plain matte land, contour lines, a smooth pale sky with no sun or clouds).
static var look := 0

const FOG_COL := Color(0.012, 0.012, 0.016)

var _env: Environment
var _sky: Sky
## The deck's own sky material, kept here: once _look() has put _sky on the environment, Weather.set_tier writes env.sky's
## material into it at every graphics change (SKY / WEATHER FX LOW: a ProceduralSkyMaterial, so `as ShaderMaterial` was
## null, and the call on it crashed a release build: Sentry NDIV-2N, a tutorial's pause menu > GRAPHICS). _look() puts it back.
var _sky_mat: ShaderMaterial
var _fog := FOG_COL
var _main: Node
var _no_edge := "--simedge=0" in OS.get_cmdline_user_args()  # (the before: no grid at the edge or in the sky)


## Turns the deck on for this mission (main.gd, before Props builds): a simulator run, or --simdeck.
static func begin(mission_id: String) -> void:
	on = Training.is_sim(mission_id) or SimBout.is_mission(mission_id) or "--simdeck" in OS.get_cmdline_user_args()
	Props.bare = on
	look = 7 if SimBout.is_mission(mission_id) else 6  # (the 4 v 4: a crude computer-generated world, the Developer 2026-11-06)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--simlook="):
			look = int(a.get_slice("=", 1))


## Over the graphics settings, every time they're applied (main._apply_quality's end).
func apply(main: Node) -> void:
	_env = main.env
	_main = main
	if _sky == null:
		_sky_mat = ShaderMaterial.new()
		_sky_mat.shader = load("res://shaders/sim_deck_sky.gdshader")
		_sky = Sky.new()
		_sky.sky_material = _sky_mat
	main.terrain_view.set_ground(0)  # (its own early out: the deck's materials on the rings)
	for n in [main.skystyle, main.mstyle, main.weather]:
		if n != null:
			n.visible = false  # (clouds, the horizon's ridges, rain, the PAINTED look's cards)
	GroundDetail.apply(main.props, false)
	_fog = Color(0.85, 0.87, 0.91) if look == 2 else (Color(0.48, 0.53, 0.58) if look == 6 else (Color(0.02, 0.05, 0.1) if look == 7 else FOG_COL))
	var p: Vector3 = main.player.pos if main.player != null else Vector3(864.0, 89.0, 13610.0)  # (the sims' start)
	var spot := Vector3(p.x, p.z - 900.0, 700.0) if look == 4 else Vector3(p.x, p.z, 450.0)
	for mi in main.terrain_view.rings:
		var gm := mi.material_override as ShaderMaterial
		gm.set_shader_parameter("look", 0 if look == 3 else look)
		gm.set_shader_parameter("spot", spot)
		if _no_edge:
			gm.set_shader_parameter("edge_r", Vector2(1.0e9, 2.0e9))
	var sm := _sky_mat
	if look == 1:
		sm.set_shader_parameter("line_col", Color(0.25, 1.0, 0.45))
	elif look == 2:
		sm.set_shader_parameter("line_col", Color(0.25, 0.42, 0.8))
		sm.set_shader_parameter("base_col", Color(0.86, 0.88, 0.92))
		sm.set_shader_parameter("grid_k", 0.35)
		sm.set_shader_parameter("glow_k", 0.0)
	elif look == 7:
		sm.set_shader_parameter("plain", 1.0)
		sm.set_shader_parameter("top_col", Color(0.01, 0.015, 0.04))
		sm.set_shader_parameter("hor_col", Color(0.03, 0.09, 0.16))
	elif look == 6:
		sm.set_shader_parameter("plain", 1.0)
		sm.set_shader_parameter("plain_grid", 0.0 if _no_edge else 0.45)  # (its grid: the edges and the sky plainly the sim's, the Developer 2026-12-11)
		_env.fog_density *= 0.5  # (main set it fresh just before: lighter haze, the far hills still there)
	if look == 3 and main.chase_view.material == null:
		var cm := ShaderMaterial.new()
		cm.shader = load("res://shaders/sim_crt.gdshader")
		main.chase_view.material = cm
	_look()


func _exit_tree() -> void:
	on = false  # (the mission's over: no other scene's ground inherits it)


func _process(_dt: float) -> void:
	if (look == 4 or look == 5) and _main != null and _main.player != null:
		# (the previews: the red zone 900 m ahead / the boundary 700 m ahead, wherever the player heads)
		var p: Vector3 = _main.player.pos
		var v: Vector3 = _main.player.vel
		var f := Vector2(v.x, v.z).normalized() if Vector2(v.x, v.z).length() > 5.0 else Vector2(0.0, -1.0)
		var c := Vector2(p.x, p.z) + f * (350.0 if look == 4 else -1250.0)
		for mi in _main.terrain_view.rings:
			(mi.material_override as ShaderMaterial).set_shader_parameter("spot", Vector3(c.x, c.y, 260.0 if look == 4 else 1500.0))
	if _env != null and (_env.sky != _sky or _sky.sky_material != _sky_mat or _env.fog_light_color != _fog):
		_look()  # (the weather and the sky styles set these again now and then)


func _look() -> void:
	_env.background_mode = Environment.BG_SKY
	_env.sky = _sky
	_sky.sky_material = _sky_mat
	_env.fog_light_color = _fog
	_env.fog_sun_scatter = 0.0
	_env.fog_aerial_perspective = 0.0
	_env.fog_height_density = 0.0
