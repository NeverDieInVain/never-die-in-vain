class_name LoungeDoor
extends Node2D
## A sliding blast door in the lounge's pixel art: the painted door in the background is cut in
## two and its halves slide apart into the frame, showing the dark doorway behind, with a status
## lamp above (green: it opens for you, red: locked). The lounge sets `want` each frame from who
## is standing near it; the door tweens itself open or shut and hisses when it starts to move.
## Coordinates are background texture pixels (the parent carries the background's scale).
##
## Two kinds:
##   FRONT doors (on north/south walls, facing the camera): cut from the painted door in the
##     background; the halves slide apart sideways.
##   SIDE doors (on east/west walls, seen edge-on in the 3/4 view): drawn here as a narrow frame
##     on the wall line, two jambs and two panels that slide apart ALONG the wall (up and down on
##     screen) into the jambs, a dark doorway between them, light spilling onto the room's floor
##     and the status lamp on the top jamb. `face` is then the frame's rect on the wall.
##   WALL doors (the original hub's side-wall doors, 2026-10-17): cut through an east / west wall band seen from above
##     (painted: tools/lobby_hub_art.py wall_door, after GPT's reference sheet); the leaves' top edges (`face`) slide
##     north and south into pockets, leaving a dark gap through the band; the lamp in the wall top below.
##   RIM doors (the lobby build's south exits, H3c: docs/lobby_redesign/options.md "Animated doors on the
##     south exits"): a door in the low south rim seen from above, two thick slabs in the rim's top edge
##     that slide apart sideways into the rim and close behind you; a status lamp on the rim beside it
##     (green open, dim shut). `face` is the opening in the rim. Normal: open in 0.35 s, close 0.6 s after
##     the last pilot leaves, in 0.45 s. HEAVY (the HANGAR's blast door, hazard stripes): open in 0.8 s
##     with an ease-in, close 1.0 s after, in 1.0 s, a lower motor whine and a clunk at the end of travel.

const SPEED := 3.2  # open-amount per second (~0.3 s to open)
const OPEN_SFX := preload("res://audio/lounge/door_open.mp3")
const CLOSE_SFX := preload("res://audio/lounge/door_close.mp3")

var face: Rect2  # the painted door in the background texture (side doors: the frame on the wall)
var tex: Texture2D
var side := false  # an edge-on door in an east/west wall
var room_side := 1.0  # side doors: which way the room is (+1: east of the wall, -1: west)
var open := 0.0
var want := false
var locked := false
var label := ""  # drawn on a small plate under the lamp (bedroom numbers, SEALED)
var _sfx: AudioStreamPlayer2D
var _moving := false
var rim := false  # a sliding pair in the south rim (set_rim)
var wall := false  # an opening in a side wall, drawn mostly in the art (set_wall)
var heavy := false  # the HANGAR's blast door
var _hold := 0.0  # rim doors: how long the door stays open after the last pilot leaves


## dir: the way you walk through it from the room (a side door when it's sideways).
func _init(t: Texture2D, f: Rect2, dir := Vector2.UP) -> void:
	tex = t
	face = f
	side = absf(dir.x) > absf(dir.y)
	room_side = -signf(dir.x) if side else 1.0
	_sfx = AudioStreamPlayer2D.new()
	_sfx.bus = Game.sfx_bus()
	_sfx.volume_db = -6.0
	_sfx.max_distance = 1400.0
	add_child(_sfx)
	_sfx.position = f.get_center()
	set_process(false)


## A RIM door (see the header): `f` is the opening in the rim (texture px).
func set_rim(is_heavy: bool) -> void:
	rim = true
	side = false
	heavy = is_heavy
	_sfx.volume_db = -10.0 if not heavy else -7.0  # (quiet in the lounge mix)


## A WALL door (see the header): `f` is the opening in the side wall (texture px).
func set_wall(open_t: Texture2D = null, open_pos := Vector2.ZERO, lamp_pos := Vector2.ZERO) -> void:
	wall = true
	side = true
	_open_tex = open_t
	_open_at = open_pos
	_lamp_at = lamp_pos


var _open_tex: Texture2D  # wall doors: the open state (GPT's sheet), faded in over the painted closed state
var _open_at := Vector2.ZERO
var _lamp_at := Vector2.ZERO


