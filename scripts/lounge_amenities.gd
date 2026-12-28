class_name LoungeAmenities
extends RefCounted
## The lobby build's working fixtures (H3c, 2026-10-16; the layout: LobbyLayout), each with its E prompt
## (lounge.gd _interactions; a prompt floats over its target and works from any side within 80 px):
##
##   THE LOBBY     the TV corner (the side-on TV lights the floor while anyone's on the sofa; sitting there
##                 fades the TV VIEW up: TvView), the computer desk (sit, E: the CRT terminal: CrtTerminal),
##                 the pool table (PoolGame, from any of its 6 spots), the jukebox (the music picker).
##   (the original hub, the default lobby: none of the lobby's own; its old washroom is the showers room below)
##   THE SHOWERS   four showers (in behind the curtain: LoungeFixtures.ShowerFx), three toilet stalls whose
##                 doors lock (the lamp red: OCCUPIED), three basins under the mirror.
##
## Online: what you're in travels as your seat in the lounge state (1000 + shower, 1100 + stall), as the
## old bath block's did: the other pilots see the curtain drawn and the steam, the stall locked, you hidden.
## The TV view and the CRT terminal are your own screens: nothing about them goes over the network.

const USE_SHOWER := 1000
const USE_STALL := 1100
const SHOWER_SECS := 6.0
const STALL_SECS := 3.0
const N_SHOWERS := 4
const N_STALLS := 3

var L  # the lounge
var showers: Array = []  # LoungeFixtures.ShowerFx, in the showers room
var stalls_busy := [false, false, false]
var my_use := -1  # what I'm in: USE_SHOWER + i / USE_STALL + i, -1 = nothing (sent as my "sitting")
var tv_glow: TvGlow  # the lobby TV's light on the floor while someone watches
var tv_view: TvView  # sitting on the TV sofa: the TV big (created on open, freed on close)
var crt: CrtTerminal  # at the computer desk: the CRT terminal (created on open, freed on close)
var pool_rack: LoungeFixtures.PoolRack
var projector: LectureProjector  # the hub's CLASSROOM big screen (none in the lobby build here: its own is LoungeFixtures')
var _view_t := 0.0
var _rng := RandomNumberGenerator.new()


func _init(lounge) -> void:
	L = lounge
	_rng.randomize()
	var sm: Dictionary = L.MAPS["showers"]
	for i in N_SHOWERS:
		var fx := LoungeFixtures.ShowerFx.new()
		var r: Rect2 = sm["shower_rects"][i]
		fx.position = Vector2(r.get_center().x, r.end.y - 4.0)  # the curtain's hem, on the cubicle's front edge (y-sorted)
		fx.head_y = r.position.y + 14.0 - fx.position.y
		fx.rail_y = r.position.y + 40.0 - fx.position.y
		L.world.add_child(fx)
		showers.append(fx)
	var lm: Dictionary = L.MAPS["lounge"]
	tv_glow = TvGlow.new()
	tv_glow.rect = lm["tv_rect"]
	L.overlay.get_parent().add_child(tv_glow)
	L.overlay.get_parent().move_child(tv_glow, L.overlay.get_index() + 1)
	pool_rack = LoungeFixtures.PoolRack.new()
	pool_rack.position = lm["pool"] if has_pool() else Vector2.ZERO
	L.overlay.get_parent().add_child(pool_rack)
	L.overlay.get_parent().move_child(pool_rack, L.overlay.get_index() + 1)
	pool_rack.scale = Vector2.ONE * float(lm.get("pool_scale", 1.0))  # (the hub's small table)
	if L.MAPS.has("classroom"):  # the hub's CLASSROOM: the big screen (LectureProjector), paged from the lectern
		projector = LectureProjector.new(L.MAPS["classroom"]["screen"])
		L.overlay.get_parent().add_child(projector)
		L.overlay.get_parent().move_child(projector, L.overlay.get_index() + 1)
		projector.show_lore(0, 0)
		projector.visible = false


## Shown in their own rooms only (nothing off camera draws or plays).
func set_area(a: String) -> void:
	for fx in showers:
		fx.visible = a == "showers"
	tv_glow.visible = a == "lounge" and has_tv()
	pool_rack.visible = a == "lounge" and has_pool() and bool(L.MAPS["lounge"].get("pool_rack", true))
	if projector != null:
		projector.visible = a == "classroom"
		projector.set_live(a == "classroom")
	_view_t = 0.0
	close_views()  # (the TV view and the CRT are the room's: gone on the way out)


func close_views() -> void:
	if tv_view != null:
		tv_view.close()
		tv_view = null
	if crt != null:
		crt.close()
		crt = null


func update(dt: float) -> void:
	# The TV view: up while I sit on the TV sofa, down when I get up (or Esc: TvView itself).
	var on_tv: bool = L.area == "lounge" and L.sitting in LobbyLayout.SEAT_TV
	if on_tv and tv_view == null and not _tv_dismissed:
		tv_view = TvView.new()
		L.add_child(tv_view)
		tv_view.closed.connect(func(): tv_view = null; _tv_dismissed = true)
	elif not on_tv:
		_tv_dismissed = false
		if tv_view != null:
			tv_view.close()
			tv_view = null
	# (the TV's sound on: the lobby music ducked under it; up again as it goes off, Esc or getting up)
	L.duck_music(dt, tv_view != null and not tv_view._closing)
	if crt != null and not at_computer():
		crt.close()
		crt = null
	_view_t -= dt
	if _view_t > 0.0:
		return
	_view_t = 0.2
	# Who's in which shower / stall: me, and the other pilots by their state.
	var shower_who := ["", "", "", ""]
	var stall_who := ["", "", ""]
	if my_use >= USE_SHOWER and my_use < USE_SHOWER + N_SHOWERS:
		shower_who[my_use - USE_SHOWER] = "me"
	if my_use >= USE_STALL and my_use < USE_STALL + N_STALLS:
		stall_who[my_use - USE_STALL] = "me"
	for slot in L.others:
		var o: Dictionary = L.others[slot]
		if o["area"] != "showers" or o.get("away", false):
			continue
		var u := int(o["sitting"])
		if u >= USE_SHOWER and u < USE_SHOWER + N_SHOWERS:
			shower_who[u - USE_SHOWER] = "slot:%d" % slot
		elif u >= USE_STALL and u < USE_STALL + N_STALLS:
			stall_who[u - USE_STALL] = "slot:%d" % slot
	var here: bool = L.area == "showers"
	for i in N_SHOWERS:
		var fx: LoungeFixtures.ShowerFx = showers[i]
		fx.set_on(shower_who[i] != "", here and L.in_view(fx.position))
	for i in N_STALLS:
		var id := "s%d" % (i + 1)
		if here and L.doors.has(id):
			var door: LoungeDoor = L.doors[id]
			var want_lock: bool = stall_who[i] != ""
			if door.locked != want_lock and not stalls_busy[i]:
				door.locked = want_lock
				door.queue_redraw()
	# The TV's on while anyone's on its sofa.
	var watching := false
	for k in LobbyLayout.SEAT_TV:
		watching = watching or L.seats.taken("lounge", k)
	tv_glow.set_live(L.area == "lounge" and L.in_view(tv_glow.rect.get_center(), 300.0), watching)
	var pg = L.get_node_or_null("PoolGame")  # (the balls at rest only while nobody's playing)
	pool_rack.visible = L.area == "lounge" and has_pool() and bool(L.MAPS["lounge"].get("pool_rack", true)) and (pg == null or (pg.game as Dictionary).is_empty())


