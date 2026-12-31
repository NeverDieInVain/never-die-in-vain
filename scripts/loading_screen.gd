class_name LoadingScreen
extends CanvasLayer
## The mission's loading screen (the Developer 2026-10-18): one of the loading pictures
## (assets/loading/, never the same twice in a row), the mission's name, a rotating gameplay tip, a
## progress bar driven by main.gd's real build steps, and the fan-game line.
## The pictures are TSFs photographed in the game and filtered to match the title screen (the Developer 2026-12-12: "generic TSF
## images in various settings (from the game then filtered) like for title screen"): tools/loading_art/shoot.sh, then filter.py.
##
## How it draws while a mission builds: the lounge / menu put it up and let one frame draw before
## they change scene (LoadingScreen.go), so it's on screen while main.tscn loads. main._ready then
## awaits step() between its big build stages (props, defences, the ground detail...): each step
## lets exactly one frame draw (the bar moves) and carries on. While it's up main.gd is
## PROCESS_MODE_DISABLED and the multiplayer isn't polled, so nothing runs on a half-built mission
## and no network message arrives before its handler is connected: the same as the old blocking
## load, only with frames drawn in between.
##
## Headless and automated runs (Game.automated(): tests) never show it: step() then returns at once
## and main._ready runs straight through, as before. --loadscreen forces it on in an automated
## windowed run (stills, timing); --loadscreen=off turns it off.
## Every load prints one line: LOAD <mission>: build <ms> (the steps), frames waited <ms>.

const ART := ["res://assets/loading/dusk_street.jpg", "res://assets/loading/dusk_shore.jpg", "res://assets/loading/storm.jpg",
	"res://assets/loading/open_country.jpg", "res://assets/loading/carrier_night.jpg", "res://assets/loading/sea_wall.jpg",
	"res://assets/loading/hangar_four.jpg"]

const TIPS := [
	"Stay low. Above the laser ceiling a Laser-class group sees you from kilometres away, and the first beam is usually the last.",
	"NOE flight (Ctrl) hugs the ground under the laser ceiling. X turns on terrain follow, so the hills do the work.",
	"Jump mode is fast but loose; hovering is safe but drinks propellant; walking saves fuel and leaves you exposed. Pick one every minute.",
	"Space Space: jump mode. Let go of the keys and the TSF holds where it is, but the jump units are still burning.",
	"Hold Shift to boost. It heats the jump units, so don't hold it all the way to the target.",
	"T deploys the shoulder pintles: rifles and pintle guns then fire together. 2 arms or safes the pintles.",
	"The 57 mm pylon autocannon fires armour-piercing slugs. Save it for the Tank-class swarm's big brothers.",
	"G switches the Type-87 to its 120 mm barrel: one slug kills anything it hits, even a Destroyer-class head on. Six a gun; only resupply refills them.",
	"R reloads the emptier rifle. Rounds left in the old magazine are lost, so don't reload out of habit.",
	"5 draws the Type-79 from its pylon. Both hands must be empty first: H + click holsters a rifle.",
	"Q+E pressed together spins the TSF a full turn and throws off clinging BETA. Q+D or A+E pivots 180.",
	"Y drops chaff: a cloud that stops laser beams for about a minute. You only carry one load.",
	"Hold Tab for the tactical map. Laser-class groups are what kill wings; know where they are.",
	"Z steps the optics through x5, x10 and x20. Spot them before they spot you.",
	"F locks you into formation on a friendly TSF. Hold any movement key to break away.",
	"Something broke? Press Delete, type what happened and send the saved note. Every report helps.",
	"Enter opens the datalink chat. F2 shows ping and packet loss in a co-op wing.",
	"Self-destruct is K, then K again. I aborts it while it counts down. Some days it's the only choice left.",
	"If a wingmate falls, L replays how they went out, from the flight recorder.",
	"F1 shows every control in the cockpit, any time.",
]

const LAST_FILE := "user://loading_last.txt"  # the illustration shown last (one number)
const HateMode := preload("res://scripts/hate_mode.gd")
const TIP_EVERY := 6.0  # (s) a new tip
const EGGS := "res://data/easter_egg_tips.json"  # the easter egg tips, HATE MODE or not (mods patch in their own)
const EGG_ODDS := 1000  # one tip in this many is an easter egg, then any of them alike
const EGG_HEADING_MAX := 60  # (characters: a longer one from a mod is cut)
const EGG_TEXT_MAX := 200
const ACCENT := Color(0.45, 0.85, 1.0)
const FADE := 0.45  # (s) the fade out once the mission draws
const HOLD_FRAMES := 6  # mission frames under the screen before it fades (the pipeline warm-up's first frames)

