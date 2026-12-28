class_name ModeFigure
extends Control
## THE MODE FIGURE (the Developer: "a little 3D animation to show the player easily/quickly what
## mode they are in"): a small cyan hologram of the TSF over the SPEED readout, posed and moving
## the way the machine is - read in the corner of the eye without reading the mode label under it.
##   STAND / WALK / RUN    upright, the gait's speed and swing, the ground ticking by underneath
##   SKIM                  boosting on the legs: a lunge, the units swung back and burning
##   LEAP                  a jump on the legs: tucked, no flame
##   HOVER / JUMP          JUMP MODE, up on the units: legs hanging, plumes down to the ground and the
##                         dust they kick up, a slow bob; moving it leans in and the units swing back
##   NOE                   a downhill skier's tuck just off a runway rushing past, the trail streaming
##   INVERTED              the same, rolled over (amber)
##   HAF                   dead level and prone (a plane), the ground far below, cloud wisps going by
##   DOWN                  on its back (red, blinking)
##   ON FOOT               the pilot out of the machine (amber), walking or running
## Boost turns the plumes amber. A change of state blends the pose over ~0.25 s and flashes the
## frame, so the change itself catches the eye.
##
## Drawn, not rendered: the figure is ~18 boxes posed by hand-rolled forward kinematics, projected
## through a fixed 3/4 view and drawn back to front (each box's three faces toward the viewer,
## shaded by a fixed light, cyan edges): real 3D, but no SubViewport, no camera, no render pass.
## It is rebuilt at HZ (30) and the canvas keeps the last one in between: ~60 quads a frame for
## the 2D renderer, and the GDScript rebuild (logged by --modefig-test) a few tens of microseconds
## 30 times a second. Hidden (HUD hidden, option off, debrief, controls sheet): _process returns at
## once and nothing is drawn.
## SETTINGS > GAMEPLAY > HUD MODE FIGURE (Game.gfx("modefig"), on by default;
## --gfx=modefig:off for a run). Spectating, it shows the watched pilot (their state carries
## enough: NOE / HAF / downed / on the ground or not).
## Tests: --modefig-test logs every state change (and the pose it settles into) and the rebuild
## cost every 5 s; --auto=modes (autopilot(), main.gd) tours every state in ~40 s.

const HZ := 24.0  # rebuilds a second while it moves
const CALM_HZ := 8.0  # standing still, or down
const BASE := 104.0  # px square at 720 lines
const CYAN := Color(0.45, 0.85, 1.0)
const AMBER := Color(1.0, 0.68, 0.2)
const RED := Color(1.0, 0.18, 0.15)
const PANEL := Color(0.02, 0.06, 0.1, 0.62)
const FILL_DARK := Color(0.01, 0.04, 0.07)
const FLAME_CORE := Color(0.9, 0.97, 1.0)

## The pose: one float array, degrees for the angles (figure units ~ metres, feet at y 0).
enum {LEAN, PY, ROLL, THL, THR, KNL, KNR, FTL, FTR, SHL, SHR, ELL, ELR, UNIT, FLAME, TORSO, GROUND, HEAD, PX, VROLL, ZOOM, SKI, N}
## PX: the root's x (centres a long, flat body); VROLL: the view rolled on the screen (HAF: by
## _level_roll, so the figure's forward axis - the prone body, the ground under it - draws dead level
## instead of dipping ~5 degrees with the 3/4 view); ZOOM: the figure's scale (HAF's long flat body:
## 0.8); SKI: the feet lengthened into skis (NOE: 1).
const CAPTION := {"stand": "STAND", "walk": "WALK", "run": "RUN", "skim": "SKIM", "leap": "LEAP", "hover": "HOVER",
	"jump": "JUMP", "noe": "NOE", "inverted": "INVERTED", "haf": "HAF", "down": "DOWN", "foot": "ON FOOT"}

var hud: Hud
var state := ""  # what it shows ("" hidden)
var caption := ""
var _want := ""  # a state waiting out the debounce
var _want_t := 0.0
var _acc := 1.0
var _font := Game.own_font()  # (its own shaped-text cache: Game.own_font)
var _t := 0.0
var _phase := 0.0  # gait phase (rad)
var _scroll := 0.0  # ground / streak scroll (figure units)
var _since := 9.0  # s since the last state change (flash and blend)
var _dt := 1.0 / HZ  # this rebuild's step
var _pose := PackedFloat32Array()
var _goal := PackedFloat32Array()
var _col := CYAN
var _flame_col := CYAN
var _human := false
var _on := true
var _k := 1.0  # px scale (screen height / 720, clamped)
var _laid_h := -1.0
var _inset_up := false  # (HatchCam's inset up: laid out clear of it)
var _laid_sizes := false  # (--modefig-test: the other screen sizes' places logged once)
# The built picture (what _draw issues): back-to-front quads and flames, the backdrop lines.
var _nq := 0  # quads this build
var _fp := PackedVector2Array()  # their corners (4 each)
var _fcol := PackedColorArray()  # fill
var _ecol := PackedColorArray()  # rim (a 0: none)
var _keys := PackedFloat64Array()  # per quad: depth and index packed in one float (sorted natively: no lambda sort)
var _tri_pts := PackedVector2Array()  # the triangle list _draw hands over in one call
var _tri_cols := PackedColorArray()
var _idx := {}  # quad count -> its index array (made once per count)
var _edge := CYAN
var _lines := PackedVector2Array()  # backdrop segments (pairs)
var _line_cols := PackedColorArray()  # one per segment
var _dust: Array = []  # [centre, radius, alpha]
var _view := Basis()
var _view0 := Basis()  # the fixed 3/4 view (_view: it, rolled by the pose's VROLL)
var _level_roll := 0.0  # degrees that bring the figure's +x level on the screen
var _scale := 4.6
var _centre := Vector2.ZERO
# --modefig-test
var _test := false
var _cost_us := 0
var _cost_max := 0
var _builds := 0
var _draw_us := 0
var _draws := 0
var _cost_t := 0.0
var _seen := {}


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pose.resize(N)
	_goal.resize(N)
	_test = "--modefig-test" in OS.get_cmdline_user_args()
	_view0 = Basis(Vector3.RIGHT, deg_to_rad(12.0)) * Basis(Vector3.UP, deg_to_rad(-25.0))
	_view = _view0
	var fx := _view0 * Vector3.RIGHT
	_level_roll = rad_to_deg(atan2(-fx.y, fx.x))


