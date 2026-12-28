class_name DamageHolo
extends Control
## THE DAMAGE HOLOGRAM (the Developer 2026-11-11: "a nicer damage paperdoll thing ... A nice model,
## maybe it can rotate or something, an onscreen brief pop up showing a damaged part (iron man style)"):
## the HUD's damage box (bottom right) shows the player's own machine as a small cyan hologram, every
## part tinted by its state - cyan sound, amber damaged, red critical (stuttering), a faint red
## outline where a part was lost - swaying gently about its front. A meaningful hit (a part lost, a
## part into a worse band, or 15% of it gone within a moment) turns and zooms the hologram onto that
## part, pulses it and calls it out on a leader line ("L ARM  42%", "R LEG CRITICAL", "JUMP UNIT L
## LOST") for ~2 s, then eases back. One call-out at a time: a worse one cuts in, a lesser one waits
## its turn (and is dropped when stale), so constant fire doesn't spam it.
##
## The model: the real machine (Game.weapons.model: any style, the F-4 by default), its meshes SHARED
## (copies of its MeshInstance3Ds, nothing rebuilt), each under a hologram material for its part, in a
## SubViewport of its own world, rendered only on our ticks (UPDATE_ONCE at HZ; nothing while hidden).
## Each tick the copies take the real limbs' poses relative to the hips (arms, legs, the guns move as
## the machine's do; the whole-body lean and falls are left out, so it stands up to be read). A part
## lost keeps the last pose it had.
## SETTINGS > GRAPHICS > HUD DAMAGE DISPLAY (Game.gfx "dmgdisp"): AUTO (the hologram, but CLASSIC on
## POTATO), HOLOGRAM, CLASSIC (the old FRONT / REAR paperdoll, scripts/paperdoll.gd). --gfx=dmgdisp:classic.
## Tests: --holo-test logs every call-out and, every 5 s, the CPU cost of our ticks and the hologram
## viewport's own render time (GPU / CPU). Debug scene damage_display forces the hits.

const HZ := 15.0  # renders a second, idle
const POP_HZ := 20.0  # during a call-out
const BOX := Vector2(170, 164)  # the panel, in HUD pixels (the whole HUD is scaled: scripts/ui_scale.gd; the pictures are drawn at the real ones)
const VIEW_INSET := Vector2(4, 4)
const NOTE_H := 18.0  # the note line under the hologram (hud.gd _damage)
const CYAN := Color(0.45, 0.85, 1.0)
const CYAN_DIM := Color(0.45, 0.85, 1.0, 0.55)
const AMBER := Color(1.0, 0.68, 0.2)
const RED := Color(1.0, 0.2, 0.15)
const GHOST := Color(0.75, 0.1, 0.08)  # (darker than critical: a lost part is its faint outline alone)
const HOLO_CYAN := Color(0.3, 0.82, 1.0)
const HOLO_AMBER := Color(1.0, 0.62, 0.16)
const HOLO_RED := Color(1.0, 0.16, 0.1)
## Bands: 0 sound, 1 damaged (below DAMAGED), 2 critical (below CRITICAL), 3 lost.
const DAMAGED := 0.66
const CRITICAL := 0.33
const BIG_HIT := 0.15  # this much of a part gone within HIT_WINDOW: a call-out even inside a band
const HIT_WINDOW := 0.8
const POP_LEN := 3.0  # (2.2 till 2026-11-18: the pulled-out zone view stays "a few seconds")
const POP_IN := 0.35
const POP_OUT := 0.5
const STALE := 1.6  # a waiting call-out older than this is dropped
const PARTS := ["head", "torso", "back", "l_arm", "r_arm", "l_leg", "r_leg", "l_jump", "r_jump", "l_pintle", "r_pintle"]
const LABEL := {"head": "HEAD", "torso": "TORSO", "back": "BACK PLATE", "l_arm": "L ARM", "r_arm": "R ARM", "l_leg": "L LEG", "r_leg": "R LEG",
	"l_jump": "JUMP UNIT L", "r_jump": "JUMP UNIT R", "l_pintle": "PYLON L", "r_pintle": "PYLON R"}
## The parts shown on the model (the back plate is the torso's: it tints it and its call-out turns to the rear).
const MODEL_PART := {"back": "torso"}
## Where the hologram turns to show a part (degrees; 0: its front to you; the machine's left is on your right).
const YAW := {"head": 0.0, "torso": 0.0, "back": 180.0, "l_arm": -38.0, "r_arm": 38.0, "l_leg": -28.0, "r_leg": 28.0,
	"l_jump": 205.0, "r_jump": 155.0, "l_pintle": 215.0, "r_pintle": 145.0}
const SWAY_DEG := 32.0
const SWAY_PERIOD := 11.0
const FOV := 26.0
const ELEV_DEG := 9.0
const ZOOM_IN := 0.68  # the call-out's camera distance, of the whole-body one
## THE ZONE VIEW (the Developer 2026-11-18: "have it pull out a holographic box of the damaged part zoomed in, rotating etc,
## for a few seconds, not huge and center of screen but highlighted"): during a call-out a small box slides out of
## the damage panel to its left with the struck part alone (its copies on a visual layer of their own, seen by a second
## camera in the same world), turning slowly, framed in the severity's colour; a lead joins it to the zone's
## brackets on the hologram.
const ZONE_BOX := Vector2(150, 150)
const ZONE_GAP := 14.0
const ZONE_SPIN := 55.0  # degrees a second
const ZONE_FOV := 30.0

