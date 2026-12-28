class_name PodPickup
extends RefCounted
## THE POD PICKUP, THE PLAYER'S (the Developer 2026-12-18: "can you let the player pick up ejected pods, the AI can
## currently", then "Yes, hold I": docs/cockpit_access_eject_rescue.md 2c C0's hold I). The carry is PodCarry's, the
## same for everyone; this is only the player's way into it, one key as the AI wing's is one decision:
##   - Beside a landed pod with its pilot in it, low and slow enough (PodCarry.can_grab: under GRAB_AGL m, under
##     GRAB_V m/s, the hand within GRAB_R + 6 m of the block), a hand that can be freed: "HOLD I  PICK UP THE POD".
##     A pod within NEAR_R m but out of reach: "POD  -  COME LOW AND SLOW" (too high or fast), else "POD 40 m  -  GET BESIDE IT".
##     Each line low on the screen, plain, HINT_T s and fading, once per approach (the Developer 2026-12-18: "dont have the
##     message box persist and be intrusively centre screen").
##   - I held HOLD_T s: the hand nearest the pod is freed as the AI's is (its rifle to the hip, MechModel.holster_hand,
##     the cockpit's holster gesture), then it reaches and takes the block (HandGrab.start_pod: the cockpit's hand, the
##     same grab as the held empty-hand button's, which still works as it did).
##   - Let go sooner: I's usual press (main.g_key: Embark, get out), unless that would only refuse (the pod's line again,
##     not "CANNOT DISEMBARK": _tap). The self-destruct's abort still comes first.
##   - With a pod in hand, low and slow, I held again sets it down where you are (PodCarry.set_down; the Developer
##     2026-12-18: "allow dropping it where you want, e.g. safe zone"): at a safe point (PodCarry.safe_at) it's saved (as
##     flying in there does by itself), anywhere else it waits there for a pickup: "HOLD I  SET THE POD DOWN". Never on
##     the water. A tap with a pod in hand never gets you out (the pod would fall): the line again.
##   - Every pod waiting for a pickup is marked on the HUD (draw_marks: NDIV-43).
##   - Set down (or dropped) and still in the machine: the rifle the pickup put on the hip comes back to that hand, as
##     the AI's does (PodCarry._apply calls released). Set down also says so ("POD SET DOWN - PILOT SAFE").
## Co-op: a guest's grab asks the host through PodCarry.player_grab ("podg"), as the held-button grab always has.
## Log: PODPICKUP lines. Tests: the debug scene pod_pickup_hold_i (the I key's hold put there by the scene: "pickup").

const HOLD_T := 0.5  # s I held
const FREE_WAIT := 1.6  # s at most for the hand's rifle to reach the hip (MechModel's holster: 0.8)
const NEAR_R := 150.0  # m: a pod this near but out of the hand's reach shows the "come low and slow" line
const HINT_T := 4.0  # s each HUD line shows, the last HINT_FADE of it fading (the Developer 2026-12-18: not a box that stays, not mid-screen)
const HINT_FADE := 1.0

static var _hold := -1.0  # s I has been held by a pod (-1: not held)
static var _free_t := -1.0  # s since the hand was told to let its rifle go (-1: not freeing)
static var _hand := 0
static var _freed := -1  # the hand whose rifle the pickup put on the hip (-1: none): drawn back when the pod's put down
static var _main = null
static var test_hold := false  # (tests: the I key held, as if pressed: the debug scene's "pickup" trigger)
static var picks := 0  # (tests: grabs begun from I)
static var puts := 0  # (tests: set-downs begun from I)
static var _down := false  # the hold is a set-down (a pod in hand), not a pickup
static var _putting := false  # a set-down asked for: its release says so
static var _hint_kind := ""  # the line up now: "hold", "near", "picking" ("": none)
static var _hint_t := 0.0  # s it has shown
static var _shown := {}  # the lines already shown since no pod was near (each once per approach)


static func reset(m) -> void:
	_main = m
	_hold = -1.0
	_free_t = -1.0
	_freed = -1
	test_hold = false
	picks = 0
	puts = 0
	_down = false
	_putting = false
	_hint_kind = ""
	_shown = {}


