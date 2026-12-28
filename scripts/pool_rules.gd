class_name PoolRules
extends RefCounted
## 8-ball at the rec-room pool table: the rules, the ball physics and the bot (pure data, static).
## The lounge side (seats, the net, records): scripts/pool_game.gd; the table view: scripts/pool_table.gd.
##
## PHYSICS: a fixed timestep (1/120 s, sub-stepped when a ball would move over 0.7 R in a step),
## circle-circle collisions with restitution (equal masses: the impulse along the normal), six
## cushion segments (their ends are the pocket jaws: a closest-point test rounds them), pocket
## capture (inside a pocket's radius, or past the cushion line: only a mouth lets a ball there),
## rolling friction (a constant deceleration plus a little drag), a stop speed. Inputs are integers
## (the angle in 1/10000 rad, the power 0-1000, the spin -100..100, the ball-in-hand spot in 1/64
## units) and every ball comes to rest snapped to 1/64 unit: the same shot from the same state gives
## the same result bit for bit on every machine running this build. So the net sends only the shot
## and a checksum of the result (checksum()): every machine replays it (apply_shot) and a mismatch
## asks the host for its state.
##
## RULES (simple 8-ball): the break from the kitchen (ball in hand behind the head string); the
## table stays open after the break; the first legal pot after it gives the shooter's team that
## group (solids 1-7 / stripes 9-15; both down: the first one in). Fouls: a scratch (the cue ball
## pocketed), no ball hit, the wrong ball first (an opponent's ball, the 8 while your group is
## still up or the table is open; your group cleared: the 8 first). A foul gives the other team
## ball in hand anywhere. Pot one of yours (any object ball on the break / an open table) without
## a foul and you shoot again. The 8: potted on the break it's spotted again; potted legally after
## your group is cleared you win; potted early, or on a foul, you lose. 2v2: the teams alternate
## and each team's two shooters take turns (seats 0/2 are team A, 1/3 team B).

const W := 288.0
const H := 144.0
const R := 4.0
const DT := 1.0 / 120.0
const V_MAX := 640.0  # the cue ball at full power (units / s)
const FRICTION := 150.0  # rolling deceleration (units / s^2)
const DRAG := 0.35  # and a little speed-proportional drag (1 / s)
const STOP := 3.0
const E_BALL := 0.94
const E_RAIL := 0.78
const SPIN_K := 0.55
const Q := 64.0  # positions snap to 1/Q unit at rest
const MAX_T := 20.0  # a shot never runs longer (a guard)
const MAX_SHOTS := 400  # a game never runs longer (a guard: the team with fewer balls left wins)
const KITCHEN := W * 0.25
const FOOT := Vector2(W * 0.75, H * 0.5)
const POCKETS := [Vector2(-3, -3), Vector2(W * 0.5, -6), Vector2(W + 3, -3), Vector2(-3, H + 3), Vector2(W * 0.5, H + 6), Vector2(W + 3, H + 3)]
const POCKET_R := [8.0, 7.0, 8.0, 8.0, 7.0, 8.0]
const CORNER_MOUTH := 11.0
const SIDE_MOUTH := 8.5
## The cushion noses: [a, b] (the baked art, tools/pool_bake.py, draws the same).
const SEGS := [
	[Vector2(CORNER_MOUTH, 0), Vector2(W * 0.5 - SIDE_MOUTH, 0)], [Vector2(W * 0.5 + SIDE_MOUTH, 0), Vector2(W - CORNER_MOUTH, 0)],
	[Vector2(CORNER_MOUTH, H), Vector2(W * 0.5 - SIDE_MOUTH, H)], [Vector2(W * 0.5 + SIDE_MOUTH, H), Vector2(W - CORNER_MOUTH, H)],
	[Vector2(0, CORNER_MOUTH), Vector2(0, H - CORNER_MOUTH)], [Vector2(W, CORNER_MOUTH), Vector2(W, H - CORNER_MOUTH)],
]
const OFF := Vector2(-999, -999)  # a pocketed ball in the playback frames