var hud: Hud
var _font := Game.own_font()
var _vp: SubViewport
var _cam: Camera3D
var _turn: Node3D  # the turntable (yaw)
var _body: Node3D  # the hips' stand-in
var _model: MechModel
var _built_for: MechModel
# The copies, in parallel arrays: the copy, its source, its part, the source's ancestors up to the model.
var _cp: Array[MeshInstance3D] = []
var _src: Array[MeshInstance3D] = []
var _cpart: PackedStringArray = []
var _chain: Array = []
var _vis_n := 0
var _held := PackedByteArray()  # (1: a copy of something carried (a gun, a sword): left out of its part's zone box)
var _was_vis := PackedByteArray()  # (each copy's visibility while its part was still on)
var _mats := {}  # part -> [solid ShaderMaterial, ghost ShaderMaterial]
var _solid_shader: Shader
var _ghost_shader: Shader
var _lines_shader: Shader
# A fixed reference pose, captured once per airframe, independent of the live pose in other HUDs.
var _reference: Array[Transform3D] = []
var _reference_vis := PackedByteArray()
var _diagram_dirty := true
var _diagram_redo := 0
var _diagram_angle := 0.0
var _diagram_centre := Vector3.ZERO
var _diagram_span := 18.0
var _plate := ""
var _restore_pose := true
var _lines_on := false  # (the solid parts' shader is the line art one: DamageHolo.lore)
var _centre := Vector3(0, 9, 0)  # the body's middle (hologram units)
var _height := 18.0
var _dist := 40.0
var _on := true
var _acc := 1.0
var _t := 0.0
var _yaw := 0.0
var _zoom := 0.0  # 0 whole body .. 1 on the call-out's part
var _look := Vector3.ZERO
# Damage tracking
var _last := {}  # part -> ratio at the last tick
var _band := {}  # part -> band at the last tick
var _drop := {}  # part -> [ratio lost within the window, its age]
var _was_over := false  # (the units overheated at the last tick: the stall call-out on the edge)
var _shown_state := {}  # part (model) -> [band, flash] last pushed to its materials
# The call-out: {part, text, kanji, col, sev, t (since it began), at (the part's point, hologram space)}
var pop := {}
var _pending := {}
var _pending_age := 0.0
var _test := false
var _ivp: SubViewport  # the zone view's (shares the hologram's world)
var _icam: Camera3D
var _gpu_test := false  # (--holo-gpu: rendered every frame, so the viewport's render time can be read: tests only)
var _cost_us := 0
var _ticks := 0
var _gpu_ms := 0.0
var _cpu_ms := 0.0
var _cost_t := 0.0
var _measure := false  # (tests: the render just asked for is read on the next frame)
var pops_shown: Array = []  # (tests: every call-out's text)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false  # (until there's a machine to show)
	_test = "--holo-test" in OS.get_cmdline_user_args() or "--holo-gpu" in OS.get_cmdline_user_args()
	_gpu_test = "--holo-gpu" in OS.get_cmdline_user_args()


func _ready() -> void:
	_apply_option()
	Game.quality_changed.connect(_apply_option)


func _apply_option() -> void:
	var v := int(Game.gfx("dmgdisp"))
	_on = v == 1 or (v == 0 and not potato())
	if not _on:
		visible = false
		if _vp != null:
			_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED


## The POTATO preset (or its CPU effects): AUTO keeps the CLASSIC paperdoll there.
static func potato() -> bool:
	return Game.quality == "potato" or String(Game.gfx_sel.get("cpufx", "")) == "potato"


## Is the hologram what the damage box shows (hud.gd _damage leaves the paperdoll out)?
func active() -> bool:
	return _on and visible and not _cp.is_empty()


## The panel's place: the old paperdoll's box, a little taller (hud.gd _damage draws the panel and the note under it).
static var top := false  # (THE RING SIGHT LAYOUT, hud.gd `fan`: the box top right)
## THE LORE HUD (hud.gd `lore`, scripts/hud_lore.gd): the machine bigger, as line art, no backing or corner ticks.
static var lore := false
const LORE_BOX := Vector2(240, 262)


static func box() -> Vector2:
	return LORE_BOX if lore else BOX


static func panel_rect(w: float, h: float) -> Rect2:
	var b := box()
	return Rect2(Vector2(w - 24 - b.x, 28.0 if top else h - 32 - b.y), b)


func _view_rect() -> Rect2:
	var pr := panel_rect(hud.size.x, hud.size.y)
	return Rect2(pr.position + VIEW_INSET, pr.size - VIEW_INSET * 2.0 - Vector2(0, NOTE_H))


func _process(delta: float) -> void:
	if hud == null or not _on:
		return
	var p: PilotMech = hud.p
	var m: MechModel = Game.weapons.model if Game.weapons != null else null
	var show := p != null and p.alive and p.phase == "mech" and m != null and is_instance_valid(m) and hud.is_visible_in_tree() \
		and not hud.show_controls and hud.results.is_empty() and hud.aa.is_empty()
	if not show:
		if visible:
			visible = false
			if _vp != null:
				_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	if _measure:
		_measure = false
		var rid := _vp.get_viewport_rid()
		_gpu_ms += RenderingServer.viewport_get_measured_render_time_gpu(rid)
		_cpu_ms += RenderingServer.viewport_get_measured_render_time_cpu(rid)
	_t += delta
	_acc += delta
	if _acc < 1.0 / (POP_HZ if not pop.is_empty() else HZ):
		return
	var dt := minf(_acc, 0.25)
	_acc = 0.0
	var t0 := Time.get_ticks_usec()
	if m != _built_for:
		_build(m)
		if _cp.is_empty():
			visible = false  # (nothing to show: the classic paperdoll stays)
			return
		_seed(p)
	if not visible:
		visible = true
	position = Vector2.ZERO
	size = hud.size
	var vr := _view_rect()
	var want := Vector2i(maxi(int(vr.size.x * UiScale.k), 8), maxi(int(vr.size.y * UiScale.k), 8))
	var iwant := Vector2i((ZONE_BOX * UiScale.k).round())
	if _ivp.size != iwant:
		_ivp.size = iwant
	if _vp.size != want:
		_vp.size = want
		_diagram_dirty = true
	if _lines_on != lore:
		_lines_on = lore
		_diagram_dirty = true
		_diagram_angle = 0.0
		_restore_pose = true
		_vis_n = 2  # Refresh visibility immediately when returning to live motion.
		for pn: String in _mats:
			(_mats[pn][0] as ShaderMaterial).shader = _lines_shader if lore else _solid_shader
		_push_materials(true)
	_watch(p, dt)
	if lore:
		_diagram_tick(dt)
	else:
		_animate(dt)
		_pose()
		_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if _gpu_test else SubViewport.UPDATE_ONCE
	if not lore and not pop.is_empty():
		if _ivp.world_3d != _vp.find_world_3d():
			_ivp.world_3d = _vp.find_world_3d()  # (own_world_3d: the hologram's world is its own copy, not the one handed in)
		_zone_cam()
		_ivp.render_target_update_mode = SubViewport.UPDATE_ONCE
	queue_redraw()
	if p.get_parent() and p.get_parent().has_method("_prof"):
		p.get_parent()._prof("dmgholo", t0)
	if _test:
		_cost_us += Time.get_ticks_usec() - t0
		_ticks += 1
		_measure = true
		_cost_t += dt
		if _cost_t >= 5.0:
			LogBatch.out("HOLO cost: %d ticks in %.1f s, tick mean %.1f us; viewport %dx%d, %d copies, render mean GPU %.3f ms CPU %.3f ms (a tick)" % [_ticks, _cost_t,
				float(_cost_us) / _ticks, _vp.size.x, _vp.size.y, _cp.size(), _gpu_ms / _ticks, _cpu_ms / _ticks])
			_cost_us = 0
			_ticks = 0
			_gpu_ms = 0.0
			_cpu_ms = 0.0
			_cost_t = 0.0


