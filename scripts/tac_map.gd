class_name TacMap
extends Control
## THE TACTICAL MAP (Tab, HELD): a personal projection in the pilot's eyes (the helmet's retinal
## display, not the cockpit's screens): a translucent hologram over the whole view while Tab is held,
## up in ~0.12 s, gone as fast on release. Gameplay goes on under it (no pause; in multiplayer it's
## this machine's alone). A child of the HUD: hidden with it (cinematics, the lounge has none).
##
## What it shows (only what the radar and the HUD know: no unreported Laser-class, no sleeping herd):
##   the zone: its shaded relief, water, forest, roads and rivers (baked ONCE per zone into a texture:
##     tacmap_bake.gdshader + _bake_vectors), contours and the grid (tacmap.gdshader, per pixel), the
##     towns, the base, the FARPs / posts, the front line (the sorties' trench line: SortieGen.roles);
##   you (heading, the velocity vector: where you'll be in 10 / 20 / 30 s) and the wing (callsign,
##     the radar's colour, AI / HUMAN, status: in the machine / DOWN / EJECTED / ON FOOT / KIA);
##   the BETA: the radar's mass picture (RadarPlot's MultiMeshes, shaders/radar_mass.gdshader on a
##     linear scale) with each herd's outline and its way and speed, the broken-off ones, confirmed
##     Laser-class groups (triangles, as the radar), Destroyer-class charges (a line ahead of each);
##   the mission: the waypoint (and its ring), the flight plan, the objective lines and marks
##     (radar_lines, line_marks: the "stop them here" lanes, the charge's start / the line it mustn't
##     reach), supply points, the laser ceiling's no-fly cells while the sheet shows; the objective text.
##   A scale bar, a north arrow, the grid's km, a legend. Mouse wheel (while held): zoom.
##
## COST: nothing at all while it's down (hidden, no processing; RadarPlot's extents off). Up: the
## ground is one quad (its relief a cached texture), the herd two draw calls, the vector layer
## redrawn at DYN_HZ, the frame and legend only when the scale or the text changes.
##
## Tests: --tacmap-hold=T0:T1[,T0:T1...] holds it over those mission seconds (as Tab would; a
## "TACMAP PASS ..." line when a hold ends), --tacmap-zoom=N its starting zoom (0 closest .. 4 the
## whole zone), --tacmap-unseen it works but isn't drawn (the hand's gesture captures), --tacmap-log a line on each open / close; with --prof, "PROF tacmap" lines.

const HudObjectives := preload("res://scripts/hud_objectives.gd")
const OPEN_S := 0.12
const DYN_HZ := 15.0
const ZOOMS := [4000.0, 7000.0, 12000.0, 20000.0, 34000.0]  # m the map's height shows
const ZOOM_DEFAULT := 2
const BAKE_PX := 2048
const CYAN := Color(0.45, 0.85, 1.0)
const CYAN_DIM := Color(0.45, 0.85, 1.0, 0.5)
const RED := Color(1.0, 0.2, 0.16)
const AMBER := Color(1.0, 0.68, 0.2)
const GREEN := Color(0.35, 1.0, 0.55)
const PALE := Color(0.82, 0.92, 1.0)
const PANEL := Color(0.01, 0.05, 0.08, 0.72)
const BAKE_SHADER := preload("res://shaders/tacmap_bake.gdshader")
const MAP_SHADER := preload("res://shaders/tacmap.gdshader")
const VEIL_SHADER := preload("res://shaders/tacmap_veil.gdshader")
const MASS_SHADER := preload("res://shaders/radar_mass.gdshader")

var hud: Hud
var main: Node  # main.gd (mission_t, the pause menu, the chat)
var held := false
var _k := 0.0  # 0..1: how far up it is
var _zoom_i := ZOOM_DEFAULT
var _span := 12000.0  # m the map's height shows now (eases to ZOOMS[_zoom_i])
var _m_px := 20.0
var _view := Vector2.ZERO  # world x, z at the map's centre
var _ui := 1.0
var _rect := Rect2()  # the map, in this Control
var _laid := Vector2.ZERO  # the size _layout() was done for
var _acc := 0.0
var _chrome_key := []
var _font: Font

var _veil: ColorRect
var _clip: Control
var _base: ColorRect
var _herd: Control
var _dyn: Control
var _stat: Control
var _stat_view := Vector2.INF
var _stat_mpx := 0.0
var _plan_key := []
var _chrome: Control
var _blob: GradientTexture2D
var _base_mat := ShaderMaterial.new()
var _herd_mat := ShaderMaterial.new()
var _veil_mat := ShaderMaterial.new()

# The zone's places, read once (world x, z): [pos, label, kind, r]
var _places: Array = []
## The front lines: [{pts: PackedVector2Array (world x, z), dir: Vector2 (toward the enemy), label, col}]. The
## zone's own (the sorties' trench line: FRONT), or the mission's "front_lines" (FIREFLIES, the Developer
## 2026-10-20: the FORWARD LINE north of the depot, and the zone's front as the LAST LINE before the base):
## [{"line": [[x, z], ...] | "zone": true (the zone's own), "front": [dx, dz], "label", "col": "red" | "amber"}].
var _fronts: Array = []
var _zone_name := ""

## The baked relief per zone (and terrain version): "zone:v" -> Texture2D. Kept for the session.
static var _relief := {}
var _bake_vp: SubViewport
var _bake_key := ""

# Tests and profiling.
var _hold_win: Array = []  # [[t0, t1], ...] mission seconds
var _log := false
var _no_show := "--tacmap-unseen" in OS.get_cmdline_user_args()  # (tests: the cockpit gesture without the map over it)
var _prof := false
var _p_us := 0
var _p_max := 0
var _p_n := 0
var _p_chrome := 0
var _t_opens := 0
var _t_draws := 0
var _t_us := 0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_font = Game.own_font()
	_veil = ColorRect.new()
	_veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_veil_mat.shader = VEIL_SHADER
	_veil.material = _veil_mat
	add_child(_veil)
	_clip = Control.new()
	_clip.clip_contents = true
	_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_clip)
	_base = ColorRect.new()
	_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_base_mat.shader = MAP_SHADER
	_base.material = _base_mat
	_clip.add_child(_base)
	_herd = Control.new()
	_herd.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_herd_mat.shader = MASS_SHADER
	_herd.material = _herd_mat
	_herd.draw.connect(_draw_herd)
	_herd.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR  # (big soft discs: the radar's 16 px blob, smoothed)
	_clip.add_child(_herd)
	_stat = Control.new()
	_stat.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stat.draw.connect(_draw_stat)
	_clip.add_child(_stat)
	_dyn = Control.new()
	_dyn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dyn.draw.connect(_draw_dyn_timed)
	_clip.add_child(_dyn)
	_chrome = Control.new()
	_chrome.set_anchors_preset(Control.PRESET_FULL_RECT)
	_chrome.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chrome.draw.connect(_draw_chrome)
	add_child(_chrome)
	var args := OS.get_cmdline_user_args()
	_prof = "--prof" in args
	_log = "--tacmap-log" in args
	for a in args:
		if a.begins_with("--tacmap-hold="):
			for w in a.substr(14).split(","):
				var ab := w.split(":")
				_hold_win.append([float(ab[0]), float(ab[1]) if ab.size() > 1 else float(ab[0]) + 5.0])
			_log = true
		elif a.begins_with("--tacmap-zoom="):
			_zoom_i = clampi(int(a.substr(14)), 0, ZOOMS.size() - 1)
	_span = ZOOMS[_zoom_i]
	set_process(not _hold_win.is_empty())  # (down: no processing at all, unless a test holds it)
	set_process_input(false)
	_read_zone()
	_bake()


