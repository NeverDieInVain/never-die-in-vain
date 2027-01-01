class_name BriefingScreen
extends Node
## The briefing room's projector as a 1998 tactical plotter: the briefer talks the wing through
## the mission step by step and each step drives the wall screen (the zone's real terrain, the
## route drawing on, BETA formations advancing, Laser-class threat rings, objectives...). Opened
## by the lounge when the briefing starts (lounge.gd _begin_briefing) for a mission with a
## "briefing" array. The camera eases in on the briefing room so the screen fills the top of the
## view with the seated pilots along the bottom and the briefer behind the lectern; her portrait
## (mouth in time with the voice) and the subtitles sit in a small overlay. Each pilot watches it
## locally (the lounge already runs the briefing on every machine) and nothing here gates the
## launch: R (ready) and X (cancel) still go to the lounge; the end or a skip ends the briefing
## and the camera eases back out.
##
## Controls: SPACE / click / RIGHT = next step, LEFT / BACKSPACE = previous step, ESC = skip
## the whole briefing.
##
## AUTHORING (data/missions/<id>.json): "briefing": [step, ...]. A step:
##   "line": id in data/briefing_lines.json (voice: audio/briefing/<id>.wav), or "ja"/"en" text
##   "title": the step's caption on the map            "chip": index into the mission's "steps"
##   "cam": [point, span_m] | [x, z, span_m] | {"fit": [points...], "pad": m}   (eased to)
##   "params": ["PROPELLANT", ...] mission "params" rows to reveal / light (by key)
##   "slide": {...} a slide over the whole screen in place of the map (scripts/brief_slide.gd: Kurenai's simulator)
##   "secs": minimum seconds on screen (default: the voice's length, or a reading time)
##   "do": [element, ...] drawn from this step on (they animate in on their own step):
##     {"t": "route", "id", "pts": [points], "label", "col", "dashed", "flight": n (moving pips)}
##     {"t": "mark", "at", "kind": "cp|base|lz|rally|x", "label", "col"}
##     {"t": "beta", "nest": n | "formation": n | "at" + "rx"/"rz", "to": point (advances), "label"}
##     {"t": "advance", "from", "to", "col"}           arrows rolling from -> to
##     {"t": "laser", "nest"|"formation"|"at", "rings": [[metres, "note"], ...]}
##     {"t": "ally", "at", "label", "kind": "flight|armour"}
##     {"t": "objective", "at" | "nest" | "formation", "r", "label"}
##     {"t": "note", "at", "text", "dx", "dy", "col"}    {"t": "area", "at", "r", "label", "col"}
##     {"t": "bombers", "from", "to"}                  {"t": "clear", "ids": [...]}
##     {"t": "horde", "label", "to": point, "move": f}   the mission's whole awake wave (every formation not asleep) as
##                                                     one dispersed wall, advancing toward "to" (LASERJAGD: HORDE)
##     {"t": "est", "label"}                           the Laser-class as intelligence has them: a dashed band round
##                                                     the awake formations with Laser-class, loose, and "?" contacts
##                                                     near (never on) the clusters
##     {"t": "sat", "frames": n, "every": s, "to": point} a recon photo inset: grainy satellite passes of the awake wave,
##                                                     each a little further back along its march (toward "to")
##   Common: "id" (for clear), "delay" (s into the step), "secs" (animate-in time), "keep" (stays
##   bright on later steps), "lx"/"ly" (label nudge in px, marks and allies).
##   Points: [x, z] world metres; a zone place ("pad", "minamida", "alpha", "base"); "story:asahi"
##   (the mission's story points); "formation:3"; "nest:0"; "road:-5200" (the road at that z);
##   "start"; "op:rally"; "wing:KIJI" (an operation wing's target); "ally:<name>"; or
##   {"p": point, "dx": m, "dz": m}.
##
## TEST: --briefing-test=<mission>:<dir> (in the lounge: prime, sit, brief, a shot per step, back,
## skip) prints BRIEFING TEST <mission>: PASS.

signal finished(skipped: bool)

## The projector's picture, 1:1 with the screen at the briefing zoom (the wall screen is 566x212
## in the room art).
const BRIEFING_MIC := preload("res://scripts/briefing_mic.gd")  # the briefing room voice chain
const SCREEN := Vector2(690, 259)
const MAP := Rect2(4, 21, 440, 234)
const SIDE_X := 450.0
const HUD := Vector2(1280, 720)  # the overlay's design space (scaled to the window)
## The briefing room framed: the wall screen across the top, the briefer behind the lectern on
## the right, both rows of seats along the bottom (the subtitles go on the floor between).
static var CAM_AT: Vector2 = LobbyLayout.pt("briefing", "cam_at", Vector2(780, 405))
const CAM_ZOOM := 1.22
const ROOMS_ZOOM := 1.45  # (the 3D rooms: the briefing's close-up on the wall screen, times the room's framing)
const CYAN := Color(0.45, 0.85, 1.0)
const CYAN_DIM := Color(0.45, 0.85, 1.0, 0.45)
const AMBER := Color(1.0, 0.68, 0.2)
const RED := Color(1.0, 0.22, 0.17)
const LASER := Color(1.0, 0.35, 0.55)
const ALLY := Color(0.5, 0.75, 1.0)
const GREEN := Color(0.45, 1.0, 0.6)
const PANEL := Color(0.015, 0.045, 0.07)
const HUD_PANEL := Color(0.01, 0.03, 0.05, 0.86)
const COLS := {"amber": AMBER, "cyan": CYAN, "red": RED, "laser": LASER, "ally": ALLY, "green": GREEN, "white": Color(0.9, 0.95, 1.0)}
const CORRIDOR_START_Z := 13500.0  # main.gd START_Z: where a corridor sortie starts on the road
## Where each briefer's mouth is on their 256 px portrait: [x, y, width] (mission briefer "mouth" overrides).
## Only a fallback: a portrait with a mouth-open frame (assets/portraits/<id>_talk.png, made by
## tools/portraits/briefer_talk.py: Col. Kuze's "hq") swaps that in instead of a drawn mouth.
const MOUTHS := {"s1": [125.0, 130.0, 15.0], "kurenai": [109.0, 126.0, 16.0], "hq": [106.0, 133.0, 16.0]}
const BOOT_S := 1.1
## The lectern in the briefing room art: drawn again as a prop so whoever stands behind it is
## hidden from the waist down (podium_front).
const LECTERN := Rect2(1069, 274, 137, 192)  # (the podium in the room art, tools/lobby_art.py: its footprint 1069,314 137x152, standing 40 px up the wall)

static var _cache := {}  # zone id -> {heights, zone_map, h_range, road, data}

var mission: Dictionary
var pre: Array = []  # steps before the mission's own (open)
var steps: Array = []
var host: Node  # the lounge (null: no room, just the picture)
var _iso := false  # (the iso base, scripts/chibi_lobby.gd: the picture goes on its 3D wall screen, brief_wall; its own camera)
var step := -1
var t := 0.0
var dur := 1.0
var _boot := 0.0
var _clock := 0.0
var _flash := 0.0
var _lines := {}
var _line := {}
var _voice_len := 0.0
var _type_span := 0.6  # (s) the subtitle types out over this
var _elems: Array = []
var _cam_c := Vector2.ZERO
var _cam_span := 12000.0
var _cam_to_c := Vector2.ZERO
var _cam_to_span := 12000.0
var _chip := -1
var _params_shown := {}
var _params_lit := {}
var _mouth := 0.0
var _vu: Array = []
var _heard := 0.0  # the analyzer's loudest recent reading (0 with no audio device: the mouth flaps by script)
var _zone := {}
var _portrait: Texture2D
var _portrait_talk: Texture2D  # the mouth-open frame (null: the drawn mouth)
var _mouth_open := false  # the talk frame is up (with hysteresis, so it doesn't buzz on a level near the edge)
var _portrait_id := "kurenai"
var _mouth_at := [128.0, 130.0, 14.0]
var _briefer_name := "CAPT. KURENAI"
var _done := false

var _vp: SubViewport
var _ui: Control
var _marks: Control
var _map: ColorRect
var _crt: ColorRect
var _slide: Control  # scripts/brief_slide.gd (a step's "slide": null in a mission with none)
var _wall: Node2D  # the picture on the wall screen, in the room
var _hud_layer: CanvasLayer
var _hud: Control
var _hk := 1.0  # the overlay's design pixels to window pixels (_fit)
var _player: AudioStreamPlayer
var _bus := -1
var _buttons := {}  # name -> Rect2 (HUD design space)


static func has_briefing(m: Dictionary) -> bool:
	return m.get("briefing", []) is Array and not (m.get("briefing", []) as Array).is_empty()


## Open the briefing for a mission in the lounge (`lounge` may be null: just the picture).
## `pre`: steps run before the mission's own (the lounge's welcome for newcomers,
## PilotGen.welcome_steps).
static func open(parent: Node, m: Dictionary, lounge: Node = null, pre: Array = []) -> BriefingScreen:
	var s := BriefingScreen.new()
	s.mission = m
	s.pre = pre
	s.host = lounge
	parent.add_child(s)
	return s


## The lectern drawn again over the room art, y-sorted with the people (lounge.gd adds it to
## its world and shows it in the briefing room): the briefer stands behind it.
static func podium_front(world: Node2D) -> Sprite2D:
	var at := AtlasTexture.new()
	var lec := LECTERN
	var bd := LobbyLayout.data("briefing")
	if bd.has("lectern"):  # (the original hub's briefing room, the default lobby: its own art and lectern)
		lec = LobbyLayout.r(bd["lectern"])
		at.atlas = load(String(bd["tex"]))
		at.region = lec
	else:
		at.atlas = load("res://assets/lounge/h3c/briefing.png")  # (the lobby build's room art: its picture starts at its layout's "image" origin)
		at.region = Rect2(LECTERN.position - LobbyLayout.r(bd["image"]).position, LECTERN.size)
	var s := Sprite2D.new()
	s.texture = at
	s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	s.centered = false
	s.offset = Vector2(0, -lec.size.y)
	s.position = Vector2(lec.position.x, lec.end.y)  # sorts by its base
	world.add_child(s)
	return s


## Close without signalling (the sortie was cancelled, or the lounge ended the briefing).
func close() -> void:
	if _done:
		return
	_done = true
	_player.stop()
	_zoom_out()
	queue_free()


func _ready() -> void:
	steps = mission.get("briefing", []).duplicate()
	if not pre.is_empty():
		var cam0 = null  # (the welcome frames the map where the briefing starts)
		for st in steps:
			if (st as Dictionary).has("cam"):
				cam0 = st["cam"]
				break
		var lead := []
		for st in pre:
			var d: Dictionary = (st as Dictionary).duplicate()
			if cam0 != null and not d.has("cam"):
				d["cam"] = cam0
			lead.append(d)
		steps = lead + steps
	var parsed = Mods.read_json("res://data/briefing_lines.json")
	if parsed is Dictionary:
		for l in parsed.get("lines", []):
			_lines[String(l["id"])] = l
	_set_briefer(mission.get("briefer", {}))
	_zone = _zone_for(String(mission.get("zone", "")))
	_build()
	_preload()
	_go(0, false)
	var c0 := _step_cam(0)
	_cam_c = c0[0] + Vector2(0, c0[1] * 0.15)
	_cam_span = c0[1] * 1.35


func _exit_tree() -> void:
	if host != null:
		_lounge_text(1.0)
	if _iso and is_instance_valid(host) and not _keep_wall:
		host.brief_wall(null)
	if is_instance_valid(_wall):
		_wall.queue_free()
	if _bus >= 0 and _bus < AudioServer.bus_count and AudioServer.get_bus_name(_bus) == "BriefingVoice":
		AudioServer.remove_bus(_bus)


# --- the scene: the projector picture (a SubViewport drawn on the wall) and the overlay ---

