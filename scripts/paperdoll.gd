class_name Paperdoll
## The mech damage diagram: a FRONT and a REAR view side by side, each part coloured by its
## integrity on one scale (the Developer 2026-10-16): green fine, light green a scratch, yellow
## medium, orange a lot, red very damaged, dark red badly wrecked; a black and dark red checker
## when it's disabled (still on the machine but out: a dead jump unit, a jammed pintle) and plain
## black when it's gone. The rear view shows the two hip jump units big, since losing them is what
## ends a machine.

const CYAN := Color(0.45, 0.85, 1.0)
const AMBER := Color(1.0, 0.68, 0.2)
const RED := Color(1.0, 0.18, 0.15)
const DEAD := Color(0.28, 0.04, 0.04)
## The scale, worst last: [integrity at or above which, colour].
const SCALE := [[0.9, Color(0.18, 0.86, 0.3)], [0.72, Color(0.62, 0.95, 0.42)], [0.52, Color(1.0, 0.9, 0.22)],
	[0.33, Color(1.0, 0.55, 0.12)], [0.16, Color(0.95, 0.14, 0.1)], [0.0, Color(0.52, 0.03, 0.03)]]
const WRECK_RED := Color(0.52, 0.03, 0.03)
const GONE := Color(0.0, 0.0, 0.0)
## Parts that come off at zero (the model drops them; a pintle torn off its mount): black. The rest
## (the hull, the back, the jump units) stay on, disabled: the checker.
const COMES_OFF := ["head", "l_arm", "r_arm", "l_leg", "r_leg", "l_pintle", "r_pintle"]
const OK := 0
const DISABLED := 1
const MISSING := 2


## Unit boxes (x right as drawn, y down), for a doll ~56 x 92 units centred on x = 0.
## Front view: the mech faces you, so its left arm/leg is on YOUR right.
const FRONT := {
	"head": Rect2(-6, -46, 12, 10),
	"torso": Rect2(-14, -34, 28, 28),
	"l_arm": Rect2(16, -32, 9, 30), "r_arm": Rect2(-25, -32, 9, 30),
	"l_leg": Rect2(2, -4, 11, 44), "r_leg": Rect2(-13, -4, 11, 44),
	"l_pintle": Rect2(15, -41, 9, 8), "r_pintle": Rect2(-24, -41, 9, 8),
}
## Rear view: you're behind it, so left is on your left; the hip jump units hang either side.
## Its torso box is the BACK armour (thin plating over the spine: the soft spot), not the chest.
const REAR := {
	"head": Rect2(-6, -46, 12, 10),
	"back": Rect2(-14, -34, 28, 28),
	"l_arm": Rect2(-25, -32, 9, 30), "r_arm": Rect2(16, -32, 9, 30),
	"l_leg": Rect2(-13, -4, 11, 44), "r_leg": Rect2(2, -4, 11, 44),
	"l_jump": Rect2(-29, -12, 14, 20), "r_jump": Rect2(15, -12, 14, 20),
	"l_pintle": Rect2(-24, -41, 9, 8), "r_pintle": Rect2(15, -41, 9, 8),
}
## The shoulder pintle cannons sit on top of the shoulders in both views; a ratio below zero
## (PilotMech.part_ratio: not fitted) leaves them out.


## A part's colour on the scale (integrity v, 1 sound); disabled and missing parts: see state().
static func col(v: float) -> Color:
	for s in SCALE:
		if v >= float(s[0]) and (v > 0.0 or float(s[0]) > 0.0):
			return s[1]
	return GONE if v <= 0.0 else WRECK_RED


## OK, DISABLED (on the machine, out of action: the checker) or MISSING (gone: black).
static func state(part: String, v: float) -> int:
	if v <= 0.0:
		return MISSING if part in COMES_OFF else DISABLED
	if part.ends_with("_pintle") and v < PilotMech.PINTLE_JAM:
		return DISABLED  # (jammed on its mount)
	return OK


## A part's box: its colour on the scale, the checker when disabled, black when gone.
static func fill(ci: CanvasItem, rr: Rect2, part: String, v: float, k: float) -> void:
	match state(part, v):
		MISSING:
			ci.draw_rect(rr, GONE)
			ci.draw_rect(rr, Color(WRECK_RED, 0.8), false, 1.0)  # (its outline, so the hole reads)
		DISABLED:
			ci.draw_rect(rr, GONE)
			var c := maxf(2.5 * k, 2.0)
			var nx := ceili(rr.size.x / c)
			var ny := ceili(rr.size.y / c)
			for y in ny:
				for x in nx:
					if (x + y) % 2 == 0:
						var cell := Rect2(rr.position + Vector2(x, y) * c, Vector2(c, c)).intersection(rr)
						ci.draw_rect(cell, WRECK_RED)
			ci.draw_rect(rr, Color(0, 0, 0, 0.6), false, 1.0)
		_:
			ci.draw_rect(rr, col(v))
			ci.draw_rect(rr, Color(0, 0, 0, 0.45), false, 1.0)


