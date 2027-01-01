class_name Hud
extends Control
## The pilot's projected HUD (cyan, red for danger), drawn over the cockpit.

const HudObjectives := preload("res://scripts/hud_objectives.gd")
const CYAN := Color(0.45, 0.85, 1.0)
const CYAN_DIM := Color(0.45, 0.85, 1.0, 0.45)
const RED := Color(1.0, 0.18, 0.15)
const AMBER := Color(1.0, 0.68, 0.2)
const IFF_GREEN := Color(0.3, 1.0, 0.72)  # the reticle with a friendly in the line of fire
const PANEL := Color(0.02, 0.06, 0.1, 0.62)

var p: PilotMech
var lasers: LaserNet
var radio: Radio
var cockpit: Cockpit
var weapons: Weapons
var waypoint := Vector3.ZERO
var waypoint_hidden := false  # (a beat's "no_mark": nothing on the view or the radar; the story still uses the place)
## What kind of place the waypoint is (set_marker): "route" (a place on the way: the plain
## diamond), "spot" (go there and stop / land: a hologram column and reticle, ON SPOT), "near"
## (stay within marker_r: a boundary ring, IN POSITION / RETURN TO AREA). The holograms:
## scripts/waypoint_marker.gd (main.gd gives it to the HUD as `marker`).
var marker_kind := "route"
var marker_r := 0.0
var marker_unit := false  # near: the ring is round a unit (the flight), and follows it
var marker_label := ""
var marker_goal := false  # near: THE GOAL MARK (set_goal): it stays up inside the area, over the place
var marker_up := 0.0  # m over its ground the goal mark stands
var marker_goal_at := Vector2.INF  # (x, z) it stands over, when that isn't the waypoint itself (an arch behind it)
var marker: WaypointMarker
var flight_plan: FlightPlan  # the briefed route (main.gd; story.gd feeds it): the world ribbon, the minimap line, the waypoint names
var ceil_holo: CeilingHolo  # the laser ceiling sheet (main.gd): its samples tint the minimap while it shows
var world_cam: Camera3D  # the chase / outside camera (main.gd): the waypoint is projected through it when it's live
var _mk_wait := ""  # a designation line (designate()): the marker shows when it goes out on the radio
var _mk_wait_t := 0.0
var _mk_flash := 0.0  # "MARKER DESIGNATED"
var _mk_on := false  # spot: on it / near: inside (this frame)
## near: has the pilot been inside this area yet? Until then the chip reads TO <area> (on the way there), not
## RETURN TO AREA: a withdrawal 12 km from the hold it ends at read "RETURN TO AREA 12.3 km" all the way (2026-10-19).
var _mk_been_in := false
var _mk_area := Vector3.INF
var _mk_d := 0.0  # m to the marker (flat)
var _tri := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
var intercept := -1.0  # seconds to contact, <0 hidden
var white := 0.0
var reset_in := 0.0
var after_funeral := false  # the funeral's over, the debrief a moment off: black, not SIGNAL LOST again (Story.funeral_done)
var hold_return := false  # a story's epilogue is still to play (FIREFLIES: the funeral): no "R: return to base" (Story)
var kills := 0
var show_controls := false  # F1: the controls card (scripts/controls_card.gd)
var card: ControlsCard
var board_hint := ""  # on foot beside your own TSF: the G prompt (Embark sets it)
var car_hint := ""  # on foot by a car, or driving one: CityTraffic.hint sets it
var ride_hint := ""  # on foot, a vehicle coming or being ridden: GroundRide sets it
var pod_hint := ""  # in the machine by a landed pod: the hold-I pickup (PodPickup.tick sets it)
var pod_hint_a := 1.0  # (and how faded it is)
var g_felt := 1.0  # smoothed G load on the pilot (the readout by the speed)
var results: Array = []  # the debrief rows; non-empty = mission over
var reward_area := Vector2.ZERO  # space for the debrief rewards at bottom right
var other_rows: Array = []  # THE OTHER FLIGHT's debrief block ([slot, label, name, alive, kills, dmg, fate]; main_debrief.gd _other_flight_rows), host / solo only
var promotions := {}  # the debrief's PILOT CLASS promotions: slot -> class (main.gd _class_promotions)
## Dead in co-op, riding in a living pilot's cockpit (scripts/spectate.gd): {cs, slot, n, of, human, host}
## ({} = not spectating) and the puppet with their pose, speed and damage.
var spectating := {}
var spec_p: PilotMech = null
var other_humans_flying := false  # (main, while I'm dead) another human still flies this sortie
var aa := {}  # a sortie's after-action board after your death (scripts/after_action.gd): {rows: [[slot, name, status, colour]], t0}
var aa_rev := 0
var mission_time := 0.0
var _fade := 0.0
## Simulator missions (training): an objective line with the key to press, and their own wording.
var sim := false
var objective := ""
var objective_key := ""
var objective_key_cut := ""  # (a piece of the key line not drawn for now: StorySortie, NO INSTANT SKIP AFTER AN ABORT)
var objective_note := ""
var op_board: Array = []  # (a custom mission's clock and counters, under the objective: [[words, value, hot]], StoryEvents' "show")
var op_objs: Array = []  # (a custom mission's several objectives, StoryObjectives: the rows in the objective box; how they're drawn: HudObjectives)
var op_more := 0  # (active ones past those)
var edge_px := Vector2(-1, -1)  # where the last arrow on the edge (_edge_arrow) has its words: HudObjectives.marks keeps clear
var op_all: Array = []  # (every one so far)
var op_marks: Array = []  # (the active ones with a place)
var op_objs_sig := []
var key_banner_a := 1.0  # its fade (Tutorial.banner: a beat's "keys_hide")
var key_banner := ""  # a training step's keys, big under the reticle (a newline: a second line; story.gd from the beat's "keys")
var objective_title := "SIMULATION  演習  -  OBJECTIVE"
## Operations: the laser counter for the current nest ("" = every Laser-class), and what the
## bomber warning tells you when climbing isn't the answer (get out of the drop zone instead).
var laser_text := ""
var lasers_unknown := false  # a story's Laser-class not yet reported (Story "lasers_secret"): no laser tally, no lock boxes
var lead_pace := ""  # why the flight lead is slower than her leg's pace, if she is (Story._lead_why): under FORMATION LOCKED
var slave_on := false  # a story lead has slaved the player's machine to hers (story.gd _follow)
var slave_text := ""
## A decision that's the player's to make (a modular sortie's human SL at bingo: "BINGO FUEL - O: CALL
## RTB", scripts/story_sortie.gd): a blinking amber banner over the reticle while it's set.
var prompt_text := ""
## The mission status on the debrief (scripts/mission_status.gd grade(): title, sub, colour).
var grade := {}
var bomb_go_text := ""
var bomb_safe_text := ""
var debrief_title := "MISSION COMPLETE"
var debrief_sub := "BETA SWARM ELIMINATED   作戦終了"
var debrief_note := ""  # a line under the debrief's table (a story's memorial: FIREFLIES)
var debrief_lines: Array = []  # [[text, colour]]: a rolled sortie's FINAL grade and the payout (main.gd _final_grade / _payout)
## REFUGEE EXTRACTION (scripts/evac.gd): the evacuation as it stands (the EVACUATION panel, top
## centre), a line under it (a repair's progress), and the civilians' ledger on the debrief.
var evac := {}
var evac_note := ""
var debrief_evac := {}
## Friendly places marked on the minimap ({pos: Vector3, label: String, hot: bool}): REFUGEE
## EXTRACTION's ammunition truck (scripts/evac.gd; hot = you're low on rounds: it blinks, named).
var radar_marks: Array = []
## Resupply (scripts/resupply.gd): the reloading frame / canister readout ({title, steps, step, prog,
## note, stock}: the RESUPPLY panel at top centre; {} = none) and its minimap crates.
var supply := {}
var supply_marks: Array = []
var supply_to := Vector3.INF  # the supplies the pilot needs and isn't at yet (Resupply._marks): an edge arrow while they're off screen
## The standing COMMAND POSTs and FARPs of a custom mission ({pos: Vector3, kind: "fcp" | "farp", label}: OpRespawn._mark_posts,
## at the start and as one is lost), on the radar and the tactical map with the MISSION BUILDER's own symbols (PostSym).
var post_marks: Array = []
const PostSym := preload("res://scripts/custom_missions/map_symbols.gd")
## Lines on the minimap ({pts: PackedVector2Array (world x, z), col, w: px, arrow: an arrowhead at the
## last point}): Story Mission 2's objective (scripts/objective_holo.gd: the wave's lane, the red line).
var radar_lines: Array = []
const SUPPLY_GREEN := Color(0.35, 1.0, 0.5)
## A line's "from here, not past here" marks (THE CAPTAIN'S WING's Destroyer-class intercept: the
## StorySortie cue "line_marks"): [{pos: Vector3, label: String, col: "red" | "amber"}], drawn in the
## world (a bracket over the place, its label and range) and on the minimap (joined by a dashed line:
## the way the charge will come).
var line_marks: Array = []
## HAF (High Altitude Flight): a refusal or a change of mode flashed under the heading tape.
var haf_msg := ""
var haf_msg_t := 0.0
var formation: Formation  # formation lock (F): its state chip under the X chip
var target_id := TargetId.new(self)  # the sensor computer's target identification (scripts/target_id.gd)
var tac: TacMap  # Tab, held: the tactical map (scripts/tac_map.gd; main.gd makes it, a child of this)

var latched := 0  # seconds until the automatic new sortie
var t := 0.0
var finished := false
var stats := ""


## Drawn in three CanvasItems so the expensive parts aren't redrawn every frame:
##   this Control: under everything, per frame (G vignette, laser-charge edges);
##   _statics: gauges, roster, radar, text panels, paperdoll, radio box: ~15 Hz (four pieces on
##     staggered frames: STATIC_PARTS), or at once when the radio line or the pilot's state changes;
##   _over: per frame, everything tied to the view (heading tape, reticle, waypoint and laser
##     lock-on markers through cockpit.pilot_cam), the self-destruct pulse, fades and flashes.
const STATIC_DT := 1.0 / 15.0
## EFFECTS & ANIMATION (CPU) sets these (main.gd _apply_quality): POTATO redraws the static layer at ~8 Hz and
## the radio box's typing at most every 1/12 s (the line still types out whole); every other setting as above.
static var static_dt := STATIC_DT
static var radio_gap := 0.0
var _radio_t := -1.0
var _ci: CanvasItem = self  # the layer the helpers are drawing into
var _static: Control  # (the first of _statics)
## The static layer in STATIC_PARTS CanvasItems, one after another in the order it was drawn in (so
## the picture is the same): [everything up to the roster, the radar, the laser box and the radio,
## the paperdoll and the rest]. Each redraws at STATIC_DT on its own phase (a quarter period
## apart), all of them at once when the key changes: the ~1.5 ms a redraw cost lands as four
## ~0.4 ms pieces on different frames instead of one spike (2026-10-13, the 1% lows).
const STATIC_PARTS := 4
var _statics: Array[Control] = []
var _static_fonts: Array[Font] = []
var _static_phase := PackedFloat32Array([0.0, 0.25, 0.5, 0.75])
var _over: Control
## THE RING SIGHT LAYOUT (scripts/hud_fan.gd; Game.gfx "hudstyle"): on, and the third-person camera live. Set each frame.
var fan := false
## THE LORE LAYOUT (scripts/hud_lore.gd; "hudstyle" 2): on the ring sight's places (fan on with it), its own pieces. In the
## cockpit as well as the third-person views (the Developer 2026-12-14: "check the lore accurate HUD works in both first and
## third person"); the ring sight stays third person only.
var lore := false
## ... and from the seat in the TSF body view (Cockpit.body, itself a trial kept out of builds), with "hudstyle" on LORE (the Developer
## 2026-12-14, shown it there: "Yes, use it"). The guns are behind the weapon rows there: HudLore.FILL_SEAT, Comms.
var lore_seat := false
var _row_cap = null  # (an Array while HudLore catches _gun_row's rows instead of drawing them)
var _gx := 0.0  # _gun_row's places: the left gun's x and the step to the right one (_gdx 0: the middle rows')
var _gdx := 0.0
var _col := Vector2.ZERO  # the left column's gauges and chips moved by this (the ring sight layout: under the damage box, top right)
var _static_acc := 0.0
var _static_key := []
var _radio_key := []  # (the radio line and how much of it is shown: redraws the radio's part alone)
var _font_over := Game.own_font()
var dmg_holo: DamageHolo  # the damage box's hologram of your machine and its call-outs (scripts/damage_holo.gd; CLASSIC: the paperdoll)
var mode_fig: ModeFigure  # the little TSF hologram over SPEED (left column): the movement mode at a glance (scripts/mode_figure.gd)


## The flight mode as the pilot reads it (HUD, MFD, feed splash, logs): WALK on the legs (a leg
## jump included), JUMP MODE up on the jump units (Space-Space; X: with the terrain assist,
## shown on the X chip), NOE FLIGHT (Ctrl), HAF.
static func mode_text(p: PilotMech) -> String:
	if p.haf:
		return "HAF"
	if p.noe:
		return "INVERTED" if p.inverted() else "NOE FLIGHT"
	if p.units_cut and not p.grounded:
		return "FREEFALL"  # (C C: the units cut)
	if p.retro_burn:
		return "RETRO-BURN"  # (C again in that fall: relit, burning down)
	if p.hover or (p.jets_lit and not p.grounded):
		return "JUMP MODE"
	return "WALK - SLOW" if p.walk_slow else "WALK"


var _comms: Node  # PILOT COMMS' moving picture (scripts/pilot_comms/comms.gd): null, and its script not loaded, while that's OFF


func _sync_pilot_comms() -> void:
	if Game.pilot_comms == Game.CommsMode.OFF:
		if _comms != null:
			_comms.queue_free()
			_comms = null
	elif _comms == null:
		_comms = load(Game.PILOT_COMMS).new()
		add_child(_comms)
	for layer in _statics:
		layer.queue_redraw()


func _ready() -> void:
	Game.pilot_comms_changed.connect(_sync_pilot_comms)
	_sync_pilot_comms()
	for i in STATIC_PARTS + 1:
		var c := Control.new()
		c.set_anchors_preset(Control.PRESET_FULL_RECT)
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(c)
		if i < STATIC_PARTS:
			_statics.append(c)
			_static_fonts.append(Game.own_font())
			c.draw.connect(_draw_static_timed.bind(i))
		else:
			_over = c
			c.draw.connect(_draw_over_timed)
	_static = _statics[0]
	# The laser box's big type and kanji shaped now, with the mission's load: shaping rasterises each glyph into
	# the font's cache (the fallback CJK font's are the dear ones), so the static layer's first draw only uploads
	# them (perf 2026-10-21: that first draw was 14-19 ms in the sortie's first frames).
	for e in WARM_TEXT:
		_static_fonts[2].get_string_size(Lang.t(String(e[0])), HORIZONTAL_ALIGNMENT_LEFT, -1, int(e[1]))
	for e in D_WARN_WARM:
		_font_over.get_string_size(Lang.t(String(e[0])), HORIZONTAL_ALIGNMENT_LEFT, -1, int(e[1]))  # (DESTROYER CHARGE's type and kanji: the over layer's font)
	PilotPortrait.warm()  # (the radio faces' shader compiled with the load too)
	# The radar's never-changing frame and its BETA picture: under the radar piece's own drawing
	# (show_behind_parent), in this order, drawn once (the frame again on a resize).
	_radar_frame = Control.new()
	_radar_mass = Control.new()
	for c in [_radar_frame, _radar_mass]:
		c.set_anchors_preset(Control.PRESET_FULL_RECT)
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.show_behind_parent = true
		c.visible = false
		_statics[1].add_child(c)
	_radar_frame.draw.connect(_draw_radar_frame)
	_radar_mat.shader = RADAR_MASS_SHADER
	_radar_mass.material = _radar_mat
	_radar_mass.draw.connect(_draw_radar_mass)
	resized.connect(_radar_frame.queue_redraw)
	mode_fig = ModeFigure.new()
	mode_fig.hud = self
	add_child(mode_fig)
	dmg_holo = DamageHolo.new()  # (the damage box's hologram: scripts/damage_holo.gd)
	dmg_holo.hud = self
	add_child(dmg_holo)
	card = ControlsCard.new()  # (F1, over the rest of the HUD)
	card.hud = self
	add_child(card)
	# The radio's portraits load in the background now (a few MB in all; held for the mission):
	# each speaker's first line used to load its PNG on the spot, mid-fight.
	var pre := Prefetch.new()
	add_child(pre)
	for f in DirAccess.get_files_at(PORTRAIT_DIR):
		var path := PORTRAIT_DIR + f.trim_suffix(".import").trim_suffix(".remap")
		if path.get_extension() == "png" and not "_casual" in path:  # (casual clothes: the base's chats only)
			pre.request(path)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--debrieftest="):
			# Tests: the debrief table with n rows (dead ones with causes) after 1 s.
			var n := int(a.substr(14))
			var causes := ["LASER STRIKE", "BREACHED", "GRAPPLER-CLASS", "TRAMPLED", "CRASHED", "POD BREACHED"]
			get_tree().create_timer(1.0).timeout.connect(func() -> void:
				var rows := []
				for i in n:
					rows.append([i + 1, "PILOT %d" % (i + 1), i % 3 == 2, 100 + i * 37, 2000 + i * 111, 900 + i * 50, i * 13, causes[i % causes.size()] if i % 3 != 2 else "", "", {}, i * 3 + 1])
				results = rows)


## A hard hit, named (PilotMech.note_hit): "HIT: GRAPPLER-CLASS SWIPE   TORSO 16%" over the
## reticle for a few seconds, red with the torso low (the Developer 2026-10-19: what downed me?). The parts
## named are the ones it really hit (PilotMech.hit_parts_text: a tree strike on the legs says LEFT LEG, 2026-11-02 #4).
const HIT_SHOW_T := 3.5
var _hit_seen := 0
var _hit_show := 0.0


func _process(delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	_process_hud(delta)
	if p != null and p.get_parent() and p.get_parent().has_method("_prof"):
		p.get_parent()._prof("hud", t0)


var os_k := 1.0  # (the TSF OS's HUD BRIGHTNESS, as `modulate` has it: MainDebrief._sync_views)


func _process_hud(delta: float) -> void:
	if os_k != Weapons.TsfOs.hud_k:
		modulate.a *= Weapons.TsfOs.hud_k / os_k
		os_k = Weapons.TsfOs.hud_k
	t += delta
	if p != null and p.hit_by_n != _hit_seen:
		_hit_seen = p.hit_by_n
		_hit_show = HIT_SHOW_T if p.hit_by_n > 0 else 0.0
	_hit_show = maxf(_hit_show - delta, 0.0)
	if _pwarm_t < 0.0 or not _pwarm.is_empty():
		_warm_portraits(delta)
	else:
		_pwarm_scan_t -= delta
		if _pwarm_scan_t <= 0.0:
			_pwarm_scan_t = 1.0
			_warm_cast_looks()
	var fan_now := p != null and int(Game.gfx("hudstyle")) > 0 and world_cam != null and ((world_cam.current and world_cam.is_inside_tree()) or _seat_lore())
	var was_lore := lore
	lore = fan_now and int(Game.gfx("hudstyle")) == 2
	lore_seat = lore and not world_cam.current
	DamageHolo.lore = lore  # (the line-art machine, bigger, no backing)
	if fan_now != fan or was_lore != lore:
		fan = fan_now
		DamageHolo.top = fan
		_radar_frame.queue_redraw()  # (the disc and the herd's shader to the other corner)
	var ron := p != null and p.alive and p.phase == "mech"
	if ron != _radar_on:
		_radar_on = ron  # (the radar's frame and herd: shown while the radar is drawn)
		_radar_frame.visible = ron
		_radar_mass.visible = ron
	if p != null:
		g_felt = lerpf(g_felt, (p.accel + Vector3(0, PilotMech.G, 0)).length() / 9.81, 1.0 - exp(-6.0 * delta))
		radar.update(delta, p.pos)  # (the BETA picture: a few times a second)
		target_id.update(delta)
	white = maxf(white - delta * 1.8, 0.0)
	_marker_update(delta)
	_plan_tick(delta)
	_d_warn_tick(delta)
	HudTsf.tick(self, delta)  # (THE TSF FIGHT: LOCK / UNDER FIRE)
	CollisionWarn.tick(self, delta)  # (THE COLLISION WARNING: the course looked along, a part a frame)
	card.tick(show_controls and p != null and p.alive and results.is_empty())
	queue_redraw()
	_over.queue_redraw()
	var was := _static_acc
	_static_acc += delta
	var key := []
	var rkey := []
	if p != null:
		key = [p.alive, p.phase, show_controls, results.size(), finished, size, weapons.safe["arms"], weapons.safe["pintles"], weapons.reload_bits(), weapons.pintle_bits(), aa_rev, spectating.get("cs", ""), spectating.get("free", false), spectating.get("follow", false), fan, lore, lore_seat, KeyBinds.version]
		rkey = [radio.current, int(radio.shown)]
	key.append(op_objs_sig)
	if key != _static_key:
		_static_key = key
		_radio_key = rkey
		for c in _statics:
			c.queue_redraw()
	else:
		if rkey != _radio_key and t - _radio_t >= radio_gap:
			# The radio line typing out (a character every frame or two while anyone talks: most of the hold
			# wave): only the part with the radio box (2). It redrew all four, ~1.5 ms of _draw a frame through
			# every line (bench_lj_hold, 2026-10-22); the rest keep their own STATIC_DT phase below.
			_radio_key = rkey
			_radio_t = t
			if p != null and p.alive and p.phase == "mech":
				_statics[2].queue_redraw()
			else:
				for c in _statics:
					c.queue_redraw()  # (dead or out of the machine: part 0 draws it all, as before)
		# each part when the clock passes its own phase in the STATIC_DT period
		var a := was / static_dt
		var b := _static_acc / static_dt
		for i in STATIC_PARTS:
			if floorf(b - _static_phase[i]) != floorf(a - _static_phase[i]):
				_statics[i].queue_redraw()
	if _static_acc >= 64.0 * static_dt:
		_static_acc -= 64.0 * static_dt  # (whole periods: the phases keep their place)


func _draw() -> void:
	if p == null:
		return
	_ci = self
	var w := size.x
	var h := size.y
	# G vignette: hard manoeuvres darken the edges.
	var outside := bool(spectating.get("free", false))  # (a lost pilot's free camera: no G on it)
	var g := 0.0 if outside else clampf((g_felt - 2.6) / 6.0, 0.0, 0.7)  # smoothed: a landing's spike doesn't flash it
	if g > 0.0:
		for i in 6:
			var k := float(i) / 6.0
			var col := Color(0, 0, 0, g * (1.0 - k) * 0.35)
			_ci.draw_rect(Rect2(0, 0, w * 0.12 * (1.0 - k), h), col)
			_ci.draw_rect(Rect2(w - w * 0.12 * (1.0 - k), 0, w * 0.12 * (1.0 - k), h), col)
			if g > 0.2:  # past ~4 g it closes in top and bottom too: the tunnel
				var th := h * 0.08 * (1.0 - k) * (g - 0.2) / 0.5
				_ci.draw_rect(Rect2(0, 0, w, th), col)
				_ci.draw_rect(Rect2(0, h - th, w, th), col)
	# An NOE kick or blast (pilot_mech's g_move): the colour drains and the view greys out from
	# the side the pilot is thrown to (a retro: closing in from every edge, a tunnel).
	var gm: float = p.g_move if p.alive and p.phase == "mech" and not outside else 0.0
	if gm > 0.02:
		_ci.draw_rect(Rect2(0, 0, w, h), Color(0.5, 0.5, 0.52, gm * 0.16))
		var sd: float = p.g_move_side
		var a := gm * 0.62
		if sd != 0.0:
			var x0 := 0.0 if sd > 0.0 else w
			_g_band(Vector2(x0, 0), Vector2(x0, h), Vector2((w * 0.42) * signf(sd), 0), a)
			_g_band(Vector2(w - x0, 0), Vector2(w - x0, h), Vector2((w * 0.1) * -signf(sd), 0), a * 0.5)
		else:
			_g_band(Vector2(0, 0), Vector2(0, h), Vector2(w * 0.2, 0), a)
			_g_band(Vector2(w, 0), Vector2(w, h), Vector2(-w * 0.2, 0), a)
			_g_band(Vector2(0, 0), Vector2(w, 0), Vector2(0, h * 0.22), a)
			_g_band(Vector2(0, h), Vector2(w, h), Vector2(0, -h * 0.22), a)
	if p.alive and p.phase == "mech" and lasers.charge > 0.0:
		var a := 0.32 + 0.14 * sin(t * 20.0) + 0.08 * sin(t * 7.3) if Game.hide_laser_charge else lasers.charge * (0.25 + 0.2 * sin(t * 20.0))
		for i in 4:
			var th := 6.0 + i * 6.0
			var c := Color(1, 0.05, 0.03, a * (1.0 - i * 0.22))
			_ci.draw_rect(Rect2(0, 0, w, th), c)
			_ci.draw_rect(Rect2(0, h - th, w, th), c)
			_ci.draw_rect(Rect2(0, 0, th, h), c)
			_ci.draw_rect(Rect2(w - th, 0, th, h), c)


## The G grey-out: a band along the edge p0-p1, `a` opaque there, fading to nothing `inward`.
func _g_band(p0: Vector2, p1: Vector2, inward: Vector2, a: float) -> void:
	var c := Color(0.3, 0.3, 0.32, a)
	var c0 := Color(0.3, 0.3, 0.32, 0.0)
	_ci.draw_polygon(PackedVector2Array([p0, p1, p1 + inward, p0 + inward]), PackedColorArray([c, c, c0, c0]))


## (--cpuprof / --hitchlog: each layer's drawing timed; it runs in the render step, outside the section timers)
func _draw_static_timed(part: int) -> void:
	var t0 := Hitch.t()
	_draw_static(part)
	Hitch.lap("hud_draw_static", t0)


func _draw_over_timed() -> void:
	var t0 := Hitch.t()
	_draw_over()
	Hitch.lap("hud_draw_over", t0)


func _draw_static(part: int) -> void:
	if p == null:
		return
	_ci = _statics[part]
	var f: Font = _static_fonts[part]
	var w := size.x
	var h := size.y
	var blink := fmod(t, 0.5) < 0.28
	if not p.alive:
		if part == 0:
			if results.is_empty() and not spectating.is_empty() and aa.is_empty() and spec_p != null:
				_spectate(f, w, h)
			elif results.is_empty():
				_dead(f, w, h)  # (a story's debrief after the death: the over layer, per frame)
		return
	if p.phase != "mech":
		return  # out of the machine: all drawn per frame in the over layer (it's very little)
	match part:
		1:
			_radar(f, w)
			return
		2:
			if not _glyphs_warm:
				_warm_glyphs(f)
			_laser_box(f, w, h, blink)
			_radio_box(f, h)
			return
		3:
			_draw_static_rest(f, w, h, blink)
			return

	_col = Vector2(w - 306.0, 132.0 - h * 0.5 + (HudLore.COL_DROP if lore else 0.0)) if fan else Vector2.ZERO
	# Speed (left) and altitude (right), as in the concept sheet. (THE RING SIGHT LAYOUT: on its tapes, HudFan.tapes)
	if not fan:
		_bracket(Vector2(40, h * 0.5 - 70), 120, false)
		_ci.draw_string(f, Vector2(56, h * 0.5 - 44), Lang.t("SPEED"), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, CYAN)
		_ci.draw_string(f, Vector2(52, h * 0.5 + 18), "%d" % roundi(p.speed_kmh()), HORIZONTAL_ALIGNMENT_LEFT, -1, 64, CYAN)
		_ci.draw_string(f, Vector2(196, h * 0.5 + 18), Lang.t("km/h"), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, CYAN)
		var mode := mode_text(p)
		_ci.draw_string(f, Vector2(56, h * 0.5 + 48), Lang.t(mode), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, AMBER if p.inverted() else CYAN)
		# The G the pilot is pulling (1.0 standing still), amber past 4 g.
		_ci.draw_string(f, Vector2(196, h * 0.5 + 48), "%.1f G" % g_felt, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, AMBER if g_felt > 4.0 else CYAN)
		if p.noe and not p.haf:
			_ci.draw_string(f, Vector2(56, h * 0.5 + 70), Lang.t("THR %d%%" % roundi(p.cruise * 100.0)), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, CYAN_DIM)
	# What X does right now, and whether it's on: terrain follow (NOE) or jump mode's terrain assist.
	var x_on: bool = p.assist if p.noe else (p.hover and p.hover_assist)
	var x_text := "TERRAIN FOLLOW ON" if x_on else "TERRAIN FOLLOW OFF"
	if p.haf:
		x_text = "ALT HOLD %d m" % roundi(p.haf_alt)
	elif not p.noe:
		if p.units_cut and not p.grounded:
			x_text = "UNITS CUT - %s: RETRO-BURN" % KeyBinds.short("descend")
		elif p.retro_burn:
			x_text = "RETRO-BURN DOWN - %s HELD" % KeyBinds.short("descend")
		elif p.landing:
			x_text = "ASSIST OFF - LANDING"
		elif x_on:
			x_text = "DROP & CATCH" if p.catching else "TERRAIN ASSIST %d m" % roundi(p.hover_alt)
		else:
			x_text = "TERRAIN ASSIST OFF"
	var chip := Rect2(_col + Vector2(52, h * 0.5 + 138), Vector2(230, 26))
	var bright := HudLore.INK if lore else CYAN
	var muted := HudLore.DIM if lore else CYAN_DIM
	_ci.draw_rect(chip, (Color(0, 0.26, 0.25, 0.80) if x_on else HudLore.FILL) if lore else (Color(bright, 0.28) if x_on else Color(0, 0, 0, 0.35)))
	_ci.draw_rect(chip, bright if x_on else muted, false, 1.0 if lore else 2.0)
	_ci.draw_rect(Rect2(chip.position + Vector2(4, 4), Vector2(18, 18)), bright if x_on else muted, x_on)
	_chip_key(f, chip, "X", "assist", Color.BLACK if x_on else muted)
	_ci.draw_string(f, chip.position + Vector2(30, 19), Lang.t(x_text), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, bright if x_on else muted)
	_formation_chip(f, h)
	_weapons_chip(f, h)
	_order_chip(f, h)
	if lore:
		_ci.draw_rect(Rect2(w - 264, 328, 240, 65), HudLore.FILL)
	_gauges(f, h, blink)
	if lore:
		HudLore.right_col(self, f, w)
	if not fan:
		_throttle_tape(f, h)
		_alt(f, w, h)
	_haf_box(f, w, blink)

	_weapon_text(f, w, h)
	_roster(f)
	# (then the radar: part 1; the laser box and the radio: part 2; the rest: part 3)


## The laser box's big type (30-44 px, the kanji through the fallback font) rasterised on the first
## redraw, drawn clear off-screen: the first LASER WARNING of a sortie cost a 14 ms frame.
var _glyphs_warm := false
const WARM_TEXT := [["IN SIGHT - HOLD LOW LASER EXPOSURE 0123456789", 30], ["低空維持 高度注意 TO SPARE BELOW CEILING m 0123456789", 18],
	["⚠ ABOVE CEILING LASER IRRADIATION WARNING", 20], ["LOS BLOCKED", 36], ["射線遮断 STAY IN COVER 高度を下げろ", 16], ["DESCEND", 44]]


func _warm_glyphs(f: Font) -> void:
	_glyphs_warm = true
	for e in WARM_TEXT:
		_ci.draw_string(f, Vector2(-4000, -4000), Lang.t(String(e[0])), HORIZONTAL_ALIGNMENT_LEFT, -1, int(e[1]), Color(0, 0, 0, 0))


## The radio's generated faces (the wing's and yours, both mouth frames: PilotPortrait builds each
## the first time it's asked, 4-14 ms) made in the first seconds, one every PORTRAIT_WARM_DT,
## instead of on a new speaker's first line mid-fight.
const PORTRAIT_WARM_DT := 0.1
var _pwarm: Array = []
var _pwarm_t := -0.5  # (< 0: not listed yet)
var _pwarm_pre: Prefetch
var _pwarm_seen := {}  # look.hash() -> true: listed for warming
var warm_looks: Array = []  # more to make with them, for pilots who come later (set in the load: OrbitalDivers.setup)
var _pwarm_scan_t := 1.0


## The other flights' faces (OtherWing: Radio.CAST["21"].. with a "look", and the SD operator's): they
## were never warmed, so a SHIDEN pilot's first line built both mouth frames mid-fight (4-6 ms each,
## 32-42 ms each from a cold disk; perf 2026-11-17, LASERJAGD). Listed with the wing's, and once a
## second after for any flight registered later.
func _warm_cast_looks() -> void:
	for k in Radio.CAST:
		var sp: Dictionary = Radio.CAST[k]
		if sp.has("look") and sp["look"] is Dictionary:
			_warm_add(sp["look"])


func _warm_add(lk: Dictionary) -> void:
	var hk := lk.hash()
	if _pwarm_seen.has(hk):
		return
	_pwarm_seen[hk] = true
	_pwarm.append([lk, false])
	_pwarm.append([lk, true])
	if _pwarm_pre != null:
		for f in PilotPortrait.layer_paths(lk):
			_pwarm_pre.request(f)


func _warm_portraits(delta: float) -> void:
	if _pwarm_t < 0.0:
		_pwarm_t += delta
		if _pwarm_t < 0.0:
			return
		var looks := [Pilots.flying_look()]
		for i in range(1, 17):
			var sp := PilotGen.speaker_info("%02d" % i)
			if sp.has("look"):
				looks.append(sp["look"])
		looks.append_array(warm_looks)
		# (each face's layers loaded in the background first: build() loaded them from disk on the spot,
		# 5-13 ms a face in the sortie's first second; perf 2026-10-20)
		_pwarm_pre = Prefetch.new()
		add_child(_pwarm_pre)
		for lk in looks:
			_warm_add(lk)
		_warm_cast_looks()
		_pwarm_t = 0.0
	if _pwarm.is_empty():
		return
	_pwarm_t += delta
	if _pwarm_t >= PORTRAIT_WARM_DT:
		var e: Array = _pwarm[0]
		for f in PilotPortrait.layer_paths(e[0]):
			if ResourceLoader.load_threaded_get_status(f) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				return  # (its layers still loading: next frame)
		if PilotPortrait.busy():
			return  # (every kept viewport still out with a face: next frame)
		_pwarm_t = 0.0
		_pwarm.pop_front()
		PilotPortrait.texture(e[0], e[1])


func _draw_static_rest(f: Font, w: float, h: float, blink: bool) -> void:
	_damage(f, w, h)
	if intercept >= 0.0:
		var s := "INTERCEPT  %d:%02d" % [int(intercept) / 60, int(intercept) % 60]
		_ci.draw_string(f, Vector2(w * 0.5 - 90, 240), Lang.t(s), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, RED if blink else AMBER)
	var ch = Game.chaff
	var chaff_txt: String = ("CHAFF READY [%s]" % KeyBinds.short("chaff")) if ch.loads > 0 else ("CHAFF CLOUD %ds" % ceili(ch.seconds_left()) if ch.seconds_left() > 0.0 else "CHAFF SPENT")
	if SimBout.live == null:  # (nothing to do with chaff in the simulator's 4 v 4)
		_ci.draw_string(f, Vector2(w * 0.5 - 330, 74), Lang.t(chaff_txt), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, CYAN if ch.loads > 0 or ch.seconds_left() > 0.0 else CYAN_DIM)
	var lz: int = Game.swarm.lasers_alive()
	if sim:
		_ci.draw_string(f, Vector2(w * 0.5 + 130, 74), Lang.t("SIMULATION   KILLS %d" % kills), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, AMBER)
	elif laser_text != "":
		_ci.draw_string(f, Vector2(w * 0.5 + 130, 74), Lang.t("%s   KILLS %d" % [laser_text, kills]), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, AMBER if lz > 0 else CYAN)
	elif Game.swarm.lasers.is_empty() and TunnelSwarm.live != null and TunnelSwarm.live.laser_tally().y > 0:  # (the tunnels' own)
		var tl: Vector2i = TunnelSwarm.live.laser_tally()
		_ci.draw_string(f, Vector2(w * 0.5 + 130, 74), Lang.t("LASER %d/%d   KILLS %d" % [tl.x, tl.y, kills]), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, AMBER if tl.x > 0 else CYAN)
	elif Game.swarm.lasers.is_empty() or lasers_unknown:  # (a sortie with no Laser-class at all, or none known yet: no laser tally)
		_ci.draw_string(f, Vector2(w * 0.5 + 130, 74), Lang.t("KILLS %d" % kills), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, CYAN)
	else:
		_ci.draw_string(f, Vector2(w * 0.5 + 130, 74), Lang.t("LASER %d/%d   KILLS %d" % [lz, Game.swarm.lasers.size(), kills]), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, AMBER if lz > 0 else CYAN)
	_objective(f, blink)
	if not op_board.is_empty():
		_op_board(f, blink)
	if not evac.is_empty():
		_evac_panel(f, w, blink)
	_status_lines(f, w, h, blink)
	if finished:
		_panel(Rect2(w * 0.5 - 260, h * 0.5 - 90, 520, 150))
		_ci.draw_string(f, Vector2(w * 0.5 - 240, h * 0.5 - 50), Lang.t("LASER-CLASS DESTROYED"), HORIZONTAL_ALIGNMENT_LEFT, -1, 30, CYAN)
		_ci.draw_string(f, Vector2(w * 0.5 - 240, h * 0.5 - 10), Lang.t(stats), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, CYAN)
		_ci.draw_string(f, Vector2(w * 0.5 - 240, h * 0.5 + 30), Lang.t("R: fly it again"), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, CYAN_DIM)
	_bomb_warning(f, w, h, blink)


## THE MACHINE'S WARNINGS (the Developer 2026-12-16, of BETA ON HULL's box: "these popups tend to be center screen anmd too
## obtrusive"): a part lost, crippled, BETA on the hull, fuel, water. They were boxes and big type between the reticle and the
## gun rows; now a small line each under the gun rows, the worst first. The two that were red boxes still are ("not smaller
## than your change", "but same style box"). What stops the fight keeps its big box: pinned, down, the self-destruct (_last_resort).
const STATUS_Y := 178.0  # px up from the bottom: the first line's top (under the gun rows, over the LORE compass)
const STATUS_H := 20.0


func _status_lines(f: Font, w: float, h: float, blink: bool) -> void:
	var y := h - STATUS_Y
	var lr = Game.last_resort
	if lr != null and lr.banner_t > 0.0:
		y = _status_line(f, w, y, lr.banner, RED if blink else AMBER, RED if blink else AMBER)
	if lr != null and lr.sd_t <= 0.0 and lr.doom_t <= 0.0 and lr.can_eject() and not p.downed:
		y = _status_line(f, w, y, "MACHINE CRIPPLED - J EJECT", AMBER)
	if latched > 0 and not p.pinned and p.rise_t <= 0.0:  # (pinned: its own banner, _last_resort)
		# In the air their weight is the danger (PilotMech.load_level): say what it's doing.
		var ll: int = p.load_level() if not p.grounded or p.hover or p.noe else 1
		var lt: String = ["", "BETA ON HULL x%d - SHAKE OFF", "HULL LOAD x%d - BOOST TO HOLD", "HULL LOAD x%d - SINKING", "HULL LOAD x%d - DEAD WEIGHT"][maxi(ll, 1)]
		y = _status_line(f, w, y, lt % latched, RED if blink or ll >= 3 else AMBER, RED)
	if p.propellant <= 0.0:
		y = _status_line(f, w, y, "PROPELLANT EMPTY", RED)
	elif p.propellant >= PilotMech.BINGO and p.propellant < Weapons.TsfOs.warn_fuel:  # (WARN FUEL at the TSF OS)
		y = _status_line(f, w, y, "PROPELLANT LOW  %d%%" % roundi(p.propellant), AMBER)
	elif p.propellant < PilotMech.BINGO:
		y = _status_line(f, w, y, "BINGO FUEL  %d%%" % roundi(p.propellant), RED if blink and p.propellant < PilotMech.BINGO * 0.5 else AMBER)
	if p.servo.overload:  # (SERVO STRAIN: ServoStrain)
		y = _status_line(f, w, y, "ACTUATOR OVERLOAD - SAFETY LOCKOUT", RED if blink else AMBER)
	# The sea (PilotMech._water_step): wading, then the hull flooding.
	if p.flooding > 0.0:
		_status_line(f, w, y, "DEEP WATER - FLOODING %d%% - LIFT OFF" % roundi(p.flooding * 100.0), RED if blink else AMBER)
	elif p.water_sub > PilotMech.FLOOD_SUB * 0.6:
		_status_line(f, w, y, "WADING - DEPTH %d M" % roundi(p.water_sub), AMBER)


## One of them, its top at y: the next one's. With an `edge`, the red box in that colour; without, a dark strip.
func _status_line(f: Font, w: float, y: float, text: String, col: Color, edge := Color.TRANSPARENT) -> float:
	var s := Lang.t(text)
	var boxed := edge.a > 0.0
	var tw := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + (20.0 if boxed else 16.0)
	var r := Rect2(w * 0.5 - tw * 0.5, y, tw, STATUS_H + 3.0 if boxed else STATUS_H - 2.0)
	_ci.draw_rect(r, Color(0.3, 0.0, 0.0, 0.7) if boxed else Color(0.02, 0.06, 0.1, 0.6))
	if boxed:
		_ci.draw_rect(r, edge, false, 2.0)
	_ci.draw_string(f, r.position + Vector2(0, 17 if boxed else 14), s, HORIZONTAL_ALIGNMENT_CENTER, tw, 15, col)
	return r.end.y + (3.0 if boxed else 2.0)


func _draw_over() -> void:
	if p == null:
		return
	if not p.alive:
		if not results.is_empty():
			_ci = _over
			_debrief(_font_over, size.x, size.y)  # (a story ends on its debrief, the death included)
		return
	_ci = _over
	var f: Font = _font_over
	var w := size.x
	var h := size.y
	var blink := fmod(t, 0.5) < 0.28
	_edge_at.clear()
	if not d_warn.is_empty():
		# (DESTROYER CHARGE's big arrow, its words and seconds under it: the others go below them)
		var dq := _proj((d_warn["pos"] as Vector3) + Vector3(0, 19, 0))
		if dq.z <= 0.0 or not _on_screen(dq, w, h, 70.0):
			var dx := (1.0 if (dq.x >= w * 0.5 if dq.z > 0.0 else dq.x >= 0.0) else -1.0) * _edge_hw(w)
			for i in 3:
				_edge_at.append(Vector2(w * 0.5 + dx, h * 0.5 + EDGE_STEP * i))
	if p.phase != "mech":
		_outside(f, w, h, blink)
		_radio_box(f, h)
		_haf_message(f, w)
		if ride_hint != "":
			_ci.draw_string(f, Vector2(0, h - 160), Lang.t(ride_hint), HORIZONTAL_ALIGNMENT_CENTER, w, 20, CYAN)
		if car_hint != "":
			_ci.draw_string(f, Vector2(0, h - 130), Lang.t(car_hint), HORIZONTAL_ALIGNMENT_CENTER, w, 20, CYAN)
		if board_hint != "":
			_ci.draw_string(f, Vector2(0, h - 190), Lang.t(board_hint), HORIZONTAL_ALIGNMENT_CENTER, w, 20, AMBER if blink else CYAN)
		if not results.is_empty():
			_debrief(f, w, h)
		if white > 0.0:
			_ci.draw_rect(Rect2(0, 0, w, h), Color(1, 0.25, 0.18, white * 0.6))
		return
	if lore:
		HudLore.compass(self, f, w)
		HudLore.tapes(self, f, w, h)
		HudLore.clock(self, f)
	else:
		_heading(f, w)
		if fan:
			HudFan.tapes(self, f, w, h)
	_reticle(f, w, h)
	_fp_marker(w, h)
	if weapons.missile_lock != null and weapons.missile_lock.mask != 0:
		weapons.missile_lock.draw(self, f, w, h)  # (a mod's missile launcher held: the seeker and its locks, MissileLock)
	_safe_tags(f, w, h, blink)
	edge_px = Vector2(-1, -1)
	_waypoint(f, w, h, blink)
	_laser_arrow(f, w, h)
	_supply_arrow(f, w, h)
	if not op_marks.is_empty():
		HudObjectives.marks(self, f, w, h)
	_line_marks(f, w, h, blink)
	_plan_labels(f, w, h)
	_marker_flash(f, w, h, blink)
	_wing_marks(f, w, h)
	_clinger_marks(f, w, h)
	Distress.draw(self, f, w, h)  # (THE DISTRESS BEACONS: TSFs down, pods, pilots on foot)
	GearGround.draw_marks(self, f, w, h)  # (weapons on the ground)
	LeadOrders.draw_mark(self, f, w, h)  # (the point the wing is told to defend)
	_iff_tag(f)
	target_id.draw(_ci, f, w, h)
	_priority_targets(f, w, h)  # (the Laser-class over every lesser class's brackets)
	target_id.draw_lasers(_ci, f, w, h)
	FortClass.draw_all(_ci, f, w, h)  # (its stinger after you: the same red brackets)
	HeavyLaser.draw_all(_ci, f, w, h)
	Reaver.draw_all(_ci, f, w, h)
	if not BigCreature.all.is_empty():
		BigCreature.draw_all(_ci, f, w, h)  # (a mod's big BETA about to strike you)
	_last_resort(f, w, h, blink)
	_d_warn_draw(f, w, h, blink)
	CollisionWarn.draw(self, f, w, h, blink)  # (on the red flight path marker, else an arrow to what it'll hit)
	HudTsf.draw(self, f, w, h, blink)
	if MissileLock.warn_on:
		MissileLock.draw_warn(self, f, w, h, blink)  # (PvP: a rival's missiles locked on me)
	_haf_message(f, w)
	_formation_bar(f, w, h)
	_slave_bar(f, w, h, blink)
	_prompt_bar(f, w, h, blink)
	if pod_hint != "":  # (THE POD PICKUP: PodPickup; low on the screen, plain, a few seconds and fading)
		if p.haul or SupportCarry.on_hint():  # (THE SUPPORT CARRY's line stays up: on a dark plate, over dust and plumes)
			var hw := f.get_string_size(Lang.t(pod_hint), HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 28.0
			_ci.draw_rect(Rect2((w - hw) * 0.5, h - 117.0, hw, 30.0), PANEL)
		_ci.draw_string(f, Vector2(0, h - 96.0), Lang.t(pod_hint), HORIZONTAL_ALIGNMENT_CENTER, w, 16, Color(CYAN, pod_hint_a))
	_key_banner(f, w, h)
	_supply_panel(f, w, h, blink)
	if not results.is_empty():
		_debrief(f, w, h)
	if white > 0.0:
		_ci.draw_rect(Rect2(0, 0, w, h), Color(1, 0.25, 0.18, white * 0.6))


## DESTROYER CHARGE (the Developer 2026-11-27, after getting up from a knock-down straight into two more Destroyer-class
## with nothing said: "fix the destroyer warning"; there was none, the "threat level" on the HUD and in the bug note is the
## Laser-class'). Swarm.destroyer_charge_on(the machine): a Destroyer-class winding up at it or charging down a lane it
## stands in, under D_WARN_S seconds out (the wing's own danger range: Wingman.CREST_DANGER_S, Swarm.destroyer_charging).
## Read D_WARN_DT apart; shown from the wind-up till it has passed, stopped or died, D_WARN_HOLD s on after the last yes
## (no flicker between the wind-up and the run, or from one of a line to the next). Not above D_WARN_AGL (over their
## backs: nothing reaches it). Both views, every layout (the over layer): the red box top centre (clear of the reticle, its
## ring, the laser box under it), where it's coming from by the machine's nose (BEHIND LEFT, 7 O'CLOCK) and the seconds
## to contact; on the Destroyer-class itself a red chevron when it's in view, else a big arrow at the screen's edge on
## the side to turn to, that edge washed red. The tone: two blasts of a low buzzer (d_warn_wav: it was the Fort-class' double pulse), at the warning's start and every D_WARN_TONE s while it stays on, never closer together
## (a line of them is one warning, one tone a beat). A tell only: nothing slowed, dodged or softened.
## --dwarnlog: DWARN ON / OFF / TONE lines and its reading twice a second.
const D_WARN_S := 3.5
const D_WARN_DT := 0.1
const D_WARN_HOLD := 0.4
const D_WARN_AGL := 24.0  # m over the ground (a Destroyer-class stands 17: Swarm's contact is under 18)
const D_WARN_TONE := 1.2
const D_WARN_WARM := [["DESTROYER CHARGE 0123456789.s", 26], ["突撃級接近 AHEAD BEHIND LEFT RIGHT O'CLOCK m WINDING UP x", 16], ["DESTROYER CHARGE 0123456789. s", 18]]
var d_warn := {}  # (on: Swarm.destroyer_charge_on's answer + "ang" deg off the nose (+ right), "clock", "where")
var _dw_t := 0.0
var _dw_hold := 0.0
var _dw_on_t := 0.0
var _dw_tone_t := 0.0
var _dw_log_t := 0.0
var _dw_tone: AudioStreamPlayer
static var _dw_log := "--dwarnlog" in OS.get_cmdline_user_args()


## Where `at` is from the machine's nose: [deg (+ right, 0 ahead), the clock hour, "BEHIND LEFT"].
## The DESTROYER CHARGE warning's tone, made once (the Developer 2026-11-27: the Fort-class' plain double beep here
## "sounds like my headphone low battery beep"; the rising whoops tried next "a bit silly, do something sterner"):
## two flat blasts of a low buzzer, 300 Hz with its fifth under a hard clip, sagging a little, 0.17 s each.
## The Fort-class keeps its own.
static var _d_warn_wav: AudioStreamWAV


static func d_warn_wav() -> AudioStreamWAV:
	if _d_warn_wav == null:
		var rate := 22050
		var whoop := 0.17
		var gap := 0.07
		var n := int(rate * (whoop * 2.0 + gap + 0.02))
		var data := PackedByteArray()
		data.resize(n * 2)
		var ph := 0.0
		var ph2 := 0.0
		for i in n:
			var tt := float(i) / rate
			var u := tt if tt < whoop else tt - whoop - gap  # (the time into this whoop)
			var v := 0.0
			if u >= 0.0 and u < whoop:
				var k := u / whoop
				var hz := lerpf(308.0, 292.0, k)
				ph += TAU * hz / rate
				ph2 += TAU * hz * 1.497 / rate
				var env := minf(minf(u / 0.004, (whoop - u) / 0.010), 1.0)
				v = tanh((sin(ph) + 0.6 * sin(ph2)) * 4.0) * 0.42 * env
			else:
				ph = 0.0
				ph2 = 0.0
			data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32767.0))
		_d_warn_wav = AudioStreamWAV.new()
		_d_warn_wav.format = AudioStreamWAV.FORMAT_16_BITS
		_d_warn_wav.mix_rate = rate
		_d_warn_wav.data = data
	return _d_warn_wav


