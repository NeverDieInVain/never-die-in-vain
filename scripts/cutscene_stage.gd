class_name CutsceneStage
extends Node3D
## A CUTSCENE's world (scripts/cutscene.gd's data, played): the zone's ground (TerrainView, its trees and
## buildings: Props), the sky and sun, the game's own models driven as puppets (MechModel for a TSF, the
## swarm's meshes and shader for the BETA), the game's effects (DefenceFx's tracers, flashes and smoke;
## Gore), sounds, and a camera on the file's track. Lives in a SubViewport of its own (own_world_3d): the
## viewer (scripts/cutscene_viewer.gd) shows it full screen; later a lounge TV or the briefing projector
## can show the same viewport's texture.
##
## The clock is ours: seek(t) puts everything where the file says at t (the TSFs' springs pre-rolled for
## PREROLL s so their pose has settled, the tracers and smoke already in the air re-laid), advance(dt)
## plays on (sounds and gore only then). Frame stepping is seek / advance by 1 / fps.
##
## It borrows the game's globals while it's up (Game.swarm, .gore, .player, .world_root, .props, .sfx, the
## zone) and gives them back when it leaves the tree.

const PREROLL := 0.8  # s of pose springs run before a seek's time
const STEP := 1.0 / 60.0
const TRACER_COL := Color(1.0, 0.82, 0.45, 1.0)
const ROUND_SPEED := 700.0  # m/s: slower than the Type-87's real ~1100, so a cutscene's rounds read on screen

var cs: Cutscene
var clock := 0.0
var cam: Camera3D
var env: Environment
var sun: DirectionalLight3D
var tv: Node3D
var swarm: Swarm
var gore: Gore
var fx  # DefenceFx
var props: Props
var ear: Node3D
var sfx: Sfx
var free_cam := false  # the viewer flies the camera itself
var sound := true
var with_props := true
var puppets := {}  # actor id -> puppet dictionary
var panels: CutscenePanels
var _lights: Array = []  # [OmniLight3D, flicker, base energy]
var _saved := {}
var _zone0 := ""
## The zone this stage loaded stays when it leaves (the lounge TV: TvView puts the base's back once, when it closes, not
## after every programme; NDIV-2Y, 2026-12-21: an 8 GB laptop's lounge loaded ASAGIRI's ground 8 times in 5 minutes, then
## ran out of memory).
var keep_zone := false
var _zone_set := false  # (open() changed the zone: a studio piece leaves it alone)
var _mission0 := ""
var _hits: Array = []  # [t, at, size]: rounds still in the air (gore when they land; advance only)
var _beta_t0 := 16.0  # (beta_t = this + clock: the swarm shader's clock, ours; never near 0)


## Build the world for a cutscene (in the tree already). Takes a few hundred ms (the swarm's meshes).
func open(p_cs: Cutscene) -> void:
	cs = p_cs
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # (placed per frame: the children inherit it)
	for k in ["swarm", "gore", "player", "world_root", "props", "sfx"]:
		_saved[k] = Game.get(k)
	_zone0 = String(Terrain.zone)
	_mission0 = Game.mission_id
	# (a studio piece, all 2D, never shows the ground: the zone isn't loaded for it, the news on the lounge TV included)
	if not bool(cs.data.get("studio", false)):
		Terrain.set_zone(cs.zone)
		_zone_set = cs.zone != _zone0
	Game.origin = Vector3.ZERO
	RenderingServer.global_shader_parameter_set("origin_xz", Vector2.ZERO)
	DebugScenes._mission = {"formations": []}  # (the swarm: no BETA of its own, only its meshes and shader)
	Game.mission_id = "debug/cutscene"
	_environment()
	var root := Node3D.new()
	root.name = "World"
	add_child(root)
	Game.world_root = root
	var studio := bool(cs.data.get("studio", false))  # (a studio piece, all 2D: no ground, no BETA meshes: it loads at once)
	if not studio:
		tv = preload("res://scripts/terrain_view.gd").new()
		add_child(tv)
	ear = preload("res://scripts/cine_listener.gd").new()
	root.add_child(ear)
	Game.player = ear
	if Game.sfx == null:
		sfx = Sfx.new()
		add_child(sfx)
		Game.sfx = sfx
	gore = Gore.new()
	root.add_child(gore)
	Game.gore = gore
	if not studio:
		Swarm.new_look = not BetaMeshes.old_look()
		swarm = Swarm.new()
		root.add_child(swarm)
		swarm.set_process(false)  # (its clock is ours: beta_t)
		Game.swarm = swarm
	# (the swarm read its empty formations in its _ready: the mission id goes straight back, so a lounge
	# showing a cutscene on its TV keeps its own mission picked)
	Game.mission_id = _mission0
	DebugScenes._mission = {}
	fx = preload("res://scripts/defence_fx.gd").new()
	root.add_child(fx)
	fx.set_process(false)  # (its clock is ours too: tracers and smoke scrub with the scene)
	(fx._mats[0] as ShaderMaterial).set_shader_parameter("width", float(cs.data.get("tracer_width", 0.5)))  # (the streaks: the mission's own width; the Developer 2026-11-07: "weird super huge bullets and tracers" at 1.4-2.2)
	if with_props and bool(cs.data.get("props", true)) and not studio:
		props = Props.new()
		props.staged = true  # (built here, part by part: not again in its _ready)
		root.add_child(props)
		Game.props = props
		for part in props.build_parts():
			part.call()
	if props == null and cs.data.has("set"):
		_build_set(root)
	for sl: Dictionary in cs.data.get("slabs", []):
		_slab(root, sl)
	_tunnel_set()
	# Lights of the file's own ("lights": [{"at": [x, h, z], "color", "energy", "range", "flicker": 0..1}]: a
	# room's lamp, a TV's glow; a closed house keeps the sun out).
	for l: Dictionary in cs.data.get("lights", []):
		var ol := OmniLight3D.new()
		ol.light_color = Color.html(String(l.get("color", "#ffd9a0")))
		ol.light_energy = float(l.get("energy", 1.5))
		ol.omni_range = float(l.get("range", 8.0))
		ol.shadow_enabled = bool(l.get("shadows", false))
		add_child(ol)
		ol.global_position = cs.world(Cutscene._v3(l.get("at", [0, 2, 0])))
		_lights.append([ol, float(l.get("flicker", 0.0)), ol.light_energy])
	cam = Camera3D.new()
	cam.near = 0.5
	cam.far = 9000.0
	cam.fov = 50.0
	add_child(cam)
	cam.current = true
	# The 2D layer (stills, anime effects, the dialogue panel, cards, subtitles), in the same picture.
	var cl := CanvasLayer.new()
	cl.layer = 1
	add_child(cl)
	panels = CutscenePanels.new()
	panels.stage = self
	cl.add_child(panels)
	for a: Dictionary in cs.actors:
		_add_actor(a)
	_flares_set()
	if cs.data.has("fireworks") or cs.data.has("fountains") or cs.data.has("confetti"):  # (a show: scripts/stage_fireworks.gd)
		_show = preload("res://scripts/stage_fireworks.gd").new()
		add_child(_show)
		_show.setup(cs)
	if cs.data.has("cam_lamp_from"):  # (a shot from inside a machine: its own lamp, from the camera, from this time on)
		_cam_lamp = SpotLight3D.new()
		_cam_lamp.position = Vector3(0, -2.0, -1.0)
		_cam_lamp.light_color = Color(0.86, 0.92, 1.0)
		_cam_lamp.light_energy = 42.0
		_cam_lamp.spot_range = 1000.0
		_cam_lamp.spot_angle = 36.0
		_cam_lamp.spot_attenuation = 0.8
		cam.add_child(_cam_lamp)
	seek(0.0)


func _environment() -> void:
	env = Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	var tods := {
		"day": [Color(0.22, 0.38, 0.64), Color(0.6, 0.64, 0.68), Vector3(-50, -30, 0), 1.0, Color(1, 0.97, 0.92), 0.6],
		"dusk": [Color(0.16, 0.2, 0.38), Color(0.86, 0.56, 0.36), Vector3(-12, -60, 0), 0.8, Color(1.0, 0.72, 0.5), 0.45],
		"overcast": [Color(0.42, 0.45, 0.5), Color(0.62, 0.63, 0.64), Vector3(-60, -20, 0), 0.55, Color(0.9, 0.92, 0.95), 0.75],
		"night": [Color(0.02, 0.03, 0.07), Color(0.08, 0.1, 0.16), Vector3(-35, 40, 0), 0.25, Color(0.6, 0.7, 1.0), 0.25],
	}
	var td: Array = tods.get(cs.tod, tods["day"])
	sm.sky_top_color = td[0]
	sm.sky_horizon_color = td[1]
	sm.ground_horizon_color = td[1]
	sm.ground_bottom_color = Color(0.3, 0.3, 0.3)
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = (td[1] as Color).lerp(Color(0.55, 0.58, 0.62), 0.5)
	env.ambient_light_energy = float(td[5])
	env.fog_enabled = true
	env.fog_light_color = td[1]
	env.fog_density = 0.00009
	env.fog_sky_affect = 0.0
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	if cs.data.has("glow"):  # (bright things bleed light: its intensity, a night show's)
		env.glow_enabled = true
		env.glow_intensity = float(cs.data["glow"])
		env.glow_bloom = 0.04
		env.glow_hdr_threshold = 0.9
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = td[2]
	sun.light_energy = float(td[3])
	sun.light_color = td[4]
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 400.0
	add_child(sun)


## The game state borrowed, given back (Game is an autoload: it outlives the stage).
func _exit_tree() -> void:
	for k in _saved:
		Game.set(k, _saved[k])
	Game.mission_id = _mission0
	DebugScenes._mission = {}
	if _zone_set and not keep_zone and _zone0 != "":
		Terrain.set_zone(_zone0)


# --- Actors -------------------------------------------------------------------------------------------------

## FILMING IN THE HIVE (the Developer 2026-11-06, the classroom's footage): no sky, no sun, no terrain; the tunnel's own dark
## and its floors; the only light what the machines carry and drop.
func _tunnel_set() -> void:
	if Terrain.interior == null:
		return
	var look: Dictionary = Terrain.interior.layout.get("look", {})
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.004, 0.004, 0.005)
	env.ambient_light_energy = float(look.get("ambient", 0.05))
	env.ambient_light_color = Color(0.5, 0.52, 0.56)
	env.fog_light_color = Color(0.012, 0.012, 0.012)
	env.fog_density = float(look.get("fog", 0.001))
	env.fog_sky_affect = 1.0
	sun.visible = false
	if tv != null:
		tv.visible = false
	Terrain.interior.cine_mode()


func _floor_under(pos: Vector3) -> float:
	if Terrain.interior != null:
		return Terrain.interior.floor_at(pos + Vector3(0, 3.0, 0))
	# (the sea's surface over the sea, as Cutscene.world places them: a machine at the waterline stood "2 m up" over the
	# seabed and took its airborne pose, arms up - the Developer 2026-11-07: "models dont stand upright")
	return Terrain.surface(pos.x, pos.z)


## An actor's "lamps": the machine's own lights: a beam along its view, a little spill on itself.
func _lamps_on(m: Node3D) -> void:
	var sp := SpotLight3D.new()
	sp.position = Vector3(0, 14.0, -3.0)
	sp.rotation_degrees = Vector3(-2.0, 0.0, 0.0)
	sp.light_color = Color(0.86, 0.92, 1.0)
	sp.light_energy = 42.0
	sp.spot_range = 1000.0
	sp.spot_angle = 30.0
	sp.spot_attenuation = 0.8
	sp.shadow_enabled = true
	m.add_child(sp)
	var ol := OmniLight3D.new()
	ol.position = Vector3(0, 12.0, 7.0)
	ol.light_color = Color(0.8, 0.86, 1.0)
	ol.light_energy = 1.4
	ol.omni_range = 34.0
	m.add_child(ol)


# THE FLARES ("flares": [{t, at (world), floor, v: [x, z]}]; the Developer 2026-11-06: "do proper flares"): lobbed from a machine,
# tumbling down on an arc, then burning on the floor: a white-hot core in a red bloom, spitting sparks, a column of lit smoke, the
# light jumping with it. Placed from the clock; the sparks and smoke are particles, so they want the scene played, not scrubbed.
const FLARE_G := 26.0  # m/s^2
const FLARE_BURN := 18.0
var _cam_lamp: SpotLight3D
var _beams: Array = []  # [core MeshInstance3D, glow MeshInstance3D, OmniLight3D]: a pool for "beam" events


