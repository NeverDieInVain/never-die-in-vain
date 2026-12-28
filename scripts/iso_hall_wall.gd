class_name IsoHallWall
extends Node3D
## THE WALL OF NAMES (the Developer 2026-10-30: "redo hall of heroes, as per the original room. One large wall with a
## higher quality wall of names plates scrollable / viewable up close, i.e. you press E to get a zoomed in view, then
## mouse to click up and bring a nameplate"): the HALL OF HEROES room's north wall (tools/iso/rooms.py heroes,
## "names_wall") as the old lounge's art has it (assets/lounge/hall.png): the HALL OF HEROES sign over ten by four
## brass plates, one name engraved on each from the host's record (Pilots.server "hall"), empty plates bare.
##
##   * The wall is drawn once into a SubViewport at PX pixels a metre (the plates bevelled, riveted, the names engraved:
##     dark letters with a light edge under), read back into a mipmapped texture on a quad on the wall: sharp up close,
##     calm from the iso view. Redrawn only when the record or the page changes.
##   * More than forty dead: more walls (pages, as HallWall's). The wall shows the one with the newest loss when you walk
##     in; a plate under the sign reads WALL 2 / 3.
##   * E at the bench or the table: THE VIEW. The camera swings round to face the wall straight on, close enough to read
##     (VIEW_W of it across the screen), she steps out of shot; the wheel or A / D / arrows scroll along it (past its end:
##     the next wall, if there is one; PgUp / PgDn a wall at a time). The mouse picks a plate (outlined), a click BRINGS
##     IT UP: the plate lifts off the wall to the middle of the screen, large, with their face and their record. A click
##     (or Esc) puts it back. F the search (the old HALL OF HEROES panel); Esc leaves.
##   * Order and the record's fields as HallWall (scripts/hall_wall.gd: the canon dead first, then oldest first).
## Test: --hall-test=DIR (ChibiLobby).

const PX := 320.0  # texture pixels a metre
const SIGN_M := 0.27  # m: the sign's band at the top
const EDGE := 26.0  # px: the frame round the plates
const GAP := Vector2(16, 14)  # px between plates
const S := 2.4  # the plates' text: HallWall.fit_plaque's sizes (an 98 x 50 px plaque's) times this
const S_BRONZE := 3.0  # (the bronze plates' text: bigger, the name and callsign only as a rule)
const BRASS_HI := Color(0.86, 0.7, 0.42)
const BRASS_LO := Color(0.52, 0.38, 0.2)
const BRASS_DIM := 0.72  # an empty plate's brass
const INK := Color(0.17, 0.11, 0.05)
const INK_EDGE := Color(1.0, 0.92, 0.7, 0.45)
const GOLD := Color(0.96, 0.84, 0.52)
const BRONZE_HI := Color(0.8, 0.58, 0.32)
const BRONZE_LO := Color(0.34, 0.21, 0.1)
const CUT := Color(0.11, 0.065, 0.03)  # an engraved letter's dark fill
const VIEW_W := 6.2  # m of the wall across the screen in THE VIEW
const STEP := 0.9  # m a wheel notch / key press scrolls

var L  # the lobby (ChibiLobby)
var ir: IsoRoom
var w_m := 10.0
var h_m := 1.8
var y0 := 0.9
var x_c := 6.0
## (the hub lobby's memorial, the Developer 2026-10-30: "make the hall of heroes wall a triangle": the names on a wall
## across the room's north-west corner) "z": the wall's centre off the north wall; "yaw": its turn (0 the north wall,
## 45 the corner's diagonal, facing south-east); "back": {"leg": m} the diagonal wall itself, built here
var z_c := 0.04
## (the Developer 2026-10-30: "redo the wall of heroes as a more classic matching memorial wall type thing") "style":
## "granite": a polished black granite memorial, the names cut into the stone and gilded, steel and granite round it
## to match the lobby, in place of the brass plates on slate
var granite := false
var yaw := 0.0
var along := Vector3.RIGHT  # the wall's left-to-right, and its face's normal (into the room)
var facing := Vector3.BACK
var size_px := Vector2i(3200, 576)
var order: Array = []
var newest := -1
## the plates' grid: ten by four brass; the granite memorial's bronze five by five, each plate long enough for a name
## on one line (more walls, a page each, as before)
var cols := 10
var rows := 4
var per_page := 40
var page := 0
var pages := 1
var active := false  # THE VIEW is up
var pan := 0.0  # m: THE VIEW's centre along the wall from its middle (- west)
var hover := -1  # the plate under the mouse (slot on this wall), -1 none
var _known := -1
var _vp: SubViewport
var _art: Control
var _quad: MeshInstance3D
var _mat: StandardMaterial3D
var _view: Control  # THE VIEW's input layer (the lobby's panel while it's up)
var _card: Control  # a plate brought up
var _card_i := -1
var _card_from := Rect2()
var _drawing := false
var _stale := false  # (the page or the record changed since the picture being drawn was asked for)
var _stamp := 0  # (the picture being drawn: its number, in its corners)
const STAMP := 3  # px: a corner's square of THE STAMP
const TRIES := 4  # pictures read back without their stamp before the wall shows the viewport itself
static var _serif: Font


## (the Developer 2026-10-30: "have it read a bit more formal font") the granite memorial's letters: a serif from the
## system (Georgia on Windows, any serif elsewhere), the game font behind it for anything it lacks (英霊の間)
static func serif() -> Font:
	if _serif == null:
		var sf := SystemFont.new()
		sf.font_names = PackedStringArray(["Georgia", "Times New Roman", "Liberation Serif", "DejaVu Serif", "serif"])
		sf.font_weight = 700
		sf.fallbacks = [Game.font] if Game.font != null else []
		_serif = sf
	return _serif


func _font() -> Font:
	return serif() if granite else Game.font