## Called every frame by the lounge; cheap when nothing changes.
func set_want(on: bool) -> void:
	if rim:
		if on:
			_hold = 1.0 if heavy else 0.6
		if on == want:
			return
		if not on and _hold > 0.0:
			set_process(true)  # (closes once the hold runs out: _process)
			return
	if on == want:
		return
	want = on
	_sfx.stream = OPEN_SFX if on else CLOSE_SFX
	_sfx.pitch_scale = (0.62 if heavy else 1.0)
	_sfx.play()
	set_process(true)


## Snap open (you just came through it): it closes behind you once nobody is near.
func snap_open() -> void:
	open = 1.0
	want = true
	queue_redraw()
	set_process(true)


func _process(dt: float) -> void:
	if rim and want and _hold > 0.0 and not _held_now:
		_hold -= dt
		if _hold <= 0.0:
			want = false
			_sfx.stream = CLOSE_SFX
			_sfx.pitch_scale = 0.62 if heavy else 1.0
			_sfx.play()
	_held_now = false
	var target := 1.0 if want else 0.0
	var spd := SPEED
	if rim:
		spd = (1.0 / 0.8 if heavy else 1.0 / 0.35) if want else (1.0 / 1.0 if heavy else 1.0 / 0.45)
	var was := open
	open = move_toward(open, target, spd * dt)
	if rim and heavy and was != target and open == target:  # the clunk at the end of travel
		_sfx.stream = CLOSE_SFX
		_sfx.pitch_scale = 0.45
		_sfx.play()
	queue_redraw()
	if open == target and not (rim and want and _hold > 0.0):
		set_process(false)


var _held_now := false  # (rim doors: someone was near this frame)


## Rim doors: someone's within reach this frame (keeps it open; the hold counts down once they've gone).
func keep_open() -> void:
	_held_now = true
	_hold = 1.0 if heavy else 0.6
	if not want:
		set_want(true)
	elif not is_processing():
		set_process(true)


func is_open() -> bool:
	return open > 0.75


func _draw() -> void:
	if wall:
		_draw_wall()
		return
	if side:
		_draw_side()
		return
	if rim:
		_draw_rim()
		return
	var r := face
	var half := r.size.x * 0.5
	var s := half * smoothstep(0.0, 1.0, open) * 0.92  # how far each half has slid into the frame
	if open > 0.0:
		draw_rect(r, Color(0.02, 0.025, 0.04))  # the dark doorway
		draw_rect(Rect2(r.position.x, r.end.y - 6, r.size.x, 6), Color(0.85, 0.65, 0.2, 0.35 * open))  # light spill
	# Left half: its right edge slides left (we draw what is left of it at the frame's edge).
	var lw := half - s
	if lw > 0.5:
		draw_texture_rect_region(tex, Rect2(r.position.x, r.position.y, lw, r.size.y), Rect2(r.position.x + s, r.position.y, lw, r.size.y))
	var rw := half - s
	if rw > 0.5:
		draw_texture_rect_region(tex, Rect2(r.position.x + half + s, r.position.y, rw, r.size.y), Rect2(r.position.x + half, r.position.y, rw, r.size.y))
	if open > 0.0 and open < 1.0:  # the panel seams
		draw_line(Vector2(r.position.x + lw, r.position.y), Vector2(r.position.x + lw, r.end.y), Color(0, 0, 0, 0.6), 2.0)
		draw_line(Vector2(r.position.x + half + s, r.position.y), Vector2(r.position.x + half + s, r.end.y), Color(0, 0, 0, 0.6), 2.0)
	# Status lamp over the door.
	var lamp := Vector2(r.get_center().x, r.position.y - 7)
	var col := Color(1.0, 0.25, 0.2) if locked else (Color(0.3, 1.0, 0.45) if open > 0.0 else Color(0.95, 0.7, 0.25))
	draw_rect(Rect2(lamp - Vector2(10, 3), Vector2(20, 6)), Color(0.05, 0.05, 0.07))
	draw_rect(Rect2(lamp - Vector2(8, 2), Vector2(16, 4)), col)
	if label != "" and open < 0.5:
		var f: Font = Game.font
		var w := f.get_string_size(Lang.t(label), HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		var at := Vector2(r.get_center().x - w * 0.5, r.position.y + r.size.y * 0.42)
		draw_rect(Rect2(at - Vector2(4, 12), Vector2(w + 8, 16)), Color(0.04, 0.05, 0.07, 0.85))
		draw_string(f, at, Lang.t(label), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1.0, 0.45, 0.4) if locked else Color(0.6, 0.9, 1.0))