func _ready() -> void:
	if "--modefig-bench" in OS.get_cmdline_user_args():
		_bench.call_deferred()
	_apply_option()
	Game.quality_changed.connect(_apply_option)
	_set_goal("stand", null)
	_pose = _goal.duplicate()


func _apply_option() -> void:
	_on = bool(Game.gfx("modefig"))
	if not _on:
		visible = false


## What the figure shows for pilot `p` ("" nothing). `ghost`: a spectated pilot's puppet (no
## hover / jets flags in its state: off the ground and not NOE is jump mode).
static func state_of(p: PilotMech, ghost := false) -> String:
	if p == null or p.phase == "pod" or p.scooter != null:
		return ""
	if p.phase != "mech":
		return "foot"
	if p.downed or p.pinned:
		return "down"
	if p.haf:
		return "haf"
	if p.noe:
		return "inverted" if p.inverted() else "noe"
	var hv := Vector2(p.vel.x, p.vel.z).length()
	if p.hover or (p.jets_lit and not p.grounded) or (ghost and not p.grounded and p.agl > 2.0):
		return "jump" if hv > 18.0 else "hover"
	if not p.grounded and p.agl > 1.0:
		return "leap"
	if p.boosting and hv > 20.0:
		return "skim"
	if hv < 1.5:
		return "stand"
	return "walk" if hv < 20.0 else "run"


func _process(delta: float) -> void:
	if hud == null or not _on:
		return
	var p := _subject()
	var show := p != null and not hud.lore and hud.is_visible_in_tree() and not hud.show_controls and hud.results.is_empty() and hud.aa.is_empty()
	var st := state_of(p, p != hud.p) if show else ""
	if st == "":
		if visible and _test:
			LogBatch.out("MODEFIG hidden (%s)" % ("no pilot" if p == null else ("HUD hidden" if not hud.is_visible_in_tree() else ("debrief / sheet" if show == false else "pod"))))
		if visible:
			visible = false
			state = ""
		return
	if not visible:
		visible = true
		_acc = 1.0
	_acc += delta
	# Still (standing, down, past the blend): a calm rate; anything moving: HZ.
	var calm := state == st and _since > 0.5 and (st == "down" or (st == "stand" or st == "foot") and Vector2(p.vel.x, p.vel.z).length() < 0.8)
	if _acc < 1.0 / (CALM_HZ if calm else HZ):
		return
	var dt := minf(_acc, 0.25)
	_acc = 0.0
	var t0 := Time.get_ticks_usec()
	_layout()
	_step(p, st, dt)
	_build()
	queue_redraw()
	var us := Time.get_ticks_usec() - t0
	if p.get_parent() and p.get_parent().has_method("_prof"):
		p.get_parent()._prof("modefig", t0)
	if _test:
		_cost_us += us
		_cost_max = maxi(_cost_max, us)
		_builds += 1
		_cost_t += dt
		if _cost_t >= 5.0:
			LogBatch.out("MODEFIG cost [%s]: %d rebuilds in %.1f s, mean %.1f us, worst %d us; %d draws, mean %.1f us (%.3f ms/s in all)" % [state, _builds, _cost_t, float(_cost_us) / _builds, _cost_max,
				_draws, float(_draw_us) / maxi(_draws, 1), (_cost_us + _draw_us) / 1000.0 / _cost_t])
			_draw_us = 0
			_draws = 0
			_cost_us = 0
			_cost_max = 0
			_builds = 0
			_cost_t = 0.0


## Whose state: the player, or (dead, spectating) the watched pilot's puppet.
func _subject() -> PilotMech:
	var p: PilotMech = hud.p
	if p == null:
		return null
	if p.alive:
		return p
	if not hud.spectating.is_empty() and hud.spec_p != null:
		return hud.spec_p
	return null


## In the left column, on the SPEED text's x (56; the throttle tape is left of 40, the SPEED bracket
## at 40): directly ABOVE the SPEED block (the Developer: "on the left, maybe above or below SPEED"),
## between it and the roster / the objective box over it - shrunk a little if the gap is tight
## (720 lines with a full flight). No room there (an objective box under the roster at 720): right
## of PROPELLANT / HEAT (under the chips the DATALINK log grows up over that corner); then under the
## X / F / weapons chips; then the old place right of the km/h column - each only if clear of the
## objective box, the on-foot visor readout and HatchCam's EXT CAM inset. Grows with the screen past
## 720 lines. Re-laid each rebuild (a few compares): the objective box, the roster and the inset
## come and go.
func _layout() -> void:
	_laid_h = hud.size.y
	_k = clampf(hud.size.y / 720.0, 0.85, 1.6)
	var hc := HatchCam.inst
	_inset_up = hc != null and is_instance_valid(hc) and hc.vp != null
	var pl := _place(hud.size, hc.inset_rect() if _inset_up else Rect2())
	var r: Rect2 = pl[0]
	if _test and (r.position != position or r.size != size):
		LogBatch.out("MODEFIG layout %s %s (screen %s%s)" % [pl[1], r, hud.size, ", EXT CAM inset up" if _inset_up else ""])
		if not _laid_sizes:
			_laid_sizes = true
			var was := hud.objective
			for obj in ["", "TEST OBJECTIVE"]:
				hud.objective = obj
				for sz in [Vector2(1280, 720), Vector2(1920, 1080), Vector2(2560, 1080), Vector2(1024, 768)]:
					var q: Array = _place(sz, Rect2())
					LogBatch.out("MODEFIG layout at %s%s: %s %s" % [sz, " with an objective box" if obj != "" else "", q[1], q[0]])
			hud.objective = was
	position = r.position
	size = r.size


