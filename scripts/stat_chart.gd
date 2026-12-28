extends Control
## THE HANGAR'S PERFORMANCE CHART (Klein on Discord 2026-12-17, Ace Combat Zero's radar chart; the Developer 2026-12-22: "stats
## are already in for modders, but a diagram shown in the hangar could be done for current tsf stats"): a hexagon at the foot of
## the LOADOUT tab's left column for the machine picked there, the standard machine's outline dashed behind it.
##
## Every figure comes from what the game flies and fights with (TsfStats: the machine's "armour" and "move", its tsf.json's or
## its data file's, a mod's laid on), as a share of the standard machine's, 1.0 = the standard. An axis is the plain average
## of its groups, a group the plain average of its keys:
##   SPEED      legs (walk_speed, run_speed, skim_speed), jump mode (hover_speed, hover_top, climb), NOE (noe_speed; with the
##              AIR DRAG trial on also / sqrt("drag_fwd"), as the top speed goes. The machine's shape only: the loadout's
##              drag is the same on every machine)
##   ACCEL      legs (ground_accel, skim_accel), jump mode (hover_accel, hover_boost), NOE (noe_accel)
##   HANDLING   turning (turn, noe_turn), the flight path in NOE (noe_carve, roll_rate), braking (hover_brake, noe_brake)
##   ARMOUR     the hull (torso, back), the limbs (arms, legs), the rest (head, jump units, pylons): each group's HP together
##   EVASION    off the legs (hop, jump), in the air (jink), in NOE (noe_strafe), the hard dash (dash)
##   ENDURANCE  propellant (1 / burn), heat (1 / heat, cool, 1 / dash_heat)
## So all 27 "move" keys and all 11 parts count. "drag_side" (how soon a free skid dies) isn't shown: neither more nor less is better.
## A TSA (the A-10, PilotMech.tsa_low) flies on its own figures (PilotMech.TSA_*), with no skim, hop, jink, roll or hard dash:
## those count as they are against the standard machine's, what it can't do as 0.
##
## Drawn 0 at the middle to RIM at the edge, the standard's 100% at two thirds; past the rim it stays on it, the figure by
## the name says how much. In the hangar's own units (LoadoutEditor.BASE_H, scaled with it), redrawn only when a figure changes.

const AXES := ["SPEED", "ACCEL", "HANDLING", "ARMOUR", "EVASION", "ENDURANCE"]  # (clockwise from the top)
const RIM := 1.5
const R := 58.0
const SIZE := Vector2(300, 196)
const MID := Vector2(150, 112)
const FS := 11
const LINE := LoadoutEditor.AMBER
const GRID := LoadoutEditor.CYAN

var vals := PackedFloat32Array()


func _init() -> void:
	size = SIZE
	custom_minimum_size = SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## The machine picked ("" none: hidden).
func show_machine(id: String) -> void:
	visible = id != ""
	if not visible:
		return
	var v := values(id)
	if v != vals:
		vals = v
		queue_redraw()


## Where it goes on a page of this size: under the left column, at the foot of the screen. A column too long for that (many mod
## machines, an open list): beside its foot, over the page's foot lines.
func place(col: Control, page: Vector2) -> void:
	var foot := page.y - LoadoutEditor.FOOT_H
	position = Vector2(col.position.x, foot - SIZE.y)
	if col.position.y + col.get_combined_minimum_size().y + 8.0 > position.y:
		position = Vector2(col.position.x + LoadoutEditor.COL_W + 8.0, page.y - 84.0 - SIZE.y)


## Machine `id`'s six figures, AXES' order, 1.0 = the standard machine.
static func values(id: String) -> PackedFloat32Array:
	var m := TsfStats.move_of(id)
	var a := TsfStats.armour_of(id)
	var ff := Game.jump_style_ff
	var tsa := MechModel.is_a10(id)
	var can := 0.0 if tsa else 1.0  # (skim, hop, jink, roll, hard dash)
	var noe := float(m["noe_speed"]) * (PilotMech.TSA_NOE / PilotMech.FF_NOE_TOP if tsa else 1.0)
	var k_noe := PilotMech.TSA_NOE_ACCEL / PilotMech.NOE_THRUST if tsa else 1.0
	if Game.aero_trial:
		noe /= sqrt(float(TsfStats.flight_of(id)["drag_fwd"]) / float(TsfStats.DEFAULT["drag_fwd"]))
	var k_walk := PilotMech.TSA_WALK / PilotMech.WALK_SPEED if tsa else 1.0
	var k_run := PilotMech.TSA_RUN / PilotMech.RUN_SPEED if tsa else 1.0
	var k_hover := PilotMech.TSA_SPEED / PilotMech.HOVER_SPEED if tsa else 1.0
	var k_top := PilotMech.TSA_TOP / (PilotMech.FF_BOOST_TOP if ff else PilotMech.HOVER_TOP) if tsa else 1.0
	var k_acc := PilotMech.TSA_ACCEL / (PilotMech.FF_ACCEL if ff else PilotMech.HOVER_ACCEL) if tsa else 1.0
	var k_brake := PilotMech.TSA_BRAKE / PilotMech.HOVER_BRAKE if tsa else 1.0
	var boost := float(m["hover_boost"]) * (PilotMech.TSA_BOOST_ACCEL / (PilotMech.FF_BOOST_ACCEL if ff else PilotMech.HOVER_BOOST_ACCEL) if tsa else 1.0)
	var heat: Array = [1.0 / float(m["heat"]), float(m["cool"])]
	if not tsa:
		heat.append(1.0 / float(m["dash_heat"]))
	return PackedFloat32Array([
		_avg([_avg([float(m["walk_speed"]) * k_walk, float(m["run_speed"]) * k_run, float(m["skim_speed"]) * can]),
			_avg([float(m["hover_speed"]) * k_hover, float(m["hover_top"]) * k_top, float(m["climb"])]), noe]),
		_avg([_avg([float(m["ground_accel"]), float(m["skim_accel"]) * can]), _avg([float(m["hover_accel"]) * k_acc, boost]), float(m["noe_accel"]) * k_noe]),
		_avg([_avg([float(m["turn"]), float(m["noe_turn"])]), _avg([float(m["noe_carve"]), float(m["roll_rate"]) * can]),
			_avg([float(m["hover_brake"]) * k_brake, float(m["noe_brake"])])]),
		_avg([_hp(a, ["torso", "back"]), _hp(a, ["l_arm", "r_arm", "l_leg", "r_leg"]), _hp(a, ["head", "l_jump", "r_jump", "l_pintle", "r_pintle"])]),
		_avg([_avg([float(m["hop"]) * can, float(m["jump"])]), float(m["jink"]) * can, float(m["noe_strafe"]), float(m["dash"]) * can]),
		_avg([1.0 / float(m["burn"]), _avg(heat)])])


