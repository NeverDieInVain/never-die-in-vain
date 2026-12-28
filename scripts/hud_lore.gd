class_name HudLore
## Lore HUD in the seat and chase views. Keep the central sight clear and reserve warm tones for alerts.
const INK := Color(0.44, 1.0, 0.95)
const DIM := Color(0.53, 0.94, 0.90, 0.83)
const LINE := Color(0.10, 0.93, 0.84, 0.94)
const FILL := Color(0.0, 0.09, 0.105, 0.66)
const FILL_SEAT := Color(0.0, 0.065, 0.08, 0.76)
const SHADOW := Color(0.0, 0.07, 0.09, 0.68)
const STRIP := Color(0.45, 0.85, 1.0, 0.28)  # (the faint band along a box's foot)
const YELLOW := Color(0.95, 0.85, 0.25, 0.85)
const PTS := ["N", "NNE", "NE", "ENE", "E", "ESE", "SE", "SSE", "S", "SSW", "SW", "WSW", "W", "WNW", "NW", "NNW"]


static func tape_dx(w: float) -> float:
	# (a narrow screen, 4:3 at 1024: drawn in so the AIRSPEED and ALT boxes clear the roster and the right column,
	# the Developer 2026-12-14 on the 1024x768 shot: "yes")
	return maxf(minf(clampf(w * 0.16, 200.0, 330.0), w * 0.5 - 400.0), 100.0)


static func tape_half(h: float) -> float:
	return clampf(minf(h * 0.27, h * 0.5 - 222.0), 100.0, 300.0)


## A see-through box: a faint fill, a thin outline, the strip along its foot.
static func _frame(ci: CanvasItem, r: Rect2, col: Color, strip := true, fill := FILL) -> void:
	ci.draw_rect(r, fill)
	if strip:
		ci.draw_rect(Rect2(r.position.x + 2.0, r.end.y - 3.0, r.size.x - 4.0, 2.0), Color(col, col.a * 0.32))
	ci.draw_rect(r, Color(col, col.a * 0.85), false, 1.5)


## The same slanted as the reference's panels: the inner end (toward the middle) leans "/" on the left, "\\" on the
## right (its top further in); `both`: the outer end too (a parallelogram: the MainArm / SubArm tabs).
static func _slant_frame(ci: CanvasItem, r: Rect2, side: int, lean: float, col: Color, both := false, fill := FILL) -> void:
	var pts: PackedVector2Array
	var o := lean if both else 0.0
	if side == 0:
		pts = PackedVector2Array([Vector2(r.position.x + o, r.position.y), Vector2(r.end.x + lean, r.position.y), r.end, r.position + Vector2(0.0, r.size.y)])
	else:
		pts = PackedVector2Array([Vector2(r.position.x - lean, r.position.y), Vector2(r.end.x - o, r.position.y), r.end, r.position + Vector2(0.0, r.size.y)])
	ci.draw_colored_polygon(pts, fill)
	ci.draw_rect(Rect2(r.position.x + 2.0, r.end.y - 3.0, r.size.x - 4.0, 2.0), Color(col, col.a * 0.32))
	pts.append(pts[0])
	ci.draw_polyline(pts, Color(col, col.a * 0.85), 1.5)


