class_name Distress
extends RefCounted
## THE DISTRESS BEACONS (a player on Discord 2026-12-30, the Developer 2026-12-31: "add the distress beacons for 0.8.1"): a
## pilot in trouble is marked for everyone else, each kind with its own shape, colour and sound:
##   - "tsf": a TSF down or pinned these DOWN_S s, or one whose pilot turned the beacon on: a pink triangle, "TSF DOWN" / "SOS".
##   - "pod": an escape pod on the ground, its pilot still in it (PodCarry.grabbable): the amber diamond, "POD" (NDIV-43's).
##   - "foot": a pilot on foot out of a lost machine: a yellow figure, "PILOT". Not one who got out by choice (G).
## By itself, or by hand: the radio wheel's BEACON (6, then +; in the pod 6, 3) turns yours on or off. On by hand in a working
## machine it goes off by itself after HAND_S s. Off by hand while you're in trouble, it stays off till your state changes.
## Off screen an arrow on the ring round the reticle, inside the wing's. On the minimap a ring round the blip.
## SETTINGS > HUD & CAMERA > DISTRESS BEACONS: OFF, STANDARD, BOLD (bigger, on a dark plate, the name, the arrow's distance).
## Each machine works it out from what it already sees; only the switch goes over the net ("dstr": slot, on / off).
## Log: DISTRESS lines. Test: tools/distress_test.gd.

const DOWN_S := 4.0  # s down or pinned before it calls (a knock-down it gets up from says nothing)
const HAND_S := 90.0
const LOOK_S := 0.25  # s between looks at who's in trouble
const FRESH_S := 8.0  # s a new beacon's ring pulses
const RANGE := {"flight": 8000.0, "other": 3000.0}  # m: your own flight and other players; another flight's AI
const PINGS := [0.0, 8.0, 20.0, 40.0]  # s after it starts, then every PING_S
const PING_S := 40.0
const COL := {"tsf": Color(1.0, 0.45, 0.72), "pod": Color(1.0, 0.68, 0.2), "foot": Color(1.0, 0.95, 0.3)}
const WORD := {"tsf": "TSF DOWN", "sos": "SOS", "pod": "POD", "foot": "PILOT"}
const EDGE := Color(0.0, 0.0, 0.0, 0.7)
const PLATE := Color(0.02, 0.06, 0.1, 0.75)
const SND := {"tsf": "distress_tsf", "pod": "distress_pod", "foot": "distress_foot"}

static var on := {}  # slot -> {"kind", "t0", "hand", "n" (pings sent)}: the beacons up on this screen
static var _hand := {}  # slot -> mission time it goes off (by hand)
static var _quiet := {}  # slot -> the kind it was turned off in
static var _down := {}  # slot -> since when it's down
static var _main = null
static var _look := 0.0
static var _pl: AudioStreamPlayer = null
static var _queue: Array = []  # [kind, slot] waiting for the player to be free
static var pings := 0  # (tests)
static var _used: Array[Rect2] = []  # this frame's labels: the next one moves up clear of them


static func reset(m) -> void:
	_main = m
	on = {}
	_hand = {}
	_quiet = {}
	_down = {}
	_look = 0.0
	_queue = []
	pings = 0
	_pl = AudioStreamPlayer.new()
	_pl.bus = Game.alerts_bus()
	m.add_child(_pl)


static func _t() -> float:
	return float(_main.mission_t)


## Someone whose trouble isn't ours: the other side in a TSF fight or PvP.
static func _foe(o) -> bool:
	var s := int(o.slot)
	return TsfFight.is_hostile(o) or (PvpMatch.live != null and PvpMatch.live.is_foe(s))


## What this pilot's state calls for by itself: "", "tsf", "pod" or "foot".
static func _auto(o, t: float) -> String:
	var s := int(o.slot)
	if o.phase == "mech" and (bool(o.downed) or bool(o.pinned) or (o is Wingman and o.cornered())):
		if not _down.has(s):
			_down[s] = t
		return "tsf" if t - float(_down[s]) >= DOWN_S else ""
	_down.erase(s)
	if o == Game.player:  # (my own: a guest's PodCarry says no pod is mine to grab)
		if o.carried_by != null or o.pod_saved:
			return ""
		if o.phase == "pod":
			return "pod" if o.grounded else ""
		return "foot" if o.phase == "foot" and not o.dismounted and o.ride_unit < 0 else ""
	if o.phase == "pod":
		return "pod" if PodCarry.grabbable(o) else ""
	return "foot" if o.phase == "foot" and out_on_foot(o) else ""