static var _cur: LoadingScreen
static var dark_next := false  # the next one is only black: the simulator pod's hatch shut, the screens about to boot (no art, tip or bar)
static var _last_art := -1
static var _t0 := 0  # (usec) the build's start (main._ready)
static var _lap_t := 0
static var _wait_us := 0
static var _laps: PackedStringArray = []
static var _lap_label := ""
static var _title := ""
static var _subs: PackedStringArray = []  # (sub(): the parts of a stage, for the LOAD DETAIL line)
static var _sub_t := 0

var _art: TextureRect
var _name: Label
var _tip: Label
var _heading: Label  # over the tip
var _usual_heading := ""
var _eggs: Array = []  # EGGS' tips that have a text
var _step: Label
var _bar_fill: ColorRect
var _bar_back: ColorRect
var _spin: Control
var _frac := 0.0
var _tip_i := 0
var _hate_order: Array = []  # HATE MODE: HateMode.COMMENTS in this screen's order; empty: the usual tips
var _tip_at := 0  # (msec) the tip went up (wall clock: the load's frames are seconds apart)
var _closing := false
var homeward := false  # put up by home(): the way back from a sortie
var _close_frames := 0
var _frames := 0


## Whether this run shows the screen (not headless; not a test unless --loadscreen).
static func enabled() -> bool:
	if DisplayServer.get_name() == "headless":
		return "--loadscreen=headless" in OS.get_cmdline_user_args()  # (tests: what waits for it, VrFront's hand-over)
	var args := OS.get_cmdline_user_args()
	if "--loadscreen=off" in args:
		return false
	return "--loadscreen" in args or not Game.automated()


static func active() -> bool:
	return _cur != null and is_instance_valid(_cur) and not _cur._closing


## On screen at all (fading out included: the mission's first frames, its warm-up, are drawn under it).
static func showing() -> bool:
	return _cur != null and is_instance_valid(_cur)


## Between the slow parts of a stage: a frame drawn if the last was BREATHE_MS or more ago (the spinner keeps
## turning, the tip changes, the link's serviced: a stage was one frozen frame of up to seconds), the bar
## and its label left as they are. Counted as frames waited. Without the screen it returns at once.
const BREATHE_MS := 120
static var _last_draw_us := 0


static func breathe() -> void:
	Net.service_link()
	if not active() or Time.get_ticks_usec() - _last_draw_us < BREATHE_MS * 1000:
		return
	var t := Time.get_ticks_usec()
	await RenderingServer.frame_post_draw
	_beat += 1
	_last_draw_us = Time.get_ticks_usec()
	_wait_us += _last_draw_us - t
	_sub_t += _last_draw_us - t
	_lap_t += _last_draw_us - t


## The mission's name for the screen: data/missions/<id>.json's "name".
static func mission_title(id: String) -> String:
	var path := "res://data/missions/%s.json" % id
	if FileAccess.file_exists(path):
		var d = Mods.read_json(path)
		if d is Dictionary and String(d.get("name", "")) != "":
			return String(d["name"])
	return id.to_upper().replace("_", " ")


## Put the screen up (or retitle the one that's up). Returns true when it's showing.
static func begin(title: String) -> bool:
	_title = title
	if active():
		_cur._name.text = title
		return true
	if not enabled():
		return false
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return false
	_cur = LoadingScreen.new()
	LogBatch.direct = true  # (its lines printed at once while it's up: a freeze under it loses none)
	tree.root.add_child(_cur)
	_cur._name.text = title
	return true


## Leave for `scene` behind the loading screen: up first, one frame drawn, then the change.
static func go(tree: SceneTree, scene: String, title: String) -> void:
	Crash.note_doing("starting %s" % title)
	if begin(title):
		await RenderingServer.frame_post_draw
		await VrFront.shown()  # (in the headset too, a frame or two behind; nothing on a monitor)
		Crash.note_doing("starting %s, the loading screen up" % title)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--loadfail="):  # tests: this scene in the mission's place (one that can't load)
			scene = a.substr(11)
	var packed := _loadable(scene)
	if packed != null and tree.change_scene_to_packed(packed) == OK:
		return
	_load_failed(tree, scene, title)


