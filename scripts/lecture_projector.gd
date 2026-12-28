class_name LectureProjector
extends Node2D
## The lecture hall's big screen (LoungeLobby.SCREEN): a projector for anything that wants a wall to
## show it on, now and later (lectures, training slides, footage, briefings). Drawn in code over the
## painted screen: a slim frame, the pale projection surface with its light falloff, and the content.
##
## API (all of it also works with nobody watching: it only draws while on camera):
##   show_slides(slides, start = 0)   slides: [{"title", "body", "graphic" (a LoreGraphic kind),
##                                    "image" (res:// texture path), "caption", "jp"}]
##   next_slide() / prev_slide() / goto(i)
##   show_lore(cat, page)             a data/lore.json page (the lectern, the ARCHIVE terminals)
##   show_texture(tex, caption = "")  any picture
##   play_video(stream, loop = false) a VideoStream on the screen (stop_video())
##   show_briefing(mission, slide)    a mission's tactical slides (the briefing room's Projector)
##   idle()                           the standby card;   off()   the bare screen
##   state() / apply(state)           a small dictionary of what's showing (the lounge sends it to
##                                    the other pilots: lounge message "proj")
## signal changed(state)             whenever what's showing changes (the lounge forwards it).

signal changed(state: Dictionary)

const INK := Color(0.12, 0.16, 0.24)
const INK_DIM := Color(0.3, 0.36, 0.46)
const ACCENT := Color(0.72, 0.16, 0.12)
const AMBER := Color(0.85, 0.55, 0.12)
const SURFACE := Color(0.93, 0.92, 0.88)
const FRAME := Color(0.1, 0.12, 0.17)

var rect := Rect2(0, 0, 408, 168)  # the screen, in the lounge's (lobby) coordinates
var kind := "idle"  # idle, off, slides, lore, texture, video, briefing
var slides: Array = []
var index := 0
var lore_cat := -1
var lore_page := -1
var caption := ""
var _tex: Texture2D
var _graphic: LoreGraphic
var _video: VideoStreamPlayer
var _brief: Projector
var _t := 0.0
var _scroll := 0.0
var _lore: Array = []
var _redraw_t := 0.0
var _live := false  # on camera: drawing and animating


func _init(screen: Rect2) -> void:
	rect = screen
	z_index = 0


func _ready() -> void:
	_graphic = LoreGraphic.new()
	_graphic.visible = false
	_graphic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_graphic)
	set_process(false)


## The lounge calls this a few times a second: start or stop drawing as the screen comes on / off camera.
func set_live(on: bool) -> void:
	if on == _live:
		return
	_live = on
	set_process(on)
	if _video != null:
		_video.paused = not on
	if _brief != null:
		_brief.set_process(on)
		_brief.visible = on and kind == "briefing"
	_layout_graphic()
	queue_redraw()


# --- what to show ---

func idle() -> void:
	_show("idle")


func off() -> void:
	_show("off")


func show_slides(s: Array, start := 0) -> void:
	slides = s
	index = clampi(start, 0, maxi(0, s.size() - 1))
	_show("slides")


func next_slide() -> void:
	goto(index + 1)


func prev_slide() -> void:
	goto(index - 1)


func goto(i: int) -> void:
	if kind == "lore":
		var pages := _lore_pages(lore_cat)
		if pages.is_empty():
			return
		show_lore(lore_cat, posmod(i, pages.size()))
		return
	if slides.is_empty():
		return
	index = posmod(i, slides.size())
	_show(kind)


func show_lore(cat: int, page: int) -> void:
	var pages := _lore_pages(cat)
	if pages.is_empty():
		return
	lore_cat = cat
	lore_page = posmod(page, pages.size())
	index = lore_page
	var pg: Dictionary = pages[lore_page]
	slides = [{"title": String(pg.get("title", "")), "jp": String(pg.get("jp", "")), "body": String(pg.get("body", "")), "graphic": String(pg.get("graphic", "")),
		"caption": "%s  -  %d / %d" % [String(_lore[cat].get("title", "")), lore_page + 1, pages.size()]}]
	_show("lore")


func show_texture(tex: Texture2D, cap := "") -> void:
	_tex = tex
	caption = cap
	_show("texture")


func play_video(stream: VideoStream, loop := false) -> void:
	if _video == null:
		_video = VideoStreamPlayer.new()
		_video.expand = true
		_video.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_video)
	var inner := _inner()
	_video.position = inner.position
	_video.size = inner.size
	_video.stream = stream
	_video.loop = loop
	_video.play()
	_show("video")


func stop_video() -> void:
	if _video != null:
		_video.stop()
		_video.visible = false
	if kind == "video":
		idle()


func show_briefing(mission: Dictionary, slide: int) -> void:
	if _brief == null:
		_brief = Projector.new()
		add_child(_brief)
	_brief.area = _inner()
	_brief.mission = mission
	_brief.phase = "launch"
	_brief.show_slide(slide)
	_show("briefing")


