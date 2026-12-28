class_name BoardingB
## BOARDING B, the belly shaft hoist (the Developer 2026-10-23: docs/cockpit_access_eject_rescue.md 2h and "the Developer
## picked boarding B"). The timelines as pure functions of (mode, t): Embark plays them for you, RemotePilot plays them
## for another player from the code in their network state (PilotMech.board_code), the capture tool for pictures.
##
##   embark      (from a mission start on the pad, the machine parked kneeling; or G on foot by your knelt TSF)
##               the kneel (only if it's standing), the block backs 0.55 m on its eject rails, the hatch cracks, the
##               belly doors swing out, the winch pays the cable down between the knees; you clip into the stirrup
##               and ride ~7 m up inside the silhouette, climb over the sill into the seat; a beat looking down the
##               lit shaft from the seat; the doors shut, the block runs home, the hatch seals; the boot; the machine
##               stands up by itself (E_STAND) before the feed and control.
##   disembark   (G aboard, stopped, out of combat) the kneel, the dark screens, out: the block backs, the doors, you
##               climb onto the stirrup and ride down, step off and walk clear (on foot at D_DONE).
##   stow        (after the disembark, you on foot) the cable reels in, the doors shut, the block home, the hatch. The
##               machine stays down on its knee, waiting ("parked").
##   parked      knelt, shut, nobody aboard (t ignored).
##
## state() -> {kneel, doors, hatch, block, cable, ride}: each 0..1 (MechModel.set_kneel / set_board_b / set_hoist);
## apply() draws it; rider() says where the pilot is in it (or null: not out there): its "k" on the climb is how far up
## it (0 the stirrup, 1 the seat: Set4Figure.phase).

# --- the embark (s) ---
const E_KNEEL := Vector2(0.0, 2.5)  # (only from standing: a parked machine is down already)
const E_WALK := Vector2(0.4, 3.5)  # (a mission start: from 11 m out in front)
const E_HATCH := Vector2(0.9, 1.5)  # (each opening from a parked machine; from standing, after the kneel: _open_at)
const E_BLOCK := Vector2(0.9, 1.8)
const E_DOORS := Vector2(1.3, 2.3)
const E_CABLE := Vector2(2.2, 3.4)
const E_CLIP := Vector2(3.5, 4.1)
const E_RIDE := Vector2(4.1, 6.3)
const E_CLIMB := Vector2(6.3, 7.1)
const E_FP := Vector2(7.1, 8.0)  # first person: from the seat down the lit shaft, the doors closing at its foot
const E_CUT := 8.0  # into the cockpit: dark screens
const E_CLOSE := Vector2(7.3, 8.4)  # the cable home, the doors shut
const E_HOME := Vector2(8.2, 8.9)  # the block home, the hatch shut
const E_SEAL := 8.9
const E_BOOT := 9.3
const E_STAND := Vector2(9.2, 11.7)  # the machine stands up by itself
const E_FEED := 12.0
const E_DONE := 12.3
const KNEEL_LONG := 2.5  # (the extra time an embark from standing takes: the kneel first)
# --- the disembark (s) ---
const D_KNEEL := Vector2(0.0, 2.5)
const D_DARK := 2.5
const D_CUT := 2.9
const D_HATCH := Vector2(2.9, 3.4)
const D_BLOCK := Vector2(2.9, 3.7)
const D_DOORS := Vector2(3.1, 3.9)
const D_CLIMB := Vector2(3.9, 4.6)  # out of the seat onto the stirrup at the sill
const D_RIDE := Vector2(4.6, 6.8)  # down
const D_OFF := Vector2(6.8, 7.3)  # off the tread
const D_WALK := Vector2(7.3, 8.4)  # clear of the machine
const D_DONE := 8.4
# --- the stow (s from the disembark's end) ---
const S_CABLE := Vector2(0.4, 1.6)
const S_DOORS := Vector2(1.4, 2.2)
const S_HOME := Vector2(2.0, 2.7)
const S_DONE := 2.8
# The network code (PilotMech.board_code: encode): each timeline's number (0: standing, no boarding).
const MODE_CODE := {"embark": 1, "disembark": 2, "stow": 3, "parked": 4, "embark_up": 5, "open": 6}
const FIG_FWD := 0.25  # m the pilot stands out in front of the stirrup's tread (facing the machine)
const LINE_Z := -0.05  # the hoist's line, knelt: this far ahead of the machine's origin (its feet's spot), between the knees