## "beam" events (a Laser-class's shot: {"t", "from", "to" (points), "dur", "width" m}): a white-hot core in a
## blue-white glow, flaring up and dying, a light where it lands. From the clock: it scrubs.
func _beams_tick(t: float) -> void:
	var slot := 0
	for e: Dictionary in cs.events:
		if String(e.get("do", "")) != "beam":
			continue
		var et := float(e["t"])
		var dur := float(e.get("dur", 1.2))
		if t < et or t > et + dur:
			continue
		if slot >= _beams.size():
			_beams.append(_beam_new())
		var b: Array = _beams[slot]
		slot += 1
		var a := cs.point(e.get("from", ""), t)
		var z := cs.point(e.get("to", ""), t)
		var u := (t - et) / maxf(dur, 0.01)
		var k := minf(u / 0.08, 1.0) * (1.0 - smoothstep(0.75, 1.0, u))
		var wd := float(e.get("width", 1.6))
		var mid := (a + z) * 0.5
		var d := z - a
		var ln := d.length()
		if ln < 0.1:
			continue
		var bs := Basis.looking_at(d / ln, Vector3.UP if absf(d.normalized().y) < 0.98 else Vector3.RIGHT)
		bs = bs * Basis(Vector3.RIGHT, PI * 0.5)  # (the cylinder's axis is Y: lay it along the beam)
		var fine := bool(e.get("fine", false))
		for j in [3, 4]:  # ("fine": true, the Laser-class's own: the game's fine beam, LaserNet._fine_res - the Developer 2026-11-07 "laser class beams also arent using the new thinner beam")
			var fm: MeshInstance3D = b[j]
			fm.visible = fine
			if fine:
				var s := maxf(k, 0.05)
				fm.global_transform = Transform3D(bs * Basis.from_scale(Vector3(s, ln, s)), mid)
		for j in 2:
			var mi: MeshInstance3D = b[j]
			mi.visible = not fine
			if fine:
				continue
			var r := wd * (0.35 if j == 0 else 1.6) * (0.6 + 0.4 * k)
			mi.global_transform = Transform3D(bs * Basis.from_scale(Vector3(r, ln, r)), mid)
			(mi.material_override as StandardMaterial3D).albedo_color.a = k * (1.0 if j == 0 else 0.35)
		var ol: OmniLight3D = b[2]
		ol.visible = true
		ol.global_position = z + Vector3(0, 4, 0)
		ol.light_energy = 18.0 * k * (0.4 if fine else 1.0)
	for i in range(slot, _beams.size()):
		for j in 5:
			(_beams[i][j] as Node3D).visible = false


func _beam_new() -> Array:
	var out := []
	for j in 2:
		var cm := CylinderMesh.new()
		cm.top_radius = 1.0
		cm.bottom_radius = 1.0
		cm.height = 1.0
		cm.radial_segments = 10
		cm.rings = 1
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.albedo_color = Color(1.0, 0.92, 0.85, 1) if j == 0 else Color(1.0, 0.24, 0.08, 0.35)  # (white-hot core in the Laser-class's red: HeavyLaser.BEAM_TINT)
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		var mi := MeshInstance3D.new()
		mi.mesh = cm
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 16384.0
		mi.visible = false
		add_child(mi)
		out.append(mi)
	var ol := OmniLight3D.new()
	ol.light_color = Color(1.0, 0.45, 0.3)
	ol.omni_range = 120.0
	ol.visible = false
	add_child(ol)
	out.append(ol)
	if LaserNet._fine_res.is_empty():
		LaserNet._fine_res = LaserNet._make_fine_res()
	for layer in LaserNet._fine_res:  # (3, 4: the fine beam's glow and core)
		var fm := MeshInstance3D.new()
		fm.mesh = layer[0]
		fm.material_override = layer[1]
		fm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fm.extra_cull_margin = 16384.0
		fm.visible = false
		add_child(fm)
		out.append(fm)
	return out
var _show: Node3D = null  # (the file's fireworks, fountains and confetti)
var _flare_slots: Array = []  # one a flare: {light, core, bloom, sparks, smoke}


static func _flare_tex(inner: Color, outer: Color, hard: float) -> GradientTexture2D:
	var g := Gradient.new()
	g.colors = PackedColorArray([inner, inner, outer, Color(outer.r, outer.g, outer.b, 0.0)])
	g.offsets = PackedFloat32Array([0.0, hard, minf(hard + 0.25, 0.9), 1.0])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 64
	t.height = 64
	return t


static func _flare_mat(tex: Texture2D, add := true) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = tex
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if add else BaseMaterial3D.BLEND_MODE_MIX
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.no_depth_test = false
	return m


func _flares_set() -> void:
	if not cs.data.has("flares"):
		return
	var core_m := _flare_mat(_flare_tex(Color(1.0, 0.97, 0.9), Color(1.0, 0.5, 0.35), 0.35))
	var bloom_m := _flare_mat(_flare_tex(Color(1.0, 0.25, 0.14, 0.4), Color(0.85, 0.08, 0.05, 0.1), 0.05))
	var spark_m := _flare_mat(_flare_tex(Color(1.0, 0.9, 0.65), Color(1.0, 0.45, 0.15), 0.3))
	var smoke_m := _flare_mat(_flare_tex(Color(0.42, 0.2, 0.18, 0.1), Color(0.26, 0.12, 0.12, 0.05), 0.05), false)
	for _f in cs.data.get("flares", []):
		var ol := OmniLight3D.new()
		ol.light_color = Color(1.0, 0.42, 0.26)
		ol.omni_range = 300.0
		ol.omni_attenuation = 0.9
		ol.shadow_enabled = true
		ol.visible = false
		add_child(ol)
		var quad := func(size: float, mat: Material) -> MeshInstance3D:
			var q := QuadMesh.new()
			q.size = Vector2(size, size)
			q.material = mat
			var mi := MeshInstance3D.new()
			mi.mesh = q
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visible = false
			add_child(mi)
			return mi
		var sparks := CPUParticles3D.new()
		var sq := QuadMesh.new()
		sq.size = Vector2(0.9, 0.9)
		sq.material = spark_m
		sparks.mesh = sq
		sparks.amount = 34
		sparks.lifetime = 0.9
		sparks.local_coords = false
		sparks.direction = Vector3.UP
		sparks.spread = 62.0
		sparks.initial_velocity_min = 7.0
		sparks.initial_velocity_max = 21.0
		sparks.gravity = Vector3(0, -26.0, 0)
		sparks.scale_amount_min = 0.5
		sparks.scale_amount_max = 1.3
		sparks.emitting = false
		sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(sparks)
		var smoke := CPUParticles3D.new()
		var mq := QuadMesh.new()
		mq.size = Vector2(16.0, 16.0)
		mq.material = smoke_m
		smoke.mesh = mq
		smoke.amount = 70
		smoke.lifetime = 7.0
		smoke.local_coords = false
		smoke.direction = Vector3.UP
		smoke.spread = 11.0
		smoke.initial_velocity_min = 5.0
		smoke.initial_velocity_max = 9.0
		smoke.gravity = Vector3(0.5, 0.3, 0.2)
		smoke.damping_min = 0.4
		smoke.damping_max = 0.8
		smoke.scale_amount_min = 0.5
		smoke.scale_amount_max = 2.6
		smoke.emitting = false
		smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(smoke)
		_flare_slots.append({"light": ol, "core": quad.call(3.4, core_m), "bloom": quad.call(30.0, bloom_m), "sparks": sparks, "smoke": smoke})


func _flares_tick(t: float) -> void:
	var fl: Array = cs.data.get("flares", [])
	for i in _flare_slots.size():
		var f: Dictionary = fl[i]
		var sl: Dictionary = _flare_slots[i]
		var age := t - float(f["t"])
		var on := age >= 0.0 and age <= FLARE_BURN
		(sl["light"] as Node3D).visible = on
		(sl["core"] as Node3D).visible = on
		(sl["bloom"] as Node3D).visible = on
		(sl["sparks"] as CPUParticles3D).emitting = on
		(sl["smoke"] as CPUParticles3D).emitting = on and age < FLARE_BURN - 3.0
		if not on:
			continue
		var from := Cutscene._v3(f["at"])
		var fy := float(f["floor"]) + 0.5
		var fall_t := sqrt(maxf(2.0 * (from.y - fy) / FLARE_G, 0.0))
		var ta := minf(age, fall_t)
		var v: Array = f.get("v", [0.0, 0.0])
		var at := Vector3(from.x + float(v[0]) * ta, maxf(fy, from.y - 0.5 * FLARE_G * ta * ta), from.z + float(v[1]) * ta)
		var fade := clampf(age / 0.2, 0.0, 1.0) * clampf((FLARE_BURN - age) / 3.0, 0.0, 1.0)
		# (a real flare's light jumps about: three beats that never line up, and a sudden dip now and then)
		var dip := 0.55 if sin(t * 5.7 + float(f["t"]) * 3.1) > 0.93 else 1.0
		var flick := (0.74 + 0.16 * sin(t * 37.0 + float(f["t"])) + 0.1 * sin(t * 23.0 + float(f["t"]) * 2.0)) * dip
		(sl["light"] as OmniLight3D).global_position = at + Vector3(0, 2.0, 0)
		(sl["light"] as OmniLight3D).light_energy = 22.0 * fade * flick
		(sl["core"] as Node3D).global_position = at + Vector3(0, 0.8, 0)
		(sl["core"] as Node3D).scale = Vector3.ONE * (0.4 + 0.75 * fade * flick)
		(sl["bloom"] as Node3D).global_position = at + Vector3(0, 1.5, 0)
		(sl["bloom"] as Node3D).scale = Vector3.ONE * (0.3 + 0.8 * fade * flick)
		(sl["sparks"] as Node3D).global_position = at
		(sl["smoke"] as Node3D).global_position = at + Vector3(0, 1.0, 0)