func _build() -> void:
	_vp = SubViewport.new()
	_vp.size_2d_override = Vector2i(SCREEN)
	_vp.size_2d_override_stretch = true  # (drawn at about the size it has on the wall: _fit)
	_vp.transparent_bg = false
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR
	add_child(_vp)
	var bg := ColorRect.new()
	bg.color = Color(0.008, 0.02, 0.03)
	bg.size = SCREEN
	_vp.add_child(bg)
	var box := Control.new()
	box.position = MAP.position
	box.size = MAP.size
	box.clip_contents = true
	_vp.add_child(box)
	_map = ColorRect.new()
	_map.size = MAP.size
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/briefing_map.gdshader")
	mat.set_shader_parameter("heights", _zone["heights"])
	mat.set_shader_parameter("has_zone", _zone["zone_map"] != null)
	if _zone["zone_map"] != null:
		mat.set_shader_parameter("zone_map", _zone["zone_map"])
	mat.set_shader_parameter("h_range", _zone["h_range"])
	var rk: Array = _zone["road"]
	mat.set_shader_parameter("road_k", Vector4(rk[0], rk[1], rk[2], rk[3]))
	mat.set_shader_parameter("road_k2", Vector2(rk[4], rk[5]))
	mat.set_shader_parameter("px_size", MAP.size)
	_map.material = mat
	box.add_child(_map)
	_marks = Control.new()
	_marks.size = MAP.size
	_marks.draw.connect(_draw_marks)
	box.add_child(_marks)
	_ui = Control.new()
	_ui.size = SCREEN
	_ui.draw.connect(_draw_ui)
	_vp.add_child(_ui)
	if steps.any(func(st): return (st as Dictionary).has("slide")):
		_slide = load("res://scripts/brief_slide.gd").new()
		_slide.visible = false
		_vp.add_child(_slide)
	_crt = ColorRect.new()
	_crt.size = SCREEN
	var cm := ShaderMaterial.new()
	cm.shader = load("res://shaders/briefing_crt.gdshader")
	cm.set_shader_parameter("px_size", SCREEN)
	_crt.material = cm
	_vp.add_child(_crt)
	# On the wall: the lounge's projector rect, over the projector's own standby picture.
	_wall = Node2D.new()
	_wall.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_wall.draw.connect(_draw_wall)
	_iso = host != null and host.has_method("brief_wall")
	if _iso:
		host.brief_wall(_vp.get_texture())
		add_child(_wall)
	elif host != null and host.get("projector") != null:
		var pj: Node2D = host.projector
		if pj.get_parent() != host:  # (the 3D rooms: the projector draws into the wall screen's texture, LoungeBase3D)
			_wall.transform = pj.transform
		pj.get_parent().add_child(_wall)
		pj.get_parent().move_child(_wall, pj.get_index() + 1)
	else:
		add_child(_wall)
	# The overlay: the briefer's portrait and the subtitles.
	_hud_layer = CanvasLayer.new()
	_hud_layer.layer = 30
	add_child(_hud_layer)
	_hud = Control.new()
	_hud.size = HUD
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.draw.connect(_draw_hud)
	_hud_layer.add_child(_hud)
	# The voice, on its own bus with an analyzer so the portrait's mouth follows it.
	_bus = AudioServer.get_bus_index("BriefingVoice")
	if _bus < 0:
		AudioServer.add_bus()
		_bus = AudioServer.bus_count - 1
		AudioServer.set_bus_name(_bus, "BriefingVoice")
		AudioServer.set_bus_send(_bus, Game.voice_bus())  # (VOICE ACTING: muted with the setting)
		var an := AudioEffectSpectrumAnalyzer.new()
		an.buffer_length = 0.1
		an.fft_size = AudioEffectSpectrumAnalyzer.FFT_SIZE_512
		AudioServer.add_bus_effect(_bus, an)
		# Then the room: every briefer on the podium mic in the briefing room, compressed so
		# separately generated takes sit as one session (scripts/briefing_mic.gd).
		BRIEFING_MIC.apply(_bus)
	_player = AudioStreamPlayer.new()
	_player.bus = "BriefingVoice"
	add_child(_player)
	_fit()
	get_viewport().size_changed.connect(_fit)


## The overlay to the window, and the wall's picture about as fine as the wall is on the screen (it's twice SCREEN's size at
## 1080p; a player's report 2026-12-17: the board blurry). The map keeps its 2 x 2 blocks: they're its own, the words aren't.
func _fit() -> void:
	var fine := clampi(ceili(get_window().size.y / 540.0), 1, 4 if bool(Game.gfx("res").get("smooth", false)) else 2)
	if _vp != null and _vp.size != Vector2i(SCREEN * fine):
		_vp.size = Vector2i(SCREEN * fine)
	var vs := get_viewport().get_visible_rect().size
	var k := minf(vs.x / HUD.x, vs.y / HUD.y)
	# The overlay isn't scaled as a node: its letters are drawn at the size they're shown at (_hud_text) and its shapes under a
	# draw transform (_draw_hud). A node scale + oversampling left the letters soft at a content scale of 1 (HUD SIZE 100% at
	# 1080p: a player's report 2026-12-19, the SORTIE panel blurry at 100% and sharp at 125%).
	_hk = k
	_hud.scale = Vector2.ONE
	_hud.position = ((vs - HUD * k) * 0.5).round()
	_hud.queue_redraw()


func _screen_rect() -> Rect2:
	if host != null and host.get("projector") != null:
		return host.projector.area
	var vs := get_viewport().get_visible_rect().size  # no room: the picture alone, centred
	var k := minf(vs.x / SCREEN.x, vs.y / SCREEN.y) * 0.9
	return Rect2((vs - SCREEN * k) * 0.5, SCREEN * k)


## The picture on the wall: a faint throw of light round it, the picture, projector scanlines.
func _draw_wall() -> void:
	var r := _screen_rect()
	var on := clampf(_boot / BOOT_S, 0.0, 1.0)
	for i in 3:
		_wall.draw_rect(r.grow(3.0 + i * 3.0), Color(0.35, 0.75, 1.0, 0.05 * on))
	_wall.draw_texture_rect(_vp.get_texture(), r, false)
	var y := r.position.y
	while y < r.end.y:
		_wall.draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), Color(0, 0, 0, 0.16), 1.0)
		y += 2.0
	_wall.draw_rect(r, Color(0.5, 0.85, 1.0, 0.35 * on), false, 1.0)


# --- terrain: the zone's baked heights as textures, cached per zone ---

static var _raw := {}  # zone id -> [data, heights, zone map] read by prefetch's worker
static var _raw_task := {}  # zone id -> its WorkerThreadPool task
static var _raw_lock := Mutex.new()


## The lounge, as a sortie is primed (lounge.gd): the zone's heights and map read and decompressed on a
## worker now, so opening the briefing doesn't (the 0.6.7 lounge hitches: ~25 ms of the open was this).
static func prefetch(m: Dictionary) -> void:
	var id := String(m.get("zone", ""))
	if id == "":
		id = "corridor"
	if _cache.has(id) or _raw_task.has(id):
		return
	_raw_task[id] = WorkerThreadPool.add_task(func() -> void:
		var r := _read_zone(id)
		_raw_lock.lock()
		_raw[id] = r
		_raw_lock.unlock(), false, "briefing zone " + id)


## Every prefetch finished and collected (the lounge leaving: a task left un-waited at the quit, writing
## into this script's statics as it unloaded, crashed the run).
static func settle() -> void:
	for id in _raw_task.keys():
		WorkerThreadPool.wait_for_task_completion(int(_raw_task[id]))
	_raw_task.clear()
	_raw_lock.lock()
	_raw.clear()
	_raw_lock.unlock()


## (any thread) The zone's json, its heights and its land-use map, read and decompressed.
static func _read_zone(id: String) -> Array:
	var data := {}
	var heights := PackedFloat32Array()
	var zmap := PackedByteArray()
	if id != "corridor" and FileAccess.file_exists("res://data/zones/%s.json" % id):
		data = Mods.read_json("res://data/zones/%s.json" % id)
		heights = _zstd(String(data["heights"])).to_float32_array()
		zmap = _zstd(String(data["map"]))
	else:
		heights = FileAccess.get_file_as_bytes("res://data/terrain.bin").to_float32_array()
	return [data, heights, zmap]


static func _zone_for(id: String) -> Dictionary:
	if id == "":
		id = "corridor"
	if _cache.has(id):
		return _cache[id]
	var raw: Array
	if _raw_task.has(id):
		WorkerThreadPool.wait_for_task_completion(int(_raw_task[id]))
		_raw_task.erase(id)
		_raw_lock.lock()
		raw = _raw.get(id, [])
		_raw.erase(id)
		_raw_lock.unlock()
	if raw.size() != 3:
		raw = _read_zone(id)
	var data: Dictionary = raw[0]
	var heights: PackedFloat32Array = raw[1]
	var zmap: PackedByteArray = raw[2]
	var n: int = Terrain.N
	if heights.size() != n * n:
		heights.resize(n * n)
	var lo := INF
	var hi := -INF
	for k in range(0, n * n, 97):
		lo = minf(lo, heights[k])
		hi = maxf(hi, heights[k])
	var out := {
		"heights": ImageTexture.create_from_image(Image.create_from_data(n, n, false, Image.FORMAT_RF, heights.to_byte_array())),
		"zone_map": ImageTexture.create_from_image(Image.create_from_data(n, n, false, Image.FORMAT_RGBA8, zmap)) if zmap.size() == n * n * 4 else null,
		"h_range": Vector2(lo, hi),
		"road": data.get("road", Terrain.CORRIDOR_ROAD),
		"data": data,
		"id": id,
	}
	_cache[id] = out
	return out


static func _zstd(path: String) -> PackedByteArray:
	var f := FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return PackedByteArray()
	var b := f.get_buffer(f.get_length())
	f.close()
	return b


func _road_x(z: float) -> float:
	var r: Array = _zone["road"]
	return float(r[0]) * sin(z / float(r[1])) + float(r[2]) * sin(z / float(r[3]) + float(r[4])) + float(r[5])


# --- points: the mission's and the zone's own places ---

func _pt(spec) -> Vector2:
	if spec is Array and spec.size() >= 2 and (spec[0] is float or spec[0] is int):
		return Vector2(float(spec[0]), float(spec[1]))
	if spec is Dictionary:
		return _pt(spec.get("p", [0, 0])) + Vector2(float(spec.get("dx", 0.0)), float(spec.get("dz", 0.0)))
	var s := String(spec)
	if s.begins_with("story:"):
		var sp = mission.get("story", {}).get("points", {}).get(s.substr(6), null)
		if sp == null:
			push_warning("briefing: no story point %s" % s)
			return Vector2.ZERO
		if sp is String and String(sp).begins_with("farm:"):
			var xz := String(sp).substr(5).split(",")
			return Vector2(float(xz[0]), float(xz[1]))
		return _pt(sp)
	if s.begins_with("formation:"):
		return _form_centre(mission.get("formations", [])[int(s.substr(10))])
	if s.begins_with("nest:"):
		return _nest_box(int(s.substr(5))).get_center()
	if s.begins_with("road:"):
		var z := float(s.substr(5))
		return Vector2(_road_x(z), z)
	if s.begins_with("op:"):
		var v = mission.get("operation", {}).get(s.substr(3), [0, 0])
		return _pt(v)
	if s.begins_with("wing:"):
		for w in mission.get("operation", {}).get("wings", []):
			if String(w["name"]) == s.substr(5):
				return _pt(w["target"])
	if s.begins_with("ally:"):
		for a in mission.get("allies", []):
			if String(a["name"]) == s.substr(5):
				# (its "offset" in its face frame, as Allies places it: LASERJAGD: HORDE's flank tanks and A-10s
				# all share the line's centre as "at")
				var off: Array = a.get("offset", [0.0, 0.0])
				var ov := Basis(Vector3.UP, deg_to_rad(float(a.get("face", 0.0)))) * Vector3(float(off[0]), 0.0, float(off[1]))
				return _pt(a["at"]) + Vector2(ov.x, ov.z)
	var zd: Dictionary = _zone["data"]
	if s == "start":
		var st = mission.get("start", "")
		if st is Dictionary:
			return Vector2(float(st["x"]), float(st["z"]))
		if String(st) != "":
			return _pt(String(st))
		var own_start = mission.get("story", {}).get("points", {}).get("start", null)
		if own_start != null and not (own_start is String and String(own_start) == "start"):
			return _pt("story:start")
		return Vector2(_road_x(CORRIDOR_START_Z), CORRIDOR_START_Z)
	if zd.get("waypoints", {}).has(s):
		var w: Dictionary = zd["waypoints"][s]
		return Vector2(float(w["x"]), float(w["z"]))
	if s == "base":
		if zd.has("base"):
			return Vector2(float(zd["base"]["x"]), float(zd["base"]["z"]))
		return Vector2(_road_x(CORRIDOR_START_Z), CORRIDOR_START_Z)
	for v in zd.get("villages", []):
		if String(v["id"]) == s:
			return Vector2(float(v["x"]), float(v["z"]))
	# (the sortie's own place by its bare name: SADO ISLAND, ASHFALL CITY and the air duel name theirs so, and all landed on 0, 0)
	var own = mission.get("story", {}).get("points", {}).get(s, null)
	if own != null and not (own is String and String(own) == s):
		return _pt("story:" + s)
	push_warning("briefing: unknown point %s" % s)
	return Vector2.ZERO