# --- The model -------------------------------------------------------------------------------

func _setup() -> void:
	_solid_shader = load("res://shaders/damage_holo.gdshader")
	_ghost_shader = load("res://shaders/damage_holo_ghost.gdshader")
	_lines_shader = load("res://shaders/damage_holo_lines.gdshader")
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	var w3 := World3D.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	w3.environment = env
	_vp.world_3d = w3
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_2X
	_vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	_vp.scaling_3d_scale = 1.0
	_vp.positional_shadow_atlas_size = 0
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_vp.size = Vector2i(BOX)
	add_child(_vp)
	if _test:
		RenderingServer.viewport_set_measure_render_time(_vp.get_viewport_rid(), true)
	_cam = Camera3D.new()
	_cam.fov = FOV
	_cam.near = 1.0
	_cam.far = 400.0
	_cam.environment = env
	_vp.add_child(_cam)
	_turn = Node3D.new()
	_vp.add_child(_turn)
	_ivp = SubViewport.new()
	_ivp.world_3d = w3
	_ivp.transparent_bg = true
	_ivp.msaa_3d = Viewport.MSAA_2X
	_ivp.positional_shadow_atlas_size = 0
	_ivp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_ivp.size = Vector2i(ZONE_BOX)
	add_child(_ivp)
	_icam = Camera3D.new()
	_icam.fov = ZONE_FOV
	_icam.near = 0.5
	_icam.far = 400.0
	_icam.environment = env
	_ivp.add_child(_icam)
	_body = Node3D.new()
	_turn.add_child(_body)
	for pn in PARTS:
		if MODEL_PART.has(pn):
			continue
		var s := ShaderMaterial.new()
		s.shader = _lines_shader if lore else _solid_shader
		var g := ShaderMaterial.new()
		g.shader = _ghost_shader
		g.set_shader_parameter("tint", GHOST)
		_mats[pn] = [s, g]
		_shown_state[pn] = [-1, -1.0]


## Pose only the display copies. Remove live gait and aiming rotations at the rig joints
## while retaining each model's joint offsets, mesh pivots and handedness.
static func _standing_pose(m: MechModel, chain: Array, fallback: Transform3D) -> Transform3D:
	if not chain.has(m.hips):
		return fallback
	var xf := Transform3D.IDENTITY
	for node: Node3D in chain:
		if node == m.hips:
			break
		var local := node.transform
		var side := m.units.find(node)
		if side >= 0:
			var tilt := 90.0 + float(m.rig.get("unit_stand_tilt", 0.0))
			local.basis = Basis(Vector3.BACK, deg_to_rad(-11.0 if side == 0 else 11.0)) * Basis(Vector3.RIGHT, deg_to_rad(tilt))
		elif node in m.arms:
			local.basis = Basis(Vector3.BACK, deg_to_rad(-9.0 if node == m.arms[0] else 9.0))
		elif node in m.legs:
			local.basis = Basis(Vector3.BACK, deg_to_rad(-5.0 if node == m.legs[0] else 5.0))
		elif node in m.feet:
			local.basis = Basis(Vector3.BACK, deg_to_rad(5.0 if node == m.feet[0] else -5.0))
		elif node == m.torso or node == m.head or node in m.shins or node in m.forearms:
			local.basis = Basis.IDENTITY
		xf = local * xf
	return xf