func _add_actor(a: Dictionary) -> void:
	var kind := String(a.get("kind", "tsf"))
	var pid := String(a.get("id", "a%d" % puppets.size()))
	var pu := {"a": a, "kind": kind, "id": pid, "seed": float(abs(hash(pid)) % 997) + 0.5}
	if kind == "tsf":
		var lv = a.get("livery", Livery.DEFAULT)  # (a preset's name, or a scheme of its own: {"main", "trim", "accent", "pattern", "decals"})
		var liv := Livery.normalize(lv if lv is Dictionary else Livery.preset(String(lv))).duplicate(true)
		if a.has("rifle"):
			liv["rifle"] = a["rifle"]
		if a.has("pintle"):
			liv["pintle"] = a["pintle"]
		if MechModel.is_a10(String(a.get("style", ""))) and not a.has("livery"):
			liv = Livery.normalize(Livery.preset("WARTHOG CAMO")).duplicate(true)  # (the A-10 TSA's own scheme: data/allies.json)
		if not a.has("livery"):
			liv = Livery.as_ai(liv)  # (an actor without a scheme of its own: an AI's markings, Livery.AI_MARKINGS)
		var st_ := String(a.get("style", ""))
		if st_ == "a10":  # (THE A-10 is the kitbash from 2026-11-15: an actor's "a10" builds it; the old one mothballed)
			st_ = "a10k"
		var m := MechModel.new(Color.WHITE, Color.WHITE, true, liv, int(a.get("number", 1)), st_ if st_ != "" else MechModel.style_for({"pilot": pid, "role": "cutscene"}))
		m.anim_lod = false
		add_child(m)
		if MechModel.is_a10(String(a.get("style", ""))):
			m.set_unarmed(true)  # (no hand guns: its shoulder rotaries, laid forward and spun by "fire" events with "rotaries")
		if bool(a.get("lamps", false)):
			_lamps_on(m)
			pu["lamps"] = m.get_children().filter(func(c): return c is Light3D)
		m.set_process(false)  # (posed on our clock: _tsf)
		pu["model"] = m
		if bool(a.get("unarmed", false)):
			m.set_unarmed(true)  # (bare hands, no rifles or holsters: the dancers)
		if String(a.get("sword", "")) == "two" and MechModel.is_v3(m.style):
			MechV3.hold_sword(m, true, true)  # (the Type-79 in both hands from the start: no rifles)
			m.sword_play = true
		elif String(a.get("sword", "")) == "dual" and MechModel.is_v3(m.style):
			MechV3.hold_sword(m, true, false)  # (two Type-79s, one in each hand: the trailer's Ace)
			MechV3.hold_sword2(m, true)
			m.sword_play = true
			m.cutscene_trails = true
		elif String(a.get("sword", "")) == "one" and MechModel.is_v3(m.style):
			MechV3.hold_sword(m, true, false)  # (sword and gun, the trailer's Ace: the Type-79 in the right hand, the rifle in the left)
			m.sword_play = true
		var jet := AudioStreamPlayer3D.new()
		jet.bus = Game.sfx_bus()
		jet.stream = load("res://audio/sfx/jet_body.ogg")
		jet.unit_size = 40.0
		jet.max_db = 0.0
		jet.volume_db = -80.0
		m.add_child(jet)
		pu["jet"] = jet
		pu["prev_vel"] = Vector3.ZERO
		pu["thrust"] = Vector3.ZERO
	elif Swarm.KIND_I.has(_beta_kind(kind)):
		var bk := _beta_kind(kind)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = swarm._near_mesh[bk]
		mm.instance_count = 1
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = swarm._mats[bk]
		if Terrain.interior != null:  # (on a tunnel's floors, not the heightmap: the shader takes its height from the transform)
			var own := (swarm._mats[bk] as ShaderMaterial).duplicate() as ShaderMaterial
			own.set_shader_parameter("own_ground", 1.0)
			mi.material_override = own
		mi.custom_aabb = AABB(Vector3(-20000, -2000, -20000), Vector3(40000, 6000, 40000))  # (the shader grounds them)
		add_child(mi)
		pu["bk"] = bk
		pu["mm"] = mm
		pu["mi"] = mi
		if bk == "grappler":
			var sw := MeshInstance3D.new()
			sw.mesh = swarm._swing_mesh
			var mat := (swarm._mats["grappler"] as ShaderMaterial).duplicate() as ShaderMaterial
			mat.set_shader_parameter("gait_on", 0.0)
			if Terrain.interior != null:
				mat.set_shader_parameter("own_ground", 1.0)
			sw.material_override = mat
			sw.set_instance_shader_parameter("solo_w", float(pu["seed"]))
			sw.visible = false
			add_child(sw)
			pu["swing"] = sw
	elif kind == "model":
		var ps = load(String(a.get("scene", ""))) if ResourceLoader.exists(String(a.get("scene", ""))) else null
		if not ps is PackedScene:
			push_warning("Cutscene: actor '%s': no model %s" % [pid, a.get("scene", "")])
			return
		var root3: Node3D = (ps as PackedScene).instantiate()
		var holder := Node3D.new()  # (placed per frame; the model's own root keeps its import transform)
		holder.add_child(root3)
		root3.rotation.y += deg_to_rad(float(a.get("model_yaw", 0.0)))  # (a model built facing another way than -Z: degrees)
		add_child(holder)
		pu["node"] = holder
		pu["scale"] = float(a.get("scale", 1.0))
		pu["parts"] = {}
		pu["rest"] = {}
		for n in _all_nodes(root3):
			if n is Node3D:
				(pu["parts"] as Dictionary)[String(n.name)] = n
				(pu["rest"] as Dictionary)[String(n.name)] = (n as Node3D).transform
		if bool(a.get("toon", false)):
			_toon(root3)
		# "vc": a material as the game paints the model in code (the landing craft: PropDetail.vc("metal") over its
		# vertex colours); "hide": parts not to draw (its far LOD); "hull": [half beam, half length] the sea kept out
		# of its hull (Sea.hull), as the game's own.
		if a.has("vc"):
			var vm := PropDetail.vc(String(a["vc"]), 3.0, false, 900.0)
			for mi3: MeshInstance3D in root3.find_children("*", "MeshInstance3D", true, false):
				mi3.material_override = vm
		for hn in a.get("hide", []):
			var hnode := root3.find_child(String(hn), true, false)
			if hnode is Node3D:
				(hnode as Node3D).visible = false
		if a.has("hull"):
			Sea.hull(holder, float(a["hull"][0]), float(a["hull"][1]))
		for scr in (a.get("screens", {}) as Dictionary):  # {"node": "res://picture.png"}: a picture on a screen, glowing
			var sn = (pu["parts"] as Dictionary).get(String(scr))
			if sn is MeshInstance3D and ResourceLoader.exists(String(a["screens"][scr])):
				var sm := StandardMaterial3D.new()
				sm.albedo_texture = load(String(a["screens"][scr]))
				sm.emission_enabled = true
				sm.emission_texture = sm.albedo_texture
				sm.emission_energy_multiplier = 1.2
				sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				(sn as MeshInstance3D).material_override = sm
	elif kind == "herd":
		if not _herd_add(pu, a):
			return
	elif kind == "fort":
		_fort_add(pu, a)
	elif kind == "heavy_laser":
		var st2 := FortStub.new()
		st2.world_root = Game.world_root
		st2.sfx = Game.sfx
		st2.player = Game.player
		var hl := HeavyLaser.new(st2, Vector3.ZERO, 0.0)
		add_child(hl)
		hl.set_process(false)
		hl.set_physics_process(false)
		pu["hl"] = hl
		pu["stub"] = st2
	elif kind == "pilot":
		_pilot_add(pu, a)
	elif kind == "a6":
		var ps6: PackedScene = load(String(a.get("scene", "res://assets/units/a6/a6_wadatsumi.glb")))
		var m6 := ps6.instantiate() as Node3D
		add_child(m6)
		A6Livery.apply(m6, String(a.get("livery", A6Livery.DEFAULT)), false)
		pu["node"] = m6
		var ap := m6.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if ap:
			ap.pause()
			pu["ap"] = ap
	else:
		push_warning("Cutscene: actor '%s' has an unknown kind '%s'" % [pid, kind])
		return
	puppets[pid] = pu


# --- A herd (the trailer, the Developer 2026-11-07: hundreds of BETA on the beach) ------------------------------

## "kind": "herd": `count` BETA of one `beta` kind (tank / warrior / grappler / destroyer / laser) scattered over an
## ellipse `area` [rx, rz] m round the herd's centre, which the keys move like any actor's ("face": "path" heads
## them; each one wanders off its line by `wander` m and walks at its own pace). They die:
##   "cull" events {"herd", "t", "at" (a point), "r"}: every one within r of the point at t (a sword's arc, a burst);
##   "attrition": [[t0, t1, frac], ...]: frac of the herd dropping, spread over t0..t1 (the fire it walks into).
## One MultiMesh, the swarm's own mesh and shader, posed from the clock: it scrubs.
func _herd_add(pu: Dictionary, a: Dictionary) -> bool:
	var bk := _beta_kind(String(a.get("beta", "tank")))
	if not Swarm.KIND_I.has(bk) or swarm == null:
		push_warning("Cutscene: herd '%s': no BETA kind '%s'" % [pu["id"], bk])
		return false
	var n := int(a.get("count", 60))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = swarm._far_mesh.get(bk, swarm._near_mesh[bk]) if bool(a.get("far", false)) else swarm._near_mesh[bk]  # (the near mesh always unless "far": true - the Developer 2026-11-07: "far render tanks up close")
	mm.instance_count = n
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = swarm._mats[bk]
	mi.custom_aabb = AABB(Vector3(-20000, -2000, -20000), Vector3(40000, 6000, 40000))
	add_child(mi)
	pu["bk"] = bk
	pu["herd"] = true
	pu["mm"] = mm
	pu["mi"] = mi
	var ar: Array = a.get("area", [60.0, 40.0])
	var rx := float(ar[0])
	var rz := float(ar[1]) if ar.size() > 1 else rx
	var sd: float = pu["seed"]
	var offs := PackedVector2Array()
	var meta := PackedVector4Array()  # (pace, wander phase, yaw jitter, its own seed)
	for i in n:
		var h1 := Swarm._hash01(sd + i * 1.618)
		var h2 := Swarm._hash01(sd * 0.7 + i * 2.414 + 0.3)
		var rr := sqrt(h1)
		var ang := h2 * TAU
		offs.append(Vector2(cos(ang) * rr * rx, sin(ang) * rr * rz))
		meta.append(Vector4(0.85 + 0.3 * Swarm._hash01(i * 3.7 + sd), Swarm._hash01(i * 5.1 + sd) * TAU, (Swarm._hash01(i * 7.3 + sd) - 0.5) * 0.5, float(i) * 0.731 + sd))
	pu["offs"] = offs
	pu["meta"] = meta
	# When each dies (or -1): the attrition's share of them first (seeded), then culls are tested per frame.
	var die_t := PackedFloat32Array()
	die_t.resize(n)
	die_t.fill(-1.0)
	for att: Array in a.get("attrition", []):
		var t0 := float(att[0])
		var t1 := float(att[1])
		var frac := float(att[2])
		for i in n:
			var h := Swarm._hash01(i * 9.17 + sd * 0.37 + t0)
			if die_t[i] < 0.0 and h < frac:
				die_t[i] = t0 + (t1 - t0) * h / maxf(frac, 0.001)
	pu["die_t"] = die_t
	return true


func _herd_pos(pu: Dictionary, i: int, t: float) -> Vector3:
	var a: Dictionary = pu["a"]
	var p := cs.pose_at(a, t * float((pu["meta"] as PackedVector4Array)[i].x) if bool(a.get("own_pace", false)) else t)
	var o: Vector2 = (pu["offs"] as PackedVector2Array)[i]
	var md: Vector4 = (pu["meta"] as PackedVector4Array)[i]
	var wv := float(a.get("wander", 4.0))
	var yaw: float = p["yaw"]
	var b := Basis(Vector3.UP, yaw)
	var off := b * Vector3(o.x + sin(t * 0.37 + md.y) * wv, 0.0, o.y + sin(t * 0.23 + md.y * 1.7) * wv * 0.5)
	return (p["pos"] as Vector3) + off


func _herd(pu: Dictionary, t: float) -> void:
	var mm: MultiMesh = pu["mm"]
	var a: Dictionary = pu["a"]
	var n := mm.instance_count
	var die_t: PackedFloat32Array = pu["die_t"]
	var meta: PackedVector4Array = pu["meta"]
	var culls: Array = []
	for e: Dictionary in cs.events:
		if String(e.get("do", "")) == "cull" and String(e.get("herd", "")) == pu["id"] and float(e["t"]) <= t:
			culls.append(e)
	var p := cs.pose_at(a, t)
	var hv := Vector2((p["vel"] as Vector3).x, (p["vel"] as Vector3).z).length()
	var yaw: float = p["yaw"]
	var poses := int(Swarm.CORPSE_POSES.get(pu["bk"], 1))
	for i in n:
		var died := die_t[i]
		for e: Dictionary in culls:
			var et := float(e["t"])
			if died >= 0.0 and died <= et:
				break
			var c := cs.point(e.get("at", ""), et)
			var hp := _herd_pos(pu, i, et)
			if Vector2(hp.x - c.x, hp.z - c.z).length() <= float(e.get("r", 20.0)):
				died = et
				break
		var md := meta[i]
		var dead := died >= 0.0 and t >= died
		var pos := _herd_pos(pu, i, died if dead else t)
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, yaw + md.z), Vector3(pos.x, 0.0, pos.z)))
		if dead:
			var pose := int(Swarm._hash01(md.w * 0.618 + 0.37) * float(poses))
			mm.set_instance_custom_data(i, Color(1.0 + pose, Swarm._hash01(md.w * 1.37 + 0.11), 1.0 + _beta_t0 + died, md.w))
		else:
			var z := 0.0
			if pu["bk"] == "destroyer":
				z = floorf(minf(hv, 60.0)) * 8.0 + 0.5 if hv > 0.8 else -1.0
			elif pu["bk"] == "grappler":
				z = 4.0 if hv < 1.5 else (16.0 if hv > 22.0 else 0.0)
			mm.set_instance_custom_data(i, Color(0.0, 0.0, z, md.w))


## A cull's kills blown apart (the Developer 2026-11-07: "shots of beta being blown apart"): a burst of chunks and blood at
## each one it takes (up to "bursts", default 14), the swarm's own corpse colour, and a small blast at a few.
func _cull_gore(e: Dictionary, et: float) -> void:
	var pu: Dictionary = puppets.get(String(e.get("herd", "")), {})
	if pu.is_empty() or not pu.has("herd"):
		return
	var c := cs.point(e.get("at", ""), et)
	var r := float(e.get("r", 20.0))
	var die_t: PackedFloat32Array = pu["die_t"]
	var h := float(Swarm.KINDS[pu["bk"]]["h"])
	var col: Color = swarm.CORPSE_COLOURS.get(pu["bk"], Color(0.7, 0.3, 0.3))
	var left := int(e.get("bursts", 14))
	_gore_used = true
	for i in (pu["mm"] as MultiMesh).instance_count:
		if left <= 0:
			break
		if die_t[i] >= 0.0 and die_t[i] < et:
			continue
		var hp := _herd_pos(pu, i, et)
		if Vector2(hp.x - c.x, hp.z - c.z).length() > r:
			continue
		var at := Vector3(hp.x, _floor_under(hp) + h * 0.5, hp.z)
		gore.burst(at, h * 0.6, col, 16)
		gore.blood(at, h * 1.6)
		if left % 4 == 0:
			fx.explosion(at, maxf(h * 0.8, 4.0), 0.0)
		left -= 1


# --- The Fort-class (the game's own: FortClass's mesh, shader and VAT pack, posed from the clock) ----------------

## "kind": "fort": keys move and turn it ("face" as any actor; it walks while it moves, else idles). Events:
## "sever" {"actor", "t", "leg": 0-7} the leg comes off at the knee (gore at the knee); "kill" {"actor", "t"} its death
## (the baked death cycle, "die_len" s). It does nothing of its own: no stinger, no targets, no sound.
class FortStub:
	var world_root: Node3D
	var shots_dir := ""
	var sfx
	var player