static func d_warn_bearing(pm: PilotMech, at: Vector3) -> Array:
	var to := at - pm.pos
	var ang := rad_to_deg(atan2(to.dot(pm.flat_right()), to.dot(pm.flat_forward())))
	var hr := posmod(roundi(ang / 30.0), 12)
	var a := absf(ang)
	var right := ang > 0.0
	# (whole literals, so each of the eight bearings is a text of its own for translators)
	var where := "AHEAD" if a <= 25.0 else (("AHEAD RIGHT" if right else "AHEAD LEFT") if a <= 60.0 else (("RIGHT" if right else "LEFT") if a <= 120.0 else (("BEHIND RIGHT" if right else "BEHIND LEFT") if a <= 155.0 else "BEHIND")))
	return [ang, 12 if hr == 0 else hr, where]


## The bearing's words in the language that's on: its own text, or (a pack without the diagonals yet) its two halves.
static func _bearing_words(where: String) -> String:
	var tw := Lang.t(where)
	if tw == where and where.contains(" "):
		var cut := where.split(" ")
		return Lang.t(cut[0]) + " " + Lang.t(cut[1])
	return tw


func _d_warn_tick(delta: float) -> void:
	_dw_tone_t = maxf(_dw_tone_t - delta, 0.0)
	_dw_t -= delta
	if _dw_t > 0.0:
		if not d_warn.is_empty():
			d_warn["tti"] = maxf(float(d_warn["tti"]) - delta, 0.0)  # (counted down between reads)
		return
	var step := D_WARN_DT - _dw_t
	_dw_t = D_WARN_DT
	var r := {}
	var sw = Game.swarm
	if p != null and p.alive and p.phase == "mech" and p.agl < D_WARN_AGL and sw != null and is_instance_valid(sw) and results.is_empty():
		r = sw.destroyer_charge_on(p.pos, D_WARN_S)
	if r.is_empty():
		if d_warn.is_empty():
			return
		_dw_hold -= step
		_dw_on_t += step
		if _dw_hold <= 0.0 or p == null or not p.alive or p.phase != "mech":
			if _dw_log:
				LogBatch.out("DWARN OFF after %.1f s (the last: #%d)" % [_dw_on_t, int(d_warn["id"])])
			d_warn = {}
		return
	var was_off := d_warn.is_empty()
	var b := d_warn_bearing(p, r["pos"])
	r["ang"] = b[0]
	r["clock"] = b[1]
	r["where"] = b[2]
	d_warn = r
	_dw_hold = D_WARN_HOLD
	if was_off:
		_dw_on_t = 0.0
		_dw_log_t = 0.0
		if _dw_log:
			LogBatch.out("DWARN ON #%d %s: bearing %+.0f deg (%s, %d o'clock), %.1f s out, %.0f m, %.0f km/h, %d on you" % [int(r["id"]),
				"winding up" if r["wind"] else "charging", float(b[0]), b[2], int(b[1]), float(r["tti"]), float(r["dist"]), float(r["v"]) * 3.6, int(r["n"])])
	else:
		_dw_on_t += step
		_dw_log_t += step
		if _dw_log and _dw_log_t >= 0.5:
			_dw_log_t = 0.0
			LogBatch.out("DWARN    #%d %s: bearing %+.0f deg (%s, %d o'clock), %.1f s out, %.0f m, %d on you" % [int(r["id"]),
				"winding up" if r["wind"] else "charging", float(b[0]), b[2], int(b[1]), float(r["tti"]), float(r["dist"]), int(r["n"])])
	if _dw_tone_t <= 0.0:
		_dw_tone_t = D_WARN_TONE
		if _dw_tone == null:
			_dw_tone = AudioStreamPlayer.new()
			_dw_tone.bus = Game.alerts_bus()
			_dw_tone.stream = d_warn_wav()
			_dw_tone.volume_db = -7.0
			add_child(_dw_tone)
		_dw_tone.play()
		if _dw_log:
			LogBatch.out("DWARN TONE")


func _d_warn_draw(f: Font, w: float, h: float, blink: bool) -> void:
	if d_warn.is_empty():
		return
	var tti := float(d_warn["tti"])
	var pul := 0.5 + 0.5 * sin(t * 18.0)
	var secs := "%.1f s" % tti
	# Where it is: on it when it's in view, else at the screen's edge on the side to turn to.
	var q := _proj((d_warn["pos"] as Vector3) + Vector3(0, 19, 0))
	if q.z > 0.0 and _on_screen(q, w, h, 70.0):
		var c := Vector2(q.x, q.y)
		for k in 2:
			var y := c.y - 8.0 - k * 13.0 - 5.0 * pul
			_ci.draw_polyline(PackedVector2Array([Vector2(c.x - 22, y - 14), Vector2(c.x, y), Vector2(c.x + 22, y - 14)]), Color(RED, 0.95 - k * 0.35), 4.0)
		_ci.draw_string(f, c + Vector2(-90, -48), Lang.t("CHARGE  " + secs), HORIZONTAL_ALIGNMENT_CENTER, 180, 18, RED if blink else AMBER)
	else:
		var mid := Vector2(w * 0.5, h * 0.5)
		var d := (Vector2(q.x, q.y) - mid) if q.z > 0.0 else Vector2(q.x, q.y)
		if q.z <= 0.0:
			d = Vector2(1.0 if d.x >= 0.0 else -1.0, clampf(d.y / (absf(d.x) + absf(d.y) + 0.001), -0.15, 0.15))  # (behind: the side it's nearer to turn to, as _edge_arrow)
		if d.length_squared() < 0.0001:
			d = Vector2(1, 0)
		d = d.normalized()
		if absf(d.x) > 0.5:
			# (that edge washed red: seen out of the corner of the eye)
			var x0 := w if d.x > 0.0 else 0.0
			var c0 := Color(1, 0.08, 0.05, 0.22 + 0.2 * pul)
			var c1 := Color(1, 0.08, 0.05, 0.0)
			var inw := Vector2(-signf(d.x) * w * 0.07, 0)
			_ci.draw_polygon(PackedVector2Array([Vector2(x0, 0), Vector2(x0, h), Vector2(x0, h) + inw, Vector2(x0, 0) + inw]), PackedColorArray([c0, c0, c1, c1]))
		var hw := _edge_hw(w)
		var hh := (h * 0.5 - 190.0) if d.y > 0.0 else (h * 0.5 - 130.0)
		var at := mid + d * minf(hw / maxf(absf(d.x), 0.001), hh / maxf(absf(d.y), 0.001))
		var n := Vector2(-d.y, d.x)
		var sz := 1.0 + 0.18 * pul
		_tri[0] = at + d * 40.0 * sz
		_tri[1] = at - d * 14.0 + n * 24.0 * sz
		_tri[2] = at - d * 14.0 - n * 24.0 * sz
		_ci.draw_colored_polygon(_tri, Color(RED, 0.9))
		var tp := at - d * 30.0 + Vector2(-110, 52)
		_ci.draw_string(f, tp, Lang.t("DESTROYER CHARGE"), HORIZONTAL_ALIGNMENT_CENTER, 220, 18, RED if blink else AMBER)
		_ci.draw_string(f, tp + Vector2(0, 22), Lang.t(secs), HORIZONTAL_ALIGNMENT_CENTER, 220, 18, RED if blink else AMBER)
	# The box, top centre: what, from where, how long.
	var r := Rect2(w * 0.5 - 200, 144, 400, 64)
	_ci.draw_rect(r, Color(0.3, 0.0, 0.0, 0.75))
	_ci.draw_rect(r, RED if blink else AMBER, false, 3.0)
	_ci.draw_string(f, r.position + Vector2(16, 30), Lang.t("⚠ DESTROYER CHARGE"), HORIZONTAL_ALIGNMENT_LEFT, -1, 26, RED if blink else AMBER)
	_ci.draw_string(f, r.position + Vector2(0, 30), Lang.t(secs), HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 16, 26, RED)
	var n_txt := "   x%d" % int(d_warn["n"]) if int(d_warn["n"]) > 1 else ""
	_ci.draw_string(f, r.position + Vector2(16, 54), Lang.t("突撃級接近  %s  %d O'CLOCK  %d m%s%s" % [_bearing_words(String(d_warn["where"])), int(d_warn["clock"]), roundi(float(d_warn["dist"])),
		"  WINDING UP" if d_warn["wind"] else "", n_txt]), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 24, 16, AMBER)


## RESUPPLY (scripts/resupply.gd): in a reloading frame's bay the sequence (CLAMP > MAGS > PINTLE >
## PROPELLANT > RELEASE, the step lit, the bar) and the trucks' stock; at a canister its opening; else
## (low on rounds) one line saying where the nearest supply is.
func _supply_panel(f: Font, w: float, h: float, blink: bool) -> void:
	if supply.is_empty() or not results.is_empty() or slave_on:
		return
	var title := String(supply.get("title", ""))
	var note := String(supply.get("note", ""))
	if Game.zoom != null and Game.zoom.shown:
		# The zoom's inset over where the panel goes (Z in either view, the long gun's scope): its words as one line just over the
		# inset's top edge instead (player report NDIV-M: the RELOADING FRAME box lay across the top of the x10 picture).
		var zr: Rect2 = Game.zoom.inset_rect()
		if zr.intersects(Rect2(w * 0.5 - 270, 216.0 + (70.0 if not evac.is_empty() else 0.0), 540, 74)):
			_supply_line(f, w, zr, title, note, blink)
			return
	var lines: Array = supply.get("lines", [])  # (a supply container's gear: a line a key, [words, it can be taken])
	if title == "":
		if note != "":
			_ci.draw_string(f, Vector2(0, 232.0 + (70.0 if not evac.is_empty() else 0.0)), Lang.t(note), HORIZONTAL_ALIGNMENT_CENTER, w, 15, SUPPLY_GREEN if blink else Color(SUPPLY_GREEN, 0.7))
		return
	# (top centre, under the radio's comm-feed box, as the evacuation's panel; under that one if both)
	var r := Rect2(w * 0.5 - 270, 216.0 + (70.0 if not evac.is_empty() else 0.0), 540, 74 + lines.size() * 20 - (44 if note == "" and not lines.is_empty() else 0))
	_panel(r)
	for li in lines.size():
		_ci.draw_string(f, Vector2(r.position.x + 14, r.end.y - 9 - (lines.size() - 1 - li) * 20), Lang.t(String(lines[li][0])), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 28, 14, SUPPLY_GREEN if lines[li][1] else CYAN_DIM)
	_ci.draw_rect(r, SUPPLY_GREEN, false, 1.5)
	_ci.draw_string(f, r.position + Vector2(10, 17), Lang.t(title), HORIZONTAL_ALIGNMENT_LEFT, 300 if String(supply.get("stock", "")) != "" else 500, 13, SUPPLY_GREEN)
	var stk := String(supply.get("stock", ""))
	if stk != "":
		_ci.draw_string(f, r.position + Vector2(0, 17), Lang.t(stk), HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 10, 12, CYAN_DIM)
	var steps: Array = supply.get("steps", [])
	var cur := int(supply.get("step", -1))
	if not steps.is_empty():
		var sw := (r.size.x - 20.0) / steps.size()
		for i in steps.size():
			var col: Color = SUPPLY_GREEN if i < cur else ((AMBER if blink else CYAN) if i == cur else CYAN_DIM)
			_ci.draw_string(f, r.position + Vector2(10 + sw * i, 38), Lang.t(("> " if i > 0 else "") + String(steps[i])), HORIZONTAL_ALIGNMENT_LEFT, sw, 13, col)
	var pg := float(supply.get("prog", -1.0))
	if pg >= 0.0:
		var bar := Rect2(r.position + Vector2(10, 46), Vector2(r.size.x - 20, 8))
		_ci.draw_rect(bar, Color(0, 0, 0, 0.5))
		_ci.draw_rect(Rect2(bar.position, Vector2(bar.size.x * pg, bar.size.y)), SUPPLY_GREEN)
	if note != "":
		_ci.draw_string(f, r.position + Vector2(0, 68), Lang.t(note), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 12, AMBER if note.contains("ABORT") or note.contains("WAIT") else CYAN)


## The supply panel as one line on a dark strip just over the zoom's inset `zr`: the title, the step it's on, the progress, the note.
func _supply_line(f: Font, w: float, zr: Rect2, title: String, note: String, blink: bool) -> void:
	var parts := PackedStringArray()
	if title != "":
		parts.append(Lang.t(title))
	var steps: Array = supply.get("steps", [])
	var cur := int(supply.get("step", -1))
	if cur >= 0 and cur < steps.size():
		parts.append(Lang.t(String(steps[cur])))
	var pg := float(supply.get("prog", -1.0))
	if pg >= 0.0:
		parts.append("%d%%" % roundi(pg * 100.0))
	if note != "":
		parts.append(Lang.t(note))
	for l in supply.get("lines", []):
		if l[1]:
			parts.append(Lang.t(String(l[0])))
	if parts.is_empty():
		return
	var s := "   ".join(parts)
	var tw := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	var y := maxf(zr.position.y - 26.0, 86.0)
	var bg := Rect2(w * 0.5 - tw * 0.5 - 10.0, y, tw + 20.0, 22.0)
	_ci.draw_rect(bg, Color(0, 0, 0, 0.55))
	_ci.draw_rect(bg, Color(SUPPLY_GREEN, 0.6), false, 1.0)
	var col: Color = AMBER if note.contains("ABORT") or note.contains("WAIT") else SUPPLY_GREEN
	if title == "" and not blink:
		col = Color(col, 0.7)
	_ci.draw_string(f, Vector2(0, y + 16.0), s, HORIZONTAL_ALIGNMENT_CENTER, w, 14, col)


## HAF: while flying it, a banner under the heading tape (mode, speed, the hold), amber and
## blinking once a Laser-class could see you; out of it, a small tag if it's authorised.
func _haf_box(f: Font, w: float, blink: bool) -> void:
	if p.haf:
		var seen := lasers.margin < 0.0 or lasers.level >= 2
		var r := Rect2(w * 0.5 - 210, size.y - 300, 420, 54)
		_ci.draw_rect(r, Color(0.25, 0.02, 0.0, 0.6) if seen else Color(0.02, 0.06, 0.1, 0.55))
		_ci.draw_rect(r, (RED if blink else AMBER) if seen else AMBER, false, 2.0)
		_ci.draw_string(f, r.position + Vector2(14, 22), Lang.t("HAF  HIGH ALTITUDE FLIGHT  高高度飛行"), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, AMBER)
		_ci.draw_string(f, r.position + Vector2(14, 46), Lang.t("%d km/h" % roundi(p.speed_kmh())), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, CYAN)
		var note := "LASER EXPOSURE" if seen else "HOLD %d m   U: exit" % roundi(p.haf_alt)
		_ci.draw_string(f, r.position + Vector2(170, 44), Lang.t(note), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, (RED if blink else AMBER) if seen else CYAN_DIM)
	elif p.haf_allowed and not p.haul and p.phase == "mech" and not p.tsa_low and (not lore or p.agl >= PilotMech.HAF_MIN_AGL * 0.8):  # (a TSA has no HAF: PilotMech.toggle_haf)
		var ok := p.agl >= PilotMech.HAF_MIN_AGL
		_ci.draw_string(f, Vector2(w * 0.5 - 210, size.y - 262), Lang.t(("HAF AUTHORISED  [%s]" % KeyBinds.short("haf")) + ("" if ok else "   climb above %d m" % roundi(PilotMech.HAF_MIN_AGL))), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, CYAN if ok else CYAN_DIM)


## The key in a chip's little box: its letter, or the controller's button.
func _chip_key(f: Font, chip: Rect2, key: String, action: String, col: Color) -> void:
	var t := PadInput.tiny(action) if PadInput.using else key
	_ci.draw_string(f, chip.position + Vector2(4, 18 if t.length() > 1 else 19), Lang.t(t), HORIZONTAL_ALIGNMENT_CENTER, 18, 11 if t.length() > 1 else 14, col)


## Formation lock (F), under the X chip: locked on whom, ready, or switched off.
func _formation_chip(f: Font, h: float) -> void:
	if formation == null or SimBout.live != null:
		return
	var on: bool = formation.locked()
	var txt := "FORMATION LOCKED" if on else ("FORMATION LOCK READY" if Game.formation_on else "FORMATION LOCK OFF")
	# Who the lock would follow: the flight lead (the commander over the link), or the link down.
	var c = formation.commander() if formation.m != null else null
	var lead_txt := ""
	if on:
		lead_txt = "LEAD " + String(formation.label)
	elif c != null and c != p:
		lead_txt = "LEAD " + callsign(int(c.slot))
	elif c == null:
		lead_txt = "NO FLIGHT LEAD - LINK DOWN"
	if lead_txt != "":
		if fan:  # (left of the chip, the screen's edge on its right)
			var lp := _col + Vector2(52 - 248, h * 0.5 + 188)
			if lp.y > h * 0.5 - 40.0 and lp.y < h * 0.5 + 60.0 and lp.x + 120.0 < size.x * 0.5 + _tape_out():  # (a 4:3 window: the ALT box is there; under the chips)
				lp = _col + Vector2(52 - 10, h * 0.5 + 240)
			_ci.draw_string(f, lp, Lang.t(lead_txt), HORIZONTAL_ALIGNMENT_RIGHT, 240, 13, CYAN_DIM if not on else CYAN)
		else:
			_ci.draw_string(f, Vector2(290, h * 0.5 + 188), Lang.t(lead_txt), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, CYAN_DIM if not on else CYAN)  # (beside the chip)
	var chip := Rect2(_col + Vector2(52, h * 0.5 + 170), Vector2(230, 26))
	var bright := HudLore.INK if lore else CYAN
	var muted := HudLore.DIM if lore else CYAN_DIM
	_ci.draw_rect(chip, (Color(0, 0.26, 0.25, 0.80) if on else HudLore.FILL) if lore else (Color(bright, 0.28) if on else Color(0, 0, 0, 0.35)))
	_ci.draw_rect(chip, bright if on else muted, false, 1.0 if lore else 2.0)
	_ci.draw_rect(Rect2(chip.position + Vector2(4, 4), Vector2(18, 18)), bright if on or Game.formation_on else muted, on)
	_chip_key(f, chip, "F", "formation", Color.BLACK if on else muted)
	_ci.draw_string(f, chip.position + Vector2(30, 19), Lang.t(txt), HORIZONTAL_ALIGNMENT_LEFT, chip.size.x - 34, 16, bright if on else muted)


## The flight's weapons order (WeaponsOrder), under the formation chip, once it's in play (or you
## lead and can give it): WEAPONS HOLD in amber, WEAPONS FREE dim. The key shows when it's yours.
func _weapons_chip(f: Font, h: float) -> void:
	var mine: bool = WeaponsOrder.player_leads()
	if not WeaponsOrder.in_play and not mine:
		return
	var hold: bool = WeaponsOrder.hold
	var r := Rect2(_col + Vector2(52, h * 0.5 + 202), Vector2(230, 22))
	_ci.draw_rect(r, Color(0.25, 0.12, 0.0, 0.45) if hold else Color(0, 0, 0, 0.3))
	_ci.draw_rect(r, AMBER if hold else CYAN_DIM, false, 1.5)
	var txt := ("WEAPONS HOLD" if hold else "WEAPONS FREE") + ("   [%s]" % KeyBinds.short("weapons_order") if mine else "")
	_ci.draw_string(f, r.position + Vector2(8, 16), Lang.t(txt), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 12, 14, AMBER if hold else CYAN_DIM)


## The flight lead's order in force (LeadOrders), under the weapons chip; nothing with none.
func _order_chip(f: Font, h: float) -> void:
	if LeadOrders.mode == "":
		return
	var r := LeadOrders.chip_rect(_col, h, fan)
	_ci.draw_rect(r, Color(0, 0, 0, 0.3))
	_ci.draw_rect(r, CYAN_DIM, false, 1.5)
	_ci.draw_string(f, r.position + Vector2(8, 16), Lang.t(LeadOrders.NAMES[LeadOrders.mode]), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 12, 14, CYAN)


## Formation lock, per frame: a compact green bar under the reticle while locked (fading in),
## and "FORMATION RELEASED" in dim green for a moment after it lets go.
const FORM_GREEN := Color(0.4, 1.0, 0.55)
func _formation_bar(f: Font, w: float, h: float) -> void:
	if formation == null:
		return
	var since := Time.get_ticks_msec() * 0.001 - formation.changed_at
	var on: bool = formation.locked()
	var a := clampf(since / 0.25, 0.0, 1.0) if on else clampf(1.0 - (since - 1.2) / 0.4, 0.0, 1.0) * 0.6
	if a <= 0.0:
		return
	var txt := ("FORMATION LOCKED — FOLLOWING " + formation.label) if on else "FORMATION RELEASED"
	var r := Rect2(w * 0.5 - 190, h * 0.5 + 66, 380, 24)  # (between the reticle and the gun readouts)
	_ci.draw_rect(r, Color(0.0, 0.12, 0.04, 0.55 * a))
	_ci.draw_rect(r, Color(FORM_GREEN, a), false, 1.5)
	if on:
		_ci.draw_rect(Rect2(r.position + Vector2(6, 8), Vector2(8, 8)), Color(FORM_GREEN, a))
	_ci.draw_string(f, r.position + Vector2(0, 17), Lang.t(txt), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 14, Color(FORM_GREEN, a))
	if on and lead_pace != "":
		# (why the flight is slowing: the Developer 2026-10-24 #3, "WHY ARE WE SLOWING DOWN AGAIN")
		_ci.draw_string(f, r.position + Vector2(0, 40), Lang.t("LEAD: %s" % lead_pace), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 13, Color(AMBER, a))


## Slaved to the lead's machine (story.gd _follow): a blinking red banner across the reticle,
## the inputs locked, till she hands it back.
func _slave_bar(f: Font, w: float, h: float, blink: bool) -> void:
	if not slave_on:
		return
	var r := Rect2(w * 0.5 - 250, h * 0.5 - 150, 500, 62)
	_ci.draw_rect(r, Color(0.3, 0.0, 0.0, 0.62))
	_ci.draw_rect(r, RED if blink else AMBER, false, 3.0)
	_ci.draw_string(f, r.position + Vector2(0, 28), Lang.t(slave_text), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 24, RED if blink else AMBER)
	_ci.draw_string(f, r.position + Vector2(0, 52), Lang.t("REMOTE OVERRIDE  遠隔操縦   -   INPUTS LOCKED"), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 14, AMBER)


func _prompt_bar(f: Font, w: float, h: float, blink: bool) -> void:
	if prompt_text == "" or slave_on or not results.is_empty():
		return
	var r := Rect2(w * 0.5 - 230, h * 0.5 - 220, 460, 44)
	_ci.draw_rect(r, Color(0.2, 0.1, 0.0, 0.6))
	_ci.draw_rect(r, AMBER if blink else CYAN, false, 2.0)
	_ci.draw_string(f, r.position + Vector2(0, 30), Lang.t(prompt_text), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 22, AMBER if blink else CYAN)