## Copies of the machine's meshes (the same Mesh resources) under our materials, by part. Once per
## model (a new machine: the simulator's refit, a respawn).
func _build(m: MechModel) -> void:
	if _vp == null:
		_setup()
	for c in _cp:
		c.queue_free()
	_cp.clear()
	_src.clear()
	_cpart.clear()
	_held.clear()
	_chain.clear()
	_was_vis.clear()
	_built_for = m
	_reference.clear()
	_reference_vis.clear()
	_diagram_dirty = true
	_diagram_angle = 0.0
	_restore_pose = true
	var title := SettingsRows.tsf_name(m.custom if m.custom != "" else m.style).get_slice(" (", 0)
	_plate = title.get_slice(" / ", 1) if title.contains(" / ") else title
	_model = m
	var t0 := Time.get_ticks_usec()
	var bounds := AABB()
	var has_body := false
	var owner_part := {}  # node -> part
	var carried := {}  # the rifles (and their meshes) in the hands: out of the arms' zone boxes
	for r in m.rifles:
		if r != null:
			carried[r] = true
	for r in m._rifle_mi:
		if r != null:
			carried[r] = true
	if m.head:
		owner_part[m.head] = "head"
	for i in mini(m.arms.size(), 2):
		owner_part[m.arms[i]] = "l_arm" if i == 0 else "r_arm"
	for i in mini(m.legs.size(), 2):
		owner_part[m.legs[i]] = "l_leg" if i == 0 else "r_leg"
	for i in mini(m.units.size(), 2):
		owner_part[m.units[i]] = "l_jump" if i == 0 else "r_jump"
	for i in mini(m.pintle_parts.size(), 2):
		var pp = m.pintle_parts[i]
		if pp is Dictionary and pp.get("root") is Node3D:
			owner_part[pp["root"]] = "l_pintle" if i == 0 else "r_pintle"
	var skip := {}
	var stubs = m.get("_unit_stub")
	if stubs is Array:
		for s in stubs:
			if s is Node3D:
				skip[s] = true
	var hips_inv: Transform3D = m.hips.global_transform.affine_inverse() if m.hips else m.global_transform.affine_inverse()
	var box := AABB()
	var first := true
	var stack: Array = [m]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if skip.has(n):
			continue
		for ch in n.get_children():
			stack.append(ch)
		if not n is MeshInstance3D or n == m:
			continue
		var mi := n as MeshInstance3D
		if not _usable(mi):
			continue
		var part := "torso"
		var chain: Array[Node3D] = []
		var a: Node = mi
		while a != null and a != m:
			if a is Node3D:
				chain.append(a)
			if part == "torso" and owner_part.has(a):
				part = owner_part[a]
			a = a.get_parent()
		var c := MeshInstance3D.new()
		c.mesh = mi.mesh
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		c.material_override = _mats[part][0]
		c.transform = hips_inv * mi.global_transform
		_body.add_child(c)
		c.layers = 1 if carried_hit(chain, carried) else 1 | (1 << (1 + PARTS.find(part)))  # (the zone view sees one part's layer)
		_cp.append(c)
		_src.append(mi)
		_cpart.append(part)
		_chain.append(chain)
		_held.append(1 if carried_hit(chain, carried) else 0)
		var vis := _chain_visible(chain)
		_was_vis.append(1 if vis else 0)
		c.visible = vis
		_reference.append(_standing_pose(m, chain, c.transform))
		var show_part := vis and _held[-1] == 0
		_reference_vis.append(int(show_part))
		if show_part:
			var local: AABB = _reference[-1] * mi.mesh.get_aabb()
			bounds = bounds.merge(local) if has_body else local
			has_body = true
		if vis and not part.ends_with("pintle"):
			var bb: AABB = c.transform * mi.mesh.get_aabb()
			box = bb if first else box.merge(bb)
			first = false
	# Framing: the body's box (its hips at our origin), stood on the floor.
	var hh = m.get("_hip_h")  # (the rig's standing hip height: the live hips may be crouched, mid-stride or in a launch)
	var hip_h: float = float(hh) if hh != null else (m.hips.position.y if m.hips else 0.0)
	_body.position = Vector3(0, hip_h, 0)
	if not first:
		_centre = box.get_center() + _body.position
		_height = maxf(box.size.y, 4.0)
	_diagram_centre = bounds.get_center() + _body.position if has_body else _centre
	_diagram_span = maxf(bounds.size.y * 1.08, maxf(bounds.size.x, bounds.size.z) * 1.11) if has_body else _height
	_dist = (_height * 0.56) / tan(deg_to_rad(FOV * 0.5))
	_look = _centre
	for pn: String in _mats:
		for mt: ShaderMaterial in _mats[pn]:
			mt.set_shader_parameter("band_h", _height)
	if _test:
		LogBatch.out("HOLO built for %s (%s): %d copies of its meshes in %d us; height %.1f, centre %s" % [m.name, m.style, _cp.size(), Time.get_ticks_usec() - t0, _height, _centre])


## A mesh worth copying: drawn geometry, not a flame, smoke, a decal, a far LOD or a shadow proxy; not
## skinned (the copy has no skeleton).
static func _usable(mi: MeshInstance3D) -> bool:
	var mesh := mi.mesh
	if mesh == null or mi.skin != null or mesh is QuadMesh or mesh is PlaneMesh:
		return false
	if mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY or mi.visibility_range_begin > 0.0:
		return false
	var mo := mi.material_override
	if mo is ShaderMaterial and (mo as ShaderMaterial).shader != null and (String((mo as ShaderMaterial).shader.resource_path).contains("flame") or String((mo as ShaderMaterial).shader.resource_path).contains("heat_haze")):  # (HEAT HAZE: the plumes' shimmer, HeatHaze)
		return false
	if mo is BaseMaterial3D and ((mo as BaseMaterial3D).billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED or (mo as BaseMaterial3D).blend_mode == BaseMaterial3D.BLEND_MODE_ADD):
		return false
	return true


static func _chain_visible(chain: Array) -> bool:
	for a in chain:
		if not (a as Node3D).visible:
			return false
	return true


## The copies take the real machine's pose (relative to its hips) and visibility; a lost part's stay as they were.
func _pose() -> void:
	var m := _model
	if m == null or not is_instance_valid(m):
		return
	var hips_inv: Transform3D = m.hips.global_transform.affine_inverse() if m.hips else m.global_transform.affine_inverse()
	_vis_n += 1
	var check := _vis_n % 3 == 0  # (what's shown changes seldom: the chains are walked every third tick)
	for i in _cp.size():
		var part := _cpart[i]
		var c := _cp[i]
		if int(_band.get(part, 0)) >= 3:
			c.visible = _was_vis[i] == 1
			continue
		var src := _src[i]
		if check:
			var vis := is_instance_valid(src) and _chain_visible(_chain[i])
			c.visible = vis
			_was_vis[i] = 1 if vis else 0
		if c.visible and is_instance_valid(src):
			c.transform = hips_inv * src.global_transform


# --- Damage ------------------------------------------------------------------------------------

func _ratio(p: PilotMech, part: String) -> float:
	return p.part_ratio(part)


static func band_of(part: String, v: float) -> int:
	if v <= 0.0:
		return 3
	if part.ends_with("_pintle") and v < PilotMech.PINTLE_JAM:
		return 2  # (jammed)
	return 2 if v < CRITICAL else (1 if v < DAMAGED else 0)


## Built in the load's warm-up (main_prof._warmup), not on its first frame on screen (~20 ms at every sortie's start, perf
## 2026-11-20); _process builds again only if the machine changes.
func prebuild(p: PilotMech, m: MechModel) -> void:
	if not _on or p == null or m == null or not is_instance_valid(m) or m == _built_for:
		return
	_build(m)
	if not _cp.is_empty():
		_seed(p)