var _tv_dismissed := false  # Esc closed the TV view: it stays down until you get up


# --- E prompts: [distance, text, callable, target] ---

func add_interactions(cands: Array) -> void:
	var p: Vector2 = L.pos
	if L.area == "showers":
		var sm: Dictionary = L.MAPS["showers"]
		for i in N_SHOWERS:
			var at: Vector2 = sm["showers"][i]
			var busy: bool = (showers[i] as LoungeFixtures.ShowerFx).on
			cands.append([p.distance_to(at), "Shower %d: in use" % (i + 1) if busy else "E  Take a shower", (func(): pass) if busy else shower.bind(i), at])
		for i in N_STALLS:
			var at: Vector2 = sm["stalls"][i]
			var busy: bool = L.doors.has("s%d" % (i + 1)) and (L.doors["s%d" % (i + 1)] as LoungeDoor).locked
			cands.append([p.distance_to(at), "Stall %d: OCCUPIED" % (i + 1) if busy else "E  Use stall %d" % (i + 1), (func(): pass) if busy else stall.bind(i), at])
		for i in N_STALLS:
			cands.append([p.distance_to(sm["sinks"][i]), "E  Wash up (and check the mirror)", L._wash, sm["sinks"][i]])
	elif L.area == "classroom" and projector != null:
		var lec: Vector2 = L.MAPS["classroom"].get("lectern", Vector2.INF)
		if lec != Vector2.INF:
			cands.append([p.distance_to(lec), "E  LECTERN: next page on the big screen", projector.next_slide, lec])
	elif L.area == "lounge" and has_pool():
		var lm: Dictionary = L.MAPS["lounge"]
		var pd := INF
		for q in lm["pool_spots"]:  # from any side of the table
			pd = minf(pd, p.distance_to(q))
		pd = minf(pd, Geometry2D.get_closest_point_to_segment(p, (lm["pool_rect"] as Rect2).position, (lm["pool_rect"] as Rect2).end).distance_to(p) + 30.0)
		cands.append([pd, PoolGame.prompt_text(L), open_pool, lm["pool"]])


## The lobby build's own fixtures: the original hub has no pool table, TV, computer desk or showers room of its
## own (its washroom is the "showers" area); without them nothing here is placed or offered.
func has_pool() -> bool:
	return (L.MAPS["lounge"].get("pool_rect", Rect2()) as Rect2).size != Vector2.ZERO


func has_tv() -> bool:
	return (L.MAPS["lounge"].get("tv_rect", Rect2()) as Rect2).size != Vector2.ZERO


## Seated at a computer: the lobby build's computer desk, or one of the hub classroom's four.
func at_computer() -> bool:
	if L.sitting < 0:
		return false
	if L.area == "lounge":
		return L.sitting == LobbyLayout.SEAT_COMPUTER
	if L.area == "classroom":
		return L.sitting in (L.MAPS["classroom"].get("computers", []) as Array)
	return false


## Seated at a computer: E opens the CRT terminal.
func open_crt() -> void:
	if crt != null:
		return
	crt = CrtTerminal.new()
	crt.lounge = L
	L.add_child(crt)
	crt.closed.connect(func(): crt = null)


func open_pool() -> void:
	if has_pool():
		PoolGame.open_at_table(L, [], L.MAPS["lounge"]["pool"])


# --- showers and stalls ---

func shower(i: int) -> void:
	var fx: LoungeFixtures.ShowerFx = showers[i]
	if fx.on or L._busy:
		return
	var r: Rect2 = L.MAPS["showers"]["shower_rects"][i]
	L._busy = true
	my_use = USE_SHOWER + i
	L.pos = r.get_center()
	L.me.position = L.pos
	L.me.visible = false  # behind the curtain
	fx.set_on(true, true)
	L._play_sfx("res://audio/lounge/tap.mp3", 0.8)
	L._say("", ["Hot water's working today. Small mercies.", "Two minutes. Base regulations. ...Make it three.", "Washing off the cockpit sweat."][_rng.randi() % 3], 3.0)
	L.sub_name.text = Pilots.me.get("name", "")
	await L.get_tree().create_timer(SHOWER_SECS).timeout
	if not is_instance_valid(L) or my_use != USE_SHOWER + i:
		return
	L._play_sfx("res://audio/lounge/tap.mp3", 0.85)
	my_use = -1
	fx.set_on(false, true)
	L._step_out(L.MAPS["showers"]["showers"][i], "shower")


