class_name HudFan
## THE RING SIGHT LAYOUT: an alternate third-person HUD (the Developer 2026-11-27, from a fan's reference: "main reticle with a
## bigger circle outside it, speed and altitude as vertical lines left and right of the TSF, then the four panels bottom
## left and right for weapon read out / ammo count, radar top left and our damage hologram thing top right").
## SETTINGS > GAMEPLAY > HUD STYLE (Game.gfx "hudstyle": STANDARD / RING SIGHT; --gfx=hudstyle:ring), third person
## only (Hud.fan: the chase / outside camera live); the cockpit's HUD is never touched.
##   over layer, per frame: the ring round the reticle (ring), the scrolling SPEED and ALTITUDE tapes (tapes);
##   static layer: the four weapon panels (gun_panels; the rows are Hud._gun_row's own, placed by Hud._gx / _gdx).
## hud.gd moves the rest while it's on: the radar top left (Hud.radar_c), the roster under it (Hud.roster_top), the
## damage hologram top right (DamageHolo.top), the mode figure where SPEED stood, the
## left column's gauges and chips under the damage box (Hud._col); the big SPEED / ALT blocks, the
## throttle tape and the altitude ladder are left out (the tapes carry theirs: SET bug, mode, G, ceiling, VS, assist).

const PANEL := Vector2(264, 34)
const PANEL_GAP := 18.0
const DARK := Color(0.0, 0.04, 0.07, 0.45)


## The tapes' x either side of the screen's middle, and their half height.
static func tape_dx(w: float) -> float:
	return clampf(w * 0.15, 190.0, 320.0)


static func tape_half(h: float) -> float:
	return clampf(h * 0.24, 140.0, 280.0)


## The big ring round the reticle at `c`: a thin circle, a toothed rim outside it, four long ticks in.
static func ring(hud: Hud, c: Vector2, col: Color) -> void:
	var ci: CanvasItem = hud._ci
	var r := clampf(hud.size.y * 0.085, 58.0, 100.0)
	ci.draw_arc(c, r, 0, TAU, 72, DARK, 5.0, true)
	ci.draw_arc(c, r, 0, TAU, 72, Color(col, 0.7), 1.6, true)
	ci.draw_arc(c, r * 0.62, 0, TAU, 48, Color(col, 0.22), 1.0, true)
	for k in 48:
		var d := Vector2.from_angle(TAU * k / 48.0)
		ci.draw_line(c + d * (r + 2.0), c + d * (r + (9.0 if k % 4 == 0 else 5.0)), Color(col, 0.6), 1.5, true)
		if k % 12 == 0:
			ci.draw_line(c + d * (r - 14.0), c + d * (r - 2.0), Color(col, 0.8), 2.0, true)


## One tape: the line at x, end caps, the ticks every `step` (major every `major`, labelled) scrolling past the middle.
## `side`: -1 the left tape (the box to its left, ticks and labels to its right), +1 the right one (mirrored).
static func _tape(hud: Hud, f: Font, x: float, cy: float, half: float, side: float, v: float, per_px: float, step: float, major: float, vmin: float) -> void:
	var ci: CanvasItem = hud._ci
	var top := cy - half
	var bot := cy + half
	ci.draw_rect(Rect2(x - 3.0 if side < 0.0 else x - 15.0, top, 18.0, bot - top), Color(0.0, 0.04, 0.07, 0.22))
	ci.draw_line(Vector2(x, top), Vector2(x, bot), Hud.CYAN, 2.0)
	for yy in [top, bot]:
		ci.draw_line(Vector2(x, yy), Vector2(x - side * 16.0, yy), Hud.CYAN, 2.0)
	var vv := maxf(ceilf((v - half * per_px) / step) * step, vmin)
	while vv <= v + half * per_px:
		var yy := cy - (vv - v) / per_px
		var mj := is_zero_approx(fmod(vv, major))
		ci.draw_line(Vector2(x, yy), Vector2(x - side * (11.0 if mj else 6.0), yy), Hud.CYAN if mj else Hud.CYAN_DIM, 2.0 if mj else 1.0)
		if mj and absf(yy - cy) > 26.0:
			if side < 0.0:
				ci.draw_string(f, Vector2(x + 15.0, yy + 4.0), Lang.t(str(roundi(vv))), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Hud.CYAN_DIM)
			else:
				ci.draw_string(f, Vector2(x - 55.0, yy + 4.0), Lang.t(str(roundi(vv))), HORIZONTAL_ALIGNMENT_RIGHT, 40, 11, Hud.CYAN_DIM)
		vv += step