## The heading strip, lower centre: a thin box, the 16 points scrolling past the middle mark.
static func compass(hud: Hud, f: Font, w: float) -> void:
	var ci: CanvasItem = hud._ci
	var p: PilotMech = hud.p
	var cx := w * 0.5
	var hw := minf(tape_dx(w) - 32.0, 204.0)
	var r := Rect2(cx - hw, hud.size.y - 78.0, hw * 2.0, 30.0)
	if hw > w * 0.5 - 452.0:  # (a narrow screen: the MAIN tabs have its place; over the weapon rows, between the tapes' feet)
		r.position.y = panel_rect(w, hud.size.y, 0, 1).position.y - 58.0
	_frame(ci, r, LINE)
	var hd := fposmod(-rad_to_deg(p.yaw), 360.0)
	var ppd := 4.0  # px a degree
	for k in range(floori((hd - hw / ppd) / 22.5), ceili((hd + hw / ppd) / 22.5) + 1):
		var x := cx + (k * 22.5 - hd) * ppd
		if absf(x - cx) > hw - 18.0:
			continue
		var nm: String = PTS[posmod(k, 16)]
		var big := nm.length() <= 2
		ci.draw_string(f, Vector2(x - 30.0, r.position.y + 19.0), Lang.t(nm), HORIZONTAL_ALIGNMENT_CENTER, 60, 17 if big else 13, INK if big else DIM)
		ci.draw_line(Vector2(x, r.end.y - 2.0), Vector2(x, r.end.y - 7.0), DIM, 1.0)
	ci.draw_line(Vector2(cx, r.end.y - 9.0), Vector2(cx, r.end.y + 2.0), INK, 2.0)
	ci.draw_rect(Rect2(cx - 26, r.end.y, 52, 19), FILL)
	ci.draw_string(f, Vector2(cx - 30.0, r.end.y + 15.0), "%03d" % (roundi(hd) % 360), HORIZONTAL_ALIGNMENT_CENTER, 60, 15, INK)
	# Commanded heading: where the mouse has told the mech to turn (as the standard strip's).
	var lead := rad_to_deg(wrapf(p.yaw - p.yaw_target, -PI, PI))
	if absf(lead) > 1.0:
		var tx := cx + clampf(lead * ppd, -hw + 4.0, hw - 4.0)
		ci.draw_rect(Rect2(tx - 3.0, r.position.y + 2.0, 6.0, 8.0), Hud.AMBER)


## One tall tape: a thin line, caps pointing out, ticks on its outer side scrolling with `v` (no numbers: the box reads it).
## `low`: values under it amber (ALT: the ground's last few metres); `hi`: values over it red (the laser ceiling).
static func _tape(ci: CanvasItem, x: float, cy: float, half: float, side: float, v: float, per_px: float, step: float, low: float, hi: float) -> void:
	var top := cy - half
	var bot := cy + half
	# Double rail with outward end caps, edged so it holds up against sky.
	var rail := PackedVector2Array([Vector2(x + side * 30, top), Vector2(x, top), Vector2(x, bot), Vector2(x + side * 30, bot)])
	ci.draw_polyline(rail, SHADOW, 5.0)
	ci.draw_polyline(rail, INK, 2.5)
	ci.draw_line(Vector2(x + side * 6, top), Vector2(x + side * 6, bot), LINE, 1.5)
	var vv := ceilf((v - half * per_px) / step) * step
	while vv <= v + half * per_px:
		var yy := cy - (vv - v) / per_px
		var mj := is_zero_approx(fmod(absf(vv), step * 5.0))
		var col: Color = Color(INK, 0.7)
		if vv < 0.0:
			col = Color(INK, 0.2)
		elif vv < low:
			col = YELLOW
		elif vv > hi:
			col = Hud.RED
		ci.draw_line(Vector2(x + side * 6.0, yy), Vector2(x + side * (23.0 if mj else 13.0), yy), col, 1.5 if mj else 1.0)
		vv += step


## The small readout box out past a tape: a pointer at the tape, the number and unit, the caption small under it.
static func _box(ci: CanvasItem, f: Font, x: float, cy: float, side: float, num: String, unit: String, cap: String, col: Color) -> void:
	var bw := 104.0
	var bx := x + side * 30.0 - (bw if side < 0.0 else 0.0)
	var r := Rect2(bx, cy - 21.0, bw, 42.0)
	_frame(ci, r, col)
	var tip := x + side * 10.0
	var base := x + side * 30.0
	ci.draw_colored_polygon(PackedVector2Array([Vector2(base, cy - 9.0), Vector2(tip, cy), Vector2(base, cy + 9.0)]), col)
	ci.draw_string(f, r.position + Vector2(2.0, 22.0), Lang.t(num), HORIZONTAL_ALIGNMENT_RIGHT, bw - 36.0, 23, col)
	ci.draw_string(f, r.position + Vector2(bw - 32.0, 22.0), Lang.t(unit), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, col)
	ci.draw_string(f, r.position + Vector2(0.0, 36.0), Lang.t(cap), HORIZONTAL_ALIGNMENT_CENTER, bw, 12, col)