## Where it goes on a screen this size ([rect, which place]); `inset`: the EXT CAM inset (size 0: none).
func _place(scr: Vector2, inset: Rect2) -> Array:
	var h := scr.y
	var w := scr.x
	var s := roundf(BASE * clampf(h / 720.0, 0.85, 1.6))
	if hud.fan and hud.size == scr:  # (THE RING SIGHT LAYOUT: where the SPEED block stood, the roster under the radar above it)
		var fr := Rect2(56.0, h * 0.5 + 62.0 - s, s, s)
		if hud.objective != "" and fr.intersects(hud._objective_rect()):  # (a short screen: the objective box is there)
			return [Rect2(46.0 + hud.log_w(), h - 56.0 - s, s, s), "beside the radio log (ring sight layout)"]
		return [fr, "where SPEED stood (ring sight layout)"]
	var block: Array[Rect2] = []  # what it must stay off
	var orc: Rect2 = hud._objective_area() if not hud.op_board.is_empty() else hud._objective_rect()
	if hud.size != scr:  # (the test's other screen sizes: the objective box as hud.gd would place it there)
		var oy := maxf(84.0, 36.0 + hud._roster_step() * (Game.wing.size() + 1)) if w >= 1200.0 else h - 100.0
		if oy + 90.0 > h * 0.5 - 75.0:
			oy = h - 100.0
		orc.position.y = oy
	if hud.has_objective() or not hud.op_board.is_empty():
		block.append(orc.grow(4.0))
	if inset.size.x > 0.0:
		block.append(inset.grow(6.0))
	var p := hud.p
	if p != null and p.phase == "foot":
		block.append(Rect2(30, h - 150, 300, 120).grow(4.0))  # (hud.gd's on-foot visor readout)
	# The roster's foot (and the objective box under it, when it's up there) - as the throttle tape.
	var above := 36.0 + hud._roster_step() * (Game.wing.size() + 1)
	if (hud.has_objective() or not hud.op_board.is_empty()) and orc.position.y < h * 0.5:
		above = maxf(above, orc.end.y)
	var bracket_top := h * 0.5 - 70.0
	var r := Rect2()
	var where := ""
	var sa := minf(s, floorf(bracket_top - 6.0 - (above + 8.0)))
	if sa >= maxf(s * 0.8, 80.0):
		r = Rect2(56.0, bracket_top - 6.0 - sa, sa, sa)
		where = "above SPEED"
	if where == "" or _hits(r, block):
		var chips_end := h * 0.5 + (230.0 if WeaponsOrder.in_play or WeaponsOrder.player_leads() else 202.0)
		if LeadOrders.mode != "" and h >= LeadOrders.CHIP_LOW:
			chips_end += 28.0
		var cands := [[Rect2(292.0, h * 0.5 + 66.0, s, s), "beside the gauges"],
			[Rect2(56.0, chips_end, s, s), "below the chips"],
			[Rect2(258.0, h * 0.5 - 74.0, s, s), "right of SPEED"]]
		where = ""
		for c in cands:
			var cr: Rect2 = c[0]
			if cr.end.y <= h - 4.0 and cr.end.x <= w and not _hits(cr, block):
				r = cr
				where = c[1]
				break
		if where == "":
			r = cands[2][0]
			if inset.size.x > 0.0:
				r.position.x = roundf(inset.end.x + 10.0)
			where = "fallback"
	r.position = r.position.round()
	return [r, where]


static func _hits(r: Rect2, block: Array[Rect2]) -> bool:
	for b in block:
		if r.intersects(b):
			return true
	return false


func _step(p: PilotMech, st: String, dt: float) -> void:
	_dt = dt
	_t += dt
	_since += dt
	# Debounce: a state must hold 0.1 s (a bump off the ground mid-run is not a LEAP); the big
	# switches (a mode, down, out) go at once.
	if st != state:
		var quick := state == "" or st in ["noe", "haf", "down", "foot", "inverted"] or state in ["noe", "haf", "down", "foot", "inverted"]
		if st != _want:
			_want = st
			_want_t = 0.0
		_want_t += dt
		if quick or _want_t >= 0.1:
			var was := state
			state = st
			caption = String(CAPTION[st])
			_since = 0.0 if was != "" else 9.0
			if _test:
				LogBatch.out("MODEFIG %.1f %s -> %s (%s)  %d km/h agl %.1f" % [Time.get_ticks_msec() / 1000.0, was if was != "" else "-", st, caption, roundi(p.speed_kmh()), p.agl])
	else:
		_want = st
	_set_goal(state, p)
	# Blend: ~0.25 s into a new state (it catches the eye), then it follows closely.
	var tau := 0.075 if _since < 0.4 else 0.02
	var a := 1.0 - exp(-dt / tau)
	for i in N:
		_pose[i] = lerpf(_pose[i], _goal[i], a)
	if _test and _since >= 0.4 and _since - dt < 0.4:
		_seen[state] = true
		_build()
		var bb := Rect2(_fp[0], Vector2.ZERO)
		for i in _nq * 4:
			bb = bb.expand(_fp[i])
		LogBatch.out("MODEFIG pose %s: lean %.0f roll %.0f thigh %.0f/%.0f knee %.0f/%.0f units %.0f flame %.2f ground %.1f  %s; drawn %s in the %s square%s" % [state, _pose[LEAN], _pose[ROLL], _pose[THL], _pose[THR], _pose[KNL], _pose[KNR], _pose[UNIT], _pose[FLAME], _pose[GROUND], "boost" if p.boosting else "",
			bb, size, "" if Rect2(Vector2.ZERO, size).encloses(bb) else " - SPILLS OVER THE FRAME"])