## The pod the player can take now and the hand that would take it ({"pod", "hand"}), or {}: the hand nearest the pod
## of those that are empty or can be emptied.
static func reach(m) -> Dictionary:
	var p = m.player
	if not PodCarry.enabled() or p == null or not p.alive or p.phase != "mech" or m.sword == null or PodCarry.carrying(p):
		return {}
	var g: HandGrab = m.sword.grab
	var best := {}
	var bd := INF
	for i in 2:
		if not g.can_free(i):
			continue
		var hp := PodCarry.hand_pos(p, i)
		var o = PodCarry.nearest_pod(hp, PodCarry.GRAB_R + 6.0)
		if o == null or not PodCarry.can_grab(p, o, i):
			continue
		var d: float = hp.distance_to(o.pos)
		if d < bd:
			bd = d
			best = {"pod": o, "hand": i}
	return best


## main.g_key, I pressed in the machine: a pod in reach starts the hold (true: I's taken); none, I as ever (false).
static func press(m) -> bool:
	if SupportCarry.press(m):
		return true  # (THE SUPPORT CARRY: waved off, or let go)
	if m != _main:
		reset(m)
	if _hold >= 0.0 or _free_t >= 0.0:
		return true
	var p = m.player
	if p != null and p.alive and p.phase == "mech" and PodCarry.carrying(p):
		_hold = 0.0  # (a pod in hand: I held sets it down; a tap is still I's own)
		_down = true
		return true
	if reach(m).is_empty():
		return false
	_hold = 0.0
	_down = false
	return true


## Every physics tick (main.gd, host and guests): the hold, the hand being freed, the HUD's line.
static func tick(m, dt: float) -> void:
	if m != _main:
		reset(m)
	var p = m.player
	var hint := ""
	if _free_t >= 0.0:
		_free_t += dt
		var g: HandGrab = m.sword.grab
		if g.can_grab(_hand):
			_free_t = -1.0
			_take(m)
		elif _free_t > FREE_WAIT or not g.can_free(_hand):
			_free_t = -1.0
			m.hud.toast("POD OUT OF REACH")
			LogBatch.out("PODPICKUP the hand never came free (%.1f s)" % FREE_WAIT)
	elif _hold >= 0.0:
		if not p.input_enabled and not test_hold:
			_hold = -1.0
		elif Input.is_action_pressed("embark") or test_hold:
			_hold += dt
			if _hold >= HOLD_T:
				_hold = -1.0
				test_hold = false
				if _down:
					_put(m)
				else:
					_begin(m)
		else:
			_hold = -1.0  # (let go sooner: a tap, I's own)
			_tap(m)
	elif test_hold:
		press(m)  # (tests: as if I went down now, and held; nothing in reach: tried again next tick)
	# The HUD's line: what I does here. Each a few seconds, fading, once per approach (the hold itself the while it's held).
	var kind := ""
	if p != null and p.alive and p.phase == "mech":
		if _hold >= 0.0:
			kind = "holding"
			hint = ("SETTING THE POD DOWN" if _down else "PICKING UP THE POD") + ".".repeat(1 + int(_hold / HOLD_T * 3.0))
		elif _free_t < 0.0 and PodCarry.carrying(p):
			if _low_slow(p):
				kind = "down"
				hint = "HOLD %s  SET THE POD DOWN" % KeyBinds.short("embark")
		elif _free_t < 0.0:
			if not reach(m).is_empty():
				kind = "hold"
				hint = "HOLD %s  PICK UP THE POD" % KeyBinds.short("embark")
			else:
				var o = PodCarry.nearest_pod(p.pos, NEAR_R)
				if o != null:
					kind = "near"
					hint = ("POD %d m  -  GET BESIDE IT" % roundi(Vector2(o.pos.x - p.pos.x, o.pos.z - p.pos.z).length())) if _low_slow(p) else "POD  -  COME LOW AND SLOW"
	if kind == "" and _free_t < 0.0 and (p == null or not PodCarry.carrying(p)) and (p == null or PodCarry.nearest_pod(p.pos, NEAR_R) == null):
		_shown = {}  # (away from every pod, none in hand: next time, shown again)
	if kind != _hint_kind:
		_hint_kind = kind
		_hint_t = 0.0 if not _shown.has(kind) or kind == "holding" else HINT_T
		_shown[kind] = true
		if kind != "" and kind != "holding" and _hint_t == 0.0:
			LogBatch.out("PODPICKUP HUD '%s'" % hint)
	_hint_t += dt
	var a := 1.0 if kind == "holding" else clampf((HINT_T - _hint_t) / HINT_FADE, 0.0, 1.0)
	m.hud.pod_hint = hint if a > 0.0 else ""
	m.hud.pod_hint_a = a