## The zone's fixed places, once: the base, the towns, the FARPs and posts, the front line.
func _read_zone() -> void:
	var zd: Dictionary = Terrain.zone_data
	_zone_name = String(zd.get("name", "TRAINING AREA" if Terrain.zone == Terrain.DEFAULT_ZONE else Terrain.zone.to_upper()))
	var b = zd.get("base")
	if b is Dictionary:
		_places.append([Vector2(float(b["x"]), float(b["z"])), String(b.get("name", "BASE")), "base", 0.0])
	# A story's own names for the zone's villages (its "place_names": {village id: NAME or [NAME, name_ja]}, that
	# mission only: FIREFLIES calls kitayama's Nakamura "Kamiyama"); the zone itself is untouched. (Read from the
	# mission's file: the map is built before the story.)
	var pn: Dictionary = {}
	var md_lines = null
	var mpath := "res://data/missions/%s.json" % Game.mission_id
	if Game.mission_id != "" and FileAccess.file_exists(mpath):
		var md = Mods.read_json(mpath)
		if md is Dictionary and String(md.get("zone", "")) == Terrain.zone and md.get("story") is Dictionary:
			pn = md["story"].get("place_names", {})
		if md is Dictionary and String(md.get("zone", "")) == Terrain.zone:
			md_lines = md.get("front_lines", null)
	for v in zd.get("villages", []):
		if v is Dictionary:
			var nm := String(v.get("name", ""))
			if pn.has(String(v.get("id", ""))):
				var o = pn[String(v["id"])]
				nm = String(o[0]) if o is Array else String(o)
			_places.append([Vector2(float(v["x"]), float(v["z"])), nm, "town", float(v.get("r", 250.0))])
	for f in zd.get("features", []):
		if f is Dictionary and String(f.get("type", "")) == "town" and f.get("c") is Array:
			_places.append([Vector2(float(f["c"][0]), float(f["c"][1])), String(f.get("name", "")), "town", float(f.get("r", 250.0))])
	var wps = zd.get("waypoints", {})
	if wps is Dictionary:
		for k in wps:
			var w = wps[k]
			if w is Dictionary and String(w.get("role", "")) == "resupply":
				var kind := String(w.get("kind", "post"))
				if kind == "airfield":
					continue  # (the base, already)
				_places.append([Vector2(float(w["x"]), float(w["z"])), kind.to_upper(), "supply", 0.0])
	var zf := PackedVector2Array()
	var zdir := Vector2(0, -1)
	var fr = SortieGen.roles(Terrain.zone).get("front") if Terrain.zone != Terrain.DEFAULT_ZONE else null
	if fr is Dictionary:
		for q in fr.get("line", []):
			zf.append(Vector2(float(q[0]), float(q[1])))
		var fd: Array = fr.get("front_dir", [0, -1])
		zdir = Vector2(float(fd[0]), float(fd[1])).normalized()
	var mfl = md_lines
	if mfl is Array and not (mfl as Array).is_empty():
		for L in mfl:
			if not L is Dictionary:
				continue
			var pts := PackedVector2Array()
			var dir := zdir
			if bool(L.get("zone", false)):
				pts = zf
			else:
				for q in L.get("line", []):
					pts.append(Vector2(float(q[0]), float(q[1])))
				var fd2: Array = L.get("front", [0, -1])
				dir = Vector2(float(fd2[0]), float(fd2[1])).normalized()
			if pts.size() >= 2:
				_fronts.append({"pts": pts, "dir": dir, "label": String(L.get("label", "FRONT  前線")), "col": RED if String(L.get("col", "amber")) == "red" else AMBER})
	elif zf.size() >= 2 and mfl == null:  # ("front_lines": []: a mission that says there's none, the empty maps')
		_fronts.append({"pts": zf, "dir": zdir, "label": "FRONT  前線", "col": AMBER})


# --- holding it -------------------------------------------------------------------------------

## Tab pressed (main.gd): up it comes, if the pilot can look at it now (true: it did).
## The map comes up once the pilot's fingers reach the visor control (the "visor" gesture, the
## Developer: immersion over the 0.2 s); let go of Tab before then and it never opens.
const OPEN_DELAY := 0.2  # (the gesture's fingers reach the visor control at 0.20 s)
var _pending := -1.0


func press() -> bool:
	if not _allowed():
		return false
	if not held and _pending < 0.0:
		_pending = OPEN_DELAY
		set_process(true)
	return true


func _allowed() -> bool:
	var p := hud.p if hud != null else null
	if p == null or not p.alive or not hud.results.is_empty() or not hud.is_visible_in_tree():
		return false
	if main != null:
		if main.get("pause_menu") != null and main.pause_menu.is_open:
			return false
		if main.get("comms") != null and main.comms.typing:
			return false
		if TypingGuard.active():
			return false
	return true


func _open() -> void:
	if held:
		return
	held = true
	_t_opens += 1
	visible = true
	set_process(true)
	set_process_input(true)
	hud.radar.want_extents = true
	hud.radar.blob_ext.clear()  # (stale from the last time: the herds' boxes till the plot's next rebuild)
	_layout()
	_acc = 1.0  # (the first frame draws everything)
	_stat_mpx = 0.0
	_chrome_key = []
	if _log:
		LogBatch.out("TACMAP open t %.2f zoom %d (%.0f m)" % [_mission_t(), _zoom_i, ZOOMS[_zoom_i]])


func _close() -> void:
	held = false
	set_process_input(false)
	if _log:
		LogBatch.out("TACMAP close t %.2f" % _mission_t())


func _mission_t() -> float:
	return float(main.mission_t) if main != null else 0.0


func _test_hold() -> bool:
	var t := _mission_t()
	for w in _hold_win:
		if t >= float(w[0]) and t < float(w[1]):
			return true
	return false


func _process(dt: float) -> void:
	if _pending >= 0.0:
		_pending -= dt
		if not Input.is_action_pressed("tactical_map") or not _allowed():
			_pending = -1.0
		elif _pending < 0.0:
			_open()
	var testing := false
	if not _hold_win.is_empty():
		testing = _test_hold() and _allowed()
		if testing and not held:
			_open()
		elif not testing and held and _t_opens > 0 and not Input.is_action_pressed("tactical_map"):
			_close()
			_test_verdict()
	if held and not testing and (not Input.is_action_pressed("tactical_map") or not _allowed()):
		_close()  # (Tab let go, or the pilot can't look at it now: dead, the debrief, the menu, the chat)
	# up / down
	_k = move_toward(_k, 1.0 if held else 0.0, dt / OPEN_S)
	if _k <= 0.0 and not held:
		visible = false
		hud.radar.want_extents = false
		set_process(not _hold_win.is_empty() or _pending >= 0.0)
		return
	var e := _k * _k * (3.0 - 2.0 * _k)
	modulate.a = 0.0 if _no_show else e
	pivot_offset = size * 0.5
	scale = Vector2.ONE * lerpf(0.965, 1.0, e)
	_base_mat.set_shader_parameter("open", _k)
	_veil_mat.set_shader_parameter("open", e)
	# the zoom eases; the content follows at DYN_HZ
	_span = lerpf(_span, ZOOMS[_zoom_i], 1.0 - exp(-14.0 * dt))
	_acc += dt
	if _acc >= 1.0 / DYN_HZ:
		_acc = fmod(_acc, 1.0 / DYN_HZ)
		_tick()


## A wheel notch (only while it's held: the NOE throttle never sees it then): zoom in / out.
func _input(event: InputEvent) -> void:
	if not held or not (event is InputEventMouseButton) or not event.pressed:
		return
	var mb := event as InputEventMouseButton
	if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
		_zoom_i = maxi(_zoom_i - 1, 0)
	elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		_zoom_i = mini(_zoom_i + 1, ZOOMS.size() - 1)
	else:
		return
	get_viewport().set_input_as_handled()