## The standing machine, rifle up in the right hand (the pose every state starts from).
const BASE_POSE := [0.0, 9.8, 0.0, 0.0, 0.0, 6.0, 6.0, 0.0, 0.0, 0.0, 34.0, 18.0, 56.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0]


## The pose this state wants now (the gait cycles are in here).
func _set_goal(st: String, p: PilotMech) -> void:
	var g := _goal
	var hv := 0.0
	var vy := 0.0
	var boost := false
	if p != null:
		hv = Vector2(p.vel.x, p.vel.z).length()
		vy = p.vel.y
		boost = p.boosting
	# The standing machine, rifle up in the right hand.
	for i in N:
		g[i] = BASE_POSE[i]
	_human = st == "foot"
	_col = CYAN
	_flame_col = AMBER if boost else CYAN
	var scroll_rate := 0.0
	match st:
		"stand":
			g[PY] += 0.08 * sin(TAU * 0.4 * _t)
			g[SHL] = 3.0 * sin(TAU * 0.4 * _t)
		"walk", "run", "foot":
			var run := hv > (5.0 if st == "foot" else 20.0)
			if st == "foot":
				_col = AMBER
				g[SHR] = 0.0
				g[ELR] = 15.0
				if hv < 0.8:
					g[PY] += 0.06 * sin(TAU * 0.4 * _t)
					run = false
					hv = 0.0
			if hv > 0.0 or st != "foot":
				var rate := (2.3 if run else 1.3) * (1.0 if st != "foot" else 1.2)
				_phase = fmod(_phase + TAU * rate * _dt, TAU)
				var amp := 38.0 if run else 24.0
				var kn := 82.0 if run else 40.0
				var sl := sin(_phase)
				var cl := cos(_phase)
				g[THL] = amp * sl
				g[THR] = -amp * sl
				g[KNL] = 8.0 + kn * maxf(0.0, cl)
				g[KNR] = 8.0 + kn * maxf(0.0, -cl)
				g[FTL] = -(g[THL] - g[KNL]) * 0.6
				g[FTR] = -(g[THR] - g[KNR]) * 0.6
				g[LEAN] = 14.0 if run else 5.0
				g[PY] = (9.3 if run else 9.6) + (0.55 if run else 0.25) * absf(sl)
				g[SHL] = -(36.0 if run else 20.0) * sl
				g[ELL] = 35.0 if run else 20.0
				if st == "foot":
					g[SHR] = (36.0 if run else 20.0) * sl
					g[ELR] = g[ELL]
			scroll_rate = hv * 0.32
		"skim":
			g[LEAN] = 22.0
			g[PY] = 8.5 + 0.08 * sin(TAU * 7.0 * _t)
			g[THL] = 30.0
			g[THR] = -20.0
			g[KNL] = 44.0
			g[KNR] = 30.0
			g[FTL] = 10.0
			g[FTR] = 20.0
			g[SHL] = -32.0
			g[ELL] = 20.0
			g[UNIT] = 58.0
			g[FLAME] = 0.85
			scroll_rate = hv * 0.3
		"leap":
			g[LEAN] = 8.0
			g[PY] = 10.6
			g[GROUND] = -1.6
			g[THL] = 52.0
			g[THR] = 22.0
			g[KNL] = 92.0
			g[KNR] = 64.0
			g[FTL] = 20.0
			g[SHL] = -48.0
			g[ELL] = 30.0
			scroll_rate = hv * 0.3
		"hover", "jump":
			var f := clampf(hv / 60.0, 0.0, 1.0)
			var climb := clampf(vy / 15.0, -1.0, 1.0)
			g[LEAN] = 3.0 + 20.0 * f
			g[PY] = 10.2 + 0.35 * sin(TAU * 0.9 * _t)
			g[GROUND] = -3.6
			g[THL] = 14.0 - 8.0 * f
			g[THR] = -4.0 - 10.0 * f
			g[KNL] = 30.0 + 26.0 * maxf(climb, 0.0)
			g[KNR] = 18.0 + 22.0 * maxf(climb, 0.0)
			g[FTL] = 18.0
			g[FTR] = 14.0
			g[SHL] = -10.0 - 14.0 * f
			g[ELL] = 24.0
			g[UNIT] = 8.0 + 30.0 * f
			g[FLAME] = clampf(0.62 + 0.3 * maxf(climb, 0.0) + 0.12 * f - 0.25 * maxf(-climb, 0.0), 0.3, 1.0)
			scroll_rate = hv * 0.3
		"noe", "inverted":
			# A downhill racer (the Developer: "a skiing type pose"): torso pitched forward over bent
			# knees, legs together and parallel, the feet (skis) level just off the deck, arms tucked
			# forward with the rifle out ahead, the jump units swung back and the plume streaming.
			g[LEAN] = 32.0
			g[PX] = -1.0
			g[TORSO] = -6.0  # (the torso 38 degrees forward of upright)
			g[PY] = 6.55 + 0.12 * sin(TAU * 0.6 * _t)
			g[GROUND] = -1.6
			g[THL] = 87.0  # thighs 55 degrees forward of straight down
			g[THR] = 85.0
			g[KNL] = 80.0  # shins leaning into the boots, 25 degrees
			g[KNR] = 78.0
			g[FTL] = 25.0  # feet level (skis flat)
			g[FTR] = 25.0
			g[SKI] = 1.0
			g[SHL] = 68.0  # arms forward and down, forearms near level: the tuck
			g[ELL] = 60.0
			g[SHR] = 78.0
			g[ELR] = 50.0  # (the rifle out ahead along the forearm)
			g[HEAD] = 25.0  # eyes down the slope
			g[UNIT] = 68.0
			g[FLAME] = 1.0 if boost else 0.8
			scroll_rate = clampf(hv * 0.22, 6.0, 48.0)
			if st == "inverted":
				g[ROLL] = 180.0
				_col = AMBER
		"haf":
			# Dead level (the Developer: "HAF is horizontal"): prone along the line of flight like a
			# plane, legs straight back with the toes pointed, arms (and rifle) straight out ahead, the
			# units on the back blowing straight aft; the view rolled so all of it draws level.
			g[LEAN] = 90.0
			g[PX] = -1.6  # (feet to rifle muzzle ~24 units: centred, and zoomed out to fit)
			g[ZOOM] = 0.8
			g[PY] = 6.4 + 0.1 * sin(TAU * 0.35 * _t)
			g[GROUND] = -4.8
			g[VROLL] = _level_roll
			g[THL] = 0.0
			g[THR] = 0.0
			g[KNL] = 0.0
			g[KNR] = 0.0
			g[FTL] = -80.0
			g[FTR] = -80.0
			g[SHL] = 178.0
			g[ELL] = 0.0
			g[SHR] = 172.0
			g[ELR] = 8.0
			g[HEAD] = 35.0
			g[UNIT] = 0.0
			g[FLAME] = 1.0
			scroll_rate = 7.0
		"down":
			g[LEAN] = -86.0
			g[PY] = 1.9
			g[THL] = 74.0
			g[THR] = 40.0
			g[KNL] = 56.0
			g[KNR] = 12.0
			g[SHL] = 70.0
			g[ELL] = 30.0
			g[SHR] = 104.0
			g[ELR] = 20.0
			g[HEAD] = -10.0
			_col = RED if fmod(_t, 0.8) < 0.5 else Color(RED, 0.55)
	_scroll += scroll_rate * _dt