## 0..1 across [a, b] of t (linear: the parts ease themselves).
static func ramp(t: float, ab: Vector2) -> float:
	return clampf((t - ab.x) / maxf(ab.y - ab.x, 0.001), 0.0, 1.0)


## The embark's timeline is the parked one; from standing (mode "embark_up") the kneel comes first and the rest
## plays KNEEL_LONG later.
static func state(mode: String, t: float, _kneel0 := 1.0) -> Dictionary:
	var st := {"kneel": 0.0, "doors": 0.0, "hatch": 0.0, "block": 0.0, "cable": 0.0, "ride": 0.0}
	match mode:
		"embark_up":
			if t < KNEEL_LONG:
				st["kneel"] = smoothstep(0.0, 1.0, ramp(t, E_KNEEL))
				return st
			return state("embark", t - KNEEL_LONG)
		"embark":
			var shut := ramp(t, E_CLOSE)
			var home := ramp(t, E_HOME)
			st["kneel"] = 1.0 - smoothstep(0.0, 1.0, ramp(t, E_STAND))
			st["hatch"] = ramp(t, E_HATCH) * (1.0 - home)
			st["block"] = ramp(t, E_BLOCK) * (1.0 - home)
			st["doors"] = ramp(t, E_DOORS) * (1.0 - shut)
			if t < E_RIDE.x:
				st["cable"] = MechModel.servo_ease(ramp(t, E_CABLE))
			elif t < E_CLOSE.x:
				st["cable"] = 1.0
				st["ride"] = MechModel.servo_ease(ramp(t, E_RIDE))
			else:
				st["cable"] = 1.0 - shut  # (reeled in from the sill: a short run)
				st["ride"] = 1.0 if shut < 1.0 else 0.0
		"disembark":
			st["kneel"] = smoothstep(0.0, 1.0, ramp(t, D_KNEEL))
			st["hatch"] = ramp(t, D_HATCH)
			st["block"] = ramp(t, D_BLOCK)
			st["doors"] = ramp(t, D_DOORS)
			if t >= D_DOORS.x:
				st["cable"] = 1.0
				st["ride"] = 1.0 - MechModel.servo_ease(ramp(t, D_RIDE))
		"stow":
			st["kneel"] = 1.0
			var dn := ramp(t, S_DOORS)
			var hm := ramp(t, S_HOME)
			st["doors"] = 1.0 - dn
			st["block"] = 1.0 - hm
			st["hatch"] = 1.0 - hm
			st["cable"] = 1.0 - MechModel.servo_ease(ramp(t, S_CABLE))
		"parked":
			st["kneel"] = 1.0
		"open":  # (a debug scene's "on foot by your TSF": knelt, open, the cable down, waiting)
			st = {"kneel": 1.0, "doors": 1.0, "hatch": 1.0, "block": 1.0, "cable": 1.0, "ride": 0.0}
	return st


## How long a mode's timeline runs (s).
static func length(mode: String) -> float:
	match mode:
		"embark":
			return E_DONE
		"embark_up":
			return E_DONE + KNEEL_LONG
		"disembark":
			return D_DONE
		"stow":
			return S_DONE
	return 0.0


static func apply(m: MechModel, st: Dictionary) -> void:
	if m == null or st.is_empty():
		return
	m.set_kneel(float(st["kneel"]))
	if m.has_belly():
		m.set_board_b(float(st["doors"]), float(st["hatch"]), float(st["block"]))
		m.set_hoist(float(st["cable"]), float(st["ride"]))


