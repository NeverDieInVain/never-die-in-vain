class_name WingHazards
extends RefCounted
## THE GROUND TO STAY OFF (0.8.0): where a big BETA is about to strike or has made it unlivable: the ARTILLERY's landing spots and gas,
## the SPITTER's globs and the reach of its tail, the TUNNELER coming up. The player has the rings, the brackets and the tone for
## these; the AI wing stood in them. One list for the whole wing, asked of the creatures (BigCreature.hazards) every EVERY ticks;
## with none about it's one empty-array test. Host only (the wing's AI is).
## An entry: [where (world), radius m, s till it lands (0: now), the height (world) over which it's harmless, keep-out: bool].
## Keep-out: nothing's falling there, it's only a bad place to fight from (the tail's reach): it moves a pilot's fight spot, and
## never takes one off a post.

const EVERY := 6
const SOON := 5.0  # s: one further off than this isn't read yet (the player's own warning: BigArtillery._warn)
const PAD := 6.0  # m past its edge that's still too near (BigArtillery._under)
const DIRS := 8

static var off := "--wing-wits=off" in OS.get_cmdline_user_args()  # (tests, the A/B: the wing before 0.8.0's rework, all of it)
static var list: Array = []
static var _at := -1000


static func live() -> bool:
	if off or BigCreature.all.is_empty():
		if not list.is_empty():
			list.clear()
		return false
	var f := Engine.get_physics_frames()
	if f - _at >= EVERY or f < _at:
		_at = f
		list.clear()
		for c in BigCreature.all:
			if is_instance_valid(c):
				c.hazards(list)  # (a dead one's gas still lies there)
	return not list.is_empty()


## How far inside the worst of them p is (m, 0: clear). keep: count the keep-outs too.
static func depth(p: Vector3, keep: bool, pad := PAD) -> float:
	var worst := 0.0
	for h in list:
		if float(h[2]) > SOON or p.y > float(h[3]) or (bool(h[4]) and not keep):
			continue
		var c: Vector3 = h[0]
		var r := float(h[1]) + pad
		var dx := p.x - c.x
		var dz := p.z - c.z
		var d2 := dx * dx + dz * dz
		if d2 < r * r:
			worst = maxf(worst, r - sqrt(d2))
	return worst


## The nearest clear ground to p, off away from `foe` (INF: nobody) and on the way it's already going when there's a choice.
## INF: p is clear. All of it covered: the least bad of what it looked at.
static func way_out(p: Vector3, vel: Vector3, foe: Vector3, keep: bool) -> Vector3:
	var in_now := depth(p, keep)
	if in_now <= 0.0:
		return Vector3.INF
	var v := Vector3(vel.x, 0.0, vel.z).limit_length(60.0) / 60.0
	var f := Vector3(foe.x - p.x, 0.0, foe.z - p.z).normalized() if foe.is_finite() else Vector3.ZERO
	var best := p
	var bs := -INF
	for ring in [in_now + 4.0, in_now + 34.0, in_now + 80.0]:
		for i in DIRS:
			var a := TAU * float(i) / float(DIRS)
			var d := Vector3(cos(a), 0.0, sin(a))
			var q: Vector3 = p + d * float(ring)
			var left := depth(q, keep)
			var s := -left * 6.0 - float(ring) + d.dot(v) * 25.0 - d.dot(f) * 25.0
			if s > bs:
				bs = s
				best = q
		if depth(best, keep) <= 0.0:
			break  # (clear this near: no need to look further out)
	return best