func _layout() -> void:
	position = Vector2.ZERO
	size = hud.size  # (hidden till now: anchors aren't kept up for it)
	_veil.position = Vector2.ZERO
	_veil.size = size
	_chrome.position = Vector2.ZERO
	_chrome.size = size
	_laid = size
	_ui = maxf(size.y / 720.0, 0.5)
	var mx := maxf(size.x * 0.03, 24.0 * _ui)
	var my := 30.0 * _ui
	_rect = Rect2(mx, my, maxf(size.x - mx * 2.0, 64.0), maxf(size.y - my * 2.0, 64.0))
	_clip.position = _rect.position
	_clip.size = _rect.size
	for c in [_base, _herd, _stat, _dyn]:
		c.position = Vector2.ZERO
		c.size = _rect.size
	_veil_mat.set_shader_parameter("px", size)
	_veil_mat.set_shader_parameter("ui", _ui)
	_base_mat.set_shader_parameter("rect_px", _rect.size)
	_base_mat.set_shader_parameter("ui", _ui)
	_base_mat.set_shader_parameter("heights", Terrain.texture)
	_base_mat.set_shader_parameter("relief", _relief.get(_bake_key, _bake_vp.get_texture() if _bake_vp != null else null))
	_herd_mat.set_shader_parameter("centre", _rect.size * 0.5)
	_herd_mat.set_shader_parameter("cell", RadarPlot.CELL)
	_herd_mat.set_shader_parameter("dot_px", 1.8 * _ui)
	_herd_mat.set_shader_parameter("mass_col", Color(0.95, 0.14, 0.1, 1.0))
	_herd_mat.set_shader_parameter("mass_a", 0.8)
	_herd_mat.set_shader_parameter("dot_col", Color(1.0, 0.3, 0.22))


## DYN_HZ: the view follows you, the ground's and the herd's shaders follow the view, the vectors redraw.
func _tick() -> void:
	if hud.size != _laid:
		_layout()
	var p := hud.p
	_m_px = _span / _rect.size.y
	var me := Vector2(p.pos.x, p.pos.z)
	var half := _rect.size * 0.5 * _m_px
	_view = me
	for a in 2:
		var lim := Terrain.HALF - half[a]
		_view[a] = clampf(me[a], -lim, lim) if lim > 0.0 else 0.0  # (the zone fills the map; all of it when it fits)
	_base_mat.set_shader_parameter("view_c", _view)
	_base_mat.set_shader_parameter("m_px", _m_px)
	var gm := _grid_m()
	_base_mat.set_shader_parameter("grid_m", gm)
	_base_mat.set_shader_parameter("contour_m", 20.0 if _m_px < 12.0 else (50.0 if _m_px < 30.0 else 100.0))
	_herd_mat.set_shader_parameter("me", _view)
	_herd_mat.set_shader_parameter("linear_px", 1.0 / _m_px)
	_dyn.queue_redraw()
	var slid := (_stat_view - _view) / _m_px
	var fp := _plan_on()
	var pk := [fp.changes, fp.next_i()] if fp != null else []
	if absf(_m_px - _stat_mpx) > _stat_mpx * 0.002 or slid.length() > _rect.size.y * 0.3 or pk != _plan_key:
		_plan_key = pk
		_stat.queue_redraw()
	else:
		_stat.position = slid
	var ck := [roundi(_m_px * 100.0), hud.objective, hud.objective_note, hud.objective_title, str(hud.op_board), hud.op_objs_sig, hud.laser_text, roundi(hud.lasers.margin) if hud.lasers != null else 0, int(_mission_t()), _relief.has(_bake_key)]
	if ck != _chrome_key:
		_chrome_key = ck
		_chrome.queue_redraw()


static func _km(m: float) -> String:
	return str(roundi(m / 1000.0)) if is_equal_approx(fmod(absf(m), 1000.0), 0.0) else "%.1f" % (m / 1000.0)


func _grid_m() -> float:
	return 500.0 if _m_px < 6.0 else (1000.0 if _m_px < 16.0 else (2000.0 if _m_px < 32.0 else 5000.0))


## World x, z -> the map's pixels (in _clip).
func _px(w: Vector2) -> Vector2:
	return _rect.size * 0.5 + (w - _view) / _m_px


func _px3(w: Vector3) -> Vector2:
	return _rect.size * 0.5 + (Vector2(w.x, w.z) - _view) / _m_px


# --- the herd ---------------------------------------------------------------------------------

func _draw_herd() -> void:
	if _blob == null:
		_blob = Hud._make_blob_tex()
		_blob.width = 64
		_blob.height = 64
	_herd.draw_multimesh(hud.radar.mm_mass, _blob)
	_herd.draw_multimesh(hud.radar.mm_dots, null)


# --- the vector layer (DYN_HZ) ------------------------------------------------------------------

func _draw_dyn_timed() -> void:
	var t0 := Time.get_ticks_usec()
	_draw_dyn()
	var us := Time.get_ticks_usec() - t0
	_t_draws += 1
	_t_us += us
	if _prof:
		_p_us += us
		_p_max = maxi(_p_max, us)
		_p_n += 1
		if _p_n >= 30:
			LogBatch.out("PROF tacmap dyn %.3fms  max %.3fms  chrome %.3fms  (%.0f m a px x10, herds %d)" % [_p_us / 1000.0 / _p_n, _p_max / 1000.0, _p_chrome / 1000.0, _m_px * 10.0, Game.swarm.blobs.size() if Game.swarm != null else 0])
			_p_us = 0
			_p_max = 0
			_p_n = 0