func stall(i: int) -> void:
	var id := "s%d" % (i + 1)
	if not L.doors.has(id) or L._busy:
		return
	var door: LoungeDoor = L.doors[id]
	if door.locked:
		return
	L._busy = true
	stalls_busy[i] = true
	door.set_want(true)
	await L.get_tree().create_timer(0.35).timeout
	my_use = USE_STALL + i
	L.pos = (L.MAPS["showers"]["stall_rects"][i] as Rect2).get_center()
	L.me.position = L.pos
	L.me.visible = false
	door.set_want(false)
	door.locked = true  # OCCUPIED
	door.queue_redraw()
	await L.get_tree().create_timer(STALL_SECS).timeout
	L._play_sfx("res://audio/lounge/flush.mp3")
	await L.get_tree().create_timer(1.6).timeout
	door.locked = false
	door.set_want(true)
	my_use = -1
	await L.get_tree().create_timer(0.35).timeout
	L._step_out(L.MAPS["showers"]["stalls"][i], "stall")
	door.set_want(false)
	stalls_busy[i] = false


# --- the drawn bits ---

## The side-on TV's light: its screen faces east into the room, so from above you see the glow it throws on
## the floor and the sofa, flickering with the picture, while someone's watching.
class TvGlow extends Node2D:
	var rect := Rect2()
	var _live := false
	var _on := false
	var _t := 0.0
	var _rt := 0.0

	func _ready() -> void:
		set_process(false)

	func set_live(live: bool, watching: bool) -> void:
		var run := live and watching
		if run != is_processing() or watching != _on or live != _live:
			_on = watching
			_live = live
			set_process(run)
			queue_redraw()

	func _process(dt: float) -> void:
		_t += dt
		_rt -= dt
		if _rt <= 0.0:
			_rt = 0.1
			queue_redraw()

	func _draw() -> void:
		if not (_live and _on):
			return
		var ch := int(_t / 9.0) % 3
		var col: Color = [Color(0.45, 0.6, 1.0), Color(0.4, 1.0, 0.6), Color(1.0, 0.85, 0.5)][ch]
		var a := 0.16 + 0.05 * sin(_t * 11.0) + 0.03 * sin(_t * 23.0)
		var x0 := rect.end.x - 4.0
		for k in 6:  # a fan of light out across the floor
			var w := 40.0 + k * 34.0
			var h := rect.size.y * (0.7 + k * 0.12)
			draw_rect(Rect2(x0 + k * 30.0, rect.get_center().y - h * 0.5, w, h), Color(col.r, col.g, col.b, a * (1.0 - k / 6.0) * 0.5))
		draw_rect(Rect2(rect.end.x - 6.0, rect.position.y + 10.0, 4.0, rect.size.y - 20.0), Color(col.r, col.g, col.b, 0.9))