func state() -> Dictionary:
	return {"k": kind, "c": lore_cat, "p": lore_page, "i": index}


## Show what another pilot's lectern put up (lore and standby travel; slides and pictures are local).
func apply(st: Dictionary) -> void:
	match String(st.get("k", "idle")):
		"lore":
			show_lore(int(st.get("c", 0)), int(st.get("p", 0)))
		"off":
			off()
		_:
			idle()


func _show(k: String) -> void:
	var was := kind
	kind = k
	_scroll = 0.0
	_t = 0.0
	if _video != null and k != "video":
		_video.stop()
		_video.visible = false
	elif _video != null:
		_video.visible = true
	if _brief != null:
		_brief.visible = k == "briefing" and _live
	_layout_graphic()
	queue_redraw()
	if was != k or k in ["lore", "slides"]:
		changed.emit(state())


func _lore_pages(cat: int) -> Array:
	if _lore.is_empty():
		var d = Mods.read_json("res://data/lore.json")
		_lore = d["categories"] if d is Dictionary else []
	if cat < 0 or cat >= _lore.size():
		return []
	return _lore[cat]["pages"]


func _slide() -> Dictionary:
	return slides[index] if index < slides.size() else {}


func _inner() -> Rect2:
	return rect.grow(-6.0)


## The infographic (LoreGraphic, 560x250 as the ARCHIVE draws it) shrunk onto the right of the screen.
func _layout_graphic() -> void:
	var g := String(_slide().get("graphic", "")) if kind in ["lore", "slides"] else ""
	_graphic.visible = g != "" and _live
	if g == "" or not _live:
		return
	var inner := _inner()
	var s := minf((inner.size.x * 0.47) / 560.0, (inner.size.y - 30.0) / 250.0)
	_graphic.size = Vector2(560, 250)
	_graphic.scale = Vector2(s, s)
	_graphic.position = Vector2(inner.end.x - 560.0 * s - 4.0, inner.position.y + 22.0)
	_graphic.show_kind(g)


func _process(dt: float) -> void:
	_t += dt
	_scroll += dt
	_redraw_t -= dt
	if _redraw_t <= 0.0:  # (10 Hz: the light, the scroll, the clock; nothing here needs 60)
		_redraw_t = 0.1
		queue_redraw()


# --- drawing ---

func _draw() -> void:
	if not _live:
		return
	var f: Font = Game.font
	var r := rect
	# The frame, the surface, the light (brightest in the middle, a faint warm hotspot).
	draw_rect(r.grow(4.0), Color(0, 0, 0, 0.35))
	draw_rect(r.grow(3.0), FRAME)
	draw_rect(Rect2(r.position.x - 3, r.position.y - 3, r.size.x + 6, 2), Color(0.32, 0.36, 0.44))
	var inner := _inner()
	draw_rect(r, Color(0.16, 0.17, 0.2))
	var lit := kind != "off"
	draw_rect(inner, SURFACE if lit else Color(0.62, 0.62, 0.6))
	if lit:
		var c := inner.get_center()
		for k in 4:  # soft falloff to the edges
			var g := inner.grow(-k * 10.0)
			draw_rect(g, Color(1, 0.97, 0.88, 0.05))
		draw_rect(Rect2(inner.position, Vector2(inner.size.x, 3)), Color(0, 0, 0, 0.08))
		var flick := 0.03 * sin(_t * 23.0) * sin(_t * 7.0)
		draw_rect(inner, Color(1, 1, 1, 0.04 + flick))
		draw_circle(c, inner.size.y * 0.45, Color(1, 0.95, 0.8, 0.05))
	match kind:
		"idle":
			_draw_idle(f, inner)
		"lore", "slides":
			_draw_slide(f, inner, _slide())
		"texture":
			if _tex != null:
				var ts := _tex.get_size()
				var s := minf(inner.size.x / ts.x, (inner.size.y - (16.0 if caption != "" else 0.0)) / ts.y)
				var sz := ts * s
				draw_texture_rect(_tex, Rect2(inner.position + Vector2((inner.size.x - sz.x) * 0.5, 2), sz), false)
			if caption != "":
				_text(f, Vector2(inner.position.x + 8, inner.end.y - 5), caption, 8, INK_DIM)
		"video", "briefing":
			pass  # (children draw it)
	# The projector's beam edge: a faint warm line at the top, and dust.
	if lit:
		for k in 5:
			var dx := fmod(_t * (6.0 + k * 3.0) + k * 97.0, inner.size.x)
			var dy := fmod(_t * (3.0 + k) + k * 41.0, inner.size.y)
			draw_circle(inner.position + Vector2(dx, dy), 0.8, Color(1, 1, 1, 0.25))