# --- building the picture ---

func _build() -> void:
	_nq = 0
	_keys.clear()
	_edge = Color(_col, 0.95)
	_lines.clear()
	_line_cols.clear()
	_dust.clear()
	var s := size.x
	var P := _pose
	_scale = s / 23.0 * P[ZOOM]
	_centre = Vector2(s * 0.5, s * 0.47)
	var d2r := PI / 180.0
	_view = _view0 if absf(P[VROLL]) < 0.01 else Basis(Vector3.BACK, P[VROLL] * d2r) * _view0
	_backdrop(P)
	# The skeleton (figure frame: +x forward, +y up, +z toward the viewer's side).
	var root := Transform3D(Basis(Vector3.RIGHT, P[ROLL] * d2r) * Basis(Vector3.BACK, -P[LEAN] * d2r), Vector3(P[PX], P[PY] - 6.0, 0))
	var hum := _human
	var w := 0.62 if hum else 1.0  # (the pilot: slimmer limbs)
	_box(root, Vector3.ZERO, Vector3(1.6, 1.3, 2.6) * Vector3(1, 1, w))  # pelvis
	var torso := root * Transform3D(Basis(Vector3.BACK, P[TORSO] * d2r), Vector3(0, 0.6, 0))
	_box(torso, Vector3(0.1, 2.2, 0), Vector3(2.4, 3.6, 3.2) * Vector3(w, 1, w))
	var head := torso * Transform3D(Basis(Vector3.BACK, P[HEAD] * d2r), Vector3(0.2, 4.1, 0))
	_box(head, Vector3(0.15, 0.7, 0), Vector3(1.3, 1.4, 1.1) if hum else Vector3(1.3, 1.1, 1.0))
	for side in [-1.0, 1.0]:
		var left: bool = side < 0.0
		var z: float = side * (1.0 if hum else 1.15)
		# Leg: hip, knee, ankle.
		var thigh := root * Transform3D(Basis(Vector3.BACK, P[THL if left else THR] * d2r), Vector3(0, -0.2, z))
		_box(thigh, Vector3(0, -2.2, 0), Vector3(1.4, 4.4, 1.4) * w)
		var shin := thigh * Transform3D(Basis(Vector3.BACK, -P[KNL if left else KNR] * d2r), Vector3(0, -4.4, 0))
		_box(shin, Vector3(0.1, -2.3, 0), Vector3(1.4, 4.6, 1.3) * w)
		var foot := shin * Transform3D(Basis(Vector3.BACK, P[FTL if left else FTR] * d2r), Vector3(0, -4.6, 0))
		var ski := P[SKI]  # (NOE: the foot a long, thin ski)
		_box(foot, Vector3(0.55 + 0.6 * ski, -0.4 - 0.15 * ski, 0), Vector3(2.6 + 3.4 * ski, 0.8 - 0.3 * ski, 1.3 - 0.2 * ski) * Vector3(1, 1, w))
		# Arm: shoulder (armour block), elbow; the rifle in the right hand.
		var sz: float = side * (1.6 if hum else 2.3)
		var arm := torso * Transform3D(Basis(Vector3.BACK, P[SHL if left else SHR] * d2r), Vector3(0.1, 3.6, sz))
		if not hum:
			_box(arm, Vector3(0, 0.25, side * 0.35), Vector3(2.0, 1.6, 1.3))
		_box(arm, Vector3(0, -1.6, 0), Vector3(1.0, 3.2, 1.0) * w)
		var fore := arm * Transform3D(Basis(Vector3.BACK, P[ELL if left else ELR] * d2r), Vector3(0, -3.2, 0))
		_box(fore, Vector3(0, -1.6, 0), Vector3(1.2, 3.2, 1.2) * w)
		if not hum and not left:
			_box(fore, Vector3(0, -3.6, side * 0.7), Vector3(0.6, 5.2, 0.5))
		# Jump unit on the hip, behind; its plume out of the nozzle.
		if not hum:
			var unit := root * Transform3D(Basis(Vector3.BACK, -P[UNIT] * d2r), Vector3(-1.1, 0.3, side * 1.9))
			_box(unit, Vector3(0, -1.3, 0), Vector3(1.4, 3.4, 1.1))
			if P[FLAME] > 0.04:
				_flame(unit, P[FLAME], side)
	_pack()


func _proj(v: Vector3) -> Vector3:
	var q := _view * v
	return Vector3(_centre.x + q.x * _scale, _centre.y - q.y * _scale, q.z)