## The TV view (sitting on the TV sofa): the lounge TV's news feed big, about 60% of the screen in a chunky
## TV bezel, the room dimmed behind it. Exists only while it's up; Esc or getting up closes it.
## TRIAL (the Developer 2026-10-20): it plays a cutscene instead (TV_CUTSCENE, data/cutscenes/; "" for the
## news again), looped, in the VHS look (CutsceneViewer.filter_shader): its world (CutsceneStage, without
## the zone's trees and buildings: the load) in a SubViewport of its own, built a few frames after the TV
## comes up (the news shows meanwhile), freed with the view.
class TvView extends CanvasLayer:
	signal closed
	## The TV's programmes (2026-10-20): the news segments ("news_*": Teito News at Seven, data/cutscenes/news_*.json)
	## in a random order, the Frog Squad episode among them; each played to its end, then a cut to another.
	const TV_PROGRAMMES := ["news_*", "frog_squad_ep1_alt"]
	## The channels (2026-10-22, the Developer: "a way to switch channels"): CH- / CH+ under the set, Q / E or
	## PgDn / PgUp, 1-6 straight to one. A channel's programmes play in turn (never the same twice running);
	## BASE NET is the drawn base feed (TvFeed); the rest are off the air (a test card) or NO SIGNAL (static).
	## The channel shows on screen a moment (OSD) behind a burst of static. The last one is kept (last_ch).
	## BWS (2026-12-19, the Developer: "a BBC news channel ... news focusing on other parts of the world"): the British
	## World Service's World News from London, in English (data/cutscenes/worldnews_*.json).
	const CHANNELS := [
		{"name": "TEITO NEWS", "progs": ["news_*"]},
		{"name": "FROG SQUAD", "progs": ["frog_squad_ep1_alt", "frog_squad_ep1"]},
		{"name": "BASE NET", "feed": true},
		{"name": "IBC 4", "card": true},
		{"name": "BWS", "progs": ["worldnews_*"]},
		{"name": "", "static": true},
	]
	static var last_ch := 0
	var ch := 0  # the channel on (an index into CHANNELS: channel ch + 1)
	var _static: ColorRect  # the snow: a NO SIGNAL channel, the burst on a switch, the tuning while a show loads
	var _no_sig: Label
	var _card: TvTestCard
	var _osd: Label
	var _osd_t := 0.0
	var _burst := 0.0
	const STATIC_SHADER := """shader_type canvas_item;
float h(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
void fragment() {
	vec2 px = floor(FRAGCOORD.xy / 2.0);
	float n = h(px + mod(floor(TIME * 30.0), 97.0) * vec2(131.0, 71.0));
	float roll = 0.8 + 0.2 * sin(UV.y * 38.0 - TIME * 14.0);
	COLOR = vec4(vec3(n * roll * 0.9 + 0.05), 1.0);
}"""

	## A channel's programmes (cutscene ids; "news_*" every news segment).
	static func channel_programmes(c: int) -> Array:
		return _expand(CHANNELS[posmod(c, CHANNELS.size())].get("progs", []))

	static func programmes() -> Array:
		return _expand(TV_PROGRAMMES)

	static func _expand(list: Array) -> Array:
		var out := []
		for p in list:
			if p.ends_with("*"):
				for c in Cutscene.list():
					if String(c["id"]).begins_with(p.trim_suffix("*")):
						out.append(c["id"])
			else:
				out.append(p)
		return out
	var _now := ""  # the programme on
	const TV_CUTSCENE := "frog_squad_ep1_alt"  # (the Frog Squad kids' show, the all-in-game cut; "frog_squad_ep1" the illustrated one, "grappler_kill" the first trial)
	const TV_RES := Vector2i(480, 300)
	const TV_HOLD := 0.6  # s on the last frame before the next programme
	var _feed: TvFeed
	var _vp: SubViewport
	var _stage: CutsceneStage
	var _pic: TextureRect
	var _mat: ShaderMaterial
	var _subs: Control
	var _build_in := 3  # frames until the cutscene's world is built
	var _first := ""  # --tv-first=<id>
	var _hold := 0.0
	var _vhs := true  # (the cutscene's "tv_filter": vhs, a tape played; broadcast, a show on the air)
	var _dim: ColorRect
	var _box: Control
	var _t := 0.0
	var _closing := false
	var _zone0 := ""  # the ground loaded when the TV came on (the base's): put back as it goes off

	func _ready() -> void:
		layer = 5
		_zone0 = String(Terrain.zone)
		_dim = ColorRect.new()
		_dim.color = Color(0, 0, 0, 0.0)
		_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
		_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_dim)
		_box = Control.new()
		_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_box)
		var vs := get_viewport().get_visible_rect().size
		var w := vs.x * 0.6
		var h := w * 10.0 / 16.0
		var bez := 26.0
		_box.position = Vector2((vs.x - w) * 0.5, (vs.y - h) * 0.42)
		_box.size = Vector2(w, h)
		_box.pivot_offset = _box.size * 0.5
		var frame := Panel.new()  # the bezel: dark plastic, rounded, a brand plate and a power LED
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.09, 0.09, 0.1)
		sb.border_color = Color(0.2, 0.2, 0.23)
		sb.set_border_width_all(3)
		sb.set_corner_radius_all(22)
		sb.shadow_color = Color(0, 0, 0, 0.6)
		sb.shadow_size = 18
		frame.add_theme_stylebox_override("panel", sb)
		frame.position = Vector2(-bez, -bez)
		frame.size = Vector2(w + 2 * bez, h + 2 * bez + 22)
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_box.add_child(frame)
		var brand := Label.new()
		brand.text = "SONIX"
		brand.add_theme_font_override("font", Game.font)
		brand.add_theme_font_size_override("font_size", 13)
		brand.add_theme_color_override("font_color", Color(0.62, 0.62, 0.66))
		brand.position = Vector2(w * 0.5 - 22, h + 6)
		_box.add_child(brand)
		var led := ColorRect.new()
		led.color = Color(0.3, 1.0, 0.4)
		led.size = Vector2(8, 4)
		led.position = Vector2(w - 10, h + 12)
		_box.add_child(led)
		_feed = TvFeed.new()
		_feed.size = Vector2(w, h)
		_feed.clip_contents = true
		_box.add_child(_feed)
		var hint := Label.new()
		hint.text = "Q / E  channel      1-6  tune      Esc  close the TV      WASD  get up"
		hint.add_theme_font_override("font", Game.font)
		hint.add_theme_font_size_override("font_size", 14)
		hint.add_theme_color_override("font_color", Color(0.7, 0.8, 0.9, 0.8))
		hint.position = Vector2(0, h + 34)
		_box.add_child(hint)
		_card = TvTestCard.new()
		_card.size = Vector2(w, h)
		_card.clip_contents = true
		_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_box.add_child(_card)
		_static = ColorRect.new()
		_static.size = Vector2(w, h)
		_static.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sm := ShaderMaterial.new()
		var sh := Shader.new()
		sh.code = STATIC_SHADER
		sm.shader = sh
		_static.material = sm
		_box.add_child(_static)
		_no_sig = Label.new()
		_no_sig.text = "NO SIGNAL"
		_no_sig.add_theme_font_override("font", Game.font)
		_no_sig.add_theme_font_size_override("font_size", maxi(8, int(h * 0.09)))
		_no_sig.add_theme_color_override("font_color", Color(1, 1, 1))
		_no_sig.add_theme_color_override("font_outline_color", Color(0, 0, 0))
		_no_sig.add_theme_constant_override("outline_size", 8)
		_no_sig.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_no_sig.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_no_sig.size = Vector2(w, h)
		_box.add_child(_no_sig)
		_osd = Label.new()  # the channel number, top right, in the set's green
		_osd.add_theme_font_override("font", Game.font)
		_osd.add_theme_font_size_override("font_size", maxi(8, int(h * 0.075)))
		_osd.add_theme_color_override("font_color", Color(0.45, 1.0, 0.5))
		_osd.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
		_osd.add_theme_constant_override("shadow_offset_x", 3)
		_osd.add_theme_constant_override("shadow_offset_y", 3)
		_osd.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_osd.position = Vector2(w * 0.5, h * 0.04)
		_osd.size = Vector2(w * 0.46, h * 0.3)
		_box.add_child(_osd)
		for k in 2:  # CH- / CH+ on the set, right of the brand plate
			var b := Button.new()
			b.text = ["CH  -", "CH  +"][k]
			b.focus_mode = Control.FOCUS_NONE
			b.add_theme_font_override("font", Game.font)
			b.add_theme_font_size_override("font_size", 13)
			var bs := StyleBoxFlat.new()
			bs.bg_color = Color(0.16, 0.16, 0.18)
			bs.border_color = Color(0.32, 0.32, 0.36)
			bs.set_border_width_all(1)
			bs.set_corner_radius_all(4)
			bs.set_content_margin_all(3)
			bs.content_margin_left = 10
			bs.content_margin_right = 10
			var bh := bs.duplicate() as StyleBoxFlat
			bh.bg_color = Color(0.26, 0.26, 0.3)
			b.add_theme_stylebox_override("normal", bs)
			b.add_theme_stylebox_override("hover", bh)
			b.add_theme_stylebox_override("pressed", bh)
			b.add_theme_color_override("font_color", Color(0.75, 0.75, 0.8))
			b.position = Vector2(w - 190 + k * 76, h + 2)
			b.name = ["ch_down", "ch_up"][k]
			b.pressed.connect(func(): set_channel(ch + (1 if k == 1 else -1)))
			_box.add_child(b)
		_box.modulate.a = 0.0
		_box.scale = Vector2(0.94, 0.94)
		var start := last_ch
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--tv-first="):  # (the channel that has it)
				_first = arg.substr(11)
				for c in CHANNELS.size():
					if _first in channel_programmes(c):
						start = c
		set_channel(start, false)
		_build_in = 3 if CHANNELS[ch].has("progs") else -1

	## The cutscene on the screen: its world, the picture through the VHS filter, the subtitles over it.
	## The next programme: a random one, never the same twice running.
	func _pick() -> String:
		var all := channel_programmes(ch)
		if all.is_empty():
			return ""
		if _now == "" and _first != "" and _first in all:
			var f := _first  # (a test or a recording: which programme comes on first, --tv-first=)
			_first = ""
			return f
		var pick: String = all[randi() % all.size()]
		if pick == _now and all.size() > 1:
			pick = all[(all.find(pick) + 1 + randi() % (all.size() - 1)) % all.size()]
		return pick

	func _build_cutscene() -> void:
		_now = _pick()
		if _now == "":
			return
		var cs := Cutscene.load_id(_now)
		if cs == null:
			return
		_vp = SubViewport.new()
		_vp.own_world_3d = true
		_vp.size = TV_RES
		_vp.msaa_3d = Viewport.MSAA_DISABLED
		_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		_vp.audio_listener_enable_3d = true
		add_child(_vp)
		_stage = CutsceneStage.new()
		_stage.with_props = false
		_stage.keep_zone = true  # (the programme's ground kept for the next one: the base's put back once, as the TV closes)
		_vp.add_child(_stage)
		_stage.open(cs)
		_pic = TextureRect.new()
		_pic.texture = _vp.get_texture()
		_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_pic.stretch_mode = TextureRect.STRETCH_SCALE
		_pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		_pic.size = _feed.size
		_pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_mat = ShaderMaterial.new()
		_mat.shader = preload("res://scripts/cutscene_viewer.gd").filter_shader()
		_mat.set_shader_parameter("mode", 3 if String(cs.data.get("tv_filter", "vhs")) == "broadcast" else 1)
		_vhs = String(cs.data.get("tv_filter", "vhs")) != "broadcast"
		_mat.set_shader_parameter("res", Vector2(TV_RES))
		_pic.material = _mat
		_box.add_child(_pic)
		_box.move_child(_pic, _feed.get_index() + 1)
		_subs = Control.new()
		_subs.size = _feed.size
		_subs.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_subs.draw.connect(_draw_subs)
		_box.add_child(_subs)
		_box.move_child(_subs, _pic.get_index() + 1)
		_feed.visible = false
		_box.move_child(_static, _subs.get_index() + 1)  # (the snow and the OSD stay over the picture)
		_box.move_child(_no_sig, _static.get_index() + 1)
		_box.move_child(_osd, _no_sig.get_index() + 1)

	func _draw_subs() -> void:
		if _stage == null:
			return
		var f: Font = Game.font
		var sz := _subs.size
		var k := sz.y / 400.0
		if _vhs:
			_subs.draw_string(f, Vector2(18, 34) * k, Lang.t("PLAY  >"), HORIZONTAL_ALIGNMENT_LEFT, -1, int(20 * k), Color(1, 1, 1, 0.8))

	func _play(dt: float) -> void:
		if _build_in > 0:
			_build_in -= 1
			if _build_in == 0:
				_build_cutscene()
			return
		if _stage == null:
			return
		_mat.set_shader_parameter("t", _t)
		if _stage.clock >= _stage.cs.length - 0.0001:
			_hold += dt
			_stage.advance(0.0, false)
			if _hold >= TV_HOLD:
				_hold = 0.0
				_next()
		else:
			_stage.advance(minf(dt, 0.1), true)  # (not the build's long frame in one go)
		if _subs != null:
			_subs.queue_redraw()

	## The programme over: its world freed, another one built (a frame or two: the cut).
	func _next() -> void:
		_clear_prog()
		_build_in = 2

	func _clear_prog() -> void:
		if _pic != null:
			_pic.queue_free()
		if _subs != null:
			_subs.queue_free()
		if _vp != null:
			_vp.queue_free()
		_pic = null
		_subs = null
		_vp = null
		_stage = null
		_build_in = -1

	## Tune to channel c (0-based; wraps): the show on it freed, the new one's picture built, the snow
	## burst and the OSD.
	func set_channel(c: int, burst := true) -> void:
		c = posmod(c, CHANNELS.size())
		_clear_prog()
		_now = ""
		_hold = 0.0
		ch = c
		last_ch = c
		var d: Dictionary = CHANNELS[c]
		_feed.visible = bool(d.get("feed", false))
		_card.visible = bool(d.get("card", false))
		_build_in = 2 if d.has("progs") else -1
		_burst = 0.4 if burst else 0.0
		_osd.text = "CH %02d\n%s" % [c + 1, String(d.get("name", "")) if String(d.get("name", "")) != "" else "- - -"]
		_osd_t = 3.0
		_tune()

	func channel_name() -> String:
		return String(CHANNELS[ch].get("name", ""))

	func is_static() -> bool:
		return bool(CHANNELS[ch].get("static", false))

	## The snow up (no signal, a switch's burst, a show still loading) or down.
	func _tune() -> void:
		var d: Dictionary = CHANNELS[ch]
		var loading: bool = d.has("progs") and _stage == null
		var snow: bool = bool(d.get("static", false)) or _burst > 0.0 or loading
		_static.visible = snow
		_no_sig.visible = bool(d.get("static", false)) and _burst <= 0.0
		_osd.visible = _osd_t > 0.0
		_osd.modulate.a = clampf(_osd_t / 0.5, 0.0, 1.0)

	func _exit_tree() -> void:
		if _vp != null:
			_vp.queue_free()  # (the stage gives the game's state back as it leaves the tree)
		# (the zone a programme loaded, kept from one to the next: the base's own back, once; the stage leaves the tree
		# first, a child's exit before its parent's)
		if _zone0 != "" and String(Terrain.zone) != _zone0:
			Terrain.set_zone(_zone0)

	func _process(dt: float) -> void:
		_t += dt
		if not _closing:
			_play(dt)
			_burst = maxf(0.0, _burst - dt)
			_osd_t = maxf(0.0, _osd_t - dt)
			_tune()
		if _closing:
			_box.modulate.a = move_toward(_box.modulate.a, 0.0, dt / 0.2)
			_dim.color.a = _box.modulate.a * 0.5
			if _box.modulate.a <= 0.0:
				queue_free()
			return
		var e := clampf(_t / 0.4, 0.0, 1.0)
		e = e * e * (3.0 - 2.0 * e)
		_box.modulate.a = e
		_box.scale = Vector2.ONE * lerpf(0.94, 1.0, e)
		_dim.color.a = 0.5 * e

	func _unhandled_input(event: InputEvent) -> void:
		if not (event is InputEventKey and event.pressed and not event.echo) or _closing:
			return
		var k: int = event.keycode
		if k == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			closed.emit()
			close()
		elif k in [KEY_Q, KEY_PAGEDOWN, KEY_E, KEY_PAGEUP]:
			get_viewport().set_input_as_handled()
			set_channel(ch + (1 if k in [KEY_E, KEY_PAGEUP] else -1))
		elif k >= KEY_1 and k < KEY_1 + CHANNELS.size():
			get_viewport().set_input_as_handled()
			set_channel(k - KEY_1)

	func close() -> void:
		if not _closing:
			_closing = true
			set_process(true)