func _draw_dyn() -> void:
	var ci := _dyn
	var f := _font
	var u := _ui
	# The grid's km along the top and left edges.
	var gm := _grid_m()
	var lg := gm * (2.0 if _rect.size.x * _m_px / gm > 14.0 else 1.0)  # (a label every other line when they crowd)
	gm = lg
	var x0 := ceilf((_view.x - _rect.size.x * 0.5 * _m_px) / gm) * gm
	while _px(Vector2(x0, 0)).x < _rect.size.x:
		ci.draw_string(f, Vector2(_px(Vector2(x0, 0)).x + 3 * u, 12 * u), Lang.t(_km(x0)), HORIZONTAL_ALIGNMENT_LEFT, -1, int(10 * u), CYAN_DIM)
		x0 += gm
	var z0 := ceilf((_view.y - _rect.size.y * 0.5 * _m_px) / gm) * gm
	while _px(Vector2(0, z0)).y < _rect.size.y:
		ci.draw_string(f, Vector2(4 * u, _px(Vector2(0, z0)).y - 3 * u), Lang.t(_km(-z0)), HORIZONTAL_ALIGNMENT_LEFT, -1, int(10 * u), CYAN_DIM)
		z0 += gm
	# The laser ceiling's no-fly cells (while its sheet shows): solid where it's under your top now.
	var ch: CeilingHolo = hud.ceil_holo
	if ch != null and ch.alpha > 0.01:
		_ceiling(ci, ch)
	# The mission's lines and marks.
	for rl in hud.radar_lines:
		var pts: PackedVector2Array = rl["pts"]
		var col: Color = rl.get("col", RED)
		var line := PackedVector2Array()
		for w in pts:
			line.append(_px(w))
		ci.draw_polyline(line, col, maxf(float(rl.get("w", 2.0)), 2.0) * u)
		if bool(rl.get("arrow", false)) and line.size() >= 2:
			_arrowhead(ci, line[line.size() - 1], (line[line.size() - 1] - line[line.size() - 2]).normalized(), col, 7.0 * u)
	var lm_prev := Vector2.INF
	for mk in hud.line_marks:
		var lq := _px3(mk["pos"])
		if String(mk.get("col", "red")) == "cyan":
			# A friendly place (REFUGEE EXTRACTION: the quay, the square, the lot, the exit, the ships): a cyan ring, named.
			# The ships' names only zoomed in (_m_px: metres a pixel), where they don't sit on top of each other.
			var small := not bool(mk.get("mini", true))
			if bool(mk.get("dot", true)):
				ci.draw_arc(lq, (4.0 if small else 6.0) * u, 0, TAU, 16, CYAN, (1.4 if small else 2.0) * u)
			if not small or _m_px < 6.0 or not bool(mk.get("dot", true)):
				ci.draw_string(f, lq + Vector2(9 * u, 4 * u), Lang.t(String(mk.get("label", ""))), HORIZONTAL_ALIGNMENT_LEFT, -1, int((10 if small else 11) * u), CYAN)
			continue
		if String(mk.get("col", "red")) == "red":
			ci.draw_line(lq - Vector2(6, 6) * u, lq + Vector2(6, 6) * u, RED, 2.0 * u)
			ci.draw_line(lq - Vector2(6, -6) * u, lq + Vector2(6, -6) * u, RED, 2.0 * u)
		else:
			ci.draw_line(lq - Vector2(10, 0) * u, lq + Vector2(10, 0) * u, AMBER, 3.0 * u)
		var lab := String(mk.get("label", ""))
		if lab != "":
			ci.draw_string(f, lq + Vector2(10 * u, -6 * u), Lang.t(lab), HORIZONTAL_ALIGNMENT_LEFT, -1, int(11 * u), RED if String(mk.get("col", "red")) == "red" else AMBER)
		if bool(mk.get("solo", false)):
			continue  # (a mark of its own: SEARCH AND DESTROY's groups and targets, never joined up)
		if lm_prev != Vector2.INF:
			ci.draw_dashed_line(lm_prev, lq, Color(RED, 0.7), 1.5 * u, 6.0 * u)
		lm_prev = lq
	_plan(ci, u)
	for mk in (hud.radar_marks + hud.supply_marks):
		var q := _px3(mk["pos"])
		_crate(ci, q, u)
		ci.draw_string(f, q + Vector2(8 * u, 4 * u), Lang.t(String(mk.get("label", "AMMO"))), HORIZONTAL_ALIGNMENT_LEFT, -1, int(11 * u), Hud.SUPPLY_GREEN)
	for mk in hud.post_marks:
		# (named under it: a crate's name goes beside it, the waypoint's over it, and those often stand at a post)
		var q := _px3(mk["pos"])
		ci.draw_rect(Rect2(q - Vector2(7, 7) * u, Vector2(14, 14) * u), Color(0.02, 0.08, 0.12, 0.85))
		Hud.PostSym.unit(ci, mk, q, u * 0.875)
		ci.draw_string(f, q + Vector2(-60 * u, 18 * u), Lang.t(String(mk["label"])), HORIZONTAL_ALIGNMENT_CENTER, 120 * u, int(11 * u), CYAN)
	# The waypoint (and its ring: "near" a boundary, "spot" a place to stop).
	var wq := _px3(hud.waypoint)
	if hud.marker_kind == "near" and hud.marker_r > 0.0:
		ci.draw_arc(wq, hud.marker_r / _m_px, 0, TAU, 40, Color(AMBER, 0.7), 1.5 * u)
	var d := 6.0 * u
	ci.draw_colored_polygon(PackedVector2Array([wq + Vector2(0, -d), wq + Vector2(d, 0), wq + Vector2(0, d), wq + Vector2(-d, 0)]), Color(AMBER, 0.35))
	ci.draw_polyline(PackedVector2Array([wq + Vector2(0, -d), wq + Vector2(d, 0), wq + Vector2(0, d), wq + Vector2(-d, 0), wq + Vector2(0, -d)]), AMBER, 1.5 * u)
	ci.draw_string(f, wq + Vector2(d + 4 * u, -d), Lang.t(hud.marker_label if hud.marker_label != "" else "WP"), HORIZONTAL_ALIGNMENT_LEFT, -1, int(12 * u), AMBER)
	for o in hud.op_marks:
		if o["wp"]:
			continue
		var oq := _px3(o["at"])
		if float(o["r"]) > 0.0:
			ci.draw_arc(oq, float(o["r"]) / _m_px, 0, TAU, 40, Color(HudObjectives.col(o), 0.6), 1.2 * u)
		HudObjectives.diamond(ci, f, oq, 9.0 * u, o)
	_herds(ci, u)
	# Confirmed Laser-class groups (as the radar: none while the story keeps them secret).
	var ln: LaserNet = hud.lasers
	if ln != null and not hud.lasers_unknown:
		for si in ln.sites.size():
			if not ln.site_shown(si):  # (reveal on fire: only once it has fired)
				continue
			var q := _px3(ln.sites[si])
			var tri := PackedVector2Array([q + Vector2(0, -8) * u, q + Vector2(7, 6) * u, q + Vector2(-7, 6) * u])
			ci.draw_colored_polygon(tri, RED)
			tri.append(tri[0])
			ci.draw_polyline(tri, AMBER, 1.5 * u)
	_wing(ci, u)


## The zone's places and the front line: they only move with the view, so drawn once for a view
## and slid along with it (this layer's position) as you fly; again when the scale changes or it has
## slid a good way.
func _draw_stat() -> void:
	_stat_view = _view
	_stat_mpx = _m_px
	_stat.position = Vector2.ZERO
	var ci := _stat
	var f := _font
	var u := _ui
	var lim := Rect2(Vector2.ZERO, _rect.size).grow(_rect.size.y * 0.4)
	# The zone's places.
	for pl in _places:
		var q := _px(pl[0])
		if not lim.has_point(q):
			continue
		match String(pl[2]):
			"town":
				var r := maxf(float(pl[3]) / _m_px, 3.0 * u)
				ci.draw_arc(q, r, 0, TAU, 24, Color(PALE, 0.55), 1.2 * u)
				ci.draw_string(f, q + Vector2(r + 3 * u, 4 * u), Lang.t(String(pl[1])), HORIZONTAL_ALIGNMENT_LEFT, -1, int(12 * u), Color(PALE, 0.85))
			"base":
				var s := 7.0 * u
				ci.draw_rect(Rect2(q - Vector2(s, s), Vector2(s, s) * 2.0), Color(CYAN, 0.25))
				ci.draw_rect(Rect2(q - Vector2(s, s), Vector2(s, s) * 2.0), CYAN, false, 1.5 * u)
				ci.draw_line(q + Vector2(0, -s), q + Vector2(0, s), CYAN, 2.0 * u)
				ci.draw_string(f, q + Vector2(s + 4 * u, 4 * u), Lang.t("BASE  " + String(pl[1])), HORIZONTAL_ALIGNMENT_LEFT, -1, int(12 * u), CYAN)
			"supply":
				_crate(ci, q, u)
				ci.draw_string(f, q + Vector2(8 * u, 4 * u), Lang.t(String(pl[1])), HORIZONTAL_ALIGNMENT_LEFT, -1, int(11 * u), Hud.SUPPLY_GREEN)
	_plan_stat(ci, u)
	# The front lines: our trench lines, their teeth toward the enemy.
	for fl: Dictionary in _fronts:
		var fpts: PackedVector2Array = fl["pts"]
		var fdir: Vector2 = fl["dir"]
		var fcol: Color = fl["col"]
		var line := PackedVector2Array()
		for w in fpts:
			line.append(_px(w))
		ci.draw_polyline(line, Color(fcol, 0.85), 2.5 * u)
		var step := maxf(260.0, 14.0 * u * _m_px)
		for i in fpts.size() - 1:
			var a := fpts[i]
			var b := fpts[i + 1]
			var n := maxi(int(a.distance_to(b) / step), 1)
			for k in n:
				var w := a.lerp(b, (k + 0.5) / n)
				ci.draw_line(_px(w), _px(w) + fdir * 6.0 * u, Color(fcol, 0.85), 1.5 * u)
		var mid := line[line.size() / 2]
		ci.draw_string(f, mid - fdir * 16.0 * u + Vector2(-30 * u, 4 * u), Lang.t(String(fl["label"])), HORIZONTAL_ALIGNMENT_LEFT, -1, int(12 * u), fcol)