const MENU := "res://menu.tscn"
static var failed := ""  # the title of a mission that wouldn't load: the main menu says so, once


## The scene, or null if it can't run. A scene whose own script doesn't parse still loads and changes over as a bare
## node with no script, so nothing ever took this screen down (2026-12-22, SADO ISLAND: main.gd edited while the game was open).
static func _loadable(scene: String) -> PackedScene:
	var packed := load(scene) as PackedScene
	if packed == null or not packed.can_instantiate():
		return null
	var st := packed.get_state()
	for i in st.get_node_property_count(0):
		if st.get_node_property_name(0, i) == &"script":
			var s := st.get_node_property_value(0, i) as Script
			if s == null or not s.can_instantiate():
				return null
	return packed


## A BUILD THAT DIED PARTWAY: a script error in main._ready stops it for good, and finish() never comes. Every wait in the
## build is for one drawn frame, so a live build is back (_beat) by the next one, however slow the PC: many frames drawn
## with no sign of it mean it's gone. Drawn frames, not _process: a minimised window draws none, and the build waits too.
const DEAD_FRAMES := 60
const DEAD_MS := 3000
static var _beat := 0
var _beat_seen := -1
var _beat_ms := 0
var _beat_frames := 0
signal _nothing
static var _broke := false
static var _never: Signal:
	get:
		return _cur._nothing


func _ready() -> void:
	RenderingServer.frame_post_draw.connect(_watch_build)


func _watch_build() -> void:
	if _closing or homeward or not is_inside_tree():
		return
	var cs := get_tree().current_scene
	if cs == null or not _is_mission(cs) or _beat != _beat_seen:
		_beat_seen = _beat
		_beat_ms = Time.get_ticks_msec()
		_beat_frames = 0
		return
	_beat_frames += 1
	if _beat_frames < DEAD_FRAMES or Time.get_ticks_msec() - _beat_ms < DEAD_MS:
		return
	homeward = true  # (once: and nothing here waits for a build any more)
	push_error("LOAD STOPPED at '%s'" % _step.text)
	_load_failed(get_tree(), cs.scene_file_path, _title)


static func _is_mission(cs: Node) -> bool:
	return cs.scene_file_path.ends_with("main.tscn") or cs.scene_file_path == "res://custom_mission.tscn"


## Back to the main menu, which says what wouldn't load (Menu._add_notices). The screen closes itself there (_process).
static func _load_failed(tree: SceneTree, scene: String, title: String) -> void:
	push_error("LOAD FAILED %s: %s can't run, back to the main menu" % [title, scene])
	Crash.note_doing("back to the main menu: %s wouldn't load" % title)
	failed = title
	Net.leave()  # (the menu does too: here first, so no message reaches the half-built mission)
	tree.multiplayer_poll = true  # (main._ready turns it off while it builds: left off, no hosting or joining after this)
	Game.debug_flight = false  # (a test flight or an operation: the next sortie counts again, as after main._return_to_base)
	if Game.has_meta("custom_battle"):
		Game.remove_meta("custom_battle")
	var menu := _loadable(MENU)
	if menu != null and tree.change_scene_to_packed(menu) == OK:
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if active():  # (the menu won't load either: say it here)
		_cur._step.text = "COULDN'T LOAD. CLOSE THE GAME AND START IT AGAIN."


## The way back from a sortie (main._return_to_base; NDIV-1T, 2026-12-18): the screen up over the mission, titled where it
## goes, before the base is loaded and the mission freed (seconds with no frame drawn on most PCs, which looked like the
## game frozen on its pause menu). No build steps this way: no bar, no stage. It closes once the next scene is up
## (_process). False, nothing shown: headless, a test run, or a screen already up.
static func home(title: String) -> bool:
	if active() or not begin(title):
		return false
	_cur.homeward = true
	_cur._step.visible = false
	_cur._bar_back.visible = false
	return true


## The screen up is home()'s (EventLog: a hitch under it is the change of scene it covers, not a mission's build).
static func homeward_up() -> bool:
	return showing() and _cur.homeward


## main._ready: the build starts (the step timings count from here).
static func start_build() -> void:
	_beat += 1
	_t0 = Time.get_ticks_usec()
	_lap_t = _t0
	_wait_us = 0
	_laps = PackedStringArray()
	_subs = PackedStringArray()
	_sub_parts = PackedStringArray()
	_sub_t = _t0
	_lap_label = "setup"
	Crash.note_load("setup")
	Net.service_link(true)  # (the link kept serviced through the build: Net.service_link)
	Net.load_link_begin()  # (and a long timeout till after the first frames, which can't be serviced: NDIV-2F)