func _fort_add(pu: Dictionary, a: Dictionary) -> void:
	var st := FortStub.new()
	st.world_root = Game.world_root
	st.sfx = Game.sfx
	st.player = Game.player
	var f := FortClass.new(st, Vector3.ZERO, 0.0)
	add_child(f)
	f.set_process(false)
	f.set_physics_process(false)
	pu["fort"] = f
	pu["stub"] = st


func _fort(pu: Dictionary, t: float, live: bool) -> void:
	var f: FortClass = pu["fort"]
	if f.vat.is_empty():
		return
	var a: Dictionary = pu["a"]
	var p := cs.pose_at(a, t)
	var pos: Vector3 = p["pos"]
	f.pos = pos
	f.yaw = float(p["yaw"])
	var died := -1.0
	var sev := 0
	for e: Dictionary in cs.events:
		if String(e.get("actor", "")) != pu["id"] or float(e["t"]) > t:
			continue
		match String(e.get("do", "")):
			"kill":
				died = float(e["t"])
			"sever":
				sev |= 1 << int(e.get("leg", 0))
	if sev != f.severed:
		f.severed = sev
		f._mat.set_shader_parameter("severed", sev)
	var tilt := Basis.from_euler(Vector3(float(p["pitch"]), float(p["yaw"]), float(p["roll"])))
	f.global_transform = Transform3D(tilt, Vector3(pos.x, _floor_under(pos) - float(a.get("sink", 0.0)), pos.z))
	var hv := Vector2((p["vel"] as Vector3).x, (p["vel"] as Vector3).z).length()
	var idle_u := fmod(t / float(f._len.get("idle", 6.0)), 1.0)
	if died >= 0.0:
		var u := clampf((t - died) / float(a.get("die_len", 3.5)), 0.0, 1.0)
		f._set_pose(f._cyc["death"], u, f._cyc["idle"], idle_u, 0.0)
		f.tent.visible = false
		return
	# (its gait from the ground it has covered, one cycle a stride; the Developer 2026-11-07: "fort class waggle super fast
	# and weird" - it was keyed at six times its walking pace with the cycle racing to match. Key it at about WALK_V)
	var stride := FortClass.WALK_V * float(f._len.get("walk", 2.6))
	var walk_k := clampf(hv / FortClass.WALK_V, 0.0, 1.0)
	var walk_u := fmod(_travelled(pu, t) / stride, 1.0)
	f._set_pose(f._cyc["idle"], idle_u, f._cyc["walk"], walk_u, walk_k)
	_fort_stab(pu, f, t)


## Ground an actor has covered by t (its keys sampled every 0.25 s once, then looked up).
func _travelled(pu: Dictionary, t: float) -> float:
	if not pu.has("arc"):
		var arc := PackedFloat32Array()
		var prev := cs.pose_at(pu["a"], 0.0)["pos"] as Vector3
		var acc := 0.0
		var n := int(cs.length / 0.25) + 2
		for i in n:
			var q := cs.pose_at(pu["a"], i * 0.25)["pos"] as Vector3
			acc += Vector2(q.x - prev.x, q.z - prev.z).length()
			arc.append(acc)
			prev = q
		pu["arc"] = arc
	var arr: PackedFloat32Array = pu["arc"]
	var x := clampf(t / 0.25, 0.0, float(arr.size() - 1))
	var i0 := int(x)
	return lerpf(arr[i0], arr[mini(i0 + 1, arr.size() - 1)], x - float(i0))


## "stab" {"actor" (a fort), "t", "at" (a point), "dur" (s held out)}: the stinger shoots out on its cord to the point
## (0.35 s), holds, pulls back in (0.6 s): the game's own cord mesh and shader (FortClass.pose_cord_on).
func _fort_stab(pu: Dictionary, f: FortClass, t: float) -> void:
	var cur := {}
	for e: Dictionary in cs.events:
		if String(e.get("do", "")) == "stab" and String(e.get("actor", "")) == pu["id"] and float(e["t"]) <= t:
			cur = e
	var ext := 0.0
	if not cur.is_empty():
		var age := t - float(cur["t"])
		var hold := float(cur.get("dur", 0.6))
		ext = smoothstep(0.0, 0.35, age) * (1.0 - smoothstep(0.35 + hold, 0.95 + hold, age))
	f.tent.visible = ext > 0.01
	f._mat.set_shader_parameter("hide_spike", 1.0 if f.tent.visible else 0.0)
	if not f.tent.visible:
		return
	f._mat.set_shader_parameter("spike_base", f._seat())
	var r := f.cord_root()
	var d0 := f.cord_dir()
	var goal := cs.point(cur.get("at", ""), float(cur["t"]) + 0.35)
	var tip := (r + d0 * 6.0).lerp(goal, ext)
	FortClass.pose_cord_on(f._tmat, r, d0, tip, (goal - r).normalized(), f.yaw)


# --- The Heavy Laser-class (the game's own: HeavyLaser's mesh, shader and VAT pack) ---------------------------------

## "kind": "heavy_laser": keys place and turn it. Events: "charge" {"actor", "t", "dur"} (its body heaving, the eye
## flaring), "hl_fire" {"actor", "t", "dur"} (fire, then vent: pair it with a "beam" from {"actor": id, "offset"} at its
## eye), "kill" its death. Idle between.
func _hl(pu: Dictionary, t: float) -> void:
	var h: HeavyLaser = pu["hl"]
	if h.vat.is_empty():
		return
	var p := cs.pose_at(pu["a"], t)
	var pos: Vector3 = p["pos"]
	h.pos = pos
	h.yaw = float(p["yaw"])
	h.global_transform = Transform3D(Basis(Vector3.UP, h.yaw), Vector3(pos.x, _floor_under(pos), pos.z))
	var state := "idle"
	var st := t
	var dur := 1.0
	for e: Dictionary in cs.events:
		if String(e.get("actor", "")) != pu["id"] or float(e["t"]) > t:
			continue
		var w := String(e.get("do", ""))
		if w in ["charge", "hl_fire", "kill"]:
			state = w
			st = t - float(e["t"])
			dur = float(e.get("dur", {"charge": 3.0, "hl_fire": 2.0, "kill": 3.0}[w]))
	if state == "charge":
		h._set_pose("charge", clampf(st / dur, 0.0, 1.0))
		h._mat.set_shader_parameter("charge", smoothstep(0.0, dur, st))
	elif state == "hl_fire" and st < dur + HeavyLaser.VENT_T:
		if st < dur:
			h._set_pose("fire", st / dur)
			h._mat.set_shader_parameter("charge", 1.0 - 0.6 * smoothstep(0.3, dur, st))
		else:
			h._set_pose("vent", (st - dur) / HeavyLaser.VENT_T)
			h._mat.set_shader_parameter("charge", 0.4 * (1.0 - (st - dur) / HeavyLaser.VENT_T))
	elif state == "kill":
		h._set_pose("death", clampf(st / float(h._len.get("death", 3.0)), 0.0, 1.0))
		h._mat.set_shader_parameter("charge", 0.0)
	else:
		h._set_pose("idle", fmod(t / float(h._len.get("idle", 4.0)), 1.0))
		h._mat.set_shader_parameter("charge", 0.0)


## The A-10's rotaries in a cutscene: laid forward (a little down), spinning while a "fire" with "rotaries" is on it.
func _a10_guns(pu: Dictionary, t: float, dt: float) -> void:
	var m: MechModel = pu["model"]
	var firing := false
	for e: Dictionary in cs.events:
		if String(e.get("do", "")) == "fire" and String(e.get("actor", "")) == pu["id"] and t >= float(e["t"]) - 1.2 and t <= float(e["t"]) + float(e.get("dur", 1.0)):
			firing = true
	A10Guns.ai_pose(m, 0.0, deg_to_rad(-8.0), 1.0 if firing else 0.0, firing and dt > 0.0, maxf(dt, 1.0 / 30.0))


## An A-6 Wadatsumi ("kind": "a6"): placed by its keys, its own baked animation from the clock ("anim" key channel:
## "walk" / "idle" / "lie_back", default walk while it moves), at "anim_speed".
func _a6(pu: Dictionary, t: float) -> void:
	var n: Node3D = pu["node"]
	var p := cs.pose_at(pu["a"], t)
	var pos: Vector3 = p["pos"]
	n.global_transform = Transform3D(Basis.from_euler(Vector3(float(p["pitch"]), float(p["yaw"]), float(p["roll"]))), pos)
	var ap: AnimationPlayer = pu.get("ap")
	if ap == null:
		return
	var hv := Vector2((p["vel"] as Vector3).x, (p["vel"] as Vector3).z).length()
	var want := String(Cutscene._last(pu["a"].get("keys", []), t, "anim", "walk" if hv > 0.5 else "idle"))
	if not ap.has_animation(want):
		return
	if ap.assigned_animation != want:
		ap.play(want)
		ap.pause()
	var ln := ap.get_animation(want).length
	ap.seek(fmod(t * float(pu["a"].get("anim_speed", 1.0)), maxf(ln, 0.01)), true)


## The leg's knee on the Fort-class now (world): where a "sever" bleeds.
func _fort_knee(pu: Dictionary, leg: int) -> Vector3:
	var f: FortClass = pu["fort"]
	return f.global_transform * f._posed(f._knee_tr[leg])


static func _beta_kind(kind: String) -> String:
	return {"soldier": "warrior", "tank_class": "tank"}.get(kind, kind)


# --- The clock ----------------------------------------------------------------------------------------------

## Everything as it is at t (no sounds, no gore: those only play on).
func seek(t: float) -> void:
	if _gore_used and t < clock - 0.001:
		_new_gore()  # (blood can't be scrubbed back: going back, the ground is clean again)
	clock = clampf(t, 0.0, cs.length)
	stop_voices()
	_hits.clear()
	_clear_fx()
	# The TSFs' pose springs settle over the run-up to t (their own momentum, sway and lean).
	var t0 := maxf(clock - PREROLL, 0.0)
	var n := int(ceilf((clock - t0) / STEP))
	for i in n + 1:
		var tt := minf(t0 + i * STEP, clock)
		for pid in puppets:
			var pu: Dictionary = puppets[pid]
			if pu["kind"] == "tsf":
				_tsf(pu, tt, STEP if i > 0 else 0.0, false)
	fx.now = clock  # (before laying anything: the effects take their start from it)
	_relay_fx()
	_frame(0.0, false)


## Play on by dt (the scene's own seconds).
func advance(dt: float, live := true) -> void:
	if dt <= 0.0:
		_frame(0.0, false)
		return
	var t0 := clock
	var t1 := minf(clock + dt, cs.length)
	# Fixed sub-steps: a slow frame doesn't skip a burst's rounds or the springs' settling.
	var n := maxi(1, int(ceilf((t1 - t0) / STEP)))
	for i in n:
		var a := t0 + (t1 - t0) * float(i) / n
		var b := t0 + (t1 - t0) * float(i + 1) / n
		clock = b
		fx.now = b
		for pid in puppets:
			var pu: Dictionary = puppets[pid]
			if pu["kind"] == "tsf":
				_tsf(pu, b, b - a, live)
		_events(a, b, live)
	_frame(t1 - t0, live)


## The parts of a frame that don't step: the BETA's pose, the camera, the effects' clocks.
func _frame(dt: float, live: bool) -> void:
	RenderingServer.global_shader_parameter_set("beta_t", _beta_t0 + clock)
	_flares_tick(clock)
	if _show != null:
		_show.tick(clock)
	_beams_tick(clock)
	if _cam_lamp != null:
		_cam_lamp.visible = clock >= float(cs.data["cam_lamp_from"])
	for l: Array in _lights:
		if float(l[1]) > 0.0:  # (a TV's glow: the picture changing)
			var fz := 0.5 + 0.3 * sin(clock * 7.3) + 0.2 * sin(clock * 19.1 + 1.3)
			(l[0] as OmniLight3D).light_energy = float(l[2]) * (1.0 - float(l[1]) + float(l[1]) * fz)
	fx.now = clock
	for m: ShaderMaterial in fx._mats:
		m.set_shader_parameter("t_now", clock)
	for pid in puppets:
		var pu: Dictionary = puppets[pid]
		# ("show": 0 / 1 from a key on, any actor: one machine's sea run and its beach fight as two actors, swapped at a cut)
		var shown := float(Cutscene._last(pu["a"].get("keys", []), clock, "show", 1.0)) > 0.5
		for nk in ["model", "mi", "fort", "node", "hl"]:
			if pu.has(nk) and pu[nk] is Node3D:
				(pu[nk] as Node3D).visible = shown
		if not shown:
			continue
		if pu.has("herd"):
			_herd(pu, clock)
		elif pu.has("bk"):
			_beta(pu, clock, live)
		elif pu["kind"] == "fort":
			_fort(pu, clock, live)
		elif pu["kind"] == "heavy_laser":
			_hl(pu, clock)
		elif pu["kind"] == "tsf" and MechModel.is_a10(String(pu["a"].get("style", ""))):
			_a10_guns(pu, clock, dt)
		elif pu["kind"] == "a6":
			_a6(pu, clock)
		elif pu["kind"] == "pilot":
			_pilot(pu, clock)
		elif pu["kind"] == "model":
			_model(pu, clock)
		elif pu["kind"] == "tsf":
			var jet: AudioStreamPlayer3D = pu["jet"]
			var want: bool = sound and live and float(pu.get("jet_k", 0.0)) > 0.05
			if want and not jet.playing:
				jet.play()
			elif not want and jet.playing:
				jet.stop()
			jet.volume_db = linear_to_db(maxf(float(pu.get("jet_k", 0.0)), 0.001)) - 4.0
	_music_tick(live)
	if not free_cam:
		var c := cs.camera_at(clock)
		var pos: Vector3 = c["pos"]
		var sh := float(c["shake"])
		if sh > 0.0:
			pos += Vector3(sin(clock * 5.3) + 0.5 * sin(clock * 8.1), sin(clock * 6.7 + 1.0), sin(clock * 4.9 + 2.0)) * sh * 0.4  # (a handheld sway, not a jitter)
		var look: Vector3 = c["look"]
		if pos.distance_to(look) > 0.01:
			cam.global_transform = Transform3D(Basis.looking_at(look - pos, Vector3.UP), pos)
			cam.rotate_object_local(Vector3.BACK, float(c["roll"]))
		cam.fov = float(c["fov"])
	var cp := cam.global_position
	if tv != null:
		tv.follow(cp)
	ear.pos = cp
	ear.sim_pos = cp
	ear.yaw = cam.global_rotation.y
	# Gore from rounds landing (playing on only).
	if live:
		var keep: Array = []
		for h: Array in _hits:
			if clock >= float(h[0]):
				_gore_used = true
				gore.blood(h[1], float(h[2]))
				gore.spurt(h[1], Vector3(randf_range(-1, 1), 1.0, randf_range(-1, 1)).normalized(), 0.7)
			else:
				keep.append(h)
		_hits = keep