## The herds: the mass is the shader's (_herd); here each herd's outline, its way and its speed, and
## the Destroyer-class charging (a line ahead of each, 3 s of its run).
func _herds(ci: Control, u: float) -> void:
	var sw = Game.swarm
	if sw == null:
		return
	var rp: RadarPlot = hud.radar
	var blobs: Array = sw.blobs
	var have := rp.blob_ext.size() == blobs.size() and rp.blob_live.size() == blobs.size()
	for bi in blobs.size():
		var b: Dictionary = blobs[bi]
		if b.get("asleep", false) or b.get("hidden", false):
			continue  # (not on anyone's sensors until it wakes; "hidden": a SEARCH AND DESTROY group nobody has found yet)
		var bp: Vector3 = b["pos"]
		var r: Rect2
		if have:
			if rp.blob_live[bi] <= 0:
				continue
			r = rp.blob_ext[bi]
		else:
			r = Rect2(bp.x - float(b.get("rx", 300.0)), bp.z - float(b.get("rz", 300.0)), float(b.get("rx", 300.0)) * 2.0, float(b.get("rz", 300.0)) * 2.0)
		r = r.grow(RadarPlot.CELL * 0.3)
		var c := _px(r.get_center())
		var ext := r.size * 0.5 / _m_px * 1.1
		if ext.x < 2.0 * u and ext.y < 2.0 * u:
			continue
		var oval := PackedVector2Array()
		for k in 29:
			var a := TAU * k / 28.0
			oval.append(c + Vector2(cos(a) * ext.x, sin(a) * ext.y))
		ci.draw_polyline(oval, Color(RED, 0.75), 1.3 * u)
		var v: Vector3 = b.get("vel", Vector3.ZERO)
		var sp := Vector2(v.x, v.z).length()
		if sp > 1.0:
			var dv := Vector2(v.x, v.z) / sp
			var from := c + dv * (absf(dv.x) * ext.x + absf(dv.y) * ext.y)
			var to := from + dv * maxf(sp * 60.0 / _m_px, 18.0 * u)  # (a minute's march)
			ci.draw_line(from, to, RED, 2.0 * u)
			_arrowhead(ci, to, dv, RED, 7.0 * u)
			ci.draw_string(_font, to + Vector2(6 * u, 4 * u), Lang.t("%d km/h" % roundi(sp * 3.6)), HORIZONTAL_ALIGNMENT_LEFT, -1, int(10 * u), Color(RED, 0.9))
	# Destroyer-class charging (the plot's list, at its rebuild).
	var chg := rp.charges
	for i in rp.charge_n:
		var o := i * 4
		var fd := Vector2(-sin(chg[o + 2]), -cos(chg[o + 2]))
		var q := _px(Vector2(chg[o], chg[o + 1]))
		var to := q + fd * maxf(chg[o + 3] * 3.0 / _m_px, 10.0 * u)
		ci.draw_dashed_line(q, to, Color(1.0, 0.45, 0.2, 0.9), 1.5 * u, 4.0 * u)
		_arrowhead(ci, to, fd, Color(1.0, 0.45, 0.2, 0.9), 4.5 * u)


## You and the wing: arrowheads on their heading in the radar's colours, callsign, AI / HUMAN and how
## they are; you bigger, with your velocity vector (ticks at 10 s, 20 s, 30 s).
func _wing(ci: Control, u: float) -> void:
	var f := _font
	_used.clear()
	_used.append(Rect2(_px3(hud.p.pos) + Vector2(14, 6) * u, Vector2(40, 14) * u))  # (YOU's label)
	for wm in Game.wing:
		var q := _px3(wm.pos)
		var lab := "%s %s" % [hud._pilot_label(wm.slot), hud._pilot_name(wm.slot)]
		var human: bool = wm is RemotePilot and Net.is_human(int(wm.slot))  # (a guest's AI wingmen are RemotePilots too, the host's puppets: a player 2026-12-14, "all TSF's (even AI) show up as HUMAN")
		if not wm.alive:
			var g := Hud.DEAD_GREY
			ci.draw_line(q - Vector2(4, 4) * u, q + Vector2(4, 4) * u, g, 1.6 * u)
			ci.draw_line(q - Vector2(4, -4) * u, q + Vector2(4, -4) * u, g, 1.6 * u)
			var kq := _label_at(ci, q, Vector2(7 * u, 4 * u), g, u)
			ci.draw_string(f, kq, Lang.t(lab + "  KIA"), HORIZONTAL_ALIGNMENT_LEFT, -1, int(11 * u), g)
			continue
		var foe := TsfFight.is_hostile(wm)  # (they were drawn as another of ours, INTERCEPT's too)
		var col: Color = Hud.HOSTILE_RED if foe else (Hud.FRIEND_HUMAN if human else hud._wing_col(wm.slot))
		var st := ""
		if wm.phase == "pod":
			st = "  EJECTED"
		elif wm.phase == "foot":
			st = "  ON FOOT"
		elif wm.downed:
			st = "  DOWN"
		if st != "" and not foe:
			col = AMBER
		var v: Vector3 = wm.vel
		var hd: float = atan2(-v.x, -v.z) if Vector2(v.x, v.z).length() > 4.0 else float(wm.yaw)
		var fd := Vector2(-sin(hd), -cos(hd))
		var s := 7.0 * u
		ci.draw_colored_polygon(PackedVector2Array([q + fd * s, q + fd.orthogonal() * s * 0.55 - fd * s * 0.55, q - fd.orthogonal() * s * 0.55 - fd * s * 0.55]), col)
		var lq := _label_at(ci, q, Vector2(8 * u, -3 * u), col, u)
		ci.draw_string(f, lq, Lang.t(lab), HORIZONTAL_ALIGNMENT_LEFT, -1, int(11 * u), col)
		if not foe:
			ci.draw_string(f, lq + Vector2(0, 12 * u), Lang.t(("HUMAN" if human else "AI") + st), HORIZONTAL_ALIGNMENT_LEFT, -1, int(9 * u), Color(col, 0.75))
	var p := hud.p
	var q := _px3(p.pos)
	var vv := Vector2(p.vel.x, p.vel.z)
	if vv.length() > 2.0:
		var end := q + vv * 30.0 / _m_px
		ci.draw_line(q, end, Color(CYAN, 0.8), 1.5 * u)
		for k in [10.0, 20.0]:
			var tq: Vector2 = q + vv * k / _m_px
			ci.draw_line(tq - vv.normalized().orthogonal() * 3.0 * u, tq + vv.normalized().orthogonal() * 3.0 * u, CYAN, 1.5 * u)
		ci.draw_circle(end, 2.5 * u, CYAN)
	var fd := Vector2(-sin(p.yaw), -cos(p.yaw))
	var s := 11.0 * u
	var tri := PackedVector2Array([q + fd * s, q + fd.orthogonal() * s * 0.55 - fd * s * 0.5, q - fd.orthogonal() * s * 0.55 - fd * s * 0.5])
	ci.draw_colored_polygon(tri, Color.WHITE)  # (as on the radar: Hud._radar)
	tri.append(tri[0])
	ci.draw_polyline(tri, CYAN, 1.2 * u)
	ci.draw_arc(q, 15.0 * u, 0, TAU, 24, Color(CYAN, 0.6), 1.2 * u)
	ci.draw_string(f, q + Vector2(14 * u, 18 * u), Lang.t("YOU"), HORIZONTAL_ALIGNMENT_LEFT, -1, int(11 * u), Color.WHITE)


## A free place for a pilot's label near its icon at `q` (+ `off`): stacked down out of the way of
## the ones already placed (a tight formation), with a hairline back to the icon when moved.
var _used: Array[Rect2] = []


