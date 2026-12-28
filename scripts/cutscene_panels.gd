class_name CutscenePanels
extends Control
## A cutscene's 2D layer, drawn INSIDE its picture (a CanvasLayer in the stage's own SubViewport, so the TV's
## VHS / broadcast filter takes it with the 3D): the anime / light-novel side of a cutscene.
##   "cg"     an illustrated still over the whole frame (an event CG): pan / zoom from "from" to "to"
##            ([zoom, centre x, centre y], 0..1 of the image), "fade" s in, "shake" px (720p), "dur" s
##   "fx"     "kind": "speedlines" (radial anime lines; "at" their centre), "flash" (white, or "col"),
##            "impact" (black and white impact frames, flickering), "text" (a big sound effect: "text",
##            "at", "size", "col", "tilt" deg; pops in and shakes), "shake" (the whole frame, "size" px),
##            "bars" (letterbox), all for "dur" s
##   "say"    the dialogue panel, as the lounge's conversation window (scripts/char_chat.gd): the box along
##            the bottom with the speaker's name plate in their accent colour ("accent"), the text typed
##            out ("cps" letters a second), their face on "side" (left / right: "portrait", "talk": its
##            mouth-open frame, flapping while the text types) in a window in the box ("face_crop", "face_x",
##            "face_y" frame it), or "bust": true standing on the box; "secs" up
##   "card"   a title card ("text", lines split by \n), "sub" a subtitle ("who", "text"), as before
## All of it a function of the stage's clock: it scrubs, steps and plays with the rest.

const REF_H := 720.0
const INK := Color(0.99, 0.98, 0.95)
const BOX := Color(0.03, 0.03, 0.06, 0.92)

var stage  # CutsceneStage
var _tex := {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_dt: float) -> void:
	var vs := get_viewport().get_visible_rect().size
	if size != vs:
		size = vs
	queue_redraw()


func tex(path: String) -> Texture2D:
	if path == "":
		return null
	if not _tex.has(path):
		_tex[path] = load(path) if ResourceLoader.exists(path) else null
		if _tex[path] == null:
			push_warning("CutscenePanels: no image %s" % path)
	return _tex[path]


static func _hash(n: float) -> float:
	return fposmod(sin(n * 12.9898) * 43758.5453, 1.0)