## A box (centre c, size s in the frame xf): the three faces toward the viewer, shaded.
func _box(xf: Transform3D, c: Vector3, s: Vector3) -> void:
	var m := _view * xf.basis
	var o := _view * (xf * c)
	var hx := m.x * (s.x * 0.5)
	var hy := m.y * (s.y * 0.5)
	var hz := m.z * (s.z * 0.5)
	_face(o, hx, hy, hz)
	_face(o, hy, hz, hx)
	_face(o, hz, hx, hy)


const LIGHT := Vector3(-0.35, 0.75, 0.56)  # (view space: from above, left, toward the viewer)


func _face(o: Vector3, n: Vector3, u: Vector3, v: Vector3) -> void:
	if n.z < 0.0:
		n = -n
	var fc := o + n
	var a := fc - u - v
	var b := fc + u - v
	var c := fc + u + v
	var d := fc - u + v
	var cx := _centre.x
	var cy := _centre.y
	var k := _scale
	var lam := clampf(n.normalized().dot(LIGHT), 0.0, 1.0)
	var fill := FILL_DARK.lerp(_col, 0.12 + 0.36 * lam)
	fill.a = 0.92
	_quad(fc.z, Vector2(cx + a.x * k, cy - a.y * k), Vector2(cx + b.x * k, cy - b.y * k), Vector2(cx + c.x * k, cy - c.y * k), Vector2(cx + d.x * k, cy - d.y * k), fill, _edge)


## One quad to draw at view depth z (bigger: nearer); edge (alpha 0: none) a 1 px rim round it.
func _quad(z: float, a: Vector2, b: Vector2, c: Vector2, d: Vector2, fill: Color, edge: Color) -> void:
	var i := _nq
	_nq += 1
	if _fp.size() < _nq * 4:
		_fp.resize(_nq * 8)
		_fcol.resize(_nq * 2)
		_ecol.resize(_nq * 2)
	_fp[i * 4] = a
	_fp[i * 4 + 1] = b
	_fp[i * 4 + 2] = c
	_fp[i * 4 + 3] = d
	_fcol[i] = fill
	_ecol[i] = edge
	_keys.append(floorf(z * 1000.0) * 256.0 + i)


## The sorted quads into one triangle list: per quad its rim (the quad grown 1 px, edge colour)
## then its fill over it, back to front: hidden lines stay hidden, one draw call for the lot.
func _pack() -> void:
	_keys.sort()
	var n := _keys.size()
	_tri_pts.resize(n * 8)
	_tri_cols.resize(n * 8)
	var g := maxf(1.0, _k)
	var o := 0
	for j in n:
		var i := posmod(int(_keys[j]), 256) * 4
		var a := _fp[i]
		var b := _fp[i + 1]
		var c := _fp[i + 2]
		var d := _fp[i + 3]
		var e: Color = _ecol[i / 4]
		var f: Color = _fcol[i / 4]
		if e.a > 0.0:
			var m := (a + b + c + d) * 0.25
			_tri_pts[o] = a + (a - m).normalized() * g
			_tri_pts[o + 1] = b + (b - m).normalized() * g
			_tri_pts[o + 2] = c + (c - m).normalized() * g
			_tri_pts[o + 3] = d + (d - m).normalized() * g
		else:
			_tri_pts[o] = a
			_tri_pts[o + 1] = a
			_tri_pts[o + 2] = a
			_tri_pts[o + 3] = a
		_tri_pts[o + 4] = a
		_tri_pts[o + 5] = b
		_tri_pts[o + 6] = c
		_tri_pts[o + 7] = d
		for q in 4:
			_tri_cols[o + q] = e
			_tri_cols[o + 4 + q] = f
		o += 8
	if not _idx.has(n):
		var ix := PackedInt32Array()
		ix.resize(n * 12)
		for q in n * 2:
			var bq := q * 4
			ix[q * 6] = bq
			ix[q * 6 + 1] = bq + 1
			ix[q * 6 + 2] = bq + 2
			ix[q * 6 + 3] = bq
			ix[q * 6 + 4] = bq + 2
			ix[q * 6 + 5] = bq + 3
		_idx[n] = ix


## A jump unit's plume: an outer cone and a hot core, along the nozzle's axis.
func _flame(unit: Transform3D, k: float, side: float) -> void:
	var noz := _proj(unit * Vector3(0, -3.0, 0))
	var axis := unit.basis * Vector3(0, -1, 0)
	var flick := 0.86 + 0.14 * sin(_t * 41.0 + side * 1.7) * sin(_t * 23.0)
	var tip := _proj(unit * Vector3(0, -3.0, 0) + axis * (6.5 * k * flick))
	var core := _proj(unit * Vector3(0, -3.0, 0) + axis * (3.4 * k * flick))
	var a := Vector2(noz.x, noz.y)
	var b := Vector2(tip.x, tip.y)
	var dir := (b - a)
	if dir.length() < 0.5:
		dir = Vector2(0, 1)
	var perp := dir.normalized().orthogonal() * _scale * 0.7
	# (over the body, whatever's in front: a glow, and the thing that says "on the units" at a glance)
	_quad(50.0 + noz.z, a - perp, a + perp, b, b, Color(_flame_col, 0.6), Color(0, 0, 0, 0))
	var cc := Vector2(core.x, core.y)
	_quad(51.0 + noz.z, a - perp * 0.5, a + perp * 0.5, cc, cc, Color(FLAME_CORE, 0.9), Color(0, 0, 0, 0))
	# Hovering: the plume on the ground kicks up dust rings.
	if _pose[GROUND] < -2.0 and _pose[LEAN] < 40.0 and absf(axis.y) > 0.6:
		var gy := _pose[GROUND] - 6.0
		var hit := unit * Vector3(0, -3.0, 0)
		for i in 2:
			var ph := fmod(_t * 1.6 + i * 0.5 + (0.25 if side > 0.0 else 0.0), 1.0)
			var g := _proj(Vector3(hit.x - 0.6 * ph * 3.0, gy, hit.z))
			_dust.append([Vector2(g.x, g.y), (0.6 + 2.6 * ph) * _scale, (1.0 - ph) * 0.5 * k])