func _init(lobby, room: IsoRoom) -> void:
	L = lobby
	ir = room
	var d: Dictionary = room.data["names_wall"]
	x_c = float(d["x"])
	z_c = float(d.get("z", 0.04))
	granite = String(d.get("style", "")) == "granite"
	if granite:
		cols = 5
		rows = 5
		per_page = cols * rows
	yaw = deg_to_rad(float(d.get("yaw", 0.0)))
	along = Vector3(cos(yaw), 0, -sin(yaw))
	facing = Vector3(sin(yaw), 0, cos(yaw))
	w_m = float(d["w"])
	y0 = float(d["y0"])
	h_m = float(d["y1"]) - y0
	size_px = Vector2i(roundi(w_m * PX), roundi(h_m * PX))


func _ready() -> void:
	_vp = SubViewport.new()
	_vp.size = size_px
	_vp.transparent_bg = false
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_vp)
	_art = Control.new()
	_art.size = Vector2(size_px)
	_art.draw.connect(_draw_picture)
	_vp.add_child(_art)
	_quad = MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(w_m, h_m)
	_quad.mesh = qm
	_mat = StandardMaterial3D.new()
	_mat.roughness = 0.55
	_mat.metallic_specular = 0.6
	_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_quad.material_override = _mat
	_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# (the room's own child, so it goes dark / hidden with its room and down with its wall when she's north of it: the
	# hub lobby's names stood in the ready room's view, the Developer 2026-10-30)
	_quad.position = Vector3(x_c, y0 + h_m * 0.5, z_c)
	_quad.rotation.y = yaw
	ir.add_child.call_deferred(_quad)
	ir._walls.append([_quad, "n" if yaw == 0.0 else "c", 0.0, 0.0, 0.0, false])
	if ir.data["names_wall"].has("back"):
		_make_back(float(ir.data["names_wall"]["back"]["leg"]))
	for dx in [-0.68, 0.68]:  # (the candles on the table under the names: their glow on the plates)
		var o := OmniLight3D.new()
		o.light_color = Color(1.0, 0.7, 0.38)
		o.light_energy = 0.45
		o.omni_range = 2.6
		o.position = Vector3(x_c, 1.1, z_c) + along * dx + facing * 0.51
		ir.add_child.call_deferred(o)
	refresh(true)


func _process(_d: float) -> void:
	var hall: Array = Pilots.server.get("hall", []) if Pilots.server.get("hall") is Array else []
	if hall.size() != _known:
		refresh(true)
	if active and not (is_instance_valid(_view) and L.panel == _view):
		_leave()
	elif active:
		_view.queue_redraw()  # (the hovered plate's outline follows the camera)


## Re-read the record (the newest loss's wall when `newest_page`) and draw the wall.
func refresh(newest_page := false) -> void:
	var hall: Array = Pilots.server.get("hall", []) if Pilots.server.get("hall") is Array else []
	_known = hall.size()
	var canon := []
	var rest := []
	for e in hall:
		if HallWall.is_canon(e):
			canon.append(e)
		else:
			rest.push_front(e)
	order = canon + rest
	newest = order.find(hall[0]) if not hall.is_empty() else -1
	pages = maxi(1, ceili(order.size() / float(per_page)))
	if newest_page:
		page = newest / per_page if newest >= 0 else 0
	page = clampi(page, 0, pages - 1)
	_redraw()


func flip(by: int) -> void:
	var p := clampi(page + by, 0, pages - 1)
	if p == page:
		return
	page = p
	pan = -signf(by) * pan_max()  # (the next wall from its start, the last from its end)
	hover = -1
	_redraw()


# --- the wall's picture ---

## (a player, 2026-12-13: "the plate detail appears to map to a different page than what is displayed"; NDIV-1S, in
## 0.7.7: "scrolling to another page doesn't show new plaques, the number, WALL 2/2 also stays the same") The picture is
## always the page the mouse picks from. A page turned while one's being drawn is drawn after it, not dropped. The
## picture's read back once the frame that draws it is with the renderer (RenderThread.drawn: two frame_post_draws
## weren't enough, with the separate render thread both could be the frames before's, so every turn copied the page
## before), and only kept with its own stamp in its corners (THE STAMP, as PilotPortrait's); one without is drawn
## again, and if none comes right the wall shows the viewport itself (no mipmaps: it shimmers from the iso view, but
## it's the right page). Every way out of the loop lets the next turn draw (_drawing never stays up).
func _redraw() -> void:
	_stale = true
	if not is_inside_tree() or _drawing:
		return
	_drawing = true
	var tries := 0
	while _stale and is_inside_tree():
		_stale = false
		_stamp = _stamp % 4094 + 1  # (1..4094: never all black, never all white)
		_art.queue_redraw()
		_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderThread.drawn(get_tree())
		if _stale or DisplayServer.get_name() == "headless":
			continue
		var img := _vp.get_texture().get_image()
		if img == null or img.is_empty():
			break
		if not _stamped(img):
			tries += 1
			print("HALL WALL picture read back before it was drawn (wall %d / %d), try %d" % [page + 1, pages, tries])
			if tries < TRIES:
				_stale = true
			else:
				_mat.albedo_texture = _vp.get_texture()
			continue
		_unstamp(img)
		img.generate_mipmaps()
		_mat.albedo_texture = ImageTexture.create_from_image(img)
	_drawing = false


## THE STAMP: this picture's own number in the wall's four corners (3 px squares drawn over everything, a bit each of
## red, green and blue: PilotPortrait's 12 bits), checked when the pixels come back, then painted over with the pixels
## beside them. A picture read back before it was drawn holds the page before, and the stamp before.
func _stamp_at(i: int) -> Vector2i:
	return Vector2i((i & 1) * (size_px.x - STAMP), (i >> 1) * (size_px.y - STAMP))


func _stamped(img: Image) -> bool:
	for i in 4:
		var c := img.get_pixelv(_stamp_at(i) + Vector2i.ONE)
		var w := PilotPortrait._stamp_col(_stamp, i)
		if absf(c.r - w.r) + absf(c.g - w.g) + absf(c.b - w.b) > 0.15:
			return false
	return true


func _unstamp(img: Image) -> void:
	for i in 4:
		var at := _stamp_at(i)
		img.blit_rect(img, Rect2i(at + Vector2i(STAMP if at.x == 0 else -STAMP, 0), Vector2i(STAMP, STAMP)), at)