## A build stage is done: note its time; with the screen up, move the bar and let one frame draw.
## Without the screen it returns at once (main._ready runs straight through).
static func step(next_label: String, frac: float) -> void:
	var now := Time.get_ticks_usec()
	_laps.append("%s %d" % [_lap_label, (now - _lap_t) / 1000])
	_sub_close(now)
	_lap_label = next_label
	_lap_t = now
	Crash.note_load(next_label)  # (a crash report names the step)
	Net.service_link()
	if not active():
		return
	_cur._set_progress(frac, next_label)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--loadbreak=") and next_label.contains(a.substr(12)) and not _broke:  # tests: the build never carries on from this step (once: the next load is whole)
			_broke = true
			await _never
	await RenderingServer.frame_post_draw
	_beat += 1
	_cur._shot(next_label)
	var after := Time.get_ticks_usec()
	_wait_us += after - _lap_t
	_lap_t = after
	_sub_t = after
	_last_draw_us = after


## A frame drawn while a worker thread finishes a stage's build (GroundDetail's): the spinner turns, the
## link is serviced. Counted as build time (it's the load's), not as frames waited.
static func idle() -> void:
	Net.service_link()
	if not active():
		return
	_cur._set_progress(_cur._frac, _cur._step.text)
	await RenderingServer.frame_post_draw
	_beat += 1
	_last_draw_us = Time.get_ticks_usec()


## main._ready is done: the LOAD line, and the screen (if up) fades once the mission has drawn a few frames.
static func finish() -> void:
	var now := Time.get_ticks_usec()
	_laps.append("%s %d" % [_lap_label, (now - _lap_t) / 1000])
	_sub_close(now)
	Net.service_link()
	LogBatch.out("LOAD %s: build %d ms (%s), frames waited %d ms, screen %s%s" % [_title, (now - _t0 - _wait_us) / 1000, ", ".join(_laps),
		_wait_us / 1000, "up" if active() else "off", (", the link serviced every %d ms at most" % Net.link_gap_ms) if Net.online() else ""])
	if not _subs.is_empty():
		LogBatch.out("LOAD DETAIL %s: %s" % [_title, "; ".join(_subs)])
	Crash.note_load("done, the first frames" if active() else "")  # (until the screen has gone: _exit_tree)
	Net.load_link_built()
	close()


## A part of the current stage is done (main.gd's slow parts: the LOAD DETAIL line names each part's ms, to
## find what a stage spends its time on). Cheap: one clock read and a string per call.
static func sub(label: String) -> void:
	var now := Time.get_ticks_usec()
	_sub_parts.append("%s %d" % [label, (now - _sub_t) / 1000])
	_sub_t = now


static var _sub_parts: PackedStringArray = []


static func _sub_close(now: int) -> void:
	if not _sub_parts.is_empty():
		if now - _sub_t > 2000:
			_sub_parts.append("rest %d" % ((now - _sub_t) / 1000))
		_subs.append("%s: %s" % [_lap_label, ", ".join(_sub_parts)])
	_sub_parts = PackedStringArray()
	_sub_t = now


static func close() -> void:
	if active():
		_cur._set_progress(1.0, "READY")
		_cur._closing = true


