class_name CockpitLore
extends RefCounted
## THE LORE COCKPIT (the Developer 2026-11-18: "a new optional lore-accurate cockpit layout, i like the original so we
## will keep it. Model up a new interior based on the lore design, based around the seat, pod etc").
## COCKPIT LAYOUT (the graphics page, Game.GFX "cklayout"; --ck-layout=classic|lore).
##
## THE RETINAL VIEW (the Developer 2026-12-09: "an ingame view where the cockpit is mostly not visible except maybe the
## parts close to the pilot which are transparent, representing the entire camera being retinal overlay into the eye so
## the player sees all around as if they were the tsf"; then "fade it so the body, cockpit seat is kinda half visible,
## the rear cockpit almost invisible/fully translucent then far cockpit totally translucent, you just see the world"):
##   the world: the main head sensor turned with the pilot's head every frame (Cockpit._feeds_retinal), drawn behind
##     everything by a full-screen quad that looks it up along each pixel's line of sight (shaders/retinal_world);
##   the seat (tools/blender/lore_block.py -> lore_block.glb: the seat, console arms, sticks, Rossi's head blocks,
##     pedals, triggers) and the seated pilot (lore_fp_body.glb) at SEAT_A;
##   the room round it (lore_module.glb) at ROOM_A, gone by ROOM_FAR metres from the eye: the bulkhead and side kit
##     close behind and beside the head a faint trace, the front of it nothing;
##   the classic cockpit's screens, frames, consoles, sticks and body not drawn.
## SENSOR FEED OFF (N; the Developer 2026-12-10: "can the screen on / off key fade in and out so we get the cockpit back
## as the main view if off"): fade(ck, k) eases between the cockpit whole and solid (k 0: the feed off, booting, dark)
## and the retinal view (k 1: the feed on), over FADE_IN_S / FADE_OUT_S (Cockpit._feeds_retinal), the picture opening from a line of light
## across the eye-line and closing back to it, a quiet sound each way (the Developer 2026-12-15).
## THE TSF'S OWN BODY (a trial, the Developer 2026-12-13: "by having the TSFs real body on display, so the camera would be vaguely
## in its head, with only a faint siloette of hte players body visible"): COCKPIT LAYOUT's third choice ("body"), from the
## project only, never in an exported build (body_on). The retinal view again, but:
##   the machine itself is drawn (main._apply_view), its head left out (Cockpit.body_show), FpArms' stand-in arms not;
##   the sensor sits in the machine's real head (Cockpit._body_eye), the rounds leave its real muzzles;
##   no seat and no room: of the cockpit only the pilot, a faint flat outline (shaders/pilot_ghost).
## CLASSIC and LORE keep FpArms: their arms are never read off the machine.
## Every model is in game space with its eye at (0, 0, EYE_Z): moved forward EYE_Z onto the pilot camera's eye.

const BLOCK := "res://assets/cockpit/lore_block.glb"
const MODULE := "res://assets/cockpit/lore_module.glb"
const BODY := "res://assets/cockpit/lore_fp_body.glb"
const TEX := "res://assets/cockpit/"
const EYE_Z := 0.2  # (lore_block.py EYE_Z)
const SEAT_A := 0.5  # the seat and the pilot: half there
const ROOM_A := 0.1  # the room, close to the eye: almost nothing
const ROOM_NEAR := 0.7  # m from the eye: the room at ROOM_A inside this ..
const ROOM_FAR := 1.3  # .. none of it beyond this
const FADE_IN_S := 0.9  # s: the retinal view coming up (the line of light, then the picture opening from it: retinal_world's reveal)
const FADE_OUT_S := 0.6  # s: .. and going away
const FAIL_S := 0.22  # s: .. and going when the feeds fail or are killed (no light, no sound)
const BG_D := 15.0  # m: the world's quad ahead of the eye (the pilot camera's far plane is 20)


static func on() -> bool:
	return (layout() == "lore" or body_on()) and ResourceLoader.exists(BLOCK)


static func body_on() -> bool:
	return layout() == "body" and not OS.has_feature("template") and ResourceLoader.exists(BLOCK)


## The layout in use. PLAYTESTING and the debug scenes fly the LORE cockpit, the one whose pilot wears the lore hardsuit,
## unless the player has picked a layout themself (the Developer 2026-12-15: "first person cockpit in debug scenes and
## playtesting uses the mediumsuit, I want the lore hardsuit as default"). Never in an automated run: the tests and the
## regression gate keep the cockpit they were written against. --ck-play-default: as a player's, for a check.
static func layout() -> String:
	if Game.vr_on:
		return Game.gfx_pick("cklayout")  # (VR's own choice, LORE unless the player picked another there: Game.vr_sel)
	var l := String(Game.gfx_sel.get("cklayout", "classic"))
	if l == "classic" and not Game.cklayout_set and (DebugScenes.current != "" or Game.debug_flight) \
			and (not Game.automated() or "--ck-play-default" in OS.get_cmdline_user_args()):
		return "lore"
	return l