func _label_at(ci: Control, q: Vector2, off: Vector2, col: Color, u: float) -> Vector2:
	var r := Rect2(q + off - Vector2(0, 10 * u), Vector2(130, 25) * u)
	var moved := false
	for n in 8:
		var hit := false
		for o in _used:
			if o.intersects(r):
				hit = true
				break
		if not hit:
			break
		r.position.y += 25.0 * u
		moved = true
	_used.append(r)
	if moved:
		ci.draw_line(q, r.position + Vector2(-2 * u, 12 * u), Color(col, 0.45), 1.0)
	return r.position + Vector2(0, 10 * u)


## The flight plan (scripts/flight_plan.gd; the FLIGHT PLAN setting not OFF): the whole route dim and
## its turn points named (the slid layer: redrawn when the next turn point changes), then here
## (per redraw) the stretch from where you are to the next turn point bright, that point ringed.
func _plan_on() -> FlightPlan:
	var fp: FlightPlan = hud.flight_plan
	if fp == null or not fp.active or Game.flight_plan == "off" or fp.pts.size() < 2:
		return null
	return fp


func _plan_stat(ci: Control, u: float) -> void:
	var fp := _plan_on()
	if fp == null:
		return
	var ni := fp.next_i()
	var line := PackedVector2Array()
	for i in fp.pts.size():
		line.append(_px3(fp.pts[i]))
	ci.draw_polyline(line, Hud.PLAN_DIM, 1.8 * u)
	for i in fp.pts.size():
		if fp.wp[i] != 1 or i <= ni:
			continue
		ci.draw_circle(line[i], 2.8 * u, Hud.PLAN_DIM)
		if fp.labels[i] != "":
			ci.draw_string(_font, line[i] + Vector2(8 * u, -6 * u), Lang.t(fp.labels[i]), HORIZONTAL_ALIGNMENT_LEFT, -1, int(11 * u), Hud.PLAN_DIM)


func _plan(ci: Control, u: float) -> void:
	var fp := _plan_on()
	if fp == null:
		return
	var ni := fp.next_i()
	if ni < 0:
		return
	var next := PackedVector2Array([_px3(fp.point_at(fp.progress))])
	for i in range(fp.seg + 1, ni + 1):
		next.append(_px3(fp.pts[i]))
	if next.size() >= 2:
		ci.draw_polyline(next, Hud.PLAN_GREEN, 2.5 * u)
	var q := next[next.size() - 1]
	ci.draw_arc(q, 6.0 * u, 0, TAU, 16, Hud.PLAN_GREEN, 2.0 * u)
	ci.draw_string(_font, q + Vector2(8 * u, -6 * u), Lang.t(fp.labels[ni] if fp.labels[ni] != "" else "NEXT"), HORIZONTAL_ALIGNMENT_LEFT, -1, int(11 * u), Hud.PLAN_GREEN)


## The laser ceiling sheet's cells (as the minimap: from its own samples), red where the ceiling is
## under your top now, faint where it's within the exposure margin.
func _ceiling(ci: Control, ch: CeilingHolo) -> void:
	var hs := ch.heights
	var n := CeilingHolo.G
	var sp := CeilingHolo.SPACING
	var quad := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
	for j in n - 1:
		for i in n - 1:
			var k := j * n + i
			var h := minf(minf(hs[k], hs[k + 1]), minf(hs[k + n], hs[k + n + 1]))
			if is_inf(h):
				continue
			var x0 := (ch.gx0 + i) * sp
			var z0 := (ch.gz0 + j) * sp
			var dc := Vector2(x0 + sp * 0.5 - hud.p.pos.x, z0 + sp * 0.5 - hud.p.pos.z).length()
			if dc > (n - 1) * sp * 0.5:
				continue
			h += ch.anchor * exp(-dc / CeilingHolo.ANCHOR_R)
			var gap := h - ch.head_y
			if gap > LaserNet.MARGIN_EXPOSURE:
				continue
			quad[0] = _px(Vector2(x0, z0))
			quad[1] = _px(Vector2(x0 + sp, z0))
			quad[2] = _px(Vector2(x0 + sp, z0 + sp))
			quad[3] = _px(Vector2(x0, z0 + sp))
			ci.draw_colored_polygon(quad, Color(1.0, 0.12, 0.08, (0.45 if gap < 0.0 else 0.16) * ch.alpha))


func _crate(ci: Control, q: Vector2, u: float) -> void:
	var r := Rect2(q - Vector2(5, 4) * u, Vector2(10, 8) * u)
	ci.draw_rect(r, Color(0.02, 0.1, 0.04, 0.85))
	ci.draw_rect(r, Hud.SUPPLY_GREEN, false, 1.5 * u)
	ci.draw_line(q - Vector2(5, 0) * u, q + Vector2(5, 0) * u, Hud.SUPPLY_GREEN, 1.0 * u)


func _arrowhead(ci: Control, tip: Vector2, dv: Vector2, col: Color, s: float) -> void:
	ci.draw_colored_polygon(PackedVector2Array([tip + dv * s * 0.7, tip - dv * s * 0.6 + dv.orthogonal() * s * 0.6, tip - dv * s * 0.6 - dv.orthogonal() * s * 0.6]), col)


# --- the frame, legend and text (only when the scale or the text changes) ---------------------

func _draw_chrome() -> void:
	var t0 := Time.get_ticks_usec()
	var ci := _chrome
	var f := _font
	var u := _ui
	var r := _rect
	# corner brackets and a hairline round the map
	ci.draw_rect(r, Color(CYAN, 0.35), false, 1.0)
	var bl := 26.0 * u
	for c in [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]:
		var sx := 1.0 if c.x < r.get_center().x else -1.0
		var sy := 1.0 if c.y < r.get_center().y else -1.0
		ci.draw_line(c, c + Vector2(bl * sx, 0), CYAN, 2.5 * u)
		ci.draw_line(c, c + Vector2(0, bl * sy), CYAN, 2.5 * u)
	# title
	var title := "TACTICAL MAP  戦術図  -  %s" % _zone_name
	ci.draw_string(f, Vector2(r.position.x, r.position.y - 8 * u), Lang.t(title), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, int(15 * u), CYAN)
	# north arrow (top right, left of the legend)
	var na := Vector2(r.end.x - 250 * u, r.position.y + 34 * u)
	ci.draw_colored_polygon(PackedVector2Array([na + Vector2(0, -16) * u, na + Vector2(7, 8) * u, na + Vector2(0, 3) * u, na + Vector2(-7, 8) * u]), CYAN)
	ci.draw_string(f, na + Vector2(-5 * u, -20 * u), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, int(14 * u), CYAN)
	# scale bar (bottom left): a round length near 140 px
	var want := 140.0 * u * _m_px
	var nice := 100.0
	for s in [100.0, 200.0, 500.0, 1000.0, 2000.0, 5000.0, 10000.0]:
		if s <= want:
			nice = s
	var sl := nice / _m_px
	var sb := Vector2(r.position.x + 16 * u, r.end.y - 18 * u)
	ci.draw_rect(Rect2(sb - Vector2(6, 22) * u, Vector2(sl + 70 * u, 30 * u)), PANEL)
	ci.draw_line(sb, sb + Vector2(sl, 0), CYAN, 2.0 * u)
	for k in 3:
		var x := sl * k / 2.0
		ci.draw_line(sb + Vector2(x, 0), sb + Vector2(x, -6 * u if k != 1 else -4 * u), CYAN, 1.5 * u)
	ci.draw_string(f, sb + Vector2(sl + 6 * u, 4 * u), Lang.t(("%d km" % roundi(nice / 1000.0)) if nice >= 1000.0 else "%d m" % roundi(nice)), HORIZONTAL_ALIGNMENT_LEFT, -1, int(12 * u), CYAN)
	ci.draw_string(f, sb + Vector2(0, -9 * u), Lang.t("GRID %s" % (("%d km" % roundi(_grid_m() / 1000.0)) if _grid_m() >= 1000.0 else "%d m" % roundi(_grid_m()))), HORIZONTAL_ALIGNMENT_LEFT, -1, int(10 * u), CYAN_DIM)
	# hint (bottom right)
	ci.draw_string(f, Vector2(r.position.x, r.end.y - 8 * u), Lang.t("WHEEL  ZOOM %d / %d     RELEASE TAB  CLOSE" % [ZOOMS.size() - _zoom_i, ZOOMS.size()]), HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 12 * u, int(11 * u), CYAN_DIM)
	_mission_panel(ci, f, u, r)
	_legend(ci, f, u, r)
	_p_chrome = Time.get_ticks_usec() - t0