func _form_centre(fm: Dictionary) -> Vector2:
	var z := float(fm["z"])
	var x := float(fm["wx"]) if fm.has("wx") else _road_x(z) + float(fm.get("x", 0.0))
	return Vector2(x, z)


## The world rect around every formation of a nest.
func _nest_box(n: int) -> Rect2:
	var r := Rect2()
	var first := true
	for fm in mission.get("formations", []):
		if int(fm.get("nest", -1)) != n:
			continue
		var c := _form_centre(fm)
		var b := Rect2(c - Vector2(float(fm["rx"]), float(fm["rz"])), Vector2(float(fm["rx"]), float(fm["rz"])) * 2.0)
		r = b if first else r.merge(b)
		first = false
	return r


## A BETA element's centre, half-size (m), count and Laser-class count from its source.
func _beta_info(e: Dictionary) -> Dictionary:
	var forms: Array = mission.get("formations", [])
	if e.has("formation"):
		var fm: Dictionary = forms[int(e["formation"])]
		return {"c": _form_centre(fm), "r": Vector2(float(fm["rx"]), float(fm["rz"])), "n": int(fm.get("count", 0)), "lasers": int(fm.get("lasers", 0))}
	if e.has("nest"):
		var n := int(e["nest"])
		var b := _nest_box(n)
		var cnt := 0
		var las := 0
		for fm in forms:
			if int(fm.get("nest", -1)) == n:
				cnt += int(fm.get("count", 0))
				las += int(fm.get("lasers", 0))
		return {"c": b.get_center(), "r": b.size * 0.5, "n": cnt, "lasers": las}
	return {"c": _pt(e.get("at", [0, 0])), "r": Vector2(float(e.get("rx", 300.0)), float(e.get("rz", e.get("rx", 300.0)))), "n": int(e.get("count", 0)), "lasers": int(e.get("lasers", 0))}


# --- steps ---

func _step_cam(i: int) -> Array:
	for k in range(i, -1, -1):
		if steps[k].has("cam"):
			return _cam_of(steps[k]["cam"])
	return [Vector2(0, 0), 16000.0]


func _cam_of(c) -> Array:
	if c is Dictionary and c.has("fit"):
		var r := Rect2(_pt(c["fit"][0]), Vector2.ZERO)
		for p in c["fit"]:
			r = r.expand(_pt(p))
		var pad := float(c.get("pad", 1200.0))
		r = r.grow(pad)
		r = r.grow_individual(0.0, r.size.y * 0.12, 0.0, 0.0)  # (room for the step's title, top left)
		var span := maxf(r.size.x, r.size.y * MAP.size.x / MAP.size.y)
		return [r.get_center(), maxf(span, 1500.0)]
	if c is Dictionary:
		return [_pt(c.get("at", [0, 0])), float(c.get("span", 10000.0))]
	if c is Array and c.size() == 3 and (c[0] is float or c[0] is int):
		return [Vector2(float(c[0]), float(c[1])), float(c[2])]
	if c is Array and c.size() == 2:
		return [_pt(c[0]), float(c[1])]
	return [Vector2.ZERO, 12000.0]


## Who is talking (the portrait, the name plate, the mouth): the mission's "briefer", or a step's
## own (the lounge's newcomer welcome is Captain Kurenai's even when Col. Kuze briefs the sortie).
func _set_briefer(briefer: Dictionary) -> void:
	var pid := String(briefer.get("portrait", "kurenai"))
	_briefer_name = String(briefer.get("name", "CAPT. KURENAI"))
	if pid == _portrait_id and _portrait != null:
		return
	_portrait_id = pid
	var pp := "res://assets/portraits/%s.png" % _portrait_id
	_portrait = load(pp) if ResourceLoader.exists(pp) else null
	var base := pp.trim_suffix(".png")
	_portrait_talk = load(base + "_talk.png") if _portrait != null and PilotPortrait.variant(base, "_talk") else null
	_mouth_open = false
	_mouth_at = briefer.get("mouth", MOUTHS.get(_portrait_id, [128.0, 130.0, 14.0]))


func _go(i: int, voice := true) -> void:
	i = clampi(i, 0, steps.size() - 1)
	step = i
	t = 0.0
	_flash = 1.0
	var s: Dictionary = steps[i]
	_set_briefer(s.get("briefer", mission.get("briefer", {})))
	# The map: everything authored up to this step, in order (clears included).
	_elems.clear()
	_params_shown.clear()
	_params_lit.clear()
	_chip = -1
	for k in i + 1:
		var sk: Dictionary = steps[k]
		if sk.has("chip"):
			_chip = int(sk["chip"])
		for pk in sk.get("params", []):
			_params_shown[String(pk).to_upper()] = true
			if k == i:
				_params_lit[String(pk).to_upper()] = true
		for e in sk.get("do", []):
			if String(e.get("t", "")) == "clear":
				var ids: Array = e.get("ids", [])
				_elems = _elems.filter(func(x): return not String(x.get("id", "")) in ids)
				continue
			var d: Dictionary = (e as Dictionary).duplicate()
			d["born"] = k
			_elems.append(d)
	var cam := _step_cam(i)
	_cam_to_c = cam[0]
	_cam_to_span = cam[1]
	# The line.
	_line = _lines.get(String(s.get("line", "")), {}).duplicate()
	if s.has("en"):
		_line["en"] = s["en"]
	if s.has("ja"):
		_line["ja"] = s["ja"]
	_voice_len = 0.0
	_player.stop()
	var path := "res://audio/briefing/%s.wav" % String(s.get("line", ""))
	var st: AudioStream = null
	if s.has("line") and ResourceLoader.exists(path):
		# (requested in the background at the start, _preload: a step's voice no longer loads on the step)
		st = _fetch(path)
	if s.has("clips"):
		# (pieces played back to back, one take as far as the step goes: Kurenai's welcome, her opener, each newcomer
		# by callsign and rank, her closer, PilotGen.welcome_steps)
		var got: Array[AudioStream] = []
		for c in s["clips"]:
			if ResourceLoader.exists(String(c)):
				var cs: AudioStream = _fetch(String(c))
				if cs != null:
					got.append(cs)
					_voice_len += cs.get_length()
		if not got.is_empty():
			var pl := AudioStreamPlaylist.new()
			pl.loop = false
			pl.fade_time = 0.0
			pl.stream_count = got.size()
			for q in got.size():
				pl.set_list_stream(q, got[q])
			st = pl
	if st != null:
		_voice_len = st.get_length() if not st is AudioStreamPlaylist else _voice_len
		_player.stream = st
		if voice and _audible() and _boot >= BOOT_S:
			_player.play()
			_dev_note()
	var read := 2.5 + String(_line.get("en", "")).length() * 0.055
	dur = maxf(float(s.get("secs", 0.0)), (_voice_len + 0.8) if _voice_len > 0.0 else read)
	# A step whose subtitle is longer than its recording (the newcomers' welcome: a generic recorded
	# "welcome to our new pilots", the names and the flight lead only in the subtitle) stays up
	# long enough to read it: it used to end 0.8 s after the 3.6 s voice, the names cut off.
	_type_span = maxf(maxf(_voice_len * 0.85, 0.6), String(_line.get("en", "")).length() * 0.03) if _voice_len > 0.0 else maxf((dur - 1.0) * 0.85, 0.6)
	if s.has("en") and _voice_len > 0.0:
		dur = maxf(dur, maxf(read, _type_span + 3.0))
	# Every voiced step stays up long enough to read its English (the Japanese is what's said; a long
	# subtitle under a quick read used to go before it was read, the Developer 2026-10-23), and a beat
	# longer after the voice so the next line doesn't tread on its heels.
	if _voice_len > 0.0:
		dur = maxf(dur, maxf(_voice_len + 1.1, 1.5 + String(_line.get("en", "")).length() / 17.0))


## DEV FLAG (scripts/dev_flags.gd): the step's line went out.
func _dev_note() -> void:
	if DevFlags.on:
		DevFlags.note("briefing", String(steps[step].get("line", "")), _player, {"speaker_name": _briefer_name,
			"ja": String(_line.get("ja", "")), "en": String(_line.get("en", "")), "subtitle": String(_line.get("en", ""))})


func next() -> void:
	if step >= steps.size() - 1:
		_finish(false)
	else:
		_go(step + 1)


func back() -> void:
	_go(maxi(step - 1, 0))


func skip_all() -> void:
	_finish(true)


## The iso base: the briefing over, its last picture stays on the wall screen (a still of the map) till the launch
## (the Developer 2026-11-02 #2: "leave the map on the screen after the briefing is over"); a cancel (close) clears it.
var _keep_wall := false


func _finish(skipped: bool) -> void:
	if _done:
		return
	_done = true
	if _iso and is_instance_valid(host):
		var img := _vp.get_texture().get_image()
		if img != null and not img.is_empty():
			host.brief_wall(ImageTexture.create_from_image(img))
			_keep_wall = true
	_player.stop()
	_zoom_out()
	finished.emit(skipped)
	queue_free()


func _audible() -> bool:
	if _iso:
		return host.brief_seen()
	return host == null or String(host.get("area")) == "briefing"


## The camera back out to the lounge's own framing (it re-centres itself next frame).
func _zoom_out() -> void:
	if host == null or _iso or not _audible() or LobbyLayout.is_rooms():
		return
	var cam: Camera2D = host.get("cam")
	if cam:
		cam.create_tween().tween_property(cam, "zoom", Vector2(1.35, 1.35), 0.8).set_trans(Tween.TRANS_SINE)


func _process(dt: float) -> void:
	if _done:
		return
	_clock += dt
	var seen := _audible()
	_hud_layer.visible = seen
	_wall.visible = seen and not _iso
	if _player.playing and not seen:
		_player.stop()
	if _boot < BOOT_S:
		_boot += dt
		if _boot >= BOOT_S and _player.stream and seen:
			_player.play()  # step 0's line waits for the screen to come up
			_dev_note()
	else:
		t += dt
		if t >= dur:
			next()
			if _done:
				return
	_flash = maxf(_flash - dt * 3.0, 0.0)
	var k := 1.0 - exp(-dt * 2.6)
	_cam_c = _cam_c.lerp(_cam_to_c, k)
	_cam_span = lerpf(_cam_span, _cam_to_span, k)
	_mouth_update(dt)
	_room(dt, seen)
	var mat := _map.material as ShaderMaterial
	mat.set_shader_parameter("centre", _cam_c)
	mat.set_shader_parameter("span", _cam_span)
	mat.set_shader_parameter("grid_m", _grid_m())
	mat.set_shader_parameter("contour_m", 10.0 if _cam_span < 5000.0 else (20.0 if _cam_span < 14000.0 else 40.0))
	mat.set_shader_parameter("boot", clampf(_boot / BOOT_S, 0.0, 1.0))
	(_crt.material as ShaderMaterial).set_shader_parameter("time", _clock)
	(_crt.material as ShaderMaterial).set_shader_parameter("flash", _flash)
	if _slide != null:
		_slide.show_slide(steps[step].get("slide", {}), t, dur, dt)
		_map.visible = not _slide.visible
	_ui.queue_redraw()
	_marks.queue_redraw()
	_wall.queue_redraw()
	_hud.queue_redraw()


## The room: the camera eased in on the wall screen (the lounge frames it every frame; we run
## after it and win), and the briefer's chibi talking only while the line is spoken.
func _room(dt: float, seen: bool) -> void:
	if host == null:
		return
	if _iso:  # (the iso base frames its own seated view and makes the briefer talk from _speaking())
		_lounge_text(0.0 if seen else 1.0)
		return
	var cam: Camera2D = host.get("cam")
	if seen and cam and LobbyLayout.is_rooms():
		# The 3D rooms: in on the wall screen (the picture is on it, LoungeBase3D) and the lectern, the front row below:
		# the view's top just over the screen's top edge (2.96 m up the north wall: on the floor's projection that's
		# 2.96 / tan(tilt) m north of it), at ROOMS_ZOOM times the room's own framing.
		var rc := LobbyLayout.room_cam("briefing")
		var vs := host.get_viewport().get_visible_rect().size
		var z := vs.y / (100.0 * float(rc[1])) * ROOMS_ZOOM
		var top := -296.0 / tan(deg_to_rad(RoomsWorld.ROOM_TILT)) - 24.0
		cam.zoom = cam.zoom.lerp(Vector2(z, z), 1.0 - exp(-dt * 3.0))
		cam.position = Vector2(float(rc[0].x), top + vs.y / (2.0 * cam.zoom.y * sin(deg_to_rad(RoomsWorld.ROOM_TILT))))  # (was LoungeBase3D.SIN, retired with the old lounge)
	elif seen and cam:
		cam.zoom = cam.zoom.lerp(Vector2(CAM_ZOOM, CAM_ZOOM), 1.0 - exp(-dt * 3.0))
		cam.position = CAM_AT
	_lounge_text(0.0 if seen else 1.0)  # our own panels say it (R / X / SPACE, the mission)
	var who := _briefer_sprite()
	if who:
		who.chibi.talking = _speaking() and _mouth > 0.12
	var g = host.get("guest")  # (a guest briefer at the podium is silent while the captain welcomes)
	if g != null and g.spr != null and g.spr != who:
		g.spr.chibi.talking = false