const STEEL := Color("#566074")
const STEEL_LIT := Color("#8c97ab")
const STEEL_DARK := Color("#2c3240")
const FRAME := Color("#1f2430")
const HAZARD := Color("#d4a020")


## The edge-on door: jambs at both ends of the frame, panels sliding along the wall into them.
func _draw_side() -> void:
	var r := face
	var e := smoothstep(0.0, 1.0, open)
	var jamb := 13.0
	var y0 := r.position.y + jamb
	var y1 := r.end.y - jamb
	var half := (y1 - y0) * 0.5
	var s := half * e * 0.94  # how far each panel has slid into its jamb
	var lit_x := r.end.x if room_side > 0.0 else r.position.x  # the room-facing edge
	# The doorway through the wall, and the light from the other side spilling onto our floor.
	draw_rect(Rect2(r.position.x, y0, r.size.x, y1 - y0), Color(0.02, 0.025, 0.04))
	if open > 0.0:
		var spill := Rect2(lit_x if room_side > 0.0 else lit_x - 18.0, y0 + half - s, 18.0, 2.0 * s)
		draw_rect(spill, Color(0.85, 0.65, 0.2, 0.28 * open))
		draw_rect(Rect2(r.position.x + 2, y0 + half - s, r.size.x - 4, 2.0 * s), Color(0.85, 0.65, 0.2, 0.12 * open))
	# The panels: steel, lit on the room-facing edge, hazard stripes where they meet.
	var px := r.position.x + 4.0
	var pw := r.size.x - 8.0
	for k in 2:
		var top := k == 0
		var h := half - s
		if h < 0.5:
			continue
		var py := y0 if top else y0 + half + s
		draw_rect(Rect2(px, py, pw, h), STEEL)
		draw_rect(Rect2(lit_x - 3.0 if room_side > 0.0 else lit_x, py, 3.0, h).intersection(Rect2(px, py, pw, h)), STEEL_LIT)
		draw_rect(Rect2(r.position.x + 4.0 if room_side > 0.0 else r.end.x - 7.0, py, 3.0, h), STEEL_DARK)
		draw_line(Vector2(r.get_center().x, py + 3.0), Vector2(r.get_center().x, py + h - 3.0), STEEL_DARK, 1.0)
		var edge := py + h - 5.0 if top else py  # the leading edge, at the middle of the frame
		if h > 6.0:
			draw_rect(Rect2(px, edge, pw, 5.0), HAZARD)
			var i := 0
			while px + i * 6.0 < px + pw:
				draw_rect(Rect2(px + i * 6.0, edge, 3.0, 5.0).intersection(Rect2(px, edge, pw, 5.0)), Color(0.08, 0.08, 0.1))
				i += 1
	if open > 0.0 and open < 1.0:  # the seam between them
		draw_line(Vector2(px, y0 + half), Vector2(px + pw, y0 + half), Color(0, 0, 0, 0.5), 1.0)
	# Jambs, standing a little proud of the wall into the room.
	for jy in [r.position.y, y1]:
		var jr := Rect2(r.position.x - 3.0, jy, r.size.x + 6.0, jamb)
		draw_rect(jr.grow(1.0), Color(0, 0, 0, 0.55))
		draw_rect(jr, FRAME)
		draw_rect(Rect2(jr.position.x, jr.position.y, jr.size.x, 3.0), STEEL_LIT.darkened(0.25))
		draw_rect(Rect2(lit_x - 2.0 if room_side > 0.0 else lit_x - 1.0, jy + 3.0, 3.0, jamb - 3.0), STEEL)
	# Status lamp on the top jamb, and the plate under the bottom one.
	var lamp := Vector2(r.get_center().x, r.position.y + 7.0)
	var col := Color(1.0, 0.25, 0.2) if locked else (Color(0.3, 1.0, 0.45) if open > 0.0 else Color(0.95, 0.7, 0.25))
	draw_rect(Rect2(lamp - Vector2(7, 3), Vector2(14, 6)), Color(0.05, 0.05, 0.07))
	draw_rect(Rect2(lamp - Vector2(5, 2), Vector2(10, 4)), col)
	draw_rect(Rect2(lamp - Vector2(9, 5), Vector2(18, 10)), Color(col.r, col.g, col.b, 0.18))
	if label != "" and open < 0.5:
		var f: Font = Game.font
		var w := f.get_string_size(Lang.t(label), HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		var at := Vector2(r.get_center().x + room_side * (r.size.x * 0.5 + 6.0) - (w if room_side < 0.0 else 0.0), r.position.y + 10)
		draw_rect(Rect2(at - Vector2(4, 12), Vector2(w + 8, 16)), Color(0.04, 0.05, 0.07, 0.85))
		draw_string(f, at, Lang.t(label), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1.0, 0.45, 0.4) if locked else Color(0.6, 0.9, 1.0))