## I let go before HOLD_T: I's own press (Embark: get out), but not over a pod (NDIV-43: the I for a pod answered with
## "IN COMBAT - CANNOT DISEMBARK"). A pod in hand: never out of the machine with it (it would fall), the set-down's line
## again instead. By a pod in reach: out only if Embark would let you; else its line again, not the refusal.
static func _tap(m) -> void:
	var p = m.player
	if _down and PodCarry.carrying(p):
		if _low_slow(p):
			_again("down")
		else:
			m.hud.toast("SET IT DOWN LOW AND SLOW")
		return
	if m.embark == null:
		return
	if m.embark.refuse_reason() != "" and not reach(m).is_empty():
		_again("hold")
		return
	m.embark.press()


## The HUD line of this kind shown again (a few seconds, fading), as if new.
static func _again(kind: String) -> void:
	_shown.erase(kind)
	_hint_kind = ""


## Low and slow enough to take a pod or put one down (PodCarry.can_grab's limits).
static func _low_slow(p) -> bool:
	return float(p.agl) <= PodCarry.GRAB_AGL and Vector2(p.vel.x, p.vel.z).length() <= PodCarry.GRAB_V


## I held with a pod in hand: put down where you are (PodCarry.set_down: saved at a safe point, else it waits there for a
## pickup); never on the water.
static func _put(m) -> void:
	var p = m.player
	if not PodCarry.carrying(p):
		return
	if not _low_slow(p):
		m.hud.toast("SET IT DOWN LOW AND SLOW")
		return
	if not PodCarry.dry_under(p):
		m.hud.toast("NOT ON THE WATER - FIND LAND OR A DECK")
		return
	if PodCarry.set_down(p):
		_putting = true
		puts += 1
		if m.get("cockpit") != null:
			m.cockpit.gesture("holster")
		LogBatch.out("PODPICKUP I held: setting the pod down")


## I held long enough: the hand, freed first if its rifle's in it.
static func _begin(m) -> void:
	var r := reach(m)
	if r.is_empty():
		m.hud.toast("POD OUT OF REACH")
		return
	_hand = int(r["hand"])
	var g: HandGrab = m.sword.grab
	if g.can_grab(_hand):
		_take(m)
		return
	m.player_model.holster_hand(_hand, true)  # (its rifle to the hip, as the AI's: H + that hand's button draws it again)
	_freed = _hand
	_free_t = 0.0
	if m.get("cockpit") != null:
		m.cockpit.gesture("holster")
	LogBatch.out("PODPICKUP the %s hand's rifle to the hip for %s's pod" % [["left", "right"][_hand], PodCarry._cs(r["pod"])])


static func _take(m) -> void:
	if m.sword.grab.start_pod(_hand):
		picks += 1
		LogBatch.out("PODPICKUP I held: the %s hand for the pod" % ["left", "right"][_hand])
	else:
		m.hud.toast("POD OUT OF REACH")
		LogBatch.out("PODPICKUP the pod went out of reach")


## THE WAITING POD'S MARK (NDIV-43: "carrying the ejected AI's pod, boosted around, tried to drop it, and then couldn't see
## where it went"): every landed pod waiting for a pickup within MARK_R m (PodCarry.grabbable: its pilot in it, nobody
## carrying it, not saved; the AI's, a guest's, the host's) has a small amber diamond over it with POD and its distance, and off screen
## an amber arrow on the ring round the reticle, inside the wing's. hud.gd draws it after the wing's marks. From what every
## screen already has: nothing new on the wire.
const MARK_R := 3000.0
const MARK_COL := Color(1.0, 0.68, 0.2)  # (the HUD's amber)
const MARK_EDGE := Color(0.0, 0.0, 0.0, 0.7)
static var _arrow := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])  # (filled in place: no per-frame arrays)
static var _rim := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
static var _diamond := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])