## The lounge's own prompt, banner and status lines, hidden under the briefing's panels.
func _lounge_text(a: float) -> void:
	for k in (["_prompt", "_banner", "_sub", "hint"] if _iso else ["prompt", "banner", "status", "sub_box"]):
		var c = host.get(k)
		if c is CanvasItem:
			(c as CanvasItem).modulate.a = a


## The briefer's chibi in the room: a guest at the podium (Col. Kuze: LoungeGuest), a story
## flight's lead from the lounge cast (Tachibana), else the captain.
func _briefer_sprite() -> ChibiSprite:
	var g = host.get("guest")
	if g != null and g.spr != null and g.id == _portrait_id:
		return g.spr
	var cast = host.get("cast")
	if _portrait_id != "kurenai" and cast != null and cast.has_method("_npc") and "npcs" in cast:
		for n in cast.npcs:
			if String(n["def"].get("id", "")) == _portrait_id:
				return n["spr"]
	var off = host.get("officer")
	return off if off is ChibiSprite else null


## The welcome's card over the map: each newcomer's portrait, rank, full name, callsign.
func _welcome_cards() -> void:
	if step < 0 or step >= steps.size() or _boot < BOOT_S:
		return
	var cards: Array = steps[step].get("cards", [])
	if cards.is_empty():
		return
	var n := cards.size()
	var w := minf(140.0, (MAP.size.x - 30.0) / n - 8.0)
	var h := 168.0
	var x0 := MAP.position.x + (MAP.size.x - (w + 8.0) * n + 8.0) * 0.5
	var y0 := MAP.position.y + 34.0
	var k := clampf(t * 2.5, 0.0, 1.0)
	for i in n:
		var c: Dictionary = cards[i]
		var r := Rect2(x0 + i * (w + 8.0), y0 + (1.0 - k) * 12.0, w, h)
		_panel(_ui, r, "", Color(0.0, 0.03, 0.05, 0.92 * k))
		var face := Rect2(r.position.x + (w - 92.0) * 0.5, r.position.y + 8, 92, 92)
		_ui.draw_texture_rect(PilotPortrait.texture(c.get("look", {})), face, false, Color(1, 1, 1, k))
		_ui.draw_rect(face, CYAN_DIM, false, 1.0)
		if bool(c.get("lead", false)):  # (THE FLIGHT LEAD: a transfer-in veteran, PilotGen.make_lead)
			_ui.draw_rect(Rect2(face.position.x, face.end.y - 13, face.size.x, 13), Color(0.0, 0.0, 0.0, 0.75 * k))
			_txt(_ui, Vector2(face.position.x, face.end.y - 3), "FLIGHT LEAD", 9, AMBER, face.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		_txt(_ui, Vector2(r.position.x, face.end.y + 14), String(c.get("callsign", "")), 13, AMBER, w, HORIZONTAL_ALIGNMENT_CENTER, true)
		_txt(_ui, Vector2(r.position.x, face.end.y + 28), "%s%s" % [String(c.get("rank", "")), ("  " + PilotRanks.name(String(c["class"]))) if c.has("class") else ""], 9, CYAN, w, HORIZONTAL_ALIGNMENT_CENTER)
		var nm := String(c.get("name", "")).replace("\"%s\" " % String(c.get("callsign", "")).capitalize(), "")
		_txt(_ui, Vector2(r.position.x + 3, face.end.y + 41), nm, 9, Color(0.9, 0.96, 1.0), w - 6, HORIZONTAL_ALIGNMENT_CENTER)
		_txt(_ui, Vector2(r.position.x, face.end.y + 54), "%s  %s" % [String(c.get("pers", "")).to_upper(), String(c.get("from", ""))], 8, CYAN_DIM, w, HORIZONTAL_ALIGNMENT_CENTER)


func _grid_m() -> float:
	return 1000.0 if _cam_span <= 12000.0 else (2000.0 if _cam_span <= 26000.0 else 5000.0)


## Whose step it is: the portrait's id ("kurenai", "hq": Col. Kuze, "s1": Lt. Tachibana).
func speaker_id() -> String:
	return _portrait_id


func _speaking() -> bool:
	if _boot < BOOT_S:
		return false
	if _voice_len > 0.0:
		return t < _voice_len
	return t < dur - 1.0


## The mouth: the voice bus's loudness when there's an audio device; else a scripted flap
## while the line runs (headless tests, or no sound card).
func _mouth_update(dt: float) -> void:
	var lvl := 0.0
	if _bus >= 0 and _player.playing:
		var an = AudioServer.get_bus_effect_instance(_bus, 0)
		if an:
			var m: float = (an as AudioEffectSpectrumAnalyzerInstance).get_magnitude_for_frequency_range(180.0, 3500.0).length()
			lvl = clampf((linear_to_db(maxf(m, 0.00001)) + 46.0) / 30.0, 0.0, 1.0)
	_heard = maxf(_heard - dt * 0.5, lvl)
	if _heard < 0.02 and _speaking():
		lvl = clampf(0.55 + 0.45 * sin(_clock * 15.0) * sin(_clock * 6.1 + 1.0), 0.0, 1.0) * (0.4 if fmod(_clock, 1.7) > 1.45 else 1.0)
	_mouth = lerpf(_mouth, lvl, 1.0 - exp(-dt * 30.0))
	_vu.append(_mouth)
	if _vu.size() > 40:
		_vu.pop_front()


# --- input: the briefing's own keys; R / X / chat fall through to the lounge ---

func _input(event: InputEvent) -> void:
	if _done or not _audible():
		return
	if event is InputEventKey and get_viewport().gui_get_focus_owner() is LineEdit:
		return  # (typing in the chat: its Space, arrows and Backspace are the line's; players 2026-12-14, "space doesn't register in typing but skipping briefing")
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_SPACE, KEY_RIGHT:
				next()
			KEY_LEFT, KEY_BACKSPACE:
				back()
			KEY_ESCAPE:
				skip_all()
			_:
				return
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var p: Vector2 = (event.position - _hud.position) / _hk
		if _buttons.get("back", Rect2()).has_point(p):
			back()
		elif _buttons.get("skip", Rect2()).has_point(p):
			skip_all()
		else:
			next()
		get_viewport().set_input_as_handled()


# --- drawing: the wall screen (header, map frame, readout, phases) ---

func _w2m(p: Vector2) -> Vector2:
	return (p - _cam_c) / _cam_span * MAP.size.x + MAP.size * 0.5


func _m(metres: float) -> float:
	return metres / _cam_span * MAP.size.x


## literal: a pilot's callsign, never translated ("BUNKER" is a name here, GitHub issue 37).
func _txt(ci: CanvasItem, at: Vector2, s: String, size: int, col: Color, width := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT, literal := false) -> void:
	if not literal:
		s = Lang.t(s)
	if align == HORIZONTAL_ALIGNMENT_RIGHT and width < 0.0:  # right-aligned on `at`
		at.x -= Game.font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		align = HORIZONTAL_ALIGNMENT_LEFT
	if ci == _hud and _hk != 1.0:
		_hud_text(at, s, size, col, width, align)
		return
	ci.draw_string(Game.font, at, s, align, width, size, col)


## A letter run on the overlay, drawn at its shown size (the node isn't scaled: see _fit), so it's as sharp as the window.
func _hud_text(at: Vector2, s: String, size: int, col: Color, width := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	_hud.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_hud.draw_string(Game.font, (at * _hk).round(), s, align, width * _hk if width >= 0.0 else width, roundi(size * _hk), col)
	_hud.draw_set_transform(Vector2.ZERO, 0.0, Vector2(_hk, _hk))


func _panel(ci: CanvasItem, r: Rect2, title := "", fill := PANEL) -> void:
	ci.draw_rect(r, fill)
	ci.draw_rect(r, CYAN_DIM, false, 1.0)
	var c := 6.0
	for corner in [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]:
		var sx := 1.0 if corner.x == r.position.x else -1.0
		var sy := 1.0 if corner.y == r.position.y else -1.0
		ci.draw_line(corner, corner + Vector2(c * sx, 0), CYAN, 2.0)
		ci.draw_line(corner, corner + Vector2(0, c * sy), CYAN, 2.0)
	if title != "":
		_txt(ci, r.position + Vector2(6, 11), title, 9, CYAN)


func _draw_ui() -> void:
	var boot := clampf(_boot / BOOT_S, 0.0, 1.0)
	# Header.
	_ui.draw_rect(Rect2(0, 0, SCREEN.x, 18), Color(0.02, 0.05, 0.075))
	_ui.draw_line(Vector2(0, 18), Vector2(SCREEN.x, 18), CYAN_DIM, 1.0)
	_ui.draw_rect(Rect2(4, 4, 4, 11), AMBER)
	if _slide == null:
		_txt(_ui, Vector2(12, 14), "TACTICAL BRIEFING  作戦説明", 11, CYAN)
	else:
		_txt(_ui, Vector2(56, 14), "SIMULATOR  演習", 11, CYAN)  # (right of the voice link, which covers the screen's corner)
	_txt(_ui, Vector2(170, 14), String(mission.get("name", "")) if _slide == null else String(mission.get("name", "")).get_slice(" (", 0), 12, AMBER)
	_txt(_ui, Vector2(SCREEN.x - 4, 14), "STEP %02d/%02d" % [step + 1, steps.size()], 11, CYAN, -1, HORIZONTAL_ALIGNMENT_RIGHT)
	var x0 := SIDE_X
	var w := (SCREEN.x - 76.0 - x0) / maxf(steps.size(), 1.0)
	for i in steps.size():
		var r := Rect2(x0 + i * w, 7, w - 2, 5)
		_ui.draw_rect(r, Color(CYAN, 0.12))
		if i < step:
			_ui.draw_rect(r, CYAN_DIM)
		elif i == step:
			_ui.draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(t / dur, 0.0, 1.0), r.size.y)), AMBER)
	if _slide != null and _slide.visible:
		return
	_ui.draw_rect(MAP.grow(1), CYAN_DIM, false, 1.0)
	_map_furniture(boot)
	_welcome_cards()
	_params(Rect2(SIDE_X, 21, SCREEN.x - SIDE_X - 4, 165))
	_chips(Rect2(SIDE_X, 190, SCREEN.x - SIDE_X - 4, 65))


func _params(r: Rect2) -> void:
	_panel(_ui, r, "MISSION PARAMETERS  作戦諸元")
	var y := r.position.y + 25.0
	var f: Font = Game.font
	for row in mission.get("params", []):
		var key := String(row[0])
		var shown := _params_shown.has(key.to_upper())
		var lit := _params_lit.has(key.to_upper())
		var val := Lang.t(String(row[1])) if shown else "- - - - - -"
		if lit and t < 1.6:
			val = val.substr(0, int(t / 1.2 * val.length()) + 1)  # typed in
		var vh := f.get_multiline_string_size(val, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 22, 10).y
		if y + 10 + vh > r.end.y - 2:
			break
		if lit:
			_ui.draw_rect(Rect2(r.position.x + 3, y - 10, r.size.x - 6, 13 + vh), Color(AMBER, 0.12 + 0.06 * sin(_clock * 6.0)))
			_txt(_ui, Vector2(r.position.x + 5, y), "▶", 9, AMBER)
		_txt(_ui, Vector2(r.position.x + 15, y), key, 10, AMBER if lit else (Color(AMBER, 0.8) if shown else Color(AMBER, 0.3)))
		_ui.draw_multiline_string(f, Vector2(r.position.x + 15, y + 11), Lang.t(val), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 22, 10, -1, CYAN if lit else (CYAN_DIM if shown else Color(CYAN, 0.2)))
		y += 15.0 + vh