## The ground (a runway of rails and cross ticks running past at the speed) and, flying, the
## speed streaks; HAF: the ground far below and cloud wisps.
func _backdrop(P: PackedFloat32Array) -> void:
	var dim := Color(_col, 0.42)
	var gy := P[GROUND] - 6.0
	var haf := state == "haf"
	var down := state == "down"
	var gx := 11.5 / P[ZOOM]
	if haf:
		gy = -10.8
	for z in [-3.2, 3.2]:
		_seg(Vector3(-gx, gy, z), Vector3(gx, gy, z), Color(dim, 0.32 if haf else 0.5))
	var spacing := 4.0
	var off := fmod(_scroll * (0.25 if haf else 1.0), spacing)
	var x := -gx + spacing - off
	while x < gx:
		var edge := 1.0 - absf(x) / gx
		_seg(Vector3(x, gy, -3.2), Vector3(x, gy, 3.2), Color(dim, (0.3 if haf else 0.6) * clampf(edge * 2.5, 0.0, 1.0)))
		x += spacing
	if down:
		return
	var streaks := 0
	if state in ["noe", "inverted", "haf"]:
		streaks = 6
	elif state in ["skim", "jump"]:
		streaks = 3
	var ys := [0.5, 3.8, -1.2, 6.2, 2.2, 8.4]
	for i in streaks:
		var sl := 3.5 if haf else 2.6
		var sx := 12.0 - fmod(_scroll * 1.7 + i * 7.3, 24.0)
		_seg(Vector3(sx, ys[i] - 1.0, -1.5 + i * 0.6), Vector3(sx + sl, ys[i] - 1.0, -1.5 + i * 0.6), Color(_col, 0.38))
	if haf:
		for i in 3:
			var cx := 12.0 - fmod(_scroll * 0.9 + i * 8.0, 24.0)
			var cy := -6.2 - i * 1.1
			_seg(Vector3(cx, cy, 0), Vector3(cx + 4.5, cy, 0), Color(_col, 0.3))
			_seg(Vector3(cx + 1.0, cy + 0.5, 0), Vector3(cx + 3.2, cy + 0.5, 0), Color(_col, 0.22))


func _seg(a: Vector3, b: Vector3, c: Color) -> void:
	var pa := _proj(a)
	var pb := _proj(b)
	_lines.append(Vector2(pa.x, pa.y))
	_lines.append(Vector2(pb.x, pb.y))
	_line_cols.append(c)


func _draw() -> void:
	if state == "":
		return
	var t0 := Time.get_ticks_usec()
	_draw_fig()
	if _test:
		_draw_us += Time.get_ticks_usec() - t0
		_draws += 1


func _draw_fig() -> void:
	var s := size.x
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, PANEL)
	# The frame: thin, bright for a moment on a change.
	var fl := clampf(1.0 - _since / 0.45, 0.0, 1.0)
	var fc := Color(_col, 0.45).lerp(Color(1, 1, 1, 0.95), fl)
	draw_rect(r, fc, false, 1.0 + fl * 1.5)
	var cl := 9.0 * _k
	for c in [Vector2.ZERO, Vector2(s, 0), Vector2(0, s), Vector2(s, s)]:
		var dx := cl if c.x == 0.0 else -cl
		var dy := cl if c.y == 0.0 else -cl
		draw_line(c, c + Vector2(dx, 0), _col, 2.0)
		draw_line(c, c + Vector2(0, dy), _col, 2.0)
	if not _lines.is_empty():
		draw_multiline_colors(_lines, _line_cols, 1.0)
	for d in _dust:
		draw_arc(d[0], d[1], 0.0, TAU, 10, Color(_flame_col, d[2]), 1.0)
	if _keys.size() > 0:
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _idx[_keys.size()], _tri_pts, _tri_cols)
	var f: Font = _font
	var fs := int(round(11.0 * _k))
	draw_string(f, Vector2(0, s - 5.0 * _k), Lang.t(caption), HORIZONTAL_ALIGNMENT_CENTER, s, fs, Color(1, 1, 1, 0.95) if fl > 0.0 else _col)


# --- tests ---

## --modefig-bench: each state's rebuild (pose step + build) and draw-list cost, 600 times over,
## away from the frame's other work (the per-frame log has the OS's interruptions in it).
func _bench() -> void:
	var p := PilotMech.new()
	size = Vector2(BASE, BASE)
	_k = 1.0
	var out := []
	var sum := 0.0
	var speeds := {"walk": 13.0, "run": 33.0, "skim": 70.0, "jump": 60.0, "noe": 150.0, "inverted": 150.0, "haf": 300.0, "foot": 5.0}
	var states := ["stand", "walk", "run", "skim", "leap", "hover", "jump", "noe", "inverted", "haf", "down", "foot"]
	for st in states:
		p.vel = Vector3(0, 0, -float(speeds.get(st, 0.0)))
		state = st
		caption = String(CAPTION[st])
		var t0 := Time.get_ticks_usec()
		for i in 600:
			_step(p, st, 1.0 / HZ)
			_build()
		var us := float(Time.get_ticks_usec() - t0) / 600.0
		sum += us
		out.append("%s %.0f us (%d quads)" % [st, us, _keys.size()])
	LogBatch.out("MODEFIG bench (rebuild, mean of 600): " + ", ".join(out))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--modefig-dump="):
			_dump(p, states, speeds, arg.substr(15))
	p.free()
	LogBatch.out("MODEFIG bench: mean %.0f us a rebuild; at %d Hz %.2f ms of CPU a second (%.3f ms a frame at 60 fps)" % [sum / states.size(), int(HZ), sum / states.size() * HZ / 1000.0, sum / states.size() * HZ / 1000.0 / 60.0])