func _seed(p: PilotMech) -> void:
	for pn in PARTS:
		var v := _ratio(p, pn)
		_last[pn] = v
		_band[pn] = band_of(pn, v) if v >= 0.0 else -1
		_drop[pn] = [0.0, 0.0]
	pop = {}
	_pending = {}
	_push_materials(true)


func _watch(p: PilotMech, dt: float) -> void:
	var best := {}
	for pn: String in PARTS:
		var v := _ratio(p, pn)
		if v < 0.0:
			_band[pn] = -1  # (not fitted)
			continue
		var was := float(_last.get(pn, v))
		var bw := int(_band.get(pn, 0))
		var b := band_of(pn, v)
		var d: Array = _drop[pn]
		d[1] = float(d[1]) + dt
		if float(d[1]) > HIT_WINDOW:
			d[0] = 0.0
		if v < was - 0.0005:
			if float(d[0]) <= 0.0:
				d[1] = 0.0
			d[0] = float(d[0]) + (was - v)
		var sev := 0
		if b > bw and bw >= 0:
			sev = b  # (into a worse band: 1 damaged, 2 critical, 3 lost)
		elif float(d[0]) >= BIG_HIT and b < 3:
			sev = 1
		if sev > 0:
			d[0] = 0.0
			if best.is_empty() or sev > int(best["sev"]) or (sev == int(best["sev"]) and was - v > float(best["drop"])):
				best = {"part": pn, "sev": sev, "v": v, "drop": was - v}
		_last[pn] = v
		_band[pn] = b
	if not best.is_empty():
		_offer(best)
	# THE UNITS STALLED (the Developer 2026-11-16: an "engine stall" warning, "a pop up flash from the damage read out hologram, not
	# too obtrusive"): overheated, a call-out off the back (the jump units) like a hit's, the units at 60% and boost / the dash locked
	# till they're cold.
	if p.overheated and not _was_over:
		_offer({"part": "back", "sev": 1, "v": 1.0, "text": "UNITS STALLED  OVERHEAT", "kanji": "過熱", "col": RED})
	_was_over = p.overheated
	if not pop.is_empty():
		pop["t"] = float(pop["t"]) + dt
		if float(pop["t"]) >= POP_LEN:
			pop = {}
	if not _pending.is_empty():
		_pending_age += dt
		if _pending_age > STALE:
			_pending = {}
		elif pop.is_empty():
			_start(_pending)
			_pending = {}
	_push_materials(false)


## A new hit worth a call-out: shown now if nothing is, or it's worse, or the one up has had its say;
## else it waits (the worst waiting wins).
func _offer(e: Dictionary) -> void:
	# (the waiting one is re-read from the part's state when it's shown)
	if pop.is_empty() or int(e["sev"]) > int(pop["sev"]) or (String(e["part"]) == String(pop["part"]) and int(e["sev"]) >= int(pop["sev"])) \
			or (float(pop["t"]) > POP_LEN - POP_OUT and int(e["sev"]) >= int(pop["sev"])):
		_start(e)
	elif _pending.is_empty() or int(e["sev"]) >= int(_pending["sev"]):
		_pending = e
		_pending_age = 0.0


func _start(e: Dictionary) -> void:
	var pn := String(e["part"])
	if e.has("text"):  # (a call-out of its own, not a part's damage: the overheat's)
		pop = {"part": pn, "sev": int(e["sev"]), "text": String(e["text"]), "kanji": String(e["kanji"]), "col": e["col"], "t": 0.0, "at": _part_point(pn), "head": "JUMP UNITS"}
		pops_shown.append(String(e["text"]))
		return
	var v := float(_last.get(pn, e["v"]))
	var b := band_of(pn, v)
	var lab := String(LABEL[pn])
	var text := ""
	var kanji := ""
	var col := AMBER
	if b >= 3:
		text = "%s LOST" % lab
		kanji = "喪失"
		col = RED
	elif pn.ends_with("_pintle") and v < PilotMech.PINTLE_JAM:
		text = "%s JAMMED" % lab
		kanji = "故障"
		col = RED
	elif b == 2:
		text = "%s CRITICAL  %d%%" % [lab, roundi(v * 100.0)]
		kanji = "大破"
		col = RED
	else:
		text = "%s  %d%%" % [lab, roundi(v * 100.0)]
		kanji = "被弾"
		col = AMBER if b >= 1 else CYAN
	var was_t := 0.0
	if not pop.is_empty() and String(pop["part"]) == pn:
		was_t = minf(float(pop["t"]), POP_IN)  # (the same part again: no second swing in)
	pop = {"part": pn, "sev": int(e["sev"]), "text": text, "kanji": kanji, "col": col, "t": was_t, "at": _part_point(pn)}
	pops_shown.append(text)
	if _test:
		LogBatch.out("HOLO call-out: %s (severity %d)" % [text, int(e["sev"])])


## The part's middle in hologram space (where the camera looks and the leader line ends).
func _part_point(pn: String) -> Vector3:
	var mp := String(MODEL_PART.get(pn, pn))
	var sum := Vector3.ZERO
	var n := 0
	for i in _cp.size():
		if _cpart[i] == mp and (_cp[i].visible or _was_vis[i] == 1):
			var c := _cp[i]
			sum += (_body.transform * c.transform) * c.mesh.get_aabb().get_center()
			n += 1
	if n == 0:
		return _centre
	var at := sum / n
	if pn == "back":
		at.z += 1.0  # (behind the chest)
	return at