func _draw() -> void:
	if stage == null or stage.cs == null:
		return
	var cs: Cutscene = stage.cs
	var t: float = stage.clock
	if size.y < 50.0:
		return  # (no picture yet: a headless run, a viewport not sized)
	var k := size.y / REF_H
	var f: Font = Game.font if Game.font != null else ThemeDB.fallback_font
	var shake := Vector2.ZERO
	for e: Dictionary in cs.events:
		var et := float(e["t"])
		var dur := float(e.get("dur", e.get("secs", 0.0)))
		var w := String(e.get("do", ""))
		if t < et or t > et + dur:
			continue
		var amt := 0.0
		if w == "cg":
			amt = float(e.get("shake", 0.0))
		elif w == "fx" and String(e.get("kind", "")) in ["shake", "text"]:
			amt = float(e.get("size" if String(e["kind"]) == "shake" else "shake", 10.0 if String(e["kind"]) == "shake" else 0.0))
		if amt > 0.0:
			var decay := 1.0 - clampf((t - et) / maxf(dur, 0.01), 0.0, 1.0) * 0.7
			var fr := floorf(t * 30.0)
			shake += Vector2(_hash(fr + et) - 0.5, _hash(fr * 1.7 + et) - 0.5) * 2.0 * amt * k * decay
	# The anchor (a news programme's presenter) under everything: a cut to a full-frame picture covers her.
	for e: Dictionary in cs.events:
		if String(e.get("do", "")) == "anchor" and t >= float(e["t"]) and t <= float(e["t"]) + float(e.get("dur", cs.length)):
			_anchor(e, t - float(e["t"]), float(e.get("dur", cs.length - float(e["t"]))), shake)
	# The stills (the latest one up on top; the one before shows through while it fades in).
	var cgs: Array = []
	for e: Dictionary in cs.events:
		if String(e.get("do", "")) == "cg" and t >= float(e["t"]) and t <= float(e["t"]) + float(e.get("dur", 3.0)):
			cgs.append(e)
	for e: Dictionary in cgs:
		var u := clampf((t - float(e["t"])) / maxf(float(e.get("dur", 3.0)), 0.01), 0.0, 1.0)
		var fade := float(e.get("fade", 0.0))
		var a := clampf((t - float(e["t"])) / fade, 0.0, 1.0) if fade > 0.0 else 1.0
		var fo := float(e.get("fade_out", 0.0))
		if fo > 0.0:
			a *= clampf((float(e["t"]) + float(e.get("dur", 3.0)) - t) / fo, 0.0, 1.0)
		_cg(tex(String(e.get("image", ""))), e, u, a, shake)
		if String(e.get("image", "")) == "" or tex(String(e.get("image", ""))) == null:
			_placeholder(e, a, k, f)
	# The broadcast's layers (a news programme): the anchor, the over-the-shoulder box, the lower third, the ticker.
	for e: Dictionary in cs.events:
		var w := String(e.get("do", ""))
		if not w in ["box", "lower", "ticker"]:
			continue
		var et := float(e["t"])
		var dur := float(e.get("dur", cs.length - et))
		if t < et or t > et + dur:
			continue
		match w:
			"box":
				_news_box(e, t - et, dur, k, f)
			"lower":
				_lower_third(e, t - et, dur, k, f)
			"ticker":
				_ticker(e, t - et, k, f)
	# The effects.
	for e: Dictionary in cs.events:
		if String(e.get("do", "")) != "fx":
			continue
		var et := float(e["t"])
		var dur := float(e.get("dur", 0.5))
		if t < et or t > et + dur:
			continue
		_fx(e, t - et, dur, k, f, shake)
	# The title card, the subtitle, the dialogue panel.
	var o: Dictionary = stage.overlay_at(t)
	if o["card"] != "":
		var ck := float(o["card_k"])
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.55 * ck))
		var lines := String(o["card"]).split("\n")
		for i in lines.size():
			var fs := int((40 if i == 0 else 24) * k)
			var tw := f.get_string_size(Lang.t(lines[i]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			draw_string(f, Vector2(size.x * 0.5 - tw * 0.5, size.y * 0.47 + i * 44 * k), Lang.t(lines[i]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, ck) if i == 0 else Color(1.0, 0.72, 0.28, ck))
	if o["sub"] != "":
		var txt := (String(o["who"]) + ":  " if o["who"] != "" else "") + String(o["sub"])
		var fs := int(26 * k)
		var tw := f.get_string_size(Lang.t(txt), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var p := Vector2(size.x * 0.5 - tw * 0.5, size.y - 60 * k)
		draw_rect(Rect2(p - Vector2(12 * k, fs + 6 * k), Vector2(tw + 24 * k, fs + 18 * k)), Color(0, 0, 0, 0.6))
		draw_string(f, p, Lang.t(txt), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 0.92))
	for e: Dictionary in cs.events:
		if String(e.get("do", "")) == "say" and t >= float(e["t"]) and t <= float(e["t"]) + float(e.get("secs", 3.0)):
			_say(e, t - float(e["t"]), k, f)
	for e: Dictionary in cs.events:
		if String(e.get("do", "")) == "face" and t >= float(e["t"]) and t <= float(e["t"]) + float(e.get("secs", 3.0)):
			_face(e, t - float(e["t"]), k, f)


## "face": the trailer's cockpit face-cam (the Developer 2026-11-07: "cuts to a cockpit view of a pilots face as they say
## their lines, maybe taking up the top right half of screen as a GPT image faded over the game scene"): "image" in the
## top right ("rect" [x, y, w, h] of the frame, default the top-right quarter and a bit), its edges feathered into the
## action ("feather" 0..0.5 of the box), a slow push-in ("zoom" [from, to]), a faint scanline and flicker ("shake" px in
## combat), the speaker's name plate in their "accent" and the line as a subtitle ("who", "text") along the bottom.
## "fade" / "fade_out" s; "secs" up.
func _face(e: Dictionary, age: float, k: float, f: Font) -> void:
	var secs := float(e.get("secs", 3.0))
	var fi := float(e.get("fade", 0.35))
	var fo := float(e.get("fade_out", 0.45))
	var a := clampf(age / maxf(fi, 0.01), 0.0, 1.0) * clampf((secs - age) / maxf(fo, 0.01), 0.0, 1.0)
	a = a * a * (3.0 - 2.0 * a)
	var accent: Color = Color.html(String(e.get("accent", "#ffbf4d")))
	var tx := tex(String(e.get("image", "")))
	var rr: Array = e.get("rect", [0.6, 0.09, 0.4, 0.42])  # (the top-right corner, under the letterbox; the Developer 2026-11-07: "move the talking portrait top right")
	var box := Rect2(float(rr[0]) * size.x, float(rr[1]) * size.y, float(rr[2]) * size.x, float(rr[3]) * size.y)
	var fr := floorf(stage.clock * 30.0)
	var sh := float(e.get("shake", 0.0)) * k
	# "style": "flashback" (the Developer 2026-11-07: the opening's lines "in a flashback style"): a memory, not a feed:
	# warm and soft, a wider feather, no scanlines or flicker, a gentle glow breathing over it.
	var fb := String(e.get("style", "")) == "flashback"
	var tint := Color(1.06, 0.96, 0.84) if fb else Color(1, 1, 1)
	if sh > 0.0:
		box.position += Vector2(_hash(fr + 0.3) - 0.5, _hash(fr * 1.3 + 0.7) - 0.5) * 2.0 * sh
	if tx != null:
		# (the source window: cover the box, pushed in over the line, centred on "focus" [x, y] of the image)
		var u := clampf(age / maxf(secs, 0.01), 0.0, 1.0)
		var zz: Array = e.get("zoom", [1.0, 1.07])
		var zoom := lerpf(float(zz[0]), float(zz[1]), u)
		var ts := tx.get_size()
		var cover := maxf(box.size.x / ts.x, box.size.y / ts.y) * zoom
		var sw := box.size / cover
		var fc: Array = e.get("focus", [0.5, 0.45])
		var so := Vector2(clampf(float(fc[0]) * ts.x - sw.x * 0.5, 0.0, ts.x - sw.x), clampf(float(fc[1]) * ts.y - sw.y * 0.5, 0.0, ts.y - sw.y))
		# (a 4x4 grid of vertices, alpha 0 on the outer ring: the picture melts into the action at its edges)
		var fe := float(e.get("feather", 0.32 if fb else 0.22))
		var stops := [0.0, fe, 1.0 - fe, 1.0]
		var flick := 1.0 if fb else 0.94 + 0.06 * _hash(fr * 0.91)
		for j in 3:
			for i in 3:
				var pts := PackedVector2Array()
				var uvs := PackedVector2Array()
				var cols := PackedColorArray()
				for c: Vector2i in [Vector2i(i, j), Vector2i(i + 1, j), Vector2i(i + 1, j + 1), Vector2i(i, j + 1)]:
					var gx: float = stops[c.x]
					var gy: float = stops[c.y]
					pts.append(box.position + Vector2(gx, gy) * box.size)
					uvs.append((so + Vector2(gx, gy) * sw) / ts)
					# (an edge on the frame's own edge isn't feathered: it runs off the screen)
					var ax_ok: bool = c.x in [1, 2] or (c.x == 3 and box.end.x >= size.x - 1.0) or (c.x == 0 and box.position.x <= 1.0)
					var ay_ok: bool = c.y in [1, 2] or (c.y == 0 and box.position.y <= 1.0) or (c.y == 3 and box.end.y >= size.y - 1.0)
					cols.append(Color(flick * tint.r, flick * tint.g, flick * tint.b, (1.0 if ax_ok and ay_ok else 0.0) * a))
				draw_polygon(pts, cols, uvs, tx)
		if fb:  # (the memory's haze: a soft warm bloom over the middle, breathing)
			var gl := 0.10 + 0.04 * sin(stage.clock * 1.7)
			var c0 := box.get_center()
			for ri in 6:
				var rad := box.size.y * (0.18 + 0.07 * ri)
				draw_circle(c0, rad, Color(1.0, 0.9, 0.75, gl * a / 6.0))
		# (scanlines, faint: a camera feed, not a window)
		var step := maxf(3.0 * k, 2.0)
		var y := box.position.y + fe * box.size.y * 0.5
		while not fb and y < box.end.y - fe * box.size.y * 0.5:
			draw_line(Vector2(box.position.x + box.size.x * fe * 0.6, y), Vector2(box.end.x, y), Color(0, 0, 0, 0.10 * a), 1.0)
			y += step
	# The name plate, under the picture's left feather, and the line along the bottom of the frame.
	var who := String(e.get("who", ""))
	var pfs := int(24 * k)
	if who != "":
		var pw := f.get_string_size(Lang.t(who), HORIZONTAL_ALIGNMENT_LEFT, -1, pfs).x + 36 * k
		var pr := Rect2(box.position.x + box.size.x * 0.2, box.end.y - box.size.y * 0.2, pw, 34 * k)
		var ps := StyleBoxFlat.new()
		ps.bg_color = Color(accent, 0.92 * a)
		ps.set_corner_radius_all(int(6 * k))
		draw_style_box(ps, pr)
		draw_string(f, pr.position + Vector2(18 * k, pr.size.y * 0.5 + pfs * 0.36), Lang.t(who), HORIZONTAL_ALIGNMENT_LEFT, -1, pfs, Color(0.04, 0.03, 0.06, a))
	var txt := String(e.get("text", ""))
	if txt != "":
		var fs := int(float(e.get("size", 30.0)) * k)
		var lines := _wrap(f, txt, size.x * 0.7, fs)
		var y0 := size.y - 40 * k - (lines.size() - 1) * fs * 1.3
		for ln in lines:
			var tw := f.get_string_size(Lang.t(ln), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var p := Vector2(size.x * 0.5 - tw * 0.5, y0)
			draw_string_outline(f, p, Lang.t(ln), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, int(6 * k) + 1, Color(0, 0, 0, 0.85 * a))
			draw_string(f, p, Lang.t(ln), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 0.94, a))
			y0 += fs * 1.3


## "anchor": a presenter at her desk (a still, "base", with "talk" (mouth open) and "blink" frames that differ from it
## only there): her mouth from the read's own speech envelope ("lips": 0..9 at 15 a second from "lip_t", the
## voice's start: tools/voice/news_split.py), a blink every few seconds (seeded, never mid-word), a slow push-in
## ("from" / "to" as a cg's).
func _anchor(e: Dictionary, age: float, dur: float, shake: Vector2) -> void:
	var img := String(e.get("base", ""))
	var lips: Array = e.get("lips", [])
	var lt: float = float(stage.clock) - float(e.get("lip_t", e["t"]))
	var li := int(lt * 15.0)
	var talking := li >= 0 and li < lips.size() and int(lips[li]) >= int(e.get("open_at", 3))
	if talking:
		img = String(e.get("talk", img))
	else:
		# (a blink: 0.13 s, every 2.6-5.2 s, from a hash of which one it is)
		var period := 3.9
		var n := floorf(age / period)
		var off := _hash(n * 3.7 + 1.1) * 2.6
		var bt := age - n * period - off
		if bt >= 0.0 and bt < 0.13:
			img = String(e.get("blink", img))
	var u := clampf(age / maxf(dur, 0.01), 0.0, 1.0)
	_cg(tex(img), e, u, 1.0, shake)


## "box": the over-the-shoulder picture ("image") in a framed box at "rect" [x, y, w, h] (0..1 of the frame); "censored":
## true (any picture of the BETA: the Wartime Information Act) draws it withheld instead: black, hatched, stamped.
func _news_box(e: Dictionary, age: float, dur: float, k: float, f: Font) -> void:
	var rr: Array = e.get("rect", [0.05, 0.1, 0.38, 0.4])
	var r := Rect2(float(rr[0]) * size.x, float(rr[1]) * size.y, float(rr[2]) * size.x, float(rr[3]) * size.y)
	var a := clampf(age / 0.25, 0.0, 1.0) * clampf((dur - age) / 0.25, 0.0, 1.0)
	var grow := lerpf(0.92, 1.0, clampf(age / 0.25, 0.0, 1.0))
	r = Rect2(r.get_center() - r.size * grow * 0.5, r.size * grow)
	draw_rect(r.grow(5.0 * k), Color(0.92, 0.93, 0.96, a))
	if bool(e.get("censored", false)):
		draw_rect(r, Color(0.02, 0.02, 0.03, a))
		var step := 14.0 * k
		var x := -r.size.y
		while x < r.size.x:
			var p0 := r.position + Vector2(x, r.size.y)
			var p1 := r.position + Vector2(x + r.size.y, 0)
			var c0 := Vector2(clampf(p0.x, r.position.x, r.end.x), p0.y - (clampf(p0.x, r.position.x, r.end.x) - p0.x))
			var c1 := Vector2(clampf(p1.x, r.position.x, r.end.x), p1.y + (p1.x - clampf(p1.x, r.position.x, r.end.x)))
			draw_line(c0, c1, Color(0.6, 0.1, 0.1, 0.35 * a), 2.0 * k)
			x += step
		var lines: Array = e.get("withheld", ["IMAGE WITHHELD", "WARTIME INFORMATION ACT", "MINISTRY OF INFORMATION"])  # (BWS World News: its own)
		for i in lines.size():
			var fs := int((30 if i == 0 else 16) * k)
			var tw := f.get_string_size(Lang.t(lines[i]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			draw_string(f, Vector2(r.get_center().x - tw * 0.5, r.get_center().y - 10 * k + i * 30 * k), Lang.t(lines[i]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.95, 0.3, 0.25, a) if i == 0 else Color(0.85, 0.85, 0.85, a))
	else:
		var tx := tex(String(e.get("image", "")))
		if tx != null:
			var ts := tx.get_size()
			var sc := maxf(r.size.x / ts.x, r.size.y / ts.y)
			var src := Rect2((ts - r.size / sc) * 0.5, r.size / sc)
			draw_texture_rect_region(tx, r, src, Color(1, 1, 1, a))
	var lbl := String(e.get("label", ""))
	if lbl != "":
		var fs := int(18 * k)
		var tw := f.get_string_size(Lang.t(lbl), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var lr := Rect2(r.position.x, r.end.y - 30 * k, tw + 24 * k, 30 * k)
		draw_rect(lr, Color(Color.html(String(e.get("col", "#bf1414"))), 0.92 * a))  # ("col": a channel's own colour)
		draw_string(f, lr.position + Vector2(12 * k, 21 * k), Lang.t(lbl), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, a))


## "lower": the lower-third headline ("title", "sub"), slid in from the left.
func _lower_third(e: Dictionary, age: float, dur: float, k: float, f: Font) -> void:
	var slide := 1.0 - pow(1.0 - clampf(age / 0.35, 0.0, 1.0), 3.0)
	var out := clampf((dur - age) / 0.3, 0.0, 1.0)
	var w := size.x * 0.62
	var x := -w + (w + size.x * 0.04) * slide
	var y := size.y * 0.74
	var col: Color = Color.html(String(e.get("col", "#b3121a")))
	draw_rect(Rect2(x, y, w, 46 * k), Color(col, 0.95 * out))
	draw_rect(Rect2(x, y + 46 * k, w * 0.8, 30 * k), Color(0.05, 0.08, 0.18, 0.9 * out))
	var title := String(e.get("title", ""))
	var tfs := int(28 * k)
	while tfs > 10 and f.get_string_size(Lang.t(title), HORIZONTAL_ALIGNMENT_LEFT, -1, tfs).x > w - 36 * k:
		tfs -= 1  # (a long headline set smaller, never clipped)
	draw_string(f, Vector2(x + 18 * k, y + 23 * k + tfs * 0.36), Lang.t(title), HORIZONTAL_ALIGNMENT_LEFT, -1, tfs, Color(1, 1, 1, out))
	draw_string(f, Vector2(x + 18 * k, y + 68 * k), Lang.t(String(e.get("sub", ""))), HORIZONTAL_ALIGNMENT_LEFT, w * 0.8 - 30 * k, int(18 * k), Color(0.86, 0.9, 1.0, out))


## "ticker": the scrolling news strip along the bottom ("items", "speed" px a second at 720p) and the channel's clock
## bug top right ("clock": "19:04", ticking from there).
func _ticker(e: Dictionary, age: float, k: float, f: Font) -> void:
	var h := 38.0 * k
	var y := size.y - h
	draw_rect(Rect2(0, y, size.x, h), Color(0.02, 0.05, 0.16, 0.95))
	var tag := String(e.get("tag", "TNS"))
	var tag_w := f.get_string_size(Lang.t(tag), HORIZONTAL_ALIGNMENT_LEFT, -1, int(22 * k)).x + 28 * k
	var items: Array = e.get("items", [])
	var line := "    ◆    ".join(items) + "    ◆    "
	var fs := int(20 * k)
	var lw := f.get_string_size(Lang.t(line), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var x := size.x - fmod(age * float(e.get("speed", 110.0)) * k, lw + size.x)
	draw_string(f, Vector2(x, y + 26 * k), Lang.t(line), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 0.95, 0.75))
	if x + lw < size.x:
		draw_string(f, Vector2(x + lw, y + 26 * k), Lang.t(line), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 0.95, 0.75))
	draw_rect(Rect2(0, y, tag_w, h), Color.html(String(e.get("col", "#bf1414"))))  # ("col": a channel's own colour)
	draw_string(f, Vector2(14 * k, y + 27 * k), Lang.t(tag), HORIZONTAL_ALIGNMENT_LEFT, -1, int(22 * k), Color.WHITE)
	var clk := String(e.get("clock", ""))
	if clk != "":
		var hm := clk.split(":")
		var mins := int(hm[0]) * 60 + int(hm[1]) + int(age / 60.0)
		var txt := "%02d:%02d" % [(mins / 60) % 24, mins % 60]
		var cfs := int(26 * k)
		var cw := f.get_string_size(Lang.t(txt), HORIZONTAL_ALIGNMENT_LEFT, -1, cfs).x
		var cr := Rect2(size.x - cw - 58 * k, 26 * k, cw + 30 * k, 40 * k)
		draw_rect(cr, Color(0.02, 0.05, 0.16, 0.8))
		draw_string(f, cr.position + Vector2(15 * k, 30 * k), Lang.t(txt), HORIZONTAL_ALIGNMENT_LEFT, -1, cfs, Color.WHITE)


## A still not drawn yet (a storyboard's animatic): what it will show, written on the frame.
func _placeholder(e: Dictionary, a: float, k: float, f: Font) -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.13, 0.13, 0.16, a))
	draw_rect(Rect2(size * 0.03, size * 0.94), Color(1, 1, 1, 0.25 * a), false, 2.0)
	var lines := _wrap(f, String(e.get("label", "STILL")), size.x * 0.8, int(30 * k))
	var y := size.y * 0.5 - lines.size() * 20.0 * k
	draw_string(f, Vector2(size.x * 0.1, y - 40 * k), Lang.t("STORYBOARD  -  STILL TO BE DRAWN"), HORIZONTAL_ALIGNMENT_LEFT, -1, int(18 * k), Color(1.0, 0.72, 0.28, a))
	for ln in lines:
		draw_string(f, Vector2(size.x * 0.1, y), Lang.t(ln), HORIZONTAL_ALIGNMENT_LEFT, -1, int(30 * k), Color(1, 1, 1, 0.85 * a))
		y += 40.0 * k


## A still, covering the frame (cropped to fill, never letterboxed), Ken Burns from "from" to "to".
func _cg(tx: Texture2D, e: Dictionary, u: float, a: float, shake: Vector2) -> void:
	if tx == null:
		return
	var fr: Array = e.get("from", [1.0, 0.5, 0.5])
	var to: Array = e.get("to", fr)
	var eu := u * u * (3.0 - 2.0 * u) if String(e.get("ease", "smooth")) == "smooth" else u
	var zoom := lerpf(float(fr[0]), float(to[0]), eu)
	var cx := lerpf(float(fr[1]), float(to[1]), eu)
	var cy := lerpf(float(fr[2]), float(to[2]), eu)
	var ts := tx.get_size()
	var cover := maxf(size.x / ts.x, size.y / ts.y) * zoom * 1.02  # (a hair over: a shake never shows the edge)
	if bool(e.get("fit", false)):  # (the whole picture in the frame, bars round it: a card whose words reach its edges)
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, a))
		var fit := minf(size.x / ts.x, size.y / ts.y) * zoom
		var fs := ts * fit
		draw_texture_rect(tx, Rect2((size - fs) * 0.5 + shake, fs), false, Color(1, 1, 1, a))
		return
	var ds := ts * cover
	var pos := size * 0.5 - Vector2(cx * ds.x, cy * ds.y) + shake
	pos.x = clampf(pos.x, size.x - ds.x, 0.0)
	pos.y = clampf(pos.y, size.y - ds.y, 0.0)
	draw_texture_rect(tx, Rect2(pos, ds), false, Color(1, 1, 1, a))