var _gore_used := false


## A fresh Gore (it has no clear of its own): the blood and chunks laid so far gone.
func _new_gore() -> void:
	var root := gore.get_parent()
	root.remove_child(gore)
	gore.queue_free()
	gore = Gore.new()
	root.add_child(gore)
	Game.gore = gore
	_gore_used = false


# --- A TSF --------------------------------------------------------------------------------------------------

func _tsf(pu: Dictionary, t: float, dt: float, live: bool) -> void:
	var m: MechModel = pu["model"]
	if pu["a"].has("lamps_off"):  # (its lamps go out when it's gone)
		for l in pu.get("lamps", []):
			(l as Light3D).visible = t < float(pu["a"]["lamps_off"])
	var p := cs.pose_at(pu["a"], t)
	var pos: Vector3 = p["pos"]
	var yaw: float = p["yaw"]
	m.global_transform = Transform3D(Basis.from_euler(Vector3(p["pitch"], yaw, p["roll"])), pos)
	var mode: String = p["mode"]
	var vel: Vector3 = p["vel"]
	var hv := Vector2(vel.x, vel.z).length()
	var agl := pos.y - _floor_under(pos)
	var noe := mode == "noe" or mode == "haf"
	var dt_k := minf(dt * 4.0, 1.0)
	if dt > 0.0:
		m.stance = move_toward(m.stance, 1.0 if noe else 0.0, dt * 2.5)
		m.haf = move_toward(m.haf, 1.0 if mode == "haf" else 0.0, dt * 1.5)
	var on_ground := mode == "ground" or (mode == "auto" and agl < 1.0)
	m.grounded = on_ground and agl < 1.5
	if m.grounded and dt > 0.0:
		m.stride += hv * dt / 7.0 * float(pu["a"].get("stride_k", 1.0))  # ("stride_k": a slow walk on the old gait barely moves its legs)
	m.run_mode = on_ground and hv > 14.0
	var thr := float(p["throttle"])
	if thr < 0.0:
		thr = 0.0 if m.grounded else clampf(0.3 + hv / 200.0, 0.0, 1.0)
	# The nozzles swivel against how it's accelerating (as a wingman's: Wingman._fly).
	if dt > 0.0:
		var acc := (vel - (pu["prev_vel"] as Vector3)) / dt + Vector3(0, 11.0, 0)
		pu["prev_vel"] = vel
		var local := Basis(Vector3.UP, yaw).inverse() * acc
		var want := local / 30.0 if not m.grounded else Vector3.ZERO
		pu["thrust"] = (pu["thrust"] as Vector3).lerp(want, dt_k)
		# A boost (the file's "boost" events): the plumes flare and the nozzles kick.
		for e: Dictionary in cs.events_at(t, "boost"):
			if String(e.get("actor", "")) == pu["id"]:
				thr = 1.0
		m.throttle = lerpf(m.throttle, thr, dt_k)
	m.thrust_dir = pu["thrust"]
	pu["jet_k"] = 0.0 if m.grounded else 0.3 + 0.7 * m.throttle
	# The aim: an "aim" or "fire" event's target, else the keys' aim_pitch / aim_yaw.
	var target = null
	for e: Dictionary in cs.events:
		var w := String(e.get("do", ""))
		if (w == "aim" or w == "fire") and String(e.get("actor", "")) == pu["id"] and not bool(e.get("rotaries", false)):
			var et := float(e["t"])  # (the A-10's rotaries fire off its shoulders: its arms stay down)
			var lead := float(e.get("raise", 0.5)) if w == "fire" else 0.0
			if t >= et - lead and t <= et + float(e.get("dur", 1.0)) + 0.4:
				target = e.get("target")
	var aim := Vector2(p["aim_p"], p["aim_y"])
	var arms := float(p["arms_up"])
	if target != null:
		var tp := cs.point(target, t)
		var chest := pos + m.global_basis.y * 12.0
		var loc := m.global_basis.inverse() * (tp - chest)
		aim = Vector2(atan2(loc.y, Vector2(loc.x, loc.z).length()), atan2(-loc.x, -loc.z))
		aim.y = clampf(aim.y, -1.3, 1.3)
		arms = 1.0
	m.aim = m.aim.lerp(aim, dt_k * 2.0) if dt > 0.0 else aim
	m.arms_up = arms
	m.pintles_out = Cutscene._num_at(pu["a"].get("keys", []), t, "pintles", 0.0) > 0.5
	if m.sword_two_hand or m.sword_held or m.sword2_held or pu.get("sheathed", false):
		_sword(pu, m, t, dt, live)
	_salute(pu, m, t)
	if dt > 0.0:
		m._process(dt)
	_dance(pu, m, t)


## "dance" on a TSF: [{"t", "clip" (assets/anim/dance/<clip>.json; "" back to its own pose), "from" (s into the clip),
## "speed", "blend" (s it takes to mix in from the segment before)}], each playing (looped) until the next; DanceClip poses
## the whole machine over its own pose (the Developer 2026-12-08: the hive dance).
func _dance(pu: Dictionary, m: MechModel, t: float) -> void:
	var segs: Array = pu["a"].get("dance", [])
	if segs.is_empty():
		return
	var cur := _dance_seg(segs, t)
	if cur < 0:
		return
	var sg: Dictionary = segs[cur]
	var now := _dance_at(sg, t)
	var bl := float(sg.get("blend", 0.5))
	var k := smoothstep(0.0, 1.0, (t - float(sg["t"])) / bl) if bl > 0.0 else 1.0
	var before := _dance_at(segs[cur - 1], t) if cur > 0 and k < 1.0 else {}
	if now.is_empty() and before.is_empty():
		return
	if before.is_empty():
		DanceClip.apply(m, now, k)
	elif now.is_empty():
		DanceClip.apply(m, before, 1.0 - k)
	else:
		DanceClip.apply(m, DanceClip.mix(before, now, k), 1.0)


static func _dance_seg(segs: Array, t: float) -> int:
	var cur := -1
	for i in segs.size():
		if t >= float((segs[i] as Dictionary)["t"]):
			cur = i
	return cur


## "kind": "pilot": a pilot on foot at her own size (Set4Figure), "look" as the roster's ({"body", "set4_hair", "hair",
## "hair_tint", "skin", "eyes"}), in the hardsuit; keys place and turn her ("at" [x, h, z]), "scale", and "dance" as a TSF's
## (the Developer 2026-12-15: "some female pilots in the new hardsuit doing the various mixamo dance anims"). Without a
## dance she stands in her idle.
func _pilot_add(pu: Dictionary, a: Dictionary) -> void:
	var f := Set4Figure.new()
	f.setup(a.get("look", {}))
	var holder := Node3D.new()
	holder.add_child(f)
	add_child(holder)
	pu["node"] = holder
	pu["fig"] = f
	if (a.get("dance", []) as Array).is_empty():
		return
	f.set_process(false)  # (posed on our clock, not by its clips)
	for ap: AnimationPlayer in [f.s4.ap, f.s4.ap_up, f.s4.ap_grip]:
		ap.stop()
		ap.active = false
	pu["sk"] = f.s4._sk
	pu["rig"] = DanceClip.figure_rig(f.s4._sk, f.s4._chain(f.s4._sk).basis)


func _pilot(pu: Dictionary, t: float) -> void:
	var p := cs.pose_at(pu["a"], t)
	(pu["node"] as Node3D).global_transform = Transform3D(
		Basis.from_euler(Vector3(0.0, float(p["yaw"]), 0.0)).scaled(Vector3.ONE * float(pu["a"].get("scale", 1.0))), p["pos"])
	var segs: Array = pu["a"].get("dance", [])
	var cur := _dance_seg(segs, t)
	if cur < 0 or not pu.has("sk"):
		return
	var sg: Dictionary = segs[cur]
	var now := _dance_at(sg, t)
	var bl := float(sg.get("blend", 0.5))
	var k := smoothstep(0.0, 1.0, (t - float(sg["t"])) / bl) if bl > 0.0 and cur > 0 else 1.0
	if k < 1.0:
		var before := _dance_at(segs[cur - 1], t)
		if not before.is_empty() and not now.is_empty():
			now = DanceClip.mix(before, now, k)
	DanceClip.apply_figure(pu["sk"], pu["rig"], now)


func _dance_at(sg: Dictionary, t: float) -> Dictionary:
	var c := String(sg.get("clip", ""))
	if c == "":
		return {}
	var smp := DanceClip.sample(c, float(sg.get("from", 0.0)) + (t - float(sg["t"])) * float(sg.get("speed", 1.0)))
	if sg.has("travel") and not smp.is_empty():
		smp["h"] = (smp["h"] as Vector3) * Vector3(float(sg["travel"]), 1.0, float(sg["travel"]))  # (less of the dancer's wander: a tight group)
	return smp


## "salute" on a TSF ("dur" s): the right hand up to the brow (MechModel's punch reach, held: arm_ik to SALUTE_PALM,
## torso frame), the two-finger salute hand in place of the bare right hand (assets/tsf/k89/k89_salute_hand.glb)
## while it's up; "raise" s to get there, "drop" s back.
const SALUTE_PALM := Vector3(1.7, 5.7, -2.2)  # (28 cm clear of the Kagerou's helmet: tools/_dbg salute check)
const SALUTE_HAND := "res://assets/tsf/k89/k89_salute_hand.glb"


func _salute(pu: Dictionary, m: MechModel, t: float) -> void:
	var w := 0.0
	for e: Dictionary in cs.events:
		if String(e.get("do", "")) == "salute" and String(e.get("actor", "")) == pu["id"]:
			var age := t - float(e["t"])
			var dur := float(e.get("dur", 2.0))
			if age >= 0.0 and age <= dur:
				var up := float(e.get("raise", 0.45))
				var dn := float(e.get("drop", 0.4))
				w = maxf(w, smoothstep(0.0, 1.0, minf(age / up, (dur - age) / dn)))
	if w <= 0.0 and not pu.has("salute_on"):
		return
	m.punch_w[1] = w
	m.punch_palm[1] = SALUTE_PALM
	var on := w > 0.5
	if on != bool(pu.get("salute_on", false)):
		pu["salute_on"] = on
		var hand: Node3D = m.hands[1] if m.hands.size() > 1 else null
		if hand != null:
			var sh: Node3D = hand.get_node_or_null("salute_hand")
			if sh == null and ResourceLoader.exists(SALUTE_HAND):
				var mi := MeshInstance3D.new()
				mi.name = "salute_hand"
				mi.mesh = salute_mesh(m)
				mi.material_override = m.armour_material(null, true)
				hand.add_child(mi)
				sh = mi
			for c in hand.get_children():
				if c is GeometryInstance3D:
					(c as GeometryInstance3D).visible = not on or sh == null
			if sh != null:
				sh.visible = on