func _chips(r: Rect2) -> void:
	_panel(_ui, r, "SORTIE PHASES  作戦段階")
	var st: Array = mission.get("steps", [])
	if not st.is_empty():
		var w := (r.size.x - 10.0) / st.size()
		for i in st.size():
			var cr := Rect2(r.position.x + 5 + i * w, r.position.y + 17, w - 4, 16)
			var lit := i == _chip
			var past := _chip >= 0 and i < _chip
			_ui.draw_rect(cr, Color(AMBER, 0.35 + 0.15 * sin(_clock * 5.0)) if lit else (Color(CYAN, 0.12) if past else Color(CYAN, 0.04)))
			_ui.draw_rect(cr, AMBER if lit else CYAN_DIM, false, 1.0)
			_txt(_ui, cr.position + Vector2(0, 12), String(st[i]), 9, Color(1, 0.95, 0.85) if lit else (CYAN if past else CYAN_DIM), cr.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	var chip_name := String(st[_chip]) if _chip >= 0 and _chip < st.size() else "OVERVIEW"
	_txt(_ui, r.position + Vector2(6, 50), "PHASE  " + chip_name, 11, AMBER)
	var fid := Radio.flight_for(mission, String(mission.get("id", Game.mission_id))) if mission.has("player_wing") else "SHIRANUI"
	_txt(_ui, r.position + Vector2(6, 64), "WING: %s" % Radio.flight_en(fid).to_upper(), 9, CYAN_DIM)  # (a sortie: its FLIGHT CALLSIGN)


## Map furniture (over the map's frame, unclipped): grid letters, scale bar, compass, caption.
func _map_furniture(boot: float) -> void:
	var g := _grid_m()
	var top := MAP.position
	var x := ceilf((_cam_c.x - _cam_span * 0.5) / g) * g
	var letters := "ABCDEFGHJKLMNPQRSTUVWXYZ"
	while x < _cam_c.x + _cam_span * 0.5:
		var sx := top.x + _w2m(Vector2(x, 0)).x
		_txt(_ui, Vector2(sx + 2, top.y + 9), letters[posmod(int(roundf(x / g)), letters.length())], 8, Color(CYAN, 0.55 * boot))
		x += g
	var span_z := _cam_span * MAP.size.y / MAP.size.x
	var z := ceilf((_cam_c.y - span_z * 0.5) / g) * g
	while z < _cam_c.y + span_z * 0.5:
		var sy := top.y + _w2m(Vector2(0, z)).y
		_txt(_ui, Vector2(top.x + 2, sy - 2), "%02d" % posmod(int(roundf(-z / g)), 100), 8, Color(CYAN, 0.55 * boot))
		z += g
	var sb := Vector2(top.x + 10, MAP.end.y - 9)
	var len_px := _m(g)
	_ui.draw_line(sb, sb + Vector2(len_px, 0), CYAN, 2.0)
	_ui.draw_line(sb + Vector2(0, -3), sb + Vector2(0, 3), CYAN, 1.0)
	_ui.draw_line(sb + Vector2(len_px, -3), sb + Vector2(len_px, 3), CYAN, 1.0)
	_txt(_ui, sb + Vector2(len_px + 4, 4), "%d KM" % int(g / 1000.0), 9, CYAN)
	var cp := Vector2(MAP.end.x - 14, top.y + 18)
	_ui.draw_colored_polygon(PackedVector2Array([cp + Vector2(0, -9), cp + Vector2(5, 4), cp + Vector2(0, 1), cp + Vector2(-5, 4)]), Color(AMBER, 0.85))
	_txt(_ui, cp + Vector2(-3, 14), "N", 9, AMBER)
	_txt(_ui, Vector2(MAP.end.x - 4, MAP.end.y - 4), "%s  %+.1fE %+.1fN  %.1f KM" % [String(_zone["data"].get("name", "CORRIDOR SECTOR")), _cam_c.x / 1000.0, -_cam_c.y / 1000.0, _cam_span / 1000.0], 8, CYAN_DIM, -1, HORIZONTAL_ALIGNMENT_RIGHT)
	var title := Lang.t(String(steps[step].get("title", ""))) if step >= 0 else ""
	if title != "" and _boot >= BOOT_S:
		var n := int(clampf(t * 30.0, 0.0, title.length()))
		var tw := Game.font.get_string_size(Lang.t(title), HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		_ui.draw_rect(Rect2(top + Vector2(18, 6), Vector2(tw + 14, 17)), Color(0.0, 0.03, 0.05, 0.8))
		_ui.draw_rect(Rect2(top + Vector2(18, 6), Vector2(3, 17)), AMBER)
		_txt(_ui, top + Vector2(26, 19), title.substr(0, n), 12, AMBER)
	if _boot < BOOT_S:
		var lines := ["DATALINK ............ OK", "TERRAIN %s ...... OK" % String(_zone["id"]).to_upper(), "THREAT DATABASE ..... OK", "DECRYPT ............. OK"]
		for i in lines.size():
			if _boot > i * 0.22:
				_txt(_ui, top + Vector2(20, 40 + i * 15), lines[i], 11, CYAN)


# --- the overlay: the briefer's portrait (left), the subtitles (bottom), the controls ---

func _draw_hud() -> void:
	_hud.draw_set_transform(Vector2.ZERO, 0.0, Vector2(_hk, _hk))
	var on := clampf(_boot / BOOT_S, 0.0, 1.0)
	var pr := Rect2(12, 12, 200, 262)
	_panel(_hud, pr, "VOICE LINK  音声回線", HUD_PANEL)
	var face := Rect2(pr.position.x + 18, pr.position.y + 20, 164, 164)
	if _portrait and _portrait_talk:  # a real mouth-open frame: flaps with the voice, shut between lines
		_hud.draw_texture_rect(_face_tex(), face, false, Color(1, 1, 1, on))
	elif _portrait:
		_hud.draw_texture_rect(_portrait, face, false, Color(1, 1, 1, on))
		_draw_mouth(face)
	for y in range(int(face.position.y), int(face.end.y), 3):
		_hud.draw_line(Vector2(face.position.x, y), Vector2(face.end.x, y), Color(0, 0, 0, 0.18), 1.0)
	_hud.draw_rect(face, CYAN_DIM, false, 1.0)
	var talking := _speaking()
	_txt(_hud, Vector2(pr.position.x + 12, 214), _briefer_name, 16, AMBER)
	_hud.draw_circle(Vector2(pr.position.x + 17, 228), 4.0, (GREEN if fmod(_clock, 0.5) < 0.3 else Color(GREEN, 0.4)) if talking else Color(CYAN, 0.25))
	_txt(_hud, Vector2(pr.position.x + 27, 233), "TRANSMITTING" if talking else "STANDING BY", 12, GREEN if talking else CYAN_DIM)
	var vr := Rect2(pr.position.x + 12, 240, 176, 26)
	_hud.draw_rect(vr, Color(0, 0, 0, 0.45))
	for i in _vu.size():
		var hgt: float = float(_vu[i]) * vr.size.y * 0.9
		var xx := vr.position.x + 3 + i * 4.3
		_hud.draw_line(Vector2(xx, vr.get_center().y - hgt * 0.5), Vector2(xx, vr.get_center().y + hgt * 0.5), Color(GREEN, 0.75), 3.0)
	_subtitles(Rect2(270, 640, 740, 70) if _iso else Rect2(270, 330, 740, 70))  # on the floor between the screen and the seats (the iso base: under the seats, the screen fills the view's top)
	_controls(Rect2(12, 548, 236, 150))


## The portrait frame to show (once per drawn frame): the mouth-open one while the line is spoken and the
## voice is loud enough, with hysteresis; the closed base portrait otherwise.
func _face_tex() -> Texture2D:
	_mouth_open = _portrait_talk != null and _speaking() and _mouth > (0.45 if _mouth_open else 0.6)
	return _portrait_talk if _mouth_open else _portrait


func _draw_mouth(face: Rect2) -> void:
	if _mouth < 0.05:
		return
	var k := face.size.x / 256.0
	var c := face.position + Vector2(float(_mouth_at[0]), float(_mouth_at[1])) * k
	var hw := float(_mouth_at[2]) * 0.42 * k * (0.85 + 0.15 * _mouth)
	var hh := (0.6 + _mouth * 2.6) * k
	var pts := PackedVector2Array()
	for i in 14:
		var a := TAU * i / 14.0
		pts.append(c + Vector2(cos(a) * hw, sin(a) * hh + (hh * 0.35 if sin(a) > 0.0 else 0.0)))
	_hud.draw_colored_polygon(pts, Color(0.2, 0.05, 0.06))
	_hud.draw_line(c + Vector2(-hw * 0.7, hh * 1.25), c + Vector2(hw * 0.7, hh * 1.25), Color(0.75, 0.42, 0.38, 0.6), 1.0)


## The step's line as it's shown: in the language that's on, and with the picked flight's name where the line says Taka (the
## recording stays as it is; GitHub issue 35). A line with "flight_name": false names another Taka, and a step's own words
## (the newcomers' welcome) may name a pilot: as written.
func _shown_line() -> String:
	var full := Game.subtitle("%s\n%s" % [_line.get("ja", ""), _line.get("en", "")])
	var own: Dictionary = steps[step] if step >= 0 and step < steps.size() else {}
	if own.has("en") or own.has("ja") or not bool(_line.get("flight_name", true)):
		return full
	var id := String(mission.get("id", Game.mission_id))
	var key := "%s|%s" % [id, Game.flight_callsign]
	if key != _flight_key:  # (looked up once: it reads the mission's file)
		_flight_key = key
		_flight = Radio.flight_for(mission, id) if Radio.flight_pickable(id) else ""
	return Radio.as_flight(full, _flight)


var _flight := ""  # the flight picked on the board (a wings key), "" when the mission has its own
var _flight_key := ""


func _subtitles(r: Rect2) -> void:
	if _line.is_empty() or _boot < BOOT_S:
		return
	var full := _shown_line()
	var span := _type_span
	var n := int(clampf(t / span, 0.0, 1.0) * full.length())
	# The whole line is laid out once (wrapping, each row's height) and typed into that layout: the
	# growing string used to be re-wrapped every frame, and the blinking block cursor (a fallback
	# font's glyph, taller than the text) lifted the row it sat on, so the second row bobbed.
	var para := _sub_layout(full, r.size.x - 24)
	var h := para.get_size().y
	var box := Rect2(r.position.x, minf(r.position.y, HUD.y - 12.0 - (h + 32)), r.size.x, h + 32)  # (a long line grows upwards: it went off the bottom)
	_panel(_hud, box, "", HUD_PANEL)
	_txt(_hud, box.position + Vector2(12, 18), _briefer_name, 13, AMBER)
	var col := Color(0.9, 0.96, 1.0)
	var x0 := box.position.x + 12
	var y := box.position.y + 38 - para.get_line_ascent(0)  # (row 0's baseline where it always was)
	for i in para.get_line_count():
		var rg := para.get_line_range(i)
		var base := y + para.get_line_ascent(i)
		y += para.get_line_size(i).y
		if n < rg.x:
			break
		var part := full.substr(rg.x, mini(n, rg.y) - rg.x).replace("\n", "")
		_hud_text(Vector2(x0, base), part, 17, col)
		if n < full.length() and n <= rg.y and fmod(_clock, 0.3) < 0.18:
			var cx := x0 + Game.font.get_string_size(part, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 1.0
			_hud.draw_rect(Rect2(cx, base - 13.0, 8.0, 15.0), col)
			break


var _sub_para: TextParagraph
var _sub_key := ""


## The briefing subtitle's full layout at this width (built once per line).
func _sub_layout(full: String, w: float) -> TextParagraph:
	var key := "%d|%s" % [int(w), full]
	if _sub_para == null or key != _sub_key:
		_sub_key = key
		_sub_para = TextParagraph.new()
		_sub_para.width = w
		_sub_para.add_string(full, Game.font, 17)
	return _sub_para


func _controls(r: Rect2) -> void:
	_panel(_hud, r, "BRIEFING  作戦説明", HUD_PANEL)
	_buttons["back"] = Rect2(r.position.x + 8, r.position.y + 18, 106, 24)
	_buttons["next"] = Rect2(r.position.x + 122, r.position.y + 18, 106, 24)
	_buttons["skip"] = Rect2(r.position.x + 8, r.position.y + 48, 220, 24)
	for b in [["back", "◀ BACK  (←)"], ["next", "NEXT ▶ (SPACE)"], ["skip", "SKIP BRIEFING  (ESC)"]]:
		var br: Rect2 = _buttons[b[0]]
		_hud.draw_rect(br, Color(CYAN, 0.08))
		_hud.draw_rect(br, CYAN_DIM, false, 1.0)
		_txt(_hud, br.position + Vector2(0, 17), b[1], 12, CYAN, br.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	var ready := false
	if host != null:
		var pre = host.flow.pre_ready if _iso else host.get("_pre_ready")
		ready = pre is Dictionary and bool((pre as Dictionary).get(Net.my_slot, false))
	if not IsoIntro.pending():  # (the intro's briefing leads straight to the sortie: nothing to ready up for)
		_txt(_hud, r.position + Vector2(10, 98), "R  READY TO SORTIE: %s" % ("YES" if ready else "NO"), 13, GREEN if ready else AMBER)
		_txt(_hud, r.position + Vector2(10, 120), "X  CANCEL SORTIE", 13, CYAN_DIM)
	_txt(_hud, r.position + Vector2(10, 140), "STEP %d / %d" % [step + 1, steps.size()], 12, CYAN_DIM)


# --- the map's elements ---

func _prog(e: Dictionary) -> float:
	if int(e["born"]) < step:
		return 1.0
	if _boot < BOOT_S:
		return 0.0
	return clampf((t - float(e.get("delay", 0.0))) / float(e.get("secs", 1.8)), 0.0, 1.0)


func _col(e: Dictionary, def: Color) -> Color:
	var c: Color = COLS.get(String(e.get("col", "")), def)
	if int(e["born"]) < step and not e.get("keep", false):
		c.a *= 0.6
	return c


func _draw_marks() -> void:
	var i := 0
	for e in _elems:
		var k := _prog(e)
		if k <= 0.0:
			i += 1
			continue
		match String(e.get("t", "")):
			"route": _route(e, k)
			"mark": _mark(e, k)
			"beta": _beta(e, k, i)
			"advance": _advance(e, k)
			"laser": _laser(e, k)
			"ally": _ally(e, k)
			"objective": _objective(e, k)
			"note": _note(e, k)
			"area": _area(e, k)
			"bombers": _bombers(e, k)
			"horde": _horde(e, k)
			"est": _est(e, k)
			"sat": _sat(e, k)
		i += 1


func _label(at: Vector2, s: String, col: Color, size := 10) -> void:
	if s == "":
		return
	var w := Game.font.get_string_size(Lang.t(s), HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	_marks.draw_rect(Rect2(at + Vector2(-3, -size + 1), Vector2(w + 6, size + 4)), Color(0, 0.02, 0.04, 0.72))
	_marks.draw_string(Game.font, at, Lang.t(s), HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func _route(e: Dictionary, k: float) -> void:
	var pts := PackedVector2Array()
	for p in e.get("pts", []):
		pts.append(_w2m(_pt(p)))
	if pts.size() < 2:
		return
	var total := 0.0
	for j in pts.size() - 1:
		total += pts[j].distance_to(pts[j + 1])
	var want := total * (1.0 - pow(1.0 - k, 2.0))
	var col := _col(e, AMBER)
	var acc := 0.0
	var tip := pts[0]
	var tip_dir := Vector2.UP
	for j in pts.size() - 1:
		var a := pts[j]
		var b := pts[j + 1]
		var l := a.distance_to(b)
		if acc >= want:
			break
		var f := clampf((want - acc) / maxf(l, 0.001), 0.0, 1.0)
		var bb := a.lerp(b, f)
		if e.get("dashed", false):
			_dashed(a, bb, col, 2.0)
		else:
			_marks.draw_line(a, bb, col, 2.0)
		tip = bb
		tip_dir = (b - a).normalized()
		acc += l
	# Waypoint ticks.
	for j in pts.size():
		if j == 0 or acc >= total * 0.999 or j * 1.0 / (pts.size() - 1) <= k:
			_marks.draw_rect(Rect2(pts[j] - Vector2(3, 3), Vector2(6, 6)), col, false, 1.5)
	if k < 1.0:
		_chevron(tip, tip_dir, col, 7.0)
	elif int(e["born"]) == step or e.get("flight", 0) > 0:
		_chevron(pts[pts.size() - 1], (pts[pts.size() - 1] - pts[pts.size() - 2]).normalized(), col, 6.0)
	# The flight: pips moving along the route while it's the current step's.
	var nf := int(e.get("flight", 0))
	if nf > 0 and k >= 1.0 and int(e["born"]) == step:
		var loop := maxf(total / 70.0, 4.0)
		var head := fmod(t / loop, 1.0) * total
		for q in nf:
			var d := head - q * 9.0
			if d < 0.0:
				continue
			var at := _along(pts, d)
			_marks.draw_circle(at[0], 2.6 if q > 0 else 3.4, Color(1, 0.95, 0.75) if q == 0 else AMBER)
	if String(e.get("label", "")) != "":
		var li := clampi(int(e.get("label_at", (pts.size() - 1) / 2)), 0, pts.size() - 1)
		var lp := pts[li].lerp(pts[mini(li + 1, pts.size() - 1)], 0.5)
		if k >= 0.5:
			_label(lp + Vector2(8, -6), String(e["label"]), col)


func _along(pts: PackedVector2Array, d: float) -> Array:
	for j in pts.size() - 1:
		var l := pts[j].distance_to(pts[j + 1])
		if d <= l:
			return [pts[j].lerp(pts[j + 1], d / maxf(l, 0.001)), (pts[j + 1] - pts[j]).normalized()]
		d -= l
	return [pts[pts.size() - 1], Vector2.UP]


func _chevron(at: Vector2, dir: Vector2, col: Color, s: float) -> void:
	var n := Vector2(-dir.y, dir.x)
	_marks.draw_colored_polygon(PackedVector2Array([at + dir * s, at - dir * s * 0.6 + n * s * 0.7, at - dir * s * 0.2, at - dir * s * 0.6 - n * s * 0.7]), col)


func _dashed(a: Vector2, b: Vector2, col: Color, wdt := 1.5, dash := 8.0) -> void:
	var l := a.distance_to(b)
	var n := maxi(int(l / dash), 1)
	for j in range(0, n, 2):
		_marks.draw_line(a.lerp(b, float(j) / n), a.lerp(b, minf(float(j + 1) / n, 1.0)), col, wdt)


func _blink(k: float) -> bool:
	return k >= 0.4 or fmod(k * 10.0, 1.0) < 0.5


func _mark(e: Dictionary, k: float) -> void:
	if not _blink(k):
		return
	var p := _w2m(_pt(e.get("at", [0, 0])))
	var col := _col(e, CYAN)
	match String(e.get("kind", "cp")):
		"base":
			_marks.draw_rect(Rect2(p - Vector2(9, 9), Vector2(18, 18)), col, false, 2.0)
			_marks.draw_line(p + Vector2(0, -7), p + Vector2(0, 7), col, 2.0)
		"lz":
			_marks.draw_arc(p, 9.0, 0, TAU, 20, col, 2.0)
			_marks.draw_string(Game.font, p + Vector2(-4, 5), "H", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, col)
		"rally":
			_marks.draw_line(p, p + Vector2(0, -18), col, 2.0)
			_marks.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -18), p + Vector2(12, -14), p + Vector2(0, -10)]), col)
		"x":
			_marks.draw_line(p + Vector2(-7, -7), p + Vector2(7, 7), col, 2.0)
			_marks.draw_line(p + Vector2(-7, 7), p + Vector2(7, -7), col, 2.0)
		_:
			_marks.draw_polyline(PackedVector2Array([p + Vector2(0, -8), p + Vector2(8, 0), p + Vector2(0, 8), p + Vector2(-8, 0), p + Vector2(0, -8)]), col, 2.0)
	if int(e["born"]) == step and k < 1.0:
		_marks.draw_arc(p, 8.0 + 30.0 * k, 0, TAU, 28, Color(col, 1.0 - k), 1.5)
	_label(p + Vector2(13 + float(e.get("lx", 0.0)), 4 + float(e.get("ly", 0.0))), String(e.get("label", "")), col)


func _ellipse(c: Vector2, r: Vector2, segs := 36) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for j in segs + 1:
		var a := TAU * j / segs
		pts.append(c + Vector2(cos(a) * r.x, sin(a) * r.y))
	return pts


func _beta(e: Dictionary, k: float, idx: int) -> void:
	var info := _beta_info(e)
	var c: Vector2 = info["c"]
	if e.has("to"):
		c = c.lerp(_pt(e["to"]), k * float(e.get("move", 1.0)))
	var cp := _w2m(c)
	var r := Vector2(_m(info["r"].x), _m(info["r"].y)) * (0.4 + 0.6 * k)
	r = r.max(Vector2(5, 5))
	var col := _col(e, RED)
	var fill := _ellipse(cp, r)
	_marks.draw_colored_polygon(fill, Color(col, 0.16 * col.a))
	_marks.draw_polyline(fill, col, 1.5)
	# The mass: dots crawling inside.
	var n := clampi(int(info["n"]) / 14, 8, 90)
	var rs := idx * 7919 + 13
	for j in n:
		rs = (rs * 1103515245 + 12345) & 0x7fffffff
		var a := float(rs % 6283) / 1000.0
		rs = (rs * 1103515245 + 12345) & 0x7fffffff
		var d := sqrt(float(rs % 1000) / 1000.0)
		var jit := Vector2(sin(_clock * 1.3 + j), cos(_clock * 1.1 + j * 1.7)) * 1.2
		if k < 1.0 and float(j) / n > k:
			continue
		_marks.draw_rect(Rect2(cp + Vector2(cos(a) * r.x, sin(a) * r.y) * d * 0.92 + jit - Vector2(1, 1), Vector2(2, 2)), col)
	var label := String(e.get("label", "BETA ~%s" % _thousands(int(info["n"])) if int(info["n"]) > 0 else "BETA"))
	_label(cp + Vector2(r.x + 6, -r.y * 0.3), label, col)


func _thousands(n: int) -> String:
	var rounded := n if n < 100 else int(roundf(n / 10.0)) * 10
	var s := str(rounded)
	return s if s.length() <= 3 else s.substr(0, s.length() - 3) + "," + s.substr(s.length() - 3)


func _advance(e: Dictionary, k: float) -> void:
	var a := _w2m(_pt(e["from"]))
	var b := _w2m(_pt(e["to"]))
	var col := _col(e, RED)
	var end := a.lerp(b, k)
	_dashed(a, end, Color(col, col.a * 0.6), 2.0, 6.0)
	var dir := (b - a).normalized()
	var l := a.distance_to(end)
	for j in 3:
		var d := fmod(_clock * 40.0 + j * l / 3.0, maxf(l, 1.0))
		_chevron(a + dir * d, dir, col, 7.0)
	_chevron(end, dir, col, 10.0)
	if String(e.get("label", "")) != "" and k > 0.5:
		_label(a.lerp(b, 0.5) + Vector2(10, 0), String(e["label"]), col)


func _laser(e: Dictionary, k: float) -> void:
	var info := _beta_info(e)
	var cp := _w2m(info["c"])
	var col := _col(e, LASER)
	var rings: Array = e.get("rings", [[float(e.get("r", 1000.0)), ""]])
	for j in rings.size():
		var rr := _m(float(rings[j][0])) * clampf(k * 1.3 - j * 0.15, 0.0, 1.0)
		if rr <= 1.0:
			continue
		_marks.draw_arc(cp, rr, 0, TAU, 64, Color(col, col.a * (0.9 - j * 0.15)), 2.0 if j == rings.size() - 1 else 1.4)
		for q in 24:  # ticks outward: a threat ring
			var a := TAU * q / 24.0
			_marks.draw_line(cp + Vector2(cos(a), sin(a)) * rr, cp + Vector2(cos(a), sin(a)) * (rr + 4.0), Color(col, 0.6 * col.a), 1.0)
		var note := String(rings[j][1]) if rings[j].size() > 1 else ""
		if note != "" and k > 0.6:
			_label(cp + Vector2(rr * 0.71 + 4, -rr * 0.71 - 2), note, col, 9)
	var nl := int(info["lasers"])
	for q in nl:
		var a := TAU * q / maxf(nl, 1.0) + _clock * 0.4
		var pr := minf(_m(info["r"].x) * 0.4, 30.0)
		_marks.draw_circle(cp + Vector2(cos(a), sin(a)) * pr, 3.0, LASER if fmod(_clock * 2.0 + q * 0.37, 1.0) < 0.6 else Color(1, 0.85, 0.9))
	if int(e["born"]) == step:
		var ping := fmod(_clock * 0.8, 1.0)
		var outer := _m(float(rings[rings.size() - 1][0]))
		_marks.draw_arc(cp, outer * ping, 0, TAU, 48, Color(col, 0.5 * (1.0 - ping)), 1.0)
	if String(e.get("label", "")) != "" and k > 0.4:
		_label(cp + Vector2(10, 18), String(e["label"]), col)


func _ally(e: Dictionary, k: float) -> void:
	if not _blink(k):
		return
	var p := _w2m(_pt(e.get("at", [0, 0])))
	var col := _col(e, ALLY)
	if String(e.get("kind", "flight")) == "armour":
		_marks.draw_rect(Rect2(p - Vector2(9, 6), Vector2(18, 12)), col, false, 2.0)
		_marks.draw_arc(p, 3.5, 0, TAU, 10, col, 1.5)
	else:
		_marks.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -8), p + Vector2(7, 6), p + Vector2(-7, 6)]), Color(col, 0.35 * col.a))
		_marks.draw_polyline(PackedVector2Array([p + Vector2(0, -8), p + Vector2(7, 6), p + Vector2(-7, 6), p + Vector2(0, -8)]), col, 1.5)
	_label(p + Vector2(12 + float(e.get("lx", 0.0)), 4 + float(e.get("ly", 0.0))), String(e.get("label", "")), col)