## --modefig-dump=<file.json> (with --modefig-bench): every state's settled picture at the 1080p
## size, as the draw data _draw hands over (triangle list, backdrop lines, dust), for an offline
## strip of the poses (tools/mode_strip.py) without a window.
func _dump(p: PilotMech, states: Array, speeds: Dictionary, path: String) -> void:
	size = Vector2(156, 156)
	_k = 1.5
	var out := []
	for st in states:
		p.vel = Vector3(0, 0, -float(speeds.get(st, 0.0)))
		p.boosting = st == "skim"
		state = st
		caption = String(CAPTION[st])
		_since = 9.0
		for i in 48:
			_step(p, st, 1.0 / HZ)
		_build()
		var tris := []
		var ix: PackedInt32Array = _idx[_keys.size()]
		for q in range(0, ix.size(), 3):
			var tri := []
			for j in 3:
				var v := _tri_pts[ix[q + j]]
				tri.append([v.x, v.y])
			var c := _tri_cols[ix[q]]
			tris.append([tri, [c.r, c.g, c.b, c.a]])
		var lines := []
		for i in _line_cols.size():
			var c := _line_cols[i]
			lines.append([[_lines[i * 2].x, _lines[i * 2].y], [_lines[i * 2 + 1].x, _lines[i * 2 + 1].y], [c.r, c.g, c.b, c.a]])
		var dust := []
		for d in _dust:
			var dc := Color(_flame_col, d[2])
			dust.append([[d[0].x, d[0].y], d[1], [dc.r, dc.g, dc.b, dc.a]])
		out.append({"state": st, "caption": caption, "col": [_col.r, _col.g, _col.b], "size": size.x, "tris": tris, "lines": lines, "dust": dust})
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(out))
	f.close()
	LogBatch.out("MODEFIG dump: %d states -> %s" % [out.size(), path])


## --auto=modes (main.gd): every state in turn from a standstill on the legs, ~50 s (a test tour:
## it lifts the machine to HAF height and back down rather than spend half a minute climbing).
static func autopilot(m) -> Dictionary:
	var p: PilotMech = m.player
	var t: float = m.mission_t
	var k: Dictionary = m._auto_keys
	var a := {"noe": false}
	if t < 1.5:
		return a  # STAND
	if t < 4.5:  # WALK (the slow walk toggle)
		p.walk_slow = true
		a["w"] = 1.0
		return a
	if t < 7.5:  # RUN
		p.walk_slow = false
		a["w"] = 1.0
		return a
	if t < 10.0:  # SKIM
		a["w"] = 1.0
		a["boost"] = true
		return a
	if t < 11.6:  # stop, then a jump on the legs: LEAP
		a["jump"] = t > 10.8 and t < 11.0
		return a
	if t < 17.0:  # JUMP MODE: hover, then move (JUMP), then hold
		if not p.hover and t > 12.6:
			p.set_hover(true)
		a["w"] = 1.0 if t > 14.0 and t < 16.0 else 0.0
		a["boost"] = t > 15.0 and t < 16.0
		return a
	a["noe"] = true
	if t < 24.0:  # NOE, boost in the second half
		a["w"] = 1.0
		a["boost"] = t > 20.5
		return a
	if t < 27.5:  # a half roll: INVERTED, and back
		a["w"] = 1.0
		a["roll"] = 1.0 if (t > 24.2 and t < 25.3) or (t > 26.2 and t < 27.3) else 0.0
		return a
	if not k.has("mf_haf"):  # HAF: authorised, lifted to it, engaged
		if not p.haf_allowed:
			Haf.authorise(m, true)
		a["w"] = 1.0
		if p.agl < 330.0:
			p.pos.y = p.ground_h + 345.0
			p.prev_pos = p.pos
		else:
			k["mf_haf"] = t
			a["haf_press"] = true
		return a
	var since: float = t - float(k["mf_haf"])
	if since < 3.5:
		a["w"] = 1.0
		return a
	if not k.has("mf_low"):  # out of HAF, back on the deck, then down onto the legs
		k["mf_low"] = t
		if p.haf:
			a["haf_press"] = true
		return a
	var sl: float = t - float(k["mf_low"])
	if sl < 0.2:
		return a
	if p.agl > 10.0 and sl < 3.0:
		p.pos.y = p.ground_h + 8.0
		p.prev_pos = p.pos
		p.vel.y = minf(p.vel.y, 0.0)
	if sl < 3.0:
		a["w"] = 1.0
		return a
	a["noe"] = false
	if not k.has("mf_out"):  # stopped on the legs: out of the machine (ON FOOT)
		if p.hover:
			p.set_hover(false)
		if fmod(t, 1.0) < 1.0 / 60.0:
			LogBatch.out("MODES %.1f waiting to disembark: agl %.1f grounded %s %d km/h" % [t, p.agl, p.grounded, roundi(p.speed_kmh())])
		if p.grounded and Vector2(p.vel.x, p.vel.z).length() < 1.0 and not m.embark.busy():
			LogBatch.out("MODES %.1f disembark" % t)
			k["mf_out"] = t
			m.embark.start_disembark()
		return a
	if p.phase == "foot" and not k.has("mf_back"):
		if not k.has("mf_foot"):
			k["mf_foot"] = t
		var sf: float = t - float(k["mf_foot"])
		a["w"] = 1.0 if sf > 0.6 and sf < 2.4 else 0.0
		if sf > 3.2 and not m.embark.busy():
			k["mf_back"] = true
			m.embark.start_embark(true)
		return a
	if k.has("mf_back") and p.phase == "mech" and not m.embark.busy() and not k.has("mf_knock"):  # DOWN
		k["mf_knock"] = t
		var was: bool = p.invuln
		p.invuln = false
		p.knock_down("test")
		p.invuln = was
	return a