## The salute hand (tools/blender/k89_salute_hand.py: the bare right hand's own pieces re-posed, surfaces "fr",
## "dk", "groove") as a vertex-coloured mesh in this machine's colours, as MechV3.fist_mesh makes the sword fists.
static func salute_mesh(m: MechModel) -> ArrayMesh:
	var P: Dictionary = m.style_state.get("v3_P", {})
	var fr: Color = P.get("fr", Color(0.2, 0.22, 0.27))
	var cols := {"fr": fr, "dk": P.get("dk", Color(0.17, 0.2, 0.28)), "groove": MechV2.line(fr)}
	var root: Node = (load(SALUTE_HAND) as PackedScene).instantiate()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (mi as MeshInstance3D).mesh
		for si in mesh.get_surface_count():
			var mat := mesh.surface_get_material(si)
			var col: Color = cols.get(mat.resource_name if mat != null else "dk", cols["dk"])
			var arr := mesh.surface_get_arrays(si)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			var uv = arr[Mesh.ARRAY_TEX_UV]
			var idx = arr[Mesh.ARRAY_INDEX]
			var order: PackedInt32Array = idx if idx != null else PackedInt32Array(range(v.size()))
			for j in order:
				st.set_color(col)
				if uv != null and (uv as PackedVector2Array).size() == v.size():
					st.set_uv((uv as PackedVector2Array)[j])
				st.set_normal(n[j])
				st.add_vertex(v[j])
	root.free()
	st.index()
	return st.commit()


const SWORD_ACTS := ["slash", "parry", "guard", "arc", "ready", "sheathe", "draw", "sweep"]


## A TSF's Type-79 at t: the latest "slash" / "parry" / "guard" / "arc" / "draw" event on it (SwordMoves' own poses,
## the move's progress from the clock: it scrubs), back to the guard after it ("var": the slash 0 down
## across, 1 rising, 2 flat; "r": a one-handed cut's direction, SwordMoves.drag_keys' degrees, 0 straight down, 90 left
## to right, 180 rising; "len" s, default the move's own; "hit": a model it cuts, gore at the blow).
## Two swords ("sword": "dual"): "hand": "l" drives the left one (MechModel.sword2_*), else the right; a hand whose
## first move is a "draw" has its sword on the pylon until then (the Developer 2026-11-07: Ace's charge "you havent
## used a single sword animation").
func _sword(pu: Dictionary, m: MechModel, t: float, dt: float, live: bool) -> void:
	_sword_hand(pu, m, t, dt, live, 1)
	if m.sword2_held:
		_sword_hand(pu, m, t, dt, live, 0)


func _sword_hand(pu: Dictionary, m: MechModel, t: float, dt: float, live: bool, hand: int) -> void:
	var cur := {}
	var first := {}
	var seq := 0
	for i in cs.events.size():
		var e: Dictionary = cs.events[i]
		if String(e.get("actor", "")) != pu["id"] or not String(e.get("do", "")) in SWORD_ACTS:
			continue
		if (0 if String(e.get("hand", "r")) == "l" else 1) != hand:
			continue
		if first.is_empty():
			first = e
		if float(e["t"]) <= t:
			cur = e
			seq = i + 1
	var act := ""
	var vr := 0
	var u := 1.0
	var cut_r := 0.0
	var sq := 0
	if cur.is_empty():
		if String(first.get("do", "")) == "draw":  # (still on its pylon: the draw's first frame)
			act = "draw"
			u = 0.0
			sq = -1
	else:
		var w := String(cur["do"])
		var ln := float(cur.get("len", SwordMoves.length_of(w)))
		var age := t - float(cur["t"])
		if hand == 1 and m.sword_two_hand or pu.get("sheathed", false):
			# Sheathed (the move played out): the sword off the hands onto its pylon, the hands bare (a salute's); before
			# it (a scrub back), in both hands again.
			var away := w == "sheathe" and age >= ln
			if away != bool(pu.get("sheathed", false)):
				pu["sheathed"] = away
				if away:
					MechV3.hold_sword(m, false)
					var old := m.sword_node()
					if old != null:
						old.get_parent().remove_child(old)
						old.queue_free()
					m.set_unarmed(true)
				else:
					m.set_unarmed(false)
					MechV3.hold_sword(m, true, true)
			if away:
				return
		cut_r = float(cur.get("r", 0.0))
		if age < ln or w == "guard":
			act = w
			vr = int(cur.get("var", 0))
			sq = seq
			u = clampf(age / ln, 0.0, 1.0)
		else:
			sq = seq + 1000
			u = clampf((age - ln) / SwordMoves.RETURN_LEN, 0.0, 1.0)
		if live and sound and dt > 0.0 and w == "slash":
			var sw_t := float(cur["t"]) + ln * 0.35
			if t - dt < sw_t and t >= sw_t:
				Game.sfx.play("sword_swing", 0.0, 0.08, cam.global_position.distance_to(m.global_position), 1.0, 120.0)
				if cur.has("hit"):
					Game.sfx.play("sword_cut", 2.0, 0.08, cam.global_position.distance_to(m.global_position), 1.0, 120.0)
		if live and dt > 0.0 and (w == "slash" or w == "arc") and cur.has("hit"):
			var hit_t := float(cur["t"]) + ln * (0.42 if w == "slash" else 0.5)
			if t - dt < hit_t and t >= hit_t:
				var hp := cs.point(String(cur["hit"]), t)
				gore.gush(hp, Vector3(randf_range(-1, 1), 0.6, randf_range(-1, 1)).normalized(), 3.0, false)
				gore.splat(hp, 2.5, false)
				_gore_used = true
	if hand == 1:
		m.sword_act = act
		m.sword_var = vr
		m.sword_u = u
		m.sword_cut_r = cut_r
		if sq != 0:
			m.sword_seq = sq
	else:
		m.sword2_act = act
		m.sword2_var = vr
		m.sword2_u = u
		m.sword2_cut_r = cut_r
		if sq != 0:
			m.sword2_seq = sq


# --- The set: a few buildings placed by hand ("set": [{"kind": "house2", "at": [x, h, z], "yaw", "size", "wall", "roof"}]) ---

const SET_KINDS := {"house1": Props.KIND_HOUSE1, "house2": Props.KIND_HOUSE2, "shed": Props.KIND_SHED, "kura": Props.KIND_KURA,
	"shop": Props.KIND_SHOP, "hall": Props.KIND_HALL, "flats": Props.KIND_FLATS, "barn": Props.KIND_BARN}
const SET_SIZES := {"house1": [10.0, 5.8, 8.0], "house2": [10.0, 8.6, 8.0], "shed": [6.0, 4.0, 5.0], "kura": [6.0, 7.0, 5.0],
	"shop": [9.0, 8.0, 10.0], "hall": [24.0, 9.0, 14.0], "flats": [24.0, 15.0, 12.0], "barn": [12.0, 8.0, 20.0]}


## The game's own buildings (Props: its meshes, its building shader), only the ones the file places: a street
## set, not the zone-wide build (so the lounge TV can afford it).
func _build_set(root: Node3D) -> void:
	props = Props.new()
	props.staged = true
	root.add_child(props)
	props._mat = PropDetail.vc("rough", 2.0, false)
	props._bmat = Props.building_material()
	for b: Dictionary in cs.data["set"]:
		var k := String(b.get("kind", "house2"))
		if not SET_KINDS.has(k):
			continue
		var at := Cutscene._v3(b.get("at", [0, 0, 0]))
		var sz = b.get("size", SET_SIZES[k])
		props.add_building(int(SET_KINDS[k]), cs.world(at), deg_to_rad(float(b.get("yaw", 0.0))), Vector3(float(sz[0]), float(sz[1]), float(sz[2])),
			Color.html(String(b.get("wall", "#d8d0c0"))), int(b.get("roof", 2)), "set")
	props.commit_buildings()


## A stage platform ("slabs": [{"at": [x, h, z] (its top's middle: h over the ground there), "size": [w, d], "yaw", "col",
## "rim", "text"}]): a concrete block reaching 8 m into the ground, a darker band round its top edge (the hive dance's raised back row).
func _slab(root: Node3D, sl: Dictionary) -> void:
	var top := cs.world(Cutscene._v3(sl.get("at", [0, 0, 0])))
	var sz: Array = sl.get("size", [40, 20])
	var w := float(sz[0])
	var d := float(sz[1])
	var deep := float(sl.get("at", [0, 0, 0])[1]) + 8.0
	var n := Node3D.new()
	n.position = top
	n.rotation.y = deg_to_rad(float(sl.get("yaw", 0.0)))
	root.add_child(n)
	var rh := float(sl.get("rim_h", 0.6))  # (the band's height: thinner on a stage people stand on)
	var parts := [[Vector3(w, deep - rh, d), Vector3(0, -rh - (deep - rh) * 0.5, 0), String(sl.get("col", "#8a8680"))],
		[Vector3(w + rh * 0.5, rh, d + rh * 0.5), Vector3(0, -rh * 0.5, 0), String(sl.get("rim", "#3a3c40"))]]
	for pt: Array in parts:
		var bm := BoxMesh.new()
		bm.size = pt[0]
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color.html(pt[2])
		mat.roughness = 0.9
		var mi := MeshInstance3D.new()
		mi.mesh = bm
		mi.material_override = mat
		mi.position = pt[1]
		n.add_child(mi)
	# Words on its front face ("text", a newline between lines; "text_col", "text_h": a line's height in m), facing +z (the camera).
	if sl.has("text"):
		var lb := Label3D.new()
		lb.text = String(sl["text"])
		lb.font = Game.font
		lb.font_size = 256
		lb.pixel_size = float(sl.get("text_h", 2.4)) / 256.0
		lb.modulate = Color.html(String(sl.get("text_col", "#ffd23c")))
		lb.outline_modulate = Color(0.05, 0.05, 0.06)
		lb.outline_size = 24
		lb.line_spacing = -40.0
		lb.shaded = false
		lb.double_sided = false
		lb.position = Vector3(0, -float(sl.get("at", [0, 0, 0])[1]) * 0.5 - rh * 0.5, d * 0.5 + minf(0.2, rh * 0.35))
		n.add_child(lb)


static func _all_nodes(n: Node) -> Array:
	var out := [n]
	for c in n.get_children():
		out.append_array(_all_nodes(c))
	return out


## A model's materials made toon-shaded (the cartoon look: hard light steps, a rim), keeping their colours.
func _toon(n: Node) -> void:
	for m in _all_nodes(n):
		if m is MeshInstance3D:
			var mi := m as MeshInstance3D
			for i in mi.mesh.get_surface_count():
				var src := mi.get_active_material(i)
				if src is BaseMaterial3D:
					var d := (src as BaseMaterial3D).duplicate() as BaseMaterial3D
					d.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
					d.specular_mode = BaseMaterial3D.SPECULAR_TOON
					d.roughness = maxf(d.roughness, 0.6)
					d.rim_enabled = true
					d.rim = 0.35
					d.rim_tint = 0.6
					mi.set_surface_override_material(i, d)


# --- A model (a .glb: "scene"), its named parts posed by the file ---------------------------------------------
## The keys' extra channels: "squash" (1 as modelled; < 1 flattened, spreading), "jaw" (rad open), "arms" (0 down,
## 1 raised overhead), "flail" (0..1 the limbs thrashing). Events on it: "roar" (the jaw wide, "dur"), "attack"
## (arms up, "dur"), "flail" ("dur"), "kill" (flattened, limp, the eyes out). The parts (the Sigmoid's names:
## tools/blender/sigmoid.py) in the actor's "rig": {"jaw", "arm_l", "arm_r", "claw_l", "claw_r": [node, axis, sign],
## "legs": [names], "eyes": name}, defaults below.