## AIRSPEED (left of the machine) and ALT (right), the split pitch ladder between them, per frame. None of it zoomed in (a player
## 2026-12-17: "FCS indicators render above zoom camera"; the Developer: "Build all four"): the zoom's picture is the aim then, as
## the reticle leaves it (Hud._reticle).
static func tapes(hud: Hud, f: Font, w: float, h: float) -> void:
	if Game.zoom != null and Game.zoom.aiming():
		return
	var p: PilotMech = hud.p
	var ci: CanvasItem = hud._ci
	var cy := h * 0.5
	var half := tape_half(h)
	var dx := tape_dx(w)
	var xl := w * 0.5 - dx
	var xr := w * 0.5 + dx
	# AIRSPEED: 200 km/h over the tape, a tick every 5; amber on boost, the SET bug the throttle's.
	var act := p.speed_kmh()
	var kpp := 100.0 / half
	_tape(ci, xl, cy, half, -1.0, act, kpp, 5.0, -1.0, INF)
	var set_v := hud._tt_set(hud._tt_mode())
	var sy := cy - (set_v - act) / kpp
	if absf(sy - cy) < half:
		ci.draw_rect(Rect2(xl - 18.0, sy - 1.5, 12.0, 3.0), Hud.AMBER if p.boosting else INK)
	_box(ci, f, xl, cy, -1.0, str(roundi(act)), "km/h", "AIRSPEED", Hud.AMBER if p.boosting else INK)
	ci.draw_rect(Rect2(xl - 134, cy + 21, 104, 38), FILL)
	var lx := xl - 30.0 - 132.0
	ci.draw_string(f, Vector2(lx, cy + 38.0), Lang.t(Hud.mode_text(p)), HORIZONTAL_ALIGNMENT_RIGHT, 126, 14, Hud.AMBER if p.inverted() else INK)
	ci.draw_string(f, Vector2(lx, cy + 54.0), "%.1f G" % hud.g_felt, HORIZONTAL_ALIGNMENT_RIGHT, 126, 13, Hud.AMBER if hud.g_felt > 4.0 else DIM)
	if p.noe and not p.haf:
		ci.draw_string(f, Vector2(lx, cy - 28.0), Lang.t("THR %d%%" % roundi(p.cruise * 100.0)), HORIZONTAL_ALIGNMENT_RIGHT, 126, 13, DIM)
	# ALT (over the ground): 60 m over the tape, a tick every two metres; the last 10 m yellow, over the laser ceiling red.
	var agl: float = p.agl
	var mpp := 30.0 / half
	var room: float = hud.lasers.margin
	_tape(ci, xr, cy, half, 1.0, agl, mpp, 2.0, 10.0, agl + room if room <= 900.0 else INF)
	if p.noe and p.assist:
		var hy := cy - (p.noe_agl - agl) / mpp
		if absf(hy - cy) < half:
			ci.draw_rect(Rect2(xr + 6.0, hy - 1.5, 12.0, 3.0), Hud.AMBER)  # (the height the assist holds)
	var ccol: Color = INK if room > LaserNet.MARGIN_EXPOSURE else (Hud.AMBER if room > LaserNet.MARGIN_WARN else Hud.RED)
	_box(ci, f, xr, cy, 1.0, str(roundi(agl)), "m", "ALT", INK)
	var rx := xr + 30.0
	if room <= 900.0 or (not p.noe and not p.grounded):
		ci.draw_rect(Rect2(rx, cy + 21, 104, 38), FILL)
		rx += 5.0
	if room <= 900.0:
		ci.draw_string(f, Vector2(rx, cy + 38.0), Lang.t("CEIL %+d m" % int(hud.lasers.room_m())), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, ccol)
	if not p.noe and not p.grounded:
		var vs: float = p.vel.y
		ci.draw_string(f, Vector2(rx, cy + 51.0), Lang.t("VS %+d m/s" % roundi(vs)), HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
			Hud.AMBER if -vs > PilotMech.LAND_SAFE and not (p.hover and p.hover_assist) else DIM)
	if hud.lasers.ceil_src > 0 and room <= 900.0 and not hud.lasers_unknown:
		var conf: bool = hud.lasers.ceil_src == 2
		ci.draw_string(f, Vector2(rx, cy - 28.0), Lang.t(("LASER CEILING %d m" if conf else "OPS CEILING %d m") % roundi(hud.lasers.ceil_label)),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Hud.AMBER if conf else DIM)
	# The pitch ladder: a split line every 10 degrees of the camera's pitch (none at the horizon), its number at both ends.
	var cam: Camera3D = hud.world_cam if hud.world_cam.current else hud.cockpit.sensor_cam  # (Hud.lore_seat: the head's)
	if cam != null and cam.is_inside_tree():
		var pitch := rad_to_deg(asin(clampf(-cam.global_basis.z.y, -1.0, 1.0)))
		var ppd := h * 0.018
		var lw := minf(dx - 70.0, 150.0)
		var tilt := atan2(cam.global_basis.x.y, cam.global_basis.y.y) if cam == hud.world_cam and preload("res://scripts/chase_roll.gd").live() != 0.0 else 0.0
		if tilt != 0.0:  # (CHASE CAMERA ROLL: FOLLOW TSF: the ladder turned with the horizon, about the sight)
			ci.draw_set_transform_matrix(Transform2D(tilt, Vector2(w * 0.5, cy)) * Transform2D(0.0, Vector2(-w * 0.5, -cy)))
		for k in range(-8, 9):
			if k == 0:
				continue
			var y := cy - (k * 10.0 - pitch) * ppd
			if absf(y - cy) > half - 20.0:
				continue
			# Leave a gap around the sight, including when the pitch crosses a graduation.
			var mid := w * 0.5
			for sign_x in [-1.0, 1.0]:
				var a := Vector2(mid + float(sign_x) * 55.0, y)
				var b := Vector2(mid + float(sign_x) * lw, y)
				if k > 0:
					ci.draw_line(a, b, SHADOW, 3.0)
					ci.draw_line(a, b, DIM, 1.5)
				else:
					ci.draw_dashed_line(a, b, SHADOW, 3.0, 10.0)
					ci.draw_dashed_line(a, b, DIM, 1.5, 10.0)
			var at := Vector2(mid + lw + 6, y + 5)
			ci.draw_string_outline(f, at, Lang.t(str(k * 10)), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 4, SHADOW)
			ci.draw_string(f, at, Lang.t(str(k * 10)), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, INK)
		if tilt != 0.0:
			ci.draw_set_transform_matrix(Transform2D.IDENTITY)