## (tests) Is the picture on the wall the page the mouse picks from? Drawn again from scratch and compared.
func test_picture_right() -> bool:
	if not (_mat.albedo_texture is ImageTexture):
		return false  # (the viewport itself: no read-back came right)
	var shown: Image = (_mat.albedo_texture as ImageTexture).get_image()
	_art.queue_redraw()
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderThread.drawn(get_tree())
	var fresh := _vp.get_texture().get_image()
	if fresh == null or not _stamped(fresh):
		return false
	_unstamp(fresh)
	shown.clear_mipmaps()
	return shown.get_data() == fresh.get_data()


## The plate in slot k: its rect in the wall's pixels.
func plate_rect(k: int) -> Rect2:
	var top := SIGN_M * PX
	var cell := Vector2((size_px.x - EDGE * 2.0) / cols, (size_px.y - top - EDGE) / rows)
	return Rect2(Vector2(EDGE, top) + Vector2(k % cols, k / cols) * cell + GAP * 0.5, cell - GAP)


func _draw_picture() -> void:
	_draw_wall()
	for i in 4:  # (THE STAMP, over everything)
		_art.draw_rect(Rect2(Vector2(_stamp_at(i)), Vector2(STAMP, STAMP)), PilotPortrait._stamp_col(_stamp, i))