func _fx(e: Dictionary, age: float, dur: float, k: float, f: Font, shake: Vector2) -> void:
	var kind := String(e.get("kind", ""))
	var u := clampf(age / maxf(dur, 0.01), 0.0, 1.0)
	var at: Array = e.get("at", [0.5, 0.5])
	var c := Vector2(float(at[0]) * size.x, float(at[1]) * size.y) + shake
	match kind:
		"speedlines":
			var fr := floorf(age * 24.0)
			var n := int(e.get("lines", 70))
			var r0 := float(e.get("clear", 0.22)) * size.y
			var col: Color = Color.html(String(e.get("col", "#ffffff")))
			var a := float(e.get("alpha", 0.85)) * (1.0 - smoothstep(0.75, 1.0, u))
			for i in n:
				var ang := _hash(i * 3.1 + fr * 0.37) * TAU
				var len := size.length() * 0.8
				var r1 := r0 * (0.8 + 0.6 * _hash(i * 7.7 + fr))
				var wdt := (2.0 + 9.0 * _hash(i * 1.3 + fr * 2.1)) * k
				var d := Vector2(cos(ang), sin(ang))
				var side := Vector2(-d.y, d.x) * wdt * 0.5
				var p0 := c + d * r1
				var p1 := c + d * (r1 + len)
				draw_colored_polygon(PackedVector2Array([p0, p1 + side * 3.0, p1 - side * 3.0]), Color(col, a))
		"flash":
			var col: Color = Color.html(String(e.get("col", "#ffffff")))
			draw_rect(Rect2(Vector2.ZERO, size), Color(col, (1.0 - u) * float(e.get("alpha", 1.0))))
		"impact":
			# (the classic anime hit: alternating black and white frames with the silhouette lines)
			var fr := int(age * 24.0)
			draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 0.92) if fr % 2 == 0 else Color(0, 0, 0, 0.9))
			var col := Color(0, 0, 0, 0.9) if fr % 2 == 0 else Color(1, 1, 1, 0.9)
			for i in 40:
				var ang := _hash(i * 5.3 + fr) * TAU
				var d := Vector2(cos(ang), sin(ang))
				var r1 := size.y * (0.15 + 0.2 * _hash(i + fr * 3.0))
				var side := Vector2(-d.y, d.x) * (4.0 + 8.0 * _hash(i * 2.0)) * k
				draw_colored_polygon(PackedVector2Array([c + d * r1, c + d * size.length() + side * 4.0, c + d * size.length() - side * 4.0]), col)
		"text":
			var txt := String(e.get("text", "!!"))
			var fs := int(float(e.get("size", 120.0)) * k * (1.0 + 0.6 * maxf(0.0, 1.0 - age / 0.12)))
			var col: Color = Color.html(String(e.get("col", "#ffde3a")))
			var a := 1.0 - smoothstep(0.8, 1.0, u)
			var tw := f.get_string_size(Lang.t(txt), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			draw_set_transform(c, deg_to_rad(float(e.get("tilt", -8.0))), Vector2.ONE)
			var p := Vector2(-tw * 0.5, fs * 0.35)
			draw_string_outline(f, p, Lang.t(txt), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, int(14 * k) + 2, Color(0.05, 0.03, 0.08, a))
			draw_string(f, p, Lang.t(txt), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(col, a))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		"fade":  # (to black over "ramp" s and held; "out": true from black, clearing over "ramp")
			var r := clampf(age / maxf(float(e.get("ramp", 1.0)), 0.01), 0.0, 1.0)
			var al := 1.0 - r if bool(e.get("out", false)) else r
			draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, al))
		"bars":
			var h := size.y * float(e.get("size", 0.11)) * minf(age / 0.3, 1.0)
			draw_rect(Rect2(0, 0, size.x, h), Color.BLACK)
			draw_rect(Rect2(0, size.y - h, size.x, h), Color.BLACK)