func _draw_idle(f: Font, inner: Rect2) -> void:
	var c := inner.get_center()
	# A crest: the base's wings (as on the hub's mess table), drawn plainly.
	var w := 46.0
	var crest := c + Vector2(0, -26)
	for side in [-1.0, 1.0]:
		for k in 3:
			var y := crest.y - 4.0 + k * 6.0
			draw_line(Vector2(crest.x + side * 8.0, y), Vector2(crest.x + side * (w - k * 10.0), y - 6.0 + k * 2.0), AMBER, 3.0)
	draw_colored_polygon(PackedVector2Array([crest + Vector2(0, -14), crest + Vector2(7, 2), crest + Vector2(0, 12), crest + Vector2(-7, 2)]), ACCENT)
	_text_c(f, c + Vector2(0, 8), "LECTURE HALL", 16, INK)
	_text_c(f, c + Vector2(0, 24), "講 義 室", 11, INK_DIM)
	var pages := _lore_pages(0) + _lore_pages(1)
	if not pages.is_empty():
		var k := int(_t / 5.0) % pages.size()
		_text_c(f, c + Vector2(0, 46), "TODAY:  " + String(pages[k].get("title", "")), 9, ACCENT)
	var tm := Time.get_time_dict_from_system()
	_text(f, Vector2(inner.end.x - 44, inner.position.y + 12), "%02d:%02d" % [tm["hour"], tm["minute"]], 9, INK_DIM)
	_text(f, Vector2(inner.position.x + 6, inner.position.y + 12), "STANDBY", 8, INK_DIM)


func _draw_slide(f: Font, inner: Rect2, s: Dictionary) -> void:
	if s.is_empty():
		return
	var x := inner.position.x + 8.0
	var y := inner.position.y + 15.0
	draw_rect(Rect2(inner.position.x, inner.position.y, inner.size.x, 21), Color(0.12, 0.16, 0.24, 0.92))
	draw_rect(Rect2(inner.position.x, inner.position.y + 21, inner.size.x, 2), ACCENT)
	_text(f, Vector2(x, y), String(s.get("title", "")), 12, Color(0.95, 0.93, 0.86))
	var jp := String(s.get("jp", ""))
	if jp != "":
		_text(f, Vector2(inner.end.x - 8.0 - f.get_string_size(Lang.t(jp), HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x, y - 1), jp, 9, Color(0.75, 0.78, 0.85))
	# The body: wrapped into the left column (all of it when there's no graphic), scrolling slowly
	# when it runs long, like a lecturer's notes.
	var col_w := inner.size.x - 16.0 if not _graphic.visible else inner.size.x * 0.5 - 14.0
	var body := String(s.get("body", ""))
	var top := inner.position.y + 30.0
	var bottom := inner.end.y - 14.0
	var lines := _wrap(f, body, col_w, 8)
	var lh := 10.0
	var over := maxf(0.0, lines.size() * lh - (bottom - top))
	var off := 0.0
	if over > 0.0:
		var cycle := over / 9.0 + 6.0  # 9 px a second, a pause at each end
		var ph := fmod(_scroll, cycle * 2.0)
		off = clampf((ph - 3.0) * 9.0, 0.0, over) if ph < cycle else clampf(over - (ph - cycle - 3.0) * 9.0, 0.0, over)
	for i in lines.size():
		var ly := top + 8.0 + i * lh - off
		if ly < top + 4.0 or ly > bottom:
			continue
		_text(f, Vector2(x, ly), lines[i], 8, INK)
	var cap := String(s.get("caption", ""))
	if cap != "":
		_text(f, Vector2(x, inner.end.y - 4.0), cap, 7, INK_DIM)
	if s.has("image") and ResourceLoader.exists(String(s["image"])):
		var tex: Texture2D = load(String(s["image"]))
		var box := Rect2(inner.end.x - inner.size.x * 0.47 - 4.0, top, inner.size.x * 0.47, bottom - top)
		var ts := tex.get_size()
		var sc := minf(box.size.x / ts.x, box.size.y / ts.y)
		draw_texture_rect(tex, Rect2(box.position, ts * sc), false)


func _wrap(f: Font, text: String, w: float, fs: int) -> PackedStringArray:
	var out := PackedStringArray()
	for para in Lang.t(text).split("\n"):
		var line := ""
		for word in Lang.pieces(para, false):
			var t := line + word if line != "" else word.trim_prefix(" ")
			if f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > w and line != "":
				out.append(line)
				line = word.trim_prefix(" ")
			else:
				line = t
		out.append(line)
	return out


func _text(f: Font, at: Vector2, s: String, fs: int, col: Color) -> void:
	draw_string(f, at, Lang.t(s), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func _text_c(f: Font, at: Vector2, s: String, fs: int, col: Color) -> void:
	var tw := f.get_string_size(Lang.t(s), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(f, at - Vector2(tw * 0.5, 0), Lang.t(s), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