## The objective as the HUD has it, the Laser-class count, the ceiling, the clock.
func _mission_panel(ci: Control, f: Font, u: float, r: Rect2) -> void:
	var lines := []
	if not hud.op_objs.is_empty():  # (a custom mission's several: every one so far, HudObjectives)
		lines.append(["OBJECTIVES", AMBER, 11])
		for o in hud.op_all:
			lines.append(["%d. %s%s" % [o["n"], HudObjectives.words(o), {1: "  DONE", -1: "  FAILED", 0: ""}[int(o["state"])]], HudObjectives.col(o), 12])
		if hud.objective_note != "":
			lines.append([hud.objective_note, CYAN_DIM, 11])
	elif hud.objective != "":
		lines.append([hud.objective_title, AMBER, 11])
		lines.append([hud.objective, CYAN, 14])
		if hud.objective_note != "":
			lines.append([hud.objective_note, CYAN_DIM, 11])
	for row in hud.op_board:  # (a custom mission's clock and counters)
		lines.append(["%s   %s" % [Lang.t(String(row[0])), row[1]], AMBER if bool(row[2]) else CYAN, 12])
	if hud.laser_text != "":
		lines.append([hud.laser_text, AMBER, 11])
	if hud.lasers != null and hud.lasers.margin < 900.0:
		lines.append(["LASER CEILING  %+d m" % roundi(hud.lasers.margin), RED if hud.lasers.margin < 0.0 else CYAN_DIM, 11])
	var mt := int(_mission_t())
	lines.append(["MISSION TIME  %d:%02d" % [mt / 60, mt % 60], CYAN_DIM, 11])
	var w := 330.0 * u
	if not hud.op_objs.is_empty():  # (the longest objective's, whole)
		for l in lines:
			w = clampf(f.get_string_size(Lang.t(String(l[0])), HORIZONTAL_ALIGNMENT_LEFT, -1, int(float(l[2]) * u)).x + 22.0 * u, w, 480.0 * u)
	var h := 12.0 * u
	for l in lines:
		h += (float(l[2]) + 6.0) * u
	var box := Rect2(r.position + Vector2(12, 12) * u, Vector2(w, h))
	ci.draw_rect(box, PANEL)
	ci.draw_rect(box, Color(CYAN, 0.4), false, 1.0)
	var y := box.position.y + 6 * u
	for l in lines:
		y += float(l[2]) * u
		ci.draw_string(f, Vector2(box.position.x + 10 * u, y), Lang.t(String(l[0])), HORIZONTAL_ALIGNMENT_LEFT, w - 20 * u, int(float(l[2]) * u), l[1])
		y += 6.0 * u


func _legend(ci: Control, f: Font, u: float, r: Rect2) -> void:
	var items := [
		["you", "YOU  (velocity: 10 / 20 / 30 s)", Color.WHITE], ["wing", "WING  (callsign, AI / HUMAN)", Hud.SQUAD_GREEN if Game.squad_bold else CYAN],
		["human", "HUMAN PILOT", Hud.FRIEND_HUMAN], ["down", "DOWN / EJECTED / ON FOOT", AMBER], ["kia", "KIA", Hud.DEAD_GREY],
		["mass", "BETA HERD  (way, speed)", RED], ["dot", "BETA BROKEN OFF", RED], ["laser", "LASER-CLASS (confirmed)", RED],
		["charge", "DESTROYER-CLASS CHARGE", Color(1.0, 0.45, 0.2)], ["front", "FRONT LINE", AMBER], ["wp", "WAYPOINT", AMBER],
		["plan", "FLIGHT PLAN", Hud.PLAN_GREEN], ["supply", "RESUPPLY", Hud.SUPPLY_GREEN], ["base", "BASE", CYAN], ["town", "TOWN", PALE],
		["road", "ROAD / RIVER", Color(0.85, 0.7, 0.45)],
	]
	if hud.line_marks.any(func(k): return String(k.get("col", "")) == "cyan"):
		items.insert(11, ["evac", "EVACUATION  (quay, ships, buses)", CYAN])  # (REFUGEE EXTRACTION's places: scripts/evac.gd)
	var lh := 17.0 * u
	var box := Rect2(Vector2(r.end.x - 228 * u, r.position.y + 12 * u), Vector2(216 * u, lh * items.size() + 30 * u))
	ci.draw_rect(box, PANEL)
	ci.draw_rect(box, Color(CYAN, 0.4), false, 1.0)
	ci.draw_string(f, box.position + Vector2(10, 16) * u, Lang.t("LEGEND  凡例"), HORIZONTAL_ALIGNMENT_LEFT, -1, int(11 * u), CYAN)
	var y := box.position.y + 30 * u
	for it in items:
		var q := Vector2(box.position.x + 18 * u, y + lh * 0.5)
		var col: Color = it[2]
		match String(it[0]):
			"you", "wing", "human", "down":
				var s := 6.0 * u
				ci.draw_colored_polygon(PackedVector2Array([q + Vector2(0, -s), q + Vector2(s * 0.6, s * 0.5), q + Vector2(-s * 0.6, s * 0.5)]), col)
			"kia":
				ci.draw_line(q - Vector2(4, 4) * u, q + Vector2(4, 4) * u, col, 1.6 * u)
				ci.draw_line(q - Vector2(4, -4) * u, q + Vector2(4, -4) * u, col, 1.6 * u)
			"mass":
				ci.draw_circle(q, 6.0 * u, Color(col, 0.6))
				ci.draw_arc(q, 7.5 * u, 0, TAU, 16, Color(col, 0.8), 1.2 * u)
			"dot":
				ci.draw_rect(Rect2(q - Vector2(2, 2) * u, Vector2(4, 4) * u), col)
			"laser":
				var tri := PackedVector2Array([q + Vector2(0, -6) * u, q + Vector2(5, 5) * u, q + Vector2(-5, 5) * u])
				ci.draw_colored_polygon(tri, col)
				tri.append(tri[0])
				ci.draw_polyline(tri, AMBER, 1.2 * u)
			"charge":
				ci.draw_dashed_line(q - Vector2(8, 0) * u, q + Vector2(6, 0) * u, col, 1.5 * u, 3.0 * u)
			"front":
				ci.draw_line(q - Vector2(9, 0) * u, q + Vector2(9, 0) * u, col, 2.5 * u)
				ci.draw_line(q, q + Vector2(0, -5) * u, col, 1.5 * u)
			"evac":
				ci.draw_arc(q, 5.0 * u, 0, TAU, 14, col, 1.6 * u)
			"wp":
				var d := 5.0 * u
				ci.draw_polyline(PackedVector2Array([q + Vector2(0, -d), q + Vector2(d, 0), q + Vector2(0, d), q + Vector2(-d, 0), q + Vector2(0, -d)]), col, 1.5 * u)
			"plan":
				ci.draw_line(q - Vector2(9, 0) * u, q + Vector2(9, 0) * u, col, 2.5 * u)
			"supply":
				_crate(ci, q, u)
			"base":
				ci.draw_rect(Rect2(q - Vector2(5, 5) * u, Vector2(10, 10) * u), col, false, 1.5 * u)
			"town":
				ci.draw_arc(q, 5.0 * u, 0, TAU, 16, col, 1.2 * u)
			"road":
				ci.draw_line(q - Vector2(9, 2) * u, q + Vector2(9, -2) * u, col, 2.0 * u)
		ci.draw_string(f, Vector2(box.position.x + 34 * u, y + lh * 0.5 + 4 * u), Lang.t(String(it[1])), HORIZONTAL_ALIGNMENT_LEFT, box.size.x - 40 * u, int(10 * u), col)
		y += lh