## The parts' materials to their bands (only when one changes); the call-out's part pulses.
func _push_materials(force: bool) -> void:
	var tor := mini(maxi(int(_band.get("torso", 0)), int(_band.get("back", 0))), 2)  # (the back plate gone: the hull red, still there)
	var pp := String(MODEL_PART.get(String(pop.get("part", "")), String(pop.get("part", ""))))
	var pulse := 0.0
	if not pop.is_empty() and float(pop["t"]) < POP_LEN - POP_OUT:
		pulse = 0.5 + 0.5 * cos(float(pop["t"]) * TAU * 2.2)
	for pn: String in _mats:
		var b := int(_band.get(pn, 0)) if pn != "torso" else tor
		var fl := pulse if pn == pp else 0.0
		var st: Array = _shown_state[pn]
		if not force and int(st[0]) == b and absf(float(st[1]) - fl) < 0.02:
			continue
		st[0] = b
		st[1] = fl
		var mats: Array = _mats[pn]
		var s: ShaderMaterial = mats[0]
		var g: ShaderMaterial = mats[1]
		_diagram_dirty = true
		var col: Color = (HudLore.INK if lore else HOLO_CYAN) if b <= 0 else (HOLO_AMBER if b == 1 else HOLO_RED)
		s.set_shader_parameter("tint", col)
		s.set_shader_parameter("flash", fl)
		s.set_shader_parameter("flicker", 0.35 if b == 2 else 0.0)
		g.set_shader_parameter("flash", fl)
		g.set_shader_parameter("flicker", 0.25)
		var lost := b >= 3
		for i in _cp.size():
			if _cpart[i] == pn:
				_cp[i].material_override = g if lost else s


# --- Motion and drawing ------------------------------------------------------------------------

func _ease(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


func _animate(dt: float) -> void:
	_cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	var idle := SWAY_DEG * sin(_t * TAU / SWAY_PERIOD)
	var k := 0.0
	var aim := idle
	var look_at := _centre
	if not pop.is_empty():
		var pt := float(pop["t"])
		k = _ease(pt / POP_IN) * (1.0 - _ease((pt - (POP_LEN - POP_OUT)) / POP_OUT))
		aim = float(YAW.get(String(pop["part"]), 0.0))
		look_at = pop["at"]
	_yaw = idle + wrapf(aim - idle, -180.0, 180.0) * k  # (the shorter way round)
	_zoom = k
	_turn.rotation.y = deg_to_rad(_yaw)
	var look := _centre.lerp(_turn.transform * look_at, k)
	_look = look
	var dist := lerpf(_dist, _dist * ZOOM_IN, k)
	var el := deg_to_rad(ELEV_DEG)
	_cam.position = look + Vector3(0, sin(el), -cos(el)) * dist
	_cam.look_at(look, Vector3.UP)



func _draw() -> void:
	if _vp == null or _cp.is_empty():
		return
	var vr := _view_rect()
	# A faint grid floor line and the frame's corner ticks (the panel itself: hud.gd _damage).
	if lore:
		draw_texture_rect(_vp.get_texture(), vr, false, Color(1, 1, 1, 0.91))
		var title := _plate
		var ink := HudLore.INK
		if not pop.is_empty():
			title = String(pop["text"])
			ink = pop["col"]
		elif hud.p.downed:
			title = "MACHINE DOWN"
			ink = RED
		elif hud.p.jump_lost or hud.p.one_jump_lost():
			title = "NO JUMP UNITS" if hud.p.jump_lost else ("L JUMP UNIT LOST" if hud.p.part_ratio("l_jump") <= 0.0 else "R JUMP UNIT LOST")
			ink = RED
		elif hud.p.legless():
			title = "NO LEGS - CAN'T WALK"
			ink = AMBER
		var label_rect := Rect2(vr.position.x, vr.end.y, vr.size.x, 19)
		draw_rect(label_rect, HudLore.FILL)
		draw_string(_font, label_rect.position + Vector2(0, 15), Lang.t(title), HORIZONTAL_ALIGNMENT_CENTER, label_rect.size.x, 14, ink)
		_zone_marks()
		_pop_draw()
		return
	draw_rect(vr, Color(0.0, 0.02, 0.04, 0.5))  # (a darker backing: the hologram reads on bright sand)
	var tex := _vp.get_texture()
	draw_texture_rect(tex, vr, false)
	var c := CYAN_DIM
	var L := 10.0
	for corner in [[vr.position, Vector2(1, 1)], [Vector2(vr.end.x, vr.position.y), Vector2(-1, 1)], [Vector2(vr.position.x, vr.end.y), Vector2(1, -1)], [vr.end, Vector2(-1, -1)]]:
		var o: Vector2 = corner[0]
		var s: Vector2 = corner[1]
		draw_line(o, o + Vector2(L * s.x, 0), c, 1.0)
		draw_line(o, o + Vector2(0, L * s.y), c, 1.0)
	draw_string(_font, vr.position + Vector2(4, 12), Lang.t("DMG"), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, CYAN_DIM)
	_zone_marks()
	_pop_draw()


## The same geometry as the active TSF, without carried items or a second detail panel.
## Keep the last viewport image at rest. Only the turn and damage changes need a new render.
func _diagram_tick(dt: float) -> void:
	var pn := String(pop.get("part", ""))
	var rear := pn == "back" or pn.ends_with("_jump") or pn.ends_with("_pintle")
	var goal := 0.0
	if rear and float(pop.get("t", 0.0)) < POP_LEN - 0.65:
		goal = -1.0 if pn.begins_with("l_") else 1.0
		if _diagram_angle * goal < 0.0:
			goal = -goal  # A second rear hit should not send it through a full revolution.
	var prev := _diagram_angle
	_diagram_angle = move_toward(prev, goal, dt / 0.6)
	# (drawn for a few ticks after a change, not once: the one render as the view changed to this HUD came out as a close-up of
	# the chest, and stayed, in a 1280x720 window with HOLOGRAM on; rendered every frame it was right. Claude 2026-12-14)
	if _diagram_dirty:
		_diagram_redo = 3
	if _diagram_redo <= 0 and prev == _diagram_angle and not _gpu_test:
		return
	_diagram_redo -= 1
	if _restore_pose:
		_restore_pose = false
		_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		for i in _cp.size():
			_cp[i].transform = _reference[i]
			_cp[i].visible = _reference_vis[i] != 0
	_diagram_dirty = false
	_turn.rotation.y = signf(_diagram_angle) * _ease(absf(_diagram_angle)) * PI
	_cam.size = _diagram_span
	var aim := _turn.transform * _diagram_centre
	_cam.position = aim + Vector3(0, 0, -_dist)
	_cam.look_at(aim, Vector3.UP)
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if _gpu_test else SubViewport.UPDATE_ONCE


func _pop_draw() -> void:
	var vr := _view_rect()
	if pop.is_empty():
		return
	var pt := float(pop["t"])
	var a := clampf(pt / 0.12, 0.0, 1.0) * clampf((POP_LEN - pt) / 0.3, 0.0, 1.0)
	if a <= 0.0:
		return
	# The zone report (the Developer 2026-11-18: "a red box type popup on the TSF damage hologram to indicate damage and
	# severity", "a zone damage report on the hologram", "something immersive not just a text box"; no "L LEG 73%"):
	# a lock-on box snaps in from wide onto the struck zone, hatched and flickering inside, its severity in the
	# box itself - amber brackets for a hit, red and blinking for critical, crossed out for lost - with three
	# severity pips under it and the zone's tag (kanji) on its corner.
	var col: Color = pop["col"]
	var sev := _sev_level()
	var r := _part_rect(String(pop["part"]))
	var snap := 1.0 - _ease(clampf(pt / 0.22, 0.0, 1.0))
	r = r.grow(4.0 + 26.0 * snap)
	if lore:
		r = r.intersection(vr.grow(-5.0))
		if not r.has_area():
			return
	var hot := sev >= 2 and fmod(pt, 0.3) < 0.15
	var lc := Color(Color.WHITE if pt < 0.08 else col, a * (0.55 if hot else 1.0))
	# the hatch: diagonal scan lines inside the zone, sweeping
	if snap < 0.5:
		var step := 5.0
		var off := fmod(pt * 30.0, step)
		var hc := Color(col, (0.16 + 0.1 * float(sev)) * a * (0.5 if hot else 1.0))
		var k := -r.size.y + off
		while k < r.size.x:
			var p0 := Vector2(r.position.x + maxf(k, 0.0), r.position.y + maxf(-k, 0.0))
			var run := minf(r.size.x - maxf(k, 0.0), r.size.y - maxf(-k, 0.0))
			if run > 0.0:
				draw_line(p0, p0 + Vector2(run, run), hc, 1.0)
			k += step
		draw_rect(r, Color(col, 0.08 * a))
	# the brackets (thicker the worse it is)
	var th := 1.5 + 0.5 * float(sev)
	var bl := clampf(minf(r.size.x, r.size.y) * 0.3, 5.0, 14.0)
	for corner in [[r.position, Vector2(1, 1)], [Vector2(r.end.x, r.position.y), Vector2(-1, 1)], [Vector2(r.position.x, r.end.y), Vector2(1, -1)], [r.end, Vector2(-1, -1)]]:
		var o: Vector2 = corner[0]
		var s2: Vector2 = corner[1]
		draw_line(o, o + Vector2(bl * s2.x, 0), lc, th)
		draw_line(o, o + Vector2(0, bl * s2.y), lc, th)
	if sev >= 3 and snap < 0.2:  # lost: crossed out
		draw_line(r.position, r.end, lc, 1.5)
		draw_line(Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y), lc, 1.5)
	_zone_view(a, col, sev, hot, r)
	if snap > 0.05:
		return
	# the tag on its top-left corner: the kanji (被弾 hit, 大破 critical, 喪失 lost, 故障 jammed)
	var tag := String(pop["kanji"])
	var tw := _font.get_string_size(Lang.t(tag), HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 6.0
	var tr := Rect2(Vector2(r.position.x, r.position.y - 13.0), Vector2(tw, 12.0))
	draw_rect(tr, Color(col, 0.85 * a))
	draw_string(_font, tr.position + Vector2(3, 10), Lang.t(tag), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.02, 0.03, 0.05, a))
	# three severity pips under it
	for q in 3:
		var pr := Rect2(Vector2(r.position.x + q * 7.0, r.end.y + 3.0), Vector2(5, 3))
		draw_rect(pr, Color(col, a) if q < sev else Color(col, 0.2 * a))