## On foot out of a lost machine, on their own (not out by choice, not in a hand, not saved, not riding home).
static func out_on_foot(o) -> bool:
	if o.phase != "foot" or not o.alive or o.carried_by != null or o.pod_saved or GroundRide.riding(int(o.slot)):
		return false
	if o is Wingman:
		return o._end_t < 0.0
	if o is RemotePilot:
		return o._pod is EjectPod  # (out by G: no pod flew)
	return not o.dismounted


## Every physics tick (main.gd, every machine).
static func tick(m, dt: float) -> void:
	if m != _main:
		reset(m)
	_sound()
	_look -= dt
	if _look > 0.0:
		return
	_look = LOOK_S
	if m.training != null or SimBout.live != null:
		on = {}
		return
	var t := _t()
	var seen := {}
	_one(m, m.player, t, seen)
	for o in Game.wing:
		_one(m, o, t, seen)
	for k in m.remotes:
		_one(m, m.remotes[k], t, seen)
	for s in on.keys():
		if not seen.has(s):
			on.erase(s)


static func _one(m, o, t: float, seen: Dictionary) -> void:
	if o == null or not is_instance_valid(o) or seen.has(int(o.slot)):
		return
	var s := int(o.slot)
	if not o.alive or _foe(o):
		_hand.erase(s)
		_quiet.erase(s)
		_down.erase(s)
		return
	var kind := _auto(o, t)
	if _quiet.has(s) and String(_quiet[s]) != kind:
		_quiet.erase(s)  # (something else has happened to them: it calls again)
	var hand := false
	if kind == "" and _hand.has(s):
		if t > float(_hand[s]) or o.phase != "mech":
			_hand.erase(s)
		else:
			kind = "tsf"
			hand = true
	if kind == "" or _quiet.has(s):
		return
	seen[s] = true
	var e: Dictionary = on.get(s, {})
	if e.is_empty() or String(e["kind"]) != kind:
		on[s] = {"kind": kind, "t0": t, "hand": hand, "n": 0}
		LogBatch.out("DISTRESS %.1f slot %d: %s%s" % [t, s, kind, " (by hand)" if hand else ""])
		if o == m.player and Game.distress_mode > 0:
			m.hud.toast("DISTRESS BEACON ON", 2.5)
		return
	e["hand"] = hand
	# Heard again now and then: my own flight's and other players' only, never my own.
	var n := int(e["n"])
	var due: float = float(PINGS[n]) if n < PINGS.size() else float(PINGS[-1]) + PING_S * (n - PINGS.size() + 1)
	if t - float(e["t0"]) >= due:
		e["n"] = n + 1
		if o != m.player and not OtherWing.owns(s) and _queue.size() < 3 and m.player.alive and dist(o) < reach(o):
			_queue.append([kind, o])


static func dist(o) -> float:
	return (Game.player.pos as Vector3).distance_to(o.pos)


static func reach(o) -> float:
	return float(RANGE["other" if OtherWing.owns(int(o.slot)) else "flight"])


static func _sound() -> void:
	if _queue.is_empty() or _pl == null or _pl.playing:
		return
	var q: Array = _queue.pop_front()
	if Game.distress_mode == 0 or not is_instance_valid(q[1]):
		return
	var st = load("res://audio/sfx/%s.wav" % SND[q[0]])
	if st == null:
		return
	_pl.stream = st
	_pl.volume_db = -7.0 - 9.0 * clampf(dist(q[1]) / 3000.0, 0.0, 1.0)
	_pl.play()
	pings += 1


## Is this pilot's beacon up on my screen's HUD? (Hud._wing_marks leaves the place to it; Xinba's PILOT diamond too.)
static func marked(o) -> bool:
	return Game.distress_mode > 0 and on.has(int(o.slot))


# --- the switch ---