func _model(pu: Dictionary, t: float) -> void:
	var a: Dictionary = pu["a"]
	var p := cs.pose_at(a, t)
	var keys: Array = a.get("keys", [])
	var squash := Cutscene._num_at(keys, t, "squash", 1.0)
	var jaw := Cutscene._num_at(keys, t, "jaw", 0.0)
	var arms := Cutscene._num_at(keys, t, "arms", 0.0)
	var flail := Cutscene._num_at(keys, t, "flail", 0.0)
	var dead := -1.0
	for e: Dictionary in cs.events:
		if String(e.get("actor", "")) != pu["id"]:
			continue
		var et := float(e["t"])
		var dur := float(e.get("dur", 1.0))
		var k := clampf(minf((t - et) / 0.2, (et + dur - t) / 0.3), 0.0, 1.0) if t >= et and t <= et + dur else 0.0
		match String(e.get("do", "")):
			"roar":
				jaw = maxf(jaw, float(e.get("open", 0.5)) * k)  # (the Sigmoid: past ~0.17 rad level, the chin meets the ground: pitch it up)
			"attack":
				arms = maxf(arms, k)
				jaw = maxf(jaw, 0.5 * k)
			"flail":
				flail = maxf(flail, k)
			"kill":
				if t >= et:
					dead = t - et
	if dead >= 0.0:
		var dk := clampf(dead / 0.35, 0.0, 1.0)
		squash = lerpf(squash, 0.5, dk)
		arms = lerpf(arms, -0.35, dk)
		jaw = lerpf(jaw, 0.25, dk)
		flail = flail * (1.0 - dk)
	var sc: float = pu["scale"]
	var spread := 1.0 / sqrt(maxf(squash, 0.2))
	var node: Node3D = pu["node"]
	node.visible = float(Cutscene._last(keys, t, "show", 1.0)) > 0.5  # ("show": 0 / 1 from that key on: pose swaps)
	node.global_transform = Transform3D(Basis.from_euler(Vector3(p["pitch"], p["yaw"], p["roll"])) * Basis.from_scale(Vector3(spread, squash, spread) * sc), p["pos"])
	var rig: Dictionary = a.get("rig", {})
	var hv := Vector2((p["vel"] as Vector3).x, (p["vel"] as Vector3).z).length()
	var fl := flail * sin(t * 23.0)
	var alive := 1.0 if dead < 0.0 else 0.0
	_rot(pu, rig.get("jaw", ["jaw", "x", -1.0]), jaw)
	_rot(pu, rig.get("arm_l", ["arm_l", "z", -1.0]), arms * 1.25 + fl * 0.5)
	_rot(pu, rig.get("arm_r", ["arm_r", "z", 1.0]), arms * 1.25 - fl * 0.5)
	_rot(pu, rig.get("claw_l", ["claw_l", "z", 1.0]), 0.25 * sin(t * 6.0) * alive + fl * 0.4)
	_rot(pu, rig.get("claw_r", ["claw_r", "z", -1.0]), 0.25 * sin(t * 6.0 + 1.0) * alive - fl * 0.4)
	var legs: Array = rig.get("legs", ["leg_fl", "leg_fr", "leg_bl", "leg_br"])
	var lsp := hv * 0.9 + flail * 14.0
	for i in legs.size():
		var ph := t * lsp * 0.6 + i * PI * 0.5 * (1.0 if i % 2 == 0 else -1.0)
		_rot(pu, [legs[i], "x", 1.0], (0.45 * sin(ph) if lsp > 0.5 else 0.0) + (0.6 if dead >= 0.0 else 0.0))
	var eyes: Node3D = (pu["parts"] as Dictionary).get(String(rig.get("eyes", "eyes")))
	if eyes != null:
		eyes.visible = dead < 0.4
	_burst(pu, t)


## "burst" on a model (a house's wall): its parts named "prefix"* ("wall_chunk_" by default) thrown away from
## "from" ([x, y, z] in the model's own frame) at "force" m/s, tumbling, landing on its floor (y "floor"), all
## from the clock (it scrubs); its "lamp" part swings, dying away. "hide_after": s the chunks lie, then gone.
func _burst(pu: Dictionary, t: float) -> void:
	var parts: Dictionary = pu["parts"]
	var rest: Dictionary = pu["rest"]
	for e: Dictionary in cs.events:
		if String(e.get("do", "")) != "burst" or String(e.get("actor", "")) != pu["id"]:
			continue
		var age := t - float(e["t"])
		var prefix := String(e.get("prefix", "wall_chunk_"))
		var from := Cutscene._v3(e.get("from", [0, 1, 0]))
		var force := float(e.get("force", 12.0))
		var floor_y := float(e.get("floor", 0.0))
		var push := Cutscene._v3(e.get("dir", [0, 0, 0]))
		for nm in parts:
			if not String(nm).begins_with(prefix):
				continue
			var n: Node3D = parts[nm]
			var r: Transform3D = rest[nm]
			if age <= 0.0:
				n.transform = r
				n.visible = true
				continue
			var hs := float(abs(hash(nm)) % 1000) / 1000.0
			var away := (r.origin - from)
			away = away.normalized() if away.length() > 0.01 else Vector3.FORWARD
			if push != Vector3.ZERO:
				away = (away * 0.5 + push.normalized()).normalized()
			var v := away * force * (0.6 + 0.8 * hs) + Vector3(0, force * (0.15 + 0.35 * hs), 0)
			# (flight until it hits the floor, then it lies there)
			var g := 9.8
			var y0 := r.origin.y - floor_y
			var tland := (v.y + sqrt(v.y * v.y + 2.0 * g * maxf(y0, 0.0))) / g
			var ta := minf(age, tland)
			var pos := r.origin + v * ta + Vector3(0, -0.5 * g * ta * ta, 0)
			if age > tland:
				pos += Vector3(v.x, 0, v.z) * minf(age - tland, 0.3) * 0.3  # (a short skid)
			var spin_ax := Vector3(hs - 0.5, 0.3, 0.7 - hs).normalized()
			var spin := (4.0 + 6.0 * hs) * ta
			n.transform = Transform3D(r.basis * Basis(spin_ax, spin), pos)
			n.visible = age < float(e.get("hide_after", 1000.0))
		var lamp: Node3D = parts.get(String(e.get("lamp", "lamp")))
		if lamp != null:
			var lr: Transform3D = rest[String(e.get("lamp", "lamp"))]
			var sw := 0.0 if age <= 0.0 else 0.55 * exp(-age * 0.5) * sin(age * 3.2)
			lamp.transform = Transform3D(lr.basis * Basis(Vector3.BACK, sw), lr.origin)


func _rot(pu: Dictionary, spec: Array, ang: float) -> void:
	var n: Node3D = (pu["parts"] as Dictionary).get(String(spec[0]))
	if n == null:
		return
	var rest: Transform3D = (pu["rest"] as Dictionary)[String(spec[0])]
	var ax := Vector3.RIGHT if String(spec[1]) == "x" else (Vector3.UP if String(spec[1]) == "y" else Vector3.BACK)
	n.transform = Transform3D(rest.basis * Basis(ax, ang * float(spec[2])), rest.origin)


# --- A BETA -------------------------------------------------------------------------------------------------

func _beta(pu: Dictionary, t: float, live: bool) -> void:
	var p := cs.pose_at(pu["a"], t)
	var pos: Vector3 = p["pos"]
	var yaw: float = p["yaw"]
	var ground := _floor_under(pos)
	var lift := maxf(pos.y - ground, 0.0)
	var mm: MultiMesh = pu["mm"]
	var mi: MultiMeshInstance3D = pu["mi"]
	var sw: MeshInstance3D = pu.get("swing")
	var sd: float = pu["seed"]
	# Dead?
	var died := -1.0
	for e: Dictionary in cs.events:
		if String(e.get("do", "")) == "kill" and String(e.get("actor", "")) == pu["id"] and t >= float(e["t"]):
			died = float(e["t"])
			break
	mm.set_instance_transform(0, Transform3D(Basis(Vector3.UP, yaw), Vector3(pos.x, ground if Terrain.interior != null else 0.0, pos.z)))
	if died >= 0.0:
		mi.visible = true
		if sw != null:
			sw.visible = false
		var poses := int(Swarm.CORPSE_POSES.get(pu["bk"], 1))
		var pose := int(Swarm._hash01(sd * 0.618 + 0.37) * float(poses))
		mm.set_instance_custom_data(0, Color(1.0 + pose, Swarm._hash01(sd * 1.37 + 0.11), 1.0 + _beta_t0 + died, sd))
		return
	# Attacking (a Grappler's slam or swipe: its own mesh, posed as Swarm._do_swing poses it)?
	if sw != null:
		for e: Dictionary in cs.events:
			var w := String(e.get("do", ""))
			if (w == "slam" or w == "swipe") and String(e.get("actor", "")) == pu["id"]:
				var st := t - float(e["t"])
				var end := (Swarm.SLAM_MISS_END if bool(e.get("miss", false)) else Swarm.SLAM_END) if w == "slam" else Swarm.SWIPE_END
				if st >= 0.0 and st < end:
					mi.visible = false
					sw.visible = true
					_swing_pose(sw, w == "slam", st, float(e.get("side", 1.0)), bool(e.get("miss", false)), Vector3(pos.x, ground, pos.z), yaw)
					return
		sw.visible = false
	mi.visible = true
	# Alive: its gait (a Grappler: braced idle standing, the scuttle, the charge) from its speed, or the keys'.
	var hv := Vector2((p["vel"] as Vector3).x, (p["vel"] as Vector3).z).length()
	var z := 0.0
	var gait: String = p["gait"]
	if pu["bk"] == "grappler":
		if gait == "auto":
			gait = "idle" if hv < 1.5 else ("run" if hv > 22.0 else "walk")
		z = {"idle": 4.0, "guard": 4.0, "walk": 0.0, "run": 16.0}.get(gait, 0.0)
	elif pu["bk"] == "destroyer":
		z = floorf(minf(hv, 60.0)) * 8.0 + 0.5 if hv > 0.8 else -1.0
	elif pu["bk"] == "laser":
		z = -hv if hv > 0.5 else 0.0
	mm.set_instance_custom_data(0, Color(0.0, lift, z, sd))


## A Grappler's attack at st s into it: Swarm._do_swing's curves (its slam's rear-up, the blow, the
## recovery; the swipe's cock and sweep), and on the VAT model its baked cycle.
func _swing_pose(sw: MeshInstance3D, slam: bool, t: float, side: float, miss: bool, pos: Vector3, yaw: float) -> void:
	var wind := Swarm.SLAM_WINDUP if slam else Swarm.SWIPE_WINDUP
	var strike := Swarm.SLAM_STRIKE if slam else Swarm.SWIPE_STRIKE
	var end := (Swarm.SLAM_MISS_END if miss else Swarm.SLAM_END) if slam else Swarm.SWIPE_END
	var pitch := 0.0
	var lunge := 0.0
	var lift := 0.0
	var raise := 0.0
	var sweep := 0.0
	var drop := 0.0
	var twist := 0.0
	if slam:
		if t < wind:
			var k := t / wind
			var e := k * (2.0 - k)
			pitch = 0.75 * e + 0.035 * sin(t * 38.0) * k
			raise = 1.0 * e
			lift = 3.5 * e
		elif t < wind + strike:
			var k := (t - wind) / strike
			pitch = lerpf(0.75, -0.55, k * k)
			raise = lerpf(1.0, -1.15, k * k)
			lift = lerpf(3.5, -0.6, k)
			lunge = Swarm.SWING_LUNGE * k
		else:
			var k := clampf((t - wind - strike) / (end - wind - strike), 0.0, 1.0)
			var r := smoothstep(0.6, 1.0, k) if miss else k
			pitch = lerpf(-0.55, 0.0, r)
			raise = lerpf(-1.15, 0.0, r)
			lift = lerpf(-0.6, 0.0, r)
			lunge = lerpf(Swarm.SWING_LUNGE, 0.0, r)
	else:
		if t < wind:
			var k := t / wind
			var e := k * (2.0 - k)
			sweep = -1.15 * e
			twist = -0.32 * e
			drop = 0.32 * e
			pitch = 0.08 * e
		elif t < wind + strike:
			var k := (t - wind) / strike
			sweep = lerpf(-1.15, 1.35, k)
			twist = lerpf(-0.32, 0.45, k)
			drop = 0.32
			lunge = 4.0 * k
			pitch = lerpf(0.08, -0.12, k)
		else:
			var k := clampf((t - wind - strike) / (end - wind - strike), 0.0, 1.0)
			var e := k * k * (3.0 - 2.0 * k)
			sweep = lerpf(1.35, 0.0, e)
			twist = lerpf(0.45, 0.0, e)
			drop = lerpf(0.32, 0.0, e)
			lunge = lerpf(4.0, 0.0, e)
			pitch = lerpf(-0.12, 0.0, e)
	var mat := sw.material_override as ShaderMaterial
	var tell := 0.0
	if slam:
		tell = smoothstep(0.0, wind * 0.4, t) if t < wind else maxf(1.0 - (t - wind) / strike, 0.0)
	mat.set_shader_parameter("slam_tell", tell)
	mat.set_shader_parameter("swing_pin", 0.0)
	mat.set_shader_parameter("sweep_side", side)
	if Swarm._G_VAT:
		var u := t / Swarm.SWIPE_END
		var cyc: int = Swarm._G_SWING[0 if side > 0.0 else 1]
		if slam:
			cyc = Swarm._G_SWING[2]
			var hit_t := Swarm.SLAM_WINDUP + Swarm.SLAM_STRIKE
			if t <= hit_t:
				u = t / Swarm.G_SLAM_BAKED
			else:
				var k := clampf((t - hit_t) / (end - hit_t), 0.0, 1.0)
				u = (hit_t + (Swarm.G_SLAM_BAKED - hit_t) * (smoothstep(0.6, 1.0, k) if miss else k)) / Swarm.G_SLAM_BAKED
		mat.set_shader_parameter("g_swing", Vector4(float(cyc), clampf(u, 0.0, 1.0), 0.0, 0.0))
		pitch = 0.0
		lift = 0.0
	mat.set_shader_parameter("arm_raise", raise)
	mat.set_shader_parameter("arm_sweep", sweep)
	mat.set_shader_parameter("sweep_drop", drop)
	mat.set_shader_parameter("body_twist", twist * side)
	mat.set_shader_parameter("abd_pitch", -pitch * 0.85)
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	sw.global_transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch), pos + fwd * lunge + Vector3(0, lift, 0))


# --- Events -------------------------------------------------------------------------------------------------