func _objective(e: Dictionary, k: float) -> void:
	var c := _w2m(_beta_info(e)["c"] if (e.has("nest") or e.has("formation")) else _pt(e.get("at", [0, 0])))
	var r := maxf(_m(float(e.get("r", 400.0))), 12.0) * (2.0 - k) * (1.0 + 0.05 * sin(_clock * 6.0))
	var col := _col(e, AMBER)
	var s := r * 0.35
	for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var p: Vector2 = c + corner * r
		_marks.draw_line(p, p - Vector2(corner.x * s, 0), col, 2.0)
		_marks.draw_line(p, p - Vector2(0, corner.y * s), col, 2.0)
	_label(c + Vector2(-r, -r - 6), String(e.get("label", "OBJECTIVE")), col, 11)


func _note(e: Dictionary, k: float) -> void:
	var p := _w2m(_pt(e.get("at", [0, 0])))
	var off := Vector2(float(e.get("dx", 30.0)), float(e.get("dy", -24.0)))
	var col := _col(e, AMBER)
	var text := String(e.get("text", ""))
	var lines := text.split("\n")
	var shown := int(k * text.length())
	_marks.draw_line(p, p + off, Color(col, 0.7 * col.a), 1.0)
	_marks.draw_circle(p, 2.5, col)
	var y := 0.0
	var used := 0
	for ln in lines:
		var part: String = ln.substr(0, clampi(shown - used, 0, ln.length()))
		used += ln.length() + 1
		_label(p + off + Vector2(4, y), part, col, int(e.get("size", 10)))
		y += float(e.get("size", 10)) + 4.0