## Mine, up now?
static func mine_on() -> bool:
	return on.has(Net.my_slot)


static func can_toggle() -> bool:
	return Game.distress_mode > 0 and _main != null and is_instance_valid(_main) and _main.training == null and SimBout.live == null \
		and Game.player != null and Game.player.alive and Game.player.carried_by == null and not Game.player.pod_saved \
		and not (Game.player.phase == "foot" and Game.player.dismounted)


static func toggle() -> void:
	if not can_toggle():
		return
	var want := not mine_on()
	_switch(Net.my_slot, want)
	Net.send_fx("dstr", Vector3(Net.my_slot, 1 if want else 0, 0), Vector3.ZERO)
	if not want:
		_main.hud.toast("DISTRESS BEACON OFF", 2.0)


static func _switch(slot: int, want: bool) -> void:
	_look = 0.0
	if want:
		_quiet.erase(slot)
		_hand[slot] = _t() + HAND_S
		return
	_hand.erase(slot)
	var o = PodCarry.pilot(slot)
	if on.has(slot) and not bool(on[slot]["hand"]) and o != null:
		_quiet[slot] = String(on[slot]["kind"])
	on.erase(slot)


## main_core.gd _on_fx: "dstr", another player's switch (NetGuard: a guest's own only).
static func on_fx(a: Vector3) -> void:
	if _main != null and is_instance_valid(_main) and _main.is_inside_tree():
		_switch(int(a.x), a.y > 0.5)


# --- the HUD ---

static func draw(hud, f: Font, w: float, h: float) -> void:
	var p = hud.p
	if Game.distress_mode == 0 or on.is_empty() or p == null or not p.alive or p.phase != "mech":
		return
	_used.clear()
	for s in on:
		if int(s) == int(p.slot):
			continue
		var o = PodCarry.pilot(int(s))
		if o != null:
			_mark(hud, f, w, h, o, on[s])


## Where a label wanted at `at` (its text's left end) goes: straight up till it's clear of the others.
static func _clear_of(at: Vector2, tw: float, fs: int) -> Vector2:
	var r := Rect2(at + Vector2(-6.0, -fs - 1.0), Vector2(tw + 12.0, fs + 7.0))
	for tries in 8:
		var hit := false
		for u in _used:
			if u.intersects(r):
				r.position.y = u.position.y - r.size.y - 1.0
				hit = true
		if not hit:
			break
	_used.append(r)
	return r.position + Vector2(6.0, fs + 1.0)