## The TIMER box: the mission's clock, under the radar.
static func clock(hud: Hud, f: Font) -> void:
	var ci: CanvasItem = hud._ci
	var s := int(hud.mission_time)
	var r := Rect2(Vector2(hud.radar_c().x - Hud.RADAR_R, hud.radar_c().y + Hud.RADAR_R + 10.0), Vector2(190.0, 30.0))
	_frame(ci, r, LINE, false)
	ci.draw_line(Vector2(r.position.x + 64.0, r.position.y + 5.0), Vector2(r.position.x + 64.0, r.end.y - 5.0), Color(LINE, 0.5), 1.0)
	ci.draw_string(f, r.position + Vector2(8.0, 20.0), Lang.t("TIMER"), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, DIM)
	ci.draw_string(f, r.position + Vector2(64.0, 23.0), "%02d:%02d:%02d" % [s / 3600, (s / 60) % 60, s % 60], HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 66.0, 21, INK)


## The weapon rows (the Developer 2026-12-09: "main arm = main armament i.e. calibre of gun", "2 rows representing the
## pylon, and hand gun"): each side, a block for the hand gun (bright, at the foot) and one for the pylon gun over it
## (dim unless the pintles are out); in each block a MainArm row (the 36 mm) and a SubArm row (the 120 mm), the rounds
## loaded big at the outer end with the reserve under them, the barrel's name in the middle. The barrel in use is lit,
## the other dimmer. A gun that's down (LOST, JAMMED, HOLSTERED, a shield, a sword on the pylon ...): its block shows
## Hud._gun_row's own words for it (caught in Hud._row_cap).
const ROW_W := 300.0
const ROW_H := 39.0
const TAB_W := 84.0


## Row `r` (0 MainArm, 1 SubArm) of block `blk` (0 the hand gun, 1 the pylon gun) on `side` (0 left, 1 right).
static func panel_rect(w: float, h: float, side: int, blk: int, r := 0) -> Rect2:
	var y := h - 16.0 - 2.0 * ROW_H - 4.0 - blk * (2.0 * ROW_H + 4.0 + 8.0) + r * (ROW_H + 4.0)
	var inset := 16.0 + (2 * blk + 1 - r) * 12.0
	return Rect2(Vector2(inset if side == 0 else w - inset - ROW_W, y), Vector2(ROW_W, ROW_H))