func _init() -> void:
	layer = 120  # over the mission's HUD and cockpit, under the screenshot toast (128)
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.03, 0.05)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	_art = TextureRect.new()
	_art.set_anchors_preset(Control.PRESET_FULL_RECT)
	_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var custom := Game.has_meta("custom_battle")
	if not custom:
		_art.texture = _pick_art()
	root.add_child(_art)
	# The shade the text sits on: the lower-left, fading out up and to the right.
	var shade := TextureRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	var g := Gradient.new()
	g.set_color(0, Color(0, 0, 0, 0.92))
	g.set_color(1, Color(0, 0, 0, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.0, 1.0)
	gt.fill_to = Vector2(0.85, 0.15)
	gt.width = 256
	gt.height = 256
	shade.texture = gt
	root.add_child(shade)
	var bottom := ColorRect.new()  # a band under the text and the bar
	bottom.color = Color(0, 0, 0, 0.35)
	bottom.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_top = -46
	root.add_child(bottom)

	var box := VBoxContainer.new()
	box.anchor_left = 0.0
	box.anchor_right = 0.5
	box.anchor_top = 1.0
	box.anchor_bottom = 1.0
	box.offset_left = 48
	box.offset_right = 0
	box.offset_top = -270
	box.offset_bottom = -62
	box.alignment = BoxContainer.ALIGNMENT_END
	box.add_theme_constant_override("separation", 6)
	root.add_child(box)
	box.add_child(_label("NOW LOADING", 15, ACCENT))
	_name = _label("", 34, Color(1, 1, 1))
	_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_name)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 8)
	box.add_child(gap)
	var hate := HateMode.on()  # (SETTINGS > AESTHETICS > HATE MODE: comments in the tips' place)
	_usual_heading = HateMode.HEADING if hate else "PILOT'S NOTE"
	_heading = _label(_usual_heading, 13, Color(1.0, 0.72, 0.3))
	_heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART  # (a mod's own may be long: unwrapped it widens the whole box)
	box.add_child(_heading)
	_tip = _label("", 18, Color(0.9, 0.92, 0.95))
	_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip.custom_minimum_size = Vector2(420, 0)
	box.add_child(_tip)
	if hate:
		_hate_order = range(HateMode.COMMENTS.size())
		_hate_order.shuffle()
	_eggs = _read_eggs()
	_tip_i = randi() % TIPS.size()
	_show_tip()
	_tip_at = Time.get_ticks_msec()

	if custom:
		box.hide()
		shade.hide()
		root.add_child(preload("res://scripts/custom_missions/briefing.gd").new(Game.get_meta("custom_battle")))

	# The progress bar: the build's real stages (main.gd), with the stage named above it.
	_step = _label("PREPARING", 12, Color(ACCENT, 0.85))
	_step.anchor_left = 0.0
	_step.anchor_top = 1.0
	_step.anchor_bottom = 1.0
	_step.offset_left = 78
	_step.offset_top = -40
	_step.offset_bottom = -24
	root.add_child(_step)
	_bar_back = ColorRect.new()
	_bar_back.color = Color(1, 1, 1, 0.14)
	_bar_back.anchor_left = 0.0
	_bar_back.anchor_right = 0.5
	_bar_back.anchor_top = 1.0
	_bar_back.anchor_bottom = 1.0
	_bar_back.offset_left = 78
	_bar_back.offset_top = -20
	_bar_back.offset_bottom = -16
	root.add_child(_bar_back)
	_bar_fill = ColorRect.new()
	_bar_fill.color = ACCENT
	_bar_fill.size = Vector2(0, 4)
	_bar_back.add_child(_bar_fill)
	_spin = Control.new()  # a turning ring beside the bar: it turns whenever a frame draws
	_spin.anchor_top = 1.0
	_spin.anchor_bottom = 1.0
	_spin.offset_left = 48
	_spin.offset_top = -36
	_spin.size = Vector2(20, 20)
	_spin.draw.connect(_draw_spin)
	root.add_child(_spin)

	var legal := _label(load("res://scripts/menu.gd").LEGAL_LINE, 11, Color(0.75, 0.78, 0.82, 0.6))
	legal.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	legal.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	legal.grow_vertical = Control.GROW_DIRECTION_BEGIN
	legal.offset_left = -12
	legal.offset_right = -12
	legal.offset_top = -10
	legal.offset_bottom = -10
	root.add_child(legal)
	if dark_next:
		dark_next = false
		bg.color = Color.BLACK
		for c in root.get_children():
			if c != bg:
				c.visible = false


