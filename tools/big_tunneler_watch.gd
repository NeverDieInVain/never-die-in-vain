extends Node
## THE TUNNELER's forced checks, one go (tools/big_tunneler_test.gd): #100 comes up under the pilot, #101 is half size, #102 twice,
## #200 sleeps until someone's near. Prints TUNCHECK lines, PASS or FAIL each.

var m
var t := 0.0
var step := 0
var w := {}
var hp0 := {}
var hit_t := -1.0
var top := 0.0
var bump := {}
var bad := 0
var other := 0  # (asleep BETA of the scene's own: an empty scene has one)


func say(ok: bool, what: String) -> void:
	bad += 0 if ok else 1
	print("TUNCHECK %s %s" % ["PASS" if ok else "FAIL", what])


func hp_sum() -> float:
	var s := 0.0
	for k in m.player.parts:
		s += float(m.player.parts[k])
	return s


## [living, awake (Scan), of no nest and asleep, kills on the HUD, kills on the score]
func counts() -> Array:
	var sw = Game.swarm
	var living := 0
	var held := 0
	for c in sw.creatures:
		if Swarm.balive(c):
			living += 1
			held += 1 if sw.blobs[Swarm.bblob(c)].get("asleep", false) else 0
	var st := 0
	for s in Game.stats:
		st += int(Game.stats[s].get("kills", 0))
	return [living, Scan.awake_count(sw), held, m.kills, st]