static func _meshes(path: String) -> Dictionary:
	var out := {}
	if not ResourceLoader.exists(path):
		return out
	var sc := (load(path) as PackedScene).instantiate()
	for mi: MeshInstance3D in sc.find_children("*", "MeshInstance3D", true, false):
		out[String(mi.name)] = [mi.mesh, mi.transform]
	sc.free()
	return out


static func _ghost(alpha: float, alb: String = "", nrm: String = "", vcol := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_ALWAYS  # (each part hides its own back: no inside showing through)
	m.albedo_color = Color(1, 1, 1, alpha)
	if alb != "" and ResourceLoader.exists(TEX + alb):
		m.albedo_texture = load(TEX + alb)
	if nrm != "" and ResourceLoader.exists(TEX + nrm):
		m.normal_enabled = true
		m.normal_texture = load(TEX + nrm)
	if vcol:
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = false  # (the glb carries linear colours)
	m.roughness = 0.6
	return m


## The room's shell in the retinal view: the faded material's own look, but what's past ROOM_FAR (nothing to see, and most of the
## screen) is dropped before it's lit. Lit for nothing it was 3.2 ms of GPU a frame (RTX 3050 Ti laptop, 1080p), the HUD 0.1.
const LINER := """
shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back, diffuse_burley, specular_schlick_ggx;
uniform float alpha = 0.2;
uniform float near = 0.7;
uniform float far = 1.3;
void fragment() {
	float d = length(VERTEX);
	if (d >= far) {
		discard;
	}
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.59;
	ALPHA = alpha * (1.0 - smoothstep(near, far, d));
}
"""


## The faded materials: [material, its alpha in the retinal view, a room one (its distance fade too)].
static func _keep(ck: Cockpit, m: StandardMaterial3D, a: float, room: bool) -> StandardMaterial3D:
	ck.lore_mats.append([m, a, room])
	# (fade() turns each material solid with the feed off and see-through with it on: a different shader each way, and the one
	# nobody was using was thrown away and built again at every switch, 160-180 ms stopped on the first frame of the picture
	# coming up and as it finished going away. A spare of each in either state, never drawn, keeps both alive; get_rid() has
	# each built now, a material nothing draws being otherwise left unbuilt.)
	var thru: StandardMaterial3D = m.duplicate()
	var solid: StandardMaterial3D = m.duplicate()
	solid.albedo_color.a = 1.0
	solid.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	solid.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_DISABLED
	for sp: StandardMaterial3D in [thru, solid]:
		sp.get_rid()
		ck.lore_spares.append(sp)
	return m


## k 1: the retinal view (the seat and pilot half there, the room a trace near the eye, the world behind); k 0: the
## cockpit whole, solid, no world (the feed off).
## AESTHETICS > LORE COCKPIT SEAT off (Game.lore_seat): none of it in the retinal view, the seat and pilot too.
static func fade(ck: Cockpit, k: float) -> void:
	var gone := not Game.lore_seat and ck.vr == null  # (VR: always there, its keys are what the hands press)
	ck.lore_root.visible = k < 0.999 or not (ck.body or gone)  # (the body trial, or the seat off: the cockpit only while the feed's off)
	if ck.body:
		for gm: ShaderMaterial in ck.ghost_mats:
			gm.set_shader_parameter(&"k", k)
	if not ck.lore_liner.is_empty():
		(ck.lore_liner[0] as MeshInstance3D).material_override = ck.lore_liner[2 if k >= 0.999 else 1]
	for e: Array in ck.lore_mats:
		var m: StandardMaterial3D = e[0]
		var a := lerpf(1.0, 0.0 if gone else float(e[1]), k)
		m.albedo_color.a = a
		m.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED if a >= 0.999 else BaseMaterial3D.TRANSPARENCY_ALPHA
		if e[2]:
			m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_DISABLED if k <= 0.001 else BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
			m.distance_fade_min_distance = ROOM_FAR + (1.0 - k) * 8.0  # (pushed out as it comes back: the whole room in)
			m.distance_fade_max_distance = ROOM_NEAR + (1.0 - k) * 8.0


static func _room_fade(m: StandardMaterial3D) -> StandardMaterial3D:
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	m.distance_fade_min_distance = ROOM_FAR  # (min > max: fades out with distance)
	m.distance_fade_max_distance = ROOM_NEAR
	return m


## The faded seat, pilot and room, and the world behind them (the old projection walls gone: ck.panels stays empty).
static func build(ck: Cockpit) -> void:
	var root := Node3D.new()
	root.name = "lore_retinal"
	root.position = Vector3(0.0, 0.0, -EYE_Z)
	ck.add_child(root)
	ck.lore_root = root
	# Only the Lore interior gets the articulated hardsuit. Preserve the body trial.
	if not ck.body and ResourceLoader.exists(TEX+"type92_console.glb") and ResourceLoader.exists(TEX+"type92_female.glb"):
		var rig := preload("res://assets/cockpit/type92.gd").new()
		rig.name = "Type92"
		root.add_child(rig)
		var male := String(Pilots.flying_look().get("body", "female")) == "male"
		rig.setup(true, male and ResourceLoader.exists(TEX+"type92_male.glb"))
		var ctl := LoreControls.new()  # (the game's hand jobs on the rig's sticks, pedals, grip buttons and keys)
		ctl.name = "Controls"
		ctl.ck = ck
		ctl.rig = rig
		rig.add_child(ctl)
		for kind: String in rig.materials:
			var mat: StandardMaterial3D = rig.materials[kind]
			var room_part := kind in ["liner", "glow"]
			mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_ALWAYS
			_keep(ck, mat, ROOM_A * 2.0 if room_part else SEAT_A, room_part)
		var thin := ShaderMaterial.new()
		thin.shader = Shader.new()
		thin.shader.code = LINER
		thin.set_shader_parameter(&"alpha", ROOM_A * 2.0)
		thin.set_shader_parameter(&"near", ROOM_NEAR)
		thin.set_shader_parameter(&"far", ROOM_FAR)
		thin.get_rid()  # (built with the load, as _keep's spares)
		ck.lore_liner = [rig.mesh["liner"], rig.materials["liner"], thin]
		for mi: MeshInstance3D in rig.pilot.find_children("*", "MeshInstance3D", true, false):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if not mi.visible:
				continue
			for slot in mi.mesh.get_surface_count():
				var source := mi.get_active_material(slot)
				var mat: StandardMaterial3D = source.duplicate() if source is StandardMaterial3D else StandardMaterial3D.new()
				mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_ALWAYS
				mi.set_surface_override_material(slot, _keep(ck, mat, SEAT_A, false))
	else:
		var sa := 0.0 if ck.body else SEAT_A
		var ra := 0.0 if ck.body else 1.0
		var seat := _meshes(BLOCK)
		for k: String in seat:
			var m := _ghost(SEAT_A, "lore_block_albedo.png", "lore_block_normal.png") if k == "block" else _ghost(SEAT_A, "lore_%s_albedo.png" % k, "lore_%s_normal.png" % k)
			_add(root, seat[k], _keep(ck, m, sa, false))
		var room := _meshes(MODULE)
		for k: String in room:
			if k == "glass":
				continue
			var m := _ghost(ROOM_A, "lore_module_albedo.png") if k == "module" else _ghost(ROOM_A * 2.0, "", "", true)
			if k == "glow":
				m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			_add(root, room[k], _keep(ck, _room_fade(m), m.albedo_color.a * ra, true))
		if ResourceLoader.exists(BODY):
			var body := (load(BODY) as PackedScene).instantiate() as Node3D
			root.add_child(body)
			for mi: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				for s in mi.mesh.get_surface_count():
					var src := mi.get_active_material(s)
					var m: StandardMaterial3D = (src.duplicate() if src is StandardMaterial3D else StandardMaterial3D.new())
					m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_ALWAYS
					m.albedo_color.a = SEAT_A
					mi.set_surface_override_material(s, _keep(ck, m, sa, false))
			if ck.body:
				_silhouette(ck)
	# the world, behind it all
	var bg := ShaderMaterial.new()
	bg.shader = load("res://shaders/retinal_world.gdshader")
	bg.render_priority = -2  # (no depth written, so it's drawn with the see-through things: before all of them, the pilot's depth pass too)
	bg.set_shader_parameter(&"feed", ck.feeds[0]["tex"])
	var q := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(BG_D, BG_D) * 26.0  # (~170 degrees across: past any FOV the pilot camera takes)
	q.mesh = qm
	q.material_override = bg
	q.position = Vector3(0.0, 0.0, -BG_D)
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ck.pilot_cam.add_child(q)  # (it turns with the head: always square on, filling the view)
	ck.retinal_bg = bg
	# the light on the opening's edges, over the cockpit (shown only while it's coming up or going away: Cockpit._feeds_retinal)
	var em := ShaderMaterial.new()
	em.shader = load("res://shaders/retinal_edge.gdshader")
	em.render_priority = 100
	var eq := MeshInstance3D.new()
	eq.mesh = qm
	eq.material_override = em
	eq.position = Vector3(0.0, 0.0, -BG_D)
	eq.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	eq.visible = false
	ck.pilot_cam.add_child(eq)
	ck.retinal_edge = eq


## THE TSF'S OWN BODY: the pilot as a faint flat outline. Two passes: the first lays only its depth, so the second draws
## the nearest skin once (no limb showing through another).
static func _silhouette(ck: Cockpit) -> void:
	var g := (load(BODY) as PackedScene).instantiate() as Node3D
	g.name = "pilot_ghost"
	g.position = Vector3(0.0, 0.0, -EYE_Z)
	ck.add_child(g)
	ck.pilot_ghost = g
	var first := ShaderMaterial.new()
	first.shader = load("res://shaders/pilot_ghost_depth.gdshader")
	first.render_priority = -1
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/pilot_ghost.gdshader")
	first.next_pass = m
	ck.ghost_mats = [m]
	for mi: MeshInstance3D in g.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for s in mi.mesh.get_surface_count():
			mi.set_surface_override_material(s, first)


static func _add(root: Node3D, mt: Array, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mt[0]
	mi.transform = mt[1]
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	return mi