## A channel off the air: the closedown test card (colour bars, a castellated border, the ring and grid, the
## station's ident). Drawn once; shown only on its channel.
class TvTestCard extends Control:
	func _draw() -> void:
		var w := size.x
		var h := size.y
		var f: Font = Game.font
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.42, 0.42, 0.44))
		var ox := fmod(w, 24.0) * 0.5
		var oy := fmod(h, 24.0) * 0.5
		for i in int(w / 24.0) + 1:  # the grid
			draw_line(Vector2(i * 24.0 + ox, 0), Vector2(i * 24.0 + ox, h), Color(0.85, 0.85, 0.85, 0.5), 1.0)
		for j in int(h / 24.0) + 1:
			draw_line(Vector2(0, j * 24.0 + oy), Vector2(w, j * 24.0 + oy), Color(0.85, 0.85, 0.85, 0.5), 1.0)
		for i in int(w / 16.0) + 1:  # the castellations
			var c := Color(1, 1, 1) if i % 2 == 0 else Color(0.05, 0.05, 0.05)
			draw_rect(Rect2(i * 16.0, 0, 16, 8), c)
			draw_rect(Rect2(i * 16.0, h - 8, 16, 8), c.inverted())
		var ctr := Vector2(w * 0.5, h * 0.5)
		var rad := h * 0.4
		draw_circle(ctr, rad, Color(0.12, 0.12, 0.13))
		var bars := [Color(0.75, 0.75, 0.75), Color(0.75, 0.75, 0), Color(0, 0.75, 0.75), Color(0, 0.75, 0), Color(0.75, 0, 0.75), Color(0.75, 0, 0), Color(0, 0, 0.75)]
		var bw := rad * 1.6 / bars.size()
		for i in bars.size():
			draw_rect(Rect2(ctr.x - rad * 0.8 + i * bw, ctr.y - rad * 0.62, bw + 1.0, rad * 0.62), bars[i])
		for i in 6:  # the grey steps
			var g := i / 5.0
			draw_rect(Rect2(ctr.x - rad * 0.8 + i * rad * 1.6 / 6.0, ctr.y + 2.0, rad * 1.6 / 6.0 + 1.0, rad * 0.22), Color(g, g, g))
		draw_rect(Rect2(ctr.x - rad * 0.8, ctr.y + rad * 0.27, rad * 1.6, rad * 0.3), Color(0.05, 0.05, 0.08))
		var fs := maxi(8, int(h * 0.075))
		var s1 := "IBC 4"
		draw_string(f, Vector2(ctr.x - f.get_string_size(Lang.t(s1), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x * 0.5, ctr.y + rad * 0.5), Lang.t(s1), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1))
		draw_arc(ctr, rad, 0, TAU, 64, Color(1, 1, 1), 3.0)
		var fs2 := maxi(8, int(h * 0.04))
		var s2 := "CLOSEDOWN  /  放送終了  -  PROGRAMMES RESUME 06:00"
		var tw := f.get_string_size(Lang.t(s2), HORIZONTAL_ALIGNMENT_LEFT, -1, fs2).x
		draw_rect(Rect2(ctr.x - tw * 0.5 - 8, h - 14 - fs2 * 1.6, tw + 16, fs2 * 1.5), Color(0, 0, 0, 0.8))
		draw_string(f, Vector2(ctr.x - tw * 0.5, h - 14 - fs2 * 0.45), Lang.t(s2), HORIZONTAL_ALIGNMENT_LEFT, -1, fs2, Color(1, 1, 1))