## The dialogue panel (the lounge conversation window's look): the box, the name plate, the bust, the text.
func _say(e: Dictionary, age: float, k: float, f: Font) -> void:
	var accent: Color = Color.html(String(e.get("accent", "#ffbf4d")))
	var secs := float(e.get("secs", 3.0))
	var a := clampf(age / 0.15, 0.0, 1.0) * clampf((secs - age) / 0.2, 0.0, 1.0)
	var right := String(e.get("side", "left")) == "right"
	var box := Rect2(size.x * 0.04, size.y * 0.715, size.x * 0.92, size.y * 0.25)
	var txt := String(e.get("text", ""))
	var cps := float(e.get("cps", 32.0))
	var shown := mini(int(age * cps), txt.length())
	var typing := shown < txt.length()
	# Their face: by default in a window inside the box (the visual-novel way over an illustrated still, where the
	# character is often in the picture already); "bust": true stands their bust on the box's top edge instead.
	var ptx := tex(String(e.get("portrait", "")))
	var bust := bool(e.get("bust", false))
	if ptx != null:
		var talk := tex(String(e.get("talk", "")))
		if typing and talk != null and int(age * 8.0) % 2 == 1:
			ptx = talk
		if bust:
			var side := size.y * 0.52
			var bx := box.position.x + side * 0.02 if not right else box.end.x - side * 1.02
			var by := box.position.y - side * 0.78
			draw_texture_rect(ptx, Rect2(bx, by, side, side), false, Color(1, 1, 1, a))
	draw_style_box(_box_style(accent, k), box)
	var inner := Rect2(box.position + Vector2(28, 26) * k, box.size - Vector2(56, 40) * k)
	if ptx != null and bust:
		var pad := size.y * 0.52 * 1.04
		if right:
			inner.size.x -= pad * 0.55
		else:
			inner.position.x += pad * 0.55
			inner.size.x -= pad * 0.55
	elif ptx != null:
		# (the head and shoulders: the portrait's upper part, square, framed in the accent colour)
		var fs_side := box.size.y - 24.0 * k
		var fr := Rect2(box.position.x + 12.0 * k if not right else box.end.x - 12.0 * k - fs_side, box.position.y + 12.0 * k, fs_side, fs_side)
		var ts := ptx.get_size()
		var crop := ts.x * float(e.get("face_crop", 0.72))
		var src := Rect2((ts.x - crop) * 0.5 + ts.x * float(e.get("face_x", 0.0)), ts.y * float(e.get("face_y", 0.04)), crop, crop)
		draw_rect(fr, Color(0.12, 0.13, 0.18, a))
		draw_texture_rect_region(ptx, fr, src, Color(1, 1, 1, a))
		draw_rect(fr, Color(accent, 0.9 * a), false, maxf(2.0 * k, 1.0))
		if right:
			inner.size.x -= fs_side + 16.0 * k
		else:
			inner.position.x += fs_side + 16.0 * k
			inner.size.x -= fs_side + 16.0 * k
	# The name plate on the box's top edge (its left end on the text's side).
	var who := String(e.get("who", ""))
	if who != "":
		var pfs := int(26 * k)
		var pw := f.get_string_size(Lang.t(who), HORIZONTAL_ALIGNMENT_LEFT, -1, pfs).x + 40 * k
		var pr := Rect2(inner.position.x - 8 * k, box.position.y - 20 * k, pw, 36 * k)
		var ps := StyleBoxFlat.new()
		ps.bg_color = Color(accent, a)
		ps.border_color = Color(accent.lightened(0.3), a)
		ps.set_border_width_all(2)
		ps.set_corner_radius_all(int(8 * k))
		draw_style_box(ps, pr)
		draw_string(f, pr.position + Vector2(20 * k, pr.size.y * 0.5 + pfs * 0.36), Lang.t(who), HORIZONTAL_ALIGNMENT_LEFT, -1, pfs, Color(0.04, 0.03, 0.06, a))
	# The text, typed out (wrapped on the whole line first, so words don't jump lines as it types).
	var fs := int(float(e.get("size", 36.0)) * k)
	var lines := _wrap(f, txt, inner.size.x, fs)
	var left := shown
	var y := inner.position.y + 12 * k + fs
	for ln in lines:
		if left <= 0:
			break
		var part := ln.substr(0, left)
		draw_string(f, Vector2(inner.position.x, y + 2 * k), Lang.t(part), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.5 * a))
		draw_string(f, Vector2(inner.position.x, y), Lang.t(part), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(INK, a))
		left -= ln.length() + 1
		y += fs * 1.35
	if not typing and int(age * 2.5) % 2 == 0:
		draw_string(f, box.end - Vector2(40, 18) * k, "▼", HORIZONTAL_ALIGNMENT_LEFT, -1, int(20 * k), Color(accent, a))


func _box_style(accent: Color, k: float) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = BOX
	sb.border_color = Color(accent, 0.8)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(int(12 * k))
	sb.shadow_color = Color(0, 0, 0, 0.3)
	sb.shadow_size = int(8 * k)
	return sb


static func _wrap(f: Font, txt: String, width: float, fs: int) -> PackedStringArray:
	var out := PackedStringArray()
	var cur := ""
	for word in Lang.pieces(Lang.t(txt)):
		var tryl := cur + word if cur != "" else word.trim_prefix(" ")
		if f.get_string_size(tryl, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > width and cur != "":
			out.append(cur)
			cur = word.trim_prefix(" ")
		else:
			cur = tryl
	if cur != "":
		out.append(cur)
	return out