# --- the relief bake (once per zone) ------------------------------------------------------------

## Renders the zone's relief, roads, rivers and towns once into a texture (a SubViewport drawn once,
## read back, mipmapped off the main thread). Kept for the session per zone and terrain version.
func _bake() -> void:
	_bake_key = "%s:%d" % [Terrain.zone, Terrain.loaded_version]
	if _relief.has(_bake_key) or DisplayServer.get_name() == "headless":
		return
	_bake_vp = SubViewport.new()
	_bake_vp.size = Vector2i(BAKE_PX, BAKE_PX)
	_bake_vp.transparent_bg = false
	_bake_vp.disable_3d = true
	_bake_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_bake_vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR
	add_child(_bake_vp)
	var rect := ColorRect.new()
	rect.size = Vector2(BAKE_PX, BAKE_PX)
	var mat := ShaderMaterial.new()
	mat.shader = BAKE_SHADER
	mat.set_shader_parameter("heights", Terrain.texture)
	var has_map := not Terrain.zone_map.is_empty()
	mat.set_shader_parameter("has_zone", has_map)
	if has_map:
		mat.set_shader_parameter("zone_map", Terrain.map_texture)
	var lo := INF
	var hi := -INF
	var hs := Terrain.heights
	for k in range(0, hs.size(), 97):
		lo = minf(lo, hs[k])
		hi = maxf(hi, hs[k])
	mat.set_shader_parameter("h_range", Vector2(maxf(lo, Terrain.sea_level if Terrain.has_sea() else lo), hi))
	mat.set_shader_parameter("sea_level", Terrain.sea_level if Terrain.has_sea() else -1.0e6)
	rect.material = mat
	_bake_vp.add_child(rect)
	var vec := Control.new()
	vec.size = Vector2(BAKE_PX, BAKE_PX)
	vec.draw.connect(_bake_vectors.bind(vec))
	_bake_vp.add_child(vec)
	_bake_finish.call_deferred()


func _bake_finish() -> void:
	if not is_inside_tree():
		return  # (gone before its first frame: the MISSION BUILDER swaps maps with the mission)
	var tree := get_tree()
	await RenderThread.drawn(tree)  # (not frame_post_draw: with the separate render thread the next one can be a frame before the bake's, the target still undrawn, and that was kept for the session)
	if not is_inside_tree() or not is_instance_valid(_bake_vp):
		return
	var img := _bake_vp.get_texture().get_image()
	if img == null or img.is_empty():
		return
	var key := _bake_key
	var task := WorkerThreadPool.add_task(func() -> void: img.generate_mipmaps())
	while not WorkerThreadPool.is_task_completed(task):
		await tree.process_frame
	WorkerThreadPool.wait_for_task_completion(task)
	_relief[key] = ImageTexture.create_from_image(img)
	_base_mat.set_shader_parameter("relief", _relief[key])
	_bake_vp.queue_free()
	_bake_vp = null
	if _log:
		LogBatch.out("TACMAP relief baked: %s (%d px, mipmapped)" % [key, BAKE_PX])


## The bake's vectors (world -> bake px: 32 km over BAKE_PX): roads (the main road warm and wider),
## rivers and streams in blue by their width, towns as soft blocks.
func _bake_vectors(ci: Control) -> void:
	var k := BAKE_PX / Terrain.SIZE
	var to := func(w: Vector2) -> Vector2: return (w + Vector2(Terrain.HALF, Terrain.HALF)) * k
	var zd: Dictionary = Terrain.zone_data
	var water := Color(0.25, 0.6, 0.95, 0.9)
	var rivers: Array = []
	for f in zd.get("features", []):
		if f is Dictionary and String(f.get("type", "")) == "river" and f.get("pts") is Array:
			rivers.append([f["pts"], float(f.get("hw", 18.0))])
	for r in zd.get("rivers", []):
		if r is Dictionary and r.get("pts") is Array:
			rivers.append([r["pts"], float(r.get("hw", 15.0))])
	if zd.get("river") is Dictionary and not zd.has("rivers"):
		var rv: Dictionary = zd["river"]
		var pts := []
		var zz := -Terrain.HALF + 200.0
		while zz <= Terrain.HALF - 200.0:
			pts.append([Terrain.road_x(zz) + float(rv.get("offset", 0.0)) + float(rv.get("swing", 0.0)) * sin(zz / float(rv.get("period", 1500.0)) + 1.0), zz])
			zz += 80.0
		rivers.append([pts, float(rv.get("half_width", 20.0))])
	for rv in rivers:
		var line := PackedVector2Array()
		for q in rv[0]:
			line.append(to.call(Vector2(float(q[0]), float(q[1]))))
		if line.size() >= 2:
			ci.draw_polyline(line, water, maxf(float(rv[1]) * 2.0 * k, 1.4), true)
	# towns: soft pale blocks
	for pl in _places:
		if String(pl[2]) == "town":
			ci.draw_circle(to.call(pl[0]), float(pl[3]) * k, Color(0.75, 0.88, 0.95, 0.22))
	var b = zd.get("base")
	if b is Dictionary and b.get("runway") is Dictionary:
		var rw: Dictionary = b["runway"]
		var a: Vector2 = to.call(Vector2(float(rw["x"]), float(rw["z0"])))
		var c: Vector2 = to.call(Vector2(float(rw["x"]), float(rw["z1"])))
		ci.draw_line(a, c, Color(0.85, 0.9, 0.95, 0.85), maxf(float(rw.get("half_width", 25.0)) * 2.0 * k, 2.0))
	# roads: the zone's, then the main road over them
	var road := Color(0.85, 0.7, 0.45, 0.8)
	for f in zd.get("features", []):
		if f is Dictionary and String(f.get("type", "")) == "road" and f.get("pts") is Array:
			var line := PackedVector2Array()
			for q in f["pts"]:
				line.append(to.call(Vector2(float(q[0]), float(q[1]))))
			ci.draw_polyline(line, road, 1.4, true)
	for r in zd.get("roads", []):
		if r is Dictionary and r.get("pts") is Array:
			var line := PackedVector2Array()
			for q in r["pts"]:
				line.append(to.call(Vector2(float(q[0]), float(q[1]))))
			ci.draw_polyline(line, road, 1.4, true)
	var zr := Vector2(-Terrain.HALF + 300.0, Terrain.HALF - 300.0)
	if zd.get("road_z") is Array:
		zr = Vector2(float(zd["road_z"][0]), float(zd["road_z"][1]))
	var mp := PackedVector2Array()
	var z := zr.x
	while z <= zr.y + 0.1:
		mp.append(to.call(Vector2(Terrain.road_x(z), z)))
		z += 60.0
	if mp.size() >= 2:  # (a zone with no main road, road_z [0, 0]: the Hive)
		ci.draw_polyline(mp, Color(0.95, 0.78, 0.5, 0.9), 2.2, true)


## QA: a held window ended (--tacmap-hold): it came up and drew.
func _test_verdict() -> void:
	if _t_draws > 0:
		LogBatch.out("TACMAP PASS opened %d  redraws %d  avg %.3f ms" % [_t_opens, _t_draws, _t_us / 1000.0 / _t_draws])
	else:
		LogBatch.out("TACMAP FAIL opened %d but never drew" % _t_opens)