func _label(t: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = t
	if Game.font != null:
		l.add_theme_font_override("font", Game.font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("outline_size", 4)
	return l


## A random illustration, never the one shown last (this session, or the last one: LAST_FILE; a
## test run neither reads nor writes it).
func _pick_art() -> Texture2D:
	if _last_art < 0 and not Game.automated() and FileAccess.file_exists(LAST_FILE):
		_last_art = int(FileAccess.get_file_as_string(LAST_FILE))
	var i := randi() % ART.size()
	if ART.size() > 1 and i == _last_art:
		i = (i + 1 + randi() % (ART.size() - 1)) % ART.size()
	_last_art = i
	if not Game.automated():
		var f := FileAccess.open(LAST_FILE, FileAccess.WRITE)
		if f != null:
			f.store_string(str(i))
	return load(ART[i]) as Texture2D


## --loadscreen-shots=<dir> (stills for review): the screen as drawn at each step.
func _shot(label: String) -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--loadscreen-shots="):
			var img := get_viewport().get_texture().get_image()
			if img != null:
				img.save_png(a.substr(19).path_join("load_%02d_%s.png" % [_laps.size(), label.get_slice(":", 0).replace(" ", "_")]))


## The tip that's up; with HATE MODE on, a comment (in a random order, none twice before all have been up).
func _tip_text() -> String:
	if not _hate_order.is_empty():
		return HateMode.line(_hate_order[_tip_i % _hate_order.size()])
	return KeyBinds.layout_words(TIPS[_tip_i % TIPS.size()])


static func _read_eggs() -> Array:
	var d = Mods.read_json(EGGS)
	var list = d.get("tips") if d is Dictionary else null
	if not list is Array:
		return []
	return list.filter(func(e): return e is Dictionary and e.get("text") is String and e["text"] != "")


## The easter egg for this tip, or {}. --egg-tip: always one; --egg-tip=<id>: always that one (tests).
func _roll_egg() -> Dictionary:
	var from := _eggs
	var forced := false
	for a in OS.get_cmdline_user_args():
		if a == "--egg-tip":
			forced = true
		elif a.begins_with("--egg-tip="):
			forced = true
			from = _eggs.filter(func(e): return str(e.get("id", "")) == a.substr(10))
	if from.is_empty() or (not forced and randi() % EGG_ODDS != 0):
		return {}
	return from.pick_random()


## An egg's string on one line, cut to `most` characters ("..." where it was cut).
static func _fit(s: String, most: int) -> String:
	s = s.replace("\r\n", " ").replace("\r", " ").replace("\n", " ").strip_edges()
	return s if s.length() <= most else s.left(most - 3).strip_edges() + "..."


## Put the tip up: now and then an easter egg, else _tip_text(). An egg without a "heading" keeps the usual one.
## Eggs and the HATE MODE quotes are never translated.
func _show_tip() -> void:
	var egg := _roll_egg()
	var own := _fit(str(egg.get("heading", "")), EGG_HEADING_MAX)
	_heading.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_INHERIT if own == "" else Node.AUTO_TRANSLATE_MODE_DISABLED
	_heading.text = _usual_heading if own == "" else own
	_tip.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_INHERIT if egg.is_empty() and _hate_order.is_empty() else Node.AUTO_TRANSLATE_MODE_DISABLED
	_tip.text = _tip_text() if egg.is_empty() else _fit(egg["text"], EGG_TEXT_MAX)


func _next_tip() -> void:
	if not _tip.is_visible_in_tree():
		return
	if Time.get_ticks_msec() - _tip_at >= TIP_EVERY * 1000.0:
		_tip_at = Time.get_ticks_msec()
		_tip_i += 1
		_show_tip()


func _set_progress(frac: float, label: String) -> void:
	_next_tip()
	_frac = maxf(_frac, clampf(frac, 0.0, 1.0))
	_step.text = label.to_upper()
	_bar_fill.size = Vector2(_bar_back.size.x * _frac, 4)
	_spin.queue_redraw()


func _draw_spin() -> void:
	var c := Vector2(10, 10)
	var a := Time.get_ticks_msec() / 1000.0 * 5.0
	_spin.draw_arc(c, 8.0, 0.0, TAU, 32, Color(ACCENT, 0.2), 2.0, true)
	_spin.draw_arc(c, 8.0, a, a + 1.9, 16, ACCENT, 2.0, true)


func _input(event: InputEvent) -> void:
	if not _closing and not (event is InputEventKey and (event as InputEventKey).keycode == KEY_F12):
		get_viewport().set_input_as_handled()  # nothing reaches a half-built mission (F12: the screenshot still works)


func _process(_dt: float) -> void:
	_frames += 1
	_next_tip()
	_bar_fill.size = Vector2(_bar_back.size.x * _frac, 4)
	_spin.queue_redraw()
	if not _closing:
		# A screen left up by a scene that isn't the mission (a debug preset that's its own scene): close.
		var cs := get_tree().current_scene
		if _frames > 8 and cs != null and not _is_mission(cs):
			close()
		return
	_close_frames += 1
	if _close_frames == HOLD_FRAMES:
		var tw := create_tween()
		tw.tween_property(get_child(0), "modulate:a", 0.0, FADE)
		tw.tween_callback(queue_free)


func _exit_tree() -> void:
	if _cur == self:
		_cur = null
		LogBatch.direct = false
		if _closing:
			Crash.note_load("")  # (the mission's up and drawn)