## What to press right now (a tutorial step's keys: Tutorial.keys), big and plain under the
## reticle: "KEY: WHAT IT DOES", a line each.
func _key_banner(f: Font, w: float, h: float) -> void:
	if key_banner == "" or slave_on or not results.is_empty() or key_banner_a <= 0.0:
		return
	var a := key_banner_a
	var lines := key_banner.split("\n")
	var r := Rect2(w * 0.5 - 360, h * 0.5 + 120, 720, 22 + 34 * lines.size())
	_ci.draw_rect(r, Color(0.0, 0.03, 0.06, 0.66 * a))
	_ci.draw_rect(r, Color(AMBER, a), false, 2.0)
	for i in lines.size():
		# (a long line: smaller, so it fits the box instead of being cut off at both ends)
		var fs := 26 if i == 0 else 20
		var tw := f.get_string_size(Lang.t(lines[i]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		if tw > r.size.x - 24.0:
			fs = maxi(floori(fs * (r.size.x - 24.0) / tw), 12)
		_ci.draw_string(f, r.position + Vector2(0, 38 + 34 * i), Lang.t(lines[i]), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, Color(AMBER if i == 0 else CYAN, a))


## A brief message under the heading tape (the system voice switch, formation lock on / off).
func toast(text: String, secs := 1.8) -> void:
	haf_msg = PadInput.keys(text)
	haf_msg_t = secs


## A wing slot's callsign as the roster shows it (the story flight's own names).
func callsign(slot: int) -> String:
	return "%s  %s" % [_pilot_label(slot), _pilot_name(slot).to_upper()]


## A HAF refusal or mode change, per frame (it fades).
func _haf_message(f: Font, w: float) -> void:
	if haf_msg_t <= 0.0 or haf_msg == "":
		return
	haf_msg_t -= get_process_delta_time()
	var a := clampf(haf_msg_t / 0.5, 0.0, 1.0)
	var r := Rect2(w * 0.5 - 230, size.y - 345, 460, 34)
	_ci.draw_rect(r, Color(0.0, 0.0, 0.0, 0.55 * a))
	var col := Color(RED, a) if haf_msg.begins_with("HAF LOCKED") or haf_msg.ends_with("COLLISION WARNING") else Color(AMBER, a)  # (Formation.HOP_GONE: a warning, red)
	_ci.draw_rect(r, col, false, 2.0)
	_ci.draw_string(f, r.position + Vector2(0, 24), Lang.t(haf_msg), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, _fit_px(f, haf_msg, 18, r.size.x - 16.0), col)


var _obj_w := 330.0  # (the objective box's width: its longest line's, 330 at the least; past that it cut the simulator's keys off)


func has_objective() -> bool:
	return objective != "" or not op_objs.is_empty()


## The objective as one line, for whatever else says it.
func objective_text() -> String:
	return HudObjectives.text(self)


## Where the objective box goes: under the wing roster (small screens: bottom left, clear of the radio).
func _objective_rect() -> Rect2:
	if fan:  # (no SPEED readout to stay clear of: under the roster, over the weapon panels, the clock and counters under it)
		var oh := HudObjectives.height(self) if not op_objs.is_empty() else (84.0 if objective_note != "" else 64.0)
		var clocks := 14.0 + _op_row() * op_board.size() if not op_board.is_empty() else 0.0
		return Rect2(30, minf(roster_top() + _roster_step() * (_roster_n() + 1), _col_foot() - oh - clocks), minf(_obj_w, size.x * 0.5 - _tape_out() - 40.0), oh)
	var list := HudObjectives.fit(self) if not op_objs.is_empty() else []  # (several: as many rows as there's room for)
	var more := maxf(HudObjectives.height(self) - 84.0, 0.0) if not list.is_empty() else 0.0
	var y := maxf(84.0, roster_top() + _roster_step() * (_roster_n() + 1)) if size.x >= 1200.0 else size.y - 100.0 - more
	if (y + 90.0 > size.y * 0.5 - 75.0) if list.is_empty() else not list[2]:
		y = size.y - 100.0 - more  # a long roster (a story mission's flight): clear of the speed readout
	var card := Rect2(30, y, _obj_w, (84 if objective_note != "" else 64) - (17 if objective_key == "" else 0))
	if not op_objs.is_empty():
		card.size.y = HudObjectives.height(self)
	return card  # (no second line: no gap where it was)


## Where a custom mission's clock and counters go: under the objective box, over it when that's in the bottom corner or there's no room.
func _op_board_rect() -> Rect2:
	var o := _objective_rect()
	var h := 8.0 + _op_row() * op_board.size()
	if not has_objective():
		return Rect2(o.position.x, o.position.y if fan or o.position.y < size.y * 0.5 else o.end.y - h, o.size.x, h)
	var low := not fan and o.end.y + 6.0 + h > size.y * 0.5 - 60.0
	return Rect2(o.position.x, o.position.y - 6.0 - h if low and o.position.y > size.y * 0.5 else o.end.y + 6.0, o.size.x, h)


## The objective box and the clock and counters with it: what the rest of the left side keeps clear of ([] of size: neither's up).
func _objective_area() -> Rect2:
	var r := _objective_rect() if has_objective() else Rect2()
	if op_board.is_empty():
		return r
	return _op_board_rect() if not has_objective() else r.merge(_op_board_rect())


const OP_ROW := 22.0


## A clock's or count's row: smaller under a list of objectives that's short of room.
func _op_row() -> float:
	return 18.0 if not op_objs.is_empty() and HudObjectives.fit(self)[1] else OP_ROW


func _op_board(f: Font, blink: bool) -> void:
	var r := _op_board_rect()
	_panel(r)
	_ci.draw_rect(r, Color(AMBER, 0.55), false, 1.0)
	var step := _op_row()
	var y := r.position.y + 4.0 - (OP_ROW - step) * 0.5
	for row in op_board:
		var hot := bool(row[2])
		var v := String(row[1])
		var vw := f.get_string_size(v, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		var words := String(row[0])
		_ci.draw_string(f, Vector2(r.position.x + 10.0, y + 16.0), Lang.t(words), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - vw - 34.0, _fit_px(f, words, 13, r.size.x - vw - 34.0), CYAN)
		_ci.draw_string(f, Vector2(r.end.x - 10.0 - vw, y + 17.0), v, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, (AMBER if blink else CYAN_DIM) if hot else Color.WHITE)
		y += step


## THE RING SIGHT / LORE layouts' left column, top to bottom: the radar, the roster, the objective box, (LORE: the radio log,)
## the weapon panels: where the part over the panels ends.
func _col_foot() -> float:
	return HudLore.panel_rect(size.x, size.y, 0, 1).position.y - 8.0 if lore else HudFan.panel_rect(size.x, size.y, 0, 1).position.y - 20.0


## How far out from the middle the RING SIGHT / LORE layouts' SPEED and ALT boxes reach: the side columns end short of that.
func _tape_out() -> float:
	return (HudLore.tape_dx(size.x) if lore else HudFan.tape_dx(size.x)) + 123.0


## Where a datalink picture goes (DeathCam, BreachScene, HatchCam, LaserCam, BeachFeed, a story's zoom): `r`, unless the RING
## SIGHT / LORE layouts' weapon panels have that corner; then at the foot of the screen between the two sides' panels, `left`
## the ones that stand on the left.
func inset_place(r: Rect2, left := false) -> Rect2:
	if not fan:
		return r
	var edge := (HudLore.panel_rect(size.x, size.y, 0, 0).end.x + 20.0 + HudLore.TAB_W if lore else HudFan.panel_rect(size.x, size.y, 0, 0).end.x) + 18.0
	var sz := r.size * minf(1.0, (size.x - edge * 2.0) / r.size.x)
	return Rect2(Vector2(edge if left else size.x - edge - sz.x, size.y - 40.0 - sz.y), sz)


## The radio log's width: the lines stop short of the RING SIGHT / LORE layouts' SPEED tape.
func log_w() -> float:
	var lw := minf(560.0, size.x * 0.45)
	return minf(lw, size.x * 0.5 - _tape_out() + 123.0 - 54.0) if fan else lw


## The radio log's room, bottom left (Comms._draw), in this layout: x the highest it may reach, y its foot (the line you type
## goes under that, 34 px). It ran over whatever was there: the chips over it, the lore layout's weapon panels, the objective
## box when that's down there.
func log_room(typing: bool) -> Vector2:
	if not p.alive or p.phase != "mech":
		return Vector2(0.0, size.y - 64.0)
	if lore:  # (the panels have the corner: over them)
		var top := _objective_area().end.y if has_objective() or not op_board.is_empty() else roster_top() + _roster_step() * (_roster_n() + 1) - 14.0
		return Vector2(top, _col_foot() - (34.0 if typing else 4.0))
	if fan:
		return Vector2(HudFan.panel_rect(size.x, size.y, 0, 0).end.y + 4.0, size.y - 64.0)
	var foot := size.y - 64.0
	if objective != "" and _objective_rect().position.y > size.y * 0.5:
		foot = _objective_rect().position.y - 38.0
	return Vector2(size.y * 0.5 + (226.0 if WeaponsOrder.in_play or WeaponsOrder.player_leads() else 198.0), foot)


## The size (px, at most `px`) that gets `s` inside `w`.
func _fit_px(f: Font, s: String, px: int, w: float) -> int:
	while px > 11 and f.get_string_size(Lang.t(s), HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > w:
		px -= 1
	return px


## The simulator's current objective, under the roster: what to do, and the key that does it.
func _objective(f: Font, blink: bool) -> void:
	if not op_objs.is_empty():
		HudObjectives.box(self, f, blink)
		return
	if objective == "":
		return
	_obj_w = clampf(maxf(f.get_string_size(Lang.t(objective), HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x, maxf(f.get_string_size(Lang.t(objective_key), HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x, f.get_string_size(Lang.t(objective_note), HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x)) + 20.0, 330.0, maxf(size.x * 0.5 - 320.0, 330.0))
	var r := _objective_rect()
	_panel(r)
	_ci.draw_rect(r, AMBER, false, 1.5)
	_ci.draw_string(f, r.position + Vector2(10, 18), Lang.t(objective_title), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, AMBER if blink or objective_key == "" else CYAN_DIM)
	_ci.draw_string(f, r.position + Vector2(10, 40), Lang.t(objective), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 20.0, _fit_px(f, objective, 17, r.size.x - 20.0), CYAN)
	if objective_key != "":
		_ci.draw_string(f, r.position + Vector2(10, 58), Lang.t(KeyBinds.layout_words(objective_key if objective_key_cut == "" else objective_key.replace(objective_key_cut, ""))), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 20.0, _fit_px(f, objective_key, 14, r.size.x - 20.0), AMBER)
	if objective_note != "":
		_ci.draw_string(f, r.position + Vector2(10, 77 if objective_key != "" else 60), Lang.t(objective_note), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 20.0, 14, CYAN_DIM)


static func _thou(n: int) -> String:
	var t := str(absi(n))
	var out := ""
	while t.length() > 3:
		out = "," + t.substr(t.length() - 3) + out
		t = t.substr(0, t.length() - 3)
	return ("-" if n < 0 else "") + t + out


## The evacuation's count, top centre: out of how many, the bar (out / on the road / waiting / still
## in the streets / killed / left behind), and what's breaking.
func _evac_panel(f: Font, w: float, blink: bool) -> void:
	var e := evac
	var total := maxi(int(e.get("total", 0)), 1)
	# (under the radio's comm-feed box, which takes the top centre while anyone talks)
	var r := Rect2(w * 0.5 - 310, 216, 620, 58)  # (620 wide, #20 2026-11-28: room for EVACUATED n OF total beside the convoy clock)
	_panel(r)
	_ci.draw_rect(r, CYAN_DIM, false, 1.0)
	var head := "EVACUATION - %s" % String(e.get("town", ""))
	if bool(e.get("abandoned", false)):
		head += "  (ABANDONED)"
	elif bool(e.get("closed", false)):
		head += "  (OVER)"
	_ci.draw_string(f, r.position + Vector2(10, 17), Lang.t(head), HORIZONTAL_ALIGNMENT_LEFT, 300, 13, CYAN)
	var nx := float(e.get("next", -1.0))
	var lull := float(e.get("lull", 0.0))
	if lull > 0.0:
		# (REFUGEE v3's lull, scripts/evac_pressure.gd: the BETA regrouping, the boarding sped up: its clock)
		_ci.draw_string(f, r.position + Vector2(r.size.x * 0.5 - 70, 17), Lang.t("REGROUPING - BOARD NOW %d:%02d" % [int(ceilf(lull)) / 60, int(ceilf(lull)) % 60]), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, AMBER if (lull < 6.0 and blink) else SUPPLY_GREEN)
	elif nx >= 0.0 and bool(e.get("board", false)):
		# (the last convoy boarding: its clock, louder: scripts/evac.gd board_left)
		_ci.draw_string(f, r.position + Vector2(r.size.x * 0.5 - 62, 17), Lang.t("LAST CONVOY BOARDING %d:%02d" % [int(ceilf(nx)) / 60, int(ceilf(nx)) % 60]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, RED if (nx < 10.0 and blink) else AMBER)
	elif nx >= 0.0:
		var nt := "NEXT SHIP IN" if bool(e.get("sea", false)) else "NEXT CONVOY"
		_ci.draw_string(f, r.position + Vector2(r.size.x * 0.5 - 10, 17), Lang.t("%s %d:%02d" % [nt, int(nx) / 60, int(nx) % 60]), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, AMBER if nx < 10.0 else CYAN_DIM)
	# (the Developer's playtest 2026-11-28 #20, "very confused by the evac numbers": one headline, EVACUATED n OF total, and under the
	# bar every other count by the same name and in the same colour as its piece of the bar, the zeros left out: they add up to the total)
	_ci.draw_string(f, r.position + Vector2(0, 18), Lang.t("EVACUATED %s OF %s" % [_thou(int(e.get("saved", 0))), _thou(total)]), HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 10, 16, CYAN)
	var sea := bool(e.get("sea", false))
	var segs := [[int(e.get("saved", 0)), CYAN, ""], [int(e.get("road", 0)), AMBER, "ABOARD" if sea else "ON THE ROAD"],
		[int(e.get("waiting", 0)), Color(0.85, 0.85, 0.8, 0.8), "ON THE QUAY" if sea else "WAITING"],
		[int(e.get("in_town", 0)), Color(0.55, 0.55, 0.55, 0.9), "IN TOWN"], [int(e.get("dead", 0)), RED, "KILLED"],
		[int(e.get("left", 0)), CYAN_DIM if e.get("held", false) else EVAC_LEFT_COL, "SAFE" if e.get("held", false) else "LEFT BEHIND"]]  # (held: Evac.held, the wall still up)
	var bar := Rect2(r.position + Vector2(10, 24), Vector2(r.size.x - 20, 10))
	_ci.draw_rect(bar, Color(0, 0, 0, 0.5))
	var x := bar.position.x
	for sg in segs:
		var bw := bar.size.x * float(sg[0]) / float(total)
		if bw > 0.5:
			_ci.draw_rect(Rect2(x, bar.position.y, bw, bar.size.y), sg[1])
			x += bw
	var al := String(e.get("alert", ""))
	if al != "":
		# What's breaking, in place of the counts while it's news.
		var fresh := float(e.get("alert_t", 99.0)) < 2.0
		_ci.draw_string(f, r.position + Vector2(0, 52), Lang.t(al), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 16, RED if (blink or not fresh) else AMBER)
	else:
		var items := []
		for sg in segs.slice(1):
			if int(sg[0]) > 0:
				items.append(["%s %s" % [String(sg[2]), _thou(int(sg[0]))], sg[1]])
		_evac_legend(f, r.position + Vector2(10, 50), items, 12, r.size.x - 20)
	var sl := String(e.get("sea_line", ""))
	if sl != "" and not bool(e.get("closed", false)):
		# (by sea: the ships alongside and their loads, under the panel: SHIP 4 212/420 ...)
		_ci.draw_string(f, Vector2(r.position.x, r.end.y + 16), Lang.t(sl), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 13, RED if sl.begins_with("BOARDING STOPPED") and blink else CYAN)
	if evac_note != "":
		_ci.draw_string(f, Vector2(r.position.x, r.end.y + (34 if sl != "" else 18)), Lang.t(evac_note), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 15, AMBER)


## The civilians' ledger under the debrief's table: what the sortie was for.
func _evac_ledger(f: Font, x: float, y: float) -> float:
	var e := debrief_evac
	var total := maxi(int(e.get("total", 0)), 1)
	var saved := int(e.get("saved", 0))
	_ci.draw_string(f, Vector2(x, y), Lang.t("CIVILIANS - %s" % String(e.get("town", ""))), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, CYAN_DIM)
	_ci.draw_string(f, Vector2(x, y + 30), Lang.t("EVACUATED %s OF %s  (%d%%)" % [_thou(saved), _thou(total), roundi(100.0 * saved / total)]), HORIZONTAL_ALIGNMENT_LEFT, -1, 26, CYAN)
	var bar := Rect2(x, y + 40, 760, 12)
	_ci.draw_rect(bar, Color(0, 0, 0, 0.6))
	# (#20 2026-11-28: the rest of the total by the bar's own colours, in its order; they add up to it with the evacuated)
	var segs := [[saved, CYAN, ""], [int(e.get("road", 0)), AMBER, "STILL ON THE ROAD OUT, NOT YET SAFE"], [int(e.get("dead", 0)), RED, "KILLED"],
		[int(e.get("left", 0)), EVAC_LEFT_COL, "LEFT BEHIND"], [int(e.get("held", 0)), CYAN_DIM, "SAFE BEHIND THE WALL"]]
	var bx := bar.position.x
	for sg in segs:
		var bw := bar.size.x * float(sg[0]) / float(total)
		if bw > 0.5:
			_ci.draw_rect(Rect2(bx, bar.position.y, bw, bar.size.y), sg[1])
			bx += bw
	var items := []
	for sg in segs.slice(1):
		if int(sg[0]) > 0:
			items.append(["%s %s" % [String(sg[2]), _thou(int(sg[0]))], sg[1]])
	# (burned in the lot, never away: lost too; "LOST 0" over a lot of burning buses was a lie)
	var burned := int(e.get("convoys_burned", 0))
	var nc := int(e.get("convoys", 0))
	var tail := ["CONVOYS THROUGH %d%s, LOST %d%s" % [int(e.get("convoys_out", 0)), (" OF %d" % nc) if nc > 0 else "", int(e.get("convoys_lost", 0)) + burned, (" (%d IN THE LOT)" % burned) if burned > 0 else ""]]
	if String(e.get("ships", "")) == "out":
		tail.append("THE SHIPS SAILED")
	if bool(e.get("lost_all", false)):
		tail.append("EVERY CONVOY LOST")
	elif bool(e.get("abandoned", false)):
		tail.append("THE TOWN WAS ABANDONED")
	_evac_legend(f, Vector2(x, y + 72), items, 15, 800)
	_ci.draw_string(f, Vector2(x, y + 92), Lang.t("   ".join(tail)), HORIZONTAL_ALIGNMENT_LEFT, 800, 15, CYAN_DIM)
	return 106.0


const EVAC_LEFT_COL := Color(0.62, 0.12, 0.1)  # (LEFT BEHIND: the bar's dark red, lifted enough to read as text)


## The evacuation's counts in a row, each in its bar piece's colour ([text, colour] items); the font down a size or two to fit
## max_w, never one left off (they add up to the total).
func _evac_legend(f: Font, at: Vector2, items: Array, fs: int, max_w: float) -> void:
	var texts: Array = items.map(func(it): return String(it[0]))
	var line := "   ".join(texts)
	while fs > 9 and f.get_string_size(Lang.t(line), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > max_w:
		fs -= 1
	var xx := at.x
	var gap := f.get_string_size("   ", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	for k in items.size():
		var t := String(texts[k])
		_ci.draw_string(f, Vector2(xx, at.y), Lang.t(t), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, items[k][1])
		xx += f.get_string_size(Lang.t(t), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + gap


## Propellant and jump-unit heat, under the speed readout.
func _gauges(f: Font, h: float, blink: bool) -> void:
	var x := 56.0 + _col.x
	var y := h * 0.5 + 84.0 + _col.y
	var fuel := p.propellant / 100.0
	var fcol := (HudLore.INK if lore else CYAN) if fuel > 0.3 else (AMBER if fuel > 0.12 else RED)
	var cap: float = p.prop_cap() / 100.0
	var leak: bool = PilotMech.leak_rate(p.parts, p.part_hp) > 0.0  # (its own armour: TSF STATS)
	_gauge(f, x, y, "PROPELLANT", fuel, fcol, ("%d%% LEAKING" if leak and blink else "%d%%") % roundi(p.propellant))
	if cap < 0.999:
		# (THE LEG TANKS: the capacity a lost leg took, hatched off the end of the bar, and its tank named)
		var lx := x + 2 + 186 * cap
		_ci.draw_rect(Rect2(lx, y + 6, 186 * (1.0 - cap), 6), Color(0.35, 0.08, 0.06, 0.85))
		_ci.draw_line(Vector2(lx, y + 3), Vector2(lx, y + 15), RED, 2.0)
		var which := "L+R LEG TANKS LOST" if cap < 0.5 else ("L LEG TANK LOST" if p.part_ratio("l_leg") <= 0.0 else "R LEG TANK LOST")
		if fan:
			_ci.draw_string(f, Vector2(x - 146, y + 14), Lang.t(which), HORIZONTAL_ALIGNMENT_RIGHT, 140, 11, RED)
		else:
			_ci.draw_string(f, Vector2(x + 196, y + 14), Lang.t(which), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, RED)
	var hk := p.heat / 100.0
	var hcol := RED if p.overheated else (AMBER if hk > 0.7 else (HudLore.INK if lore else CYAN))
	var label := "OVERHEAT" if p.overheated else "HEAT"
	if not p.overheated or blink:
		_gauge(f, x, y + 30.0, label, hk, hcol, "BOOST LOCKED" if p.overheated else "")
	if p.servo.strain > 0.0:
		_servo_gauge(f, x, y + 30.0, blink)


## SERVO STRAIN (ServoStrain, list item 45): the special sword moves' load, a short bar while there's any: right of the heat bar (THE
## RING SIGHT / LORE layouts: under the column's chips, its left being LORE's ALT box). Red from the top till it's drained to the
## unlock (75 %): ACTUATOR OVERLOAD - SAFETY LOCKOUT, the special moves locked (the label: SAFETY LOCKOUT, as long as the old one).
func _servo_gauge(f: Font, x: float, y: float, blink: bool) -> void:
	var sv: ServoStrain = p.servo
	var k := sv.strain / ServoStrain.TOP
	var col := RED if sv.overload else (AMBER if k > 0.7 else (HudLore.INK if lore else CYAN))
	var bx := x if fan else x + 200.0
	if fan:
		y += 130.0  # (under the weapons order's chip, +202 .. +224 of the column)
		_ci.draw_rect(Rect2(bx - 6, y - 16, 126, 34), HudLore.FILL if lore else Color(0, 0, 0, 0.35))  # (the backing the column's rows have)
	if not sv.overload or blink:
		_ci.draw_string(f, Vector2(bx, y), Lang.t("SAFETY LOCKOUT" if sv.overload else "SERVO"), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, col)
	_ci.draw_rect(Rect2(bx, y + 4, 94, 10), Color(0.02, 0.06, 0.1, 0.6))
	_ci.draw_rect(Rect2(bx, y + 4, 94, 10), col * Color(1, 1, 1, 0.6), false, 1.0)
	_ci.draw_rect(Rect2(bx + 2, y + 6, 90 * clampf(k, 0.0, 1.0), 6), col)



func _gauge(f: Font, x: float, y: float, label: String, v: float, col: Color, note: String) -> void:
	_ci.draw_string(f, Vector2(x, y), Lang.t(label), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, col)
	if note != "":
		_ci.draw_string(f, Vector2(x + 100, y), Lang.t(note), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, col)
	_ci.draw_rect(Rect2(x, y + 4, 190, 10), Color(0.02, 0.06, 0.1, 0.6))
	_ci.draw_rect(Rect2(x, y + 4, 190, 10), col * Color(1, 1, 1, 0.6), false, 1.0)
	_ci.draw_rect(Rect2(x + 2, y + 6, 186 * clampf(v, 0.0, 1.0), 6), col)


func _bomb_warning(f: Font, w: float, h: float, blink: bool) -> void:
	var b = Game.bombing
	if b == null:
		return
	if not b.active and b.lost_called:
		# (LASERJAGD's lost package: inbound like any, then the beams find it: the box goes red)
		var le: float = b.lost_eta()
		var lr := Rect2(w * 0.5 - 260, 222, 520, 50)
		if le > 0.0:
			_ci.draw_rect(lr, Color(0.0, 0.12, 0.05, 0.7))
			_ci.draw_rect(lr, CYAN, false, 2.0)
			_ci.draw_string(f, lr.position + Vector2(18, 34), Lang.t("BOMBERS INBOUND  %d:%02d" % [ceili(le) / 60, ceili(le) % 60]), HORIZONTAL_ALIGNMENT_LEFT, -1, 26, CYAN)
		elif b.lost_lost and b._lost_t < float(b._lost[-1]["hit"]) + 9.0:
			_ci.draw_rect(lr, Color(0.3, 0.04, 0.0, 0.7))
			_ci.draw_rect(lr, RED if blink else AMBER, false, 2.0)
			_ci.draw_string(f, lr.position + Vector2(18, 34), Lang.t("STRIKE PACKAGE LOST"), HORIZONTAL_ALIGNMENT_LEFT, -1, 26, RED if blink else AMBER)
		return
	if not b.active or b.eta() <= 0.0:
		return
	var safe: bool = p.agl >= Bombing.SAFE_AGL or not b.in_zone(p.pos)
	var r := Rect2(w * 0.5 - 260, 222, 520, 80)
	_ci.draw_rect(r, Color(0.0, 0.12, 0.05, 0.7) if safe else Color(0.3, 0.12, 0.0, 0.7))
	_ci.draw_rect(r, CYAN if safe else (AMBER if not blink else RED), false, 2.0)
	_ci.draw_string(f, r.position + Vector2(18, 32), Lang.t("BOMBERS INBOUND  %d:%02d" % [ceili(b.eta()) / 60, ceili(b.eta()) % 60]), HORIZONTAL_ALIGNMENT_LEFT, -1, 26, CYAN if safe else AMBER)
	var hint := ("SAFE ALTITUDE" if safe else "CLIMB ABOVE %d m  (now %d m)" % [Bombing.SAFE_AGL, roundi(p.agl)])
	if safe and bomb_safe_text != "":
		hint = bomb_safe_text
	elif not safe and bomb_go_text != "":
		hint = bomb_go_text
	_ci.draw_string(f, r.position + Vector2(18, 62), Lang.t(hint), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, CYAN if safe else (RED if blink else AMBER))


## Where the debrief's table is: its left edge, its title's baseline and the row height (row r's
## baseline is y + 126 + r * row_h). The FLIGHT RECORDER's buttons line up on it.
## A story mission's whole flight (and its rescuers) gets taller rows, each with room for how
## they died under the KIA: the table moves up to keep it all on a 720 p screen.
func debrief_geom() -> Dictionary:
	var row_h := 40.0 if results.size() <= 4 else 36.0
	var rows_h := results.size() * row_h + _other_h() + HudObjectives.debrief_h(self)
	var x := size.x * 0.5 - 420.0
	var y := minf(size.y * 0.5 - 170.0, size.y - 200.0 - rows_h)
	var reward_scale := 1.0
	if reward_area.y > 0:
		# Keep the last pilot and replay button clear above the rewards. Leave
		# the evacuation ledger and payout to their left on smaller displays.
		y = minf(y, maxf(76.0, size.y - rows_h - 140.0 - reward_area.y))
		reward_scale = clampf((size.y - y - rows_h - 140.0) / reward_area.y, 0.4, 1.0)
		x = minf(x, maxf(56.0, size.x - reward_area.x * reward_scale - 820.0))
	return {"x": x, "y": y, "row_h": row_h, "reward_scale": reward_scale}


## The other flight's block under the table: a heading and a 20 px row per pilot (0 when no other flight flew).
func _other_h() -> float:
	return 0.0 if other_rows.is_empty() else 30.0 + other_rows.size() * 20.0


## Fade to black, then the wing's results.
func _debrief(f: Font, w: float, h: float) -> void:
	_fade = minf(_fade + get_process_delta_time() / 2.0, 1.0)
	_ci.draw_rect(Rect2(0, 0, w, h), Color(0, 0, 0, _fade))
	if _fade < 1.0:
		return
	var geo := debrief_geom()
	var x: float = geo["x"]
	var row_h: float = geo["row_h"]
	var fs := 22 if results.size() <= 4 else 20
	var y: float = geo["y"]
	_ci.draw_string(f, Vector2(x, y), Lang.t(debrief_title), HORIZONTAL_ALIGNMENT_LEFT, -1, 40, CYAN)
	_ci.draw_string(f, Vector2(x, y + 34), Lang.t("%s   TIME %d:%02d" % [debrief_sub, int(mission_time) / 60, int(mission_time) % 60]), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, AMBER)
	if not grade.is_empty():
		# The mission status (MissionStatus): its own colour, under the title.
		var gc: Color = grade.get("colour", CYAN)
		var gt := "%s  -  %s   %s" % [grade.get("title", ""), grade.get("sub", ""), grade.get("title_ja", "")]
		_ci.draw_rect(Rect2(x - 6, y + 44, f.get_string_size(Lang.t(gt), HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x + 12, 28), Color(gc, 0.14))
		_ci.draw_string(f, Vector2(x, y + 65), Lang.t(gt), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, gc)
	_ci.draw_string(f, Vector2(w - 412, h - 10), Lang.t(Version.full()), HORIZONTAL_ALIGNMENT_RIGHT, 400, 12, CYAN_DIM)
	# (LASER-CLASS: the Developer 2026-10-29, "a new score category for Laser-class killed so I can see how many I bag")
	var cols := [0, 60, 260, 370, 450, 570, 660, 770]
	var heads := ["", "PILOT", "STATUS", "KILLS", "LASER-CLASS", "SHOTS", "ACCURACY", "DMG TAKEN"]
	if radio != null and radio.sortie_flight:
		heads[1] = "%s FLIGHT" % radio.flight_label()  # a sortie's FLIGHT CALLSIGN ("HAYATE FLIGHT")
	for i in heads.size():
		_ci.draw_string(f, Vector2(x + cols[i], y + 90), Lang.t(heads[i]), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, CYAN_DIM)
	for r in results.size():
		var row: Array = results[r]
		var ry := y + 126 + r * row_h
		var alive: bool = row[2]
		var col := CYAN if alive else RED
		var acc := "%d%%" % roundi(100.0 * minf(float(row[5]), float(row[4])) / float(row[4])) if int(row[4]) > 0 else "-"  # (capped: a co-op client's rounds count per BETA on the host)
		var cells := [_pilot_label(int(row[0])), row[1], "RTB" if alive else "KIA", str(row[3]), str(int(row[10])) if row.size() > 10 else "-", str(row[4]), acc, str(row[6])]
		if alive and row.size() > 8 and String(row[8]) != "":
			cells[2] = String(row[8])  # EJECTED: walked out of it
			col = AMBER
		elif not alive and row.size() > 8 and String(row[8]) == "ARRESTED":
			cells[2] = "ARRESTED"  # relieved of command (scripts/misconduct.gd)
			col = AMBER
		var over := maxf(0.0, f.get_string_size(Lang.t(cells[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x - 54.0)  # (a long label, "SHIDEN-1": out to the left)
		if row.size() > 9 and row[9] is Dictionary and not (row[9] as Dictionary).is_empty():
			# Their face beside the name: the dead as the Hall of Heroes shows them (dimmed, the black
			# ribbon); the living plain.
			var fr := Rect2(x - row_h - 6.0 - over, ry - row_h * 0.72, row_h - 2.0, row_h - 2.0)
			PilotPortrait.draw_memorial(_ci, PilotPortrait.face(row[9]), fr, not alive)
		for i in cells.size():
			var cfs := fs
			while i == 1 and cfs > 12 and f.get_string_size(Lang.t(String(cells[i])), HORIZONTAL_ALIGNMENT_LEFT, -1, cfs).x > cols[2] - cols[1] - 6:
				cfs -= 1  # (a long name + "CALLSIGN" shrinks to fit its column)
			var ctext := Lang.t(String(cells[i]))
			while i == 1 and ctext.length() > 3 and f.get_string_size(ctext, HORIZONTAL_ALIGNMENT_LEFT, -1, cfs).x > cols[2] - cols[1] - 6:
				ctext = ctext.left(ctext.length() - 3) + ".."  # (still too long at the smallest size: cut)
			_ci.draw_string(f, Vector2(x + cols[i] - (over if i == 0 else 0.0), ry), ctext, HORIZONTAL_ALIGNMENT_LEFT, -1, cfs, col)
		if not alive and row.size() > 7 and String(row[7]) != "":
			_ci.draw_string(f, Vector2(x + cols[2], ry + 14), Lang.t(String(row[7])), HORIZONTAL_ALIGNMENT_LEFT, 116, 11, Color(RED, 0.8))
		# PILOT CLASS under the name (scripts/pilot_ranks.gd); a promotion in gold.
		var pc := PilotRanks.slot_class(int(row[0]), _pilot_label(int(row[0])))
		if promotions.has(int(row[0])):
			var pr := String(promotions[int(row[0])])
			var pa := 0.65 + 0.35 * sin(t * 6.0)
			_ci.draw_string(f, Vector2(x + cols[1], ry + 14), Lang.t("PROMOTED: %s" % PilotRanks.name(pr)), HORIZONTAL_ALIGNMENT_LEFT, cols[2] - cols[1] - 4, 11, Color(1.0, 0.85, 0.3, pa))
		elif pc != "":
			_ci.draw_string(f, Vector2(x + cols[1], ry + 14), Lang.t(PilotRanks.name(pc)), HORIZONTAL_ALIGNMENT_LEFT, cols[2] - cols[1] - 4, 11, Color(PilotRanks.colour(pc), 0.85 if alive else 0.5))
	if not other_rows.is_empty():
		var oy := y + 126 + results.size() * row_h + 8.0
		_ci.draw_string(f, Vector2(x, oy), Lang.t("OTHER FLIGHT"), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, CYAN_DIM)
		for orow in other_rows:
			oy += 20.0
			var oa: bool = orow[3]
			var ofate := String(orow[6])
			var oc: Color = FRIEND_OTHER if oa and ofate == "OK" else (AMBER if oa else RED)
			var lx := minf(x, x + 54.0 - f.get_string_size(Lang.t(String(orow[1])), HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x)  # (a long label: out to the left)
			_ci.draw_string(f, Vector2(lx, oy), Lang.t(String(orow[1])), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, oc)
			_ci.draw_string(f, Vector2(x + cols[1], oy), Lang.t(String(orow[2])), HORIZONTAL_ALIGNMENT_LEFT, cols[2] - cols[1] - 6, 14, oc)
			_ci.draw_string(f, Vector2(x + cols[2], oy), Lang.t(ofate), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, oc)
			_ci.draw_string(f, Vector2(x + cols[3], oy), str(orow[4]), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, oc)
			_ci.draw_string(f, Vector2(x + cols[7], oy), str(orow[5]), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, oc)
	if promotions.has(Net.my_slot):
		# My own promotion: a banner beside the grade.
		var pt := "PROMOTED: %s" % PilotRanks.name(String(promotions[Net.my_slot]))
		var pw := f.get_string_size(Lang.t(pt), HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
		var px := x + 840.0 - pw
		_ci.draw_rect(Rect2(px - 10, y - 30, pw + 20, 40), Color(1.0, 0.8, 0.25, 0.16))
		_ci.draw_rect(Rect2(px - 10, y - 30, pw + 20, 40), Color(1.0, 0.8, 0.25, 0.8), false, 2.0)
		_ci.draw_string(f, Vector2(px, y), Lang.t(pt), HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(1.0, 0.85, 0.3))
		_ci.draw_string(f, Vector2(px, y + 20), PilotRanks.progress_shown(_promoted_rec()), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1.0, 0.85, 0.3, 0.75))
	var note_dy := 0.0
	if debrief_note != "":
		note_dy = 26.0
		_ci.draw_string(f, Vector2(x, maxf(y + 300, y + 136 + results.size() * row_h + _other_h())), Lang.t(debrief_note), HORIZONTAL_ALIGNMENT_LEFT, w - x - 20.0, 14, AMBER)
	if not debrief_evac.is_empty():
		note_dy += _evac_ledger(f, x, y + 130 + results.size() * row_h + _other_h() + note_dy) + 6.0
	if not op_all.is_empty():
		HudObjectives.debrief(self, f, x, maxf(y + 300, y + 136 + results.size() * row_h + _other_h()) + note_dy, w - x - 20.0)
		note_dy += HudObjectives.debrief_h(self)
	for dl in debrief_lines:
		_ci.draw_string(f, Vector2(x, maxf(y + 300, y + 136 + results.size() * row_h + _other_h()) + note_dy), Lang.t(String(dl[0])), HORIZONTAL_ALIGNMENT_LEFT, w - x - 20.0, 14, dl[1])
		note_dy += 22.0
	_ci.draw_string(f, Vector2(x, maxf(y + 310, y + 140 + results.size() * row_h + _other_h()) + note_dy), Lang.t("%s: return to base" % KeyBinds.short("restart") if not Net.online() or Net.role == "host" else "Waiting for the host"), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, CYAN_DIM)


## My record as it will be after this debrief's promotion (the banner's next step).
func _promoted_rec() -> Dictionary:
	if not class_after.is_empty():
		return class_after
	var r: Dictionary = Pilots.me.duplicate(true)
	r["class"] = String(promotions.get(Net.my_slot, PilotRanks.of(r)))
	return r


var class_after := {}  # my record as this debrief leaves it (main_debrief.gd _class_promotions: PilotRanks.after)


## THE THROTTLE TAPE (0.6.3 playtest: "a better visual indicator on far left or right side, showing WHERE the
## throttle is set to with speed references"): a km/h scale down the far left edge (clear of the roster,
## the SPEED block's bracket at x 40 and everything right of it) for the mode you're in, the mode's
## reference speeds marked and lettered, a hollow bug where the throttle (or the stick) is SET, a filled
## caret at the ACTUAL speed (the SPEED readout's), and the gap between them as a bar on the line (amber
## when it's wide). In _static (~15 Hz) with constant tables: nothing formatted but the SET value.
## TT_SCALE: mode -> [scale top km/h, minor tick, labelled every, [[km/h, letter], ...] references].
## NOE's settled speeds come from pilot_mech (thrust x thrust_factor = drag v^2): full throttle ~541,
## boost ~792 (damaged jump units: lower); the wheel's 10 % steps are the notches right of the line.
const TT_SCALE := {
	"WALK": [300.0, 25.0, 100.0, [[47.0, "W"], [119.0, "R"], [270.0, "B"]]],
	"JUMP": [300.0, 25.0, 100.0, [[252.0, "H"]]],
	"NOE": [850.0, 50.0, 200.0, [[541.0, "T"], [792.0, "B"]]],
	"HAF": [1300.0, 100.0, 400.0, [[1080.0, "C"], [1200.0, "B"]]],
}
const TT_LABELS := {100.0: "100", 200.0: "200", 300.0: "300", 400.0: "400", 600.0: "600", 800.0: "800", 1200.0: "1200"}
const TT_X := 26.0  # the tape's line (the SPEED bracket is at 40, the roster and objective boxes at 30)


func _tt_mode() -> String:
	if p.haf:
		return "HAF"
	if p.noe:
		return "NOE"
	if p.hover or (p.jets_lit and not p.grounded):
		return "JUMP"
	return "WALK"


## Where the throttle / stick has it going (km/h), in this mode.
func _tt_set(mode: String) -> float:
	var fwd := maxf(p._axis("back", "fwd", "w"), 0.0)
	match mode:
		"HAF":
			return (PilotMech.HAF_BOOST_SPEED if p.boosting else PilotMech.HAF_SPEED) * 3.6
		"NOE":
			var thrust := (p.mv_noe_thrust * maxf(fwd, p.cruise) + (p.mv_noe_boost if p.boosting else 0.0)) * p.thrust_factor()  # (its own: TSF STATS)
			return sqrt(maxf(thrust, 0.0) / p.noe_drag()) * 3.6  # (THE AIR DRAG TRIAL: this machine's drag)
		"JUMP":
			return (p.mv_tsa_speed if p.tsa_low else p.mv_hover_speed) * 3.6 * fwd
	var top := (p.mv_skim * p.thrust_factor() if p.boosting else (p.mv_walk if p.walk_slow or p.shield_blocking else p.mv_run)) * p.leg_factor()
	if PilotMech.crippled_legs(p.parts) > 0:
		top = p.mv_run * p.leg_factor()  # (a dead leg dragging: PilotMech's limp)
	if p.tsa_low:
		top = (p.mv_tsa_walk if p.walk_slow or p.shield_blocking else p.mv_tsa_run) * p.leg_factor()  # (the A-10's own, no skim)
	return top * 3.6 * fwd


func _throttle_tape(f: Font, h: float) -> void:
	var mode := _tt_mode()
	var sc: Array = TT_SCALE[mode]
	var vmax: float = sc[0]
	var half := clampf(h * 0.26, 150.0, 300.0)  # (scales with the screen's height)
	var top := h * 0.5 - half
	var bot := h * 0.5 + half
	# Clear of the roster and the objective box above it (both start at x 30).
	var above := roster_top() + _roster_step() * (_roster_n() + 1)
	if has_objective() or not op_board.is_empty():
		var orc := _objective_area()
		if orc.position.y < h * 0.5:
			above = maxf(above, orc.end.y)
	top = maxf(top, above + 30.0)
	var x := TT_X
	_ci.draw_rect(Rect2(0, top - 22, x + 4, bot - top + 54), Color(0, 0, 0, 0.42))
	_ci.draw_string(f, Vector2(2, top - 8), Lang.t(mode), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, CYAN)
	_ci.draw_line(Vector2(x, top), Vector2(x, bot), CYAN_DIM, 2.0)
	var v := 0.0
	while v <= vmax + 0.1:
		var yy := lerpf(bot, top, v / vmax)
		var major := is_zero_approx(fmod(v, float(sc[2])))
		_ci.draw_line(Vector2(x - (7.0 if major else 4.0), yy), Vector2(x, yy), CYAN_DIM, 2.0 if major else 1.0)
		if major and v > 0.0 and TT_LABELS.has(v):
			_ci.draw_string(f, Vector2(0, yy + 4), Lang.t(TT_LABELS[v]), HORIZONTAL_ALIGNMENT_RIGHT, x - 9.0, 9 if v >= 1000.0 else 10, CYAN)
		v += float(sc[1])
	if mode == "NOE":  # the wheel's notches: where each 10 % of throttle settles (thrust ~ v^2)
		var full := sqrt(p.mv_noe_thrust * p.thrust_factor() / p.noe_drag()) * 3.6
		for k in range(1, 11):
			var ny := lerpf(bot, top, full * sqrt(k / 10.0) / vmax)
			_ci.draw_line(Vector2(x + 1, ny), Vector2(x + 4, ny), CYAN_DIM, 1.0)
	for rf in sc[3]:
		var ry := lerpf(bot, top, clampf(float(rf[0]) / vmax, 0.0, 1.0))
		_ci.draw_line(Vector2(x - 10, ry), Vector2(x + 3, ry), CYAN, 2.0)
		_ci.draw_string(f, Vector2(x + 3, ry - 3), Lang.t(rf[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, CYAN)
	var set_v := _tt_set(mode)
	var act := p.speed_kmh()
	var sy := lerpf(bot, top, clampf(set_v / vmax, 0.0, 1.0))
	var ay := lerpf(bot, top, clampf(act / vmax, 0.0, 1.0))
	# The gap: a bar on the line from the actual to the set, amber when it's wide (still spooling up,
	# or the airbrake / a climb eating it).
	var wide := absf(set_v - act) > vmax * 0.12
	_ci.draw_line(Vector2(x, sy), Vector2(x, ay), AMBER if wide else CYAN, 4.0)
	# SET: a hollow bug right of the line (amber on boost); ACTUAL: the filled caret left of it (as the ALT ladder's).
	_ci.draw_polyline(PackedVector2Array([Vector2(x + 9, sy - 7), Vector2(x + 2, sy), Vector2(x + 9, sy + 7), Vector2(x + 9, sy - 7)]), AMBER if p.boosting else CYAN, 2.0)
	_ci.draw_colored_polygon(PackedVector2Array([Vector2(x - 1, ay), Vector2(x - 13, ay - 6), Vector2(x - 13, ay + 6)]), CYAN)
	_ci.draw_string(f, Vector2(2, bot + 16), Lang.t("SET"), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, CYAN_DIM)
	_ci.draw_string(f, Vector2(2, bot + 28), Lang.t(str(roundi(set_v))), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, AMBER if p.boosting else CYAN)


func _alt(f: Font, w: float, h: float) -> void:
	var x := w - 230.0
	var y := h * 0.5
	_bracket(Vector2(w - 70, y - 70), 120, true)
	_ci.draw_string(f, Vector2(x + 50, y - 44), Lang.t("ALT"), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, CYAN)
	_ci.draw_string(f, Vector2(x + 30, y + 18), "%d" % roundi(p.agl), HORIZONTAL_ALIGNMENT_RIGHT, 110, 64, CYAN)
	_ci.draw_string(f, Vector2(x + 146, y + 18), "m", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, CYAN)
	# Laser ceiling: how much sky is left above you.
	var room := lasers.margin
	var col := CYAN if room > LaserNet.MARGIN_EXPOSURE else (AMBER if room > LaserNet.MARGIN_WARN else RED)
	var txt := "CEIL  ----" if room > 900.0 else "CEIL  %+d m" % int(lasers.room_m())
	_ci.draw_string(f, Vector2(x + 40, y + 48), Lang.t(txt), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, col)
	# Which ceiling it is (LaserNet.ceil_src): the standing ops ceiling, or a confirmed group's sight.
	if lasers.ceil_src > 0 and room <= 900.0 and not lasers_unknown:
		var conf := lasers.ceil_src == 2
		_ci.draw_string(f, Vector2(w - 330, y + 112), Lang.t(("LASER CEILING %d m - CONFIRMED" if conf else "OPS CEILING %d m") % roundi(lasers.ceil_label)),
			HORIZONTAL_ALIGNMENT_RIGHT, 310, 15, AMBER if conf else CYAN_DIM)
	if not p.noe and not p.grounded:
		# Jump mode in the air: vertical speed, amber when coming down hard enough to hurt.
		var vs := p.vel.y
		_ci.draw_string(f, Vector2(x + 40, y + 70), Lang.t("VS  %+d m/s" % roundi(vs)), HORIZONTAL_ALIGNMENT_LEFT, -1, 18,
			AMBER if -vs > PilotMech.LAND_SAFE and not (p.hover and p.hover_assist) else CYAN)
	# Ladder: 0..60 m above ground, with the ceiling line.
	var lx := w - 50.0
	var top := y - 160.0
	var bot := y + 160.0
	_ci.draw_line(Vector2(lx, top), Vector2(lx, bot), CYAN_DIM, 2.0)
	for m in range(0, 61, 10):
		var yy := lerpf(bot, top, m / 60.0)
		_ci.draw_line(Vector2(lx - 8, yy), Vector2(lx, yy), CYAN_DIM, 2.0)
	var me := lerpf(bot, top, clampf(p.agl / 60.0, 0.0, 1.0))
	_ci.draw_colored_polygon(PackedVector2Array([Vector2(lx - 4, me), Vector2(lx - 18, me - 7), Vector2(lx - 18, me + 7)]), CYAN)
	if p.noe and p.assist:
		var hy := lerpf(bot, top, clampf(p.noe_agl / 60.0, 0.0, 1.0))
		_ci.draw_line(Vector2(lx + 4, hy), Vector2(lx + 16, hy), AMBER, 3.0)  # height the assist holds
	var ceil_agl := p.agl + room
	if ceil_agl < 60.0:
		var cy := lerpf(bot, top, clampf(ceil_agl / 60.0, 0.0, 1.0))
		_ci.draw_rect(Rect2(lx - 26, top, 30, cy - top), Color(1, 0.15, 0.1, 0.25))
		_ci.draw_line(Vector2(lx - 30, cy), Vector2(lx + 6, cy), RED, 3.0)


const COMPASS := {0: "N", 45: "NE", 90: "E", 135: "SE", 180: "S", 225: "SW", 270: "W", 315: "NW"}


func _heading(f: Font, w: float) -> void:
	var cx := w * 0.5
	var y := 40.0
	_ci.draw_line(Vector2(cx - 260, y + 14), Vector2(cx + 260, y + 14), CYAN_DIM, 2.0)
	var hd := fposmod(-rad_to_deg(p.yaw), 360.0)
	for k in range(-40, 41, 5):
		var deg := floorf(hd / 5.0) * 5.0 + k
		var x := cx + (deg - hd) * 6.5
		if absf(x - cx) > 260:
			continue
		var tall := 10.0 if int(deg) % 15 == 0 else 5.0
		_ci.draw_line(Vector2(x, y + 14 - tall), Vector2(x, y + 14), CYAN_DIM, 2.0)
		if int(deg) % 45 == 0:
			var key := int(fposmod(deg, 360.0))
			_ci.draw_string(f, Vector2(x - 20, y - 2), Lang.t(COMPASS.get(key, "")), HORIZONTAL_ALIGNMENT_CENTER, 40, 16, CYAN)
	_ci.draw_colored_polygon(PackedVector2Array([Vector2(cx, y + 16), Vector2(cx - 7, y + 26), Vector2(cx + 7, y + 26)]), CYAN)
	# Commanded heading: where the mouse has told the mech to turn.
	var lead := rad_to_deg(wrapf(p.yaw - p.yaw_target, -PI, PI))
	var tx := cx + clampf(lead * 6.5, -260, 260)
	if absf(lead) > 1.0:
		_ci.draw_rect(Rect2(tx - 3, y + 2, 6, 12), AMBER)




var _sg_w := 0.0  # (the cursor on the barrel of the sword hand gun, Weapons.swing_gun)
var _sg_i := 0


## The TSF body view with the LORE layout picked: it's the seat's HUD too.
func _seat_lore() -> bool:
	return p != null and cockpit != null and p.phase == "mech" and int(Game.gfx("hudstyle")) == 2  # (any cockpit layout: 0.7.4 shipped "the LORE HUD works in the cockpit too"; master had it for the TSF BODY layout only)


func _reticle(f: Font, w: float, h: float) -> void:
	_ret_at = Vector2(-1e6, -1e6)  # (none drawn unless it gets there: _fp_marker)
	var c := Vector2(w * 0.5, h * 0.5)
	var ba: Vector2 = p.blade_aim() + weapons.sway  # (the blade cursor moves the reticle across the still view; a mod gun's sway)
	var aim_dir := Basis.from_euler(Vector3(ba.x, ba.y, 0)) * Vector3.FORWARD
	var third := world_cam != null and world_cam.current and world_cam.is_inside_tree()
	var zoomed: bool = Game.zoom != null and Game.zoom.aiming()
	if zoomed:
		# Zoomed in (Z): the zoom's crosshair, the middle of the screen, is the aim; no reticle of ours (the Developer 2026-12-17: "main
		# reticle also shouldnt appear whilst the zoom is zoomed in"). What's told beside the reticle (the range, the hits, IFF) is told there.
		third = false
	elif third:
		# Third person (F3 / F4): the reticle on the aim's ray from the chase camera (Weapons.aim_from: the guns' aim point is
		# traced along it, so they converge on what's under it; the Developer 2026-11-16: "is it possible to aim properly
		# 3rd person?", and the pintles landing below it). A ray through the camera is one point on the screen whatever the
		# range: steady (no jumps as the point flicks between a BETA, the ground behind it and the fallback: "very twitchy").
		var sp := _proj(world_cam.global_position + Game.origin + weapons.aim_dir() * 1000.0)
		if sp.z < 0.0:
			return
		c = Vector2(sp.x, sp.y)
	elif cockpit.pilot_cam.is_position_behind(aim_dir * 50.0):
		return  # free-looking away (V): the reticle stays on the guns' real aim, out of view
	else:
		c = cockpit.pilot_cam.unproject_position(aim_dir * 50.0)
	# (the sword hand's gun mid-move, Weapons.swing_gun: the cursor where its barrel points, eased there and back)
	var sg: int = weapons.swing_gun()
	_sg_w = move_toward(_sg_w, 1.0 if sg >= 0 else 0.0, get_process_delta_time() * 12.0)
	if sg >= 0:
		_sg_i = sg
	if _sg_w > 0.0 and weapons.model != null and not zoomed:
		var mz: Vector3 = weapons.model.rifle_muzzle(_sg_i) + Game.origin
		var ap0: Vector3 = weapons._aim_point
		var rng0 := clampf(mz.distance_to(ap0), 60.0, 800.0) if ap0 != Vector3.ZERO else 300.0
		var bp := _proj(mz + weapons.model.rifle_bore(_sg_i) * rng0)
		if bp.z > 0.0:
			c = c.lerp(Vector2(bp.x, bp.y), SwordMoves.soft(_sg_w))
	# IFF (Weapons.iff): a friendly in the line of fire turns it IFF green and the guns are held;
	# a swarmed one in the line: amber, the inhibit lifted to shoot the clingers off.
	var col := CYAN
	if weapons.iff == Weapons.IFF_HOLD:
		col = IFF_GREEN
	elif weapons.iff == Weapons.IFF_OVERRIDE:
		col = AMBER
	if third:  # (every third-person HUD, the Developer 2026-11-27: "it helps not lose the aiming reticle"; the cockpit keeps the thin mark alone)
		HudFan.ring(self, c, col)
	_ret_at = c
	_reticle_mark(c, col, third)
	_hit_marks(c)
	# The range to what's under the reticle (the guns' aim point): amber on a BETA.
	var ap: Vector3 = weapons._aim_point
	if ap != Vector3.ZERO:
		var rng := roundi(p.pos.distance_to(ap))
		var on_beta := not weapons._aim_ground
		var txt := ("%d m" % rng) if (on_beta or rng < 590) else "--- m"
		_ci.draw_string(f, c + Vector2(40, -30), Lang.t(txt), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, AMBER if on_beta else Color(col, 0.8))
	if weapons.blade_out and Game.sword != null:
		# The Type-79 out (SwordCqb): the reach against the range to what's under the reticle (amber with a
		# BETA in reach). (The cut's predicted path, drawn as a hologram, was taken out: the Developer
		# 2026-10-16; it also cost a 30+ ms stall on its first draw and 5-7 ms a frame while held.)
		var sw = Game.sword
		var reach: float = sw.reach()
		var gap := Vector2(p.pos.x - ap.x, p.pos.z - ap.z).length() if ap != Vector3.ZERO else INF
		var in_reach := ap != Vector3.ZERO and not weapons._aim_ground and gap <= reach
		var bc := Color(1.0, 0.62, 0.15) if in_reach else Color(col, 0.75)
		var rng_txt := ("%d m" % roundi(gap)) if gap < 900.0 else "---"
		_ci.draw_string(f, c + Vector2(-110, 64), Lang.t(("IN REACH   %s / %d m" if in_reach else "BLADE   %s / reach %d m") % [rng_txt, roundi(reach)]), HORIZONTAL_ALIGNMENT_CENTER, 220, 15, bc)
	if Game.sword != null and not (Game.sword.slock as Dictionary).is_empty():
		# THE SOFT LOCK (SwordCqb): the target of a chambered blade or a knife held ready bracketed, a line to it from the reticle, its range.
		var lk: Dictionary = Game.sword.slock
		var lp := _proj(lk["at"])
		if lp.z > 0.0:
			var lc := Vector2(lp.x, lp.y)
			var hs := clampf(float(lk.get("r", 4.0)) / maxf(float(lk["d"]), 8.0) * 900.0, 22.0, 90.0)
			var tk := hs * 0.4
			for sx: float in [-1.0, 1.0]:
				for sy: float in [-1.0, 1.0]:
					var cn := lc + Vector2(sx, sy) * hs
					_ci.draw_line(cn, cn - Vector2(sx * tk, 0), AMBER, 2.5)
					_ci.draw_line(cn, cn - Vector2(0, sy * tk), AMBER, 2.5)
			if lc.distance_to(c) > hs + 12.0:
				_ci.draw_line(c + (lc - c).normalized() * 30.0, lc - (lc - c).normalized() * hs, Color(AMBER, 0.45), 1.5)
			_ci.draw_string(f, lc + Vector2(-80, hs + 20), Lang.t("LOCK   %d m" % roundi(float(lk["d"]))), HORIZONTAL_ALIGNMENT_CENTER, 160, 15, AMBER)
	if weapons.iff == Weapons.IFF_HOLD:
		_ci.draw_arc(c, 40, 0, TAU, 32, Color(col, 0.5), 1.5)
		_ci.draw_rect(Rect2(c + Vector2(-190, -98), Vector2(380, 44)), Color(0.02, 0.06, 0.1, 0.7))
		_ci.draw_string(f, c + Vector2(-190, -78), Lang.t("IFF — FRIENDLY IN LINE OF FIRE"), HORIZONTAL_ALIGNMENT_CENTER, 380, 18, col)
		_ci.draw_string(f, c + Vector2(-190, -58), "射線上友軍", HORIZONTAL_ALIGNMENT_CENTER, 380, 16, col)
	elif weapons.iff == Weapons.IFF_OVERRIDE:
		_ci.draw_rect(Rect2(c + Vector2(-190, -98), Vector2(380, 44)), Color(0.02, 0.06, 0.1, 0.7))
		_ci.draw_string(f, c + Vector2(-190, -78), Lang.t("IFF OVERRIDE — CLEAR THE CLINGERS"), HORIZONTAL_ALIGNMENT_CENTER, 380, 18, col)
		_ci.draw_string(f, c + Vector2(-190, -58), Lang.t("IFF解除 — 取り付きを排除せよ"), HORIZONTAL_ALIGNMENT_CENTER, 380, 16, col)
	if weapons.no_arc:
		_ci.draw_string(f, c + Vector2(-70, 62), Lang.t("PINTLES NO ARC"), HORIZONTAL_ALIGNMENT_CENTER, 140, 18, AMBER)
	_jam_pips(f, c, w, h)


var _ret_at := Vector2(-1e6, -1e6)  # where _reticle drew the reticle this frame (far off: none)


## THE FLIGHT PATH MARKER (0.7.10, E桐子's proposal "Expanding TSF aerodynamics"; the Developer 2026-12-21: "flight path marker
## and directional drag as a trial"; SETTINGS > HUD & CAMERA > FLIGHT PATH MARKER, Game.fp_marker): where the machine is
## actually going, apart from where it points and aims: a small circle with two wings and a fin (an aircraft HUD's velocity
## vector). Flying backwards (the way it's going behind the view): a crossed circle where the line it's coming back along
## meets the screen. Off the screen: held at its edge, dimmer. In NOE, HAF and in the air on the units, from FP_MIN; faint
## close to the reticle, so it never muddies the aim. Drawn upright on the screen, any roll. THE COLLISION WARNING
## (CollisionWarn.on) turns it red and full strength, drawn even with this setting off; fp_at / fp_caged tell it where.
const FP_MIN := 15.0  # m/s (54 km/h)
const FP_R := 8.0
const FP_CAGE := Vector2(0.27, 0.2)  # (of the screen: off the view it stops at this box, inside the SPEED / ALT panels, not hidden behind them)
var fp_at := Vector2(-1e6, -1e6)  # where the marker was drawn this frame (off the screen: none)
var fp_caged := false  # ... held at the cage's edge, or the crossed circle (flying backwards): not the way ahead


func _fp_marker(w: float, h: float) -> void:
	fp_at = Vector2(-1e6, -1e6)
	var cw := CollisionWarn.on
	if not (Game.fp_marker or cw) or not p.alive or p.phase != "mech" or (p.grounded and not p.noe):
		return
	if Game.zoom != null and Game.zoom.aiming():
		return
	var v: Vector3 = p.vel
	var spd := v.length()
	if spd < FP_MIN:
		return
	var dir := v / spd
	var third := world_cam != null and world_cam.current and world_cam.is_inside_tree()
	var from: Vector3 = (world_cam.global_position + Game.origin) if third else p.origin()
	var q := _proj(from + dir * 3000.0, true)
	var back := false
	if q.z <= 0.0:
		var qb := _proj(from - dir * 3000.0, true)
		if qb.z > 0.0:
			q = qb
			back = true
	var at := Vector2(q.x, q.y)
	var caged := false
	if q.z <= 0.0:
		# (straight across the view either way: at the edge, the side it's going)
		var d := Vector2(q.x, q.y)
		d = d.normalized() if d.length_squared() > 0.000001 else Vector2.RIGHT
		at = Vector2(w * 0.5, h * 0.5) + d * maxf(w, h)
	var lo := Vector2(w * FP_CAGE.x, h * FP_CAGE.y)
	var hi := Vector2(w * (1.0 - FP_CAGE.x), h * (1.0 - FP_CAGE.y))
	if at.x < lo.x or at.y < lo.y or at.x > hi.x or at.y > hi.y:
		var mid := Vector2(w * 0.5, h * 0.5)
		var d := at - mid
		var k := minf(absf((hi.x - mid.x) / d.x) if absf(d.x) > 0.001 else INF, absf((hi.y - mid.y) / d.y) if absf(d.y) > 0.001 else INF)
		at = mid + d * minf(k, 1.0)
		caged = true
	fp_at = at
	fp_caged = caged or back
	var col := RED if cw else (HudLore.INK if lore else CYAN)
	var near := at.distance_to(_ret_at)
	var a := (0.9 if back or cw else lerpf(0.3, 0.9, clampf((near - 30.0) / 60.0, 0.0, 1.0))) * (0.55 if caged else 1.0)  # (going backwards along the aim: not dimmed)
	var xf := Transform2D(0.0, at)
	_ci.draw_mesh(_fp_mesh(back, true), null, xf, Color(0.0, 0.04, 0.07, 0.4 * a))
	_ci.draw_mesh(_fp_mesh(back, false), null, xf, Color(col, a))


## The marker's strokes, white, built once and only moved and tinted after (as the smoothed draw_arc / draw_line it was: ten draw calls and
## their buffers made again every frame, ~3% of the fly-through's fps, perf 2026-12-22). The same feathered edge: FP_FEATHER px to nothing.
const FP_FEATHER := 0.9
const FP_CORE := Vector2(0.33, 0.88)  # (the tint's, the dark edge's)
static var _fp_meshes := {}


static func _fp_mesh(back: bool, dark: bool) -> ArrayMesh:
	var k := (2 if back else 0) + (1 if dark else 0)
	if _fp_meshes.has(k):
		return _fp_meshes[k]
	_fp_meshes[k] = _fp_build(back, FP_CORE.y if dark else FP_CORE.x, FP_FEATHER)
	return _fp_meshes[k]


## hw: half the full-strength core's width; feather: px from there to nothing.
static func _fp_build(back: bool, hw: float, feather: float) -> ArrayMesh:
	var vs := PackedVector2Array()
	var cs := PackedColorArray()
	var ix := PackedInt32Array()
	# The ring: four circles, clear / full / full / clear.
	var rs := [FP_R - hw - feather, FP_R - hw, FP_R + hw, FP_R + hw + feather]
	for i in 21:
		var u := Vector2.from_angle(TAU * i / 20.0)
		for j in 4:
			vs.append(u * float(rs[j]))
			cs.append(Color(1, 1, 1, 1.0 if j in [1, 2] else 0.0))
			if i < 20 and j < 3:
				var b := i * 4 + j
				ix.append_array([b, b + 1, b + 5, b, b + 5, b + 4])
	var x := FP_R * 0.7071
	var ls := [[Vector2(-x, -x), Vector2(x, x)], [Vector2(-x, x), Vector2(x, -x)]] if back else \
			[[Vector2(-FP_R, 0), Vector2(-FP_R - 11.0, 0)], [Vector2(FP_R, 0), Vector2(FP_R + 11.0, 0)], [Vector2(0, -FP_R), Vector2(0, -FP_R - 7.0)]]
	for l in ls:
		# A line: a 4 x 4 grid, clear round its rim.
		var d: Vector2 = (l[1] - l[0]).normalized()
		var n := d.orthogonal()
		var b0 := vs.size()
		for i in 4:
			var along: Vector2 = [l[0] - d * feather, l[0], l[1], l[1] + d * feather][i]
			for j in 4:
				vs.append(along + n * float([-hw - feather, -hw, hw, hw + feather][j]))
				cs.append(Color(1, 1, 1, 1.0 if i in [1, 2] and j in [1, 2] else 0.0))
				if i < 3 and j < 3:
					var b := b0 + i * 4 + j
					ix.append_array([b, b + 1, b + 5, b, b + 5, b + 4])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_COLOR] = cs
	arr[Mesh.ARRAY_INDEX] = ix
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return am


## The reticle (the Developer 2026-11-16: "a nicer quality targeting reticle"; then "thinner so its not as obtrusive ...
## maybe animated and cool"): three thin arcs turning slowly round a small pip, fine ticks on the cross outside them. On a
## BETA it tightens, turns amber, spins faster and four corner brackets close in (the lock); each round fired blooms it
## out a little (ret_kick, from Weapons.fired in main.gd). A faint dark outline under everything for bright sky.
var ret_kick := 0.0
var _ret_lock := 0.0
var _ret_spin := 0.0


## `third`: the third-person views' bolder mark (the Developer 2026-11-16: "I keep losing it on screen ... for 3rd person, a
## thicker one is probably needed"): over the busy world, not the cockpit glass, the thin one went missing. Same shape,
## heavier strokes, a darker halo and a bigger centre dot; the cockpit keeps the thin one.
func _reticle_mark(c: Vector2, col: Color, third := false) -> void:
	if Game.zoom != null and Game.zoom.aiming():
		return  # (the zoom's crosshair instead: _reticle)
	var dt := get_process_delta_time()
	ret_kick = maxf(ret_kick - dt * 4.0, 0.0)
	var on_beta: bool = weapons._aim_point != Vector3.ZERO and not weapons._aim_ground
	_ret_lock = move_toward(_ret_lock, 1.0 if on_beta else 0.0, dt * 5.0)
	_ret_spin = fmod(_ret_spin + dt * (0.45 + 1.8 * _ret_lock), TAU)
	var lk := smoothstep(0.0, 1.0, _ret_lock)
	var tint := col.lerp(AMBER, lk * 0.85) if col == CYAN else col  # (IFF's green / amber stay as they are)
	var r := lerpf(24.0, 18.0, lk) + 8.0 * ret_kick
	var dark := Color(0.0, 0.04, 0.07, 0.6 if third else 0.32)
	var th := 2.6 if third else 1.0  # (stroke weight)
	for pass_i in 2:
		var o := pass_i == 0
		var k := dark if o else tint
		var wd := (2.6 if third else 1.6) if o else 0.0
		for i in 3:  # the turning arcs
			var a0 := _ret_spin + i * TAU / 3.0
			_ci.draw_arc(c, r, a0, a0 + 1.25, 16, k, 1.1 * th + wd, true)
		for i in 4:  # the fixed cross ticks, outside
			var d := Vector2.from_angle(i * PI * 0.5)
			_ci.draw_line(c + d * (r + 9.0), c + d * (r + 19.0), Color(k, k.a * (1.0 if o or third else 0.8)), 1.0 * th + wd, true)
		_ci.draw_circle(c, (2.6 if third else 1.4) + wd * 0.6, k, true, -1.0, true)
	if lk > 0.01:  # the lock: corner brackets closing in, turning the other way
		var rb := lerpf(r + 26.0, r + 8.0, lk)
		for i in 4:
			var a := -_ret_spin * 0.6 + PI * 0.25 + i * PI * 0.5
			var at := c + Vector2.from_angle(a) * rb
			var u := Vector2.from_angle(a + 2.5) * 6.0
			var v := Vector2.from_angle(a - 2.5) * 6.0
			if third:
				_ci.draw_polyline(PackedVector2Array([at + u, at, at + v]), Color(dark, lk * dark.a), 3.0 + 2.6, true)
			_ci.draw_polyline(PackedVector2Array([at + u, at, at + v]), Color(tint, lk), 3.0 if third else 1.2, true)


## HIT MARKERS round the reticle (the Developer 2026-11-16, for third person and the cockpit alike): four short ticks on
## each of your rounds into a BETA (amber on a weak point or a bare back, dim off a Destroyer's crest), a red X opening out
## on a kill. Swarm.mark_* (set in swarm_damage.hit).
func _hit_marks(c: Vector2) -> void:
	var sw = Game.swarm
	if sw == null:
		return
	var now := Time.get_ticks_msec()
	var ka := 1.0 - float(now - int(sw.mark_kill_ms)) / 450.0
	var ha := 1.0 - float(now - int(sw.mark_hit_ms)) / 170.0
	if ka > 0.0:
		var r0 := 12.0 + 8.0 * (1.0 - ka)
		for a in [PI * 0.25, PI * 0.75, PI * 1.25, PI * 1.75]:
			var d := Vector2(cos(a), sin(a))
			_ci.draw_line(c + d * r0, c + d * (r0 + 16.0), Color(RED, ka), 3.0)
	elif ha > 0.0:
		var hc := Color(0.55, 0.6, 0.65, ha * 0.7) if sw.mark_glance else (Color(AMBER, ha) if sw.mark_weak else Color(1, 1, 1, ha))
		for a in [PI * 0.25, PI * 0.75, PI * 1.25, PI * 1.75]:
			var d := Vector2(cos(a), sin(a))
			_ci.draw_line(c + d * 11.0, c + d * 21.0, hc, 2.0)


## The held block's mark (the Developer 2026-10-16: it must read as blocking, not just holding the sword
## ready): heavy corner brackets closing in round the reticle, a crossbar between them, the word under it.
func _block_brackets(c: Vector2, col: Color, grow := 1.0) -> void:
	var r := 88.0 * grow
	var arm := 26.0
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var p := c + Vector2(sx * r, sy * r * 0.62)
			_ci.draw_line(p, p - Vector2(sx * arm, 0), col, 4.0)
			_ci.draw_line(p, p - Vector2(0, sy * arm), col, 4.0)
	_ci.draw_line(c + Vector2(-r * 0.55, -r * 0.35), c + Vector2(r * 0.55, r * 0.35), Color(col, 0.35), 3.0)


## A JAMMED pintle (Weapons): a small amber pip where its rounds are really going, tied to the
## reticle by a faint line, so the pilot sees it trailing and sticking off the aim point.
func _jam_pips(f: Font, c: Vector2, w: float, h: float) -> void:
	if not weapons.use_pintles or (Game.zoom != null and Game.zoom.aiming() and weapons.chase_aim()):  # (the zoom's picture isn't this view's)
		return
	for i in 2:
		if weapons.player.pintle_state(i) != 1:
			continue
		var q := _proj(weapons.pintle_impact_point(i))
		if q.z <= 0.0:
			continue
		var at := Vector2(q.x, q.y)
		if at.distance_to(c) > 2000.0:
			continue
		_ci.draw_line(c, at, Color(AMBER, 0.3), 1.0)
		_ci.draw_arc(at, 8.0, 0, TAU, 16, AMBER, 2.0)
		_ci.draw_line(at + Vector2(-5, -5), at + Vector2(5, 5), AMBER, 1.5)
		_ci.draw_line(at + Vector2(-5, 5), at + Vector2(5, -5), AMBER, 1.5)
		_ci.draw_string(f, at + Vector2(10, 5), Lang.t("L" if i == 0 else "R"), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, AMBER)


## THE RING SIGHT / LORE layouts: their gun panels stay up with the sword out or the rifles holstered
## (the Developer 2026-12-10: "wheres the gun hud elements", a sword drawn on the SEA WALL).
func _side_panels(f: Font, w: float, h: float) -> void:
	if lore:
		HudLore.gun_panels(self, f, w, h)
	elif fan:
		HudFan.gun_panels(self, f, w, h)


## The selected weapons and their rounds left, under the reticle.
func _weapon_text(f: Font, w: float, h: float) -> void:
	var wy := h - 228.0
	if weapons.pauldron != null:
		_rack_row(f, w, h)
	if weapons.aux != null:
		_aux_row(f, w, h)
	if weapons.holstered and not weapons.blade_out:  # the rifles on the hips (SwordCqb, 6), the hands empty
		if not p.haul:  # (THE SUPPORT CARRY: your arms are round your wingmen, there's nothing to draw)
			_ci.draw_string(f, Vector2(w * 0.5 - 260, wy), Lang.t(("UNARMED" if Game.sword.presented() else "UNARMED   (hold LMB / RMB: grab)") if Game.sword != null and Game.sword.unarmed else ("HANDS EMPTY   (hold: grab)" if weapons.model != null and weapons.model.gun_dropped[0] and weapons.model.gun_dropped[1] else "RIFLES HOLSTERED" if Game.sword != null and Game.sword.presented() else "RIFLES HOLSTERED   (hold: grab   H + click: draw)")), HORIZONTAL_ALIGNMENT_CENTER, 520, 15, AMBER)  # (520: the whole hint; at 320 it was cut off)
		var pl := _pylon_line()
		if pl != "":
			var ready: bool = Game.sword.presented()
			_ci.draw_string(f, Vector2(w * 0.5 - 220, wy + 20), Lang.t(pl), HORIZONTAL_ALIGNMENT_CENTER, 440, 14, AMBER if ready else CYAN)
		_side_panels(f, w, h)
		return
	if weapons.blade_out:  # the Type-79 in hand (SwordCqb): both hands, or one-handed with the left its own
		var sw = Game.sword
		var mv: String = "GUARD" if sw != null and sw.act == "guard" else ("PARRY" if sw != null and sw.act == "parry" else "")
		if sw != null and sw.act == "guard":
			mv = "SHIELD BLOCK" if sw.model.shield_fitted else "BLOCKING"
			_block_brackets(Vector2(w * 0.5, h * 0.5), Color(1.0, 0.62, 0.15))
		if sw != null and sw.model.shield_fitted and sw.model.shield_broken:
			mv = "SHIELD KNOCKED ASIDE"
		if sw != null and float(sw.counter_t) > 0.0:
			mv = "COUNTER!   %.1f" % float(sw.counter_t)
			_block_brackets(Vector2(w * 0.5, h * 0.5), Color(1.0, 0.25, 0.15), 1.0 + float(sw.counter_t))
		if sw != null and sw.hand_mask() != 0:  # (hand-carried: no pylon; what each hand holds, the gun's rounds)
			var hl := _hands_line(sw) + "   (NO PYLON)"
			_ci.draw_string(f, Vector2(w * 0.5 - 360, wy), Lang.t(hl), HORIZONTAL_ALIGNMENT_CENTER, 720, _fit_px(f, hl, 15, 720.0), AMBER)
		elif sw != null and not weapons.hands_full():  # (off its pylon, a gun in the other hand: its rounds and magazines too)
			var hl := _hands_line(sw) + "   [5] SHEATHE"
			_ci.draw_string(f, Vector2(w * 0.5 - 360, wy), Lang.t(hl), HORIZONTAL_ALIGNMENT_CENTER, 720, _fit_px(f, hl, 15, 720.0), AMBER)
		else:
			_ci.draw_string(f, Vector2(w * 0.5 - 160, wy), Lang.t("TYPE-79 CQB BLADE   [5] SHEATHE"), HORIZONTAL_ALIGNMENT_CENTER, 320, 15, AMBER)
		var one: bool = sw != null and sw.one_hand()
		var keys := "RMB CUT (DRAG)   LMB LEFT HAND   MMB TWO HANDS" if one else "LMB CUT (DRAG)   RMB PARRY / BLOCK   MMB ONE HAND"
		if one and sw.model.sword_hand == 0:  # (one-handed in the left: a hand-carried sword's left, the gun in the right)
			keys = "LMB CUT (DRAG)   RMB RIGHT HAND   MMB TWO HANDS"
		if one and sw.model.shield_fitted:
			keys = "%s CUT (DRAG)   %s SHIELD BLOCK   MMB BASH" % [["LMB", "RMB"][sw.model.sword_hand], ["LMB", "RMB"][sw.model.shield_side]]
		if sw != null and sw.model.sword2_held:
			keys = "LMB CUT: DRAG UP BOTH, DOWN THRUST, LEFT / RIGHT THAT SWORD   RMB BLOCK   [5+LMB / RMB] ONE AWAY"
		_ci.draw_string(f, Vector2(w * 0.5 - 200, wy + 20), Lang.t(mv if mv != "" else keys), HORIZONTAL_ALIGNMENT_CENTER, 400, 13, CYAN if mv == "" else AMBER)
		_side_panels(f, w, h)
		return
	if lore and (weapons.pintle_load != "bare" or weapons.a10 != null):  # (the A-10's rotaries are its pylon guns: list item 52)
		var rack := HudLore.panel_rect(w, h, 0, 1)
		var badge := Rect2(rack.end.x + 19, rack.position.y + 5, 86, 26)
		_ci.draw_rect(badge, HudLore.FILL)
		_ci.draw_string(f, badge.position + Vector2(0, 18), Lang.t("PINTLES ON" if weapons.use_pintles else "[T] PINTLES"), HORIZONTAL_ALIGNMENT_CENTER, 86, 13, AMBER if weapons.use_pintles else HudLore.DIM)
	elif not lore:
		_ci.draw_string(f, Vector2(w * 0.5 - 90, wy), Lang.t("ARMS + PINTLES" if weapons.use_pintles else ("ARMS" if weapons.pintle_load == "bare" else "ARMS   (T: pintles)")), HORIZONTAL_ALIGNMENT_CENTER, 180, 14, AMBER if weapons.use_pintles else CYAN_DIM)
	var smod = Game.sword.model if Game.sword != null else null
	if smod != null and smod.shield_fitted:  # (the Type-92: LMB held, the block)
		var stxt := "%s SHIELD   %s HOLD: BLOCK   MMB: BASH" % [MechV3.shield_name(smod.livery), "RMB" if smod.shield_side == 1 else "LMB"]
		if ShieldBlock.me != null and not ShieldBlock.edged(smod):
			stxt += "   PLATES %d" % ShieldBlock.me.plates  # (the Type-92's reactive plates left)
		if smod.shield_broken:
			stxt = "SHIELD KNOCKED ASIDE"
		elif smod.shield_block:
			stxt = "SHIELD BLOCK"
			_block_brackets(Vector2(w * 0.5, h * 0.5), Color(1.0, 0.62, 0.15))
		_ci.draw_string(f, Vector2(w * 0.5 - 160, wy - 20), Lang.t(stxt), HORIZONTAL_ALIGNMENT_CENTER, 320, 13, AMBER if smod.shield_block or smod.shield_broken else CYAN_DIM)
	# The rifles' fire selector, between the two gun rows' readouts (4 cycles it).
	if lore:
		HudLore.gun_panels(self, f, w, h)  # (its own WEPN MODE box)
		return
	if weapons.modes_split():  # (two kinds of gun in two modes: a line each, over PINTLES SAFE)
		for i in 2:
			var hm := weapons.hand_mode(i)
			_ci.draw_string(f, Vector2(w * 0.5 - 40, wy + 14 + i * 13), "%s %s" % ["LR"[i], Lang.t(hm)], HORIZONTAL_ALIGNMENT_CENTER, 80, 12, CYAN if hm == "AUTO" else AMBER)
	else:
		var fm := weapons.shown_mode()
		_ci.draw_string(f, Vector2(w * 0.5 - 40, wy + 20), Lang.t(fm), HORIZONTAL_ALIGNMENT_CENTER, 80, 14, CYAN if fm == "AUTO" else AMBER)
	if fan:
		HudFan.gun_panels(self, f, w, h)  # (the four panels, bottom left and right)
		return
	_gun_row(f, w, wy, "arms")
	if weapons.use_pintles:
		_gun_row(f, w, wy + 20, "pintles")


## A mod's pauldron racks (list item 32): missiles left and the salvo key, in every branch of _weapon_text (the sword out, the
## rifles holstered). Its own place in each layout, clear of the HAF line over the gun rows and the warnings under them
## (_status_lines): STANDARD (the cockpit's too) a third column right of the hand guns' row, past the right gun's SAFE tag;
## THE RING SIGHT LAYOUT a strip under the right hand gun's panel; LORE a box over the right side's top block.
func _rack_row(f: Font, w: float, h: float) -> void:
	var rk: PauldronRack = weapons.pauldron
	var txt := Lang.t(rk.hud_text())
	var empty := rk.left <= 0
	if lore:
		var top := HudLore.panel_rect(w, h, 1, 1 if weapons.pintle_load != "bare" or weapons.a10 != null else 0)
		var r := Rect2(top.end.x - 210.0, top.position.y - 34.0, 210.0, 26.0)
		_ci.draw_rect(r, HudLore.FILL_SEAT if lore_seat else HudLore.FILL)
		_ci.draw_rect(r, Color(HudLore.LINE, 0.55), false, 1.0)
		_ci.draw_string(f, r.position + Vector2(0, 18), txt, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 13, Hud.AMBER if empty else HudLore.INK)
	elif fan:
		var pr := HudFan.panel_rect(w, h, 1, 0)
		var r := Rect2(pr.position.x, pr.end.y + 5.0, pr.size.x, 20.0)
		_ci.draw_rect(r, Color(0.02, 0.06, 0.1, 0.68))
		_ci.draw_string(f, r.position + Vector2(0, 15), txt, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 13, AMBER if empty else CYAN)
	else:
		_ci.draw_string(f, Vector2(w * 0.5 + 316.0, h - 208.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, AMBER if empty else CYAN)


## THE EXTRA PYLON ARMS (AuxPylons): their mode and rounds, under the pauldron racks' place in each layout.
func _aux_row(f: Font, w: float, h: float) -> void:
	var ax: AuxPylons = weapons.aux
	var txt := Lang.t(ax.hud_text())
	var col: Color = CYAN if weapons.aux_mode == "auto" else AMBER
	if lore:
		var top := HudLore.panel_rect(w, h, 1, 1 if weapons.pintle_load != "bare" or weapons.a10 != null else 0)
		var r := Rect2(top.end.x - 210.0, top.position.y - 34.0 - (30.0 if weapons.pauldron != null else 0.0), 210.0, 26.0)
		_ci.draw_rect(r, HudLore.FILL_SEAT if lore_seat else HudLore.FILL)
		_ci.draw_rect(r, Color(HudLore.LINE, 0.55), false, 1.0)
		_ci.draw_string(f, r.position + Vector2(0, 18), txt, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 13, HudLore.INK)
	elif fan:
		var pr := HudFan.panel_rect(w, h, 1, 0)
		var r := Rect2(pr.position.x, pr.end.y + 5.0 + (25.0 if weapons.pauldron != null else 0.0), pr.size.x, 20.0)
		_ci.draw_rect(r, Color(0.02, 0.06, 0.1, 0.68))
		_ci.draw_string(f, r.position + Vector2(0, 15), txt, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 13, col)
	else:
		_ci.draw_string(f, Vector2(w * 0.5 + 316.0, h - 208.0 + (20.0 if weapons.pauldron != null else 0.0)), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, col)


func _gun_row(f: Font, w: float, wy: float, slot: String) -> void:
	var guns: Array = weapons.guns[slot]
	var gx0 := _gx if _gdx > 0.0 else w * 0.5 - 260.0
	var gstep := _gdx if _gdx > 0.0 else 300.0
	for i in 2:
		var gd: Dictionary = guns[i]
		var txt: String = gd["name"] if gd.get("melee", false) else "%s  %d" % [gd["name"], gd["left"]]
		var low: bool = not gd.get("melee", false) and int(gd["left"]) < int(gd["ammo"]) * 0.15
		var rl := Weapons.reload_phase(gd)
		var dry := false
		if gd.has("mag"):  # magazine fed: rounds in the magazine / spare magazines
			var sp := int(gd["spare"])
			low = int(gd["left"]) < int(gd["mag"]) * 0.15
			dry = int(gd["left"]) <= 0 and sp <= 0 and rl < 0.0  # (not while the last one goes in)
			if rl >= 0.0:
				txt = "%s  RELOADING" % gd["name"]
			elif dry:
				txt = ("%s  EMPTY - RESUPPLY" if gd.get("single", false) else "%s  NO AMMO") % gd["name"]
			elif int(gd["left"]) <= 0:  # empty, spares left: there's no auto-reload
				txt = "%s  EMPTY - [%s] RELOAD" % [gd["name"], KeyBinds.short("reload")]
				dry = Time.get_ticks_msec() % 600 < 300  # flashes red
			elif gd.get("single", false):  # (one magazine in the gun, no spares: the Type-87's 120 mm)
				txt = "%s  %d / %d" % [gd["name"], gd["left"], gd["mag"]]
				low = int(gd["left"]) <= 1
			else:
				txt = "%s  %d / %d MAG" % [gd["name"], gd["left"], sp] if sp > 0 else "%s  %d  LAST MAG" % [gd["name"], gd["left"]]
				low = low or sp <= 0
		if slot == "pintles":
			var pt := _pylon_txt(i)
			if pt != "":
				var pc: Color = AMBER if Game.sword != null and Game.sword.presented() and i == 1 else CYAN
				if _row_cap != null:
					_row_cap.append({"i": i, "txt": pt, "col": pc, "rl": -1.0})
					continue
				_ci.draw_string(f, Vector2(gx0 + i * gstep, wy + 20), Lang.t(pt), HORIZONTAL_ALIGNMENT_CENTER, 220, _fit_px(f, pt, 15, 220.0), pc)
				continue
		var jammed: bool = slot == "pintles" and p.pintle_state(i) == 1
		if jammed:
			txt += "  JAMMED"
			low = true
		if slot == "arms" and weapons.holstered_arm[i]:
			txt = "%s  HOLSTERED" % gd["name"]
			low = true
			if i == 0 and WeaponMeshes.two_handed(WeaponMeshes.player_type()):
				txt = "SUPPORT GRIP"  # (one gun in both hands: no left gun)
				low = false
			elif weapons.model != null and bool(weapons.model.gun_dropped[i]):
				txt = "%s HAND  EMPTY" % ["L", "R"][i]  # (fitted EMPTY in the hangar, or its gun let go: no rifle, nowhere)
				low = false
		if slot == "arms" and i == weapons.shield_arm:
			# (the shield's hand carries no rifle at all, the Developer 2026-10-28: "you can choose shield as your
			# loadout, it should stop a machinegun being in hand")
			var sh_txt := "SHIELD LOST - HAND EMPTY" if weapons.shield_melted else ("%s SHIELD" % MechV3.shield_name(weapons.model.livery) if weapons.model != null else "SHIELD")
			var sh_col: Color = AMBER if weapons.shield_melted else CYAN
			var plated: bool = not weapons.shield_melted and weapons.model != null and ShieldBlock.me != null and not ShieldBlock.edged(weapons.model)
			if plated:
				# (THE PLATES as an ammo count, the Developer 2026-11-21: "can the shield show its reactive charge plates left as an
				# ammo counter thing": "TYPE-92 SHIELD  5 / 7 PLATES" and a pip a plate under it, amber at 2, red when spent)
				var pl: int = ShieldBlock.me.plates
				var pmax := ShieldBlock.plates_of(weapons.model)  # (the shield's own count: a modded one's "plates")
				sh_txt += "  %d / %d PLATES" % [pl, pmax]
				sh_col = RED if pl <= 0 else (AMBER if pl <= 2 else CYAN)
				var px := gx0 + i * gstep + 110 - (pmax * 14 - 4) * 0.5
				for k in (0 if _row_cap != null else pmax):
					var r := Rect2(px + k * 14, wy + 25, 10, 5)
					if k < pl:
						_ci.draw_rect(r, sh_col)
					else:
						_ci.draw_rect(r, Color(sh_col, 0.6), false, 1.0)
			if _row_cap != null:
				_row_cap.append({"i": i, "txt": sh_txt, "col": sh_col, "rl": -1.0})
				continue
			_ci.draw_string(f, Vector2(gx0 + i * gstep, wy + 20), Lang.t(sh_txt), HORIZONTAL_ALIGNMENT_CENTER, 220, _fit_px(f, sh_txt, 15, 220.0), sh_col)
			continue
		if not weapons.gun_ok(slot, i):
			txt = "%s  %s" % [gd["name"], "OFFLINE" if p.downed and not (slot == "pintles" and p.pintle_state(i) == 2) else "LOST"]
		var col: Color = RED if not weapons.gun_ok(slot, i) or dry else (AMBER if low or rl >= 0.0 else CYAN)
		if weapons.safe[slot]:
			col = CYAN_DIM
		if _row_cap != null:
			_row_cap.append({"i": i, "txt": txt, "col": col, "rl": rl if weapons.gun_ok(slot, i) else -1.0})
			continue
		var x := gx0 + i * gstep
		var rs := _fit_row(f, Lang.t(txt), Lang.t(String(gd["name"])), 15, 220.0)
		_ci.draw_string(f, Vector2(x, wy + 20), rs, HORIZONTAL_ALIGNMENT_CENTER, 220, _fit_px(f, rs, 15, 220.0), col)
		if rl >= 0.0 and weapons.gun_ok(slot, i):  # the reload's progress under the row
			_ci.draw_rect(Rect2(x + 40, wy + 24, 140, 3), Color(AMBER, 0.25))
			_ci.draw_rect(Rect2(x + 40, wy + 24, 140 * rl, 3), AMBER)


## A weapon row's words in `wd` px at `px`: a long gun name cut short (an ellipsis), never the rounds after it (a mod's long
## gun name ran the ammo count off the row's end: "...60 / 1 MA"). Words that don't start with the name: as they are (the
## caller shrinks them, _fit_px).
func _fit_row(f: Font, s: String, nm: String, px: int, wd: float) -> String:
	if nm.length() < 4 or not s.begins_with(nm) or f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= wd:
		return s
	var el := "\u2026" if f.has_char(0x2026) else ".."
	var tail := s.substr(nm.length())
	var room := wd - f.get_string_size(el + tail, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var n := nm.length() - 1
	while n > 2 and f.get_string_size(nm.left(n), HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > room:
		n -= 1
	return nm.left(n).strip_edges() + el + tail


## V3 / k89 with the Type-79 (the Developer 2026-10-15: the pylons as they are, not as gun pintles):
## what pylon i carries, "" for an ordinary gun (shown as before). The right one: the sword on it, presented
## (T, the hilt up for a free hand's click) or in the hands; an empty mount: EMPTY.
func _pylon_txt(i: int) -> String:
	var sw = Game.sword
	if sw == null or sw.model == null or not sw.model.style_state.has("pylon_sword"):
		return ""
	var nm := "L PYLON" if i == 0 else "R PYLON"
	var key := MechV3.pylon_sword_key(sw.model, i)  # (THE sword: the right pylon's, or the left's when it's the only one, the Developer 2026-11-16)
	if key == "pylon_sword" and sw.hand_mask() != 0:
		return nm + "  TYPE-79"  # (a hand-carried sword's pilot: the pylon's one stays on it, a spare)
	if key == "pylon_sword":
		if sw.pylon_out(i) if sw.dual_fitted() else sw.drawn:
			return nm + "  EMPTY"
		return nm + "  TYPE-79" if sw.hands_free() else nm + "  TYPE-79 (HOLSTER FIRST)"
	if key == "pylon_sword2":  # (dual swords: the second Type-79 on the left: 2026-10-18 audit, it read EMPTY)
		return "L PYLON  EMPTY" if sw.pylon_out(0) else "L PYLON  TYPE-79"
	var gd: Dictionary = weapons.guns["pintles"][i]
	return nm + "  EMPTY" if gd.get("empty", false) else ""


## The hands in one line with a Type-79 out: "L HAND AC TYPE 87  412 / 2 MAG   R HAND TYPE-79". The gun's own words are _gun_row's
## (its magazines, RELOADING, EMPTY - [R] RELOAD: it only gave the rounds, a player 2026-12-16 "no magazines are displayed").
func _hands_line(sw) -> String:
	var mo: MechModel = sw.model
	var parts := []
	_row_cap = []
	_gun_row(null, 0.0, 0.0, "arms")
	var rows: Array = _row_cap
	_row_cap = null
	for i in 2:
		var what := "EMPTY"
		if (sw.drawn and mo.sword_held and mo.sword_hand == i) or (i == 0 and mo.sword2_held):
			what = "TYPE-79"
		elif mo.shield_fitted and mo.shield_side == i:
			what = MechV3.shield_name(mo.livery)
		elif sw.drawn and not mo.sword_one_hand and not mo.sword2_held:
			what = "TYPE-79 (2H)"
		elif not weapons.holstered_arm[i]:
			for r: Dictionary in rows:
				if int(r["i"]) == i:
					what = String(r["txt"])
		elif mo.holster_arm[i]:
			what = "RIFLE ON HIP"
		parts.append("%s HAND %s" % [["L", "R"][i], what])
	return "   ".join(parts)


## A Type-79 on each pylon (5 + LMB / RMB draws per hand: SwordCqb.toggle).
func sw_dual() -> bool:
	var sw = Game.sword
	return sw != null and sw.model != null and sw.dual_fitted() and not sw.model.shield_fitted


## The pylons in one line (with the hands empty): "" when they're ordinary gun pintles.
func _pylon_line() -> String:
	var r := _pylon_txt(1)
	if r == "":
		return ""
	var l := _pylon_txt(0)
	var k5 := KeyBinds.short("sword")
	var tail := ("   [%s] DRAW" % k5) if not sw_dual() else ("   [%s] RIGHT   [%s+%s] LEFT   [%s+both] BOTH" % [k5, k5, KeyBinds.short("fire_l"), k5])
	return (l + "   " if l != "" else "") + r + tail


## SAFE beside each weapon row whose group is on safe (per frame: it shows the moment it's flipped).
func _safe_tags(f: Font, w: float, h: float, blink: bool) -> void:
	if show_controls:
		return
	var wy := h - 228.0
	var rows := ["arms", "pintles"] if weapons.use_pintles else ["arms"]
	if fan:
		HudLore.safe_tags(self, f, w, h)  # (THE RING SIGHT / LORE layouts: by their own rows, in the bottom corners)
		rows = []
	for r in rows.size():
		if not weapons.safe[rows[r]]:
			continue
		for i in 2:
			var x := w * 0.5 - 260 + i * 300 + (-44.0 if i == 0 else 224.0)
			var y := wy + 20 + r * 20
			var tag := HudLore.safe_word(f, 14, HudLore.SAFE_MOST)  # (a longer word than ours grows away from the guns' rows)
			if i == 0:
				x -= tag[2] - 42.0
			_ci.draw_rect(Rect2(x - 2, y - 13, tag[2], 16), Color(0.02, 0.06, 0.1, 0.7))
			_ci.draw_string(f, Vector2(x, y), tag[0], HORIZONTAL_ALIGNMENT_LEFT, -1, tag[1], AMBER)
	if weapons.arms_lock != "":
		# (Prologue II's training flight: everything SAFE and locked. Said only for a moment when a
		# switch is refused or a trigger pulled: the guns' own SAFE tags stay; the screen stays clear)
		var pulled: bool = p.input_enabled and (Input.is_action_pressed("fire_l") or (Input.is_action_pressed("fire_r") and not weapons.scope_ready()))
		if pulled or Time.get_ticks_msec() - weapons.lock_ms < 3000:
			_ci.draw_string(f, Vector2(w * 0.5 - 220, h * 0.5 + 72), Lang.t("WEAPONS: SAFE (%s)" % weapons.arms_lock), HORIZONTAL_ALIGNMENT_CENTER, 440, 14, AMBER)
	elif weapons.pintle_lock != "" and weapons.pintle_load != "bare" and SimBout.live == null:
		_ci.draw_string(f, Vector2(w * 0.5 - 180, h * 0.5 + 72), Lang.t("PINTLES: SAFE (%s)" % weapons.pintle_lock), HORIZONTAL_ALIGNMENT_CENTER, 360, 14, AMBER)  # (under the reticle: clear of the key banner)
	elif not fan and not weapons.use_pintles and weapons.safe["pintles"] and weapons.pintle_load != "bare":  # (THE RING SIGHT / LORE layouts: their pylon rows' own tags say it)
		_ci.draw_string(f, Vector2(w * 0.5 - 90, wy + 40), Lang.t("PINTLES SAFE"), HORIZONTAL_ALIGNMENT_CENTER, 180, 12, AMBER)
	# The triggers on something that's all on safe: say so under the reticle.
	var held: bool = p.input_enabled and (Input.is_action_pressed("fire_l") or (Input.is_action_pressed("fire_r") and not weapons.scope_ready()))
	if held and weapons.safe["arms"] and (weapons.safe["pintles"] or not weapons.use_pintles) and blink:
		_ci.draw_string(f, Vector2(w * 0.5 - 70, h * 0.5 + 84), Lang.t("SAFE"), HORIZONTAL_ALIGNMENT_CENTER, 140, HudLore.safe_word(f, 18, 144.0)[1], AMBER)


## The waypoint, by its kind (marker_kind): "route" the plain diamond and distance, an edge arrow
## when it's off screen and over WP_ARROW_D away (2026-12-12; nothing on THE SEAWALL, its HUD rule); "spot" brackets, distance and height, ON SPOT, an edge arrow
## when it's off screen; "near" the diamond in or out of the area, IN POSITION / RETURN TO AREA,
## an edge arrow back when you're out and it's off screen.
func _waypoint(f: Font, w: float, h: float, blink: bool) -> void:
	if SimBout.live != null:
		return  # (the simulator's 4 v 4 has no route to follow)
	if _mk_wait != "" or waypoint_hidden:
		return  # (a waypoint someone is about to designate on the radio isn't there till they do: the Developer 2026-10-18, FIREFLIES #6, "waypoint appeared first before CP called in")
	var kind := marker_kind
	if kind == "spot":
		_wp_spot(f, w, h)
		return
	var goal := marker_goal and kind == "near"
	var q := _proj(_goal_at() if goal else waypoint)
	var col := AMBER
	if kind == "near":
		col = CYAN if _mk_on and not goal else AMBER
		_wp_near_chip(f, w, h, blink)
		if _mk_on and not marker_unit and not goal:
			return  # (holding the area: the chip says so, no diamond underfoot)
		if q.z <= 0.0 or not _on_screen(q, w, h, 40.0):
			if not _mk_on or goal:
				var ad := _dist_text(_near_d())
				_edge_arrow(f, q, w, h, col, ("%s %s" % [marker_label, ad]) if marker_label != "" else ad)
			return
	elif q.z <= 0.0 or not _on_screen(q, w, h, 40.0):
		if _mk_d > (WP_ARROW_D if Terrain.interior == null else WP_ARROW_HIVE) and SeawallSite.current == null:
			_edge_arrow(f, q, w, h, col, "%s %s" % [marker_label if marker_label != "" else "WAYPOINT", _dist_text(_mk_d)])
		return
	var s := Vector2(q.x, q.y)
	_ci.draw_polyline(PackedVector2Array([s + Vector2(0, -12), s + Vector2(12, 0), s + Vector2(0, 12), s + Vector2(-12, 0), s + Vector2(0, -12)]), col, 2.0)
	var dtxt := _dist_text(_mk_d) if kind == "near" or Terrain.interior != null else "%.1f km" % (_mk_d / 1000.0)
	_ci.draw_string(f, s + Vector2(-40, 30), Lang.t(dtxt), HORIZONTAL_ALIGNMENT_CENTER, 80, 15, col)
	if marker_label != "":
		# (the diamond says what it is: the 0.6.7 reports #7 / #9, "what's the yellow evac symbol here for")
		_ci.draw_string(f, s + Vector2(-120, -18), Lang.t(marker_label), HORIZONTAL_ALIGNMENT_CENTER, 240, 14, col)


## LOSING TRACK (the Developer 2026-12-12, a player who "lose[s] track of where the next laser class is, or where the
## supply containers are": "Yes, both"): an arrow at the screen's edge towards the nearest Laser-class the flight knows of
## (reported or seen: LaserNet.blob_shown), and one towards the supplies when the pilot is low. Only while the place is
## off screen: turn until the arrow goes and it's ahead. No ring on the ground, no radio line. The Laser-class inside
## TARGET_RANGE have their lock-on boxes and arrows (_priority_targets).
const WP_ARROW_D := 300.0  # m: no arrow back to a waypoint this near
const WP_ARROW_HIVE := 60.0  # ... in a Hive (its guide is never more than ~170 m on: there was never an arrow)
const LASER_ARROW_R := 6000.0
const LASER_ARROW_DT := 0.5
const LASER_ARROW_WP := 500.0  # m: the waypoint's own arrow or diamond already points there
var _la_next := 0.0
var _la_bi := -1  # (the herd it points at: another has to be a fifth nearer to take it over, so it doesn't flick)
var _la_at := Vector3.INF
var _edge_at := PackedVector2Array()  # this draw's arrows: the next one moves clear of them


func _laser_arrow(f: Font, w: float, h: float) -> void:
	if Game.swarm == null or lasers_unknown or SimBout.live != null or SeawallSite.current != null:
		return
	if t >= _la_next or t < _la_next - LASER_ARROW_DT:
		_la_next = t + LASER_ARROW_DT
		_la_at = _nearest_laser()
	if _la_at == Vector3.INF:
		return
	var d := Vector2(_la_at.x - p.pos.x, _la_at.z - p.pos.z).length()
	if d <= TARGET_RANGE:
		return
	if _mk_wait == "" and not waypoint_hidden and Vector2(_la_at.x - waypoint.x, _la_at.z - waypoint.z).length() < LASER_ARROW_WP:
		return
	var q := _proj(_la_at)
	if q.z <= 0.0 or not _on_screen(q, w, h, 40.0):
		_edge_arrow(f, q, w, h, RED, "LASER %s" % _dist_text(d))


## The nearest living Laser-class of a group on the HUD, within LASER_ARROW_R of the machine (INF: none).
func _nearest_laser() -> Vector3:
	var sw = Game.swarm
	var al := Swarm._cur._alive  # (the store's arrays by id, as _priority_targets reads them)
	var dt := Swarm._cur._det
	var pa := Swarm._cur._pos
	var bl := Swarm._cur._bl
	var of := Swarm._cur._off
	var shown := {}
	var best := Vector3.INF
	var best_d := LASER_ARROW_R * LASER_ARROW_R
	var best_b := -1
	for l in sw.lasers:
		var id: int = l["id"]
		if al[id] == 0:
			continue
		var bi: int = bl[id]
		if not shown.has(bi):
			shown[bi] = lasers.blob_shown(bi) and not bool(sw.blobs[bi].get("asleep", false))
		if not shown[bi]:
			continue
		var at: Vector3 = pa[id] if dt[id] != 0 else (sw.blobs[bi]["pos"] as Vector3) + of[id]
		var hx := at.x - p.pos.x
		var hz := at.z - p.pos.z
		var d := hx * hx + hz * hz
		if bi == _la_bi:
			d *= 0.64
		if d < best_d:
			best_d = d
			best = at
			best_b = bi
	_la_bi = best_b
	if best_b >= 0:
		best.y = Terrain.height(best.x, best.z) + 2.7
	return best


func _supply_arrow(f: Font, w: float, h: float) -> void:
	if supply_to == Vector3.INF:
		return
	var q := _proj(supply_to + Vector3.UP * 4.0)
	if q.z <= 0.0 or not _on_screen(q, w, h, 40.0):
		_edge_arrow(f, q, w, h, SUPPLY_GREEN, "SUPPLY %s" % _dist_text(Vector2(supply_to.x - p.pos.x, supply_to.z - p.pos.z).length()))


## The line's marks in the world: a bracket standing over the place, the label above it, the range under.
const NEAR_MARK_D := 1500.0  # m: a line mark this close has its words over it (_line_marks)


func _line_marks(f: Font, w: float, h: float, blink: bool) -> void:
	for mk in line_marks:
		if not bool(mk.get("world", true)):
			continue  # (the maps only: SEARCH AND DESTROY's report circles' labels, its quiet targets)
		var mp: Vector3 = mk["pos"]
		var red := String(mk.get("col", "red")) == "red"
		var col: Color = RED if red else (CYAN if String(mk.get("col", "")) == "cyan" else AMBER)
		var at := Vector3(mp.x, Terrain.height(mp.x, mp.z) + 30.0, mp.z)
		var q := _proj(at)
		var d := Vector2(mp.x - p.pos.x, mp.z - p.pos.z).length()
		if q.z <= 0.0 or not _on_screen(q, w, h, 30.0):
			continue
		var sc := Vector2(q.x, q.y)
		var hw := clampf(9000.0 / maxf(d, 400.0), 8.0, 26.0)
		_ci.draw_line(sc + Vector2(-hw, -hw * 0.6), sc + Vector2(-hw, hw * 0.6), col, 2.0)
		_ci.draw_line(sc + Vector2(hw, -hw * 0.6), sc + Vector2(hw, hw * 0.6), col, 2.0)
		_ci.draw_line(sc + Vector2(-hw, 0), sc + Vector2(hw, 0), Color(col, 0.5), 1.0)
		var tc := Color(col, 0.7) if red and blink else col
		# (the red mark's words over it, the amber's under it: the two stay apart when one stands behind the other)
		var ly := -hw - 8.0 if red else hw + 18.0
		var dy := hw + 18.0 if red else hw + 34.0
		if d < NEAR_MARK_D:
			# Near (the mark only 30 m over its ground): every word goes up over it, a size smaller, so what
			# it marks stands clear under the bracket (the Developer's round-2 shots: THE BATTERY's label
			# sat on the guns at 412 m). The red's distance under its label, the amber's stacked above.
			ly = -hw - 22.0 if red else -hw - 52.0
			dy = -hw - 8.0 if red else -hw - 38.0
		var fs := 15 if d >= NEAR_MARK_D else 13
		_ci.draw_string(f, sc + Vector2(-160, ly), Lang.t(String(mk.get("label", ""))), HORIZONTAL_ALIGNMENT_CENTER, 320, fs, tc)
		_ci.draw_string(f, sc + Vector2(-60, dy), Lang.t(_dist_text(d)), HORIZONTAL_ALIGNMENT_CENTER, 120, fs - 2, col)


func _wp_spot(f: Font, w: float, h: float) -> void:
	var at := Vector3(waypoint.x, Terrain.height(waypoint.x, waypoint.z), waypoint.z)
	var q := _proj(at)
	var col := IFF_GREEN if _mk_on else AMBER
	var dh := p.pos.y - at.y
	var lab := marker_label if marker_label != "" else "SPOT"
	if _mk_on and _mk_d < marker_r * 0.6:
		pass  # (standing on it: the chip says so; no brackets underfoot, no arrow down)
	elif q.z > 0.0 and _on_screen(q, w, h, 30.0):
		var s := Vector2(q.x, q.y)
		var k := 15.0 + (3.0 * sin(t * 7.0) if _mk_on else 0.0)
		for c in 4:
			var sx := -1.0 if c % 2 == 0 else 1.0
			var sy := -1.0 if c < 2 else 1.0
			var corner := s + Vector2(sx * k, sy * k)
			_ci.draw_line(corner, corner - Vector2(sx * 7.0, 0), col, 2.0)
			_ci.draw_line(corner, corner - Vector2(0, sy * 7.0), col, 2.0)
		var top := s.y - k - 6.0 - fmod(t * 10.0, 6.0)
		_ci.draw_polyline(PackedVector2Array([Vector2(s.x - 8, top - 8), Vector2(s.x, top), Vector2(s.x + 8, top - 8)]), col, 2.0)
		_ci.draw_circle(s, 2.0, col)
		_ci.draw_string(f, s + Vector2(-90, k + 18), Lang.t("%s  %s" % [lab, _dist_text(_mk_d)]), HORIZONTAL_ALIGNMENT_CENTER, 180, 14, col)
		_ci.draw_string(f, s + Vector2(-90, k + 34), Lang.t("HGT %+d m" % roundi(dh)), HORIZONTAL_ALIGNMENT_CENTER, 180, 13, col)
	else:
		_edge_arrow(f, q, w, h, col, "%s %s" % [lab, _dist_text(_mk_d)])
	# Under the reticle: how far to go, and ON SPOT once there.
	if _mk_on or _mk_d < 600.0:
		var r := Rect2(w * 0.5 - 150, minf(h * 0.5 + 94, h - 268), 300, 22)
		_ci.draw_rect(r, Color(0.02, 0.06, 0.1, 0.7))
		if _mk_on:
			var down: bool = p.grounded and not p.noe and not p.hover
			var a := 0.65 + 0.35 * sin(t * 7.0)
			_ci.draw_rect(r, Color(IFF_GREEN, a), false, 2.0)
			_ci.draw_string(f, r.position + Vector2(0, 17), Lang.t("ON SPOT" if down else "ON SPOT  -  SET DOWN"), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 16, Color(IFF_GREEN, a))
		else:
			_ci.draw_rect(r, AMBER, false, 1.0)
			_ci.draw_string(f, r.position + Vector2(0, 17), Lang.t("TO %s  %s   HGT %+d m" % [lab, _dist_text(_mk_d), roundi(dh)]), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 15, AMBER)


## THE GOAL MARK's place: marker_up over its ground, lower as you come right up to it (it stays on the view).
func _goal_at() -> Vector3:
	var at := marker_goal_at if marker_goal_at.is_finite() else Vector2(waypoint.x, waypoint.z)
	return Vector3(at.x, Terrain.height(waypoint.x, waypoint.z) + marker_up * clampf(_mk_d / 300.0, 0.3, 1.0), at.y)


## A near marker's distance as it's written: to the area's edge; a goal mark's to the place itself (the diamond, the
## chip and the arrow all say the same number).
func _near_d() -> float:
	return _mk_d if marker_goal else _mk_d - marker_r


func _wp_near_chip(f: Font, w: float, h: float, blink: bool) -> void:
	var r := Rect2(w * 0.5 - 150, minf(h * 0.5 + 94, h - 268), 300, 22)
	_ci.draw_rect(r, Color(0.02, 0.06, 0.1, 0.7))
	if _mk_on:
		_ci.draw_rect(r, CYAN_DIM, false, 1.0)
		_ci.draw_string(f, r.position + Vector2(0, 17), Lang.t("IN POSITION"), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 15, CYAN)
	elif (not _mk_been_in or marker_goal) and not marker_unit:
		# (on the way there: where to, how far; nothing to return to yet)
		_ci.draw_rect(r, AMBER, false, 1.0)
		_ci.draw_string(f, r.position + Vector2(0, 17), Lang.fill("TO %s   %s", [marker_label if marker_label != "" else "AREA", _dist_text(_near_d())]), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 15, AMBER)
	else:
		var txt := "RETURN TO THE FLIGHT" if marker_unit else "RETURN TO AREA"
		_ci.draw_rect(r, AMBER, false, 2.0)
		_ci.draw_string(f, r.position + Vector2(0, 17), Lang.t("%s   %s" % [txt, _dist_text(_mk_d - marker_r)]), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 16, AMBER if blink else RED)


func _dist_text(d: float) -> String:
	return "%.1f km" % (d / 1000.0) if d >= 1000.0 else "%d m" % maxi(roundi(d), 0)


func _on_screen(q: Vector3, w: float, h: float, inset: float) -> bool:
	return q.x > inset and q.x < w - inset and q.y > inset and q.y < h - inset


## A point on the HUD through the view that's on screen: the chase / outside camera when it's
## live (its viewport scaled to the HUD), else the pilot's view (the direction from the machine).
## The view's pitch, degrees over the horizon: the third-person camera's, or the pilot's eyes'.
func view_pitch() -> float:
	var fwd: Vector3
	if world_cam != null and world_cam.current and world_cam.is_inside_tree():
		fwd = -world_cam.global_basis.z
	else:
		fwd = p.basis() * -cockpit.pilot_cam.global_basis.z
	return rad_to_deg(asin(clampf(fwd.y, -1.0, 1.0)))


## (x, y, 1) in front; (camera-space x, -y, -1) behind (a direction only, for the edge arrow). Under the zoom's picture: where it is in the
## picture, or on its edge when it's out of the picture's frame (ZoomView.mark_at, player report NDIV-2J); `raw`: as the view has it.
func _proj(at: Vector3, raw := false) -> Vector3:
	var cam: Camera3D
	var pt: Vector3
	var k := Vector2.ONE
	if world_cam != null and world_cam.current and world_cam.is_inside_tree():
		cam = world_cam
		pt = Game.to_render(at)
		var vs := cam.get_viewport().get_visible_rect().size
		if vs.x > 0.0 and vs.y > 0.0:
			k = size / vs
	else:
		cam = cockpit.pilot_cam
		var to := at - p.origin() - p.basis() * Vector3(0, lerpf(15.0, 6.5, p.stance), 0)  # (from the eye: a spot close by sits where it is)
		if to.length_squared() < 0.01:
			to = Vector3(0, -1, 0)
		pt = p.basis().inverse() * to.normalized() * 50.0
	var cv := cam.global_transform.affine_inverse() * pt
	if cv.z < -0.01:
		var s := cam.unproject_position(pt) * k
		if not raw and Game.zoom != null and Game.zoom.shown:
			s = Game.zoom.mark_at(at, s)
		return Vector3(s.x, s.y, 1.0)
	return Vector3(cv.x, -cv.y, -1.0)


## How far from the middle the edge arrows stand, to the side: in from the edge, clear of the side columns, the mode
## figure over SPEED, the gauges.
static func _edge_hw(w: float) -> float:
	return maxf(w * 0.5 - 330.0, w * 0.25)


const EDGE_STEP := 46.0  # px: an arrow and its label


## An arrow at the screen's edge pointing at q (from _proj), its label under it (over it at the bottom of the screen).
func _edge_arrow(f: Font, q: Vector3, w: float, h: float, col: Color, text: String) -> void:
	var c := Vector2(w * 0.5, h * 0.5)
	var d := (Vector2(q.x, q.y) - c) if q.z > 0.0 else Vector2(q.x, q.y)
	if q.z <= 0.0:
		# Behind: off to the side it's nearer to turn to (not straight down into the cockpit frame).
		var side := 1.0 if d.x >= 0.0 else -1.0
		d = Vector2(side, clampf(d.y / (absf(d.x) + absf(d.y) + 0.001), -0.15, 0.15))
	if d.length_squared() < 0.0001:
		d = Vector2(1, 0)
	d = d.normalized()
	var hw := _edge_hw(w)
	var hh := (h * 0.5 - 150.0) if d.y > 0.0 else (h * 0.5 - 90.0)  # (clear of the cockpit's lower frame)
	var tt := minf(hw / maxf(absf(d.x), 0.001), hh / maxf(absf(d.y), 0.001))
	var at := c + d * tt
	if fan and absf(at.x - c.x) < (HudLore.tape_dx(w) if lore else HudFan.tape_dx(w)) + 210.0 and at.y > c.y - 70.0 and at.y < c.y + 72.0:
		at.y = c.y + 72.0  # (off the tapes' SPEED / ALT boxes and the lines under them: a narrow screen's arrows stand right there)
	for i in _edge_at.size():  # (two things the same way: one under the other)
		if absf(at.x - _edge_at[i].x) < 120.0 and absf(at.y - _edge_at[i].y) < EDGE_STEP - 1.0:
			at.y = _edge_at[i].y + (EDGE_STEP if d.y < 0.5 else -EDGE_STEP)
	_edge_at.append(at)
	var n := Vector2(-d.y, d.x)
	var pul := 1.0 + 0.15 * sin(t * 8.0)
	_tri[0] = at + d * 20.0 * pul
	_tri[1] = at - d * 8.0 + n * 9.0 * pul
	_tri[2] = at - d * 8.0 - n * 9.0 * pul
	_ci.draw_colored_polygon(_tri, Color(col, 0.85))
	edge_px = at
	_ci.draw_string(f, at + Vector2(-110, -20 if d.y > 0.5 else 27), Lang.t(text), HORIZONTAL_ALIGNMENT_CENTER, 220, 14, col)


## The waypoint's kind (see marker_kind). r: the spot's tolerance / the area's radius; unit: the
## area is round a moving unit (the flight); label: the spot's name on the HUD ("HARDSTAND 04").
func set_marker(kind: String, r := 0.0, unit := false, label := "") -> void:
	if kind == marker_kind and is_equal_approx(r, marker_r) and unit == marker_unit and label == marker_label:
		return
	var fresh := kind != marker_kind or not is_equal_approx(r, marker_r)
	marker_kind = kind
	marker_r = r
	marker_unit = unit
	marker_label = label
	if fresh and kind != "route" and _mk_wait == "":
		_mk_flash = 2.2
		if marker != null:
			marker.designate()


## THE GOAL MARK (a beat's "marker_goal": m up; the Developer 2026-12-14, HIVE BEACH's drift mouth: "make sure the drift mouth has
## clearer markings for where to go"): a near marker on the one place the beat is about. Its diamond, name and distance stay up
## inside the area too, standing `up` m over the ground (over an arch, clear of the fight under it), with a column of chevrons
## (WaypointMarker) down onto it; over `at` (x, z) instead of the waypoint if it's given. up <= 0: off.
func set_goal(up: float, at := Vector2.INF) -> void:
	marker_goal = up > 0.0
	marker_up = maxf(up, 0.0)
	marker_goal_at = at


## The marker waits for this radio line (a character designating it): it appears, with a
## MARKER DESIGNATED flash, when the line goes out (or after `timeout` s whatever happens).
## Call it before set_marker.
func designate(line_id: String, timeout := 10.0) -> void:
	_mk_wait = line_id
	_mk_wait_t = timeout


func _marker_update(dt: float) -> void:
	if _mk_wait != "":
		_mk_wait_t -= dt
		if _mk_wait_t <= 0.0 or (radio != null and not radio.current.is_empty() and String(radio.current[0]) == _mk_wait):
			_mk_wait = ""
			if marker_kind != "route":
				_mk_flash = 2.2
				if marker != null:
					marker.designate()
	_mk_flash = maxf(_mk_flash - dt, 0.0)
	if p == null:
		return
	_mk_d = Vector2(waypoint.x - p.pos.x, waypoint.z - p.pos.z).length() if Terrain.interior == null else waypoint.distance_to(p.pos)  # (a Hive: the way down counts)
	_mk_on = marker_kind != "route" and _mk_d < marker_r
	if _mk_area == Vector3.INF or Vector2(waypoint.x - _mk_area.x, waypoint.z - _mk_area.z).length() > maxf(marker_r, 50.0):
		_mk_area = waypoint  # (a new area: not been there yet)
		_mk_been_in = false
	if _mk_on:
		_mk_been_in = true
	if marker == null:
		return
	if marker_kind == "route" or _mk_wait != "" or not p.alive or p.phase != "mech" or not results.is_empty():
		marker.hide_all()
	elif marker_kind == "spot":
		marker.show_spot(Vector3(waypoint.x, Terrain.height(waypoint.x, waypoint.z), waypoint.z), marker_r, _mk_on, _mk_d, dt)
	else:
		marker.show_near(waypoint, marker_r, _mk_on, dt)
		if marker_goal:
			marker.show_goal(_goal_at(), _mk_d)


## MARKER DESIGNATED, over the marker chip under the reticle, for a moment.
func _marker_flash(f: Font, w: float, h: float, blink: bool) -> void:
	if _mk_flash <= 0.0 or marker_kind == "route":
		return
	var a := minf(_mk_flash / 0.4, 1.0)
	var r := Rect2(w * 0.5 - 150, minf(h * 0.5 + 94, h - 268), 300, 22)  # (the chip's place)
	_ci.draw_rect(r, Color(0.02, 0.06, 0.1, 0.95))
	_ci.draw_rect(r, Color(AMBER, a), false, 1.5)
	_ci.draw_string(f, r.position + Vector2(0, 17), Lang.t("MARKER DESIGNATED  目標指定"), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 16, Color(AMBER if blink else CYAN, a))


## The reticle's on a friendly (the IFF inhibit): a small tag by it, its callsign.
func _iff_tag(f: Font) -> void:
	var who = weapons.iff_who
	var state: int = weapons.iff
	if (state == Weapons.IFF_CLEAR or who == null or not is_instance_valid(who)) and weapons.chase_aim():
		# THIRD PERSON (the Developer's playtest 2026-11-27 #7, the rear chase view: "missing mouseover details of my wingmates
		# here"): the fire control's own check (Weapons._iff_update) runs along the cockpit's line, and the chase reticle's ray
		# starts at the camera (30 m up and back, or off a shoulder: Weapons.aim_from), so a wingmate under the reticle out there
		# wasn't on it and got no tag. The tag alone, from the HUD's own look along the reticle's ray: who's under it, in the
		# wing's blue (the guns' inhibit stays the fire control's).
		var from: Vector3 = weapons.aim_from()
		var lim: float = Weapons.IFF_RANGE
		if weapons._aim_ground:
			lim = minf(lim, from.distance_to(weapons._aim_point) + 2.0)  # (not one behind the hill)
		who = Weapons.iff_scan(from, weapons.aim_dir(), lim, p)[1]
		state = -1
	if state == Weapons.IFF_CLEAR or who == null or not is_instance_valid(who):
		return
	var q := _proj(who.pos + Vector3(0, 10, 0))
	if q.z <= 0.0:
		return
	q.x += 54.0  # (beside it: clear of the reticle sitting on it, and the IFF banner over that)
	q.y += 6.0
	var slot: int = who.slot
	if not _tags.has(slot):
		_tags[slot] = _tag_text(slot)
	var txt: String = _tags[slot]
	var col := IFF_GREEN if state == Weapons.IFF_HOLD else (AMBER if state == Weapons.IFF_OVERRIDE else WING_BLUE)
	var s := Vector2(q.x, q.y)
	var tw := f.get_string_size(Lang.t(txt), HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 12.0
	var r := Rect2(s + Vector2(0, -9), Vector2(tw, 18))
	_ci.draw_rect(r, Color(0.02, 0.06, 0.1, 0.7))
	_ci.draw_rect(r, Color(col, 0.7), false, 1.0)
	_ci.draw_string(f, r.position + Vector2(0, 14), Lang.t(txt), HORIZONTAL_ALIGNMENT_CENTER, tw, 13, col)
	_ci.draw_line(s + Vector2(-10, 0), s, Color(col, 0.7), 1.0)


var _tags := {}  # slot -> its IFF tag (made once)


## Allied TSF with Tank-class on the hull (Wingman or RemotePilot: the synced latched count), out
## to CLING_RANGE: a pulsing bracket round the machine, its callsign and count ("ZERO-2 ▲ x4"),
## amber to red with its load (PilotMech's load level: carrying, labouring, sinking, dead weight),
## red and pulsing fast when it's sinking, pinned or down being breached; an edge arrow when it's
## off screen. With the reticle on it (IFF OVERRIDE: the shot strips clingers) the bracket goes
## the override's steady amber, doubled. Texts are cached (rebuilt only when a count changes).
const CLING_RANGE := 1500.0


## Off screen: an arrow on a ring round the reticle (inside the side gauges, unlike the
## waypoint's edge arrow), pointing at it; behind, off to the nearer side.
func _cling_arrow(f: Font, q: Vector3, w: float, h: float, col: Color, text: String, tw: float) -> void:
	var c := Vector2(w * 0.5, h * 0.5)
	var d := (Vector2(q.x, q.y) - c) if q.z > 0.0 else Vector2(q.x, q.y)
	if q.z <= 0.0:
		d = Vector2(1.0 if d.x >= 0.0 else -1.0, clampf(d.y / (absf(d.x) + absf(d.y) + 0.001), -0.3, 0.3))
	if d.length_squared() < 0.0001:
		d = Vector2(1, 0)
	d = d.normalized()
	var at := c + Vector2(d.x * w * 0.27, d.y * h * 0.3)
	var n := Vector2(-d.y, d.x)
	_tri[0] = at + d * 14.0
	_tri[1] = at - d * 6.0 + n * 7.0
	_tri[2] = at - d * 6.0 - n * 7.0
	_ci.draw_colored_polygon(_tri, col)
	var lp := at - d * 22.0 + Vector2(-tw * 0.5, 4.0 if d.y >= -0.3 else -22.0)
	_ci.draw_rect(Rect2(lp, Vector2(tw, 17)), Color(0.02, 0.06, 0.1, 0.7))
	_ci.draw_string(f, lp + Vector2(0, 13), Lang.t(text), HORIZONTAL_ALIGNMENT_CENTER, tw, 13, Color(col, 1.0))
const CLING_LIGHT := Color(1.0, 0.82, 0.25)  # 1-2 on: carrying
const CLING_LOAD := Color(1.0, 0.52, 0.12)  # labouring (holds on boost only)
var _cling_txt := {}  # slot -> [count, critical, text, arrow text, distance step, text width, arrow text width]
const _NO_TXT := []


## THE WING'S MARKERS (the Developer 2026-10-17: "a little screen helper indicator to let me know where my allied
## wingmates are, too easy to lose them, like a small blue triangle, not too disturbing, goes away when quite
## close"): over each wingmate a small blue triangle pointing down at it and its number, faint; off screen a small
## blue arrow on the ring round the reticle. Faded out inside WING_MARK_NEAR (gone by its first value, full past its
## second). Not over one with Tank-class on it (the clinger bracket says more). --wingmarks=off: none.
## SQUADMATE MARKERS: BOLD (a player 2026-12-17: "its difficult to spot squadmate during battle ... use battlefield squadmarker?
## squadmates have green marker, preferably this shows up to in the radar"; the Developer: "Build them"; the faint ones stay the
## default): your own flight's are bigger, green, with the distance, and there at any range; another flight's stay as they are.
const WING_BLUE := Color(0.4, 0.68, 1.0)
const HOSTILE_RED := Color(1.0, 0.3, 0.24)  # (THE TSF FIGHT's machines: scripts/tsf_fight.gd)
const WING_MARK_NEAR := Vector2(150.0, 320.0)  # m
const WING_MARK_A := 0.6  # (its most opaque)
static var wing_marks_on := not "--wingmarks=off" in OS.get_cmdline_user_args()
const SQUAD_GREEN := Color(0.36, 1.0, 0.36)
var _wing_num := {}  # slot -> its number as the roster has it ("2", "04")


func _wing_marks(f: Font, w: float, h: float) -> void:
	if not wing_marks_on or p == null:
		return
	for wm in Game.wing:
		if not wm.alive or wm.phase != "mech" or int(wm.latched) > 0 or Distress.marked(wm):
			continue
		if SimBout.live != null and not SimBout.live.mark_shown(wm):
			continue  # (the simulator: a red machine you can't see has no mark)
		var at: Vector3 = wm.pos
		var dist := p.pos.distance_to(at)
		var bold: bool = Game.squad_bold and SimBout.live == null and not TsfFight.is_hostile(wm) and _wing_col(wm.slot) != FRIEND_OTHER
		var a := lerpf(0.6, 0.95, smoothstep(40.0, 120.0, dist)) if bold else smoothstep(WING_MARK_NEAR.x, WING_MARK_NEAR.y, dist) * WING_MARK_A
		if a <= 0.01:
			continue
		var col := Color(SimBout.live.mark_col(wm) if SimBout.live != null else (HOSTILE_RED if TsfFight.is_hostile(wm) else (SQUAD_GREEN if bold else WING_BLUE)), a)
		var k := 1.5 if bold else 1.0
		var q := _proj(at + Vector3(0, 21.0, 0))  # (just over its head)
		if q.z <= 0.0 or not _on_screen(q, w, h, 30.0):
			var c := Vector2(w * 0.5, h * 0.5)
			var d := (Vector2(q.x, q.y) - c) if q.z > 0.0 else Vector2(q.x, q.y)
			if q.z <= 0.0:
				d = Vector2(1.0 if d.x >= 0.0 else -1.0, clampf(d.y / (absf(d.x) + absf(d.y) + 0.001), -0.3, 0.3))
			if d.length_squared() < 0.0001:
				d = Vector2(1, 0)
			d = d.normalized()
			var ap := c + Vector2(d.x * w * 0.24, d.y * h * 0.27)  # (a ring inside the clinger arrows')
			var n := Vector2(-d.y, d.x)
			_tri[0] = ap + d * 9.0 * k
			_tri[1] = ap - d * 4.0 * k + n * 5.0 * k
			_tri[2] = ap - d * 4.0 * k - n * 5.0 * k
			_wing_tri(col, bold)
			continue
		var s := Vector2(q.x, q.y)
		_tri[0] = s
		_tri[1] = s + Vector2(-6.0, -10.0) * k
		_tri[2] = s + Vector2(6.0, -10.0) * k
		_wing_tri(col, bold)
		var slot: int = wm.slot
		if not _wing_num.has(slot):
			var cs := _tag_text(slot).get_slice("  ", 0)
			_wing_num[slot] = cs.get_slice("-", cs.get_slice_count("-") - 1)
		if bold:
			var tag := "%s  %d m" % [Lang.t(_wing_num[slot]), roundi(dist)]
			_ci.draw_string_outline(f, s + Vector2(-60.0, -20.0), tag, HORIZONTAL_ALIGNMENT_CENTER, 120.0, 14, 4, Color(0.0, 0.0, 0.0, a * 0.7))
			_ci.draw_string(f, s + Vector2(-60.0, -20.0), tag, HORIZONTAL_ALIGNMENT_CENTER, 120.0, 14, col)
			continue
		_ci.draw_string(f, s + Vector2(-20.0, -13.0), Lang.t(_wing_num[slot]), HORIZONTAL_ALIGNMENT_CENTER, 40.0, 11, col)


## (_tri; with a dark edge in BOLD, so it reads on grass and on the sky)
func _wing_tri(col: Color, bold: bool) -> void:
	_ci.draw_colored_polygon(_tri, col)
	if bold:
		_ci.draw_polyline(PackedVector2Array([_tri[0], _tri[1], _tri[2], _tri[0]]), Color(0.0, 0.0, 0.0, col.a * 0.75), 1.5)


func _clinger_marks(f: Font, w: float, h: float) -> void:
	for wm in Game.wing:
		var n: int = wm.latched
		if n <= 0 or not wm.alive or wm.phase != "mech":
			continue
		var at: Vector3 = wm.pos
		var dist := p.pos.distance_to(at)
		if dist > CLING_RANGE:
			continue
		var lying: bool = wm.downed or wm.pinned
		var base: float = wm._thrust_base() if wm is Wingman else 1.0  # (a human's own damage isn't sent: as new)
		var lvl := 1
		var sb := PilotMech.load_sink(n, true, base)
		if sb > 6.0:
			lvl = 4
		elif sb > 0.0:
			lvl = 3
		elif PilotMech.load_sink(n, false, base) > 0.0:
			lvl = 2
		var crit: bool = lying or (lvl >= 3 and float(wm.vel.y) < -0.5)  # (sinking: coming down under them)
		var col := RED if crit or lvl >= 3 else (CLING_LOAD if lvl == 2 else CLING_LIGHT)
		var over: bool = weapons.iff == Weapons.IFF_OVERRIDE and weapons.iff_who == wm
		var slot: int = wm.slot
		var step := int(dist / 50.0)
		var c: Array = _cling_txt[slot] if _cling_txt.has(slot) else _NO_TXT
		if c.is_empty() or c[0] != n or c[1] != crit or c[4] != step:
			var cs := _tag_text(slot).get_slice("  ", 0)
			var state := (" DOWN" if wm.downed else " PINNED") if lying else (" SINKING" if crit else "")
			var t1 := "%s ▲ x%d%s" % [cs, n, state]
			var t2 := "%s ▲ x%d%s  %s" % [cs, n, state, _dist_text(step * 50.0)]
			c = [n, crit, t1, t2, step, f.get_string_size(Lang.t(t1), HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 10.0, f.get_string_size(Lang.t(t2), HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 10.0]
			_cling_txt[slot] = c
		var tall := 5.0 if lying else 17.0
		var q := _proj(at + Vector3(0, tall * 0.5, 0))
		if q.z <= 0.0 or not _on_screen(q, w, h, 40.0):
			_cling_arrow(f, q, w, h, Color(col, 0.75 + 0.25 * sin(t * (16.0 if crit else 6.0))), c[3], c[6])
			continue
		var top := _proj(at + Vector3(0, tall, 0))
		var k := 14.0
		if top.z > 0.0:
			k = clampf(absf(q.y - top.y) + 6.0, 12.0, 90.0)
		var s := Vector2(q.x, q.y)
		var a := 0.5 + 0.5 * sin(t * (16.0 if crit else 6.0))
		var cc := Color(AMBER, 0.95) if over else Color(col, 0.45 + 0.55 * a)
		var kx := k * (1.3 if lying else 0.75)
		var ln := minf(k * 0.45, 12.0)
		for i in (2 if over else 1):
			var e := float(i) * 5.0
			for cn in 4:
				var sx := -1.0 if cn % 2 == 0 else 1.0
				var sy := -1.0 if cn < 2 else 1.0
				var corner := s + Vector2(sx * (kx + e), sy * (k + e))
				_ci.draw_line(corner, corner - Vector2(sx * ln, 0), cc, 2.0)
				_ci.draw_line(corner, corner - Vector2(0, sy * ln), cc, 2.0)
		var tw: float = c[5]
		var lp := s + Vector2(-tw * 0.5, -k - 23.0)
		_ci.draw_rect(Rect2(lp, Vector2(tw, 17)), Color(0.02, 0.06, 0.1, 0.7))
		_ci.draw_string(f, lp + Vector2(0, 13), Lang.t(c[2]), HORIZONTAL_ALIGNMENT_CENTER, tw, 13, AMBER if over else Color(col, 0.95))


## "HOTARU-01", "TAKA-1"; another wing's label as it is, with the name ("Z1  KAGARI"); a human's name too.
func _tag_text(slot: int) -> String:
	var lab := _pilot_label(slot)
	var wing := "WING"
	if radio != null:
		wing = radio.flight_label()  # (a sortie's FLIGHT CALLSIGN: "HAYATE-2")
	var txt := ""
	if lab.is_valid_int():
		txt = "%s-%s" % [wing, lab if names.has(slot) else str(int(lab))]
	else:
		txt = "%s  %s" % [lab, _pilot_name(slot).to_upper()]
	if Net.online() and Net.is_human(slot) and lab.is_valid_int():
		var cs := String(Net.roster[slot].get("cs", ""))  # a human's callsign (docs/player_callsigns.md), else their name
		txt += "  " + (cs if cs != "" else _pilot_name(slot).to_upper())
	elif lab.is_valid_int() and PilotGen.name_of(slot) != "":
		txt += "  " + PilotGen.name_of(slot)  # "TAKA-2  PEPE": a generated wingmate's callsign
	return txt


## A story mission's own wing labels and names: slot -> [label, name] (empty: the main wing's).
var names := {}
## A wingmate's hull beside their roster row: slot -> [hull share, warn at, recall at] (THE CAPTAIN'S
## WING: Kurenai's machine once she's been hit hard, scripts/sortie_captain.gd): amber under warn, red
## at the recall.
var roster_hull := {}
## A wingmate's propellant beside their roster row: slot -> true (FIREFLIES: Morishita's holed tank,
## Wingman.fuel_real): amber under 30 %, red under Wingman.SPUTTER_AT, "DRY" once it's out.
var roster_prop := {}


## Row height of the wing roster: a big flight (a story mission's 7 ships, plus reinforcements)
## packs tighter.
## The roster's top: under the radar in THE RING SIGHT LAYOUT (the radar has its corner).
func roster_top() -> float:
	if lore:
		return RADAR_C.y + RADAR_R + 62.0  # (THE LORE HUD: under its TIMER box, HudLore.clock, which lay over the second row)
	return RADAR_C.y + RADAR_R + 16.0 if fan else 36.0


## The radar disc's centre: top right; top left in THE RING SIGHT LAYOUT.
func radar_c() -> Vector2:
	return Vector2(RADAR_C.x + 14.0, RADAR_C.y) if fan else Vector2(size.x - RADAR_C.x, RADAR_C.y)


func _roster_step() -> float:
	var st := 30.0 if _roster_n() < 5 else 22.0
	if fan:  # (it starts under the radar: closer rows on a short screen, so the objective box and two lines of the log fit under it)
		st = clampf((_col_foot() - (156.0 if lore else 88.0) - roster_top()) / (_roster_n() + 1), 17.0, st)
	return st


## The roster's rows besides your own: the flight (THE OTHER FLIGHT's four are one line of their own under it).
func _roster_n() -> int:
	var n := 0
	var other := {}
	for wm in Game.wing:
		if TsfFight.owns(wm.slot):
			continue  # (THE TSF FIGHT: theirs, not on our roster)
		if OtherWing.owns(wm.slot):
			if OtherWing.roster_each():
				n += 1  # (EACH PILOT: a row of their own)
			else:
				other[_other_key(wm.slot)] = true  # (a flight, a line: an operation's TSF FLIGHTS each their own)
		else:
			n += 1
	return n + other.size()


## Which "other flight" line a slot belongs to: an operation's TSF FLIGHTs each their own (1 + its index), the rest one (0).
func _other_key(slot: int) -> int:
	return 1 + (slot - OpFlights.SLOT0) / OpFlights.PER if OpFlights.owns(slot) else 0


## The roster's long labels ("SHIDEN-1" doesn't fit the number's column): their widths and the names fitted beside them,
## measured once.
var _lab_w := {}  # label -> width
var _lab_fs := 0
var _name_fit := {}  # name -> [room, font size, shown, its size]


## How far each flight's square and names move right for its widest label: flight ("SHIDEN"; "" plain numbers) -> px.
func _roster_push(f: Font, rows: Array, fs: int) -> Dictionary:
	if fs != _lab_fs:
		_lab_fs = fs
		_lab_w.clear()
	var push := {}
	for r in rows:
		var lab := Lang.t(r[0])
		if not _lab_w.has(lab):
			_lab_w[lab] = f.get_string_size(lab, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var fl := _flight_of_label(r[0])
		push[fl] = maxf(float(push.get(fl, 0.0)), ceilf(float(_lab_w[lab]) - 22.0))  # (the square 6 px past the label; 0: as ever)
	return push


func _flight_of_label(lab: String) -> String:
	return lab.get_slice("-", 0) if lab.contains("-") else ""


## A roster name in `room` px: smaller, then cut with "..". [shown, font size]
func _roster_fit(f: Font, name_text: String, fs: int, room: float) -> Array:
	var c: Array = _name_fit.get(name_text, [])
	if c.is_empty() or c[0] != room or c[1] != fs:
		var rn := name_text
		var rfs := _fit_px(f, rn, fs, room)
		while rn.length() > 2 and f.get_string_size(rn, HORIZONTAL_ALIGNMENT_LEFT, -1, rfs).x > room:
			rn = rn.left(rn.length() - 3) + ".."
		c = [room, fs, rn, rfs]
		_name_fit[name_text] = c
	return [c[2], c[3]]


## A pilot out of their machine: the whole row in their own colour, EJECTED or ON FOOT in words, flashing for OUT_FLASH s when it changes
## (a player 2026-12-31: "would be great if the callsign of an ejected pilot changed to a different colour ... only warning that I got about
## it, was Her getting eaten alive": the name went amber with a small EJ, the number stayed blue).
const OUT_COL := {"pod": Color(1.0, 0.62, 0.1), "foot": Color(1.0, 0.95, 0.3)}
const OUT_WORD := {"pod": "EJECTED", "foot": "ON FOOT"}
const OUT_FLASH := 8.0
var _out_since := {}  # slot -> [phase, when (t)]


func _roster(f: Font) -> void:
	var y := roster_top() + 4.0
	var step := _roster_step()
	var rows := [[_pilot_label(p.slot), _roster_name(p.slot), p.alive, p.phase, p.slot]]
	var ow := {}  # key (_other_key) -> [label, up, n]: a line each
	for wm in Game.wing:
		if TsfFight.owns(wm.slot):
			continue
		if OtherWing.owns(wm.slot) and not OtherWing.roster_each():
			var ok := _other_key(wm.slot)  # (THE OTHER FLIGHT: one line under the flight's, "SHIDEN FLIGHT 3/4"; a TSF FLIGHT of an operation its own)
			if not ow.has(ok):
				ow[ok] = ["", 0, 0]
			ow[ok][2] += 1
			ow[ok][1] += 1 if wm.alive else 0
			if ow[ok][0] == "" and names.has(wm.slot):
				ow[ok][0] = String(names[wm.slot][0]).get_slice("-", 0)
			continue
		rows.append([_pilot_label(wm.slot), _roster_name(wm.slot), wm.alive, wm.phase, wm.slot])
	rows.sort_custom(func(a, b): return a[4] < b[4])
	var fs := 15 if step >= 30.0 else 13
	var up := 18.0 if step >= 30.0 else minf(15.0, step - 5.0)
	var push := _roster_push(f, rows, fs)
	for r in rows:
		_panel(Rect2(30, y - up, 200, step - 4.0))
		var out: bool = r[2] and r[3] != "mech"
		var out_col := AMBER
		if out:
			out_col = OUT_COL.get(r[3], AMBER)
			var os: Array = _out_since.get(r[4], [])
			if os.is_empty() or os[0] != r[3]:
				os = [r[3], t]
				_out_since[r[4]] = os
			if int(r[4]) != int(p.slot) and t - float(os[1]) < OUT_FLASH:
				var blink := fmod(t, 0.5) < 0.25
				_ci.draw_rect(Rect2(30, y - up, 200, step - 4.0), Color(out_col, 0.35 if blink else 0.1))
		elif not _out_since.is_empty():
			_out_since.erase(r[4])
		_ci.draw_string(f, Vector2(38, y), Lang.t(r[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, out_col if out else CYAN)
		var rc := PilotRanks.slot_class(int(r[4]), String(r[0]))
		var px: float = push[_flight_of_label(r[0])]
		_ci.draw_rect(Rect2(66 + px, y - 11, 14, 11), (out_col if out else CYAN) if r[2] else RED)
		# A moved name runs to the rank, or to the panel's edge with none; an unmoved one has its 104 px.
		var room := 104.0 if px == 0.0 else (104.0 if rc != "" or out else 136.0) - px
		var fit := _roster_fit(f, Lang.who(String(r[1])), fs, room)
		_ci.draw_string(f, Vector2(90 + px, y), fit[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fit[1], (out_col if out else CYAN) if r[2] else RED)
		if rc != "" and not out:
			_ci.draw_string(f, Vector2(196, y), Lang.t(PilotRanks.short(rc)), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(PilotRanks.colour(rc), 0.9))
		if out:
			_panel(Rect2(234, y - up, 74, step - 4.0))
			_ci.draw_string(f, Vector2(238, y), Lang.t(String(OUT_WORD.get(r[3], "EJECTED"))), HORIZONTAL_ALIGNMENT_LEFT, 68, fs - 2, out_col)
		if roster_hull.has(r[4]) and r[2]:
			var rh: Array = roster_hull[r[4]]
			var hc: Color = RED if float(rh[0]) <= float(rh[2]) + 0.04 else (AMBER if float(rh[0]) <= float(rh[1]) else CYAN)
			_panel(Rect2(234, y - up, 58, step - 4.0))
			_ci.draw_string(f, Vector2(238, y), "%d%%" % roundi(float(rh[0]) * 100.0), HORIZONTAL_ALIGNMENT_LEFT, 50, fs, hc)
		if roster_prop.has(r[4]) and r[2]:
			for wm in Game.wing:
				if wm is Wingman and int(wm.slot) == int(r[4]):
					var pv := float(wm.propellant)
					var pc: Color = RED if pv < Wingman.SPUTTER_AT else (AMBER if pv < 30.0 else CYAN)
					var blink: bool = pv < Wingman.SPUTTER_AT and fmod(Time.get_ticks_msec() * 0.001, 0.8) < 0.4
					_panel(Rect2(234, y - up, 74, step - 4.0))
					_ci.draw_string(f, Vector2(238, y), Lang.t("PROP DRY" if bool(wm.flamed_out) else "PROP %d%%" % roundi(pv)), HORIZONTAL_ALIGNMENT_LEFT, 68, fs - 2, Color(pc, 0.45) if blink else pc)
					break
		y += step
	var oks := ow.keys()
	oks.sort()
	for ok in oks:
		var o: Array = ow[ok]
		_panel(Rect2(30, y - up, 200, step - 4.0))
		var oc: Color = FRIEND_OTHER if int(o[1]) > 0 else RED
		_ci.draw_string(f, Vector2(38, y), Lang.t("%s FLIGHT" % o[0]), HORIZONTAL_ALIGNMENT_LEFT, 150, fs - 2, oc)
		_ci.draw_string(f, Vector2(186, y), "%d/%d" % [o[1], o[2]], HORIZONTAL_ALIGNMENT_LEFT, -1, fs - 2, oc)
		y += step


## The damage box, bottom right: the hologram of your machine (DamageHolo draws it over this panel), or with
## HUD DAMAGE DISPLAY CLASSIC (AUTO on POTATO) the paperdolls, FRONT and REAR (the rear shows the two hip jump units).
func _damage(f: Font, w: float, h: float) -> void:
	var k := 1.15
	var at := Vector2(w - 190, h - 178)
	if fan:
		at = DamageHolo.panel_rect(w, h).position + Vector2(4, 18)  # (top right)
	if dmg_holo != null and dmg_holo.active():
		if not lore:
			_panel(DamageHolo.panel_rect(w, h))
	else:
		_panel(Rect2(at - Vector2(4, 4), Vector2(170, 150)))
		Paperdoll.draw(_ci, f, at, k, p.part_ratio, t)
	# The pintles' state over the panel: "PINTLE L: JAMMED" / "PINTLE R: LOST".
	var row := 0
	for i in [1, 0]:
		var ps: int = p.pintle_state(i)
		if ps >= 1:
			_panel(Rect2(at + Vector2(-150, 128 - row * 18 - 13), Vector2(140, 17)))
			_ci.draw_string(f, at + Vector2(-146, 128 - row * 18), Lang.t("PINTLE %s: %s" % ["L" if i == 0 else "R", "JAMMED" if ps == 1 else "LOST"]),
				HORIZONTAL_ALIGNMENT_RIGHT, 132, 13, AMBER if ps == 1 else RED)
			row += 1
	var note := ""
	if latched > 0 and not lore:
		note = ("HULL LOAD x%d" if p.load_level() >= 2 else "BETA ON HULL x%d") % latched
	elif p.downed:
		note = "MACHINE DOWN"
	elif p.jump_lost:
		note = "NO JUMP UNITS"
	elif p.one_jump_lost():
		note = "ONE JUMP UNIT - CRIPPLED"
	elif p.legless():
		note = "NO LEGS - CAN'T WALK"
	if note != "" and not (lore and dmg_holo != null and dmg_holo.active()):
		_ci.draw_string(f, at + Vector2(0, 141), Lang.t(note), HORIZONTAL_ALIGNMENT_CENTER, 162, 12, RED if latched > 0 or p.downed else AMBER)


const SHOW_HIT_BOX := false  # the old "HIT: <by>  L LEG 73%" box low in the middle


## Self-destruct confirm and countdown, the jump-units-lost eject window, parts blown off.
func _last_resort(f: Font, w: float, h: float, blink: bool) -> void:
	var lr = Game.last_resort
	if lr == null:
		return
	if SHOW_HIT_BOX and _hit_show > 0.0 and p.alive and p.phase == "mech" and p.hit_by != "":  # (off: the Developer 2026-11-18, "remove any pop up damage boxes that occur center low": the hologram's zone report shows it)
		var tr := p.part_ratio("torso")
		var crit := tr < 0.35
		var hr := Rect2(w * 0.5 - 300, h - 438, 600, 34)
		var a := clampf(_hit_show / 0.6, 0.0, 1.0)
		_ci.draw_rect(hr, Color(0.25, 0.0, 0.0, 0.7 * a))
		_ci.draw_rect(hr, Color(RED if crit else AMBER, a), false, 2.0)
		_ci.draw_string(f, hr.position + Vector2(0, 24), Lang.t("HIT: %s     %s%s" % [p.hit_by, p.hit_parts_text(p.hits[-1]) if not p.hits.is_empty() else "TORSO %d%%" % roundi(tr * 100.0), "  CRITICAL" if crit else ""]),
			HORIZONTAL_ALIGNMENT_CENTER, 600, 18, Color(RED if crit and blink else AMBER, a))
	if lr.confirm_t > 0.0:
		var r := Rect2(w * 0.5 - 290, h * 0.5 + 80, 580, 60)
		_ci.draw_rect(r, Color(0.25, 0.0, 0.0, 0.8))
		_ci.draw_rect(r, RED, false, 3.0)
		_ci.draw_string(f, r.position + Vector2(0, 40), Lang.t("SELF-DESTRUCT - %s AGAIN TO CONFIRM" % ("PICK IT" if PadInput.using and PadInput.code_of("self_destruct") < 0 else "PRESS " + KeyBinds.short("self_destruct"))), HORIZONTAL_ALIGNMENT_CENTER, 580, 24, RED if blink else AMBER)
	if lr.sd_t > 0.0 or lr.doom_t > 0.0:
		# Pulsing red at the edges, a countdown in the middle, and the way out.
		var pulse := 0.25 + 0.2 * sin(t * 14.0)
		for i in 3:
			var th := 10.0 + i * 10.0
			var c := Color(1, 0.0, 0.0, pulse * (1.0 - i * 0.3))
			_ci.draw_rect(Rect2(0, 0, w, th), c)
			_ci.draw_rect(Rect2(0, h - th, w, th), c)
			_ci.draw_rect(Rect2(0, 0, th, h), c)
			_ci.draw_rect(Rect2(w - th, 0, th, h), c)
		var sd: bool = lr.sd_t > 0.0
		var left: float = lr.sd_t if sd else lr.doom_t
		var r := Rect2(w * 0.5 - 230, h * 0.5 + 60, 460, 120)
		_ci.draw_rect(r, Color(0.3, 0.0, 0.0, 0.8))
		_ci.draw_rect(r, RED, false, 3.0)
		_ci.draw_string(f, r.position + Vector2(0, 32), Lang.t("SELF-DESTRUCT  自爆" if sd else "JUMP UNITS LOST - GOING DOWN"), HORIZONTAL_ALIGNMENT_CENTER, 460, 24, RED)
		_ci.draw_string(f, r.position + Vector2(0, 84), "%.1f" % maxf(left, 0.0), HORIZONTAL_ALIGNMENT_CENTER, 460, 56, RED if blink else AMBER)
		_ci.draw_string(f, r.position + Vector2(0, 110), Lang.t("J  EJECT      I  ABORT" if sd and lr.can_abort_sd() else "J  EJECT"), HORIZONTAL_ALIGNMENT_CENTER, 460, 18, AMBER if blink else CYAN)
	if p.pinned or p.rise_t > 0.0:
		# Pinned under Tank-class (not the lethal knock-down): what gets it back up.
		var r := Rect2(w * 0.5 - 260, 236, 520, 96)
		_ci.draw_rect(r, Color(0.3, 0.08, 0.0, 0.8))
		_ci.draw_rect(r, AMBER if p.pinned else CYAN, false, 3.0)
		if p.pinned and p.stun_t > 0.0:
			# Knocked flat by a Destroyer-class (PilotMech.stun): up when it runs out, if nothing's at it.
			_ci.draw_string(f, r.position + Vector2(0, 34), Lang.t("KNOCKED DOWN" if _by() == "" else "KNOCKED DOWN - %s" % _by()), HORIZONTAL_ALIGNMENT_CENTER, 520, 26 if _by() == "" else 20, RED if blink else AMBER)
			_ci.draw_string(f, r.position + Vector2(0, 60), Lang.t("GETTING UP IN %.1f s - ANY HIT KEEPS YOU DOWN" % p.stun_t), HORIZONTAL_ALIGNMENT_CENTER, 520, 17, AMBER)
			_ci.draw_string(f, r.position + Vector2(0, 84), Lang.t("K K  SELF-DESTRUCT" if not Game.last_resort.can_eject() else "K K  SELF-DESTRUCT      J  EJECT"), HORIZONTAL_ALIGNMENT_CENTER, 520, 16, CYAN)
		elif p.pinned:
			_ci.draw_string(f, r.position + Vector2(0, 34), Lang.t("PINNED — CLEAR THE CLINGERS" if blink or latched > PilotMech.PIN_FREE + 2 else "PINNED"), HORIZONTAL_ALIGNMENT_CENTER, 520, 26, RED if blink else AMBER)
			_ci.draw_string(f, r.position + Vector2(0, 60), Lang.t("WINGMEN ASSIST   ON HULL x%d  (FREE AT %d)" % [latched, PilotMech.PIN_FREE]), HORIZONTAL_ALIGNMENT_CENTER, 520, 17, AMBER)
			_ci.draw_string(f, r.position + Vector2(0, 84), Lang.t("SPACE  STRUGGLE"), HORIZONTAL_ALIGNMENT_CENTER, 520, 16, CYAN)
		else:
			_ci.draw_string(f, r.position + Vector2(0, 52), Lang.t("CLEAR - GETTING UP"), HORIZONTAL_ALIGNMENT_CENTER, 520, 24, CYAN)
	if p.downed and lr.breach > 0.0:
		# Down and swarmed: the chest armour, then the hatch (LastResort's breach stages), and who's at it.
		var arm := LastResort.armour_left(float(p.parts["torso"]), p.part_max("torso"))
		var hull: float = arm if arm > 0.0 else clampf(lr.breach / LastResort.BREACH_TIME, 0.0, 1.0)
		var r := Rect2(w * 0.5 - 260, 236, 520, 104)
		_ci.draw_rect(r, Color(0.35, 0.0, 0.0, 0.82))
		_ci.draw_rect(r, RED, false, 3.0)
		_ci.draw_string(f, r.position + Vector2(0, 34), Lang.t(("MACHINE DOWN - COCKPIT BREACH" if blink or hull > 0.4 else "") if _by() == "" or blink else "DOWNED - %s" % _by()), HORIZONTAL_ALIGNMENT_CENTER, 520, 26 if _by() == "" else 20, RED)
		_ci.draw_rect(Rect2(r.position + Vector2(20, 48), Vector2(480, 16)), Color(0, 0, 0, 0.6))
		_ci.draw_rect(Rect2(r.position + Vector2(20, 48), Vector2(480 * hull, 16)), (AMBER if hull > 0.4 else RED) if arm <= 0.0 else CYAN)
		var crew: Vector2i = lr.crew
		var at_it := ("   " + Lang.t("%d TANK%s" % [crew.x, "" if crew.x == 1 else "S"], Lang.BETA) if crew.x > 0 else "") + ("   " + Lang.t("%d SOLDIER%s" % [crew.y, "" if crew.y == 1 else "S"], Lang.BETA) if crew.y > 0 else "")
		_ci.draw_string(f, r.position + Vector2(24, 62), Lang.t(("CHEST ARMOUR %d%%" if arm > 0.0 else "HATCH %d%%") % roundi(hull * 100.0)) + (at_it if at_it != "" else "   " + Lang.t("NOTHING AT THE HATCH")), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)
		_ci.draw_string(f, r.position + Vector2(0, 92), Lang.t("K K  SELF-DESTRUCT      J  EJECT"), HORIZONTAL_ALIGNMENT_CENTER, 520, 18, AMBER if blink else CYAN)


## " - BY <what>": the hard hit that put the machine down (PilotMech.hits, the last 10 s), or "".
func _by() -> String:
	if p.hits.is_empty() or Time.get_ticks_msec() - int(p.hits[-1][2]) > 10000:
		return ""
	return String(p.hits[-1][0])


const Rides = preload("res://scripts/evac_rides.gd")

## Out of the machine: in the ejected pod, then on foot. Almost nothing to read.
func _outside(f: Font, w: float, h: float, blink: bool) -> void:
	var lr = Game.last_resort
	if p.phase == "pod":
		# Still in the seat (EJECTION v2: the cockpit, its screens faulted; the corner POD CAM is PodFeed's).
		_ci.draw_string(f, Vector2(0, h * 0.86), Lang.t("EJECTED  緊急脱出"), HORIZONTAL_ALIGNMENT_CENTER, w, 30, RED if blink else AMBER)
		if p.grounded and lr:
			# Down: the armour holds for now. Stay in, or J to open the hatch and run for it.
			var k: float = clampf(lr.pod_hull / LastResort.POD_HULL, 0.0, 1.0)
			var hr := Rect2(w * 0.5 - 160, h * 0.895, 320, 12)
			_ci.draw_rect(hr, Color(0, 0, 0, 0.6))
			_ci.draw_rect(Rect2(hr.position, Vector2(hr.size.x * k, hr.size.y)), RED if k < 0.35 else AMBER)
			_ci.draw_string(f, hr.position + Vector2(4, 11), Lang.t("POD ARMOUR %d%%" % roundi(k * 100.0)), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color.WHITE)
			if lr.can_leave_pod():
				var hint := "[%s]  OPEN POD / LEAVE" % KeyBinds.short("eject")
				if lr.can_deploy_scooter():
					var ride := p.pod_ride
					var pick := "[%s]    ◀   %s    %d / %d   ▶    [%s]" % [KeyBinds.short("left"), Rides.TITLE[ride], ride + 1, Rides.IDS.size(), KeyBinds.short("right")]
					var rack := Rect2(w * 0.5 - 292, h * 0.86 - 99, 584, 60)
					_panel(rack)
					_ci.draw_rect(rack, CYAN_DIM, false, 1.0)
					_ci.draw_string(f, rack.position + Vector2(6, 24), pick, HORIZONTAL_ALIGNMENT_CENTER, 572, _fit_px(f, pick, 18, 572), CYAN)
					_ci.draw_string(f, rack.position + Vector2(0, 47), Rides.TIP[ride], HORIZONTAL_ALIGNMENT_CENTER, 584, 15, Color.WHITE)
					hint += "       [%s]  DEPLOY %s" % [KeyBinds.short("embark"), Rides.LABEL[ride]]
				_ci.draw_string(f, Vector2(0, h * 0.955), Lang.t(hint), HORIZONTAL_ALIGNMENT_CENTER, w, 20, AMBER if blink and k < 0.35 else CYAN)
		else:
			_ci.draw_string(f, Vector2(0, h * 0.93), Lang.t("ALT %d m   %d km/h" % [roundi(p.agl), roundi(p.speed_kmh())]), HORIZONTAL_ALIGNMENT_CENTER, w, 20, CYAN)
	elif p.scooter != null:
		_scooter_hud(f, w, h, lr.nearest_beta)
	else:
		# On foot: the suit's little visor readout.
		var bpm: float = lr.heart if lr else 90.0
		var near: float = lr.nearest_beta if lr else INF
		var r := Rect2(30, h - 150, 300, 120)
		_panel(r)
		_ci.draw_rect(r, CYAN_DIM, false, 1.0)
		_ci.draw_string(f, r.position + Vector2(12, 26), Lang.t("ON FOOT  生身"), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, AMBER)
		var beat := fmod(t * bpm / 60.0, 1.0) < 0.15
		_ci.draw_string(f, r.position + Vector2(12, 56), Lang.t("HEART %d" % roundi(bpm)), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, RED if beat else (AMBER if bpm > 140.0 else CYAN))
		_ci.draw_circle(r.position + Vector2(130, 50), 6.0 if beat else 4.0, RED)
		_ci.draw_string(f, r.position + Vector2(12, 80), Lang.t("STAMINA"), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, CYAN_DIM)
		_ci.draw_rect(Rect2(r.position + Vector2(90, 70), Vector2(190, 9)), Color(0, 0, 0, 0.5))
		_ci.draw_rect(Rect2(r.position + Vector2(90, 70), Vector2(190 * p.stamina, 9)), CYAN if p.stamina > 0.3 else AMBER)
		var ntxt := "NEAREST BETA  %d m" % roundi(near) if near < 600.0 else "NO BETA IN SIGHT"
		_ci.draw_string(f, r.position + Vector2(12, 106), Lang.t(ntxt), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, RED if near < 60.0 and blink else (AMBER if near < 200.0 else CYAN))
		if p.weev_recovery > 0.0:
			var impact := "TANK IMPACT  /  THROWN FROM RIDE"
			_ci.draw_string_outline(f, Vector2(0, 34), impact, HORIZONTAL_ALIGNMENT_CENTER, w, 18, 5, Color.BLACK)
			_ci.draw_string(f, Vector2(0, 34), impact, HORIZONTAL_ALIGNMENT_CENTER, w, 18, AMBER)
		else:
			_ci.draw_string(f, Vector2(0, 34), Lang.t("SIDEARM ONLY - NOWHERE TO HIDE") if p.carried_by == null and not p.pod_saved else Lang.t("IN SAFE HANDS"), HORIZONTAL_ALIGNMENT_CENTER, w, 14, CYAN_DIM)  # (the pistol: Sidearm)
		if near < 40.0:
			var a := clampf(1.0 - near / 40.0, 0.0, 1.0) * (0.25 + 0.15 * sin(t * 12.0))
			_ci.draw_rect(Rect2(0, 0, w, h), Color(0.5, 0.0, 0.0, a))
	if lr and lr.sd_t > 0.0:
		_ci.draw_string(f, Vector2(0, 74), Lang.t("SELF-DESTRUCT  %.1f" % lr.sd_t), HORIZONTAL_ALIGNMENT_CENTER, w, 26, RED if blink else AMBER)
	_bomb_warning(f, w, h, blink)


func _scooter_hud(f: Font, w: float, h: float, near: float) -> void:
	var s := p.scooter
	var r := Rect2(22, 100, 232, 141)
	_panel(r)
	_ci.draw_rect(Rect2(r.position, Vector2(4, r.size.y)), AMBER)
	var at := r.position + Vector2(15, 0)
	var kind := s.kind
	var heading := String(Rides.LABEL[kind])
	if kind != Rides.ELECTRIC and s.style_shown():
		heading += "    /    %d PTS" % s.score
	_ci.draw_string(f, at + Vector2(0, 23), heading, HORIZONTAL_ALIGNMENT_LEFT, 208, _fit_px(f, heading, 16, 208), AMBER)
	_ci.draw_string(f, at + Vector2(0, 55), "%d km/h" % roundi(absf(s.speed) * 3.6), HORIZONTAL_ALIGNMENT_LEFT, 214, 27, Color.WHITE)
	var meter := ["BOOST", "CHAIN", "LEGS", "CO₂", "DRIVE"]
	var reserve := s.charge if s.battery_s > 0.0 else 0.0
	var status := ""
	var colour := Color.WHITE
	match kind:
		Rides.SCOOTER:
			var seconds := ceili(s.battery_s)
			status = "BATTERY    %d:%02d" % [floori(seconds / 60.0), seconds % 60]
			if seconds == 0:
				status = "EMPTY   /   " + ("BRAKE TO STOP" if absf(s.speed) > 2.0 else "%s  GET OFF" % KeyBinds.short("embark"))
			colour = RED if seconds <= 30 else (AMBER if seconds <= 60 else Color.WHITE)
		Rides.HOPPER:
			reserve = s.bounce / 6.0
			status = "REBOUND   %d / 6" % s.bounce
		Rides.BMX:
			status = "SPRINT" if p.boosting else "BUNNY HOP READY"
		Rides.MANUAL:
			status = "DISCHARGING" if p.boosting else "PRESSURE   %d%%" % roundi(reserve * 100)
		Rides.ELECTRIC:
			reserve = clampf(absf(s.speed) / Rides.CRUISE[kind], 0.0, 1.0)
			status = "MOTOR   /   " + ("REVERSE" if s.speed < 0 else "READY")
	_ci.draw_string(f, at + Vector2(0, 78), meter[kind], HORIZONTAL_ALIGNMENT_LEFT, 60, 13, CYAN)
	_ci.draw_rect(Rect2(at + Vector2(60, 69), Vector2(150, 8)), CYAN_DIM)
	_ci.draw_rect(Rect2(at + Vector2(60, 69), Vector2(150 * reserve, 8)), AMBER if reserve < s.JUMP_COST else CYAN)
	var bars := 6 if kind == Rides.HOPPER else (roundi(1.0 / s.JUMP_COST) if kind == Rides.SCOOTER else 1)
	for i in range(1, bars):
		_ci.draw_rect(Rect2(at + Vector2(59 + i * 150.0 / bars, 68), Vector2(2, 10)), Color("162331"))
	_ci.draw_string(f, at + Vector2(0, 103), status, HORIZONTAL_ALIGNMENT_LEFT, 218, 15, colour)
	var threat := "NEAREST BETA   %d m" % roundi(near) if near < 600.0 else "NO BETA IN SIGHT"
	_ci.draw_string(f, at + Vector2(0, 128), threat, HORIZONTAL_ALIGNMENT_LEFT, 218, 15, RED if near < 60.0 else CYAN)
	var keys := [
		"%s/%s  DRIVE / BRAKE     %s/%s  STEER" % [KeyBinds.short("fwd"), KeyBinds.short("back"), KeyBinds.short("left"), KeyBinds.short("right")],
		"%s BOOST    %s JUMP (1 BAR)    %s GET OFF" % [KeyBinds.short("boost"), KeyBinds.short("jump"), KeyBinds.short("embark")],
		"%s/%s  BACK / FRONT FLIP     %s  DRIFT" % [KeyBinds.short("roll_left"), KeyBinds.short("roll_right"), KeyBinds.short("stance")],
		"%s/%s SPIN    %s TAILWHIP    HOLD %s LOOK BACK" % [KeyBinds.short("fire_l"), KeyBinds.short("fire_r"), KeyBinds.short("descend"), KeyBinds.short("freelook")]]
	if kind != Rides.SCOOTER:
		var get_off := "%s GET OFF    HOLD %s LOOK BACK" % [KeyBinds.short("embark"), KeyBinds.short("freelook")]
		var flips := "%s/%s FLIP    %s/%s " % [KeyBinds.short("roll_left"), KeyBinds.short("roll_right"), KeyBinds.short("fire_l"), KeyBinds.short("fire_r")]
		keys[2] = flips + ("ROLL" if kind == Rides.MANUAL else "SPIN")
		keys[3] = get_off
		match kind:
			Rides.HOPPER:
				keys[1] = "HOLD %s OR %s TO BOUNCE" % [KeyBinds.short("fwd"), KeyBinds.short("jump")]
			Rides.BMX:
				keys[1] = "%s SPRINT   %s HOP   %s SKID" % [KeyBinds.short("boost"), KeyBinds.short("jump"), KeyBinds.short("stance")]
			Rides.MANUAL:
				keys[1] = "%s EXTINGUISHER    %s HOP" % [KeyBinds.short("boost"), KeyBinds.short("jump")]
			Rides.ELECTRIC:
				keys = [keys[0], get_off]
		if kind != Rides.ELECTRIC:
			keys[2] += "    %s %s" % [KeyBinds.short("descend"), Rides.TRICKS[kind][5]]
	var key_w := minf(342.0, w * 0.46)
	var legend := Rect2(w - key_w - 22, h - 67 - keys.size() * 24, key_w, 45 + keys.size() * 24)
	_panel(legend)
	var title := String(Rides.TITLE[kind])
	if s.looking_back:
		title = "REAR VIEW    /    RELEASE %s TO RETURN" % KeyBinds.short("freelook")
	_ci.draw_string(f, legend.position + Vector2(12, 22), title, HORIZONTAL_ALIGNMENT_LEFT, key_w - 20, _fit_px(f, title, 14, key_w - 20), Color.WHITE)
	_ci.draw_rect(Rect2(legend.position + Vector2(12, 31), Vector2(key_w - 24, 1)), CYAN_DIM)
	for i in keys.size():
		_ci.draw_string(f, legend.position + Vector2(12, 55 + i * 24), keys[i], HORIZONTAL_ALIGNMENT_LEFT, key_w - 20, _fit_px(f, keys[i], 15, key_w - 20), CYAN if i < 2 else AMBER)
	var label := ""
	if not p.grounded:
		var names: Array = s.combo.duplicate()
		if s.trick != 0:
			names.append(Rides.TRICKS[kind][s.trick])
		label = " + ".join(names) if not names.is_empty() else "AIR   %.1f m" % p.agl
		if kind == Rides.HOPPER and names.is_empty() and s.result_t > 0:
			label = s.result
	elif s.drift_m > 0.0:
		label = "DRIFT   %.1f m    %d°" % [s.drift_m, roundi(rad_to_deg(absf(s.slip)))]
	elif s.result_t > 0.0:
		label = s.result
	if label != "":
		var col := RED if label.begins_with("BAILED") else (AMBER if p.grounded else CYAN)
		var width := w * 0.42
		var fs := _fit_px(f, label, 23, width)
		var line := Vector2(r.position.x, r.end.y + 32)
		_ci.draw_string_outline(f, line, label, HORIZONTAL_ALIGNMENT_LEFT, width, fs, 6, Color.BLACK)
		_ci.draw_string(f, line, label, HORIZONTAL_ALIGNMENT_LEFT, width, fs, col)
	if kind != Rides.ELECTRIC and s.style_shown():
		# STYLE METER: fills with tricks and drifts, drains after a hold; its level is the score multiplier.
		var mx: int = s.mult()
		var bar := Rect2(r.position.x, r.end.y + 48, 232, 9)
		_ci.draw_rect(bar, Color(0, 0, 0, 0.55))
		_ci.draw_rect(Rect2(bar.position, Vector2(bar.size.x * s.style, bar.size.y)), AMBER if mx < s.STYLE_MAX_MULT else Color.WHITE)
		for i in range(1, s.STYLE_MAX_MULT):
			_ci.draw_rect(Rect2(bar.position + Vector2(bar.size.x * i / s.STYLE_MAX_MULT - 1, -1), Vector2(2, 11)), Color("162331"))
		var info := "STYLE x%d    SCORE %d    BEST %d" % [mx, s.score, s.best]
		_ci.draw_string_outline(f, bar.position + Vector2(0, 26), info, HORIZONTAL_ALIGNMENT_LEFT, 300, 14, 4, Color.BLACK)
		_ci.draw_string(f, bar.position + Vector2(0, 26), info, HORIZONTAL_ALIGNMENT_LEFT, 300, 14, AMBER if mx > 1 else CYAN)


## The name on a roster row: the callsign, as the AI wingmates' rows show theirs (the Developer
## 2026-10-19: "players call sign should show up in their 04 slot like it does the other pilots").
## Me: my flying callsign (a story's premade pilot keeps their persona name); another human
## online: their roster callsign. Falls back to the pilot's name.
func _roster_name(slot: int) -> String:
	if slot == Net.my_slot and (Pilots.persona.is_empty() or Pilots.persona.get("reserve", false)) and Pilots.has_pilot():  # (a RESERVE PILOT flies under yours: OpRespawn)
		var mine := Pilots.flying_callsign()
		if mine != "":
			return mine.to_upper()
	elif slot != Net.my_slot and Net.online() and Net.is_human(slot) and Net.roster.has(slot):
		var cs := String(Net.roster[slot].get("cs", ""))
		if cs != "":
			return cs.to_upper()
	return _pilot_name(slot)


func _pilot_name(slot: int) -> String:
	if slot == Net.my_slot and not Pilots.persona.is_empty():
		return String(Pilots.persona.get("name", "PILOT"))  # (a story's premade pilot: FIREFLIES' Hotaru-4)
	if slot == Net.my_slot and Pilots.has_pilot():
		return String(Pilots.me["name"])
	if Net.online() and Net.is_human(slot):
		return String(Net.roster[slot]["name"])
	if Net.left_flight.has(slot):
		return String(Net.left_flight[slot]["name"])
	if names.has(slot):
		return String(names[slot][1])
	var gen := PilotGen.name_of(slot)  # a generated wingmate's callsign (scripts/pilot_gen.gd)
	if gen != "":
		return gen
	var key := "0%d" % slot
	return String(Radio.SPEAKERS[key]["name"]) if Radio.SPEAKERS.has(key) else key


func _pilot_label(slot: int) -> String:
	if names.has(slot):
		return String(names[slot][0])
	return "0%d" % slot


## The minimap (top right, north up, 12 km on a square-root scale so the wing close by spreads
## out; rings at 1 and 5 km): the BETA in red (a herd one merged mass, broken-off
## ones dots: RadarPlot), Laser-class sites, the waypoint, and the TSFs as small arrowheads on
## their heading: you white, your wing cyan (green: SQUADMATE MARKERS BOLD), other wings (labels not like yours) pale violet, humans
## green-cyan; amber when down or out of the machine, dead ones a grey cross.
const RADAR_RNG := 12000.0
## RADAR ZOOM (the players' suggestion 2026-12-21; the RADAR RANGE key, Game.radar_zoom): the rim's range per step (the widest is as it always
## was), the range rings and their labels, and the range's name drawn on the disc. SETTINGS > HUD & CAMERA > RADAR: HEADING UP turns the scope
## with the TSF (_rot: the cos, sin of its yaw; the herd's shader has the same two numbers).
const RADAR_STEPS := [12000.0, 6000.0, 3000.0, 1500.0]
const RADAR_RINGS := [[[1000.0, "1"], [5000.0, "5"]], [[1000.0, "1"], [3000.0, "3"]], [[500.0, ".5"], [2000.0, "2"]], [[250.0, ".25"], [1000.0, "1"]]]
const RADAR_NAMES := ["12 KM", "6 KM", "3 KM", "1.5 KM"]
var _rng := RADAR_RNG
var _rot := Vector2(1.0, 0.0)
var _radar_head := false
const FRIEND_OTHER := Color(0.78, 0.7, 1.0)
const FRIEND_HUMAN := Color(0.45, 1.0, 0.75)
const DEAD_GREY := Color(0.6, 0.6, 0.6, 0.55)
const BETA_MASS := Color(0.95, 0.12, 0.1, 0.55)
const PLAN_GREEN := Color(0.35, 1.0, 0.55, 0.95)  # the flight plan (scripts/flight_plan.gd): its next leg
const PLAN_DIM := Color(0.35, 1.0, 0.55, 0.42)  # the legs after it
var radar := RadarPlot.new()
var _radar_prof := "--prof" in OS.get_cmdline_user_args()
var _radar_us := 0
var _radar_n := 0
var _radar_max := 0
var _blob_tex := _make_blob_tex()
const RADAR_C := Vector2(130, 130)  # the disc's centre: (w - x, y)
const RADAR_R := 95.0
const RADAR_MASS_SHADER := preload("res://shaders/radar_mass.gdshader")
var _radar_frame: Control  # the disc, its rings and N (drawn once)
var _radar_mass: Control  # the herd: RadarPlot's MultiMeshes through shaders/radar_mass.gdshader
var _radar_mat := ShaderMaterial.new()
var _radar_on := false


## The RADAR RANGE key: the next step, the widest after the closest (main.gd; the frame redraws with the new rings).
func radar_zoom_next() -> void:
	Game.radar_zoom = (Game.radar_zoom + 1) % RADAR_STEPS.size()
	Game.save_setting("display", "radar_zoom", Game.radar_zoom)
	_radar_range_sync()


## The range from Game.radar_zoom into the rim, the herd's shader and the frame (a test's --radar-zoom, the key, a reset).
func _radar_range_sync() -> void:
	_rng = RADAR_STEPS[clampi(Game.radar_zoom, 0, RADAR_STEPS.size() - 1)]
	_radar_mat.set_shader_parameter("rng", _rng)
	if _radar_frame != null:
		_radar_frame.queue_redraw()


## A world offset (x, z) as it lies on the scope: turned by the TSF's yaw with HEADING UP, as it is with NORTH UP.
func _rd(d: Vector2) -> Vector2:
	return Vector2(d.x * _rot.x - d.y * _rot.y, d.x * _rot.y + d.y * _rot.x)


## The radar's frame, drawn once (and on a resize): the disc, its rim, range rings at 1 km and 5 km
## (the scale is a square root: near things spread out), N. Also places the herd's shader.
func _draw_radar_frame() -> void:
	var f: Font = _static_fonts[1]
	var c := radar_c()
	var rad := RADAR_R
	var ci := _radar_frame
	var ink := HudLore.LINE if lore else CYAN
	var dim := HudLore.DIM if lore else CYAN_DIM
	if lore:
		var bounds := Rect2(c - Vector2.ONE * rad, Vector2.ONE * rad * 2)
		ci.draw_rect(bounds, Color(0.0, 0.16, 0.17, 0.52))
		ci.draw_rect(bounds, Color(ink, 0.55), false)
		ci.draw_line(bounds.position, bounds.position + Vector2(56, 0), ink, 3.0)
		ci.draw_string(f, bounds.position + Vector2(3, 15), Lang.t("RADAR"), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, HudLore.INK)
	ci.draw_circle(c, rad, Color(0.0, 0.14, 0.15, 0.66) if lore else Color(0.02, 0.08, 0.12, 0.6))
	if lore:
		for axis in [Vector2.RIGHT, Vector2.DOWN]:
			ci.draw_line(c - axis * rad, c + axis * rad, Color(ink, 0.36))
	ci.draw_arc(c, rad, 0, TAU, 48, ink, 2.0)
	for ring in RADAR_RINGS[clampi(Game.radar_zoom, 0, RADAR_STEPS.size() - 1)]:
		var rr := rad * sqrt(float(ring[0]) / _rng)
		ci.draw_arc(c, rr, 0, TAU, 32, dim, 1.0)
		ci.draw_string(f, c + Vector2(rr * 0.71 + 1, -rr * 0.71 - 1), Lang.t(ring[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, dim)
	if not Game.radar_heading:
		ci.draw_string(f, c + Vector2(-5, -rad - 6), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, ink)  # (HEADING UP: _radar draws it, moving round)
	ci.draw_string(f, c + Vector2(-30, rad - 7), Lang.t(RADAR_NAMES[clampi(Game.radar_zoom, 0, RADAR_STEPS.size() - 1)]), HORIZONTAL_ALIGNMENT_CENTER, 60, 10, dim)
	_radar_mat.set_shader_parameter("centre", c)
	_radar_mat.set_shader_parameter("rad", rad)
	_radar_mat.set_shader_parameter("rng", _rng)
	_radar_mat.set_shader_parameter("cell", RadarPlot.CELL)
	_radar_mat.set_shader_parameter("mass_col", Color(BETA_MASS, 1.0))
	_radar_mat.set_shader_parameter("dot_col", RED)


## The herd on the radar: two draw calls, recorded once (RadarPlot rewrites the instances).
func _draw_radar_mass() -> void:
	_radar_mass.draw_multimesh(radar.mm_mass, _blob_tex)
	_radar_mass.draw_multimesh(radar.mm_dots, null)


var _wing_cols := {}  # slot -> arrowhead colour (rebuilt when the roster's names change, or SQUADMATE MARKERS); -1: your own flight's


func _wing_col(slot: int) -> Color:
	var own := SQUAD_GREEN if Game.squad_bold else CYAN
	if _wing_cols.size() != names.size() + 1 or _wing_cols[-1] != own:
		_wing_cols.clear()  # (the roster's names changed: who's in which wing, once)
		var mine := _wing_key(String(names[p.slot][0])) if names.has(p.slot) else ""
		for sl in names:
			_wing_cols[sl] = FRIEND_OTHER if _wing_key(String(names[sl][0])) != mine else own
		_wing_cols[-1] = own
	return _wing_cols.get(slot, own)


## THE ARMY ON THE MINIMAP (the Developer 2026-11-05: "have allied forces like the ground mechs and tank formations show on
## our minimap"): every living ally unit on the disc a small friendly square (the A-6 walkers cyan, the rest green); a
## few dozen at most, drawn with the radar's statics (~15 Hz).
const ALLY_GREEN := Color(0.35, 0.95, 0.45, 0.9)


func _radar_allies(c: Vector2, rad: float, me: Vector2) -> void:
	if Game.allies == null:
		return
	for g in Game.allies.groups:
		for u in g["units"]:
			if u == null or not u.alive:
				continue
			var d := Vector2(u.pos.x, u.pos.z) - me
			if d.length() > _rng:
				continue
			var q := _radar_px(c, rad, d)
			var col := CYAN if String(u.type) == "a6" else ALLY_GREEN
			_ci.draw_rect(Rect2(q - Vector2(2, 2), Vector2(4, 4)), col)


func _radar(f: Font, w: float) -> void:
	var t0 := Time.get_ticks_usec()
	var c := radar_c()
	var rad := RADAR_R
	var me := Vector2(p.pos.x, p.pos.z)
	if RADAR_STEPS[clampi(Game.radar_zoom, 0, RADAR_STEPS.size() - 1)] != _rng or Game.radar_heading != _radar_head:
		_radar_head = Game.radar_heading
		_radar_range_sync()  # (the key, a setting, a test's flag: the rings, the label and N)
	var ra := p.yaw if _radar_head else 0.0
	_rot = Vector2(cos(ra), sin(ra))
	_radar_mat.set_shader_parameter("rot", _rot)
	if _radar_head:
		var nd := _rd(Vector2(0, -1))
		_ci.draw_string(f, c + nd * (rad + 11.0) + Vector2(-5, 5), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, HudLore.LINE if lore else CYAN)
		_ci.draw_line(c + nd * (rad - 6.0), c + nd * rad, HudLore.LINE if lore else CYAN, 2.0)
	# The frame (_draw_radar_frame) and the herd (_draw_radar_mass: the merged red mass, soft discs
	# that melt together, and the individuals broken off it on top) are drawn under this, once; the
	# herd follows you through the shader's centre, set here at the redraw as it always moved.
	_radar_mat.set_shader_parameter("me", me)
	# Herds off the edge of the disc: a red tick on the rim toward them.
	for b in Game.swarm.blobs:
		if b.get("asleep", false) or b.get("hidden", false):
			continue
		var bp: Vector3 = b["pos"]
		var d := Vector2(bp.x, bp.z) - me
		if d.length() > _rng:
			var u := _rd(d).normalized()
			_ci.draw_line(c + u * (rad - 7.0), c + u * (rad - 1.0), RED, 3.0)
	if ceil_holo != null and ceil_holo.alpha > 0.01:
		_radar_ceiling(c, rad, me)
	_radar_allies(c, rad, me)
	for si in lasers.sites.size():  # (outlined: they sit in the middle of the red)
		if not lasers.site_shown(si) or lasers_unknown:
			continue  # (nobody has reported this group: nothing on the map says it's there)
		var s := lasers.sites[si]
		var q := _radar_px(c, rad, Vector2(s.x, s.z) - me)
		var tri := PackedVector2Array([q + Vector2(0, -7), q + Vector2(6, 5), q + Vector2(-6, 5)])
		_ci.draw_colored_polygon(tri, RED)
		tri.append(tri[0])
		_ci.draw_polyline(tri, AMBER, 1.5)
	_radar_plan(f, c, rad, me)
	var lm_prev := Vector2.INF
	for mk in line_marks:
		# The line's marks: the charge's start a red cross, the line it mustn't reach an amber bar, a
		# dashed line between (the way it will come).
		var lp: Vector3 = mk["pos"]
		var lq := _radar_px(c, rad, Vector2(lp.x, lp.z) - me)
		if String(mk.get("col", "red")) == "cyan":
			# A friendly place (REFUGEE EXTRACTION's quay, square, lot, exit: scripts/evac.gd): a cyan ring, its
			# short name beside it (on the rim when it's off the disc). The ships are the tactical map's (too close
			# together for the disc).
			if not bool(mk.get("mini", true)):
				continue
			if (Vector2(lp.x, lp.z) - me).length() > _rng:
				lq = c + _rd(Vector2(lp.x, lp.z) - me).normalized() * (rad - 5.0)
			_ci.draw_arc(lq, 4.0, 0, TAU, 12, CYAN, 1.5)
			if String(mk.get("short", "")) != "":
				_ci.draw_string(f, lq + Vector2(6, 4), Lang.t(String(mk["short"])), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, CYAN)
			continue
		if String(mk.get("col", "red")) == "red":
			_ci.draw_line(lq - Vector2(5, 5), lq + Vector2(5, 5), RED, 2.0)
			_ci.draw_line(lq - Vector2(5, -5), lq + Vector2(5, -5), RED, 2.0)
		else:
			_ci.draw_line(lq - Vector2(8, 0), lq + Vector2(8, 0), AMBER, 3.0)
		if bool(mk.get("solo", false)):
			continue  # (a mark of its own, "solo": SEARCH AND DESTROY's found groups and targets: never joined up)
		if lm_prev != Vector2.INF:
			_ci.draw_dashed_line(lm_prev, lq, Color(RED, 0.7), 1.5, 5.0)
		lm_prev = lq
	for rl in radar_lines:
		_radar_line(rl, c, rad, me)
	for mk in (radar_marks + supply_marks if not supply_marks.is_empty() else radar_marks):
		# A supply point: a green box (an ammunition crate), on the rim if it's off the disc; named and
		# blinking while you need it.
		var mp: Vector3 = mk["pos"]
		var md := Vector2(mp.x, mp.z) - me
		var off_disc := md.length() > _rng
		var q := c + _rd(md).normalized() * (rad - 5.0) if off_disc else _radar_px(c, rad, md)
		var hot := bool(mk.get("hot", false))
		if hot and fmod(t, 0.6) > 0.42:
			continue
		_ci.draw_rect(Rect2(q - Vector2(4.5, 3.5), Vector2(9, 7)), Color(0.02, 0.1, 0.04))
		_ci.draw_rect(Rect2(q - Vector2(4.5, 3.5), Vector2(9, 7)), SUPPLY_GREEN, false, 1.5)
		_ci.draw_line(q - Vector2(4.5, 0), q + Vector2(4.5, 0), SUPPLY_GREEN, 1.0)
		if hot:
			_ci.draw_string(f, q + Vector2(7, 4), Lang.t(String(mk.get("label", "AMMO"))), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, SUPPLY_GREEN)
	for mk in post_marks:
		# A command post (the repair cross) or a FARP (the drop of fuel), on the rim if it's off the disc, as the crates are.
		var pd := Vector2(mk["pos"].x, mk["pos"].z) - me
		var pq := c + _rd(pd).normalized() * (rad - 5.0) if pd.length() > _rng else _radar_px(c, rad, pd)
		_ci.draw_rect(Rect2(pq - Vector2(5.6, 5.6), Vector2(11.2, 11.2)), Color(0.02, 0.08, 0.12))
		PostSym.unit(_ci, mk, pq, 0.7)
	var wq := _radar_px(c, rad, Vector2(waypoint.x, waypoint.z) - me)
	if SimBout.live == null:
		_ci.draw_circle(wq, 4.0, AMBER)
	if SimBout.live == null and marker_label != "" and marker_kind != "route" and wq.distance_to(c) > 28.0:
		# (what the dot is, the 0.6.7 reports #7 / #9; not while it's on top of you: the disc's middle is crowded)
		_ci.draw_string(f, wq + Vector2(-60, 14), Lang.t(marker_label), HORIZONTAL_ALIGNMENT_CENTER, 120, 9, AMBER)
	if not op_marks.is_empty():
		HudObjectives.radar(self, f, c, rad, me)
	for wm in Game.wing:
		var q := _radar_px(c, rad, Vector2(wm.pos.x, wm.pos.z) - me)
		if not wm.alive:
			_ci.draw_line(q - Vector2(3, 3), q + Vector2(3, 3), DEAD_GREY, 1.5)
			_ci.draw_line(q - Vector2(3, -3), q + Vector2(3, -3), DEAD_GREY, 1.5)
			continue
		var col: Color = FRIEND_HUMAN if wm is RemotePilot and Net.is_human(int(wm.slot)) else _wing_col(wm.slot)  # (a guest's AI wingmen are RemotePilots too)
		if TsfFight.owns(int(wm.slot)) or (PvpMatch.live != null and PvpMatch.live.is_foe(int(wm.slot))):
			col = HOSTILE_RED  # (THE TSF FIGHT: theirs; PvP: a rival)
		elif PvpMatch.live != null and PvpMatch.live.is_mate(int(wm.slot)):
			col = SQUAD_GREEN  # (PvP: my team)
		if wm.phase != "mech" or wm.downed:
			col = AMBER
		var v: Vector3 = wm.vel
		var hd: float = atan2(-v.x, -v.z) if Vector2(v.x, v.z).length() > 4.0 else float(wm.yaw)
		var fd := _rd(Vector2(-sin(hd), -cos(hd))) * (1.25 if Game.squad_bold else 1.0)
		_ci.draw_colored_polygon(PackedVector2Array([q + fd * 6.0, q + fd.orthogonal() * 3.5 - fd * 3.5, q - fd.orthogonal() * 3.5 - fd * 3.5]), col)
		Distress.blip(_ci, int(wm.slot), q)
	# You: white with a dark edge, on top (a player 2026-12-17: "when friendly units are nearby the player's marker merge to
	# friendly units marker"; it was the flight's own cyan).
	var fd := _rd(Vector2(-sin(p.yaw), -cos(p.yaw)))
	var you := PackedVector2Array([c + fd * 9, c + fd.orthogonal() * 5 - fd * 4, c - fd.orthogonal() * 5 - fd * 4])
	_ci.draw_colored_polygon(you, Color.WHITE)
	you.append(you[0])
	_ci.draw_polyline(you, Color(0.02, 0.06, 0.1), 1.5)
	if _radar_prof:
		var us := Time.get_ticks_usec() - t0
		_radar_us += us
		_radar_max = maxi(_radar_max, us)
		_radar_n += 1
		if _radar_n >= 30:
			LogBatch.out("PROF radar draw %.3fms  max %.3fms  rebuild %.3fms  mass %d  dots %d" % [_radar_us / 1000.0 / _radar_n, _radar_max / 1000.0, radar.prof_us / 1000.0, radar.mass_n, radar.dot_n])
			_radar_us = 0
			_radar_max = 0
			_radar_n = 0


## The flight plan on the minimap (scripts/flight_plan.gd; the FLIGHT PLAN setting not OFF): from
## where you are along it to the next turn point bright green, the legs after it dimmer, the next
## point ringed, the later ones dots; under the disc, the next point's name, bearing and distance.
## Each leg is drawn in pieces (the scale is a square root: a straight leg curves on it).
func _radar_plan(f: Font, c: Vector2, rad: float, me: Vector2) -> void:
	var fp := flight_plan
	if fp == null or not fp.active or Game.flight_plan == "off":
		return
	var ni := fp.next_i()
	if ni < 0:
		return
	var here := fp.point_at(fp.progress)
	var line := PackedVector2Array()
	# (the route's curves are points of their own: the bright stretch follows them to the next turn point)
	_plan_seg(line, c, rad, Vector2(here.x, here.z) - me, Vector2(fp.pts[fp.seg + 1].x, fp.pts[fp.seg + 1].z) - me)
	for i in range(fp.seg + 1, ni):
		_plan_seg(line, c, rad, Vector2(fp.pts[i].x, fp.pts[i].z) - me, Vector2(fp.pts[i + 1].x, fp.pts[i + 1].z) - me)
	_ci.draw_polyline(line, PLAN_GREEN, 2.0)
	line.clear()
	for i in range(ni, fp.pts.size() - 1):
		_plan_seg(line, c, rad, Vector2(fp.pts[i].x, fp.pts[i].z) - me, Vector2(fp.pts[i + 1].x, fp.pts[i + 1].z) - me)
	if line.size() >= 2:
		_ci.draw_polyline(line, PLAN_DIM, 1.5)
	for i in range(ni + 1, fp.pts.size()):
		if fp.wp[i] == 1:
			_ci.draw_circle(_radar_px(c, rad, Vector2(fp.pts[i].x, fp.pts[i].z) - me), 2.0 if fp.labels[i] == "" else 2.8, PLAN_DIM)
	var np := fp.pts[ni]
	var q := _radar_px(c, rad, Vector2(np.x, np.z) - me)
	_ci.draw_arc(q, 5.5, 0, TAU, 16, PLAN_GREEN, 2.0)
	var d := Vector2(np.x, np.z) - me
	var brg := fposmod(rad_to_deg(atan2(d.x, -d.y)), 360.0)
	# (an unnamed turn point reads as the place it's on the way to (the Developer's LASERJAGD notes 2026-10-21 #2,
	# "my flight is nowhere near the waypoint": a bare "WP 283° 3.9 km" read as where the flight should be, while
	# it was the PUSH route's next turn, the flight's diamond 469 m ahead on the way)
	var lab := fp.labels[ni]
	if lab == "":
		lab = "WP"
		for j in range(ni + 1, fp.labels.size()):
			if fp.labels[j] != "":
				lab = "TO " + fp.labels[j]
				break
	var cap := "%s  %03d°  %s" % [lab, roundi(brg) % 360, _dist_text(d.length())]
	if fan:  # (the roster's right under the disc here: beside its top, under the lore layout's TIMER)
		_ci.draw_string(f, Vector2(c.x + rad + 22.0, 61.0), Lang.t(cap), HORIZONTAL_ALIGNMENT_LEFT, 260, 14, PLAN_GREEN)
		return
	_ci.draw_string(f, c + Vector2(-rad - 20, rad + 24), Lang.t(cap), HORIZONTAL_ALIGNMENT_CENTER, rad * 2.0 + 40, 14, PLAN_GREEN)


func _plan_seg(line: PackedVector2Array, c: Vector2, rad: float, a: Vector2, b: Vector2) -> void:
	var n := clampi(ceili(a.distance_to(b) / 400.0), 1, 12)
	for k in range(0 if line.is_empty() else 1, n + 1):
		line.append(_radar_px(c, rad, a.lerp(b, float(k) / n)))


## The flight plan in the world, per frame: where you are along it, its ribbon and rings shown with
## the FLIGHT PLAN setting on WORLD + MAP, in the machine, alive, before the debrief.
func _plan_tick(dt: float) -> void:
	var fp := flight_plan
	if fp == null or not fp.active or p == null:
		return
	var world := Game.flight_plan == "both" and p.alive and p.phase == "mech" and results.is_empty()
	fp.tick(p.pos, world, dt)


## The upcoming turn points' names over their rings (the world part of the plan): the next one with
## its distance, the rest within the shown stretch just their names; nothing right on top of one.
func _plan_labels(f: Font, w: float, h: float) -> void:
	var fp := flight_plan
	if fp == null or not fp.active or Game.flight_plan != "both":
		return
	var ni := fp.next_i()
	if ni < 0:
		return
	var i := ni
	for k in FlightPlan.RING_N:
		if k > 0:
			i = fp.wp_after(i)  # (the turn points after it: the points along a curve aren't named)
			if i < 0:
				break
		var ahead := fp.cum[i] - fp.progress
		if ahead > FlightPlan.AHEAD * 1.1 or (i > ni and fp.labels[i] == ""):
			break
		var at := fp.pts[i] + Vector3(0, 10.0, 0)
		var d := Vector2(at.x - p.pos.x, at.z - p.pos.z).length()
		if d < 180.0:
			continue
		if marker_goal and marker_kind == "near" and Vector2(at.x - waypoint.x, at.z - waypoint.z).length() < 250.0:
			continue  # (THE GOAL MARK names it already: not two names over one place)
		var q := _proj(at)
		if q.z <= 0.0 or not _on_screen(q, w, h, 30.0):
			continue
		var s := Vector2(q.x, q.y)
		var a := (1.0 - smoothstep(FlightPlan.AHEAD * 0.8, FlightPlan.AHEAD * 1.1, ahead)) * smoothstep(180.0, 400.0, d)
		var col := Color(PLAN_GREEN, a * (1.0 if i == ni else 0.6))
		_ci.draw_line(s + Vector2(0, -4), s + Vector2(0, -16), col, 1.5)
		var lab := fp.labels[i] if fp.labels[i] != "" else "WP"
		var txt := "%s  %s" % [lab, _dist_text(d)] if i == ni else lab
		_ci.draw_string(f, s + Vector2(-90, -21), Lang.t(txt), HORIZONTAL_ALIGNMENT_CENTER, 180, 13 if i == ni else 12, col)


## The laser ceiling round you on the minimap, while the sheet shows (from its own samples, one
## quad per sample cell): solid red where the ceiling is below your top right now (climbing
## level there, you're seen), a faint red where it's within the exposure margin above it.
func _radar_ceiling(c: Vector2, rad: float, me: Vector2) -> void:
	var hs := ceil_holo.heights
	var n := CeilingHolo.G
	var sp := CeilingHolo.SPACING
	var head := ceil_holo.head_y
	var a := ceil_holo.alpha
	var quad := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
	for j in n - 1:
		for i in n - 1:
			var k := j * n + i
			var h := minf(minf(hs[k], hs[k + 1]), minf(hs[k + n], hs[k + n + 1]))
			if is_inf(h):
				continue
			var x0 := (ceil_holo.gx0 + i) * sp - me.x
			var z0 := (ceil_holo.gz0 + j) * sp - me.y
			var dc := Vector2(x0 + sp * 0.5, z0 + sp * 0.5).length()
			if dc > (n - 1) * sp * 0.5:
				continue  # (round, like the sheet)
			h += ceil_holo.anchor * exp(-dc / CeilingHolo.ANCHOR_R)
			var gap := h - head
			if gap > LaserNet.MARGIN_EXPOSURE:
				continue
			quad[0] = _radar_px(c, rad, Vector2(x0, z0))
			quad[1] = _radar_px(c, rad, Vector2(x0 + sp, z0))
			quad[2] = _radar_px(c, rad, Vector2(x0 + sp, z0 + sp))
			quad[3] = _radar_px(c, rad, Vector2(x0, z0 + sp))
			_ci.draw_colored_polygon(quad, Color(1.0, 0.12, 0.08, (0.55 if gap < 0.0 else 0.2) * a))


## One of radar_lines: each leg in ~150 m pieces (the scale is a square root: a straight leg curves on it).
func _radar_line(rl: Dictionary, c: Vector2, rad: float, me: Vector2) -> void:
	var pts: PackedVector2Array = rl["pts"]
	var col: Color = rl.get("col", RED)
	var w := float(rl.get("w", 2.0))
	var poly := PackedVector2Array()
	for i in pts.size() - 1:
		var n := clampi(ceili(pts[i].distance_to(pts[i + 1]) / 150.0), 1, 64)
		for k in n:
			poly.append(_radar_px(c, rad, pts[i].lerp(pts[i + 1], float(k) / n) - me))
	poly.append(_radar_px(c, rad, pts[pts.size() - 1] - me))
	_ci.draw_polyline(poly, col, w)
	if bool(rl.get("arrow", false)) and poly.size() >= 2:
		var tip := poly[poly.size() - 1]
		var dv := (tip - poly[poly.size() - 2]).normalized()
		_ci.draw_colored_polygon(PackedVector2Array([tip + dv * 5.0, tip - dv * 4.0 + dv.orthogonal() * 4.5, tip - dv * 4.0 - dv.orthogonal() * 4.5]), col)


## A point `d` metres (x, z) from you on the minimap: north up, a square-root range scale (100 m
## out is ~9 px, 1 km ~27 px, 12 km the rim), clamped to the rim.
func _radar_px(c: Vector2, rad: float, d: Vector2) -> Vector2:
	var l := d.length()
	if l < 0.5:
		return c
	return c + _rd(d) * (rad * sqrt(minf(l, _rng) / _rng) / l)


static func _make_blob_tex() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.55, Color(1, 1, 1, 0.9))
	var tx := GradientTexture2D.new()
	tx.gradient = g
	tx.fill = GradientTexture2D.FILL_RADIAL
	tx.fill_from = Vector2(0.5, 0.5)
	tx.fill_to = Vector2(1.0, 0.5)
	tx.width = 16
	tx.height = 16
	return tx


## Which wing a roster label belongs to: its letters ("" for plain numbers like yours).
func _wing_key(label: String) -> String:
	var out := ""
	for ch in label:
		if not ch.is_valid_int():
			out += ch
	return out.trim_suffix("-")


## The room under the ceiling the caution is about (laser_net's own: here, or just ahead at this
## speed), in the line's words. Neither has one (the caution only holding on a moment): no number.
func _room_text(fmt: String) -> String:
	var room := lasers.room_m()
	return "高度注意" if is_inf(room) else fmt % int(maxf(room, 0.0))


## THIRD PERSON (the Developer 2026-12-15, a player's F4 picture with the box across the machine: "Laser warning pop up box is
## too obtrusive in F4 mode", "id move it up top near the compass or something"): the same box at 0.7 of its size, up under
## the compass. While a radio line is on (that's the same place) it goes beside the radio box, not under it: under it, it sat over
## the reticle's ring whenever you aimed up a little (player report NDIV-V: "the altitude warning blocks the aim").
const LASER_BOX_3P := 0.7
const LASER_BOX_3P_TR := 280.0  # what the top right keeps clear: the radar disc (STANDARD, to w - 230) or the damage box (RING SIGHT, LORE: w - 264)

func _laser_box(f: Font, w: float, h: float, blink: bool) -> void:
	if lasers.level == 0:
		return
	var third := world_cam != null and world_cam.current and world_cam.is_inside_tree()
	if third:
		var x := w * 0.5 - 190.0 * LASER_BOX_3P  # (the box's left edge: centred)
		var y := 84.0
		if radio != null and not radio.current.is_empty():
			# Right of the radio box, level with it (under the kills line). A narrow HUD (under about 1650 HUD pixels: 720p, 4:3,
			# a big HUD SIZE) has no room there before the top right's radar or damage box: then under the radio box's right half,
			# clear of the reticle's ring (HudFan.ring's radius and ticks), which stays in the middle of the screen across.
			var big: bool = radio.LOUD.has(radio.current[0]) and radio.LOUD[radio.current[0]][1]
			x = w * 0.5 + (330.0 if big else 270.0) + 10.0
			if x + 380.0 * LASER_BOX_3P > w - LASER_BOX_3P_TR:
				x = w * 0.5 + clampf(h * 0.085, 58.0, 100.0) + 14.0
				y = 216.0
		_ci.draw_set_transform(Vector2(x - (w * 0.5 - 190.0) * LASER_BOX_3P, y - 222.0 * LASER_BOX_3P), 0.0, Vector2(LASER_BOX_3P, LASER_BOX_3P))
	_laser_box_at(f, w, h, blink)
	if third:
		_ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _laser_box_at(f: Font, w: float, _h: float, blink: bool) -> void:
	var lv := lasers.level
	if lv == 0:
		return
	var r := Rect2(w * 0.5 - 190, 222, 380, 92)
	if lv == 1:
		_panel(r)
		_ci.draw_rect(r, AMBER, false, 2.0)
		if lasers.in_sight:
			_ci.draw_string(f, r.position + Vector2(18, 38), Lang.t("IN SIGHT - HOLD LOW"), HORIZONTAL_ALIGNMENT_LEFT, -1, 30, AMBER)
			_ci.draw_string(f, r.position + Vector2(18, 70), Lang.t(_room_text("低空維持  %d m TO SPARE")), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, AMBER)
		else:
			_ci.draw_string(f, r.position + Vector2(18, 38), Lang.t("LASER EXPOSURE"), HORIZONTAL_ALIGNMENT_LEFT, -1, 30, AMBER)
			_ci.draw_string(f, r.position + Vector2(18, 70), Lang.t(_room_text("高度注意  %d m BELOW CEILING")), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, AMBER)
		return
	_ci.draw_rect(r, Color(0.3, 0.0, 0.0, 0.7))
	_ci.draw_rect(r, RED, false, 3.0)
	var al := lasers.alarm()
	if al == 3:
		# Above the ceiling, but every Laser-class line onto you runs through BETA (LaserNet
		# shooter_at): they hold fire while their own kind is in the way. Leave the crowd and it comes.
		# (LaserNet.los_blocked: steadied, the same answer the beep gives.)
		_ci.draw_string(f, r.position + Vector2(18, 28), Lang.t("⚠ ABOVE CEILING"), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, RED)
		_ci.draw_string(f, r.position + Vector2(18, 66), Lang.t("LOS BLOCKED"), HORIZONTAL_ALIGNMENT_LEFT, -1, 36, AMBER)
		_ci.draw_string(f, r.position + Vector2(18, 86), Lang.t("射線遮断  STAY IN COVER"), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, AMBER)
		if lasers.charge > 0.0 and not Game.hide_laser_charge:
			_ci.draw_rect(Rect2(r.position + Vector2(0, r.size.y + 6), Vector2(r.size.x, 10)), Color(0.3, 0, 0, 0.7))
			_ci.draw_rect(Rect2(r.position + Vector2(0, r.size.y + 6), Vector2(r.size.x * lasers.charge, 10)), Color(RED, 0.45))
		return
	if al == 4:
		lv = 3
	_ci.draw_string(f, r.position + Vector2(18, 28), Lang.t("⚠ LASER IRRADIATION" if lv == 3 else "⚠ LASER WARNING"), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, RED)
	if lasers.chaffed:
		# (its line runs through chaff: the beam will scatter, mostly a miss, now and then a limb. LaserNet CHAFF AS BEAM DIVERGENCE)
		var ct := "CHAFF COVER %d%%" % roundi(lasers.chaff_cover * 100.0)  # (Chaff THE TAIL-OFF: its deflection chance now)
		var cw := f.get_string_size(Lang.t(ct), HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
		_ci.draw_string(f, r.position + Vector2(r.size.x - 18 - cw, 28), Lang.t(ct), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, AMBER if lasers.chaff_cover > 0.5 else RED)
	if lv == 3 and not Game.hide_laser_charge:
		# How far the charge has got: when this fills, the beam comes. (Story missions hide it: the
		# pilot knows a Laser is charging on them, never exactly when it fires.)
		_ci.draw_rect(Rect2(r.position + Vector2(0, r.size.y + 6), Vector2(r.size.x, 10)), Color(0.3, 0, 0, 0.7))
		_ci.draw_rect(Rect2(r.position + Vector2(0, r.size.y + 6), Vector2(r.size.x * lasers.charge, 10)), RED)
	# (On the ground there's nowhere lower to go: THE NEAR FIELD's kill range sees feet on the ground. Cover or chaff.)
	var grounded := p.agl < 1.5
	if blink or lv == 3:
		_ci.draw_string(f, r.position + Vector2(18, 68), Lang.t("TAKE COVER" if grounded else "DESCEND"), HORIZONTAL_ALIGNMENT_LEFT, -1, 44, RED)
	_ci.draw_string(f, r.position + Vector2(220 if not grounded else 300, 82), Lang.t("遮蔽物へ" if grounded else "高度を下げろ"), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, RED)


func _radio_box(f: Font, h: float) -> void:
	if radio.current.is_empty():
		return
	var sp: Dictionary = Radio.speaker_info(radio.current[1])
	# A line that cuts through everything (radio_lines.json "clear"): a bigger box, bigger type.
	var big: bool = radio.LOUD.has(radio.current[0]) and radio.LOUD[radio.current[0]][1]
	var r := Rect2(size.x * 0.5 - (330 if big else 270), 80, 660 if big else 540, 132)  # radio: top centre, under the compass
	var line := Lang.t(String(radio.current[2]))
	var inset: bool = _comms != null and _comms.has_window(String(radio.current[1]))  # (PILOT COMMS: their picture's in its own window)
	var left := 14.0 if inset else 136.0
	var width := r.size.x - left - 12.0
	var px := 19 if big else 15
	if inset:
		# (as tall as the whole line, not what's typed so far: the box keeps still)
		r.size.y = 42.0 + ceilf(f.get_multiline_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, width, px, 5).y)
	_panel(r)
	_ci.draw_rect(r, AMBER if big else CYAN_DIM, false, 3.0 if big else 1.0)
	if inset:
		_comms.draw_window(_ci, _radio_face(sp, line), sp["col"])
	else:
		_radio_portrait(f, r, sp, line)
	var who: String = sp["name"] if sp["name"] == radio.current[1] or sp.get("solo", false) else "%s  %s" % [radio.current[1], sp["name"]]
	if Radio.CAST.has(radio.current[1]):
		who = sp["name"]
	if radio.current[1] == "ME":
		who = _pilot_label(Net.my_slot) + "  " + _pilot_name(Net.my_slot)
	_ci.draw_string(f, r.position + Vector2(left, 24), Lang.who(who), HORIZONTAL_ALIGNMENT_LEFT, -1, _fit_px(f, who, 18 if big else 16, width), sp["col"])  # (a long name: smaller)
	var text := line.substr(0, int(radio.shown))
	_ci.draw_multiline_string(f, r.position + Vector2(left, 50 if big else 48), text, HORIZONTAL_ALIGNMENT_LEFT, width, px, 5, AMBER if big else CYAN)


## The speaker's still picture, its mouth open or shut (null: none, their tag's drawn).
func _radio_face(sp: Dictionary, line: String) -> Texture2D:
	var tex := _portrait(String(sp.get("portrait", radio.current[1])))
	if radio.current[1] == "ME":  # your own pilot's anime portrait (cached), mouth flapping while the line types out
		var typing := radio.shown < line.length()
		tex = PilotPortrait.texture(Pilots.flying_look(), typing and int(t * 7.0) % 2 == 0)
	elif sp.has("look"):  # a generated wingmate (scripts/pilot_gen.gd): their face, talking
		var typing := radio.shown < line.length()
		tex = PilotPortrait.texture(sp["look"], typing and int(t * 7.0) % 2 == 0)
	elif tex != null and radio.shown < line.length() and int(t * 7.0) % 2 == 0:
		# a fixed portrait with a mouth-open frame (assets/portraits/<id>_talk.png, e.g. Col. Kuze's "hq")
		var talk := _portrait(String(sp.get("portrait", radio.current[1])) + "_talk")
		if talk:
			tex = talk
	return tex


func _radio_portrait(f: Font, r: Rect2, sp: Dictionary, line: String) -> void:
	# The speaker's comm feed: their portrait, flickering a little like a live video link.
	var pr := Rect2(r.position + Vector2(8, 8), Vector2(116, 116))
	var tex := _radio_face(sp, line)
	if tex:
		var flick := 0.88 + 0.12 * sin(t * 37.0) * sin(t * 11.0)
		_ci.draw_texture_rect(tex, pr, false, Color(flick, flick, flick))
		for yy in range(0, 116, 3):
			_ci.draw_line(pr.position + Vector2(0, yy), pr.position + Vector2(116, yy), Color(0, 0, 0, 0.12))
	else:
		_ci.draw_rect(pr, Color(sp["col"].r * 0.3, sp["col"].g * 0.3, sp["col"].b * 0.3))
		_ci.draw_string(f, pr.position + Vector2(0, 68), Lang.t(String(sp.get("tag", radio.current[1]))), HORIZONTAL_ALIGNMENT_CENTER, 116, 30, sp["col"])
	_ci.draw_rect(pr, sp["col"], false, 2.0)


const PORTRAIT_DIR := "res://assets/portraits/"
var _portraits := {}


func _portrait(id: String) -> Texture2D:
	var swap := PortraitSwap.face(id.to_lower().trim_suffix("_talk"))  # (the player's own picture of them, chosen in the chat)
	if swap != null:
		return swap
	if not _portraits.has(id):
		var path := PORTRAIT_DIR + "%s.png" % id.to_lower()
		var there := ResourceLoader.exists(path)
		if there and id.ends_with("_talk"):  # (not the game's own over a mod's picture)
			there = PilotPortrait.variant(path.trim_suffix("_talk.png"), "_talk")
		_portraits[id] = load(path) if there else null
	return _portraits[id]


## A death-screen hit line's parts: what it took (the worst two), and the torso left after it.
func _hit_took(hb: Array) -> String:
	var took: Dictionary = hb[3] if hb.size() > 3 else {}
	var ps := took.keys()
	ps.sort_custom(func(a, b) -> bool: return float(took[a]) > float(took[b]))
	var out := []
	for pn in ps.slice(0, 2):
		if pn != "torso":
			out.append("%s -%d" % [PilotMech.PART_NAMES.get(pn, String(pn).to_upper()), roundi(float(took[pn]))])
	out.append("TORSO %d%%" % roundi(float(hb[1]) * 100.0))
	return "  ".join(out)


func _dead(f: Font, w: float, h: float) -> void:
	if after_funeral:
		_ci.draw_rect(Rect2(0, 0, w, h), Color.BLACK)
		return
	_ci.draw_rect(Rect2(0, 0, w, h), Color(0, 0, 0, 0.35))
	if not aa.is_empty():
		_after_action(f, w, h)
		return
	if p.cause == Misconduct.CAUSE:
		# Relieved of command (scripts/misconduct.gd): not lost; locked out and waiting for the MPs.
		_ci.draw_string(f, Vector2(w * 0.5 - 170, h * 0.5 - 20), Lang.t("RELIEVED OF COMMAND"), HORIZONTAL_ALIGNMENT_LEFT, -1, 44, RED)
		_ci.draw_string(f, Vector2(w * 0.5 - 170, h * 0.5 + 20), Lang.t("REMOTE LOCKOUT - ARRESTED   指揮権剥奪・拘束"), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, RED)
	else:
		_ci.draw_string(f, Vector2(w * 0.5 - 170, h * 0.5 - 20), Lang.t("SIGNAL LOST"), HORIZONTAL_ALIGNMENT_LEFT, -1, 52, RED)
		_ci.draw_string(f, Vector2(w * 0.5 - 170, h * 0.5 + 20), Lang.t(p.cause), HORIZONTAL_ALIGNMENT_LEFT, -1, 24, RED)
		# The hard hits that got it there (the last minute's), oldest first, each with the torso left
		# after it: two collisions and a swipe read as that, not as "one-shot".
		var hy := h * 0.5 + 96
		var now := Time.get_ticks_msec()
		for hb in p.hits:
			if now - int(hb[2]) > 60000:
				continue
			_ci.draw_string(f, Vector2(w * 0.5 - 170, hy), Lang.t("%s   - %s" % [String(hb[0]), _hit_took(hb)]), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(RED, 0.75))
			hy += 20
	if sim:
		_ci.draw_string(f, Vector2(w * 0.5 - 170, h * 0.5 + 60), Lang.t("SIMULATION - resetting the step..."), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, CYAN_DIM)
		_radio_box(f, h)
		return
	if hold_return or OpRespawn.mine_coming():  # (ARCADE RESPAWNS: a reserve TSF on its way, no way out offered; back once none are left)
		_radio_box(f, h)
		return
	_ci.draw_string(f, Vector2(w * 0.5 - 170, h * 0.5 + 60), Lang.t(_dead_hint() if Net.online() else ("%s: return to base" % KeyBinds.short("restart") if reset_in < 0.0 else "%s: return to base now   (%d)" % [KeyBinds.short("restart"), maxi(ceili(reset_in), 0)])), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, CYAN_DIM)
	_radio_box(f, h)


## Dead online: what you can do now.
func _dead_hint() -> String:
	if Net.role == "host":
		return "HOST: your game runs this sortie - you'll return when it ends" if other_humans_flying else "Host: R to return the wing to base"
	return "Waiting for the host    %s: return to lobby (a new pilot)" % KeyBinds.short("skip_debrief")


## SPECTATING: the living pilot's numbers over their cockpit view (only what their state carries:
## no propellant or heat), the wing roster, the radio, and what you can do.
func _spectate(f: Font, w: float, h: float) -> void:
	var cs := String(spectating.get("cs", ""))
	var top := "SPECTATING: %s" % cs
	var tw := f.get_string_size(Lang.t(top), HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x
	var who := "ANOTHER FLIGHT" if bool(spectating.get("other", false)) else "SLOT %02d" % int(spectating.get("slot", 0))  # (another flight's machine: Spectate.candidates)
	var sub := "%s   %d / %d   SPACE / CLICK: next   RIGHT CLICK: back" % [who, int(spectating.get("n", 1)), int(spectating.get("of", 1))]
	if not bool(spectating.get("human", true)):
		sub = "NO PILOT LEFT FLYING - THE AI WING   " + sub
	var free := bool(spectating.get("free", false))  # (FreeCam.lost: the free camera, the battle and not one pilot's numbers)
	if free:
		top = "FREE CAMERA: FOLLOWING %s" % cs if bool(spectating.get("follow", false)) else "FREE CAMERA"
		tw = f.get_string_size(Lang.t(top), HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x
		sub = "WASD: move   E / Q: up, down   WHEEL: zoom   SHIFT: fast   CLICK: follow a TSF   %s: cockpit" % KeyBinds.short("free_camera")
	elif bool(spectating.get("free_ok", false)) and KeyBinds.short("free_camera") != "":
		sub += "   %s: free camera" % KeyBinds.short("free_camera")
	var sw := f.get_string_size(Lang.t(sub), HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	var pw := maxf(tw, sw)  # (the panel as wide as the wider line: the second ran out past it)
	_panel(Rect2(w * 0.5 - pw * 0.5 - 16, 220, pw + 32, 64))  # (under CP's radio box, 80-212 px: _radio_box; OpRespawn's countdown under this, from 292)
	_ci.draw_string(f, Vector2(w * 0.5 - tw * 0.5, 254), Lang.t(top), HORIZONTAL_ALIGNMENT_LEFT, -1, 30, AMBER)
	_ci.draw_string(f, Vector2(w * 0.5 - sw * 0.5, 276), Lang.t(sub), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, CYAN_DIM)
	_roster(f)
	if not op_objs.is_empty():
		HudObjectives.box(self, f, fmod(t, 0.5) < 0.28)
	if not free:
		_spectate_numbers(f, w, h)
	var menu_key: String = PadInput.code_name(PadInput.MENU) if PadInput.using else "Esc"
	var coming := OpRespawn.mine_coming()  # (ARCADE RESPAWNS: a reserve TSF on its way: no way out offered; back once none are left)
	var host_line := bool(spectating.get("host", false)) and not coming
	var foot := "%s: menu" % menu_key if coming else ("HOST: your game runs this sortie - you'll return when it ends" if host_line else "%s: return to lobby (enlist a new pilot)    %s: menu" % [KeyBinds.short("skip_debrief"), menu_key])
	_ci.draw_string(f, Vector2(w * 0.5 - f.get_string_size(Lang.t(foot), HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x * 0.5, h - 124), Lang.t(foot), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, AMBER if host_line else CYAN_DIM)
	_radio_box(f, h)


## The watched pilot's speed, altitude and damage, from their cockpit (or F3 / F4 outside it).
func _spectate_numbers(f: Font, w: float, h: float) -> void:
	var sp := spec_p
	_bracket(Vector2(40, h * 0.5 - 70), 120, false)
	_ci.draw_string(f, Vector2(56, h * 0.5 - 44), Lang.t("SPEED"), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, CYAN)
	_ci.draw_string(f, Vector2(52, h * 0.5 + 18), "%d" % roundi(sp.speed_kmh()), HORIZONTAL_ALIGNMENT_LEFT, -1, 64, CYAN)
	_ci.draw_string(f, Vector2(196, h * 0.5 + 18), Lang.t("km/h"), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, CYAN)
	_ci.draw_string(f, Vector2(56, h * 0.5 + 48), Lang.t(mode_text(sp)), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, CYAN)
	_bracket(Vector2(w - 40, h * 0.5 - 70), 120, true)
	_ci.draw_string(f, Vector2(w - 220, h * 0.5 - 44), Lang.t("ALT (AGL)"), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, CYAN)
	_ci.draw_string(f, Vector2(w - 230, h * 0.5 + 18), "%d" % roundi(sp.agl), HORIZONTAL_ALIGNMENT_LEFT, -1, 64, CYAN)
	_ci.draw_string(f, Vector2(w - 90, h * 0.5 + 18), "m", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, CYAN)
	var lost := []
	for k in sp.parts:
		if float(sp.parts[k]) <= 0.0:
			lost.append(String(k).replace("_", " ").to_upper())
	var dmg := "NO DAMAGE REPORTED" if lost.is_empty() else "LOST: " + ", ".join(lost)
	_ci.draw_string(f, Vector2(w * 0.5 - f.get_string_size(Lang.t(dmg), HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x * 0.5, h - 150), Lang.t(dmg), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, RED if not lost.is_empty() else CYAN_DIM)


## The after-action over the black (scripts/after_action.gd): your SIGNAL LOST small at the top, the
## flight on the datalink, each slot's state as CP gets it (in contact, withdrawing, signal lost,
## extracted), the radio underneath.
func _after_action(f: Font, w: float, h: float) -> void:
	var k := clampf((t - float(aa.get("t0", t))) / 2.0, 0.0, 1.0)
	_ci.draw_rect(Rect2(0, 0, w, h), Color(0, 0, 0, 0.55 * k + 0.1))
	var x := w * 0.5 - 330.0
	var y := h * 0.5 - 210.0
	_ci.draw_string(f, Vector2(x, y), Lang.t("SIGNAL LOST  -  %s" % p.cause), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(RED, 0.8))
	_ci.draw_string(f, Vector2(x, y + 44), Lang.t("AFTER-ACTION   戦闘後経過"), HORIZONTAL_ALIGNMENT_LEFT, -1, 34, AMBER)
	_ci.draw_string(f, Vector2(x, y + 68), Lang.t("DATALINK  -  FLIGHT STATUS AS REPORTED TO CP"), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, CYAN_DIM)
	var cols := {"cyan": CYAN, "amber": AMBER, "red": RED}
	var rows: Array = aa.get("rows", [])
	for i in rows.size():
		var r: Array = rows[i]
		var ry := y + 108 + i * 34
		var c: Color = cols.get(String(r[3]), CYAN)
		var blink := String(r[3]) == "red" and fmod(t, 0.8) < 0.4
		_ci.draw_string(f, Vector2(x, ry), Lang.t(_pilot_label(int(r[0]))), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, c)
		_ci.draw_string(f, Vector2(x + 110, ry), Lang.t(String(r[1])), HORIZONTAL_ALIGNMENT_LEFT, 200, 20, c)
		_ci.draw_string(f, Vector2(x + 330, ry), Lang.t(String(r[2])), HORIZONTAL_ALIGNMENT_LEFT, 330, 18, Color(c, 0.6) if blink else c)
	if not Net.online() or Net.role == "host":
		_ci.draw_string(f, Vector2(x, y + 128 + rows.size() * 34), Lang.t("%s: skip to the debrief" % KeyBinds.short("skip_debrief")), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, CYAN_DIM)
	_radio_box(f, h)


func _bracket(at: Vector2, tall: float, flip: bool) -> void:
	var d := -1.0 if flip else 1.0
	_ci.draw_polyline(PackedVector2Array([at + Vector2(10 * d, 0), at, at + Vector2(0, tall), at + Vector2(10 * d, tall)]), CYAN, 3.0)


func _panel(r: Rect2) -> void:
	_ci.draw_rect(r, PANEL)


const TARGET_RANGE := 600.0  # weapons range: Laser-class closer than this get a lock-on marker


## Priority targets: every live Laser-class within range gets a red lock-on box (they're tiny
## and buried in the herd), with its distance; off-screen ones get an arrow at the edge.
func _priority_targets(f: Font, w: float, h: float) -> void:
	var sw = Game.swarm
	if sw == null or not p.alive:
		return
	var labelled: Array[Vector2] = []
	if lasers_unknown:
		return
	var off_d := [INF, INF]  # the nearest off screen, left and right: its range and where (_proj)
	var off_q := [Vector3.ZERO, Vector3.ZERO]
	var r2 := TARGET_RANGE * TARGET_RANGE
	var al := Swarm._cur._alive  # (the store's arrays by id, read directly: an accessor call per BETA costs ~5x the old Dictionary read, perf 2026-12-08; every record here is a real one and nothing in this loop writes the arrays) (sw.lasers holds real records only)
	var dt := Swarm._cur._det
	var pa := Swarm._cur._pos
	var bl := Swarm._cur._bl
	var of := Swarm._cur._off
	for l in sw.lasers:
		var id: int = l["id"]
		if al[id] == 0:
			continue
		var bi: int = bl[id]
		var at: Vector3 = pa[id] if dt[id] != 0 else (sw.blobs[bi]["pos"] as Vector3) + of[id]
		var hx := at.x - p.pos.x
		var hz := at.z - p.pos.z
		if hx * hx + hz * hz > r2:
			continue  # (out of range across the ground already: out of range, whatever its height)
		if bool(sw.blobs[bi].get("asleep", false)) or not lasers.blob_shown(bi):
			continue  # (asleep: lying hidden, not yet a Laser-class anyone has seen; or a group nobody has reported)
		at.y = Terrain.height(at.x, at.z) + 2.7  # (its body's middle: Swarm _HALF_H)
		var to := at - p.pos
		var dist := to.length()
		if dist > TARGET_RANGE:
			continue
		var spin := t * 2.5
		var pulse := 0.5 + 0.5 * sin(t * 8.0)
		# (through _proj: from the eye, not the feet. From the feet the box sat ~15 m over a Laser-class 100 m off,
		# the Developer 2026-10-27)
		var pq := _proj(at, true)
		var on_screen := pq.z > 0.0
		var s := Vector2(pq.x, pq.y)
		if on_screen and Game.zoom != null and Game.zoom.shown:
			s = Game.zoom.mark_at(at, s, false)  # (as TargetId's: on it in the zoom's picture, none under the picture out of its frame)
			if not s.is_finite():
				continue
		if on_screen:
			on_screen = Rect2(20, 20, w - 40, h - 40).has_point(s)
		if on_screen:
			var r := clampf(4000.0 / maxf(dist, 1.0), 14.0, 40.0)
			for i in 4:  # four rotating corner brackets
				var a := spin + i * TAU / 4.0
				var c := s + Vector2(cos(a), sin(a)) * r
				var u := Vector2(cos(a + 2.4), sin(a + 2.4)) * r * 0.45
				var v := Vector2(cos(a - 2.4), sin(a - 2.4)) * r * 0.45
				_ci.draw_polyline(PackedVector2Array([c + u, c, c + v]), RED, 2.5)
			_ci.draw_circle(s, 3.0, Color(RED, pulse))
			var crowded := false
			for q in labelled:
				crowded = crowded or q.distance_to(s) < 70.0
			if crowded:
				continue
			labelled.append(s)
			_ci.draw_string(f, s + Vector2(-60, r + 18), Lang.t("LASER  %s" % ("%d m" % roundi(dist) if dist < 1000.0 else "%.1f km" % (dist / 1000.0))), HORIZONTAL_ALIGNMENT_CENTER, 120, 14, RED)
		else:
			# (off screen: one arrow a side, to the nearest there. One for each of a group piled them all up over SPEED
			# and ALT, unreadable: the Developer's players "lose track of where the next laser class is", 2026-12-12)
			var sd := 1 if (pq.x >= w * 0.5 if pq.z > 0.0 else pq.x >= 0.0) else 0
			if dist < float(off_d[sd]):
				off_d[sd] = dist
				off_q[sd] = pq
	for sd in 2:
		if float(off_d[sd]) < INF:
			_edge_arrow(f, off_q[sd], w, h, RED, "LASER %s" % _dist_text(off_d[sd]))