## A barrel's name led by its calibre, as the reference's "36mm ...": the Type-87's own name has none (its main barrel
## is the 36 mm); "AC 120mm APFSDS" -> "120mm APFSDS". `cal`: a modded gun's own "calibre" (Equipment._calibre), before
## the name with any "NN mm" in it taken out.
static func _calibre_name(nm: String, cal := "") -> String:
	var rx := RegEx.create_from_string("([0-9]+) *mm")
	var m := rx.search(nm)
	if cal != "":
		return (cal + "  " + (nm.replace(m.get_string(), "") if m != null else nm).strip_edges()).strip_edges()
	if m == null:
		return "36mm  " + nm
	var rest := nm.replace(m.get_string(), "").replace("AC ", "").replace("AR ", "").strip_edges()
	return (m.get_string(1) + "mm  " + rest).strip_edges()


static func _reserve(b: Dictionary) -> String:
	if b.is_empty():
		return ""
	if b.get("single", false) or not b.has("mag"):
		return str(int(b.get("ammo", 0))) if not b.has("mag") else "0"
	return str(int(b["spare"]) * int(b["mag"]))


static func gun_panels(hud: Hud, f: Font, w: float, h: float) -> void:
	var ci: CanvasItem = hud._ci
	var wp: Weapons = hud.weapons
	var fill := FILL_SEAT if hud.lore_seat else FILL
	var off_a := 0.74  # (the rows of guns that aren't out)
	var slots := ["arms"]
	if wp.pintle_load != "bare" or wp.a10 != null:  # (the A-10's rotaries are its pylon guns: list item 52)
		slots.append("pintles")
	for blk in slots.size():
		var slot: String = slots[blk]
		var on: bool = blk == 0 or wp.use_pintles
		hud._row_cap = []
		hud._gun_row(f, w, 0.0, slot)
		var cells: Array = hud._row_cap
		hud._row_cap = null
		for side in 2:
			var g: Dictionary = wp.guns[slot][side]
			var cell := {}
			for c in cells:
				if int(c["i"]) == side:
					cell = c
			var txt: String = cell.get("txt", "")
			var ccol: Color = cell.get("col", INK)
			if ccol == Hud.CYAN:
				ccol = INK
			var rest := txt.trim_prefix(String(g["name"])).strip_edges() if txt.begins_with(String(g["name"])) else ""
			# (down: not the gun's own count line, or a state that stops it firing)
			var down: bool = not txt.begins_with(String(g["name"])) or g.get("melee", false) or not wp.gun_ok(slot, side) \
				or rest.contains("HOLSTERED") or rest.contains("JAMMED")
			var alt_on: bool = not wp.alt_barrel(g).is_empty() and is_same(wp.alt_barrel(g), g)
			for r in 2:
				var rr := panel_rect(w, h, side, blk, r)
				var lit: bool = on and not down and (r == 1) == alt_on
				var edge := LINE if lit else Color(LINE, 0.55 if on else 0.3)
				_slant_frame(ci, rr, side, 12.0, edge, false, Color(0.0, 0.28, 0.28, 0.88) if lit else fill)
				if lit and blk == 0:
					var tab := Rect2(rr.end.x + 20.0 if side == 0 else rr.position.x - 20.0 - TAB_W, rr.position.y + 4.0, TAB_W, rr.size.y - 4.0)
					_slant_frame(ci, tab, side, 12.0, edge, true, fill)
					ci.draw_string(f, tab.position + Vector2(0.0, 26.0), Lang.t("MAIN" if r == 0 else "SUB"), HORIZONTAL_ALIGNMENT_CENTER, TAB_W, 18, Color(INK, edge.a))
				var col: Color = ccol if lit else Color(INK, 0.75 if on else off_a)
				if down:
					if r == 0:
						ci.draw_string(f, rr.position + Vector2(8.0, 27.0), Lang.t(txt), HORIZONTAL_ALIGNMENT_CENTER, ROW_W - 16.0, hud._fit_px(f, txt, 15, ROW_W - 16.0), ccol if on else Color(ccol, 0.5))
					continue
				var b: Dictionary = wp.main_barrel(g) if r == 0 else wp.alt_barrel(g)
				var outer_x := rr.position.x + 8.0 if side == 0 else rr.end.x - 108.0
				var al := HORIZONTAL_ALIGNMENT_LEFT if side == 0 else HORIZONTAL_ALIGNMENT_RIGHT
				var nx := rr.position.x + 108.0 if side == 0 else rr.position.x + 8.0
				if b.is_empty():
					ci.draw_string(f, Vector2(outer_x, rr.position.y + 26.0), "----", al, 100, 20, Color(col, 0.5))
					continue
				ci.draw_string(f, Vector2(outer_x, rr.position.y + 22.0), Lang.t(str(int(b.get("left", 0)))), al, 100, 22, col)
				# (the reserve in its own small box at the row's outer foot, as the reference's)
				var sb := Rect2(rr.position.x + 3.0 if side == 0 else rr.end.x - 75.0, rr.position.y + 23.0, 72.0, 14.0)
				ci.draw_rect(sb, Color(col, 0.18 * col.a))
				ci.draw_rect(sb, Color(col, 0.6 * col.a), false, 1.0)
				ci.draw_string(f, sb.position + Vector2(4.0, 11.0), Lang.t(_reserve(b)), al, 64, 11, Color(col, col.a * 0.9))
				var nm := _calibre_name(String(b.get("name", "")), String(b.get("calibre", "")))
				ci.draw_string(f, Vector2(nx, rr.position.y + 26.0), Lang.t(nm), HORIZONTAL_ALIGNMENT_CENTER, ROW_W - 116.0, hud._fit_px(f, nm, 17, ROW_W - 116.0), col)  # (a mod's long name: smaller, never cut)
				if lit and not rest.is_empty() and not rest[0].is_valid_int():
					ci.draw_string(f, Vector2(nx, rr.position.y + 36.0), Lang.t(rest), HORIZONTAL_ALIGNMENT_CENTER, ROW_W - 116.0, 10, ccol)  # (RELOADING, EMPTY - [R] RELOAD ...)
				var rl: float = cell.get("rl", -1.0)
				if lit and rl >= 0.0:
					ci.draw_rect(Rect2(rr.position.x + 4.0, rr.end.y - 6.0, (rr.size.x - 8.0) * rl, 3.0), Hud.AMBER)
	# WEPN MODE: the rifles' fire selector, over the left side's MainArm tab. Two kinds of gun in two modes: a box a side, each its hand's.
	var split := wp.modes_split()
	for side in (2 if split else 1):
		var r0 := panel_rect(w, h, side, 0, 0)
		var mr := Rect2(r0.end.x + 32.0 if side == 0 else r0.position.x - 32.0 - TAB_W, r0.position.y - 32.0, TAB_W, 26.0)
		var fm := wp.hand_mode(side) if split else wp.shown_mode()
		var mc: Color = INK if fm == "AUTO" else Hud.AMBER
		_slant_frame(ci, mr, side, 9.0, mc, true, fill)
		ci.draw_string(f, mr.position + Vector2(4 if side == 0 else -4, 18), ("%s " % "LR"[side] if split else "") + Lang.t(fm), HORIZONTAL_ALIGNMENT_CENTER, mr.size.x, 16, mc)