## The call-out's severity, 1 hit .. 3 lost.
func _sev_level() -> int:
	var k := String(pop["kanji"])
	return 3 if k == "喪失" else (2 if k == "大破" or k == "故障" else 1)


## Faint standing marks on the zones already critical or lost (corner ticks, red), between call-outs.
func _zone_marks() -> void:
	var blink := fmod(_t, 1.2) < 0.6
	for pn in PARTS:
		if pn == "back" or not _band.has(pn) or int(_band[pn]) < 2:
			continue
		if not pop.is_empty() and String(pop["part"]) == pn:
			continue
		var r := _part_rect(pn).grow(2.0)
		var c := Color(GHOST if int(_band[pn]) >= 3 else RED, 0.55 if blink or int(_band[pn]) >= 3 else 0.3)
		for corner in [[r.position, Vector2(1, 1)], [r.end, Vector2(-1, -1)]]:
			var o: Vector2 = corner[0]
			var s2: Vector2 = corner[1]
			draw_line(o, o + Vector2(5.0 * s2.x, 0), c, 1.0)
			draw_line(o, o + Vector2(0, 5.0 * s2.y), c, 1.0)


static func carried_hit(chain: Array, carried: Dictionary) -> bool:
	for n in chain:
		if carried.has(n):
			return true
	return false


## The zone view's box: out to the left of the panel (slid out by `out` 0..1).
func _zone_rect(out: float) -> Rect2:
	var pr := panel_rect(hud.size.x, hud.size.y)
	var x := lerpf(pr.position.x, pr.position.x - ZONE_GAP - ZONE_BOX.x, out)
	return Rect2(Vector2(x, pr.end.y - ZONE_BOX.y - NOTE_H), ZONE_BOX)


