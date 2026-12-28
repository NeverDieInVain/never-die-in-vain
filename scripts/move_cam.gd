class_name MoveCam
extends Node
## THE MOVE CAM (the Developer 2026-11-12: "when doing the blender and other moves, display a camera feed
## center bottom of players vision which uses a camera in a 3rd person zoomed out, showing the player the
## move they just did/are doing but still keeping them in the cockpit"): while the machine is in a sword
## move (any SwordCqb act but the guard: cuts, spins, the drill and buzzsaw, draws), a small feed bottom
## centre of the view shows it from outside, zoomed out straight behind, turned with the hull
## (not the spin), held HOLD s after the move ends, then faded out.
##
## The player's own machine isn't drawn in the cockpit (the head sensor is inside it): while the feed is
## up its meshes go on OWN_LAYER, which this camera and the chase camera see and the sensors don't, and
## they cast no shadow (put back after). HatchCam's EXT CAM has the machine when it's up: no feed then.
## Perf: 384x216, rendered every other frame, nothing at all while it's down; off on POTATO and with
## --nomovecam.

const OWN_LAYER := 1 << 18  # render layer 19 (20 is AnimeLook's and HatchCam's)
const RES := Vector2i(384, 216)
const HOLD := 3.0  # s the feed stays after the move (the Developer 2026-11-15: "make the third person cam that plays for an attack last longer"; was 1.2)
const FADE_IN := 0.15
const FADE_OUT := 0.35
const BACK := Vector3(0.0, 6.0, 34.0)  # the camera from the machine, the hull's frame (right, up, back): straight behind (the Developer 2026-11-15: "positioned directly rear of the TSF rather than one side"; was 16 m right; "sat a bit lower": 6 m up, was 11)
const LOOK_UP := 7.0  # m above the feet it looks at
const IDLE_ACTS := ["", "ready", "guard"]

var m  # main.gd
var vp: SubViewport
var cam: Camera3D
var _tex: TextureRect
var _over: Control
var _a := 0.0  # the feed's fade
var _hold := 0.0
var _on := false  # the machine on OWN_LAYER
var _shadows := {}  # instance id -> its cast_shadow, to put back
var _relayer := 0.0
var _frame := 0
var _pos := Vector3.INF
var off := false
var _dbg := "--movecam-log" in OS.get_cmdline_user_args()  # (tests: why the feed is up, once a second)


func setup(main) -> void:
	m = main
	name = "MoveCam"
	process_priority = 61  # after main.gd (and HatchCam) have placed the model
	off = Game.quality == "potato" or "--nomovecam" in OS.get_cmdline_user_args()
	m.chase_cam.cull_mask |= OWN_LAYER
	if not m.cockpit.body:  # (THE TSF'S OWN BODY: the seat sees the machine too)
		m.sensor_cam.cull_mask &= ~OWN_LAYER


const WHILE_DRAWN := true  # (the Developer 2026-11-15: "have it on permanently when a sword is out (for now)": up the whole time a sword's drawn)


func _moving(mdl: MechModel) -> bool:
	# (A HAND-CARRIED sword, the hangar's fit, is "drawn" from the launch to the end, so the feed never went away: a player
	# 2026-12-15, a Type-79 in the left hand and a rifle in the right, "not sure why he has an exterior cam". For those the
	# feed is up for the moves only, as it first was; a sword drawn off its pylon keeps it up while it's out.)
	if WHILE_DRAWN and mdl.hand_sword == 0 and (mdl.sword_held or mdl.sword2_held or (m.sword != null and m.sword.drawn)):
		return true
	return not (mdl.sword_act in IDLE_ACTS) or (mdl.sword2_held and not (mdl.sword2_act in IDLE_ACTS))


