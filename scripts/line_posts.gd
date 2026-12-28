class_name LinePosts
extends RefCounted
## THE LINE POSTS (the Developer 2026-10-26, LASERJAGD NEW 18-55-56 #3: "wingmates just circle mindlessly when we've
## reached the line"; MISSION_RULES 2.2 / 4). ONE shared behaviour for every sortie beat that waits at a defended line
## (a hold, a defence, sitting out the bombers behind it): the flight takes up firing positions ALONG the line instead
## of orbiting over it.
##   - Posts: one a pilot, POST_GAP m apart along the trench line (Defences' own line, nearest the beat's place),
##     POST_BACK m behind it on our side, each facing the threat (the line's front); the lead takes the middle one,
##     the wing the rest in the order they're spread across the line (nobody crosses anybody to get to theirs).
##   - Held: Wingman.story_post / story_face (in jump mode: low on the units or on the legs, a step or two either side,
##     its own sector first, shooting what comes); the lead's plan ends on her post ("post": down on the legs there).
##   - The line breached: BETA inside BREACH_R m of a post or across the trench near it, that post steps back STEP_BACK m
##     (once, back up when it's clear again); BREACH_N of them across the line in the hold's stretch, the posts are
##     given up and the flight fights it out round the lead (the jump-mode fight). Logged: LINEPOSTS lines.
##   - Orbiting at speed stays the way to wait near BETA with NO line to hold (MISSION_RULES 2.2).
##   - THE SEAWALL only: a machine with nothing to shoot at goes along the wall to where they're landing (THE SHIFT, below).
## Story drives it (Story._line_posts_tick: when, for whom); THE LINE AUDIT (report()) fails a defended wait where the
## wing spent its time orbiting off its posts.

const LINE_R := 900.0  # m: a beat's place this close to a defended line waits AT it
const ARRIVE_R := 900.0  # m: the lead this close to the place: the posts go out
const POST_GAP := 110.0
const POST_BACK := 45.0
const BREACH_R := 110.0
const STEP_BACK := 130.0
const BREACH_N := 18
const ON_POST_R := 70.0  # m: a pilot this close to its post is holding it (the audit)
const TICK := 0.5

## THE SHIFT (THE SEAWALL, the Developer 2026-12-24: an AI wingman whose stretch of the wall is quiet stood there 65-90 s with the BETA
## coming ashore further along): SHIFT_QUIET s on its post with nothing it can shoot, its post moves along the wall to one over the
## live landing (Story._wall_shift, on the host). The post itself moves (Story._lpst), so all that gives it back its post (a rearm,
## the rear job behind a ramming Destroyer-class, the flight lead's order over) gives it the new one. It goes there along the
## walkway (Story._wall_way). One machine at a time, the nearest quiet one; never onto a mate's stretch or a human's spot; the more
## BETA at a landing the more posts it takes (SHIFT_PER, SHIFT_CAP), so several landings are each covered; one of each
## flight at least stays on its first stretch. Quiet again out there for SHIFT_BACK s with nowhere better: back to the first post.
## (The numbers: tried against three recorded holds and a surge, 2026-12-24. Further out, slower back or for fewer BETA, they had less in reach
## than standing still.)
const SHIFT_EVERY := 2.0  # s between looks, and between two machines setting off
const SHIFT_QUIET := 5.0
const SHIFT_KEEP := 25.0  # s at a post before it moves on again
const SHIFT_BACK := 15.0  # s quiet out there, nothing better to go to: back to its first stretch, where most waves land
const SHIFT_COVER := 220.0  # m along the wall either side that a post answers for (it picks its targets out to Wingman.OWN_LOOK_FAR)
const SHIFT_FAR := 1000.0  # m from its first post
const SHIFT_GAP := 90.0  # m from any other machine's post
const SHIFT_HUMAN := 45.0  # m from a human's machine
const SHIFT_MIN := 10.0  # BETA there...
const SHIFT_WORTH := 100.0  # ...and one more a machine for each this many m of the way
const SHIFT_PER := 8.0  # BETA a post...
const SHIFT_CAP := 4  # ...up to this many posts on one landing
const SHIFT_OFF := 380.0  # m off the wall's middle its guns get to from a post, and SHIFT_FOOT: nearer in than that the wall's edge hides them
const SHIFT_FOOT := 60.0
const SHIFT_OFF_MASS := 600.0  # a mass still rolling in counts from here, SHIFT_MASS of each of its BETA; one held off the wall doesn't (nothing in it to shoot)
const SHIFT_MASS := 0.25
const SHIFT_BIN := 50.0  # m of wall a count
const SHIFT_AHEAD := 120.0  # m along the walkway ahead of it that it's sent, on its way