## The lounge TV's feed at full size: the evening news (an anchor, the headline, the ticker), the BETA
## activity map, a cartoon; changes channel every 9 s, as the old rec room TV did.
class TvFeed extends Control:
	const TICK := "  RATIONS UP 3%  ...  NORTHERN FRONT HOLDING  ...  BLOOD DRIVE AT THE INFIRMARY  ...  TSF PILOT INTAKE: CLASS 2001 REPORTS MONDAY  ...  HANGAR A-12 RESURFACING THIS WEEK  ...  "
	const HEADLINES := ["NORTHERN FRONT HOLDS FOR 40TH DAY", "LASER-CLASS GROUP SIGHTED NEAR THE COAST", "RATION CARDS: NEW ISSUE FROM THE 1ST"]
	var _t := 0.0
	var _rt := 0.0

	func _process(dt: float) -> void:
		_t += dt
		_rt -= dt
		if _rt <= 0.0:
			_rt = 1.0 / 20.0
			queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var k := size.x / 160.0
		var f: Font = Game.font
		var ch := int(_t / 9.0) % 3
		match ch:
			0:
				draw_rect(r, Color(0.12, 0.2, 0.42))
				draw_rect(Rect2(Vector2(8, 10) * k, Vector2(46, 56) * k), Color(0.85, 0.7, 0.55))
				draw_circle(Vector2(31, 28) * k, 10.0 * k, Color(0.95, 0.82, 0.7))
				draw_rect(Rect2(Vector2(26, 44) * k, Vector2(10, 22) * k), Color(0.2, 0.25, 0.4))
				draw_rect(Rect2(Vector2(64, 14) * k, Vector2(88, 22) * k), Color(0.75, 0.15, 0.12))
				draw_string(f, Vector2(68, 29) * k, Lang.t("BASE NEWS"), HORIZONTAL_ALIGNMENT_LEFT, -1, int(9 * k), Color(1, 1, 1))
				draw_string(f, Vector2(64, 50) * k, Lang.t(HEADLINES[int(_t / 27.0) % HEADLINES.size()]), HORIZONTAL_ALIGNMENT_LEFT, 92 * k, int(4.6 * k), Color(1, 1, 1))
				draw_rect(Rect2(0, size.y - 16 * k, size.x, 16 * k), Color(0.92, 0.85, 0.2))
				var fs := int(8 * k)
				var tw := f.get_string_size(Lang.t(TICK), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
				var tx := size.x - fmod(_t * 30.0 * k, tw + size.x)
				draw_string(f, Vector2(tx, size.y - 4 * k), Lang.t(TICK), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.1, 0.1, 0.1))
			1:
				draw_rect(r, Color(0.02, 0.08, 0.06))
				for j in 6:
					draw_line(Vector2(0, j * 16 * k), Vector2(size.x, j * 16 * k), Color(0.1, 0.4, 0.25, 0.6))
				for j in 7:
					var p := Vector2(20 + fmod(j * 41.0, 120.0), 14 + fmod(j * 27.0, 72.0)) * k
					draw_circle(p, (3.0 + 2.0 * sin(_t * 3.0 + j)) * k, Color(1, 0.25, 0.2, 0.85))
				draw_string(f, Vector2(6, 12) * k, Lang.t("BETA ACTIVITY  -  SECTOR MAP"), HORIZONTAL_ALIGNMENT_LEFT, -1, int(8 * k), Color(0.4, 1, 0.6))
			2:
				draw_rect(r, Color(0.55, 0.8, 1.0))
				draw_rect(Rect2(0, size.y - 26 * k, size.x, 26 * k), Color(0.4, 0.75, 0.35))
				var x := fmod(_t * 25.0, 200.0) * k - 20.0 * k
				draw_circle(Vector2(x, size.y - (34.0 + absf(sin(_t * 6.0)) * 12.0) * k), 9.0 * k, Color(1, 0.6, 0.75))
				draw_circle(Vector2(size.x - 24 * k, 18 * k), 9.0 * k, Color(1, 0.9, 0.3))
		var y := 0.0
		while y < size.y:
			draw_line(Vector2(0, y), Vector2(size.x, y), Color(0, 0, 0, 0.12))
			y += 3.0
		draw_rect(r, Color(1, 1, 1, 0.04 + 0.02 * sin(_t * 17.0)))