## Draw both views. `at` is the top-left of the pair; `k` scales; ratio(part) -> 0..1.
static func draw(ci: CanvasItem, f: Font, at: Vector2, k: float, ratio: Callable, t: float, label_col := Color(0.45, 0.85, 1.0, 0.6)) -> void:
	var blink := fmod(t, 0.5) < 0.3
	var views := [[FRONT, "FRONT"], [REAR, "REAR"]]
	for vi in 2:
		var c := at + Vector2((32.0 + vi * 68.0) * k, 50.0 * k)
		var boxes: Dictionary = views[vi][0]
		# Rear: the arms first, then the jump units over them (they hang off the hips, nearer the
		# viewer), then the torso and legs overlapping the units' inner edges.
		var order: Array = boxes.keys()
		var rank := func(n: String) -> int: return 0 if n.ends_with("arm") else (1 if n.ends_with("jump") else (3 if n.ends_with("pintle") else 2))
		order.sort_custom(func(a, b): return rank.call(String(a)) < rank.call(String(b)))
		for part in order:
			var r: Rect2 = boxes[part]
			var rr := Rect2(c + r.position * k, r.size * k)
			var v: float = ratio.call(part)
			if v < 0.0:
				continue  # (not fitted)
			fill(ci, rr, String(part), v, k)
			if v <= 0.0 and blink:  # (just lost or knocked out: a blinking edge draws the eye)
				ci.draw_rect(rr.grow(1.0), Color(RED, 0.7), false, 1.0)
			_detail(ci, String(part), vi == 1, rr, k, v)
			if String(part).ends_with("jump") and v > 0.0:
				# Nozzles under each unit.
				ci.draw_rect(Rect2(rr.position + Vector2(rr.size.x * 0.2, rr.size.y), Vector2(rr.size.x * 0.6, 3.0 * k)), Color(0, 0, 0, 0.6))
		ci.draw_string(f, c + Vector2(-30, 58) * k, Lang.t(views[vi][1]), HORIZONTAL_ALIGNMENT_CENTER, 60.0 * k, int(11.0 * k), label_col)


## Line work so the two dolls read as front and back at a glance: a visor and chest hatch with
## its cockpit on the front; a plain helmet, spine and vent slats on the back.
static func _detail(ci: CanvasItem, part: String, rear: bool, rr: Rect2, k: float, v: float) -> void:
	var ink := Color(0, 0, 0, 0.55) if v > 0.0 else Color(0, 0, 0, 0.25)
	var c := rr.get_center()
	match part:
		"head":
			if rear:
				ci.draw_line(Vector2(c.x, rr.position.y + 1.0 * k), Vector2(c.x, rr.end.y - 1.0 * k), ink, 1.0)
			else:
				ci.draw_rect(Rect2(rr.position + Vector2(2.0, 4.0) * k, Vector2(rr.size.x - 4.0 * k, 2.5 * k)), Color(0.6, 0.95, 1.0, 0.9) if v > 0.0 else ink)
		"torso":  # chest: the cockpit hatch, the thick plate
			ci.draw_rect(Rect2(c - Vector2(6.0, 7.0) * k, Vector2(12.0, 11.0) * k), ink, false, 1.0)
			ci.draw_line(c + Vector2(-6.0, -2.0) * k, c + Vector2(6.0, -2.0) * k, ink, 1.0)
		"l_pintle", "r_pintle":  # front: the muzzle brake end-on; rear: the breech and the barrel's line
			if rear:
				ci.draw_line(Vector2(c.x, rr.position.y + 1.0 * k), Vector2(c.x, rr.end.y - 1.0 * k), ink, 1.0)
			else:
				ci.draw_rect(Rect2(c - Vector2(2.0, 2.0) * k, Vector2(4.0, 4.0) * k), ink)
		"back":  # spine and vent slats
			ci.draw_line(Vector2(c.x, rr.position.y + 2.0 * k), Vector2(c.x, rr.end.y - 2.0 * k), ink, 1.5)
			for i in 3:
				var y := rr.position.y + (7.0 + i * 6.0) * k
				ci.draw_line(Vector2(rr.position.x + 4.0 * k, y), Vector2(c.x - 3.0 * k, y), ink, 1.0)
				ci.draw_line(Vector2(c.x + 3.0 * k, y), Vector2(rr.end.x - 4.0 * k, y), ink, 1.0)