const SAFE_MOST := 90.0  # px: the widest a SAFE tag gets (ours: 42); at 1280 wide the standard layout's left one just clears the chips
static var _safe := {}  # Vector2(px, most) -> safe_word's answer
static var _safe_of := "SAFE"  # ... for this word


## SAFE in the game's language, for a tag 42 wide: [the word, its size (px at most), the tag's width]. A longer word widens the
## tag up to `most`, then gets smaller. Worked out once for a word (drawn per frame); English is always [SAFE, px, 42].
static func safe_word(f: Font, px: int, most: float) -> Array:
	var s := Lang.t("SAFE")
	if s != _safe_of:
		_safe.clear()
		_safe_of = s
	var k := Vector2(px, most)
	if not _safe.has(k):
		var n := px
		while s != "SAFE" and n > 7 and f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, n).x > most - 4.0:
			n -= 1
		_safe[k] = [s, n, clampf(ceilf(f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, n).x) + 4.0, 42.0, most) if s != "SAFE" else 42.0]
	return _safe[k]


## SAFE beside each block whose group is on safe, both sides (Hud._safe_tags, per frame). The hand guns': by the row the
## MAIN / SUB tab isn't on. The pylon guns', out or stowed: between the PINTLES badge and the WEPN MODE box.
## (THE RING SIGHT LAYOUT's too, at its own panels: HudFan.safe_at.)
static func safe_tags(hud: Hud, f: Font, w: float, h: float) -> void:
	var wp: Weapons = hud.weapons
	for blk in 2:
		var slot: String = ["arms", "pintles"][blk]
		if not wp.safe[slot] or (blk == 1 and wp.pintle_load == "bare" and not wp.use_pintles):  # (the A-10's rotaries: "bare", and out)
			continue
		for side in 2:
			var g: Dictionary = wp.guns[slot][side]
			var alt_on: bool = not wp.alt_barrel(g).is_empty() and is_same(wp.alt_barrel(g), g)
			var rr := panel_rect(w, h, side, blk, 0 if blk == 0 and alt_on else 1)
			var tag := Rect2(rr.end.x + 20.0 if side == 0 else rr.position.x - 62.0, rr.position.y + (11.0 if blk == 0 else -8.0), 42.0, 17.0)
			if not hud.lore:
				tag.position = HudFan.safe_at(w, h, side, blk if wp.pintle_load != "bare" or wp.a10 != null else 0)  # (a machine with no pylon guns: one panel a side)
			var word := safe_word(f, 14, SAFE_MOST)  # (a longer word: LORE's tag grows to the middle of the screen, the ring sight's along its panel's edge)
			if hud.lore == (side == 1):
				tag.position.x -= word[2] - tag.size.x
			tag.size.x = word[2]
			hud._ci.draw_rect(tag, FILL_SEAT)
			hud._ci.draw_string(f, tag.position + Vector2(0.0, 14.0), word[0], HORIZONTAL_ALIGNMENT_CENTER, tag.size.x, word[1], Hud.AMBER)