## The zone view's camera: round the struck part, framing it, turning.
func _zone_cam() -> void:
	var pn := String(pop["part"])
	var mp := String(MODEL_PART.get(pn, pn))
	_icam.cull_mask = 1 << (1 + PARTS.find(mp))
	var bb := AABB()
	var first := true
	for i in _cp.size():
		if _cpart[i] != mp or _held[i] == 1 or not (_cp[i].visible or _was_vis[i] == 1):
			continue
		var b: AABB = (_turn.transform * _body.transform * _cp[i].transform) * _cp[i].mesh.get_aabb()
		bb = b if first else bb.merge(b)
		first = false
	if first:
		return
	var c := bb.get_center()
	var r := maxf(bb.size.length() * 0.5, 1.0)
	var d := r / tan(deg_to_rad(ZONE_FOV * 0.5)) * 1.05
	var a := deg_to_rad(float(YAW.get(pn, 0.0)) + 180.0 + float(pop["t"]) * ZONE_SPIN)
	_icam.position = c + Vector3(sin(a), 0.35, cos(a)).normalized() * d
	_icam.look_at(c, Vector3.UP)


## The zone view: the box, its frame, the scan, the tag and the severity, the lead to the hologram's brackets.
func _zone_view(a: float, col: Color, sev: int, hot: bool, br: Rect2) -> void:
	if lore:
		return  # (the Lore panel turns in place)
	var pt := float(pop["t"])
	var out := _ease(clampf(pt / 0.3, 0.0, 1.0)) * (1.0 - _ease((pt - (POP_LEN - 0.35)) / 0.35))
	if out <= 0.02:
		return
	var zr := _zone_rect(out)
	var za := a * clampf(out * 1.6, 0.0, 1.0)
	draw_rect(zr, Color(0.0, 0.02, 0.04, 0.72 * za))
	draw_rect(zr.grow(-1.0), Color(col, 0.07 * za))
	draw_texture_rect(_ivp.get_texture(), zr, false, Color(1, 1, 1, za))
	var y := zr.position.y + fmod(pt * 40.0, 3.0)  # (scan lines, drifting)
	while y < zr.end.y:
		draw_line(Vector2(zr.position.x, y), Vector2(zr.end.x, y), Color(col, 0.06 * za), 1.0)
		y += 3.0
	var sw := zr.position.y + fmod(pt * 0.8, 1.0) * zr.size.y  # (a brighter sweep)
	draw_line(Vector2(zr.position.x, sw), Vector2(zr.end.x, sw), Color(col, 0.3 * za), 1.0)
	var fc := Color(col, za * (0.5 if hot else 0.95))
	draw_rect(zr, Color(col, 0.35 * za), false, 1.0)
	var bl := 16.0
	for corner in [[zr.position, Vector2(1, 1)], [Vector2(zr.end.x, zr.position.y), Vector2(-1, 1)], [Vector2(zr.position.x, zr.end.y), Vector2(1, -1)], [zr.end, Vector2(-1, -1)]]:
		var o: Vector2 = corner[0]
		var s2: Vector2 = corner[1]
		draw_line(o, o + Vector2(bl * s2.x, 0), fc, 2.0 + 0.5 * float(sev))
		draw_line(o, o + Vector2(0, bl * s2.y), fc, 2.0 + 0.5 * float(sev))
	if sev >= 3:
		draw_line(zr.position + Vector2(10, 10), zr.end - Vector2(10, 10), Color(col, 0.5 * za), 1.5)
		draw_line(Vector2(zr.end.x - 10, zr.position.y + 10), Vector2(zr.position.x + 10, zr.end.y - 10), Color(col, 0.5 * za), 1.5)
	# the tag: the kanji on its colour, the zone's name beside it
	var tag := String(pop["kanji"])
	var tw := _font.get_string_size(Lang.t(tag), HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 8.0
	var tr := Rect2(zr.position + Vector2(0, -15), Vector2(tw, 14))
	draw_rect(tr, Color(col, 0.9 * za))
	draw_string(_font, tr.position + Vector2(4, 11), Lang.t(tag), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.02, 0.03, 0.05, za))
	draw_string(_font, tr.position + Vector2(tw + 5, 11), Lang.t(String(LABEL.get(String(pop["part"]), ""))), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(col, 0.9 * za))
	for q in 3:  # the severity
		draw_rect(Rect2(Vector2(zr.end.x - 32.0 + q * 10.0, zr.end.y - 9.0), Vector2(8, 4)), Color(col, za) if q < sev else Color(col, 0.2 * za))
	# the lead: from the box's right edge to the zone's brackets on the hologram
	if out > 0.9:
		var p0 := Vector2(zr.end.x, zr.position.y + zr.size.y * 0.5)
		var p1 := Vector2(br.position.x, br.get_center().y)
		draw_line(p0, Vector2(p0.x + 6.0, p0.y), Color(col, 0.7 * za), 1.0)
		draw_line(Vector2(p0.x + 6.0, p0.y), p1, Color(col, 0.5 * za), 1.0)
		draw_circle(p1, 2.0, Color(col, 0.8 * za))


## A part's box on the panel: its meshes' corners projected through the hologram's camera.
func _part_rect(pn: String) -> Rect2:
	var vr := _view_rect()
	var mp := String(MODEL_PART.get(pn, pn))
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	var sc := vr.size / Vector2(_vp.size)
	for i in _cp.size():
		if _cpart[i] != mp or _held[i] == 1 or not (_cp[i].visible or _was_vis[i] == 1):
			continue
		var c := _cp[i]
		var xf: Transform3D = _turn.transform * _body.transform * c.transform
		var bb := c.mesh.get_aabb()
		for n in 8:
			var sp := _cam.unproject_position(xf * bb.get_endpoint(n))
			lo = lo.min(sp)
			hi = hi.max(sp)
	if lo.x == INF:
		var sp := vr.position + _cam.unproject_position(_turn.transform * _part_point(pn)) * sc
		return Rect2(sp - Vector2(10, 10), Vector2(20, 20))
	var r := Rect2(vr.position + lo * sc, (hi - lo) * sc)
	r = r.grow_individual(maxf(0.0, (8.0 - r.size.x) * 0.5), maxf(0.0, (8.0 - r.size.y) * 0.5), maxf(0.0, (8.0 - r.size.x) * 0.5), maxf(0.0, (8.0 - r.size.y) * 0.5))
	return r.intersection(vr.grow(-2.0)) if r.intersects(vr) else r