func _draw_wall() -> void:
	if granite:
		_draw_granite()
		return
	var c := _art
	var sz := Vector2(size_px)
	var f: Font = Game.font
	# the stone: a dark slate field in courses, a bronze frame
	c.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.2, 0.2, 0.22))
	var course := 64.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 1998
	for j in ceili(sz.y / course):
		var off := 0.0 if j % 2 == 0 else 96.0
		var x := -off
		while x < sz.x:
			var bw := 192.0
			c.draw_rect(Rect2(x + 2, j * course + 2, bw - 4, course - 4), Color(0.22, 0.22, 0.24).lerp(Color(0.26, 0.25, 0.26), rng.randf()))
			x += bw
	c.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.42, 0.32, 0.18), false, 10.0)
	c.draw_rect(Rect2(Vector2(6, 6), sz - Vector2(12, 12)), Color(0.7, 0.55, 0.3, 0.6), false, 2.0)
	# the sign
	var top := SIGN_M * PX
	var sw := 980.0
	var sr := Rect2(sz.x * 0.5 - sw * 0.5, 14, sw, top - 26)
	c.draw_rect(Rect2(sr.position + Vector2(3, 5), sr.size), Color(0, 0, 0, 0.5))
	c.draw_rect(sr, Color(0.1, 0.11, 0.13))
	c.draw_rect(sr, Color(0.72, 0.57, 0.32), false, 4.0)
	c.draw_rect(sr.grow(-8), Color(0.72, 0.57, 0.32, 0.4), false, 1.5)
	var t := "HALL  OF  HEROES"
	var fs := 46
	var tw := f.get_string_size(Lang.t(t), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var base := sr.position.y + sr.size.y * 0.5 + f.get_ascent(fs) * 0.36
	c.draw_string(f, Vector2(sr.get_center().x - tw * 0.5, base + 2), Lang.t(t), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.6))
	c.draw_string(f, Vector2(sr.get_center().x - tw * 0.5, base), Lang.t(t), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, GOLD)
	for side in [-1, 1]:  # (英霊の間 either side of the sign; the page plate on the right)
		var jt := "英霊の間"
		var jw := f.get_string_size(Lang.t(jt), HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
		var jx := sr.position.x - 40 - jw if side < 0 else sr.end.x + 40
		if side > 0 and pages > 1:
			jt = "WALL  %d / %d" % [page + 1, pages]
			jw = f.get_string_size(Lang.t(jt), HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
		c.draw_string(f, Vector2(jx, base - 6), Lang.t(jt), HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(GOLD, 0.75))
	# the plates
	for k in per_page:
		var i := page * per_page + k
		var r := plate_rect(k)
		draw_plate(c, r, i < order.size())
		if i < order.size():
			var inner := Rect2((r.position + Vector2(14, 10)) / S, (r.size - Vector2(28, 20)) / S)
			for ln in HallWall.fit_plaque(f, order[i], inner):
				var at: Vector2 = (ln["at"] as Vector2) * S
				var s := roundi(int(ln["size"]) * S)
				var col := INK if ln["col"] == HallWall.C_NAME else INK.lerp(BRASS_LO, 0.35)
				c.draw_string(f, at + Vector2(0, 2), Lang.t(ln["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, s, INK_EDGE)
				c.draw_string(f, at, Lang.t(ln["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, s, col)


## A brass plate in r on canvas item c: shadow, the brass in a vertical sheen, a bevel, an engraved border, four
## rivets. Bare (no name) a little duller.
static func draw_plate(c: CanvasItem, r: Rect2, named: bool) -> void:
	var k := 1.0 if named else BRASS_DIM
	var u := clampf(r.size.y / 110.0, 0.5, 4.0)  # (the bevel and rivets grow with the plate: the raised card)
	c.draw_rect(Rect2(r.position + Vector2(4, 6) * u, r.size), Color(0, 0, 0, 0.55))
	var hi := Color(BRASS_HI.r * k, BRASS_HI.g * k, BRASS_HI.b * k)
	var lo := Color(BRASS_LO.r * k, BRASS_LO.g * k, BRASS_LO.b * k)
	var mid := hi.lerp(lo, 0.45)
	c.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), Vector2(r.end.x, r.position.y + r.size.y * 0.42), Vector2(r.position.x, r.position.y + r.size.y * 0.42)]),
		PackedColorArray([hi, hi, mid, mid]))
	c.draw_polygon(PackedVector2Array([Vector2(r.position.x, r.position.y + r.size.y * 0.42), Vector2(r.end.x, r.position.y + r.size.y * 0.42), r.end, Vector2(r.position.x, r.end.y)]),
		PackedColorArray([mid, mid, lo, lo]))
	var b := 3.0 * u
	c.draw_rect(r, Color(0.22, 0.15, 0.07), false, 2.0 * u)
	c.draw_line(r.position + Vector2(b, b), Vector2(r.end.x - b, r.position.y + b), Color(1, 0.95, 0.75, 0.6 * k), 1.5 * u)
	c.draw_line(r.position + Vector2(b, b), Vector2(r.position.x + b, r.end.y - b), Color(1, 0.95, 0.75, 0.4 * k), 1.5 * u)
	c.draw_line(Vector2(r.position.x + b, r.end.y - b), r.end - Vector2(b, b), Color(0.2, 0.12, 0.04, 0.7), 1.5 * u)
	c.draw_line(Vector2(r.end.x - b, r.position.y + b), r.end - Vector2(b, b), Color(0.2, 0.12, 0.04, 0.6), 1.5 * u)
	c.draw_rect(r.grow(-9.0 * u), Color(0.3, 0.2, 0.08, 0.5), false, 1.2 * u)
	for p: Vector2 in [Vector2(r.position.x, r.position.y), Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y), r.end]:
		var q := p + Vector2(signf(r.get_center().x - p.x), signf(r.get_center().y - p.y)) * 5.5 * u
		c.draw_circle(q + Vector2(0.6, 0.8) * u, 2.6 * u, Color(0.15, 0.1, 0.04))
		c.draw_circle(q, 2.4 * u, lo.lerp(hi, 0.6))
		c.draw_circle(q - Vector2(0.8, 0.8) * u, 0.9 * u, Color(1, 0.96, 0.8, 0.8 * k))


# --- THE VIEW ---

## E at the bench or the table: the camera on the wall, the mouse on the plates.
func open() -> void:
	refresh(not active)
	if not active:
		pan = -pan_max()  # (from the wall's start: the first names)
	var v := Control.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.mouse_filter = Control.MOUSE_FILTER_STOP
	v.set_meta("closable", true)
	v.set_meta("hall_view", true)
	v.gui_input.connect(_on_view_input)
	v.draw.connect(func():  # (the plate under the mouse: a warm glow and a bright edge)
		if hover >= 0 and _card == null:
			var r := screen_rect(hover).grow(3)
			v.draw_rect(r, Color(1.0, 0.85, 0.45, 0.16))
			v.draw_rect(r, Color(1.0, 0.9, 0.6, 0.9), false, 2.0))
	var hint: Label = L._label("click a name: bring their plate up     wheel / A D: along the wall     F: find a name     ESC: leave", 15, Color(0.85, 0.78, 0.6))
	hint.add_theme_color_override("font_outline_color", Color.BLACK)
	hint.add_theme_constant_override("outline_size", 5)
	hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hint.position = Vector2(-hint.get_minimum_size().x * 0.5, -40)
	v.add_child(hint)
	L._close_panel()
	L._ui.add_child(v)
	L.panel = v
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_view = v
	active = true


func _leave() -> void:
	active = false
	hover = -1
	_drop_card(false)


## Where THE VIEW looks (world), and its ortho size for the window's shape.
func view_centre() -> Vector3:
	return ir.position + Vector3(x_c, minf(y0 + h_m * 0.5, IsoRoom.WALL_H + 0.05 - view_size() * 0.5), z_c) + along * pan  # (no void over the wall's top)


func view_size() -> float:
	var vs := get_viewport().get_visible_rect().size
	return maxf(VIEW_W * vs.y / vs.x, h_m + 0.35)


func pan_max() -> float:
	var vs := get_viewport().get_visible_rect().size
	return maxf(0.0, (w_m - view_size() * vs.x / vs.y) * 0.5 + 0.15)


## Along the wall by dm (past an end: the next / the last wall).
func scroll(dm: float) -> void:
	var m := pan_max()
	if (dm > 0.0 and pan >= m - 0.01 and page < pages - 1) or (dm < 0.0 and pan <= -m + 0.01 and page > 0):
		flip(1 if dm > 0.0 else -1)
		return
	pan = clampf(pan + dm, -m, m)
	hover = -1


## The plate under the screen point (slot), or -1: the camera's ray onto the wall's plane.
func slot_at(sp: Vector2) -> int:
	var cam: Camera3D = L.cam
	var o := cam.project_ray_origin(sp)
	var dir := cam.project_ray_normal(sp)
	var c := _quad.global_position
	if absf(dir.dot(facing)) < 1e-4:
		return -1
	var hit := o + dir * ((c - o).dot(facing) / dir.dot(facing))
	var px := Vector2(((hit - c).dot(along) + w_m * 0.5) * PX, (y0 + h_m - (hit.y - ir.position.y)) * PX)
	for k in per_page:
		if plate_rect(k).has_point(px):
			return k
	return -1


## A plate's rect on the screen (for the card to lift from).
func screen_rect(k: int) -> Rect2:
	var r := plate_rect(k)
	var cam: Camera3D = L.cam
	var a := cam.unproject_position(_wall_point(r.position))
	var b := cam.unproject_position(_wall_point(r.end))
	return Rect2(a, b - a).abs()


func _wall_point(px: Vector2) -> Vector3:
	var c := _quad.global_position
	return Vector3(c.x, ir.position.y + y0 + h_m - px.y / PX, c.z) + along * (px.x / PX - w_m * 0.5)


func _on_view_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and _card == null:
		_hover_at((e as InputEventMouseMotion).position)
	elif e is InputEventMouseButton and e.pressed:
		var mb := e as InputEventMouseButton
		if _card != null:
			if mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
				_drop_card(true)
			return
		match mb.button_index:
			MOUSE_BUTTON_LEFT:
				_hover_at(mb.position)
				if hover >= 0 and page * per_page + hover < order.size():
					bring_up(page * per_page + hover)
			MOUSE_BUTTON_WHEEL_UP:
				scroll(-STEP)
			MOUSE_BUTTON_WHEEL_DOWN:
				scroll(STEP)
	elif e is InputEventKey and e.pressed:
		match (e as InputEventKey).physical_keycode:
			KEY_A, KEY_LEFT:
				scroll(-STEP)
			KEY_D, KEY_RIGHT:
				scroll(STEP)
			KEY_PAGEUP:
				flip(-1)
			KEY_PAGEDOWN:
				flip(1)
			KEY_F:
				if not e.echo:
					_find()


func _input(e: InputEvent) -> void:  # (Esc with a plate up puts the plate back, not THE VIEW away)
	if active and _card != null and e is InputEventKey and e.pressed and (e as InputEventKey).keycode == KEY_ESCAPE:
		_drop_card(true)
		get_viewport().set_input_as_handled()
	elif active and _view != null and e is InputEventKey and e.pressed and _card == null:
		if (e as InputEventKey).physical_keycode in [KEY_A, KEY_D, KEY_LEFT, KEY_RIGHT, KEY_F, KEY_PAGEUP, KEY_PAGEDOWN]:
			_on_view_input(e)
			get_viewport().set_input_as_handled()


func _hover_at(sp: Vector2) -> void:
	var k := slot_at(sp)
	if k >= 0 and page * per_page + k >= order.size():
		k = -1  # (a bare plate: nothing to bring up)
	if k == hover:
		return
	hover = k
	if is_instance_valid(_view):
		_view.queue_redraw()


## The search: the old HALL OF HEROES panel (every wall, a name's record); THE VIEW gives way to it.
func _find() -> void:
	if L.hall_wall == null:
		L.hall_wall = HallWall.new(L)
		L._ui.add_child(L.hall_wall)
	L.hall_wall.open_panel()


# --- a plate brought up ---

const CARD := Vector2(860, 330)  # the raised plate's size at full (screen px)


## Name i's plate lifted off the wall to the middle of the screen: large, their face, their record.
func bring_up(i: int) -> void:
	_drop_card(false)
	_card_i = i
	var k := i - page * per_page
	_card_from = screen_rect(k)
	_card = Control.new()
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.set_meta("e", order[i])
	_card.set_meta("face", PilotPortrait.face(PilotPortrait.desc_of(order[i])))
	_card.draw.connect(_draw_card)
	_card.position = _card_from.position
	_card.size = _card_from.size
	_view.add_child(_card)
	var vs := get_viewport().get_visible_rect().size
	var to := Rect2(vs * 0.5 - CARD * 0.5, CARD)
	var tw := _card.create_tween().set_parallel().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_card, "position", to.position, 0.32)
	tw.tween_property(_card, "size", to.size, 0.32)
	tw.tween_method(func(_v): if is_instance_valid(_card): _card.queue_redraw(), 0.0, 1.0, 0.33)
	get_tree().create_timer(0.3).timeout.connect(func(): if is_instance_valid(_card): _card.queue_redraw())  # (a made face fills in)


func _drop_card(animate: bool) -> void:
	if _card == null or not is_instance_valid(_card):
		_card = null
		return
	var c := _card
	_card = null
	_card_i = -1
	if not animate:
		c.queue_free()
		return
	var tw := c.create_tween().set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(c, "position", _card_from.position, 0.22)
	tw.tween_property(c, "size", _card_from.size, 0.22)
	tw.tween_method(func(_v): if is_instance_valid(c): c.queue_redraw(), 0.0, 1.0, 0.23)
	tw.chain().tween_callback(c.queue_free)


func _draw_card() -> void:
	var c := _card if _card != null else null
	if c == null:
		return
	var e: Dictionary = c.get_meta("e")
	var f: Font = _font()
	var sc := c.size.x / CARD.x  # (drawn at full size, scaled while it flies)
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2(sc, c.size.y / CARD.y))
	var r := Rect2(Vector2.ZERO, CARD)
	if granite:
		draw_bronze(c, r)
	else:
		draw_plate(c, r, true)
	var ink := CUT if granite else INK
	# their face, framed, on the left
	var fr := Rect2(34, 40, 250, 250)
	c.draw_rect(fr.grow(6), Color(0.22, 0.15, 0.07))
	PilotPortrait.draw_memorial(c, c.get_meta("face"), fr, true)
	# the record, engraved
	var x := 316.0
	var y := [52.0]  # (in an array: a lambda's own copy of a float wouldn't move on)
	var put := func(t: String, s: int, col: Color, gap: float):
		if t == "":
			return
		for ln in HallWall.wrap_text(f, t, s, CARD.x - x - 40, 2)[0]:
			y[0] += f.get_ascent(s)
			c.draw_string(f, Vector2(x, y[0] + 2), Lang.t(ln), HORIZONTAL_ALIGNMENT_LEFT, -1, s, INK_EDGE)
			c.draw_string(f, Vector2(x, y[0]), Lang.t(ln), HORIZONTAL_ALIGNMENT_LEFT, -1, s, col if col != INK else ink)
			y[0] += f.get_descent(s) + s * 0.12
		y[0] += gap
	var cs := String(e.get("callsign", ""))
	var cls := String(e.get("class", ""))
	put.call(String(e.get("rank", "")).to_upper(), 20, INK.lerp(BRASS_LO, 0.3), 0.0)
	put.call(String(e.get("name", "?")), 40, INK, 0.0)
	put.call("\"%s\"" % cs if cs != "" else "", 28, INK.lerp(BRASS_LO, 0.2), 8.0)
	var full := String(e.get("full", ""))
	put.call(full if full != "" and full != String(e.get("name", "")) else "", 18, INK.lerp(BRASS_LO, 0.3), 0.0)
	put.call(PilotRanks.name(cls) if cls in PilotRanks.ids() else "", 18, INK.lerp(BRASS_LO, 0.3), 4.0)
	put.call("%d sorties, %d kills%s" % [int(e.get("sorties", 0)), int(e.get("kills", 0)),
		(", %d Laser-class" % int(e["laser_kills"])) if int(e.get("laser_kills", 0)) > 0 else ""], 18, INK.lerp(BRASS_LO, 0.25), 4.0)
	put.call(String(e.get("mission", "")), 18, INK.lerp(BRASS_LO, 0.25), 0.0)
	put.call(String(e.get("cause", "")), 18, INK.lerp(BRASS_LO, 0.25), 0.0)
	put.call(String(e.get("date", "")), 18, INK.lerp(BRASS_LO, 0.35), 0.0)
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## The diagonal wall the names hang on, across the room's north-west corner from (0, leg) to (leg, 0): walnut panelling
## with a brass cap and skirting, a plinth along its foot; the corner behind it closed to her walking.
func _make_back(leg: float) -> void:
	var length := leg * sqrt(2.0)
	var mid := Vector3(leg * 0.5, 0.0, leg * 0.5)
	var wood := StandardMaterial3D.new()
	wood.albedo_texture = load("res://assets/iso/skin/wall_wood_plaster.png")
	wood.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	wood.uv1_scale = Vector3(length / 2.0, 1.0, 1.0)
	wood.roughness = 0.8
	# (the Developer 2026-10-31: "blend the hall of heroes panel with the other walls properly"): the room's own wall
	# skin on the diagonal at its other walls' size a repeat, its top and the cap the
	# kit's cool wall-top grey; the memorial a framed granite panel on it between two granite pilasters
	var wt := String(ir.data.get("wall_tex", ""))
	if granite and wt != "":
		var ws: Array = ir.data.get("wall_m", [2.0, 2.8])
		wood = ir._skin_mat(wt, Vector3(length / float(ws[0]), IsoRoom.WALL_H / float(ws[1]), 1.0), 1.0)
		wood.uv1_triplanar = false  # (on the face's own UVs: world triplanar on a 45° face is two images half and half)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.2, 0.13, 0.08)
	dark.roughness = 0.7
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color(0.72, 0.56, 0.28)
	brass.metallic = 0.7
	brass.roughness = 0.35
	var body := dark
	if granite:
		dark.albedo_color = Color(0.1, 0.11, 0.13)
		dark.roughness = 0.35
		brass.albedo_color = Color(0.55, 0.58, 0.62)  # (brushed steel, the lobby's trim)
		brass.metallic = 0.6
		brass.roughness = 0.4
		body = StandardMaterial3D.new()  # (the kit's cool wall top, tools/blender/iso_kit.py VARIANTS)
		body.albedo_color = Color8(46, 50, 58)
		body.roughness = 1.0
	# The body, the cap and the skirting run the wall's whole length, so they're mitred into the room's two walls at
	# its ends (square boxes on the 45° line stuck their back corners out through the lobby's walls at the top: the
	# Developer 2026-10-31, "corners of top hall heroes wall clip with the main lobby walls").
	for pr in [[-0.16, 0.0, 0.0, IsoRoom.WALL_H, body], [-0.16, 0.06, IsoRoom.WALL_H - 0.08, IsoRoom.WALL_H, body if granite else brass],
			[0.0, 0.04, 0.0, 0.12, brass]]:
		var mi := MeshInstance3D.new()
		mi.mesh = _mitred(mid, length * 0.5, float(pr[0]), float(pr[1]), float(pr[2]), float(pr[3]))
		var pm := (pr[4] as StandardMaterial3D).duplicate() as StandardMaterial3D
		pm.cull_mode = BaseMaterial3D.CULL_DISABLED  # (hand-wound: both sides drawn, whichever way round)
		mi.material_override = pm
		ir.add_child.call_deferred(mi)
		ir._walls.append([mi, "c", 0.0, 0.0, 0.0, false])
	var parts := []  # [size, centre height, out from the wall's line, material, along from its middle]
	if not granite:
		parts.append([Vector3(length - 0.3, 0.16, 0.36), 0.08, 0.18, dark])  # (the plinth)
	if granite:  # (the Developer 2026-10-30: "the wall doesnt read as very ornate": a granite pilaster with a gilt
		# capital and base either side of the names) [.., along the wall from its middle]
		var gilt := StandardMaterial3D.new()
		gilt.albedo_color = Color(0.85, 0.66, 0.3)
		gilt.metallic = 0.85
		gilt.roughness = 0.3
		var px := w_m * 0.5 + 0.17
		for side in [-1.0, 1.0]:
			parts += [
				[Vector3(0.2, 2.36, 0.08), 1.36, 0.04, dark, px * side],
				[Vector3(0.28, 0.08, 0.11), 2.56, 0.055, gilt, px * side],  # (the capital)
				[Vector3(0.24, 0.05, 0.1), 2.5, 0.05, gilt, px * side],
				[Vector3(0.28, 0.12, 0.11), 0.18, 0.055, gilt, px * side],  # (the base)
			]
	for pt in parts:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = pt[0]
		mi.mesh = bm
		mi.material_override = pt[3]
		mi.position = mid + facing * float(pt[2]) + along * (float(pt[4]) if pt.size() > 4 else 0.0) + Vector3(0, float(pt[1]), 0)
		mi.rotation.y = yaw
		ir.add_child.call_deferred(mi)
		ir._walls.append([mi, "c", 0.0, 0.0, 0.0, false])
	var face := MeshInstance3D.new()  # (the panelled face, walnut below and cream above as the warm set's wall)
	var qm := QuadMesh.new()
	qm.size = Vector2(length, IsoRoom.WALL_H)
	face.mesh = qm
	face.material_override = wood
	face.position = mid + facing * 0.002 + Vector3(0, IsoRoom.WALL_H * 0.5, 0)
	face.rotation.y = yaw
	ir.add_child.call_deferred(face)
	ir._walls.append([face, "c", 0.0, 0.0, 0.0, false])
	if granite:  # (the Developer 2026-10-31: "fill in the triangle at the roof": the corner behind closed over at the
		# walls' height in their top grey, as a wall's own top)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_normal(Vector3.UP)
		for v in [Vector3(0, 0, 0), Vector3(leg, 0, 0), Vector3(0, 0, leg)]:
			st.add_vertex(v + Vector3(0, IsoRoom.WALL_H, 0))
		var lid := MeshInstance3D.new()
		lid.mesh = st.commit()
		var lm := body.duplicate() as StandardMaterial3D
		lm.cull_mode = BaseMaterial3D.CULL_DISABLED
		lid.material_override = lm
		ir.add_child.call_deferred(lid)
		ir._walls.append([lid, "c", 0.0, 0.0, 0.0, false])
	var step := 0.5
	var z := 0.0
	while z < leg:  # (the corner behind: steps of floor she can't walk into)
		var r := Rect2(ir.position.x, ir.position.z + z, maxf(0.2, leg - z - step * 0.5), step)
		L._blocks.append([r, ir])
		z += step
	L.nav_refresh.call_deferred(Rect2(ir.position.x, ir.position.z, leg, leg))


## A length of moulding on the 45° wall, from `back` to `out` metres off its line (- behind), heights h0..h1, its ends
## cut along the room's two walls (at offset o its half-length is half + o): a closed box with slanted ends.
func _mitred(mid: Vector3, half: float, back: float, out: float, h0: float, h1: float) -> ArrayMesh:
	var c := []
	for o in [back, out]:
		for e in [-1.0, 1.0]:
			c.append(mid + facing * o + along * (half + o) * e)  # [back -, back +, out -, out +]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var quad := func(a: Vector3, b: Vector3, cc: Vector3, d: Vector3):
		var n := (b - a).cross(d - a).normalized()
		st.set_normal(n)
		for v in [a, b, cc, a, cc, d]:
			st.add_vertex(v)
	var lo := Vector3(0, h0, 0)
	var hi := Vector3(0, h1, 0)
	quad.call(c[2] + lo, c[3] + lo, c[3] + hi, c[2] + hi)  # (the face)
	quad.call(c[2] + hi, c[3] + hi, c[1] + hi, c[0] + hi)  # (the top)
	quad.call(c[0] + lo, c[1] + lo, c[3] + lo, c[2] + lo)  # (the underside)
	quad.call(c[1] + lo, c[0] + lo, c[0] + hi, c[1] + hi)  # (the back)
	quad.call(c[0] + lo, c[2] + lo, c[2] + hi, c[0] + hi)  # (the ends, along the room's walls)
	quad.call(c[3] + lo, c[1] + lo, c[1] + hi, c[3] + hi)
	var m := st.commit()
	return m


## The granite memorial: polished black stone in three tall slabs, a fine fleck and a soft sheen, in a gilt moulded
## frame with rosettes at its corners and a key-fret band under HALL OF HEROES (cut and gilded, a sakura mon either
## side); each name on its own engraved bronze plate (the Developer 2026-10-30: "try an engraved bronze plate for each
## pilot's name"), the empty places a faint outline where a plate will go.
func _draw_granite() -> void:
	var c := _art
	var sz := Vector2(size_px)
	var f := serif()
	c.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.075, 0.08, 0.09))
	var rng := RandomNumberGenerator.new()
	rng.seed = 1998
	for i in int(sz.x * sz.y / 900.0):  # (the stone's fleck)
		var p := Vector2(rng.randf() * sz.x, rng.randf() * sz.y)
		var g := rng.randf_range(0.11, 0.2)
		c.draw_rect(Rect2(p, Vector2(2, 2)), Color(g, g, g * 1.08))
	for k in 3:  # (the polish: soft diagonal sheens)
		var x0 := sz.x * (0.15 + 0.33 * k)
		c.draw_colored_polygon(PackedVector2Array([Vector2(x0, 0), Vector2(x0 + 70, 0), Vector2(x0 - 140, sz.y), Vector2(x0 - 210, sz.y)]),
			Color(1, 1, 1, 0.035))
	for k in [1, 2]:  # (the joints between the three slabs)
		var x := sz.x * float(k) / 3.0
		c.draw_line(Vector2(x, 0), Vector2(x, sz.y), Color(0.02, 0.02, 0.025), 4.0)
		c.draw_line(Vector2(x + 3, 0), Vector2(x + 3, sz.y), Color(0.2, 0.21, 0.23), 1.5)
	_gilt_frame(c, Rect2(Vector2.ZERO, sz), 14.0)
	var top := SIGN_M * PX
	var t := "HALL  OF  HEROES"
	var fs := 50
	var tw := f.get_string_size(Lang.t(t), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var base := top * 0.5 + f.get_ascent(fs) * 0.3
	_cut(c, f, Vector2(sz.x * 0.5 - tw * 0.5, base), t, fs, GOLD)
	for side in [-1, 1]:
		_sakura(c, Vector2(sz.x * 0.5 + side * (tw * 0.5 + 34), top * 0.5 - 2), 14.0)
		var jt := "英霊の間" if side < 0 or pages <= 1 else "WALL  %d / %d" % [page + 1, pages]
		var jw := f.get_string_size(Lang.t(jt), HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
		var jx := sz.x * 0.5 - tw * 0.5 - 76 - jw if side < 0 else sz.x * 0.5 + tw * 0.5 + 76
		_cut(c, f, Vector2(jx, base - 8), jt, 26, Color(GOLD, 0.8))
	_fret(c, Rect2(sz.x * 0.04, top - 20, sz.x * 0.92, 12))
	for k in per_page:
		var i := page * per_page + k
		var r := plate_rect(k).grow_individual(-6, -2, -6, -2)
		if i >= order.size():
			c.draw_rect(r, Color(0.13, 0.135, 0.15), false, 1.5)
			continue
		draw_bronze(c, r)
		var inner := Rect2((r.position + Vector2(16, 10)) / S_BRONZE, (r.size - Vector2(32, 20)) / S_BRONZE)
		for ln in HallWall.fit_plaque(f, order[i], inner):
			var at: Vector2 = (ln["at"] as Vector2) * S_BRONZE
			var s := roundi(int(ln["size"]) * S_BRONZE)
			_engrave(c, f, at, ln["text"], s, CUT if ln["col"] == HallWall.C_NAME else CUT.lerp(BRONZE_LO, 0.45))


## A cast bronze plate in r: shadow on the stone, a moulded rim lit from the top left, the field polished with a
## brushed grain, a fine bead inside the rim, a screw rosette in each corner. Grows with the plate (the raised card).
static func draw_bronze(c: CanvasItem, r: Rect2) -> void:
	var u := clampf(r.size.y / 100.0, 0.5, 4.0)
	c.draw_rect(Rect2(r.position + Vector2(3, 5) * u, r.size), Color(0, 0, 0, 0.6))
	var b := 6.0 * u
	var o := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	var q := r.grow(-b)
	var n := [q.position, Vector2(q.end.x, q.position.y), q.end, Vector2(q.position.x, q.end.y)]
	var mid := BRONZE_HI.lerp(BRONZE_LO, 0.5)
	c.draw_colored_polygon(PackedVector2Array([o[0], o[1], n[1], n[0]]), BRONZE_HI.lerp(Color.WHITE, 0.12))  # (top)
	c.draw_colored_polygon(PackedVector2Array([o[0], n[0], n[3], o[3]]), BRONZE_HI)  # (left)
	c.draw_colored_polygon(PackedVector2Array([o[3], n[3], n[2], o[2]]), BRONZE_LO)  # (bottom)
	c.draw_colored_polygon(PackedVector2Array([o[1], o[2], n[2], n[1]]), BRONZE_LO.lerp(mid, 0.4))  # (right)
	c.draw_polygon(PackedVector2Array([n[0], n[1], n[2], n[3]]),
		PackedColorArray([mid.lerp(BRONZE_HI, 0.35), mid.lerp(BRONZE_HI, 0.35), mid.lerp(BRONZE_LO, 0.3), mid.lerp(BRONZE_LO, 0.3)]))
	var y := q.position.y + 2.0 * u
	var j := 0
	while y < q.end.y:  # (the brushed grain)
		c.draw_line(Vector2(q.position.x, y), Vector2(q.end.x, y), Color(1, 0.9, 0.7, 0.05) if j % 2 == 0 else Color(0, 0, 0, 0.05), 1.0 * u)
		y += 2.5 * u
		j += 1
	c.draw_rect(r, Color(0.12, 0.07, 0.03), false, 1.5 * u)
	var bead := q.grow(-3.0 * u)
	c.draw_rect(Rect2(bead.position + Vector2(0.8, 0.8) * u, bead.size), Color(1, 0.88, 0.62, 0.35), false, 1.0 * u)
	c.draw_rect(bead, Color(0.14, 0.08, 0.03, 0.7), false, 1.0 * u)
	for p: Vector2 in o:
		var s := p + Vector2(signf(r.get_center().x - p.x), signf(r.get_center().y - p.y)) * b * 0.5
		c.draw_circle(s + Vector2(0.6, 0.8) * u, 2.4 * u, Color(0.1, 0.06, 0.02))
		c.draw_circle(s, 2.2 * u, BRONZE_HI.lerp(Color.WHITE, 0.2))
		c.draw_line(s - Vector2(1.3, 0) * u, s + Vector2(1.3, 0) * u, Color(0.15, 0.09, 0.04), 0.8 * u)


## Letters engraved into the bronze: the dark cut, its lit lower lip.
static func _engrave(c: CanvasItem, f: Font, at: Vector2, text: String, size: int, col: Color) -> void:
	c.draw_string(f, at + Vector2(0, 1.6), Lang.t(text), HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(1, 0.9, 0.66, 0.55))
	c.draw_string(f, at, Lang.t(text), HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


## A gilt moulded frame w px deep round r: a lit outer bead, a dark hollow, a bright inner fillet, a square block with a
## sakura mon at each corner.
func _gilt_frame(c: CanvasItem, r: Rect2, w: float) -> void:
	var bands := [[0.0, 0.3, GOLD.darkened(0.45)], [0.3, 0.55, GOLD], [0.55, 0.75, GOLD.darkened(0.6)], [0.75, 1.0, GOLD.darkened(0.15)]]
	for bd in bands:
		var a: float = float(bd[0]) * w
		var t: float = (float(bd[1]) - float(bd[0])) * w
		c.draw_rect(r.grow(-a - t * 0.5), bd[2], false, t)
	c.draw_rect(r.grow(-w - 1.0), Color(0, 0, 0, 0.6), false, 2.0)
	for p: Vector2 in [r.position, Vector2(r.end.x - w * 1.8, r.position.y), Vector2(r.position.x, r.end.y - w * 1.8), r.end - Vector2(w, w) * 1.8]:
		var blk := Rect2(p, Vector2(w, w) * 1.8)
		c.draw_rect(blk, GOLD.darkened(0.35))
		c.draw_rect(blk.grow(-2), GOLD.darkened(0.1), false, 2.0)
		_sakura(c, blk.get_center(), w * 0.5)


## A five-petal sakura mon in gold, r its radius.
func _sakura(c: CanvasItem, at: Vector2, r: float) -> void:
	for k in 5:
		var a := -PI * 0.5 + k * TAU / 5.0
		var p := at + Vector2(cos(a), sin(a)) * r * 0.52
		c.draw_circle(p + Vector2(1, 1.5), r * 0.46, Color(0, 0, 0, 0.5))
		c.draw_circle(p, r * 0.46, GOLD.darkened(0.08))
		c.draw_circle(p - Vector2(cos(a), sin(a)) * r * 0.08 - Vector2(0.6, 0.6), r * 0.3, GOLD.lightened(0.15))
	c.draw_circle(at, r * 0.2, GOLD.darkened(0.55))


## A gilt key-fret band in r: a running meander on a ruled line, a rule above and below.
func _fret(c: CanvasItem, r: Rect2) -> void:
	var h := r.size.y
	var col := Color(GOLD, 0.85)
	c.draw_line(r.position - Vector2(0, 3), Vector2(r.end.x, r.position.y - 3), col, 1.5)
	c.draw_line(Vector2(r.position.x, r.end.y + 3), r.end + Vector2(0, 3), col, 1.5)
	c.draw_line(Vector2(r.position.x, r.end.y), r.end, col, 1.5)
	var x := r.position.x
	while x + h < r.end.x:
		var pts := PackedVector2Array()
		for p: Vector2 in [Vector2(0, 1), Vector2(0, 0), Vector2(0.75, 0), Vector2(0.75, 0.72), Vector2(0.3, 0.72), Vector2(0.3, 0.36), Vector2(0.5, 0.36)]:
			pts.append(Vector2(x, r.position.y) + p * h)
		c.draw_polyline(pts, col, 1.5)
		x += h * 1.1


## Letters cut into the stone and gilded: the cut's shadow above, its lit lip below, the gold between.
func _cut(c: CanvasItem, f: Font, at: Vector2, text: String, size: int, col: Color) -> void:
	c.draw_string(f, at + Vector2(0, -1.5), Lang.t(text), HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0, 0, 0, 0.9))
	c.draw_string(f, at + Vector2(0, 1.5), Lang.t(text), HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0.55, 0.57, 0.6, 0.5))
	c.draw_string(f, at, Lang.t(text), HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