func _process(dt: float) -> void:
	if off or m.player == null or not is_instance_valid(m.player_model):
		return
	var mdl: MechModel = m.player_model
	var p: PilotMech = m.player
	var hatch_up: bool = HatchCam.inst != null and HatchCam.inst.active
	var cockpit: bool = not (m.chase or m._outside or m.cinema) and p.phase == "mech" and p.alive and not hatch_up and Game.sword_cam  # (the player's own switch: the Developer 2026-12-15, "toggle external camera off when wielding sword")
	if cockpit and _moving(mdl):
		if _dbg and Engine.get_process_frames() % 60 == 0:
			LogBatch.out("MOVECAM up: act '%s' act2 '%s' held %s held2 %s drawn %s hand_sword %d" % [mdl.sword_act, mdl.sword2_act, mdl.sword_held, mdl.sword2_held, m.sword != null and m.sword.drawn, mdl.hand_sword])
		_hold = HOLD
	else:
		_hold = maxf(_hold - dt, 0.0)
	var want := cockpit and _hold > 0.0
	_a = move_toward(_a, 1.0 if want else 0.0, dt / (FADE_IN if want else FADE_OUT))
	if _a <= 0.0 or not cockpit:
		_a = 0.0 if not cockpit else _a
		if vp != null and _tex.visible:
			_tex.visible = false
			_over.visible = false
			vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		if _on:
			_own(mdl, false)
		_pos = Vector3.INF
		return
	if vp == null:
		_open()
	if not _on:
		_own(mdl, true)
	_relayer -= dt
	var fresh := false  # (a sword just in the hand is a new mesh on layer 1: the seat saw it beside the cockpit's own till the next look)
	for sn in [mdl.sword_node(), mdl.sword2_node()]:
		fresh = fresh or (sn != null and (sn as VisualInstance3D).layers == 1)
	if _relayer <= 0.0 or fresh:
		_relayer = 0.25
		_set_layers(mdl, OWN_LAYER)
		_shadow(mdl, true)
	mdl.visible = true  # (main.gd's view switches set it from the view: keep it for this camera)
	var rb: Basis = p.render_basis()
	var fw := Vector3(-rb.z.x, 0.0, -rb.z.z)
	var hb := Basis(Vector3.UP, atan2(-fw.x, -fw.z)) if fw.length() > 0.01 else Basis.IDENTITY
	var feet: Vector3 = mdl.global_position
	var at := feet + Vector3(0, LOOK_UP, 0)
	var want_pos := feet + hb * BACK
	_pos = want_pos if _pos == Vector3.INF else _pos.lerp(want_pos, 1.0 - exp(-dt * 8.0))
	cam.global_transform = Transform3D(Basis.looking_at(at - _pos, Vector3.UP), _pos)
	_frame += 1
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE if _frame % 2 == 0 else SubViewport.UPDATE_DISABLED
	var show: bool = m.hud.visible
	_tex.visible = show
	_over.visible = show
	_tex.modulate.a = _a
	_over.modulate.a = _a
	var r := rect()
	_tex.position = r.position
	_tex.size = r.size
	UiScale.fit(vp, r.size, RES)
	_over.queue_redraw()


func _open() -> void:
	vp = SubViewport.new()
	vp.world_3d = m.world_vp.find_world_3d()
	vp.size = RES
	vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	vp.positional_shadow_atlas_size = 0
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(vp)
	cam = Camera3D.new()
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cam.near = 0.5
	cam.far = 900.0
	cam.fov = 50.0
	cam.cull_mask = (m.sensor_cam.cull_mask & ~2) | OWN_LAYER | Cockpit.HEAD_LAYER  # (no first-person arms)
	vp.add_child(cam)
	cam.current = true
	_tex = TextureRect.new()
	_tex.texture = vp.get_texture()
	_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_tex.stretch_mode = TextureRect.STRETCH_SCALE
	_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over = Control.new()
	_over.set_anchors_preset(Control.PRESET_FULL_RECT)
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over.draw.connect(_draw_over)
	m.hud.get_parent().add_child(_tex)
	m.hud.get_parent().add_child(_over)


## Bottom centre, 16:9, on the view's bottom edge (the Developer 2026-11-16: "move the swords retinal camera down
## further so its at the bottom of the players view"; was 86% down).
const EDGE := 6.0  # px from the bottom
func rect() -> Rect2:
	var sz: Vector2 = m.hud.size
	var w := clampf(sz.x * 0.24, 240.0, 520.0)
	var h := w * 9.0 / 16.0
	return Rect2(Vector2((sz.x - w) * 0.5, sz.y - EDGE - h), Vector2(w, h))


func _draw_over() -> void:
	var r := rect()
	var col := Color(0.55, 0.95, 0.65)
	_over.draw_rect(r.grow(2.0), Color(0, 0, 0, 0.6), false, 3.0)
	_over.draw_rect(r, col, false, 1.5)
	var fs := clampi(int(r.size.x / 26.0), 10, 15)
	_over.draw_rect(Rect2(r.position + Vector2(0, -fs - 6), Vector2(fs * 6.5, fs + 6)), Color(0, 0, 0, 0.65))
	_over.draw_string(Game.font, r.position + Vector2(5, -4), Lang.t("EXT CAM"), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


## The machine on OWN_LAYER without shadows (on), or back on layer 1 with its shadows and its view's
## visibility (off).
func _own(mdl: MechModel, on: bool) -> void:
	_on = on
	_set_layers(mdl, OWN_LAYER if on else 1)
	_shadow(mdl, on)
	if not on:
		_shadows.clear()
		mdl.visible = m.chase or m._outside or m.cinema or m.player.phase != "mech" or m.cockpit.body


func _shadow(n: Node, on: bool) -> void:
	if n is GeometryInstance3D:
		var g := n as GeometryInstance3D
		var id := g.get_instance_id()
		if on and not _shadows.has(id):
			_shadows[id] = g.cast_shadow
			g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif not on and _shadows.has(id):
			g.cast_shadow = _shadows[id]
	for c in n.get_children():
		_shadow(c, on)


static func _set_layers(n: Node, layer: int) -> void:
	if n is VisualInstance3D:
		var vi := n as VisualInstance3D
		if vi.layers == 1 or vi.layers == OWN_LAYER:
			vi.layers = layer
	for c in n.get_children():
		_set_layers(c, layer)