func _area(e: Dictionary, k: float) -> void:
	var p := _w2m(_pt(e.get("at", [0, 0])))
	var r := _m(float(e.get("r", 500.0))) * k
	var col := _col(e, CYAN)
	var segs := 40
	for j in range(0, segs, 2):
		_marks.draw_arc(p, r, TAU * j / segs + _clock * 0.1, TAU * (j + 1) / segs + _clock * 0.1, 3, col, 1.5)
	if k > 0.6:
		_label(p + Vector2(r * 0.7 + 4, r * 0.7 + 10), String(e.get("label", "")), col)


func _bombers(e: Dictionary, k: float) -> void:
	var a := _w2m(_pt(e["from"]))
	var b := _w2m(_pt(e["to"]))
	var dir := (b - a).normalized()
	var n := Vector2(-dir.y, dir.x)
	var col := _col(e, ALLY)
	_dashed(a, b, Color(col, 0.35), 1.0, 10.0)
	for j in 3:
		var f := fmod(_clock * 0.18 + j * 0.12, 1.0)
		var p := a.lerp(b, f) + n * (j - 1) * 14.0
		_marks.draw_colored_polygon(PackedVector2Array([p + dir * 9.0, p - dir * 6.0 + n * 8.0, p - dir * 3.0, p - dir * 6.0 - n * 8.0]), col)
	if String(e.get("label", "")) != "" and k > 0.5:
		_label(a.lerp(b, 0.3) + n * 26.0, String(e["label"]), col)


# --- LASERJAGD: HORDE's pieces: the wall, the estimate, the satellite passes (the Developer 2026-12-01) ---

## Everything the briefing will need, asked for before it's needed: every step's voice (loaded in the background,
## picked up by _go) and, with a "sat" step, the recon photo's grain and vignette (generated by the engine off the
## main thread, ready long before that step).
func _preload() -> void:
	var sat := false
	for st in steps:
		var ln := String((st as Dictionary).get("line", ""))
		var paths: Array = ["res://audio/briefing/%s.wav" % ln] if ln != "" else []
		paths.append_array((st as Dictionary).get("clips", []))
		for path in paths:
			if ResourceLoader.exists(String(path)) and ResourceLoader.load_threaded_get_status(String(path)) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
				ResourceLoader.load_threaded_request(String(path))
		for e in (st as Dictionary).get("do", []):
			if e is Dictionary and String(e.get("t", "")) == "sat":
				sat = true
				_sat_shots(e, SAT_SIZE)  # (its passes worked out now: 5.8 ms on the step itself, 2026-12-01)
	if sat:
		_sat_textures()


const SAT_SIZE := Vector2(150, 108)  # the recon photo inset (px on the projector map)
## A preloaded stream (asked for in _preload), else loaded now.
func _fetch(path: String) -> AudioStream:
	if ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		return ResourceLoader.load_threaded_get(path) as AudioStream
	return load(path) as AudioStream


var _wall_forms: Array = []  # [{c, r, n, lasers}] the awake wave (cached on first use)
var _sat_grain: NoiseTexture2D
var _sat_vig: GradientTexture2D
var _sat_cache := {}  # "sat" element id -> {box: Rect2 (world), shots: [[PackedVector2Array specks, PackedVector3Array blobs], ...]}


func _awake_forms() -> Array:
	if not _wall_forms.is_empty():
		return _wall_forms
	for fm in mission.get("formations", []):
		if bool(fm.get("asleep", false)) or int(fm.get("count", 0)) <= 0 or not (fm.has("z") and (fm.has("wx") or fm.has("x"))):
			continue
		_wall_forms.append({"c": _form_centre(fm), "r": Vector2(float(fm.get("rx", 200.0)), float(fm.get("rz", 200.0))),
			"n": int(fm.get("count", 0)), "lasers": int(fm.get("lasers", 0))})
	return _wall_forms


func _forms_box(forms: Array) -> Rect2:
	var r := Rect2()
	for j in forms.size():
		var f: Dictionary = forms[j]
		var b := Rect2(f["c"] - f["r"], f["r"] * 2.0)
		r = b if j == 0 else r.merge(b)
	return r


## A seeded number in [0, 1) (the same picture every frame and on every machine: the mission's seed).
func _rnd(i: int) -> float:
	var h := hash("%d:%d" % [int(mission.get("seed", 0)), i])
	return float(posmod(h, 100000)) / 100000.0


func _horde(e: Dictionary, k: float) -> void:
	var forms := _awake_forms()
	if forms.is_empty():
		return
	var col := _col(e, RED)
	var box := _forms_box(forms)
	var shift := Vector2.ZERO
	if e.has("to"):
		var to := _pt(e["to"])
		shift = (to - box.get_center()).normalized() * minf(box.get_center().distance_to(to) * float(e.get("move", 0.08)), 900.0) * k
	var total := 0
	var seedi := 0
	for f in forms:
		total += int(f["n"])
		var cp := _w2m(f["c"] + shift)
		var r := Vector2(_m(f["r"].x), _m(f["r"].y)) * (0.5 + 0.5 * k)
		r = r.max(Vector2(3, 3))
		_marks.draw_colored_polygon(_ellipse(cp, r, 18), Color(col, 0.07 * col.a))
		var n := clampi(int(f["n"]) / 9, 3, 40)
		for j in n:
			seedi += 1
			if float(j) / n > k:
				break
			var a := _rnd(seedi * 2) * TAU
			var d := sqrt(_rnd(seedi * 2 + 1))
			var jit := Vector2(sin(_clock * 1.1 + seedi), cos(_clock * 0.9 + seedi * 1.3)) * 0.8
			_marks.draw_rect(Rect2(cp + Vector2(cos(a) * r.x, sin(a) * r.y) * d + jit - Vector2(1, 1), Vector2(2, 2)), col)
	if k > 0.5:
		var lp := _w2m(Vector2(box.end.x, box.position.y + box.size.y * 0.3) + shift)
		_label(lp + Vector2(8, 0), String(e.get("label", "BETA ~%s" % _thousands(total))), col)


func _est(e: Dictionary, k: float) -> void:
	var las := _awake_forms().filter(func(f): return int(f["lasers"]) > 0)
	if las.is_empty():
		return
	var col := _col(e, LASER)
	# The band: round everything with Laser-class in it, loose (inflated, off its true centre a little).
	var box := _forms_box(las).grow(320.0)
	box.position += Vector2(_rnd(901) - 0.5, _rnd(902) - 0.5) * 360.0
	var c := _w2m(box.get_center())
	var r := Vector2(_m(box.size.x * 0.56), _m(box.size.y * 0.56)) * minf(k * 1.4, 1.0)
	var ring := _ellipse(c, r, 48)
	_marks.draw_colored_polygon(ring, Color(col, 0.08 * col.a))
	for j in range(0, ring.size() - 1, 2):
		_marks.draw_line(ring[j], ring[j + 1], Color(col, 0.85 * col.a), 1.5)
	# The contacts: "?" near the clusters (the bigger Laser-class groups), never on them.
	var q := 0
	for f in las:
		if int(f["lasers"]) < 3:
			continue
		q += 1
		if float(q) * 0.18 > k:
			break
		var off := Vector2(cos(_rnd(910 + q) * TAU), sin(_rnd(910 + q) * TAU)) * (250.0 + 300.0 * _rnd(930 + q))
		var p := _w2m(f["c"] + off)
		if fmod(_clock * 1.3 + q * 0.29, 1.0) < 0.75:
			_marks.draw_arc(p, 6.0, 0, TAU, 16, col, 1.2)
			_txt(_marks, p + Vector2(-3, 4), "?", 10, col)
	if k > 0.6:
		_label(c + Vector2(r.x * 0.75 + 6, -r.y * 0.6), String(e.get("label", "LASER-CLASS (EST.)")), col)


func _sat_textures() -> void:
	if _sat_grain != null:
		return
	var nz := FastNoiseLite.new()
	nz.noise_type = FastNoiseLite.TYPE_VALUE
	nz.frequency = 0.45
	nz.seed = int(mission.get("seed", 0))
	_sat_grain = NoiseTexture2D.new()
	_sat_grain.width = 192
	_sat_grain.height = 144
	_sat_grain.noise = nz
	var g := Gradient.new()
	g.set_color(0, Color(0, 0, 0, 0))
	g.set_color(1, Color(0, 0, 0, 0.85))
	g.add_point(0.55, Color(0, 0, 0, 0.1))
	_sat_vig = GradientTexture2D.new()
	_sat_vig.gradient = g
	_sat_vig.fill = GradientTexture2D.FILL_RADIAL
	_sat_vig.fill_from = Vector2(0.5, 0.5)
	_sat_vig.fill_to = Vector2(1.05, 1.05)
	_sat_vig.width = 96
	_sat_vig.height = 72


## The inset's pictures, worked out once: the awake wave's area (world), and per pass the specks (BETA) and the
## blobs (where they're thick: x, y, radius) in the inset's own pixels. Earlier passes: the wave further back.
func _sat_shots(e: Dictionary, size: Vector2) -> Dictionary:
	var id := String(e.get("id", "sat"))
	if _sat_cache.has(id):
		return _sat_cache[id]
	var forms := _awake_forms()
	var box := _forms_box(forms).grow(500.0)
	var asp := size.x / size.y
	if box.size.x / box.size.y < asp:
		var gx := (box.size.y * asp - box.size.x) * 0.5
		box = box.grow_individual(gx, 0, gx, 0)
	else:
		var gy := (box.size.x / asp - box.size.y) * 0.5
		box = box.grow_individual(0, gy, 0, gy)
	var dir := Vector2(0, 1)
	if e.has("to"):
		dir = (_pt(e["to"]) - box.get_center()).normalized()
	var frames := int(e.get("frames", 3))
	var shots: Array = []
	var si := 5000
	for fi in frames:
		var back := dir * -280.0 * float(frames - 1 - fi)  # (the first pass: the wave a little further back)
		var specks := PackedVector2Array()
		var blobs := PackedVector3Array()
		for f in forms:
			var n := clampi(int(f["n"]) / 2, 6, 90)
			for j in n:
				si += 1
				var a := _rnd(si * 3) * TAU
				var d := sqrt(_rnd(si * 3 + 1))
				var w: Vector2 = f["c"] + back + Vector2(cos(a) * f["r"].x, sin(a) * f["r"].y) * d * 1.1
				specks.append((w - box.position) / box.size * size)
			var bc: Vector2 = (f["c"] + back - box.position) / box.size * size
			blobs.append(Vector3(bc.x, bc.y, maxf(maxf(f["r"].x, f["r"].y) / box.size.x * size.x * 0.9, 4.0)))
		shots.append([specks, blobs])
	var out := {"box": box, "shots": shots}
	_sat_cache[id] = out
	return out