static func _mark(hud, f: Font, w: float, h: float, o, e: Dictionary) -> void:
	var d := dist(o)
	if d > reach(o):
		return
	var kind := String(e["kind"])
	if kind == "tsf" and int(o.latched) > 0 and d < Hud.CLING_RANGE:
		return  # (the clinger bracket is round it already, and says DOWN or PINNED)
	var bold := Game.distress_mode == 2
	var ci: CanvasItem = hud._ci
	var col: Color = COL[kind]
	var age := _t() - float(e["t0"])
	var k := 1.7 if bold else 1.0
	var word: String = Lang.t(WORD["sos" if bool(e["hand"]) else kind])
	var tag := "%s  %s" % [word, hud._dist_text(d)]
	var fs := 17 if bold else 13
	var up := 9.0 if kind == "tsf" and not bool(e["hand"]) else (21.0 if kind == "tsf" else 4.0)
	var q: Vector3 = hud._proj((o.pos as Vector3) + Vector3(0, up, 0))
	if q.z <= 0.0 or not hud._on_screen(q, w, h, 30.0):
		_arrow(ci, f, q, w, h, col, k, tag if bold else "", fs)
		return
	var s := Vector2(q.x, q.y)
	if age < FRESH_S or bool(e["hand"]) or bold:
		var u := fmod(age, 1.4) / 1.4
		ci.draw_arc(s, (9.0 + 20.0 * u) * k, 0.0, TAU, 28, Color(col, 0.8 * (1.0 - u)), 2.0)
	icon(ci, s, kind, 7.0 * k, col, k)
	if bold:
		var nm: String = hud._tag_text(int(o.slot))
		if nm != "":
			tag = "%s   %s" % [Lang.t(nm), tag]
	var tw := f.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var at := _clear_of(s + Vector2(-tw * 0.5, -13.0 * k), tw, fs)
	if bold:
		ci.draw_rect(Rect2(at + Vector2(-6.0, -fs - 1.0), Vector2(tw + 12.0, fs + 7.0)), PLATE)
	else:
		ci.draw_string_outline(f, at, tag, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, EDGE)
	ci.draw_string(f, at, tag, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


static func _arrow(ci: CanvasItem, f: Font, q: Vector3, w: float, h: float, col: Color, k: float, tag: String, fs: int) -> void:
	var c := Vector2(w * 0.5, h * 0.5)
	var dv := (Vector2(q.x, q.y) - c) if q.z > 0.0 else Vector2(q.x, q.y)
	if q.z <= 0.0:
		dv = Vector2(1.0 if dv.x >= 0.0 else -1.0, clampf(dv.y / (absf(dv.x) + absf(dv.y) + 0.001), -0.3, 0.3))
	if dv.length_squared() < 0.0001:
		dv = Vector2(1, 0)
	dv = dv.normalized()
	var ap := c + Vector2(dv.x * w * 0.21, dv.y * h * 0.24)
	var n := Vector2(-dv.y, dv.x)
	var tri := PackedVector2Array([ap + dv * 11.0 * k, ap - dv * 5.0 * k + n * 6.0 * k, ap - dv * 5.0 * k - n * 6.0 * k])
	ci.draw_colored_polygon(tri, col)
	tri.append(tri[0])
	ci.draw_polyline(tri, EDGE, 1.5)
	if tag == "":
		return
	var tw := f.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var at := _clear_of(ap - dv * 14.0 * k + Vector2(-tw if dv.x > 0.0 else 0.0, fs * 0.4), tw, fs)
	ci.draw_rect(Rect2(at + Vector2(-6.0, -fs - 1.0), Vector2(tw + 12.0, fs + 7.0)), PLATE)
	ci.draw_string(f, at, tag, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


## The kind's shape round s: a diamond (pod), a triangle on its point with a stroke in it (TSF), a person (on foot).
static func icon(ci: CanvasItem, s: Vector2, kind: String, r: float, col: Color, k: float) -> void:
	for pass_i in 2:
		var c := EDGE if pass_i == 0 else col
		var lw := (4.0 if pass_i == 0 else 2.0) * (1.25 if k > 1.0 else 1.0)
		match kind:
			"pod":
				ci.draw_polyline(PackedVector2Array([s + Vector2(0, -r), s + Vector2(r, 0), s + Vector2(0, r), s + Vector2(-r, 0), s + Vector2(0, -r)]), c, lw)
			"foot":
				ci.draw_circle(s + Vector2(0, -r * 0.85), r * 0.38 + (1.0 if pass_i == 0 else 0.0), c)
				ci.draw_line(s + Vector2(0, -r * 0.4), s + Vector2(0, r * 0.3), c, lw)
				ci.draw_line(s + Vector2(-r * 0.6, -r * 0.1), s + Vector2(r * 0.6, -r * 0.1), c, lw)
				ci.draw_line(s + Vector2(0, r * 0.3), s + Vector2(-r * 0.5, r), c, lw)
				ci.draw_line(s + Vector2(0, r * 0.3), s + Vector2(r * 0.5, r), c, lw)
			_:
				ci.draw_polyline(PackedVector2Array([s + Vector2(-r, -r * 0.8), s + Vector2(r, -r * 0.8), s + Vector2(0, r), s + Vector2(-r, -r * 0.8), s + Vector2(r, -r * 0.8)]), c, lw)
				ci.draw_line(s + Vector2(0, -r * 0.45), s + Vector2(0, r * 0.25), c, lw * 0.8)


## The minimap: a ring round the blip at q, in the beacon's colour.
static func blip(ci: CanvasItem, slot: int, q: Vector2) -> void:
	if Game.distress_mode == 0 or not on.has(slot):
		return
	var col: Color = COL[String(on[slot]["kind"])]
	var bold := Game.distress_mode == 2
	ci.draw_arc(q, 7.0 if bold else 5.5, 0.0, TAU, 18, col, 2.0 if bold else 1.5)