static func draw_marks(hud, f: Font, w: float, h: float) -> void:
	var p = hud.p
	if p == null or not p.alive or p.phase != "mech" or not PodCarry.enabled():
		return
	for o in Game.wing:
		_mark(hud, f, w, h, p, o)
	if _main != null and is_instance_valid(_main):
		for k in _main.remotes:  # (the other humans' pods: a guest's, the host's on a guest's screen)
			_mark(hud, f, w, h, p, _main.remotes[k])


static func _mark(hud, f: Font, w: float, h: float, p, o) -> void:
	if not PodCarry.grabbable(o):
		return
	var at: Vector3 = o.pos
	var d := Vector2(at.x - p.pos.x, at.z - p.pos.z).length()
	if d > MARK_R:
		return
	var ci: CanvasItem = hud._ci
	var q: Vector3 = hud._proj(at + Vector3(0, 4.0, 0))
	if q.z <= 0.0 or not hud._on_screen(q, w, h, 30.0):
		var c := Vector2(w * 0.5, h * 0.5)
		var dv := (Vector2(q.x, q.y) - c) if q.z > 0.0 else Vector2(q.x, q.y)
		if q.z <= 0.0:
			dv = Vector2(1.0 if dv.x >= 0.0 else -1.0, clampf(dv.y / (absf(dv.x) + absf(dv.y) + 0.001), -0.3, 0.3))
		if dv.length_squared() < 0.0001:
			dv = Vector2(1, 0)
		dv = dv.normalized()
		var ap := c + Vector2(dv.x * w * 0.21, dv.y * h * 0.24)
		var n := Vector2(-dv.y, dv.x)
		_arrow[0] = ap + dv * 11.0
		_arrow[1] = ap - dv * 5.0 + n * 6.0
		_arrow[2] = ap - dv * 5.0 - n * 6.0
		for i in 3:
			_rim[i] = _arrow[i]
		_rim[3] = _arrow[0]
		ci.draw_colored_polygon(_arrow, MARK_COL)
		ci.draw_polyline(_rim, MARK_EDGE, 1.5)
		return
	var s := Vector2(q.x, q.y)
	var r := 7.0
	_diamond[0] = s + Vector2(0, -r)
	_diamond[1] = s + Vector2(r, 0)
	_diamond[2] = s + Vector2(0, r)
	_diamond[3] = s + Vector2(-r, 0)
	_diamond[4] = _diamond[0]
	ci.draw_polyline(_diamond, MARK_EDGE, 4.0)
	ci.draw_polyline(_diamond, MARK_COL, 2.0)
	var tag := "%s  %s" % [Lang.t("POD"), hud._dist_text(d)]
	ci.draw_string_outline(f, s + Vector2(-60.0, -12.0), tag, HORIZONTAL_ALIGNMENT_CENTER, 120.0, 13, 4, MARK_EDGE)
	ci.draw_string(f, s + Vector2(-60.0, -12.0), tag, HORIZONTAL_ALIGNMENT_CENTER, 120.0, 13, MARK_COL)


## PodCarry._apply on every machine: the pod this machine's player carried is out of the hand (S_SAFE set down,
## S_DROP dropped, S_GONE its pilot gone). The rifle the pickup put on the hip back in that hand while in the machine.
static func released(stage: int) -> void:
	var m = _main
	if m == null or not is_instance_valid(m):
		return
	if stage == PodCarry.S_SAFE:
		m.hud.toast("POD SET DOWN - PILOT SAFE", 2.5)
	elif stage == PodCarry.S_DROP and _putting:
		m.hud.toast("POD SET DOWN - PILOT WAITS FOR PICKUP", 2.5)
	_putting = false
	var p = m.player
	if _freed >= 0 and p != null and p.alive and p.phase == "mech" and m.player_model != null:
		m.player_model.holster_hand(_freed, false)
		LogBatch.out("PODPICKUP the pod out of the hand (stage %d): the %s rifle back in it" % [stage, ["left", "right"][_freed]])
	_freed = -1