## The defended line nearest `at` within LINE_R: {pts, cum, front: Vector2, s: its arc length there, d: m from `at`}, or {}.
static func line_near(at: Vector3) -> Dictionary:
	var df = Game.defences
	if df == null or not is_instance_valid(df):
		return {}
	var best := {}
	var bd := LINE_R
	var q := Vector2(at.x, at.z)
	for L in df._lines:
		var pts: PackedVector2Array = L[0]
		var cum: PackedFloat32Array = L[1]
		for i in pts.size() - 1:
			var a := pts[i]
			var ab := pts[i + 1] - a
			var t := clampf((q - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
			var d := (a + ab * t).distance_to(q)
			if d < bd:
				bd = d
				best = {"pts": pts, "cum": cum, "front": L[2], "s": cum[i] + (cum[i + 1] - cum[i]) * t, "d": d}
	return best


## n posts along the line round arc length s (centred, clamped onto it): [[pos Vector3, face yaw]] in order along it.
static func posts(line: Dictionary, n: int) -> Array:
	var cum: PackedFloat32Array = line["cum"]
	var total := cum[cum.size() - 1]
	var span := POST_GAP * float(n - 1)
	var s0 := clampf(float(line["s"]) - span * 0.5, 0.0, maxf(total - span, 0.0))
	var out: Array = []
	for i in n:
		out.append(post_at(line, s0 + POST_GAP * float(i)))
	return out


## The post at arc length s along the line: [pos, face yaw, its front normal].
static func post_at(line: Dictionary, s: float) -> Array:
	var at := Defences._at(line["pts"], line["cum"], s)
	var nm := Defences._normal(line["pts"], line["cum"], s, line["front"])
	# (THE SEAWALL: up on the walkway itself: behind it they stood on the ground and fired through the wall, the Developer's
	# playtest 2026-11-06 #6. Wingman._vertical flies them up to a post on a deck.)
	var p := at - nm * (0.0 if SeawallSite.current != null else POST_BACK)
	return [Vector3(p.x, Terrain.height(p.x, p.y), p.y), Defences._yaw_of(nm), nm]


## THE SHIFT's look-up, once a line: the arc length, point and front normal for each SHIFT_BIN m along the chord between its ends (a
## point's place along the line without a walk of its legs: locate).
static func chart(line: Dictionary) -> Dictionary:
	var pts: PackedVector2Array = line["pts"]
	var cum: PackedFloat32Array = line["cum"]
	var total := cum[cum.size() - 1]
	var u := (pts[pts.size() - 1] - pts[0]).normalized()
	var n := int(pts[0].distance_to(pts[pts.size() - 1]) / SHIFT_BIN) + 1
	var ss := PackedFloat32Array()
	var at := PackedVector2Array()
	var nm := PackedVector2Array()
	var s := 0.0
	for i in n:
		while s < total and (Defences._at(pts, cum, s) - pts[0]).dot(u) < SHIFT_BIN * float(i):
			s += 10.0
		ss.append(minf(s, total))
		at.append(Defences._at(pts, cum, s))
		nm.append(Defences._normal(pts, cum, s, line["front"]))
	return {"o": pts[0], "u": u, "s": ss, "at": at, "nm": nm, "total": total}


## Where q is by the line: (its arc length, m off it to the front).
static func locate(ch: Dictionary, q: Vector2) -> Vector2:
	var at: PackedVector2Array = ch["at"]
	var i := clampi(int((q - (ch["o"] as Vector2)).dot(ch["u"]) / SHIFT_BIN), 0, at.size() - 1)
	var nm: Vector2 = ch["nm"][i]
	var d := q - at[i]
	var along := d.dot(Vector2(-nm.y, nm.x))
	if signf(Vector2(-nm.y, nm.x).dot(ch["u"])) < 0.0:
		along = -along
	# (the front's bent: where it stands off it, the line's square to it a little further along: once more from there)
	i = clampi(i + int(along / SHIFT_BIN), 0, at.size() - 1)
	nm = ch["nm"][i]
	d = q - at[i]
	along = d.dot(Vector2(-nm.y, nm.x)) * (1.0 if Vector2(-nm.y, nm.x).dot(ch["u"]) >= 0.0 else -1.0)
	return Vector2(clampf(float(ch["s"][i]) + along, 0.0, float(ch["total"])), d.dot(nm))


## Living BETA (not Laser-class) within r m of p, and how many of those are across the line there (on our side of it,
## `nm` its front normal, `line_p` a point on it): [near, across].
static func threat_at(p: Vector3, nm: Vector2, line_p: Vector2, r: float) -> Array:
	var sw = Game.swarm
	if sw == null or not is_instance_valid(sw):
		return [0, 0]
	var near := 0
	var across := 0
	var r2 := r * r
	for c in sw._active:
		if not Swarm.balive(c) or Swarm.bkind(c) == "laser":
			continue
		var q: Vector3 = Swarm.bpos(c)
		var d2 := (q.x - p.x) * (q.x - p.x) + (q.z - p.z) * (q.z - p.z)
		if d2 < r2:
			near += 1
			if (Vector2(q.x, q.z) - line_p).dot(nm) < -10.0:
				across += 1
	return [near, across]


# --- THE LINE AUDIT (Story feeds it while a defended wait has its posts out) ---
static var _au := {}


static func audit_reset() -> void:
	_au = {"t": 0.0, "on": 0.0, "orbit": 0.0, "holds": 0, "breach": 0, "steps": 0}


## step s of a defended wait with posts out: how many AI pilots were on their posts, how many off them flying at speed
## (circling) with nothing to fight.
static func audit_sample(step: float, on: int, circling: int, total: int) -> void:
	if _au.is_empty():
		audit_reset()
	if total <= 0:
		return
	_au["t"] = float(_au["t"]) + step
	_au["on"] = float(_au["on"]) + step * float(on) / float(total)
	_au["orbit"] = float(_au["orbit"]) + step * float(circling) / float(total)


static func audit_note(k: String) -> void:
	if _au.is_empty():
		audit_reset()
	_au[k] = int(_au.get(k, 0)) + 1


## "" when no defended wait happened. FAIL: the wing spent over a quarter of the wait circling off its posts at speed
## (the old wait: 81 % on the Developer's seed); on its posts is reported (walking back from a supply, stepping out
## to a target in reach: neither is circling).
static func report() -> String:
	if _au.is_empty() or float(_au["t"]) <= 0.0:
		return ""
	var t := float(_au["t"])
	var on := float(_au["on"]) / t
	var orb := float(_au["orbit"]) / t
	var ok := orb <= 0.25
	return "LINE AUDIT %s: %d defended wait(s) at the line, %.0f s with the posts out; the AI wing on its posts %.0f%% of it, circling off them %.0f%% (limit: 25%% circling); %d steps back from a breach, %d breaches given up" % [
		"PASS" if ok else "FAIL", int(_au["holds"]), t, on * 100.0, orb * 100.0, int(_au["steps"]), int(_au["breach"])]