## The CRT terminal at the computer desk: a full-screen retro monitor (a chunky military-grey case, curved
## glass, scanlines and a green phosphor glow, a power-on bloom) with a menu of the existing terminals:
## ARCHIVE, PILOT'S MANUAL, MISSION WATCH, and an empty slot kept for the recruit system. Each opens its
## panel inside the CRT's screen in a monospaced font. Esc backs out (or closes); getting up closes it.
## The shader and the overlay exist only while it's open.
class CrtTerminal extends CanvasLayer:
	signal closed
	const SHADER := "res://shaders/crt_screen.gdshader"
	var lounge
	var _screen := Rect2()
	var _menu: VBoxContainer
	var _glass: ColorRect
	var _t := 0.0
	var _closing := false
	var _root: Control
	var _mono: SystemFont
	var _sub := ""  # the open terminal ("" = the menu)

	func _ready() -> void:
		layer = 6
		_mono = SystemFont.new()
		_mono.font_names = PackedStringArray(["Consolas", "Lucida Console", "Courier New", "monospace"])
		var vs := get_viewport().get_visible_rect().size
		var h := vs.y * 0.75
		var w := h * 4.0 / 3.0
		_screen = Rect2((vs.x - w) * 0.5, (vs.y - h) * 0.45, w, h)
		_root = Control.new()
		_root.set_anchors_preset(Control.PRESET_FULL_RECT)
		_root.mouse_filter = Control.MOUSE_FILTER_STOP
		add_child(_root)
		var back := ColorRect.new()  # the room, dark behind the monitor
		back.color = Color(0.0, 0.0, 0.0, 0.82)
		back.set_anchors_preset(Control.PRESET_FULL_RECT)
		_root.add_child(back)
		var case_ := Panel.new()  # the case: chunky military grey
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.32, 0.34, 0.31)
		sb.border_color = Color(0.17, 0.18, 0.17)
		sb.set_border_width_all(4)
		sb.set_corner_radius_all(28)
		sb.shadow_color = Color(0, 0, 0, 0.7)
		sb.shadow_size = 24
		case_.add_theme_stylebox_override("panel", sb)
		case_.position = _screen.position - Vector2(46, 40)
		case_.size = _screen.size + Vector2(92, 120)
		_root.add_child(case_)
		var plate := Label.new()
		plate.text = "TERMINAL  T-3  //  BASE NET"
		plate.add_theme_font_override("font", _mono)
		plate.add_theme_font_size_override("font_size", 14)
		plate.add_theme_color_override("font_color", Color(0.75, 0.76, 0.7))
		plate.position = Vector2(_screen.position.x + 6, _screen.end.y + 24)
		_root.add_child(plate)
		var led := ColorRect.new()
		led.color = Color(0.35, 1.0, 0.45)
		led.size = Vector2(12, 6)
		led.position = Vector2(_screen.end.x - 18, _screen.end.y + 30)
		_root.add_child(led)
		var scr := ColorRect.new()  # the screen's dark glass
		scr.color = Color(0.01, 0.05, 0.02)
		scr.position = _screen.position
		scr.size = _screen.size
		_root.add_child(scr)
		_menu = VBoxContainer.new()
		_menu.position = _screen.position + Vector2(48, 42)
		_menu.size = _screen.size - Vector2(96, 84)
		_menu.add_theme_constant_override("separation", 14)
		_root.add_child(_menu)
		_glass = ColorRect.new()  # scanlines, curvature, glow (crt_screen.gdshader): over the screen, never the game view
		_glass.position = _screen.position
		_glass.size = _screen.size
		_glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if ResourceLoader.exists(SHADER):
			var mat := ShaderMaterial.new()
			mat.shader = load(SHADER)
			mat.set_shader_parameter("rect_uv_size", _screen.size / vs)
			_glass.material = mat
		else:
			_glass.color = Color(0, 0, 0, 0)
		_root.add_child(_glass)
		_show_menu()
		_root.modulate = Color(1, 1, 1, 0)

	func _txt(t: String, sz: int, col := Color(0.45, 1.0, 0.55)) -> Label:
		var l := Label.new()
		l.text = t
		l.add_theme_font_override("font", _mono)
		l.add_theme_font_size_override("font_size", sz)
		l.add_theme_color_override("font_color", col)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		return l

	func _btn(t: String, cb: Callable, on := true) -> Button:
		var b := Button.new()
		b.text = t
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_override("font", _mono)
		b.add_theme_font_size_override("font_size", 22)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.05, 0.2, 0.08, 0.6)
		sb.border_color = Color(0.3, 0.9, 0.4, 0.8)
		sb.set_border_width_all(1)
		sb.set_content_margin_all(8)
		var hv := sb.duplicate() as StyleBoxFlat
		hv.bg_color = Color(0.15, 0.45, 0.2, 0.8)
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_stylebox_override("hover", hv)
		b.add_theme_stylebox_override("focus", hv)
		b.add_theme_stylebox_override("pressed", hv)
		b.add_theme_color_override("font_color", Color(0.5, 1.0, 0.6) if on else Color(0.3, 0.5, 0.35))
		b.disabled = not on
		b.pressed.connect(cb)
		return b

	func _show_menu() -> void:
		_sub = ""
		_menu.visible = true
		for c in _menu.get_children():
			c.queue_free()
		_menu.add_child(_txt("BASE NET  //  PILOT TERMINAL", 26))
		_menu.add_child(_txt("> SELECT A SERVICE_", 18, Color(0.35, 0.85, 0.45)))
		_menu.add_child(_btn("[1] ARCHIVE ......... the war, the BETA", func(): _open("archive")))
		_menu.add_child(_btn("[2] PILOT'S MANUAL .. how to fly, how to live", func(): _open("manual")))
		var live: bool = not MissionWatch.sortie_keys().is_empty()
		_menu.add_child(_btn("[3] MISSION WATCH ... " + ("SORTIE IN PROGRESS" if live else "no sortie out"), func(): _open("watch")))
		_menu.add_child(_btn("[4] RECRUITMENT ..... %d VACANC%s, the wing's candidates" % [Recruitment.vacancies(), "Y" if Recruitment.vacancies() == 1 else "IES"], func(): _open("recruit")))
		_menu.add_child(_txt("\nEsc  back / log off", 16, Color(0.3, 0.7, 0.4)))
		var first := _menu.get_child(2) as Button
		if first != null:
			first.call_deferred("grab_focus")

	## A terminal's own panel, opened by the lounge, moved into the CRT's screen and set in the mono font.
	func _open(what: String) -> void:
		var L = lounge
		_sub = what
		_menu.visible = false  # (the terminal's panel fills the screen)
		match what:
			"archive":
				L._arch_cat = 0
				L._arch_page = 0
				L._open_archive()
			"manual":
				L._arch_cat = 1
				L._arch_page = 0
				L._open_archive()
			"watch":
				L._open_watch()
			"recruit":
				L.open_recruitment()  # (THE TWO-FLIGHT WING: the board's RECRUITMENT tab: scripts/board_wing_tabs.gd)
		var p: Control = L.panel
		if p == null:
			_show_menu()
			return
		p.reparent(_root)
		_root.move_child(p, _glass.get_index())  # (under the glass: the scanlines run over it)
		p.add_theme_font_override("font", _mono)
		_mono_all(p)
		var sz := p.get_combined_minimum_size()
		var sc := minf(1.0, minf((_screen.size.x - 40.0) / maxf(sz.x, 1.0), (_screen.size.y - 40.0) / maxf(sz.y, 1.0)))
		p.scale = Vector2(sc, sc)
		p.position = _screen.position + Vector2(20, 20)

	func _mono_all(n: Node) -> void:
		if n is Label or n is Button or n is RichTextLabel:
			(n as Control).add_theme_font_override("font", _mono)
			if n is RichTextLabel:
				(n as Control).add_theme_font_override("normal_font", _mono)
		for c in n.get_children():
			_mono_all(c)

	func _process(dt: float) -> void:
		_t += dt
		if _closing:  # power off: collapse to a line
			var e := clampf(_t / 0.2, 0.0, 1.0)
			_root.scale = Vector2(1.0, maxf(0.01, 1.0 - e))
			_root.pivot_offset = _screen.get_center()
			if e >= 1.0:
				queue_free()
			return
		var b := clampf(_t / 0.3, 0.0, 1.0)  # power on: bloom
		_root.modulate = Color(1.0 + (1.0 - b) * 1.5, 1.0 + (1.0 - b) * 1.5, 1.0 + (1.0 - b) * 1.5, b)
		if _sub != "" and lounge.panel == null:  # its own CLOSE: back to the menu
			_show_menu()

	func _unhandled_input(event: InputEvent) -> void:
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			if _sub != "":
				lounge._close_panel()
				_show_menu()
			else:
				closed.emit()
				close()

	func close() -> void:
		if _closing:
			return
		if _sub != "" and lounge.panel != null:
			lounge._close_panel()
		_closing = true
		_t = 0.0