static func _avg(v: Array) -> float:
	var s := 0.0
	for x: float in v:
		s += x
	return s / v.size()


static func _hp(a: Dictionary, parts: Array) -> float:
	var s := 0.0
	var s0 := 0.0
	for p: String in parts:
		s += float(a[p])
		s0 += float(PilotMech.PART_MAX[p])
	return s / s0


static func _at(i: int, v: float) -> Vector2:
	return MID + Vector2.UP.rotated(i * TAU / 6.0) * R * clampf(v / RIM, 0.0, 1.0)


static func _hex(v: Callable) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 7:
		out.append(_at(i % 6, v.call(i % 6)))
	return out


func _draw() -> void:
	if vals.size() != 6:
		return
	var f: Font = Game.font
	draw_rect(Rect2(Vector2.ZERO, SIZE), LoadoutEditor.BG)
	draw_rect(Rect2(Vector2.ZERO, SIZE), Color(GRID, 0.25), false, 1.0)
	draw_string(f, Vector2(10, 18), Lang.t("PERFORMANCE"), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, LoadoutEditor.AMBER)
	var w := f.get_string_size(Lang.t("PERFORMANCE"), HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	draw_string(f, Vector2(18 + w, 18), "性能", HORIZONTAL_ALIGNMENT_LEFT, -1, FS, Color(LoadoutEditor.AMBER, 0.5))
	# (the key: the dashes are the standard machine)
	var kw := f.get_string_size(Lang.t("STANDARD"), HORIZONTAL_ALIGNMENT_LEFT, -1, FS).x
	draw_string(f, Vector2(SIZE.x - 10 - kw, 18), Lang.t("STANDARD"), HORIZONTAL_ALIGNMENT_LEFT, -1, FS, Color(LoadoutEditor.DIM, 0.75))
	draw_dashed_line(Vector2(SIZE.x - 38 - kw, 14), Vector2(SIZE.x - 16 - kw, 14), Color(LoadoutEditor.TEXT, 0.7), 1.0, 4.0)
	# the web: the rim, half way in, the spokes
	draw_polyline(_hex(func(_i): return RIM), Color(GRID, 0.4), 1.0, true)
	draw_polyline(_hex(func(_i): return RIM * 0.5), Color(GRID, 0.15), 1.0, true)
	for i in 6:
		draw_line(MID, _at(i, RIM), Color(GRID, 0.15), 1.0, true)
	# the machine: six triangles from the middle (any shape fills, a flat side too), its outline, the standard's over it
	var p := _hex(func(i): return vals[i])
	for i in 6:
		if absf((p[i] - MID).cross(p[i + 1] - MID)) > 0.5:
			draw_colored_polygon(PackedVector2Array([MID, p[i], p[i + 1]]), Color(LINE, 0.28))
	draw_polyline(p, LINE, 1.6, true)
	var s := _hex(func(_i): return 1.0)
	for i in 6:
		draw_dashed_line(s[i], s[i + 1], Color(LoadoutEditor.TEXT, 0.7), 1.0, 4.0)
	# the names, each with its figure (amber when it isn't the standard's)
	for i in 6:
		var pc := roundi(vals[i] * 100.0)
		var fig := "%d%%" % pc
		var fc: Color = LoadoutEditor.AMBER if pc != 100 else LoadoutEditor.TEXT
		var nc := Color(LoadoutEditor.DIM, 0.85)
		var nw := f.get_string_size(Lang.t(AXES[i]), HORIZONTAL_ALIGNMENT_LEFT, -1, FS).x
		var fw := f.get_string_size(fig, HORIZONTAL_ALIGNMENT_LEFT, -1, FS).x
		var at := _at(i, RIM)
		if i % 3 == 0:  # (top and bottom: on one line)
			var x := MID.x - (nw + 6.0 + fw) * 0.5
			var y := at.y - 6.0 if i == 0 else at.y + 15.0
			draw_string(f, Vector2(x, y), Lang.t(AXES[i]), HORIZONTAL_ALIGNMENT_LEFT, -1, FS, nc)
			draw_string(f, Vector2(x + nw + 6.0, y), fig, HORIZONTAL_ALIGNMENT_LEFT, -1, FS, fc)
		else:
			var right := i < 3
			draw_string(f, Vector2(at.x + 9.0 if right else at.x - 9.0 - nw, at.y - 1.0), Lang.t(AXES[i]), HORIZONTAL_ALIGNMENT_LEFT, -1, FS, nc)
			draw_string(f, Vector2(at.x + 9.0 if right else at.x - 9.0 - fw, at.y + 13.0), fig, HORIZONTAL_ALIGNMENT_LEFT, -1, FS, fc)