## The readout box on a tape's outer side, its pointer on the line: the number, its unit, a caption under it.
static func _box(hud: Hud, f: Font, x: float, cy: float, side: float, num: String, unit: String, cap: String, col: Color) -> Rect2:
	var ci: CanvasItem = hud._ci
	var bw := 104.0
	var r := Rect2(x + side * 12.0 - (bw if side < 0.0 else 0.0), cy - 21.0, bw, 42.0)
	ci.draw_rect(r, Color(0.02, 0.06, 0.1, 0.72))
	ci.draw_rect(r, col, false, 1.5)
	ci.draw_colored_polygon(PackedVector2Array([Vector2(x + side * 2.0, cy), Vector2(x + side * 12.0, cy - 6.0), Vector2(x + side * 12.0, cy + 6.0)]), col)
	ci.draw_string(f, r.position + Vector2(4, 22), Lang.t(num), HORIZONTAL_ALIGNMENT_RIGHT, 62, 22, col)
	ci.draw_string(f, r.position + Vector2(69, 22), Lang.t(unit), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, col)
	ci.draw_string(f, r.position + Vector2(0, 37), Lang.t(cap), HORIZONTAL_ALIGNMENT_CENTER, bw, 10, Color(col, 0.7))
	return r


## SPEED (left of the TSF) and ALTITUDE (right), per frame.
static func tapes(hud: Hud, f: Font, w: float, h: float) -> void:
	var p: PilotMech = hud.p
	var ci: CanvasItem = hud._ci
	var cy := h * 0.5
	var half := tape_half(h)
	var dx := tape_dx(w)
	# SPEED: 200 km/h over the tape; the SET bug (the throttle's), amber on boost.
	var xl := w * 0.5 - dx
	var act := p.speed_kmh()
	var kpp := 100.0 / half
	_tape(hud, f, xl, cy, half, -1.0, act, kpp, 10.0, 50.0, 0.0)
	var set_v := hud._tt_set(hud._tt_mode())
	var sy := clampf(cy - (set_v - act) / kpp, cy - half, cy + half)
	var scol: Color = Hud.AMBER if p.boosting else Hud.CYAN
	ci.draw_polyline(PackedVector2Array([Vector2(xl + 10, sy - 6), Vector2(xl + 3, sy), Vector2(xl + 10, sy + 6), Vector2(xl + 10, sy - 6)]), scol, 2.0)
	var br := _box(hud, f, xl, cy, -1.0, str(roundi(act)), "km/h", "SPEED", scol)
	ci.draw_string(f, Vector2(br.position.x, br.end.y + 16.0), Lang.t(Hud.mode_text(p)), HORIZONTAL_ALIGNMENT_RIGHT, br.size.x, 14, Hud.AMBER if p.inverted() else Hud.CYAN)
	ci.draw_string(f, Vector2(br.position.x, br.end.y + 32.0), "%.1f G" % hud.g_felt, HORIZONTAL_ALIGNMENT_RIGHT, br.size.x, 13, Hud.AMBER if hud.g_felt > 4.0 else Hud.CYAN_DIM)
	if p.noe and not p.haf:
		ci.draw_string(f, Vector2(br.position.x, br.position.y - 8.0), Lang.t("THR %d%%" % roundi(p.cruise * 100.0)), HORIZONTAL_ALIGNMENT_RIGHT, br.size.x, 13, Hud.CYAN_DIM)
	# ALTITUDE (over the ground): 120 m over the tape; the ground shaded, the laser ceiling red above its line.
	var xr := w * 0.5 + dx
	var mpp := 60.0 / half
	var agl: float = p.agl
	_tape(hud, f, xr, cy, half, 1.0, agl, mpp, 5.0, 20.0, 0.0)
	var gy := cy + agl / mpp
	if gy < cy + half:
		ci.draw_rect(Rect2(xr - 15.0, gy, 18.0, cy + half - gy), Color(Hud.CYAN, 0.16))
		ci.draw_line(Vector2(xr - 18.0, gy), Vector2(xr + 6.0, gy), Hud.CYAN, 2.0)
	var room: float = hud.lasers.margin
	var ccol: Color = Hud.CYAN if room > LaserNet.MARGIN_EXPOSURE else (Hud.AMBER if room > LaserNet.MARGIN_WARN else Hud.RED)
	if room <= 900.0:
		var cyy := cy - room / mpp
		if cyy > cy - half:
			cyy = minf(cyy, cy + half)
			ci.draw_rect(Rect2(xr - 15.0, cy - half, 18.0, cyy - (cy - half)), Color(1, 0.15, 0.1, 0.25))
			ci.draw_line(Vector2(xr - 20.0, cyy), Vector2(xr + 6.0, cyy), Hud.RED, 3.0)
	if p.noe and p.assist:
		var hy := clampf(cy - (p.noe_agl - agl) / mpp, cy - half, cy + half)
		ci.draw_line(Vector2(xr - 12.0, hy), Vector2(xr - 2.0, hy), Hud.AMBER, 3.0)  # (the height the assist holds)
	var ar := _box(hud, f, xr, cy, 1.0, str(roundi(agl)), "m", "ALTITUDE", Hud.CYAN)
	ci.draw_string(f, Vector2(ar.position.x, ar.end.y + 16.0), Lang.t("CEIL ----" if room > 900.0 else "CEIL %+d m" % int(hud.lasers.room_m())), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, ccol)
	if not p.noe and not p.grounded:
		var vs: float = p.vel.y
		ci.draw_string(f, Vector2(ar.position.x, ar.end.y + 32.0), Lang.t("VS %+d m/s" % roundi(vs)), HORIZONTAL_ALIGNMENT_LEFT, -1, 13,
			Hud.AMBER if -vs > PilotMech.LAND_SAFE and not (p.hover and p.hover_assist) else Hud.CYAN_DIM)
	if hud.lasers.ceil_src > 0 and room <= 900.0 and not hud.lasers_unknown:
		var conf: bool = hud.lasers.ceil_src == 2
		ci.draw_string(f, Vector2(ar.position.x, ar.position.y - 8.0), Lang.t(("LASER CEILING %d m" if conf else "OPS CEILING %d m") % roundi(hud.lasers.ceil_label)),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Hud.AMBER if conf else Hud.CYAN_DIM)