static func group_of(ball: int) -> String:
	return "solid" if ball >= 1 and ball <= 7 else ("stripe" if ball >= 9 and ball <= 15 else "")


static func team_of(seat: int) -> int:
	return seat % 2


# --- a new game ---

## seats: 2 (1v1) or 4 (2v2) names. The rack comes from the seed.
static func new_game(names: Array, rack_seed: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = rack_seed
	var g := {"seed": rack_seed, "names": names.duplicate(), "seats": names.size(), "bx": [], "by": [], "in": [],
		"groups": ["", ""], "turn": 0, "shooter": 0, "next": [0, 1], "bih": true, "kitchen": true, "broken": false,
		"seq": 0, "n": 0, "over": false, "winner": -1, "why": "", "last": {}, "fouls": [0, 0]}
	for i in 16:
		g["bx"].append(0.0)
		g["by"].append(0.0)
		g["in"].append(false)
	# The rack: the 8 in the middle of the third row, a solid and a stripe in the back corners.
	var rest: Array = [1, 2, 3, 4, 5, 6, 7, 9, 10, 11, 12, 13, 14, 15]
	var corner_s := rest[rng.randi() % 7] as int
	var corner_t := rest[7 + rng.randi() % 7] as int
	rest.erase(corner_s)
	rest.erase(corner_t)
	for i in range(rest.size() - 1, 0, -1):  # (a seeded shuffle: Array.shuffle uses the global RNG)
		var j := rng.randi() % (i + 1)
		var t = rest[i]
		rest[i] = rest[j]
		rest[j] = t
	var order: Array = []
	var k := 0
	for idx in 15:
		if idx == 4:
			order.append(8)
		elif idx == 10:
			order.append(corner_s if rng.randi() % 2 == 0 else corner_t)
		elif idx == 14:
			order.append(corner_t if order[10] == corner_s else corner_s)
		else:
			order.append(rest[k])
			k += 1
	var dx := 2.0 * R * 0.8661 + 0.05
	var dy := 2.0 * R + 0.05
	var idx2 := 0
	for row in 5:
		for c in row + 1:
			var b: int = order[idx2]
			g["bx"][b] = _q(FOOT.x + row * dx)
			g["by"][b] = _q(FOOT.y + (c - row * 0.5) * dy)
			idx2 += 1
	g["bx"][0] = _q(W * 0.2)
	g["by"][0] = _q(H * 0.5)
	return g


static func _q(v: float) -> float:
	return roundf(v * Q) / Q


static func is_2v2(g: Dictionary) -> bool:
	return int(g["seats"]) == 4


static func on_table(g: Dictionary, b: int) -> bool:
	return not bool(g["in"][b])


static func pos(g: Dictionary, b: int) -> Vector2:
	return Vector2(float(g["bx"][b]), float(g["by"][b]))


static func left_in_group(g: Dictionary, grp: String) -> int:
	var n := 0
	for b in range(1, 16):
		if group_of(b) == grp and on_table(g, b):
			n += 1
	return n


## The balls the shooter's team may hit first ([] = any but the 8: an open table).
static func targets(g: Dictionary) -> Array:
	var grp := String(g["groups"][int(g["turn"])])
	var out: Array = []
	if grp == "":
		for b in range(1, 16):
			if b != 8 and on_table(g, b):
				out.append(b)
		if out.is_empty():
			out.append(8)
		return out
	if left_in_group(g, grp) == 0:
		return [8]
	for b in range(1, 16):
		if group_of(b) == grp and on_table(g, b):
			out.append(b)
	return out


## A ball-in-hand spot: on the felt, clear of every ball, behind the head string for the break.
static func valid_spot(g: Dictionary, p: Vector2) -> bool:
	if p.x < R or p.x > W - R or p.y < R or p.y > H - R:
		return false
	if bool(g["kitchen"]) and p.x > KITCHEN:
		return false
	for b in range(1, 16):
		if on_table(g, b) and pos(g, b).distance_to(p) < 2.0 * R + 0.1:
			return false
	return true


static func is_legal_shot(g: Dictionary, shot: Dictionary) -> bool:
	if g.is_empty() or bool(g["over"]):
		return false
	var p := int(shot.get("p", -1))
	if p < 1 or p > 1000 or absi(int(shot.get("s", 0))) > 100:
		return false
	if bool(g["bih"]):
		if not shot.has("cx") or not shot.has("cy"):
			return false
		return valid_spot(g, Vector2(int(shot["cx"]) / Q, int(shot["cy"]) / Q))
	return true


## Make a shot (integers) from floats: the view's and the bot's.
static func make_shot(angle: float, power: float, spin: float, spot := Vector2.INF) -> Dictionary:
	var a := wrapf(angle, 0.0, TAU)
	var s := {"a": int(roundf(a * 10000.0)), "p": clampi(int(roundf(power * 1000.0)), 1, 1000), "s": clampi(int(roundf(spin * 100.0)), -100, 100)}
	if spot != Vector2.INF:
		s["cx"] = int(roundf(spot.x * Q))
		s["cy"] = int(roundf(spot.y * Q))
	return s


# --- the checksum (the net compares it after every replayed shot) ---

static func checksum(g: Dictionary) -> int:
	var parts := PackedStringArray()
	for i in 16:
		parts.append("%d,%d,%d" % [int(roundf(float(g["bx"][i]) * Q)), int(roundf(float(g["by"][i]) * Q)), 1 if g["in"][i] else 0])
	parts.append("%s/%s/%d/%d/%s/%s/%s/%d/%s/%d" % [g["groups"][0], g["groups"][1], int(g["turn"]), int(g["shooter"]), g["bih"], g["kitchen"], g["broken"], int(g["seq"]), g["over"], int(g["winner"])])
	return "|".join(parts).hash()


# --- the shot: the physics, then the rules ---

## Runs the shot on g (the rules too) and returns the playback: {"frames": PackedVector2Array (16 per
## frame, 60 fps; OFF once pocketed), "events": [[frame, kind, a, b, speed]] (kind: "cue", "ball",
## "rail", "pocket"), "summary": the rules' verdict (also g["last"])}. {} if the shot isn't legal.
static func apply_shot(g: Dictionary, shot: Dictionary) -> Dictionary:
	if not is_legal_shot(g, shot):
		return {}
	var px := PackedFloat64Array()
	var py := PackedFloat64Array()
	var vx := PackedFloat64Array()
	var vy := PackedFloat64Array()
	var live := PackedByteArray()
	px.resize(16); py.resize(16); vx.resize(16); vy.resize(16); live.resize(16)
	var was_bih := bool(g["bih"])
	if was_bih:
		g["bx"][0] = int(shot["cx"]) / Q
		g["by"][0] = int(shot["cy"]) / Q
		g["in"][0] = false
	for i in 16:
		px[i] = float(g["bx"][i])
		py[i] = float(g["by"][i])
		live[i] = 0 if g["in"][i] else 1
	var ang := int(shot["a"]) / 10000.0
	var dir := Vector2(cos(ang), sin(ang))
	var speed := V_MAX * int(shot["p"]) / 1000.0
	vx[0] = dir.x * speed
	vy[0] = dir.y * speed
	var spin := int(shot.get("s", 0)) / 100.0
	var frames := PackedVector2Array()
	var events: Array = [[0, "cue", 0, -1, speed]]
	var first := -1
	var potted: Array = []
	var pockets_of := {}
	var steps := 0
	var moving := true
	var two_r := 2.0 * R
	var two_r2 := two_r * two_r
	_frame(frames, px, py, live)
	while moving and steps * DT < MAX_T:
		steps += 1
		var vmax := 0.0
		for i in 16:
			if live[i] == 1:
				vmax = maxf(vmax, absf(vx[i]) + absf(vy[i]))
		var sub := maxi(1, ceili(vmax * DT / (R * 0.7)))
		var h := DT / sub
		for _s in sub:
			# Move (and roll to a stop).
			for i in 16:
				if live[i] == 0 or (vx[i] == 0.0 and vy[i] == 0.0):
					continue
				var sp := sqrt(vx[i] * vx[i] + vy[i] * vy[i])
				var ns := maxf(sp - FRICTION * h, 0.0) * (1.0 - DRAG * h)
				if ns < STOP:
					vx[i] = 0.0
					vy[i] = 0.0
				else:
					vx[i] *= ns / sp
					vy[i] *= ns / sp
				px[i] += vx[i] * h
				py[i] += vy[i] * h
			# Ball on ball.
			for i in 16:
				if live[i] == 0:
					continue
				for j in range(i + 1, 16):
					if live[j] == 0:
						continue
					if vx[i] == 0.0 and vy[i] == 0.0 and vx[j] == 0.0 and vy[j] == 0.0:
						continue
					var dx := px[j] - px[i]
					var dy := py[j] - py[i]
					var d2 := dx * dx + dy * dy
					if d2 >= two_r2 or d2 == 0.0:
						continue
					var d := sqrt(d2)
					var nx := dx / d
					var ny := dy / d
					var vrel := (vx[i] - vx[j]) * nx + (vy[i] - vy[j]) * ny
					if vrel > 0.0:
						var imp := (1.0 + E_BALL) * 0.5 * vrel
						vx[i] -= imp * nx
						vy[i] -= imp * ny
						vx[j] += imp * nx
						vy[j] += imp * ny
						events.append([frames.size() / 16, "ball", i, j, vrel])
						if i == 0 and first < 0:
							first = j
							if spin != 0.0:  # follow (+) rolls on through, draw (-) screws back
								vx[0] += dir.x * spin * SPIN_K * vrel
								vy[0] += dir.y * spin * SPIN_K * vrel
					var push := (two_r - d) * 0.5
					px[i] -= nx * push
					py[i] -= ny * push
					px[j] += nx * push
					py[j] += ny * push
			# Cushions and pockets.
			for i in 16:
				if live[i] == 0:
					continue
				var p := Vector2(px[i], py[i])
				if vx[i] != 0.0 or vy[i] != 0.0:
					for seg in SEGS:
						var a: Vector2 = seg[0]
						var b: Vector2 = seg[1]
						var ab := b - a
						var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
						var c := a + ab * t
						var off := p - c
						var dl := off.length()
						if dl < R and dl > 0.0:
							var n := off / dl
							var vn := vx[i] * n.x + vy[i] * n.y
							if vn < 0.0:
								var tx := vx[i] - vn * n.x
								var ty := vy[i] - vn * n.y
								vx[i] = tx * 0.97 - vn * E_RAIL * n.x
								vy[i] = ty * 0.97 - vn * E_RAIL * n.y
								events.append([frames.size() / 16, "rail", i, -1, -vn])
							p = c + n * R
							px[i] = p.x
							py[i] = p.y
				var k := _pocket_at(p)
				if k >= 0:
					events.append([frames.size() / 16, "pocket", i, k, sqrt(vx[i] * vx[i] + vy[i] * vy[i])])
					live[i] = 0
					vx[i] = 0.0
					vy[i] = 0.0
					potted.append(i)
					pockets_of[i] = k
		if steps % 2 == 0:
			_frame(frames, px, py, live)
		moving = false
		for i in 16:
			if live[i] == 1 and (vx[i] != 0.0 or vy[i] != 0.0):
				moving = true
				break
	for i in 16:
		g["in"][i] = live[i] == 0
		if live[i] == 1:
			g["bx"][i] = _q(px[i])
			g["by"][i] = _q(py[i])
	_frame(frames, px, py, live)
	var summary := _rules(g, first, potted, pockets_of)
	return {"frames": frames, "events": events, "summary": summary, "steps": steps}


static func _frame(frames: PackedVector2Array, px: PackedFloat64Array, py: PackedFloat64Array, live: PackedByteArray) -> void:
	for i in 16:
		frames.append(Vector2(px[i], py[i]) if live[i] == 1 else OFF)


static func _pocket_at(p: Vector2) -> int:
	var outside := p.x < -2.0 or p.x > W + 2.0 or p.y < -2.0 or p.y > H + 2.0
	var best := -1
	var bd := INF
	for k in 6:
		var d := p.distance_to(POCKETS[k])
		if d < bd:
			bd = d
			best = k
	if bd < float(POCKET_R[best]) or outside:
		return best
	return -1


## The rules after the balls stop. Mutates g; returns the verdict.
static func _rules(g: Dictionary, first: int, potted: Array, pockets_of: Dictionary) -> Dictionary:
	var team := int(g["turn"])
	var shooter := int(g["shooter"])
	var grp := String(g["groups"][team])
	var breaking := not bool(g["broken"])
	var fouls: Array = []
	var cleared_before := grp != "" and _left_before(g, grp, potted) == 0
	if first < 0:
		fouls.append("no ball hit")
	elif not breaking:
		if grp == "":
			if first == 8:
				fouls.append("the 8 first on an open table")
		elif cleared_before:
			if first != 8:
				fouls.append("not the 8 first")
		elif group_of(first) != grp:
			fouls.append("the wrong ball first" if first != 8 else "the 8 first")
	var scratch := 0 in potted
	if scratch:
		fouls.append("scratch")
	var objs: Array = potted.filter(func(b): return b != 0)
	var verdict := {"team": team, "shooter": shooter, "first": first, "potted": objs, "fouls": fouls, "scratch": scratch, "cont": false, "assigned": "", "spotted8": false, "break": breaking}
	g["broken"] = true
	g["bih"] = false
	g["kitchen"] = false
	if 8 in objs:
		if breaking:
			g["in"][8] = false
			var sp := _free_spot(g, FOOT)
			g["bx"][8] = sp.x
			g["by"][8] = sp.y
			verdict["spotted8"] = true
			objs.erase(8)
		else:
			g["over"] = true
			if fouls.is_empty() and cleared_before:
				g["winner"] = team
				g["why"] = "potted the 8"
			else:
				g["winner"] = 1 - team
				g["why"] = "the 8 on a foul (%s)" % ", ".join(fouls) if not fouls.is_empty() else "the 8 potted early"
	if not bool(g["over"]):
		# Groups: the first legal pot after the break.
		if grp == "" and not breaking and fouls.is_empty():
			for b in objs:
				var gb := group_of(b)
				if gb != "":
					g["groups"][team] = gb
					g["groups"][1 - team] = "stripe" if gb == "solid" else "solid"
					grp = gb
					verdict["assigned"] = gb
					break
		var mine := false
		for b in objs:
			if breaking or grp == "" or group_of(b) == grp:
				mine = true
		if fouls.is_empty() and mine:
			verdict["cont"] = true
		else:
			if not fouls.is_empty():
				g["fouls"][team] = int(g["fouls"][team]) + 1
				g["bih"] = true
			_pass_turn(g)
		if scratch:
			g["in"][0] = true
			var sp2 := _free_spot(g, Vector2(W * 0.2, H * 0.5))
			g["bx"][0] = sp2.x  # (a suggestion: the next shooter places it)
			g["by"][0] = sp2.y
	g["seq"] = int(g["seq"]) + 1
	g["n"] = int(g["n"]) + 1
	if not bool(g["over"]) and int(g["n"]) >= MAX_SHOTS:
		g["over"] = true
		var l0 := left_in_group(g, String(g["groups"][0])) if String(g["groups"][0]) != "" else 7
		var l1 := left_in_group(g, String(g["groups"][1])) if String(g["groups"][1]) != "" else 7
		g["winner"] = 0 if l0 <= l1 else 1
		g["why"] = "the shot limit (fewer balls left)"
	g["last"] = verdict
	return verdict


## Balls of grp on the table before this shot (they're marked pocketed already).
static func _left_before(g: Dictionary, grp: String, potted: Array) -> int:
	var n := left_in_group(g, grp)
	for b in potted:
		if group_of(b) == grp:
			n += 1
	return n


static func _pass_turn(g: Dictionary) -> void:
	var team := int(g["turn"])
	if is_2v2(g):
		g["next"][team] = team + 2 if int(g["shooter"]) == team else team  # (the teammate shoots next time)
	g["turn"] = 1 - team
	g["shooter"] = int(g["next"][1 - team])


static func _free_spot(g: Dictionary, want: Vector2) -> Vector2:
	var p := want
	for k in 60:
		var ok := true
		for b in 16:
			if on_table(g, b) and pos(g, b).distance_to(p) < 2.0 * R + 0.2:
				ok = false
				break
		if ok:
			return Vector2(_q(p.x), _q(p.y))
		p = want + Vector2((k % 6) * 2.2 * R * (1 if k % 2 == 0 else -1) * 0.5, (k / 6) * 2.2 * R * (1 if k % 4 < 2 else -1))
		p.x = clampf(p.x, R, W - R)
		p.y = clampf(p.y, R, H - R)
	return Vector2(_q(want.x), _q(want.y))


## Forfeit (a fold, the table left): the other team wins.
static func forfeit(g: Dictionary, team: int, why := "folded") -> void:
	g["over"] = true
	g["winner"] = 1 - team
	g["why"] = why
	g["seq"] = int(g["seq"]) + 1


# --- aiming help (the ghost line; the bot) ---

## Where a ball from `from` along `dir` first touches something: {"t": distance, "ball": id (or -1:
## a cushion, -2: out through a mouth into a pocket), "at": the moving ball's centre there, "n": the
## surface normal}. The cushions are the same segments (and rounded jaws) the physics uses.
static func ray(g: Dictionary, from: Vector2, dir: Vector2, skip := 0) -> Dictionary:
	var best := INF
	var hit := -2
	var nrm := Vector2.ZERO
	for b in range(16):
		if b == skip or not on_table(g, b):
			continue
		var t := _ray_circle(from, dir, pos(g, b), 2.0 * R)
		if t < best:
			best = t
			hit = b
			nrm = (from + dir * t - pos(g, b)).normalized()
	var mid := Vector2(W * 0.5, H * 0.5)
	for seg in SEGS:
		var a: Vector2 = seg[0]
		var b2: Vector2 = seg[1]
		var ab := b2 - a
		var n := Vector2(-ab.y, ab.x).normalized()
		if n.dot(mid - a) < 0.0:
			n = -n
		var den := dir.dot(n)
		if den < -0.00001:
			var t := ((a + n * R) - from).dot(n) / den
			if t >= 0.0 and t < best:
				var u := (from + dir * t - a).dot(ab) / ab.length_squared()
				if u >= 0.0 and u <= 1.0:
					best = t
					hit = -1
					nrm = n
		for e in [a, b2]:
			var te := _ray_circle(from, dir, e, R)
			if te < best:
				best = te
				hit = -1
				nrm = (from + dir * te - (e as Vector2)).normalized()
	if hit == -2:  # out through a mouth, past the cushion line
		var tw := INF
		if dir.x > 0.0001:
			tw = minf(tw, (W + 6.0 - from.x) / dir.x)
		elif dir.x < -0.0001:
			tw = minf(tw, (-6.0 - from.x) / dir.x)
		if dir.y > 0.0001:
			tw = minf(tw, (H + 6.0 - from.y) / dir.y)
		elif dir.y < -0.0001:
			tw = minf(tw, (-6.0 - from.y) / dir.y)
		best = maxf(tw, 0.0)
	return {"t": best, "ball": hit, "at": from + dir * best, "n": nrm}


static func _ray_circle(from: Vector2, dir: Vector2, c: Vector2, rad: float) -> float:
	var m := from - c
	var bq := m.dot(dir)
	var cc := m.length_squared() - rad * rad
	if cc > 0.0 and bq > 0.0:
		return INF
	var disc := bq * bq - cc
	if disc < 0.0:
		return INF
	var t := -bq - sqrt(disc)
	return t if t >= 0.0 else (INF if cc > 0.0 else 0.0)


## The first ball the cue ball meets along `a` (straight, or off one cushion): {ball, kick, len}.
static func first_contact(g: Dictionary, from: Vector2, a: float) -> Dictionary:
	var d := Vector2.from_angle(a)
	var r1 := ray(g, from, d)
	if int(r1["ball"]) >= 0:
		return {"ball": int(r1["ball"]), "kick": false, "len": float(r1["t"])}
	if int(r1["ball"]) == -2:
		return {"ball": -1, "kick": false, "len": float(r1["t"])}
	var n: Vector2 = r1["n"]
	var d2 := d - 2.0 * d.dot(n) * n
	var r2 := ray(g, Vector2(r1["at"]) + n * 0.01, d2)
	return {"ball": int(r2["ball"]), "kick": true, "len": float(r1["t"]) + float(r2["t"])}


static func _path_clear(g: Dictionary, a: Vector2, b: Vector2, skip: Array, clearance: float) -> bool:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 < 0.001:
		return true
	for i in 16:
		if i in skip or not on_table(g, i):
			continue
		var p := pos(g, i)
		var t := clampf((p - a).dot(ab) / l2, 0.0, 1.0)
		if (a + ab * t).distance_to(p) < clearance:
			return false
	return true


## The mouth point a ball is aimed at for pocket k.
static func pocket_aim(k: int) -> Vector2:
	var p: Vector2 = POCKETS[k]
	return Vector2(clampf(p.x, 1.5, W - 1.5), clampf(p.y, 1.5, H - 1.5)) if k in [0, 2, 3, 5] else Vector2(p.x, clampf(p.y, -1.0, H + 1.0))


## The bot's shot. skill 0..1 (aim noise), power_bias (a hothead hits harder). Returns a shot.
static func bot_shot(g: Dictionary, skill: float, power_bias: float, rng: RandomNumberGenerator) -> Dictionary:
	var sigma := lerpf(0.03, 0.003, clampf(skill, 0.0, 1.0))
	if not bool(g["broken"]):
		var spot := Vector2(W * 0.2, H * 0.5 + rng.randf_range(-18.0, 18.0))
		var apex := FOOT
		var a := (apex - spot).angle() + rng.randfn(0.0, 0.01 + sigma * 0.3)
		return make_shot(a, clampf(rng.randf_range(0.86, 1.0) * power_bias, 0.7, 1.0), 0.0, spot)
	var bih := bool(g["bih"])
	var best := {}
	var cue := pos(g, 0)
	for t in targets(g):
		var tp := pos(g, t)
		for k in 6:
			var pk := pocket_aim(k)
			var d2 := pk - tp
			if d2.length() < 0.5:
				continue
			var n2 := d2.normalized()
			if k == 1 or k == 4:  # side pockets refuse shallow angles
				if absf(n2.y) < 0.55:
					continue
			if not _path_clear(g, tp, pk, [0, t], 2.0 * R - 0.3):
				continue
			var r2 := ray(g, tp, n2, t)  # (no cushion in the object ball's way: a ball in the jaws only goes one way)
			if int(r2["ball"]) == -1 and float(r2["t"]) < d2.length() - 6.0:
				continue
			var ghost := tp - n2 * 2.0 * R
			var c := cue
			if bih:  # put the cue ball behind the ghost ball for a straight shot
				var found := false
				for dist in [34.0, 50.0, 24.0, 70.0, 16.0]:
					var cand: Vector2 = ghost - n2 * float(dist)
					if valid_spot(g, cand) and _path_clear(g, cand, ghost, [0, t], 2.0 * R - 0.3):
						c = cand
						found = true
						break
				if not found:
					continue
			var d1 := ghost - c
			if d1.length() < 0.5:
				continue
			var cosc := d1.normalized().dot(n2)
			if cosc < 0.25:
				continue
			if not _path_clear(g, c, ghost, [0, t], 2.0 * R - 0.3):
				continue
			var r1 := ray(g, c, d1.normalized())  # (the cue ball really gets there: no cushion jaw first)
			if int(r1["ball"]) != t or absf(float(r1["t"]) - d1.length()) > 1.5:
				continue
			var score := cosc * cosc / (1.0 + (d1.length() + d2.length() * 1.5) / 220.0)
			if score > float(best.get("score", -1.0)):
				# The speed to carry the object ball to the pocket (plus a margin), back through the cut.
				var vt := launch_speed(d2.length(), 45.0)
				var vc := vt / maxf(cosc * (1.0 + E_BALL) * 0.5, 0.2)
				var v0 := launch_speed(d1.length(), vc)
				best = {"score": score, "a": d1.angle(), "p": v0 / V_MAX, "cut": acos(clampf(cosc, -1.0, 1.0)), "spot": c}
	if best.is_empty():
		# A safety: a legal first contact (straight, else a kick off one cushion), searched around the
		# clock: the shortest wins. Nothing at all: the nearest legal ball, firmly.
		var c2 := cue
		if bih:
			c2 = _free_spot(g, Vector2(W * 0.2, H * 0.5))
		var legal := targets(g)
		var best_a := INF
		var best_len := INF
		var best_kick := false
		for i in 180:
			var a3 := TAU * i / 180.0
			var fc := first_contact(g, c2, a3)
			if int(fc["ball"]) in legal:
				var cost := float(fc["len"]) * (1.6 if fc["kick"] else 1.0)
				if cost < best_len:
					best_len = cost
					best_a = a3
					best_kick = fc["kick"]
		if best_a == INF:
			var near := -1
			var bd := INF
			for t in legal:
				if pos(g, t).distance_to(c2) < bd:
					bd = pos(g, t).distance_to(c2)
					near = t
			best_a = (pos(g, near) - c2).angle() if near >= 0 else rng.randf() * TAU
			best_len = 200.0
		var pw := clampf(launch_speed(best_len, 90.0 if best_kick else 60.0) / V_MAX * power_bias, 0.15, 1.0)
		return make_shot(best_a + rng.randfn(0.0, sigma * 0.5), pw, 0.0, c2 if bih else Vector2.INF)
	var spin := 0.0
	if float(best["cut"]) < 0.2:
		spin = -0.35  # a straight shot: a little draw keeps the cue ball out of the pocket
	var p := clampf(float(best["p"]) * power_bias * (1.0 + rng.randfn(0.0, 0.1 * (1.0 - skill))), 0.12, 1.0)
	return make_shot(float(best["a"]) + rng.randfn(0.0, sigma), p, spin, best["spot"] if bih else Vector2.INF)


## The speed a ball needs to roll `dist` and still have `v_end` left (the same friction and drag as
## the simulation, run backwards).
static func launch_speed(dist: float, v_end: float) -> float:
	var v := maxf(v_end, STOP)
	var d := 0.0
	var guard := 0
	while d < dist and guard < 4000:
		guard += 1
		v = v / (1.0 - DRAG * DT) + FRICTION * DT
		d += v * DT
	return v


## The state a view needs at rest: [[x, y, in], ...] for the 16 balls.
static func balls_view(g: Dictionary) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 16:
		out.append(OFF if g["in"][i] else pos(g, i))
	return out