## The wall door (round 2, the Developer: "use gpts style version"): GPT's own side-wall door (its reference sheet,
## docs/gpt/images/hub-side-wall-door-reference-20261017012521.png), the closed state painted into the picture, the open
## state (the leaves in their pockets, the dark gap through the wall) a sprite faded in over it as the door opens; the
## status lamp on GPT's lamp in the wall top below the door.
func _draw_wall() -> void:
	if _open_tex != null and open > 0.0:
		draw_texture(_open_tex, _open_at, Color(1, 1, 1, smoothstep(0.0, 1.0, open)))
	if _lamp_at != Vector2.ZERO:
		var col := Color(1.0, 0.25, 0.2) if locked else (Color(0.3, 1.0, 0.45) if open > 0.0 else Color(0.95, 0.7, 0.25))
		draw_rect(Rect2(_lamp_at - Vector2(2.5, 1.5), Vector2(5, 3)), col)
		draw_rect(Rect2(_lamp_at - Vector2(6, 4), Vector2(12, 8)), Color(col.r, col.g, col.b, 0.2))


## The rim door: two slabs in the rim's top edge, sliding apart into the rim either side; the lamp beside.
func _draw_rim() -> void:
	var r := face
	var e := open
	if heavy:
		e = e * e  # (heavy: eases in)
	else:
		e = smoothstep(0.0, 1.0, e)
	var half := r.size.x * 0.5
	var s := half * e  # how far each slab has slid into the rim
	var y0 := r.position.y
	var h := 18.0
	if open > 0.0:
		draw_rect(Rect2(r.position.x, y0, r.size.x, h), Color(0.02, 0.025, 0.04))  # the doorway beyond
		draw_rect(Rect2(r.position.x + half - s, y0 - 3.0, 2.0 * s, 3.0), Color(0.85, 0.65, 0.2, 0.35 * open))  # light spill
	for k in 2:
		var x0 := r.position.x - s if k == 0 else r.position.x + half + s
		var sl := Rect2(x0, y0, half, h)
		draw_rect(sl.grow(1.0), Color(0.03, 0.04, 0.06))
		draw_rect(sl, STEEL)
		draw_rect(Rect2(sl.position, Vector2(sl.size.x, 4.0)), STEEL_LIT)
		draw_rect(Rect2(sl.position.x, sl.end.y - 4.0, sl.size.x, 4.0), STEEL_DARK)
		if heavy:  # hazard stripes on the blast slabs
			var i := 0
			while i * 12.0 < sl.size.x:
				var sx := sl.position.x + i * 12.0
				draw_rect(Rect2(sx, y0 + 5.0, 6.0, h - 10.0).intersection(sl), HAZARD)
				i += 1
		var edge := sl.end.x - 3.0 if k == 0 else sl.position.x  # the leading edge, meeting in the middle
		draw_rect(Rect2(edge, y0, 3.0, h), STEEL_DARK)
	# The status lamp on the rim, right of the opening.
	var lamp := Vector2(r.end.x + half + 10.0, y0 + h * 0.5)
	var col := Color(0.3, 1.0, 0.45) if open > 0.05 else Color(0.25, 0.32, 0.28)
	draw_rect(Rect2(lamp - Vector2(7, 4), Vector2(14, 8)), Color(0.05, 0.05, 0.07))
	draw_rect(Rect2(lamp - Vector2(5, 2), Vector2(10, 4)), col)
	if open > 0.05:
		draw_rect(Rect2(lamp - Vector2(10, 6), Vector2(20, 12)), Color(col.r, col.g, col.b, 0.18))