## A weapon panel's box: `side` 0 left / 1 right, `row` 0 the hand gun (lower), 1 the pintle gun (over it).
static func panel_rect(w: float, h: float, side: int, row: int) -> Rect2:
	var y := h - 234.0 - row * (PANEL.y + PANEL_GAP)  # (over the radio log, bottom left)
	return Rect2(Vector2(24.0 if side == 0 else w - 24.0 - PANEL.x, y), PANEL)


## Where a panel's SAFE tag goes (42 x 17, HudLore.safe_tags): on its top edge, by the MAIN ARM / PINTLE tab.
static func safe_at(w: float, h: float, side: int, row: int) -> Vector2:
	var r := panel_rect(w, h, side, row)
	return Vector2(r.end.x - 116.0 if side == 0 else r.position.x + 74.0, r.position.y - 17.0)


## The four weapon panels (static layer): bottom left the left hand and left pintle, bottom right the right ones;
## each row is Hud._gun_row's own text (rounds / magazines, RELOADING, JAMMED, LOST ...), in a box with its slot's tag.
static func gun_panels(hud: Hud, f: Font, w: float, h: float) -> void:
	var ci: CanvasItem = hud._ci
	var slots := ["arms"]
	if hud.weapons.pintle_load != "bare" or hud.weapons.a10 != null:  # (the A-10's rotaries are its pylon guns: list item 52)
		slots.append("pintles")
	for row in slots.size():
		var on: bool = row == 0 or hud.weapons.use_pintles
		for side in 2:
			var r := panel_rect(w, h, side, row)
			ci.draw_rect(r, Color(0.02, 0.06, 0.1, 0.68))
			ci.draw_rect(r, Hud.CYAN if on else Hud.CYAN_DIM, false, 1.5)
			var tr := Rect2(r.position.x if side == 1 else r.end.x - 70.0, r.position.y - 13.0, 70.0, 13.0)
			ci.draw_rect(tr, Color(Hud.CYAN, 0.75 if on else 0.3))
			ci.draw_string(f, tr.position + Vector2(0, 10.5), Lang.t("MAIN ARM" if row == 0 else "PINTLE"), HORIZONTAL_ALIGNMENT_CENTER, 70, 10, Color(0.0, 0.05, 0.08))
		var r0 := panel_rect(w, h, 0, row)
		hud._gx = r0.position.x + (PANEL.x - 220.0) * 0.5
		hud._gdx = panel_rect(w, h, 1, row).position.x - r0.position.x
		hud._gun_row(f, w, r0.position.y + 2.0, slots[row])
	hud._gdx = 0.0  # (back to the middle rows' places)