func _sat(e: Dictionary, k: float) -> void:
	if _awake_forms().is_empty():
		return
	_sat_textures()
	var size := SAT_SIZE
	var slide := clampf(k * 1.6, 0.0, 1.0)
	var at := Vector2(MAP.size.x - size.x - 8 + (1.0 - slide) * (size.x + 12), 10)
	var rect := Rect2(at, size)
	var sh := _sat_shots(e, size)
	var shots: Array = sh["shots"]
	var every := float(e.get("every", 2.4))
	var tt := maxf(t - float(e.get("delay", 0.0)), 0.0) if int(e["born"]) == step else 99.0
	var fi := mini(int(tt / every), shots.size() - 1)
	var since := tt - fi * every
	# On the map: the area the passes cover (dashed).
	var wb: Rect2 = sh["box"]
	var a := _w2m(wb.position)
	var b := _w2m(wb.end)
	var col := Color(0.85, 0.9, 0.85, 0.55 * slide)
	for pq in [[a, Vector2(b.x, a.y)], [Vector2(b.x, a.y), b], [b, Vector2(a.x, b.y)], [Vector2(a.x, b.y), a]]:
		_dashed(pq[0], pq[1], col, 1.0, 5.0)
	# The photo: grey ground, the grain, the wave as dark smudges and specks, scanlines, the vignette.
	_marks.draw_rect(rect.grow(2), Color(0.02, 0.03, 0.03))
	_marks.draw_rect(rect, Color(0.52, 0.53, 0.5))
	if _sat_grain != null:
		var go := Vector2(float(int(_clock * 9.0) * 37 % 40), float(int(_clock * 9.0) * 23 % 30))
		_marks.draw_texture_rect_region(_sat_grain, rect, Rect2(go, size), Color(1, 1, 1, 0.35))
	var shot: Array = shots[fi]
	for bl in (shot[1] as PackedVector3Array):
		_marks.draw_circle(rect.position + Vector2(bl.x, bl.y), bl.z, Color(0.1, 0.1, 0.09, 0.3))
		_marks.draw_circle(rect.position + Vector2(bl.x, bl.y), bl.z * 0.6, Color(0.08, 0.08, 0.07, 0.35))
	for sp in (shot[0] as PackedVector2Array):
		if sp.x >= 0.0 and sp.y >= 0.0 and sp.x < size.x - 2.0 and sp.y < size.y - 2.0:
			_marks.draw_rect(Rect2(rect.position + sp, Vector2(2, 2)), Color(0.05, 0.05, 0.04, 0.9))
	for y in range(0, int(size.y), 3):
		_marks.draw_line(rect.position + Vector2(0, y), rect.position + Vector2(size.x, y), Color(0, 0, 0, 0.14), 1.0)
	if _sat_vig != null:
		_marks.draw_texture_rect(_sat_vig, rect, false)
	if since < 0.18:  # (the next pass coming in: a burst of static)
		_marks.draw_rect(rect, Color(0.8, 0.85, 0.8, 0.5 * (1.0 - since / 0.18)))
	# The frame: corner ticks, the reticle, the stamp.
	var ink := Color(0.9, 0.95, 0.88, slide)
	for corner in [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]:
		var sx := 1.0 if corner.x == rect.position.x else -1.0
		var sy := 1.0 if corner.y == rect.position.y else -1.0
		_marks.draw_line(corner, corner + Vector2(8 * sx, 0), ink, 1.5)
		_marks.draw_line(corner, corner + Vector2(0, 8 * sy), ink, 1.5)
	var mid := rect.get_center()
	_marks.draw_line(mid + Vector2(-6, 0), mid + Vector2(-2, 0), ink, 1.0)
	_marks.draw_line(mid + Vector2(2, 0), mid + Vector2(6, 0), ink, 1.0)
	_marks.draw_line(mid + Vector2(0, -6), mid + Vector2(0, -2), ink, 1.0)
	_marks.draw_line(mid + Vector2(0, 2), mid + Vector2(0, 6), ink, 1.0)
	_label(rect.position + Vector2(3, size.y - 4), "SAT PASS %d/%d  0%d:%02d  RES LOW" % [fi + 1, shots.size(), 4 + fi, int(_rnd(950 + fi) * 59)], ink, 8)
	_label(rect.position + Vector2(3, 10), String(e.get("label", "RECON: SATELLITE")), Color(AMBER, slide), 8)


# --- test: --briefing-test=<mission>:<dir> (lounge.gd runs these steps) ---

## In the lounge: the room before the sortie (the briefer behind the lectern), primed, seated,
## the briefing with a shot per step, one step back, skip, the zoom back out, phase "launch".
static func test_steps(L: Node, arg: String) -> Array:
	var id := arg.get_slice(":", 0)
	var dir := arg.substr(id.length() + 1)
	var welcome := id.ends_with("+welcome")  # <mission>+welcome: a newcomer waiting, Kurenai's welcome first
	id = id.trim_suffix("+welcome")
	var t := [0.0]
	var s := []
	var at := func(dt: float, f: Callable): t[0] += dt; s.append([t[0], f])
	var shot := func(name: String):
		if DisplayServer.get_name() == "headless" or dir == "-":  # ("-": no shots: a windowed run timing the frames, --framelog)
			LogBatch.out("shot %s (headless: none)" % name)
			return
		DirAccess.make_dir_recursive_absolute(dir)
		L.get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [dir, id, name])
		print("shot ", name)
	if not FileAccess.file_exists("res://data/missions/%s.json" % id):  # (a typo used to run on as a broken briefing)
		var ids := []
		for f in DirAccess.get_files_at("res://data/missions"):
			if f.ends_with(".json"):
				ids.append(f.get_basename())
		at.call(0.1, func():
			push_error("--briefing-test: no mission '%s' (data/missions/%s.json)" % [id, id])
			LogBatch.out("BRIEFING TEST %s: FAIL (no such mission; the mission ids are: %s)" % [id, ", ".join(ids)])
			L.get_tree().quit(1))
		return s
	var m: Dictionary = L._load_mission(id)
	if SortieGen.is_template(m):
		m = SortieGen.load_mission(id)  # (a modular sortie: the briefing of the roll it will be primed with)
	var n: int = (m.get("briefing", []) as Array).size()
	var nn := [n]  # the screen's steps (the welcome's pre-steps too: counted once it's open)
	at.call(0.6, func():
		Pilots.create("SAKURA", "BLOSSOM", Chibi.default_look())
		L._close_panel(); L._enter()
		L._pick_mission(id)
		L._go_area("briefing", Vector2(690, 600)))
	at.call(1.5, func(): shot.call("room_before"))
	if welcome:
		at.call(0.1, func():
			var g := PilotGen.generated()
			if not g.is_empty():
				g[0]["new"] = true  # (test saves: Pilots._testing)
			LogBatch.out("BRIEFING welcome: newcomers %d" % PilotGen.newcomers().size()))
	at.call(0.2, func(): L._host_prime(true))
	at.call(14.0 if m.has("lounge_cast") else 22.0, func():  # the flight files in and sits (a mission with Hotaru Flight)
		var seat := 1  # (a free chair, as E offers them: not one of Hotaru Flight's)
		for i in L.MAPS["briefing"]["seats"].size():
			if L._seat_taken(seat) and not L._seat_taken(i):
				seat = i
		L._go_area("briefing", L.MAPS["briefing"]["seats"][seat][0]); L._sit(seat)
		var crowd: Array = L.brief_crowding()
		LogBatch.out("BRIEFING room crowding: %s" % ("none" if crowd.is_empty() else str(crowd)))
		if not crowd.is_empty():
			LogBatch.out("BRIEFING TEST %s: FAIL (people on top of each other: %s)" % [id, str(crowd)])
		shot.call("room_primed"))
	at.call(0.5, func(): L._set_ready(true))
	at.call(2.0, func():
		var b = L.get("_screen")
		LogBatch.out("BRIEFING phase %s screen %s" % [L.phase, b != null])
		if b == null:
			L._set_phase("briefing")  # (the captain wasn't at the podium yet)
			b = L.get("_screen")
		if b:
			nn[0] = b.steps.size())
	at.call(0.6, func():
		shot.call("00_boot")
		var b = L.get("_screen")
		var g: LoungeGuest = L.guest
		if welcome and b and g.spr != null and b.steps[b.step].has("cards"):  # the welcome: the captain speaks, aside; the guest at the podium, silent
			var who: ChibiSprite = b._briefer_sprite()
			LogBatch.out("BRIEFER (welcome) %s: figure %s talking %s, captain at %s, guest %s talking %s" % [b._briefer_name,
				"captain" if who == L.officer else "other", who.chibi.talking, L.captain.pos, g.mode, g.spr.chibi.talking])
			L.set_meta("welcome_ok", who == L.officer and not g.spr.chibi.talking and g.mode == "podium" and L.captain.pos == LoungeCast.KURENAI_SPOT))
	for i in n + (3 if welcome else 0):
		at.call(3.4, func():
			var b = L.get("_screen")
			if i >= nn[0]:  # (spare slots: hold the last step up for the back check)
				if b:
					b._go(b.step, false)
				return
			if b == null:
				LogBatch.out("BRIEFING step %d: no screen" % (i + 1))
				return
			LogBatch.out("BRIEFING step %d/%d: %s  span %.0f  elems %d  dur %.1f  talking %s" % [i + 1, nn[0], b.steps[i].get("line", "-"), b._cam_span, b._elems.size(), b.dur, b._speaking()])
			# Who stands at the podium and talks (a guest briefer: his own figure, behind the lectern).
			var who: ChibiSprite = b._briefer_sprite()
			var g: LoungeGuest = L.guest
			var gs := ("guest %s %s at %s talking %s" % [g.id, g.mode, g.pos, g.spr.chibi.talking]) if g.spr != null else "no guest"
			LogBatch.out("BRIEFER (screen step %d) %s (%s): figure %s at %s talking %s  |  %s  |  captain at %s talking %s" % [b.step + 1, b._briefer_name, b._portrait_id,
				"guest" if g.spr != null and who == g.spr else ("captain" if who == L.officer else "cast"), who.position if who else Vector2.ZERO,
				who.chibi.talking if who else false, gs, L.captain.pos, L.officer.chibi.talking])
			if g.spr != null and who == g.spr and g.mode == "podium" and who.position.distance_to(LoungeCaptain.PODIUM) < 1.0 and who.visible:
				L.set_meta("guest_at_podium", true)
			if who and who.chibi.talking and g.spr != null and who == g.spr:
				L.set_meta("guest_talked", true)
			shot.call("%02d" % (i + 1))
			if i < nn[0] - 1 and b.step <= i:  # (not if its own clock already moved it on)
				b.next()
			elif welcome and b.step == nn[0] - 1:
				b._go(b.step, false))  # (the last step held up through the spare slots, for the back check)
	at.call(0.1, func():
		var b = L.get("_screen")
		if b:
			b.back())
	at.call(1.0, func(): shot.call("back"))
	at.call(0.1, func():
		var b = L.get("_screen")
		var back_ok: bool = b != null and b.step == nn[0] - 2
		if b:
			b.skip_all()
		LogBatch.out("BRIEFING back ok %s" % back_ok)
		L.set_meta("brief_back_ok", back_ok))
	at.call(1.5, func():
		shot.call("after")
		var ok: bool = L.get_meta("brief_back_ok", false) and L.phase == "launch" and L.get("_screen") == null
		if LoungeGuest.guest_of(m) != "":  # a guest briefer: his own figure at the podium, talking, the captain aside
			var aside: bool = L.captain.pos == LoungeCast.KURENAI_SPOT
			LogBatch.out("BRIEFING guest %s: at podium %s talked %s captain aside %s" % [LoungeGuest.guest_of(m), L.get_meta("guest_at_podium", false),
				L.get_meta("guest_talked", false), aside])
			ok = ok and L.get_meta("guest_at_podium", false) and L.get_meta("guest_talked", false) and aside
			if welcome:
				LogBatch.out("BRIEFING welcome by the captain, guest silent at the podium: %s" % L.get_meta("welcome_ok", false))
				ok = ok and L.get_meta("welcome_ok", false)
		LogBatch.out("BRIEFING TEST %s: %s (steps %d, phase %s, zoom %s)" % [id, "PASS" if ok else "FAIL", nn[0], L.phase, L.cam.zoom])
		L.get_tree().quit(0 if ok else 1))
	return s