## The rounds of a "fire" event: [time, arm] each ("arms": both (alternating), left, right; "rate"
## rounds a second over "dur").
static func rounds_of(e: Dictionary) -> Array:
	var out := []
	var rate := float(e.get("rate", 10.0))
	var n := maxi(1, int(floorf(float(e.get("dur", 1.0)) * rate)))
	var arms := String(e.get("arms", "both"))
	for i in n:
		var arm := (i % 2) if arms == "both" else (0 if arms == "left" else 1)
		if arms == "pintles":
			arm = 2 + i % 2  # (the shoulder pintles, left and right: MechModel.fire_pintle / pintle_muzzle)
		elif arms == "pintle_l" or arms == "pintle_r":
			arm = 2 if arms == "pintle_l" else 3
		out.append([float(e["t"]) + float(i) / rate, arm])
	return out


## What happens between a and b (b > a): rounds out, blows landing, deaths, booms, sounds.
func _events(a: float, b: float, live: bool) -> void:
	for e: Dictionary in cs.events:
		var w := String(e.get("do", ""))
		var et := float(e["t"])
		if w == "fire":
			for r: Array in rounds_of(e):
				if float(r[0]) > a and float(r[0]) <= b:
					_round(e, int(r[0] * 1000.0), int(r[1]), float(r[0]), b, live)
			continue
		if w == "slam" or w == "swipe":
			if live and sound:
				var slam := w == "slam"
				var wind := Swarm.SLAM_WINDUP if slam else Swarm.SWIPE_WINDUP
				var strike := Swarm.SLAM_STRIKE if slam else Swarm.SWIPE_STRIKE
				var d := _cam_dist(e.get("actor", ""))
				if slam and et > a and et <= b:
					Game.sfx.play("g_groan", 2.0, 0.08, d, 0.9, 90.0)
				if et + wind > a and et + wind <= b:
					Game.sfx.play("whoosh", 0.0 if slam else -2.0, 0.1, d, 0.6 if slam else 0.8)
				if slam and et + wind + strike * 0.75 > a and et + wind + strike * 0.75 <= b:
					Game.sfx.play("g_slam", 4.0, 0.06, d, 1.0, 120.0)
			continue
		if et <= a or et > b:
			continue
		if live and sound and e.has("voice") and (w == "say" or w == "voice"):
			_voice(String(e["voice"]), float(e.get("db", 0.0)))
		match w:
			"kill":
				if live:
					var pu: Dictionary = puppets.get(String(e.get("actor", "")), {})
					if not pu.is_empty() and pu["kind"] == "model":
						var c2 := cs.pose_at(pu["a"], et)["pos"] as Vector3 + Vector3(0, float(pu["a"].get("mid", 2.0)), 0)
						gore.splat(c2, 3.0, false)
						_gore_used = true
						if sound:
							Game.sfx.play("flesh_kill", 2.0, 0.08, _cam_dist(pu["id"]), 1.0, 90.0)
					if not pu.is_empty() and pu.has("bk"):
						var h := float(Swarm.KINDS[pu["bk"]]["h"])
						var c := cs.pose_at(pu["a"], et)["pos"] as Vector3 + Vector3(0, h * 0.5, 0)
						_gore_used = true
						gore.burst(c, h * 0.5, swarm.CORPSE_COLOURS.get(pu["bk"], Color(0.7, 0.3, 0.3)), 14)
						gore.blood(c, h * 2.0)
						if sound:
							Game.sfx.play("flesh_kill", 2.0, 0.08, _cam_dist(pu["id"]), 1.0, 90.0)
							Game.sfx.play("beta_death", 0.0, 0.08, _cam_dist(pu["id"]), 1.0, 90.0)
			"sever":
				var fp: Dictionary = puppets.get(String(e.get("actor", "")), {})
				if live and not fp.is_empty() and fp["kind"] == "fort":
					_fort(fp, et, false)
					var kn := _fort_knee(fp, int(e.get("leg", 0)))
					_gore_used = true
					gore.burst(kn, 3.0, Color(0.85, 0.3, 0.4), 30, false)
					gore.blood(kn, 6.0)
					if sound:
						Game.sfx.play("flesh_kill", 6.0, 0.08, _cam_dist(fp["id"]), 0.7, 160.0)
			"cull":
				if live and bool(e.get("gore", true)):
					_cull_gore(e, et)
			"sound":
				if live and sound:
					Game.sfx.play(String(e.get("name", "")), float(e.get("db", 0.0)), 0.06, _cam_dist(e.get("at", "")), 1.0, 90.0)
			"boom":
				pass  # (laid with its time: _relay_fx keeps it scrubbable)
	_booms(a, b)


## A voice line ("say" / "voice" events' "voice": an audio file), straight to the ear (not placed in the world:
## the dialogue's own channel), on a player of its own so lines can overlap; seeking stops them.
var _voices: Array[AudioStreamPlayer] = []


func _voice(path: String, db: float) -> void:
	if not ResourceLoader.exists(path):
		push_warning("Cutscene: no voice %s" % path)
		return
	var pl: AudioStreamPlayer = null
	for v in _voices:
		if not v.playing:
			pl = v
			break
	if pl == null:
		pl = AudioStreamPlayer.new()
		pl.bus = Game.voice_bus()  # (VOICE ACTING: muted with the setting)
		add_child(pl)
		_voices.append(pl)
	pl.stream = load(path)
	pl.volume_db = db
	pl.play()


## Music cues ("music": {"t", "file", "from": s into the track, "dur", "db", "fade" in, "fade_out", "muffle": true
## (heard through a wall / from the room's TV: quieter, dull), "duck": dB under the dialogue (default 9)}): each on
## a player of its own, kept at the clock's place in the track (a seek lands it there; paused, it stops).
var _music := {}  # event index -> AudioStreamPlayer


func _music_tick(live: bool) -> void:
	var talking := false
	for e: Dictionary in cs.events:
		var w := String(e.get("do", ""))
		if (w == "say" or w == "voice") and e.has("voice") and clock >= float(e["t"]) and clock <= float(e["t"]) + float(e.get("secs", 2.5)):
			talking = true
	for i in cs.events.size():
		var e: Dictionary = cs.events[i]
		if String(e.get("do", "")) != "music":
			continue
		var et := float(e["t"])
		var dur := float(e.get("dur", cs.length - et))
		var on := live and sound and clock >= et and clock < et + dur
		var pl: AudioStreamPlayer = _music.get(i)
		if not on:
			if pl != null and pl.playing:
				pl.stop()
			continue
		if pl == null:
			var path := String(e.get("file", ""))
			if not ResourceLoader.exists(path):
				continue
			pl = AudioStreamPlayer.new()
			pl.bus = Game.music_bus()  # (SETTINGS > AUDIO: MUSIC, MUSIC VOLUME)
			pl.stream = load(path)
			add_child(pl)
			_music[i] = pl
		var want := float(e.get("from", 0.0)) + clock - et
		if not pl.playing:
			pl.play(want)
		elif absf(pl.get_playback_position() - want) > 0.25:
			pl.seek(want)
		var k := 1.0
		var fi := float(e.get("fade", 0.0))
		if fi > 0.0:
			k = minf(k, (clock - et) / fi)
		var fo := float(e.get("fade_out", 0.0))
		if fo > 0.0:
			k = minf(k, (et + dur - clock) / fo)
		var db := float(e.get("db", -6.0)) + (-14.0 if bool(e.get("muffle", false)) else 0.0)
		if talking:
			db -= float(e.get("duck", 9.0))
		pl.volume_db = db + linear_to_db(clampf(k, 0.001, 1.0))


func stop_voices() -> void:
	for v in _voices:
		v.stop()


func _cam_dist(spec) -> float:
	if spec is String and spec == "":
		return 0.0
	return cam.global_position.distance_to(cs.point(spec, clock))


## One round: the muzzle flash and kick (playing on), its tracer (laid with its own time, so it's in the
## right place whatever the clock does), its hit (gore, playing on).
func _round(e: Dictionary, n: int, arm: int, rt: float, now: float, live: bool) -> void:
	var pu: Dictionary = puppets.get(String(e.get("actor", "")), {})
	var from: Vector3
	if e.has("from"):  # (any point: an A-6's guns, an A-10's rotaries, a battleship off the coast: {"actor", "offset"})
		from = cs.point(e["from"], rt)
		if live and sound and e.has("snd"):
			Game.sfx.play(String(e["snd"]), float(e.get("snd_db", -2.0)), 0.05, cam.global_position.distance_to(from), 1.0, 160.0)
	elif not pu.is_empty() and pu["kind"] == "tsf" and bool(e.get("rotaries", false)):
		var guns: Array = (pu["model"] as MechModel).style_state.get("a10_guns", [])
		if guns.is_empty():
			return
		from = (guns[arm % 2] as Node3D).global_transform * Vector3(0, 0, A10Guns.muzzle_z(pu["model"] as MechModel))
		if live and sound and n % 6 == 0:
			Game.sfx.play("ac36_shot", 2.0, 0.05, cam.global_position.distance_to(from), 0.7, 200.0)
	else:
		if pu.is_empty() or pu["kind"] != "tsf":
			return
		var m: MechModel = pu["model"]
		if live:
			if arm >= 2:
				m.fire_pintle(arm - 2)
			else:
				m.fire_rifle(arm)
			if sound:
				Game.sfx.play("ac36_shot", -2.0, 0.05, cam.global_position.distance_to(m.global_position), 1.0, 160.0)
		from = m.pintle_muzzle(arm - 2) if arm >= 2 else m.rifle_muzzle(arm)
	var to := cs.point(e.get("target"), rt)
	var spread := float(e.get("spread", 2.5))
	var hx := Swarm._hash01(float(n) * 0.37 + arm) - 0.5
	var hy := Swarm._hash01(float(n) * 0.71 + 3.0 + arm) - 0.5
	var hz := Swarm._hash01(float(n) * 1.13 + 7.0 + arm) - 0.5
	to += Vector3(hx, hy, hz) * spread * 2.0
	var tcol: Color = Color.html(String(e["col"])) if e.has("col") else TRACER_COL
	var life: float = fx.tracer(from, to, float(e.get("speed", ROUND_SPEED)), float(e.get("len", 12.0)), tcol, rt - now)
	fx.flash(from, 0.9 * float(e.get("flash", 1.0)), 2.4 * float(e.get("flash", 1.0)), 0.06, Color(1.0, 0.75, 0.4, 1.0), rt - now)
	if e.has("boom"):  # (a shell: it goes up where it lands)
		fx.explosion(to, float(e["boom"]), rt - now + life)
	if live and bool(e.get("hit", true)):
		_hits.append([rt + life, to, 1.2])


## Booms ("boom" events: at a point or an actor, "size" m): laid into the effects with their own time.
func _booms(a: float, b: float) -> void:
	for e: Dictionary in cs.events:
		if String(e.get("do", "")) == "boom" and float(e["t"]) > a and float(e["t"]) <= b:
			fx.explosion(cs.point(e.get("at", ""), float(e["t"])), float(e.get("size", 12.0)), float(e["t"]) - b)
			if sound:
				Game.sfx.play("expl_shell", 0.0, 0.06, _cam_dist(e.get("at", "")), 1.0, 200.0)


func _clear_fx() -> void:
	for mm: MultiMesh in [fx._streak_mm, fx._smoke_mm, fx._flash_mm]:
		for i in mm.instance_count:
			mm.set_instance_custom_data(i, Color(-1000.0, 0.0, 0.0, 0.0))


## After a seek: the tracers still in the air at the clock and the smoke still hanging, laid again.
func _relay_fx() -> void:
	for e: Dictionary in cs.events:
		var w := String(e.get("do", ""))
		if w == "fire":
			for r: Array in rounds_of(e):
				if float(r[0]) <= clock and float(r[0]) > clock - 0.6:
					_round(e, int(r[0] * 1000.0), int(r[1]), float(r[0]), clock, false)
		elif w == "boom" and float(e["t"]) <= clock and float(e["t"]) > clock - 6.0:
			fx.explosion(cs.point(e.get("at", ""), float(e["t"])), float(e.get("size", 12.0)), float(e["t"]) - clock)


# --- What the viewer draws over the picture -----------------------------------------------------------------

## The subtitle ("sub": {"who", "text", "secs"}) and title card ("card": {"text", "secs"}) up at t.
func overlay_at(t: float) -> Dictionary:
	var out := {"sub": "", "who": "", "card": "", "card_k": 0.0}
	for e: Dictionary in cs.events:
		var et := float(e["t"])
		var secs := float(e.get("secs", 3.0))
		if t < et or t > et + secs:
			continue
		match String(e.get("do", "")):
			"sub":
				out["sub"] = String(e.get("text", ""))
				out["who"] = String(e.get("who", ""))
			"card":
				out["card"] = String(e.get("text", ""))
				out["card_k"] = clampf(minf((t - et) / 0.5, (et + secs - t) / 0.5), 0.0, 1.0)
	return out