## The network's numbers for it (PilotMech.board_code: (the timeline's MODE_CODE, its time); the state's half floats
## keep a small integer and seconds to ~0.01) and back.
static func encode(mode: String, t: float) -> Vector2:
	if not MODE_CODE.has(mode):
		return Vector2.ZERO
	return Vector2(float(MODE_CODE[mode]), clampf(t, 0.0, 60.0))


static func decode(code: Vector2) -> Array:
	var mc := roundi(code.x)
	if mc <= 0:
		return ["", 0.0]
	for k: String in MODE_CODE:
		if int(MODE_CODE[k]) == mc:
			return [k, code.y]
	return ["", 0.0]


## Where the pilot is (render space) at t of `mode`, as {pos, face (the way they look), anim}, or null (not out
## there: aboard, or not yet in the picture). from: where the walk in starts (render space); to: where the walk off ends.
static func rider(m: MechModel, _st: Dictionary, mode: String, t: float, from: Vector3, to: Vector3) -> Variant:
	if m == null or not m.has_belly():
		return null
	var pb := m.plumb_basis()
	var fwd := pb * Vector3(0, 0, -1)
	var at_tread := m.tread_point() + fwd * (FIG_FWD - MechModel.STIRRUP_STAND)
	var foot := m.hoist_foot() + fwd * FIG_FWD
	if mode == "embark_up":
		if t < KNEEL_LONG:
			return {"pos": from, "face": foot - from, "anim": "idle"}
		return rider(m, _st, "embark", t - KNEEL_LONG, from, to)
	if mode == "embark":
		if t < E_CLIP.x:
			var k := ramp(t, E_WALK)
			var p := from.lerp(foot, k)
			p.y = lerpf(from.y, foot.y, k)
			return {"pos": p, "face": (foot - from) if k < 1.0 else -fwd, "anim": "auto"}
		if t < E_CLIP.y:
			var k := smoothstep(0.0, 1.0, ramp(t, E_CLIP))
			return {"pos": foot.lerp(at_tread, k) + Vector3(0, sin(k * PI) * 0.15, 0), "face": -fwd, "anim": "ride"}
		if t < E_RIDE.y:
			return {"pos": at_tread, "face": -fwd, "anim": "ride"}
		if t < E_CLIMB.y:
			var k := smoothstep(0.0, 1.0, ramp(t, E_CLIMB))
			var b := m.entry_point()
			return {"pos": at_tread.lerp(b, k) + Vector3(0, sin(k * PI) * 0.35, 0), "face": -fwd, "anim": "climb", "k": k}
		return null
	if mode == "disembark":
		if t < D_CLIMB.x:
			return null
		if t < D_CLIMB.y:
			var k := smoothstep(0.0, 1.0, ramp(t, D_CLIMB))
			return {"pos": m.entry_point().lerp(at_tread, k) + Vector3(0, sin(k * PI) * 0.35, 0), "face": -fwd, "anim": "climb", "k": 1.0 - k}
		if t < D_RIDE.y:
			return {"pos": at_tread, "face": -fwd, "anim": "ride"}
		if t < D_OFF.y:
			var k := smoothstep(0.0, 1.0, ramp(t, D_OFF))
			return {"pos": at_tread.lerp(foot, k) + Vector3(0, sin(k * PI) * 0.15, 0), "face": -fwd, "anim": "ride" if k < 0.5 else "idle"}
		if t < D_DONE:
			var k := ramp(t, D_WALK)
			return {"pos": foot.lerp(to, k), "face": to - foot, "anim": "auto"}
		return null
	return null


## The first-person look from the seat at the end of the climb (render space): over the sill and down the lit shaft
## (the mock's FP frame: tools/blender/design/mock_boarding_alts.py b6).
static func fp_view(m: MechModel) -> Transform3D:
	if m.cockpit_block == null:
		return m.global_transform
	var bx := m.cockpit_block.global_transform
	var eye := bx * Vector3(0, 0.1, -1.5)  # (leaning out over the sill: the block's backed off, the shaft's in front of it)
	var look := bx * Vector3(0, -3.0, -1.7)
	return Transform3D(Basis.looking_at((look - eye).normalized(), Vector3.UP), eye)