func _process(dt: float) -> void:
	if m == null:
		var c = get_tree().current_scene
		if c != null and "mission_t" in c and c.get("player") != null and c.mission_t > 0.6:
			m = c
		return
	t += dt
	for c in BigCreature.all:
		if is_instance_valid(c) and c is BigTunneler:
			w[c.net_id] = c
	var p = m.player
	match step:
		0:
			if not (w.has(100) and w.has(101) and w.has(102)):
				if t > 10.0:
					say(false, "three tunnelers made: %s" % [w.keys()])
					get_tree().quit(1)
				return
			say(true, "three at once: #100, #101 size %.1f, #102 size %.1f" % [w[101].size, w[102].size])
			other = int(counts()[2]) - w[100]._left - w[101]._left - w[102]._left
			print("TUNCHECK (%d of the scene's own asleep) start [living, awake, held, hud kills, score] %s" % [other, counts()])
			BetaBig.spawn(m, "my_worm", Vector3(p.pos.x, 0, p.pos.z - 2500.0), NAN, 200, 300.0)
			hp0["p"] = hp_sum()
			var n: int = Game.swarm.vaporise(w[100].pos, 200.0)
			say(n == 0, "a bomb on the hole with the BETA inside: %d of them taken" % n)
			var near: Array = Game.swarm.near(w[100].pos, 200.0)
			say(near.is_empty(), "near the hole: %d on the sensors' list" % near.size())
			step = 1
		1:  # it comes up under the pilot
			top = maxf(top, p.pos.y - Terrain.height(p.pos.x, p.pos.z))
			if hit_t < 0.0 and hp_sum() < hp0["p"]:
				hit_t = t
			if hit_t >= 0.0 and t > hit_t + 1.0:
				say(top > 3.0, "over the hole: hp %.0f -> %.0f, thrown %.1f m up, %.0f m from the hole a second on" % [hp0["p"], hp_sum(), top, p.pos.distance_to(w[100].pos)])
				step = 2
			elif t > 25.0:
				say(false, "over the hole: nothing happened (top %.1f)" % top)
				step = 2
		2:  # hits, once they're open
			p.invuln = true
			if w[101].phase == BigTunneler.OPEN and w[102].phase == BigTunneler.OPEN and w[101]._t > 1.5 and w[102]._t > 1.5 or t > 45.0:
				for id in [101, 102]:
					var b = w[id]
					var r := 0.0
					for q in b.parts():
						r = maxf(r, float(q[1]))
					say(b.phase == BigTunneler.OPEN, "#%d open, %d spheres, the thickest %.1f m, its head %.0f m from the hole, %d left in it" % [id, b.parts().size(), r, (b.pos as Vector3).distance_to(b._ahead(BigTunneler.LAID[3].x)), b._left])
				for part in ["hide", "mouth"]:
					var b = w[101]
					var at := Vector3.INF
					for q in b.parts():
						if String(q[3]) == part:
							at = q[0]
					var line := PackedVector3Array([at + Vector3.UP, at, at + Vector3.DOWN])
					var h: Dictionary = b.sword_test(line, line)
					var was: float = b.hp
					var word := String(b.sword_hit(h, Vector3.RIGHT, 100.0, p)) if not h.is_empty() else "-"
					say(not h.is_empty() and b.hp < was, "a blade in #101's %s: meets %s, 100 -> %.0f, \"%s\"" % [part, h.get("part", "nothing"), was - b.hp, word])
				var was2: float = w[102].hp
				var was1: float = w[101].hp
				BigCreature.splash_all(w[102]._ahead(20.0) + Vector3.UP * 5.0, 15.0, 100.0)
				say(w[102].hp < was2 and w[101].hp == was1, "a blast at #102: %.0f off it, %.0f off #101" % [was2 - w[102].hp, was1 - w[101].hp])
				w[101].hp = 1.0e6  # (kept up for the bump)
				w[101].hp_max = 1.0e6
				step = 3
		3:  # walk into its side
			var b = w[101]
			if bump.is_empty():
				var side := Vector3(cos(b.yaw), 0.0, -sin(b.yaw))
				var from: Vector3 = b._ahead(20.0) + side * 22.0
				p.pos = Vector3(from.x, Terrain.height(from.x, from.z), from.z)
				p.vel = Vector3.ZERO
				p.yaw = atan2(side.x, side.z)
				p.yaw_target = p.yaw
				m.auto_name = ""
				p.auto = {"noe": false, "w": 1.0}
				bump = {"t": t, "side": side, "at": b._ahead(20.0), "min": INF, "v": 0.0}
			else:
				bump["min"] = minf(bump["min"], (p.pos - bump["at"]).dot(bump["side"]))
				bump["v"] = maxf(bump["v"], Vector2(p.vel.x, p.vel.z).length())
				if t > bump["t"] + 5.0:
					p.auto = {"noe": false, "w": 0.0}
					say(bump["min"] > 5.0 and bump["min"] < 18.0 and p.alive, "walking into #101's side (it's %.1f m thick each way) at up to %.0f km/h: the pilot's middle got to %.1f m from its middle, %s" % [BigTunneler.BODY_R * b.size, bump["v"] * 3.6, bump["min"], "alive" if p.alive else "DEAD"])
					step = 4
		4:  # killed with BETA left inside
			var b = w[102]
			var c0 := counts()
			var inside: int = b._left
			var all0: int = w[100]._left + w[101]._left
			say(inside > 0 and c0[2] == inside + all0 + other, "before: %d in #102, %d in the others; [living, awake, held, hud kills, score] %s" % [inside, all0, c0])
			b.hit("hide", 1.0e7, b.centre(), Vector3.UP, true)
			var c1 := counts()
			say(b.dead and c1[0] == c0[0] - inside and c1[1] == c0[1] and c1[2] == all0 + other, "#102 killed with %d inside: %s" % [inside, c1])
			say(c1[3] == c0[3] and c1[4] == c0[4], "no kills for them")
			for id in [100, 101]:
				w[id].hit("hide", 1.0e9, w[id].centre(), Vector3.UP, true)
			for c in Game.swarm.creatures:
				if Swarm.balive(c) and not Game.swarm.blobs[Swarm.bblob(c)].get("asleep", false):
					Game.swarm._die(c, true)
			var c2 := counts()
			say(c2[0] == other and c2[1] == 0 and m._objective_done(), "all three dead and every BETA that came out killed: %s, objective done %s" % [c2, m._objective_done()])
			step = 5
			hit_t = t
		5:  # wake_r
			var b = w.get(200)
			if b == null:
				say(false, "wake_r: #200 was never made")
				step = 7
				return
			say(not b.awake and b.phase == BigTunneler.UNDER and b._t == 0.0, "wake_r 300: asleep with the pilot %.0f m off" % p.pos.distance_to(b.pos))
			p.pos = b.pos + Vector3(250.0, 0.0, 0.0)
			p.pos.y = Terrain.height(p.pos.x, p.pos.z)
			hit_t = t
			step = 6
		6:
			if t > hit_t + 4.0:
				say(w[200].awake and w[200].phase != BigTunneler.UNDER, "wake_r 300: 4 s after the pilot's 250 m off, awake %s, phase %d" % [w[200].awake, w[200].phase])
				say(counts()[0] == other, "nobody back from the dead: %s" % [counts()])
				step = 7
		7:
			print("TUNCHECK done, %d failed" % bad)
			step = 8
			get_tree().quit(1 if bad else 0)