## How far the gauges' column moves down for right_col's boxes (Hud._col).
const COL_DROP := 128.0


static func _band_col(v: float) -> Color:
	return INK if v > 0.3 else (Hud.AMBER if v > 0.12 else Hud.RED)


## The top right as the reference's (the Developer 2026-12-09: "top right: make like this"): the line-art machine with a
## tall bar either side of it (the left and right jump units' integrity), and under it one thin frame showing mean armour integrity with a thin integrity bar.
static func right_col(hud: Hud, f: Font, w: float) -> void:
	var p: PilotMech = hud.p
	var ci: CanvasItem = hud._ci
	var pr := DamageHolo.panel_rect(w, hud.size.y)
	# The jump units' bars, low either side of the figure.
	for i in 2:
		var v := clampf(p.part_ratio("l_jump" if i == 0 else "r_jump"), 0.0, 1.0)
		var col := _band_col(v)
		var bh := pr.size.y * 0.42
		var br := Rect2(pr.position.x + pr.size.x * 0.13 if i == 0 else pr.end.x - pr.size.x * 0.13 - 12.0, pr.end.y - bh - 24.0, 12.0, bh)
		ci.draw_rect(br, Color(col, 0.12))
		ci.draw_rect(br, Color(col, 0.7), false, 1.0)
		ci.draw_rect(Rect2(br.position.x + 2.0, br.end.y - 2.0 - (bh - 4.0) * v, 8.0, (bh - 4.0) * v), Color(col, 0.75))
	# Propellant stays in the shared gauge with leak and tank damage cues.
	var tot := 0.0
	var mx := 0.0
	for k in p.part_hp:
		tot += maxf(float(p.parts[k]), 0.0)
		mx += float(p.part_hp[k])
	var rows := [["ARMOUR", tot / maxf(mx, 1.0)]]
	var box := Rect2(pr.position.x, pr.end.y + 2.0, pr.size.x, 30.0)
	ci.draw_rect(box, FILL)
	ci.draw_rect(box, Color(LINE, 0.7), false, 1.0)
	for i in rows.size():
		var v: float = rows[i][1]
		var col := _band_col(v)
		var y := box.position.y + 4.0 + i * 29.0
		ci.draw_string(f, Vector2(box.position.x + 6.0, y + 13.0), Lang.t(rows[i][0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, col)
		ci.draw_string(f, Vector2(box.position.x, y + 16.0), "%d" % roundi(v * 100.0), HORIZONTAL_ALIGNMENT_RIGHT, box.size.x - 26.0, 17, col)
		ci.draw_string(f, Vector2(box.end.x - 22.0, y + 16.0), "%", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, col)
		var bar := Rect2(box.position.x + 4.0, y + 19.0, box.size.x - 8.0, 5.0)
		ci.draw_rect(bar, Color(col, 0.15))
		ci.draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(v, 0.0, 1.0), bar.size.y)), Color(col, 0.75))
