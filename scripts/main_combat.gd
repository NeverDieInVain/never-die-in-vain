extends "res://scripts/main_gfx.gd"
## Part of main.gd, split by layer (tools/split_gd.py; docs/architecture/README.md).
## Layer 4 of 9: latch chase cam, prop collisions and strikes, AI LOD, wing strikes, detail smash; hit and damage resolution; downed logs, first-person sword, glance
## Holds no behaviour of its own beyond what was moved here verbatim; the finished
## object is main.gd, which extends the top layer.



func _me(id: String, gap := 20.0, urgent := false) -> void:
	if not player.alive or mission_t - float(_me_said.get(id, -1.0e9)) < gap:
		return
	_me_said[id] = mission_t
	radio.event(id, true, urgent)
func _latch_chase(rp: Vector3, dt: float) -> void:
	if player.brace_normal() != Vector3.ZERO:
		_lc_on = true
		_lc_n = player.wl_n
		_lc_at = player.pos - player.wl_n * HardDash.LATCH_OFF
	if not _lc_on:
		return
	var inside: bool = (chase_cam.global_position + Game.origin - _lc_at).dot(_lc_n) < 5.0
	_lc_k = move_toward(_lc_k, 1.0 if inside else 0.0, dt / (0.12 if inside else 0.45))
	if _lc_k <= 0.0:
		_lc_on = player.brace_normal() != Vector3.ZERO
		return
	var nh := Vector3(_lc_n.x, 0.0, _lc_n.z).normalized()
	var r := Game.to_render(rp)
	var ks := smoothstep(0.0, 1.0, _lc_k)
	chase_cam.global_position = chase_cam.global_position.lerp(r + nh * 26.0 + nh.cross(Vector3.UP) * 6.0 + Vector3(0, 7, 0), ks) + (nh.cross(Vector3.UP) * 26.0 + Vector3(0, 12, 0)) * sin(PI * ks)  # (round the machine, not through it: the two ends are either side of it)
	chase_cam.look_at(r + Vector3(0, 8, 0))


## THE LATCH: the top of the hard thing it's braced on, found by looking up it (every kind Props.collide knows); INF if none.
func _latch_top(at: Vector3, n: Vector3) -> float:
	var q := at - Vector3(n.x, 0.0, n.z).normalized() * 1.5
	var y := q.y + 8.0
	while y < q.y + 300.0:
		if props.collide(Vector3(q.x, y, q.z), 1.0, 1.0) == Vector3.ZERO:
			return y
		y += 8.0
	return INF


## THE LATCH: a level hard dash into a Fort-class's hide (its legs: only collision, Props.collide; HardDash.LATCH_*).
func _latch_forts() -> bool:
	for f: FortClass in FortClass.all:
		var h: Array = f.latch_hit(player.pos, LaserNet.body_top(player.stance))
		if not h.is_empty() and player.wall_latch(h[0], h[1], f.pos.y + 62.0, "fort", f, int(h[2]), float(h[3])):
			return true
	return false


## A FLYBY CUT AT A FORT-CLASS'S LEG (the Developer 2026-12-16: "when doing NOE flyby cuts, its easy to bang into fort class legs and
## take heavy damage, can we have more generous damage on the sword side so we dont get rekt"): flying, a sword in hand, the leg on
## that sword's side (either with two): a scrape once a pass, never lethal, the pylons and the torso untouched, and the machine
## slides by it on its way instead of being thrown off. The same off its body, whichever side, just as it goes down: the blade that takes
## the last leg drops it that instant, and its fallen body was there in the way of the one who did it. Dead ahead, on the other side, on the legs, its body: as ever.
var _sleg_t := -10.0
func _sword_side_leg(push: Vector3) -> bool:
	var fell := FortClass.last_col != null and FortClass.last_col.just_fell(SWORD_LEG_FALL)
	if not (FortClass.last_col_leg or fell) or not _sword_leg_on or sword == null or not sword.drawn or not player_model.sword_held or player.tumble_t > 0.0:
		return false
	if player.grounded and not player.noe and not player.hover:
		return false
	var hv := Vector3(player.vel.x, 0.0, player.vel.z)
	var n := Vector3(push.x, 0.0, push.z).normalized()
	if hv.length() < 15.0 or n == Vector3.ZERO:
		return false
	var rt := player.flat_right()
	var right := -n.dot(rt)  # (+ the leg's on the machine's right)
	var own := 1.0 if player_model.sword_hand == 1 else -1.0
	if not player_model.sword_one_hand and not player_model.sword2_held:
		own = -1.0 if sword.brace & SwordMoves.BRACE_LEFT else 1.0  # (both hands on it: the side it's held out on)
	if not fell and (absf(right) if player_model.sword2_held else right * own) < SWORD_LEG_OFF:
		return false
	var d := hv.normalized()
	var by := n - d * n.dot(d)  # (square to its way: past the leg, not back off it)
	if by.length() < 0.1:
		by = rt * -signf(right)
	player.pos += by.normalized() * minf(push.length(), 0.8)
	if mission_t - _sleg_t < SWORD_LEG_GAP:
		_sleg_t = maxf(_sleg_t, mission_t - SWORD_LEG_GAP + 0.15)  # (still against it: the same clip)
		return true
	_sleg_t = mission_t
	LogBatch.out("SWORD SIDE: a Fort-class's %s clipped at %.0f m/s (%.0f into it) at %.1f s" % ["falling body" if fell else "leg", player.vel.length(), -player.vel.dot(n), mission_t])
	player.vel.x *= SWORD_LEG_KEEP
	player.vel.z *= SWORD_LEG_KEEP
	player.take_damage("legs", SWORD_LEG_DMG, "COLLISION: FORT-CLASS")
	player.jolt.emit(0.8)
	sfx.play("crest_clang", -4.0, 0.1)
	if Game.gore != null:
		for k in 22:
			Game.gore.spark(player.pos + Vector3(0, 9, 0) - n * 3.5 + Vector3(randf_range(-2, 2), randf_range(-5, 5), randf_range(-2, 2)), -d * randf_range(8, 24) + n * randf_range(2, 8) + Vector3(0, randf_range(0, 6), 0))
	return true
static var _sword_leg_on := not "--sword-leg=old" in OS.get_cmdline_user_args()  # (tests: as it was)


func _props_collision() -> void:
	if not player.alive or player.wl_t >= 0.0 or player.haul:  # (haul: THE SUPPORT CARRY, the carriers keep clear of what's in the way)
		return
	var can_latch := player.wl_ready()
	if can_latch and not FortClass.all.is_empty() and _latch_forts():
		return
	var push: Vector3 = props.collide(player.pos, 4.0, LaserNet.body_top(player.stance))
	if push == Vector3.ZERO:
		return
	if player.hd_plunge and not FortClass.all.is_empty() and FortClass.collide_all(player.pos, 4.0, LaserNet.body_top(player.stance)) != Vector3.ZERO:
		return  # (THE PLUNGE: through a Fort-class it has just stabbed dead, the carcass coming down round it: SwordCqb's kill zone)
	var n := push.normalized()
	if can_latch and absf(n.y) < 0.5 and FortClass.collide_all(player.pos, 4.0, LaserNet.body_top(player.stance)) == Vector3.ZERO:  # (not a Fort's leg: _latch_forts had its hide)
		var face := player.pos + push - n * 4.0  # (the surface, level with the feet)
		if player.wall_latch(face, n, _latch_top(face, n), "solid"):
			return
	var vn := -player.vel.dot(n)
	# (the Developer's playtest 2026-11-09, "tapped the wall at super low speed anmd killed myself": 55 m/s square on, lethal at 34 as a house is:
	# THE SEAWALL's concrete now kills from WALL_LETHAL_V; slower it's the crash's damage, by the same scale)
	var hard := 1.3
	var what := "COLLISION"
	if SeawallSite.current != null and SeawallSite.current.collide(player.pos, 4.0) != Vector3.ZERO:
		hard = PilotMech.CRASH_LETHAL / WALL_LETHAL_V
		what = "COLLISION: THE SEAWALL"
	elif not FortClass.all.is_empty() and FortClass.collide_all(player.pos, 4.0, LaserNet.body_top(player.stance)) != Vector3.ZERO:
		if _sword_side_leg(push):
			return
		what = "COLLISION: FORT-CLASS"  # (the Developer's playtest 2026-11-11, "what just killed me?": a Fort-class's hide at 59 m/s, the screen said only COLLISION)
		if player.grounded and not player.noe and not player.hover:
			hard = FORT_WALK_HARD  # (on the legs it's a living hide, not concrete: a shove; the Developer's playtest 2026-11-22, "walked into the body and got damage")
		elif FortClass.last_col != null and FortClass.last_col.dead and n.y > CARCASS_TOP:
			hard = FORT_WALK_HARD  # (over a carcass, the feet brushing the top of it: it skids off; a player 2026-12-14, "if my leg ... taps it lightly it will just fling me around and i will die instantly")
	elif _hive_rock_push():
		# (HIVE BEACH, the Developer 2026-12-21, list item 70: "TSF wrecks still cause instant death on the beach map": the wrecks there
		# have no collision, the rocks round them do, and at a house's 1.3 a rock killed from 34 m/s (122 km/h) square on. Rock now
		# kills from ROCK_LETHAL_V as THE SEAWALL's concrete; slower it's the crash's damage by the speed)
		hard = PilotMech.CRASH_LETHAL / ROCK_LETHAL_V
	player.pos += push
	if n.y > 0.7:
		# Landed on top of something (the bridge deck, a roof).
		var fall := -player.vel.y
		player.vel.y = maxf(player.vel.y, 0.0)
		if not player.noe and not player.hover and not player.grounded:
			player.touchdown(fall)  # a hard landing on a roof hurts the legs like any other
		return
	# GLANCING BLOWS (the Developer 2026-10-17: not instant game over at speed): how square on it hit (vn of the
	# speed). Square on (cos >= GLANCE_COS), as ever: lethal past CRASH_LETHAL. Glancing, never lethal: the
	# damage by the speed into the wall (capped short of lethal), a scrape of sparks, and it bounces off,
	# skidding on along the wall with most of its speed.
	var sp := player.vel.length()
	var sq := vn / maxf(sp, 0.1)
	# (Thrown by a Fort-class's tail slap: into its own leg or a wall at the throw's 40 m/s it was lethal square on; the
	# slap's own damage is the blow, the crash hurts but never kills: the Developer 2026-11-17, "one shotted by a tail slap")
	if player.tumble_t > 0.0 and player._tum_why == "FORT-CLASS":
		sq = 0.0
	# (THE PLATES ON A FORT-CLASS CRASH: the raised Type-92 facing it takes the crash, ShieldBlock.fort_crash)
	if what == "COLLISION: FORT-CLASS" and ShieldBlock.me != null and ShieldBlock.me.fort_crash(n, vn * hard):
		return
	if sq >= GLANCE_COS or vn * hard < PilotMech.CRASH_HARMLESS:
		player.crash(vn * hard, what)  # buildings: concrete and steel
		if not player.alive:
			# (the wreck stops at the wall: it used to keep its ~190 m/s and sail on through the house,
			# landing 200 m past it, which is what the KIA camera then showed: report #1 2026-10-19)
			player.vel = (player.vel + n * vn) * 0.2
			return
		player.vel += n * vn * 1.3
		return
	player.crash(minf(vn * hard, GLANCE_MAX), what)
	if not player.alive:
		return
	var along := player.vel + n * vn  # (the skid along the wall)
	player.vel = along * GLANCE_KEEP + n * vn * 0.6
	player.jolt.emit(clampf(0.6 + vn / 30.0, 0.6, 1.6))
	sfx.play("crest_clang", clampf(-10.0 + vn * 0.3, -10.0, 2.0), 0.1)
	if Game.gore != null:
		var at := player.pos + Vector3(0, 9, 0) - n * 3.5
		for k in 22:
			Game.gore.spark(at + Vector3(randf_range(-2, 2), randf_range(-5, 5), randf_range(-2, 2)), (-along.normalized() * randf_range(8, 24) + n * randf_range(2, 8) + Vector3(0, randf_range(0, 6), 0)))
	if shots_dir != "" or _input_log:
		LogBatch.out("GLANCE off a building at %.0f m/s (into it %.0f, %.0f deg off square) at %.1f s" % [sp, vn, rad_to_deg(acos(clampf(sq, 0.0, 1.0))), mission_t])


## The push came off the Hive's ground: HiveRocks' hard boxes (outcrops, big blocks, slabs, ruin pieces, HiveSite's drift choke,
## burrows and pieces), the spire, the drift cavern's walls. Asked only on a contact.
func _hive_rock_push() -> bool:
	var top := LaserNet.body_top(player.stance)
	if props.hive_rocks != null and props.hive_rocks.collide(player.pos, 4.0, top) != Vector3.ZERO:
		return true
	if props.hive_spire != null and props.hive_spire.collide(player.pos, 4.0, top) != Vector3.ZERO:
		return true
	return DriftCavern.on and DriftCavern.collide(player.pos, 4.0, top) != Vector3.ZERO


## Tests (--kia=wall@T): the player put 140 m short of the nearest building, 6 m up, in NOE flight at
## 190 m/s straight at its middle: _props_collision kills them as it would in play (COLLISION).
func _test_wall_run() -> void:
	var best := AABB()
	var bd := INF
	for box: AABB in props.solids:
		if box.size.y < 6.0 or box.size.x < 8.0 or box.size.z < 8.0 or box.size.x > 80.0 or box.size.z > 80.0:
			continue  # (a house, a barn, a block: not a bridge deck)
		var d := Vector2(box.get_center().x - player.pos.x, box.get_center().z - player.pos.z).length()
		if d < bd and d > 200.0:
			bd = d
			best = box
	if bd == INF:
		LogBatch.out("TEST kia wall: no building in the zone")
		return
	var c := best.get_center()
	var dir := Vector3(1, 0, 0)
	var at := Vector3(c.x, 0.0, c.z) - dir * (best.size.x * 0.5 + 140.0)
	at.y = maxf(Terrain.height(at.x, at.z) + 3.0, best.position.y + 2.0)
	player.pos = at
	player.set_noe(true)
	player.yaw = atan2(-dir.x, -dir.z)
	player.yaw_target = player.yaw
	player.vel = dir * 190.0
	LogBatch.out("TEST kia wall: flying into the building at (%.0f, %.0f, %.0f) %.0f x %.0f x %.0f m from (%.0f, %.0f) at 190 m/s" % [c.x, c.y, c.z, best.size.x, best.size.y, best.size.z, at.x, at.z])


func _prop_strikes() -> void:
	if not player.alive or player.downed or player.wl_t >= 0.0:
		return
	if props.landmarks != null:
		props.landmarks.strike(self, player)  # a power line's wires (scripts/landmarks.gd)
		if not player.alive:
			return
	for id in props.hits(player.pos, MECH_R, LaserNet.body_top(player.stance)):
		if player.wl_ready() and props.is_building(id) and props.prop_mass(id) >= HardDash.LATCH_MASS:
			# (THE LATCH: on a building's turned wall instead of through it, if it's square on; a roof's rim isn't a wall)
			var bp: Vector3 = props.house_push(player.pos, MECH_R)
			var btop: float = (props.tree_solids[id] as AABB).end.y
			if bp != Vector3.ZERO and btop - player.pos.y > 2.0:
				var bn := bp.normalized()
				if player.wall_latch(player.pos + bp - bn * MECH_R, bn, btop, "building"):
					return
		if props.sturdy.has(id):
			continue  # (STURDY BUILDINGS: not through it at a touch; Props.collide makes it the wall it is)
		_strike(id)
		if not player.alive:
			return


func _strike(id: int) -> void:
	var box: AABB = props.tree_solids[id]
	var c := box.get_center()
	var hv := Vector3(player.vel.x, 0, player.vel.z)
	var to := Vector3(c.x - player.pos.x, 0, c.z - player.pos.z)
	var to_n := to.normalized() if to.length() > 0.2 else (hv.normalized() if hv.length() > 0.1 else player.flat_forward())
	var pole: bool = props.prop_kind[id] == Props.KIND_POLE
	var bld: bool = props.is_building(id)
	# THE SHIELD THROUGH THE WOODS (a player 2026-12-17: "use a shield to plow through them"; the Developer: "shields working better
	# knocking them down with no damage to player", "Build all four"): a tree or pole met with the shield up (ShieldBlock: its block,
	# the sword's guard through it, the bash) and ahead of it (ShieldBlock.FRONT_COS, ~75 deg): down as ever, no damage at any speed,
	# half the slowdown, the knock lighter. Carried, not up: as before. Buildings: as before.
	var shielded: bool = not bld and shield != null and shield.fitted() and player.shield_blocking \
			and to_n.dot(player.flat_forward()) >= ShieldBlock.FRONT_COS
	var r := strike_hit(player, id, LaserNet.body_top(player.stance), player.flat_forward(), player.flat_right(), shielded)
	var v: float = r[0]
	var k: float = r[1]
	var m: float = r[2]
	var light: float = r[3]
	var dmg: float = r[4]
	var hit: Array = r[5]
	if k <= 0.0:
		player.jolt.emit(clampf(0.12 + v / STRIKE_SAFE * 0.2 * m, 0.12, 0.35) * light)
	else:
		player.jolt.emit(clampf(0.3 + k * m, 0.3, 1.4) * light)
		cockpit.trauma = maxf(cockpit.trauma, (0.4 + 0.6 * k) * light)
		if not bld:
			# (the hull's own crash into it: one of five takes now, pitched round, not the same two every time: note #7)
			sfx.play("tree_crash" if randf() < 0.4 or not sfx.has("tree_snap_big") else "tree_snap_big", lerpf(-6.0, 3.0, minf(k, 1.0)), 0.12)
		var what := "POLE STRIKE" if pole else ("%s STRIKE" % Props.BUILDING[int(props.prop_kind[id])][2] if bld else "TREE STRIKE")
		for h in hit:
			player.take_damage(h[0], dmg * float(h[1]), what)
	if shots_dir != "":
		LogBatch.out("STRIKE %s%s #%d at %.0f km/h (closing %.0f) k=%.2f dmg=%.0f %s -> %s  speed after %.0f km/h  alive=%s" % [
			"pole" if pole else (Props.BUILDING[int(props.prop_kind[id])][2] if bld else "tree"), " (shield up)" if shielded else "", id, hv.length() * 3.6, v * 3.6, k, dmg, str(hit), _parts_str(),
			Vector2(player.vel.x, player.vel.z).length() * 3.6, player.alive])


## THE TREE STRIKE, one rule for every TSF (the player's machine: _strike; an AI TSF's: _wing_tree, the Developer 2026-12-21
## "give the AI tree damage"): machine w (its pos and vel; its body top, flat forward and right) into breakable id. The prop
## goes over (sent to the others), the machine loses some way, and over STRIKE_SAFE the parts the prop reaches take the hit.
## Returns [closing speed, k, the prop's weight, light, damage, [[part, share], ...]]: damage 0 under STRIKE_SAFE or shielded.
## The machine's own feel of it (the jolt, the sound) and the damage itself are the caller's.
func strike_hit(w, id: int, top: float, fwd: Vector3, right: Vector3, shielded := false) -> Array:
	var box: AABB = props.tree_solids[id]
	var c := box.get_center()
	var wp: Vector3 = w.pos
	var wv: Vector3 = w.vel
	var hv := Vector3(wv.x, 0, wv.z)
	var to := Vector3(c.x - wp.x, 0, c.z - wp.z)
	var to_n := to.normalized() if to.length() > 0.2 else (hv.normalized() if hv.length() > 0.1 else fwd)
	# Closing speed: square on it's everything, a glancing touch counts for a third.
	var v := maxf(hv.dot(to_n), hv.length() * 0.35)
	var dir := hv.normalized() if hv.length() > 1.0 else to_n
	var pole: bool = props.prop_kind[id] == Props.KIND_POLE
	var bld: bool = props.is_building(id)
	if props.break_prop(id, dir, v):
		Net.send_prop_break(_prop_code(id, dir))
	var m: float = props.prop_mass(id)
	var k := clampf((v - STRIKE_SAFE) / (STRIKE_FULL - STRIKE_SAFE), 0.0, 1.4)
	var light := clampf(m / 0.35, 0.15, 1.0)  # a fence or a greenhouse is barely felt
	# A heavy machine barely slows for a pole; a big tree (or a barn) takes some of the way off it.
	var keep := 1.0 - (0.03 if pole else 0.05 * light + 0.09 * m) * (0.4 + 0.6 * minf(k * 2.0, 1.0)) * (0.5 if shielded else 1.0)
	w.vel = Vector3(wv.x * keep, wv.y, wv.z * keep)
	var dmg := 0.0
	var hit := []
	if k > 0.0:
		var reach := clampf((box.end.y - wp.y) / top, 0.0, 1.0)  # how far up the body it comes
		var crown := clampf(0.4 + (box.end.y - wp.y) / 8.0, 0.4, 1.0)  # skimming a treetop is less
		dmg = STRIKE_DMG * pow(k, 1.3) * m * crown * (1.0 if bld else STRIKE_SNAP)
		var lat := to.dot(right)
		var s := "r" if lat > 0.0 else "l"
		var o := "l" if s == "r" else "r"
		var square := absf(lat) < 1.5
		if reach < 0.35:
			hit = [[s + "_leg", 0.75], [o + "_leg", 0.25]]
		elif reach < 0.7:
			hit = [[s + "_leg", 0.45], [s + "_jump", 0.4], [o + "_leg", 0.15]]
		else:
			hit = [["torso", 0.45 if square else 0.3], [s + "_arm", 0.3 if square else 0.4], [s + "_jump", 0.25 if square else 0.3]]
		if shielded:
			dmg = 0.0
			hit = []
			light *= 0.5
	return [v, k, m, light, dmg, hit]


## THE TREE STRIKE for an AI TSF (the Developer 2026-12-21: "give the AI tree damage"): strike_hit, the player's rule; the
## damage through its own take_damage (a story's floors, a raised shield, as every other hit). Host only (_wing_strikes):
## it reaches the other machines as all its damage does. Trees and poles; buildings as before (the prop only).
func _wing_tree(w: Wingman, id: int, st: float) -> void:
	var yw: float = w.yaw
	var hv0 := Vector2(w.vel.x, w.vel.z).length()
	var r := strike_hit(w, id, LaserNet.body_top(st), Vector3(-sin(yw), 0.0, -cos(yw)), Vector3(cos(yw), 0.0, -sin(yw)))
	var dmg: float = r[4]
	if dmg <= 0.0:
		return
	var what := "POLE STRIKE" if props.prop_kind[id] == Props.KIND_POLE else "TREE STRIKE"
	w.tree_hits += 1
	w.tree_dmg += dmg
	for h in r[5]:
		w.take_damage(h[0], dmg * float(h[1]), what)
	if shots_dir != "" or Wingman.tree_log:
		LogBatch.out("WING TREE %.1f %s %s at %.0f km/h (closing %.0f) k=%.2f dmg=%.0f agl %.1f %s%s -> %s alive=%s" % [mission_t, w.callsign,
			what.to_lower(), hv0 * 3.6, float(r[0]) * 3.6, float(r[1]), dmg, w.agl, "NOE" if w.noe else "jump mode",
			" (a dash)" if w._hd_k >= 0 else "", str(r[5]), w.alive])


## (--wingtreelog) Every 10 s: each AI TSF's trees so far (THE TREES IN THE WAY: the strikes that hurt it, their damage,
## the looks that found it hemmed in under the ceiling, the lanes round taken, the brakes) and the machines lost to them.
func _wing_tree_sum() -> void:
	var hits := 0
	var dmg := 0.0
	var lost := 0
	var n := 0
	var line := ""
	for w in Game.wing:
		if not (w is Wingman):
			continue
		n += 1
		hits += w.tree_hits
		dmg += w.tree_dmg
		if not w.alive and (w.cause == "TREE STRIKE" or w.cause == "POLE STRIKE"):
			lost += 1
		if w.tree_hits > 0 or w.tree_seen > 0:
			line += " | %s looks %d trees ahead %d hits %d dmg %.0f hemmed %d lanes %d brakes %d%s" % [w.callsign, w.tree_looks, w.tree_seen, w.tree_hits, w.tree_dmg, w.tree_blocks, w.tree_lanes_n, w.tree_slows, "" if w.alive else " DEAD (%s)" % w.cause]
	LogBatch.out("WINGTREES %.0f: %d AI TSF, %d tree strikes that hurt, %.0f damage, %d lost to trees%s" % [mission_t, n, hits, dmg, lost, line])


func _parts_str() -> String:
	var out := ""
	for pn in PilotMech.PART_BITS:
		out += "%s=%d " % [pn, int(player.parts[pn])]
	return out.strip_edges()


func _ai_lod(dt: float) -> void:
	_ai_lod_t -= dt
	if _ai_lod_t > 0.0:
		return
	_ai_lod_t = AI_LOD_EVERY
	var eyes := PackedVector3Array()
	if not _ai_lod_off and Net.is_host():
		eyes.append(player.pos)
		var wcam := world_vp.get_camera_3d() if world_vp != null else null
		if wcam != null:
			eyes.append(wcam.global_position + Game.origin)  # (the chase camera, a spectator's)
		for k in remotes:
			var r = remotes[k]
			if is_instance_valid(r) and Net.is_human(int(k)):
				eyes.append(r.pos)
	swarm.eyes = eyes  # (empty: off, every target at its own distance as before)
	var hum := PackedVector3Array()
	if Net.is_host():
		hum.append(player.pos)
		for k in remotes:
			var r = remotes[k]
			if is_instance_valid(r) and Net.is_human(int(k)):
				hum.append(r.pos)
		if spectate != null and spectate.active and spectate.target is Wingman:
			hum.append(spectate.target.pos)  # (dead, and riding with an AI pilot: the BETA round them glide too, not in 10-20 Hz steps)
	swarm.humans = hum  # (THE GLIDE and the formations' roll throttles: every human, LOD on or off)
	var lcam := world_vp.get_camera_3d() if world_vp != null else null
	for w in Game.wing:
		if not (w is Wingman) or w.lod_ext:
			continue
		var n := 1
		var kn := 1
		if not eyes.is_empty() and not Net.is_human(int(w.slot)):
			var d := INF
			for q in eyes:
				d = minf(d, Vector2(q.x - w.pos.x, q.z - w.pos.z).length())
			n = 1 if d < AI_LOD_MID else (2 if d < AI_LOD_FAR else 3)
			kn = n if n > 1 or d < AI_LOD_BETA or _ai_lod_beta_off else 2
			if n == 1 and d >= AI_LOD_CLOSE and not swarm.in_zoom(w.pos) and not (w.melee != null and w.melee.engaged) and not (d < AI_LOD_SEEN and lcam != null and lcam.is_position_in_frustum(w.pos + Vector3(0, 10, 0) - Game.origin)):
				n = 2  # (kn as it was: within AI_LOD_MID the BETA round it keep their rates; AI_LOD_CLOSE / SEEN: main_state.gd)
			if n == 2 and ai_third > 0.0 and d >= ai_third and not Swarm.half_on and not swarm.in_zoom(w.pos) and not (w.melee != null and w.melee.engaged):
				n = 3  # (THE THIRD TICK; kn as it was)
		w.lod_every = n
		w.lod_k = [1.0, 1.0, 1.5, 2.0][kn]
	if Swarm.half_on:
		_half_spread()
	else:
		Wingman.lod_spread(Game.wing.filter(func(w): return w is Wingman and not w.lod_ext))
	if _near_log and Net.is_host():
		_near_log_n += 1
		if _near_log_n % 4 == 0:  # (every 2 s: how the BETA within NEAR_LOG_R of every human are simulated)
			var st := swarm.near_sim_stats(hum, NEAR_LOG_R)
			LogBatch.out("NEARSIM t=%.1f humans %d within %.0f m: mass %d (nearest %.0f m), broken off every 1/3/6 ticks %d/%d/%d (nearest coarse %.0f m, gliding %d), dormant %d (nearest %.0f m), far-LOD k up close %d, lurches %d, active %d" % [
				mission_t, hum.size(), NEAR_LOG_R, st["mass"], st["near_mass"], st["act1"], st["act3"], st["act6"], st["near_act3"], st["glide"], st["dorm"], st["near_dorm"], st["eyelod"],
				swarm.lurch_near, swarm._active.size()])
			_near_check(st)
	if _ai_lod_log:
		_ai_lod_n += 1
		if _ai_lod_n % 4 == 0:  # (every 2 s)
			var wn := [0, 0, 0, 0]
			for w in Game.wing:
				if w is Wingman and w.alive:
					wn[int(w.lod_every)] += 1
			var an := [0, 0, 0, 0]
			for u in allies.vehicles:
				if u.alive:
					an[int(u.lod_n)] += 1
			var gf := 0
			var gn := 0
			if Game.defences != null:
				for e in Game.defences._g_aim_every:
					gn += 1
					gf += 1 if e > 3 else 0
			LogBatch.out("AILOD t=%.1f eyes %d | AI TSFs every 1/2/3 ticks: %d/%d/%d | army vehicles: %d/%d/%d | line guns far %d/%d | out of the fight: %d vehicles, %d guns" % [mission_t, eyes.size(), wn[1], wn[2], wn[3], an[1], an[2], an[3], gf, gn, allies.asleep_n, Game.defences.guns_asleep if Game.defences != null else 0])


## --half-ai (main.gd): the AI wing's ticks all on the odd ones, the mission's: every 2nd, every 4th for the ones every 3rd
## (alternate odd ones between them). One in a blade fight keeps every tick: its sweep is read against where it is.
func _half_spread() -> void:
	var k := 0
	for w in Game.wing:
		if not (w is Wingman) or w.lod_ext or (w.melee != null and w.melee.engaged and w.lod_every == 1):
			continue
		if w.lod_every >= 3:
			w.lod_every = 4
			w.lod_phase = 1 if k % 2 == 0 else 3
			k += 1
		else:
			w.lod_every = 2
			w.lod_phase = 1


func _near_check(st: Dictionary) -> void:
	if _near_seen == 0 and _near_coarse == 0:
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--nearlog="):
				NEAR_CHECK_T = float(a.substr(10))
	if _near_fail or _near_passed:
		return
	var why := ""
	if int(st["eyelod"]) > 0:
		why = "%d broken off on a far-LOD k within %.0f m of a human" % [st["eyelod"], NEAR_LOG_R]
	elif swarm.lurch_near > 0:
		why = "%d formation steps over %.1f m within %.0f m of a human" % [swarm.lurch_near, Swarm.LURCH_M, Swarm.ROLL_NEAR]
	var crowded := swarm._active.size() >= int(swarm.max_active * Swarm.KEEP_CROWD)
	if float(st["near_dorm"]) < Swarm.KEEP_R - 100.0 and not crowded:
		_near_dorm_run += 1
		if _near_dorm_run >= 2 and why == "":
			why = "%d dormant (not simulated) %.0f m from a human, the swarm not crowded (%d active)" % [st["dorm"], st["near_dorm"], swarm._active.size()]
	else:
		_near_dorm_run = 0
	var n := int(st["mass"]) + int(st["act1"]) + int(st["act3"]) + int(st["act6"])
	if n > 0:
		_near_seen += 1
	_near_coarse += int(st["act3"]) + int(st["act6"])
	_near_glide += int(st["glide"])
	if why != "":
		_near_fail = true
		LogBatch.out("NEARSIM CHECK FAIL: %s (t=%.1f)" % [why, mission_t])
		return
	if mission_t >= NEAR_CHECK_T and _near_seen >= 5:
		if _near_coarse > 0 and _near_glide == 0:
			_near_fail = true
			LogBatch.out("NEARSIM CHECK FAIL: %d samples of BETA on the think-rate LOD within %.0f m, none gliding" % [_near_coarse, NEAR_LOG_R])
			return
		_near_passed = true
		LogBatch.out("NEARSIM CHECK PASS (%d samples with BETA within %.0f m; on the think-rate LOD %d, gliding %d)" % [_near_seen, NEAR_LOG_R, _near_coarse, _near_glide])


## The rest of the wing snap trees and poles too. The host does it for everyone and tells the clients; a client predicts
## its own. An AI TSF's trees and poles hurt it as the player's do (_wing_tree); the other players' machines: their own
## business (their own _strike); buildings: the prop only.
func _wing_strikes() -> void:
	if not Net.is_host():
		return
	if Wingman.tree_log and mission_t >= Wingman.tree_sum_t:
		Wingman.tree_sum_t = mission_t + 10.0
		_wing_tree_sum()
	var tick := Engine.get_physics_frames()
	for w in Game.wing:
		if not w.alive or w.phase != "mech" or w.downed:
			continue
		if w is Wingman and w.lod_every > 1 and (tick + int(w.slot)) % w.lod_every != 0:
			continue  # (an AI machine on the AI LOD, far from every human: its props checked at its own rate)
		var hv := Vector3(w.vel.x, 0, w.vel.z)
		if hv.length() < 1.0:
			continue
		var st: float = w.stance if "stance" in w else (w.model.stance if "model" in w and w.model else 1.0)
		for id in props.hits(w.pos, MECH_R, LaserNet.body_top(st)):
			if props.sturdy.has(id):
				continue  # (STURDY BUILDINGS: a wall to the wing too)
			if w is Wingman and not props.is_building(id) and not w.on_rails():
				_wing_tree(w, id, st)  # (THE TREE STRIKE: the player's rule, its own damage)
				continue
			if props.break_prop(id, hv.normalized(), hv.length()):
				if props.is_building(id):
					LogBatch.out("WING HOUSE %s through a house at %.0f m/s (%s, agl %.0f)" % [w.callsign if "callsign" in w else "?", hv.length(), "NOE" if w.noe else "jump mode", w.agl])
				Net.send_prop_break(_prop_code(id, hv.normalized()))


## The client-side SMASH (scripts/smash_hash.gd): GROUND DETAIL's cosmetic stones, fences, walls,
## stumps and FARM ITEMS' racks, stacks, bales, pumps and jizo a TSF walks or flies low through are
## crushed on this machine alone (rubble, dust, a crunch; hidden from then on). No damage, nothing
## sent, nothing else changes. The player's machine, the wing's and the other players' (their puppets
## here). Only while a layer is shown; a moving machine's few cells.
func _detail_smash() -> void:
	_smash_layers.clear()
	var gd := GroundDetail.current
	if gd != null and gd.is_visible_in_tree():
		_smash_layers.append(gd)
	var fi := FarmItems.current
	if fi != null and fi.is_visible_in_tree():
		_smash_layers.append(fi)
	if _smash_layers.is_empty():
		return
	if player.alive and player.phase == "mech" and player.vel.length_squared() > 0.25:
		var top := LaserNet.body_top(player.stance)
		for l in _smash_layers:
			l.smash_at(player.pos, MECH_R, top, player.vel, true)
	for w in Game.wing:
		if not w.alive or w.phase != "mech" or w.vel.length_squared() < 0.25:
			continue
		var st: float = w.stance if "stance" in w else (w.model.stance if "model" in w and w.model else 1.0)
		for l in _smash_layers:
			l.smash_at(w.pos, MECH_R, LaserNet.body_top(st), w.vel, false)  # (the other players' puppets are in the wing too)


## A snapped prop on the wire: its id and which way it fell, in one int.
func _prop_code(id: int, dir: Vector3) -> int:
	return Props.net_code(id, dir)


func _on_prop_broken(code: int) -> void:
	if code & Landmarks.WIRE_BIT:  # (a power line's span torn off its pylons: Landmarks.cut_wires)
		if props.landmarks != null and props.landmarks.cut_wires(code) and Net.is_host():
			Net.send_prop_break(code)
		return
	var d := Props.net_decode(code)
	var id: int = d[0]
	var fresh: bool = props.break_prop(id, d[1], 0.0, d[2])
	if fresh and Net.is_host():
		Net.send_prop_break(code)  # a client's own snap: everyone else sees it too
	elif fresh and props.prop_kind[id] >= Props.KIND_FIRST_BUILDING and story != null:
		# (THE CITY BURNING on a client: a building the host's raze brought down burns here too: EvacPressure.burn_at)
		var ss = story.ss
		var evc = ss.evac if ss != null else null
		if evc != null and evc.pressure != null and evc.pressure.raze_r > 0.0:
			var box: AABB = props.tree_solids[id]
			evc.pressure.burn_at(box.get_center())
	if shots_dir != "":
		LogBatch.out("PROPNET prop #%d from the %s: %s" % [id, "client" if Net.is_host() else "host", "snapped here" if fresh else "already down"])


func _wingman(slot: int) -> Wingman:
	for wm in Game.wing:
		if wm is Wingman and wm.slot == slot:
			return wm
	return null


func _on_swarm_hit(slot: int, part: String, amount: float, kind: String) -> void:
	if allies.on_swarm_hit(slot, part, amount, kind):
		return  # an allied unit (slot >= Allies.SLOT_BASE)
	Game.add_stat(slot, "dmg", minf(amount, 150.0))
	if slot == Net.my_slot:
		_on_player_hit(part, amount, kind)
	elif _wingman(slot):
		if after_action == null:  # (resolved: its fate is the roll's)
			_wingman(slot).take_damage(part, amount, kind)
	else:
		Net.send_hit_to(slot, part, amount, kind)


## THE POUNCE on you (Swarm ATK_POUNCE; the Developer 2026-11-20: "You have maybe a second as it wrestles you before you get
## pinned, any melee attack, shield block will get it off, as will a dash, but if you dont you get taken into a knock down").
## "grappler_pounce_on": it's on the machine, wrestling it - held, shaken, POUNCE_HOLD_K of its run gone, and a sword stroke,
## the shield up or a hard dash throws it off (the host's Swarm.pounce_break, through _on_shook: a guest's goes as a
## shake request). "grappler_pounce": held on: dragged down, a knock down. The host's swarm keeps the clock.
const POUNCE_BREAK_ACTS := ["slash", "arc", "sweep", "levi", "parry", "guard", "plunge", "scrape", "ground", "drill", "saw"]  # (+ the ground style's cuts, the blender, the buzzsaw: 2026-12-09, THE DEFLECT)
const POUNCE_HOLD_K := 6.0  # (1/s) how hard it holds the machine's run
var _wrestle_t := 0.0
var _wrestle_jolt := 0.0
var _pounce_test_dash := "--pounce-dash" in OS.get_cmdline_user_args()
var _pounce_test_shield := "--pounce-shield" in OS.get_cmdline_user_args()  # (tests: the shield raised once it's on you: THE PLATE ON A POUNCE)


func _pounce_hit(kind: String) -> void:
	if kind == "grappler_pounce_on":
		if player.phase != "mech":
			return
		_wrestle_t = Swarm.G_WRESTLE_T + 0.4  # (the host's clock decides: a little over, for the wire)
		sfx.play("g_swipe_hit", 3.0, 0.06)
		player.jolt.emit(1.2)
		player.note_hit("GRAPPLER-CLASS POUNCE")
		radio.event("grappler", false, true)
		if hud != null and not _no_hud:
			hud.toast("GRAPPLER-CLASS ON YOU: SWORD, SHIELD OR DASH")
		return
	_wrestle_t = 0.0
	sfx.play("g_slam_hit", 3.0, 0.06)
	player.jolt.emit(1.6)
	player.note_hit("DRAGGED DOWN BY A GRAPPLER-CLASS")
	_feed_static = maxf(_feed_static, 0.3)
	player.take_damage("torso", Swarm.G_POUNCE_PIN_DMG, "GRAPPLER-CLASS")
	_grapple_log([["torso", Swarm.G_POUNCE_PIN_DMG]], "POUNCE (held on: dragged down)")
	if player.alive:
		# (driven over backwards, away from it: the "ram" fall goes the way it was shoved, the Developer 2026-11-20)
		player.knock_down("GRAPPLER-CLASS", "ram", swarm.pounce_push(player.pos) * 8.0)
		_gswat_t = mission_t  # (put down by a Grappler: the beating plays out before a downed slam can crush it)


## Each tick while one is on you: held, shaken, and thrown off by a sword stroke, the shield or a dash.
func _wrestle_tick(dt: float) -> void:
	if _wrestle_t <= 0.0:
		return
	_wrestle_t -= dt
	if not player.alive or player.phase != "mech" or player.downed:
		_wrestle_t = 0.0
		return
	var k := exp(-POUNCE_HOLD_K * dt)
	player.vel.x *= k
	player.vel.z *= k
	_wrestle_jolt -= dt
	if _wrestle_jolt <= 0.0:
		_wrestle_jolt = 0.25
		player.jolt.emit(0.35)  # (heaved side to side)
	if _pounce_test_dash and _wrestle_t < Swarm.G_WRESTLE_T - 0.1 and player.hd_phase == HardDash.PHASE_NONE:
		player._hd_start(HardDash.K_LEFT)  # (tests: --pounce-dash, a real hard dash 0.5 s into it)
	if _pounce_test_shield:
		player.auto["shield"] = true  # (tests: --pounce-shield, the block raised on it)
	if _pounce_breaking():
		_wrestle_t = 0.0
		player.jolt.emit(0.6)
		var why := _pounce_breaking_why()
		if why == "shield" and ShieldBlock.me != null and ShieldBlock.me.pounce_plate():
			why = "shield, a plate"  # (one reactive plate fired into it: killed, ShieldBlock.pounce_plate)
		if swarm.grapp_log:
			LogBatch.out("GPOUNCE broke free (%s)" % why)
		_on_shook(0)  # (the host's Swarm.shake_off: pounce_break; a guest's goes as a shake request)


func _pounce_breaking() -> bool:
	return _pounce_breaking_why() != ""


func _pounce_breaking_why() -> String:
	if sword != null and sword.drawn and POUNCE_BREAK_ACTS.has(sword.act) and not (sword.act == "ground" and SwordGround.is_step(sword.vari)):
		return "sword " + sword.act  # (a footwork step isn't a stroke)
	if player.shield_blocking:
		return "shield"
	if player.hd_phase != HardDash.PHASE_NONE:
		return "dash"
	return ""


## Your own shaking (PilotMech.shook): yours, not the wing's (self_cleared).
func _on_player_shook(n: int) -> void:
	self_cleared()
	_on_shook(n)


func _on_shook(n: int) -> void:
	if Net.is_host():
		swarm.shake_off(Net.my_slot, n)
	else:
		Net.request_shake(n)


## You took a clinger off your own hull (the Developer 2026-10-16: then no teammate's "got them off" and no
## thanks to them): SwordCqb's scrape, CqbKnife's stab, HandGrab's grab, a shake.
func self_cleared() -> void:
	_self_clear_t = mission_t


## Is this pilot pinned under Tank-class (me, an AI wingman, a remote pilot's state)?
func _pinned(slot: int) -> bool:
	if slot == Net.my_slot:
		return player.pinned
	var wm := _wingman(slot)
	if wm:
		return wm.pinned
	return remotes.has(slot) and remotes[slot].pinned


## A TSF that can't get itself out of the way: down on its stumps (both legs gone, on the ground,
## not flying on its jets). For BETA body contact it's a downed one: lying there, not shoved.
func _immobile(m) -> bool:
	if m == player:
		return player.legless() and player.grounded and not player.hover and not player.noe
	return (m as Wingman)._legless() and (m as Wingman).agl < 2.0


func _dpush_log(m, c: Dictionary, push: Vector3) -> void:
	if not swarm.ram_log or Swarm.bkind(c) != "destroyer":
		return
	var who: String = "me" if m == player else m.callsign
	var e: Array = _dpush.get(who, [0.0, mission_t])
	e[0] = float(e[0]) + push.length()
	if mission_t - float(e[1]) >= 1.0:
		LogBatch.out("DPUSH %s shoved %.1f m in %.1f s by destroyer #%d (v %.1f) at (%.0f, %.0f) legless %s downed %s" % [who, e[0],
			mission_t - float(e[1]), c["id"], float(Swarm.bv_or(c, c.get("pvs", 0.0))), m.pos.x, m.pos.z, _immobile(m), m.downed])
		e = [0.0, mission_t]
	_dpush[who] = e


## A TSF (this machine, or a wingman: m) pushed out of a big one along n (out of it, flat): it
## bounces, and if blow (one per collision) the impact lands by what it hit. Returns blow dealt.
func _body_hit(m, slot: int, c: Dictionary, n: Vector3, blow: bool, under := false) -> bool:
	var me: bool = m == player
	var kind: String = Swarm.bkind(c)
	var yaw := float(Swarm.byaw(c))
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var front := n.dot(fwd)  # 1: square on its front
	var tv: float = -m.vel.dot(n)  # the TSF's own speed into it
	if _body_log and blow:
		LogBatch.out("BODYLOG %.1f %s into %s #%d: agl %.1f ry %.1f speed %.0f into %.0f front %.2f" % [mission_t, "me" if me else m.callsign, kind, c["id"],
			float(m.agl), m.pos.y - Swarm.bpos(c).y, (m.vel as Vector3).length(), tv, front])
	var vn := tv
	var part: String
	var bounce: float
	if kind == "grappler":
		part = "claw" if front > G_CLAW_COS and not Swarm.bfx(c, Swarm.X_DN, "dn") else "body"
		bounce = CLAW_BOUNCE if part == "claw" else G_BOUNCE
	else:
		# Closing speed: its charge too, if it's coming on at you (host: its speed; client: the
		# puppet's, measured).
		vn += maxf(front, 0.0) * float(Swarm.bv_or(c, c.get("pvs", 0.0)))
		part = "crest" if front > cos(deg_to_rad(Swarm.CREST_ARC_DEG)) else "rear"
		bounce = D_CREST_BOUNCE if part == "crest" else D_REAR_BOUNCE
	var dhit := []
	var incoming: float = -m.vel.dot(fwd)
	var cp: Vector3 = Swarm.bpos(c)
	if kind == "destroyer" and (part == "crest" or m.pos.y - cp.y >= DestroyerImpact.TOP_Y):
		# (before the bounce: the blow's own shove replaces most of it)
		dhit = DestroyerImpact.describe(cp, yaw, float(Swarm.bv_or(c, c.get("pvs", 0.0))), Swarm._d_top(int(c["id"])), m.pos, m.vel)
	var skim := false
	var sp0 := Vector2(m.vel.x, m.vel.z).length()
	if kind == "grappler":
		skim = _g_skims(m, cp, tv)
		if skim:
			_g_deflect(m, n, tv, blow, m.pos.y - cp.y > Swarm.G_BODY_Y)
		elif tv > 0.0:
			m.vel += n * tv * (1.0 + bounce)
	elif tv > 0.0 and not under:
		m.vel += n * tv * (1.0 + bounce)
	if not dhit.is_empty():
		# Its crest or its back: the blow is DestroyerImpact's (one per collision). Run down
		# (under), the TSF isn't shoved out: the blow throws it, or the charge goes over it.
		if not blow or (dhit[0] == "destroyer_ram" and vn <= 2.0):
			return false
		# (glancing into it at speed: never the catastrophic band, the Developer 2026-10-17)
		var msp: float = (m.vel as Vector3).length()
		if dhit[0] == "destroyer_ram" and msp > 20.0 and maxf(tv, 0.0) / msp < GLANCE_COS:
			dhit[2] = minf(float(dhit[2]), DestroyerImpact.CATA_E - 0.01)
		if shots_dir != "" or swarm._dlog:
			LogBatch.out("BODY %s into destroyer #%d's %s at %.1f m/s (front %.2f, %s) at %.1f s: %s" % ["me" if m == player else m.callsign, c["id"],
				"back" if dhit[0] == "destroyer_top" else part, vn, front, "under" if under else "pushed off", mission_t, DestroyerImpact.band_name(dhit[0], dhit[2])])
		if swarm.authority:
			swarm._cd[int(c["id"])] = 2.0  # (its charge contact: this collision is dealt)
		var ram_part: String = dhit[1] + (",%d,%.2f" % [int(c["id"]), incoming] if dhit[0] == "destroyer_ram" else "")
		_on_swarm_hit(slot, ram_part, dhit[2], dhit[0])
		return true
	if kind == "grappler" and not Swarm.bfx(c, Swarm.X_DN, "dn"):
		swarm.shove(c, -n * minf(0.15 + maxf(tv, 0.0) * (0.01 if part == "claw" else 0.03), 1.2))
	if not blow or vn <= 2.0:
		return false
	if kind == "grappler":
		return _g_blow(m, slot, c, n, part, vn, front, skim, sp0)
	return _body_blow(m, slot, c, n, part, vn, front)


## Does this contact deflect (see G_SKIM_V)? cp: the Grappler's feet; tv: the machine's speed into it.
static func _g_skims(m, cp: Vector3, tv: float) -> bool:
	var sp := Vector2(m.vel.x, m.vel.z).length()
	if sp < G_SKIM_V or Swarm.G_OLD:
		return false
	return m.pos.y - cp.y > Swarm.G_BODY_Y or maxf(tv, 0.0) < GLANCE_COS * sp


## The deflection's velocity (over: its feet over the Grappler's body), G_SKIM_LOSS of the speed gone. Only the
## collision's first frame (blow) takes speed; later frames of the same overlap: low, it only stops pushing in (it
## slides along its side); over it, nothing (body_push's shove slides it round the crown as it rises over).
static func _g_deflect(m, n: Vector3, tv: float, blow: bool, over: bool) -> void:
	if tv <= 0.0:
		return
	if not blow or tv <= 2.0:
		if not over:
			m.vel += n * tv  # (a graze along it: nothing lost; _g_blow deals nothing under 2 m/s into it either)
		return
	var hv := Vector3(m.vel.x, 0.0, m.vel.z)
	var sp := hv.length()
	var loss := lerpf(G_SKIM_LOSS.x, G_SKIM_LOSS.y, clampf(tv / (GLANCE_COS * sp), 0.0, 1.0))
	var dv := hv + n * tv * (G_OVER_TURN if over else 1.0 + G_SKIM_OUT)
	if dv.length() < 1.0:
		dv = hv if over else n
	dv = dv.normalized() * sp * (1.0 - loss)
	m.vel = Vector3(dv.x, maxf(m.vel.y, 0.0) + (G_OVER_LIFT if over else G_SKIM_LIFT), dv.z)


## A Grappler-class contact's blow (one per collision): a deflection's, or the old collision's (_body_blow), and
## the old one square into a mass at G_FLAT_V: knocked flat in it.
func _g_blow(m, slot: int, c: Dictionary, n: Vector3, part: String, vn: float, front: float, skim: bool, sp0: float) -> bool:
	var me: bool = m == player
	var ry: float = m.pos.y - Swarm.bpos(c).y
	if not skim:
		_body_blow(m, slot, c, n, part, vn, front)
		var mass := 0
		if vn >= G_FLAT_V and m.alive and m.phase == "mech":
			mass = swarm.near(Swarm.bpos(c), G_MASS_R).size()  # (it and the BETA packed round it)
			if mass >= G_MASS_N:
				m.stun(G_FLAT_T, "ram", n * 4.0)
		if _body_log or shots_dir != "":
			LogBatch.out("GCONTACT %s CRASH into grappler #%d's %s at %.0f m/s (%.0f into it), feet %.1f m over its, %d BETA round it%s at %.1f s" % [
				"me" if me else m.callsign, c["id"], part, sp0, vn, ry, mass, ": KNOCKED FLAT" if mass >= G_MASS_N and vn >= G_FLAT_V else "", mission_t])
		return true
	# Deflected: it hurts (the legs over its body: they clip it), it staggers, and it flies on.
	var high := ry > Swarm.G_BODY_Y - 1.0
	var dmg := (CLAW_DMG0 + (vn - CLAW_SAFE) * CLAW_DMG) if part == "claw" else maxf(vn - G_BODY_SAFE, 0.0) * G_BODY_DMG
	dmg = minf(maxf(dmg, 0.0), G_SKIM_DMG_MAX)
	_tsf_hurt(m, slot, "legs" if high else "torso", dmg, "GRAPPLER-CLASS", -n, vn)
	var them := 0.0
	var what := ""
	if part == "body" and vn >= G_KNOCK_V and Swarm.balive(c) and not Swarm.bfx(c, Swarm.X_DN, "dn"):
		var down := clampf(Swarm.DOWN_MIN + (vn - G_KNOCK_V) * G_DOWN_V, Swarm.DOWN_MIN, Swarm.DOWN_MAX)
		them = minf(maxf(vn - G_BODY_SAFE, 0.0) * G_HURT, G_HURT_MAX)
		if them > 0.0:
			swarm.hit(c, them, Vector3.ZERO, slot)
		if Swarm.balive(c):
			swarm.knock_g(c, -n, down)
		what = ", it went over for %.1f s" % down
	var k := clampf(vn / 60.0, 0.25, 1.0)
	var dist: float = 0.0 if me else m.pos.distance_to(player.pos)
	sfx.play("g_swipe_hit" if part == "claw" else "hit_flesh", clampf(-12.0 + vn * 0.3, -12.0, 0.0), 0.08, dist, 0.85)
	sfx.play("crest_clang", clampf(-18.0 + vn * 0.25, -18.0, -6.0), 0.1, dist, 0.7)
	var hit_at: Vector3 = m.pos + Vector3(0, 8.0, 0) - n * 3.0
	if me:
		player.jolt.emit(clampf(0.5 + vn / 40.0, 0.5, 1.5))  # (the camera kick)
		var local := player.basis().inverse() * n
		var cpit = Game.weapons.cockpit if Game.weapons != null else null
		if cpit != null:
			cpit.head_vel += local * (0.35 + 0.8 * k) * Game.settings.get("shake", 1.0)  # (thrown off the side it hit)
		if Game.weapons != null and Game.weapons.model != null:
			Game.weapons.model.impact(0.4 + 0.5 * k, -local)
	else:
		(m as Wingman).model.impact(0.4 + 0.5 * k, Basis(Vector3.UP, (m as Wingman).yaw).inverse() * (hit_at - m.pos - Vector3(0, 8.0, 0)).normalized())
		(m as Wingman).stress += 2.0 + 4.0 * k
	if _body_log or shots_dir != "":
		LogBatch.out("GCONTACT %s SKIM off grappler #%d's %s at %.0f m/s (%.0f into it), feet %.1f m over its: %.0f m/s on, %.0f damage to the %s%s at %.1f s" % [
			"me" if me else m.callsign, c["id"], "crown" if ry > Swarm.G_NECK_Y else ("shoulders" if ry > Swarm.G_BODY_Y else part), sp0, vn, ry,
			Vector2(m.vel.x, m.vel.z).length(), dmg, "legs" if high else "hull", what, mission_t])
	return true


func _body_blow(m, slot: int, c: Dictionary, n: Vector3, part: String, vn: float, front: float) -> bool:
	var me: bool = m == player
	var kind: String = Swarm.bkind(c)
	var dist: float = 0.0 if me else m.pos.distance_to(player.pos)
	var dmg := 0.0
	var them := 0.0
	var what := ""
	match part:
		"claw":
			# Into the rock clubs: they're braced for it.
			dmg = CLAW_DMG0 + (vn - CLAW_SAFE) * CLAW_DMG if vn > CLAW_SAFE else 0.0
			_tsf_hurt(m, slot, "torso", dmg, "GRAPPLER-CLASS", -n, vn)
			sfx.play("g_swipe_hit", clampf(-10.0 + vn * 0.35, -10.0, 0.0), 0.08, dist, 0.9)
			sfx.play("crest_clang", clampf(-16.0 + vn * 0.3, -16.0, -4.0), 0.1, dist, 0.6)
			if me:
				player.jolt.emit(clampf(0.5 + vn / 25.0, 0.5, 1.8))
		"body":
			dmg = maxf(vn - G_BODY_SAFE, 0.0) * G_BODY_DMG
			_tsf_hurt(m, slot, "torso", dmg, "GRAPPLER-CLASS", -n, vn)
			if vn >= G_KNOCK_V:
				var down := clampf(Swarm.DOWN_MIN + (vn - G_KNOCK_V) * G_DOWN_V, Swarm.DOWN_MIN, Swarm.DOWN_MAX)
				them = minf(maxf(vn - G_BODY_SAFE, 0.0) * G_HURT, G_HURT_MAX)
				if them > 0.0:
					swarm.hit(c, them, Vector3.ZERO, slot)  # (before it's down: the impact itself isn't doubled)
				if Swarm.balive(c):
					swarm.knock_g(c, -n, down)
				what = ", KNOCKED OVER for %.1f s" % down
			sfx.play("ground_hit", clampf(-10.0 + vn * 0.35, -10.0, 2.0), 0.08, dist, 0.7)
			sfx.play("hit_flesh", clampf(-12.0 + vn * 0.3, -12.0, -2.0), 0.1, dist, 0.6)
			if me:
				player.jolt.emit(clampf(0.4 + vn / 30.0, 0.4, 1.6))
		_:
			# Its softer flanks and rear: you bounce off.
			dmg = maxf(vn - D_REAR_SAFE, 0.0) * D_REAR_DMG
			them = maxf(vn - D_REAR_SAFE, 0.0) * D_REAR_HURT
			_tsf_hurt(m, slot, "torso", dmg, "DESTROYER-CLASS", -n, vn)
			if them > 0.0:
				swarm.hit(c, them, Vector3.ZERO, slot)
			sfx.play("hit_flesh", clampf(-12.0 + vn * 0.35, -12.0, 0.0), 0.1, dist, 0.55)
			if me:
				player.jolt.emit(clampf(0.3 + vn / 30.0, 0.3, 1.4))
	if shots_dir != "":
		LogBatch.out("BODY %s into %s #%d's %s at %.1f m/s (front %.2f) at %.1f s: %.0f damage to the TSF, %.1f to it (hp %.1f)%s" % [
			"me" if me else m.callsign, kind, c["id"], part, vn, front, mission_t, dmg, them, float(Swarm.bhp(c)), what])
	return true


func _tsf_hurt(m, slot: int, part: String, dmg: float, cause: String, dir: Vector3, vn := 0.0) -> void:
	if dmg <= 0.0:
		return
	if m == player and dmg >= PilotMech.HIT_NOTE_MIN:
		# (your own collision, not its attack: said so, and how fast you hit it)
		player.note_hit("RAN INTO A %s - %d KM/H" % [cause, roundi(vn * 3.6)])
	if m == player and story != null and story.tough:
		dmg = minf(dmg, 20.0)  # (test runs only: --tough, the autopilot flying into a body at NOE speed)
	if m == player:
		player.take_damage(part, dmg, cause, dir)
	else:
		(m as Wingman).take_damage(part, dmg, "ram")
	Game.add_stat(slot, "dmg", minf(dmg, 150.0))


## A BETA attack landed. The Destroyer flattens anything low; the rest break parts.
## Which way the blow came from: toward the nearest active BETA (front/back armour).
func _attacker_dir() -> Vector3:
	var c: Dictionary = swarm.nearest_active(player.pos, 30.0)
	return Vector3.ZERO if c.is_empty() else Swarm.bpos(c) - player.pos


func _on_player_hit(part: String, amount: float, kind: String) -> void:
	if not player.alive:
		return
	if kind == "grappler_pounce_on" or kind == "grappler_pounce":
		_pounce_hit(kind)  # (before the sword's and the shield's defend: the pounce isn't a blow they turn)
		return
	var raw := amount
	if sword != null and player.phase == "mech":
		if kind == "destroyer_ram" and sword.brace_ram(part):
			return
		amount = sword.defend(kind, amount)
		if amount <= 0.0:
			return
	if shield != null and player.phase == "mech" and not kind.begins_with("destroyer"):
		amount = shield.defend(kind, raw, amount)  # (the Type-92: the block, or the sword's guard through it)
	if shield != null and kind.begins_with("destroyer") and shield.destroyer_shove(kind, part):
		return  # (THE SHOVE: taken on the Type-92, thrown aside, not down)
	if embark:
		embark.last_combat = mission_t
	var blow := Swarm.grapple_blow(part, amount)  # (a Grappler's swipe / slam as one blow's damage)
	if player.phase != "mech":
		if kind == "blast":
			player.kill("CAUGHT IN BLAST")
		elif player.phase == "pod":
			# The pod's armour takes it (for a while); a Destroyer-class going over it at a run
			# crushes it under foot (Swarm._under_foot: 999), at a crawl it caves part of it in.
			last_resort.pod_hit(amount if kind.begins_with("destroyer") else minf(blow, 70.0), kind)
		else:
			last_resort.eaten(kind)  # out of the machine there's nothing between you and them
		return
	if kind == "blast":
		sfx.play("shell_blast", 0.0, 0.05)
		if amount >= PilotMech.HIT_NOTE_MIN:
			player.note_hit("CAUGHT IN A BLAST")
		player.take_damage(part, amount, "CAUGHT IN BLAST")
		return
	if player.downed and kind.begins_with("destroyer") and not last_resort.breach_hold 			and not (story != null and story.tough) and player._dimp_t <= 0.0:
		# A Destroyer-class going over a machine lying in the dirt: crushed flat, cockpit and all.
		last_resort.hull_sound("hull_tear", 6.0)
		sfx.play("trample", 4.0, 0.05)
		player.jolt.emit(1.5)
		player.note_hit("CRUSHED BY A DESTROYER-CLASS")
		player.kill("DESTROYER-CLASS")
		return
	if player.downed and kind == "grappler_slam" and mission_t - _gswat_t < G_SWAT_GRACE:
		# Just swatted down (the blow that would have killed it): the clubs beat at the hull, the
		# hatch going fast, but not the instant crush (LJ round 3 report #2: the beating plays out).
		last_resort.hull_sound("hull_tear", 4.0)
		sfx.play("g_slam_hit", 2.0, 0.06)
		player.jolt.emit(1.4)
		_grapple_log([], "SLAM (down, swatted: the hatch)")
		last_resort.breach = maxf(last_resort.breach * 0.6, 0.001)
		return
	if player.downed and kind == "grappler_slam":
		# A Grappler-class bringing its clubs down on a machine lying in the dirt: the hull caves
		# in (a damaged one is crushed, cockpit and all) and the breach is most of the way there.
		last_resort.hull_sound("hull_tear", 6.0)
		sfx.play("g_slam_hit", 4.0, 0.06)  # (the clubs coming down on the hull)
		player.jolt.emit(1.6)
		player.take_damage("torso", Swarm.SLAM_DOWN_TORSO, "GRAPPLER-CLASS")
		_grapple_log([["torso", Swarm.SLAM_DOWN_TORSO]], "SLAM (down)")
		if player.alive:
			last_resort.breach = maxf(last_resort.breach * 0.4, 0.001)
		return
	if player.downed and kind == "warrior":
		return  # (Soldier-class at the hatch: their slow work is LastResort's breach crew, not per bite)
	if player.downed:
		# Lying there: a blow goes into the chest armour, then the hatch (LastResort.downed_blow).
		# Jaws chomping into the hull plating (the grind loop and wrenched plates: LastResort).
		last_resort.hull_sound("metal_chomp", 4.0)
		if kind == "grappler":
			sfx.play("g_swipe_hit", -2.0, 0.06)
		player.jolt.emit(0.4)
		# (kept above zero here: the breach itself is called from LastResort.update)
		last_resort.breach = maxf(LastResort.downed_blow(player.parts, last_resort.breach, blow, player.part_max("torso")), 0.001)
		return
	if story != null and story.tough and kind.begins_with("destroyer"):
		kind = "tank"  # (test runs only: --tough keeps the autopilot alive to see every beat)
		amount = 20.0
		part = "legs"
	if player.noe and (kind.begins_with("destroyer") or kind.begins_with("grappler")):
		# A Destroyer- or Grappler-class blow knocks you out of NOE, back upright on the units (the Developer 2026-11-17:
		# NOE's ground-hugging assist kept flying back into a charging Destroyer, "ping ponged" off it)
		player.set_noe(false)
	if kind == "destroyer_ram" or kind == "destroyer_top":
		_destroyer_blow(part, amount, kind)
		return
	if player.pinned or player.rise_t > 0.0:
		player.stun_hit()  # (knocked flat by a Destroyer-class: anything at it keeps it down)
	match kind:
		"destroyer_clip":
			sfx.play("trample", 0.0)
			player.note_hit("CLIPPED BY A DESTROYER-CLASS")
			player.take_damage("legs", 35.0, "DESTROYER-CLASS")
			player.knock_down("DESTROYER-CLASS", "ram")  # (clipped in passing: thrown the way the shove takes it)
			return
		"destroyer":
			sfx.play("trample", 0.0)
			player.note_hit("TRAMPLED BY A DESTROYER-CLASS")
			player.jolt.emit(1.5)
			player.kill("DESTROYER-CLASS")
			return
		"ram_tank":
			# A Tank-class burst under it at speed (Swarm._contact): a thump through the frame, and
			# the machine staggers, losing speed for every one it ploughs through.
			player.jolt.emit(clampf(0.25 + amount * 0.06, 0.25, 1.0))
			player.vel -= Vector3(player.vel.x, 0.0, player.vel.z) * Swarm.RAM_STAGGER
			player.take_damage(part, amount, DeathCause.for_kind("ram_tank"))
			return
		"grappler", "grappler_slam":
			# Swarm._grapple_hit: a swipe ("swipe_l" / "swipe_r", amount its share) clips the arm on
			# that side, the hull's flank and maybe the head, and throws the machine sideways; a
			# slam crushes the torso and both legs and puts it down, always.
			var slam := kind == "grappler_slam"
			var hits: Array = Swarm.grapple_parts(part, amount) if part == "slam" or part.begins_with("swipe") \
				else [[part, amount]]  # (anything older: as it came)
			sfx.play("g_slam_hit" if slam else "g_swipe_hit", 4.0 if slam else 2.0, 0.06)  # (steel buckling under the club)
			radio.event("grappler", false, true)
			_me("me_grappler", 30.0)
			player.note_hit("GRAPPLER-CLASS SLAM" if slam else "GRAPPLER-CLASS SWIPE")
			var torso0 := player.part_ratio("torso")
			var airborne := not player.grounded
			var saved := false
			for h in hits:
				if player.alive:
					saved = _grapple_take(String(h[0]), float(h[1]), slam, torso0) or saved
			_grapple_log(hits, ("SLAM" if slam else "SWIPE %s" % part) + (" (would have killed: knocked down instead)" if saved else ""))
			if not player.alive:
				return
			if slam:
				player.jolt.emit(1.8)
				_feed_static = maxf(_feed_static, 0.4)  # (a brief burst of static as the clubs land: gone in a blink, the Developer 2026-10-16 / 10-28)
				player.knock_down("GRAPPLER-CLASS", "slam")  # (crushed flat on its face)
				# (put down by a Grappler: the beating plays out before a downed slam can crush it, G_SWAT_GRACE)
				_gswat_t = mission_t
				if swarm.grapp_log:
					_gswat_report("slammed " + ("in the air" if airborne else "on its feet"), saved, true)
				return
			var club := Vector3.ZERO
			if part.begins_with("swipe"):
				# The knock: thrown sideways the way the club went, and staggered (speed lost).
				club = player.flat_right() * Swarm.swipe_shove(part, amount)
				player.vel -= Vector3(player.vel.x, 0.0, player.vel.z) * Swarm.SWIPE_STAGGER
				player.vel += club
				player.jolt.emit(1.1 * amount)
			if airborne or saved:
				# (LJ round 3, report #2: hovering 11 m over a Laser-class group, the swipes of three
				# Grapplers took the hull from full to nothing in seconds, the machine never on the ground.
				# A club that connects in the air swats it out of the sky, flat on its back (stunned: it can
				# heave itself up if nothing's on it, anything at it keeps it down); a blow that would have
				# finished the hull puts it down for good instead: the beating is LastResort's.)
				if saved:
					player.knock_down("GRAPPLER-CLASS", "swipe", club)
					_gswat_t = mission_t
				elif airborne:
					# Knocked off line (the Developer 2026-12-06: the old throw, rolled 180 inverted, "a bit silly, change to
					# something more realistic"): batted sideways the way the club went and lurched over with it, about
					# 25-40 deg of roll, the controls gone for a moment till the units catch it and the flight code levels it.
					# Hitting the ground still lands it (PilotMech._tumble_step).
					var sgn := 1.0 if club.dot(player.flat_right()) >= 0.0 else -1.0
					var hard := clampf(amount, 0.4, 1.0)
					player.throw_tumble(club * 0.6 + Vector3(0, randf_range(1.0, 2.5) * hard, 0), -sgn * randf_range(0.9, 1.3) * hard,
						randf_range(0.5, 0.7), "GRAPPLER-CLASS")
				else:
					player.stun(G_SWAT_STUN, "swipe", club)
				if swarm.grapp_log and (saved or not airborne):
					_gswat_report("swiped " + ("in the air" if airborne else "on its feet"), saved, saved)
			elif player.grounded and (player.part_ratio("l_leg") + player.part_ratio("r_leg")) * 0.5 < 0.35:
				player.knock_down("GRAPPLER-CLASS", "swipe", club)  # on bad legs, a blow like that puts it down (the club's way)
			return
		_:
			sfx.play("hit_flesh", -8.0)
	player.take_damage(part, amount, DeathCause.for_kind(kind), _attacker_dir())  # (tank / warrior / ram: the label of what killed it; else OVERRUN)
	if mission_t - _hit_said_t > 12.0 and amount >= 6.0:
		_hit_said_t = mission_t
		if randf() < 0.5:
			_me("me_hit", 0.0)
		else:
			radio.event("hit", true)



## A Destroyer-class blow on this machine (DestroyerImpact, via PilotMech.destroyer_impact): what
## it did, felt and heard (the hull, the trample, the jolt), and called: the damage report on the
## HUD (LastResort.banner: a leg severed, knocked flat, crippled), the pilot's own line.
func _destroyer_blow(part: String, amount: float, kind: String) -> void:
	var was := player.parts.duplicate()
	player.note_hit("DESTROYER-CLASS CHARGE" if kind == "destroyer_ram" else "TRAMPLED BY A DESTROYER-CLASS")
	var b := player.destroyer_impact(kind, part, amount)
	if b < 0:
		player.hits.pop_back()  # (nothing came of it: no callout)
		player.hit_by_n -= 1
		return
	var lost := []
	for pn in ["l_leg", "r_leg"]:
		if float(was[pn]) > 0.0 and float(player.parts[pn]) <= 0.0:
			lost.append(pn)
	sfx.play("trample", [-2.0, 2.0, 5.0][b], 0.05)
	if b >= 1 or not lost.is_empty():
		last_resort.hull_sound("hull_tear" if b == 2 else "metal_twist", 6.0 if b == 2 else 3.0)
		audio.thump(1.0 if b == 2 else 0.7)
	player.jolt.emit([1.0, 1.6, 1.9][b])
	hud.white = maxf(hud.white, [0.15, 0.35, 0.6][b])
	var rep := ""
	if not player.alive or last_resort.crushing():
		pass  # (dead, or run down and the cockpit caving in, PilotMech.kill: nothing to report)
	elif player.downed:
		rep = "CRIPPLED: EJECT / SELF-DESTRUCT"
	elif lost.size() == 2:
		rep = "LEGS: BOTH SEVERED"
	elif lost.size() == 1:
		rep = "LEGS: %s SEVERED" % ("L-LEG" if lost[0] == "l_leg" else "R-LEG")
	elif b == 1:
		rep = "KNOCKED DOWN - GET CLEAR"
	elif float(was["l_leg"]) - float(player.parts["l_leg"]) + float(was["r_leg"]) - float(player.parts["r_leg"]) >= 25.0:
		rep = "LEGS DAMAGED"
	if rep != "":
		last_resort.banner = rep
		last_resort.banner_t = 4.0
	if player.alive and not player.downed:
		if not lost.is_empty():
			_me("me_limb", 8.0)
		elif b == 1:
			_me("me_hit", 6.0)
	if shots_dir != "" or swarm._dlog or _dimpact_log:
		var dl := ""
		for pn in ["torso", "head", "l_arm", "r_arm", "l_leg", "r_leg", "l_jump", "r_jump", "l_pintle", "r_pintle"]:
			if player.parts.has(pn) and float(was[pn]) != float(player.parts[pn]):
				dl += " %s -%.0f (%.0f)" % [pn, float(was[pn]) - float(player.parts[pn]), float(player.parts[pn])]
		LogBatch.out("DIMPACT me %s at %.1f s:%s -> %s%s%s%s" % [DestroyerImpact.band_name(kind, amount), mission_t, dl,
			"KIA" if not player.alive else ("DOWN FOR GOOD" if player.downed else ("FLAT %.1f s" % player.stun_t if player.pinned else "ON ITS FEET")),
			" crippled" if player.crippled() and player.alive else "", (" [%s]" % rep) if rep != "" else "", " cause %s" % player.cause if not player.alive else ""])


## --grapplog (the grappler_hover_swat QA job): what a Grappler blow did to a machine it put down, and
## 1 s later whether it's alive and down with the beating under way (GSWAT PASS / FAIL).
func _gswat_report(how: String, saved: bool, down: bool) -> void:
	LogBatch.out("GSWAT %.1f %s%s: %s, torso %.0f" % [mission_t, how, " (the blow would have killed)" if saved else "",
		"down for good (LastResort)" if down else "knocked flat (stunned)", float(player.parts["torso"])])
	get_tree().create_timer(1.0).timeout.connect(func():
		var ok: bool = player.alive and ((player.downed and last_resort.breach > 0.0) or (not down and player.pinned))
		LogBatch.out("GSWAT %s: 1 s later alive %s downed %s pinned %s breach timer %.1f s (the beating)" % ["PASS" if ok else "FAIL", player.alive, player.downed, player.pinned, last_resort.breach]))


func _grapple_take(part: String, amount: float, slam: bool, torso0: float) -> bool:
	var into := part
	if not part.ends_with("_pintle") and player.parts.has(part) and float(player.parts[part]) <= 0.0:
		into = "torso"  # (nothing left there: PilotMech._hit_part sends it into the hull)
	DeathLog.note(player, "GRAPPLER SLAM" if slam else "GRAPPLER SWIPE", part)  # (marks the blow; the hit lines below are its parts)
	var standing: bool = player.grounded and not player.pinned and player.rise_t <= 0.0  # (on its feet: knocked flat, it goes down for good instead)
	if into == "torso" and not (slam and standing and torso0 < GRAPPLE_LETHAL_BELOW) and not player.invuln:
		var floor_hp := player.part_max("torso") * GRAPPLE_FLOOR
		var left := float(player.parts["torso"])
		if left - amount <= 0.0:
			player.take_damage(part, maxf(left - floor_hp, 0.0), "GRAPPLER-CLASS")
			return true
	player.take_damage(part, amount, "GRAPPLER-CLASS")
	return false


func _grapple_log(hits: Array, what: String) -> void:
	if not swarm.grapp_log:
		return
	var out := ""
	for h in hits:
		out += " %s %.0f" % [h[0], h[1]]
	LogBatch.out("GDMG me %s:%s -> torso %.0f l_arm %.0f r_arm %.0f head %.0f legs %.0f/%.0f downed %s" % [what, out,
		player.parts["torso"], player.parts["l_arm"], player.parts["r_arm"], player.parts["head"], player.parts["l_leg"], player.parts["r_leg"], player.downed])


## Downed: the clingers not in the cockpit crew (all but LastResort.TANK_SLOTS of those on the torso):
## they eat the parts they hold; the crew works the breach.
static func _off_cockpit(spots: Array) -> Array:
	var out := []
	var crew := 0
	for s in spots:
		if s == "torso" and crew < LastResort.TANK_SLOTS:
			crew += 1
			continue
		out.append(s)
	return out


func bite_parts(who, spots: Array) -> void:
	var n := {}
	for s in spots:
		n[s] = int(n.get(s, 0)) + 1
	var log := ""
	var ck := swarm.cling_k(int(who.slot))  # (a mod's BETA classes among them: 1 without)
	for s in n:
		_bite_q.append([who, s, float(CLING_BITE.get(s, 0.8)) * int(n[s]) * ck])
		if shots_dir != "":
			log += "  %s x%d -%.1f (%.0f left)" % [s, n[s], float(CLING_BITE.get(s, 0.8)) * int(n[s]), float(who.parts[s])]
	if log != "":
		LogBatch.out("BITES %s at %.1f s:%s" % [String(who.get("callsign")) if who.get("callsign") != null and who != player else "me", mission_t, log])


func _bite_drain() -> void:
	var k := 0
	while k < BITES_PER_TICK and not _bite_q.is_empty():
		var b: Array = _bite_q.pop_front()
		var who = b[0]
		if not is_instance_valid(who) or not who.alive:
			continue
		who.take_damage(String(b[1]), float(b[2]), DeathCause.LABEL["tank"])
		k += 1


## Tank-class clinging to the hull bite into it; Tsukikage shoots them off one at a time;
## flying fast enough tears them away.
func _latch_effects(dt: float) -> void:
	var _lq := Hitch.t()  # (--cpuprof / --hitchlog: weap.latchfx.*)
	if not _bite_q.is_empty():
		_bite_drain()
	# Host: a wingman picks BETA off each pilot they cling to, one every 1.6 s.
	if Net.is_host():
		# (every 0.8 s: a pinned pilot is helped first and twice as fast, the rest every 1.6 s)
		_peel_t -= dt
		if _peel_t <= 0.0:
			_peel_t = 0.8
			_peel_n += 1
			for s0 in _latched_since.keys():
				if not swarm.latched.has(s0) or (swarm.latched[s0] as Array).is_empty():
					_latched_since.erase(s0)
			for slot in swarm.latched.keys():
				if not (swarm.latched[slot] as Array).is_empty() and not _latched_since.has(slot):
					_latched_since[slot] = mission_t
				if allies.is_ally_slot(slot):
					continue  # (allied vehicles: the Tank-class on them are theirs to suffer)
				var pin := _pinned(slot)
				if not pin and _peel_n % 2 == 1:
					continue
				if _wingman(slot) and not _wingman(slot).downed and not pin:
					continue  # AI shake their own off (unless they're down or pinned); you can shoot them off
				var t = player if slot == Net.my_slot else (remotes.get(slot) if remotes.has(slot) else _wingman(slot))
				if t == null:
					continue
				# Only a wingman that can really make the shot: in rifle range and in sight (Wingman.peel_helper).
				# A wingmate being eaten: a mate in jump mode turns onto them to make it (the Developer 2026-10-17:
				# "02 is being eaten, 05 is just standing around watching"); the player's own peel as before.
				var mate := _wingman(slot) != null
				var turn_to: bool = mate or pin or mission_t - float(_latched_since.get(slot, mission_t)) >= PEEL_WAIT
				if mate and (not _wingman(slot).alive or _wingman(slot).down_fatal or (swarm.latched[slot] as Array).is_empty()):
					continue  # (the dead are past helping, and the story's scripted end (down_fatal) is its own; nothing on them to shoot off)
				var helper := Wingman.peel_helper(t.pos + Vector3(0, 6, 0), slot, turn_to, not mate)
				if helper == null:
					continue
				if turn_to:
					helper.peel_shot(t.pos + Vector3(0, 6, 0))
					if not helper.peel_bears(t.pos + Vector3(0, 6, 0)):
						continue  # (still turning onto them: the shot next time round)
				if swarm.shake_off(slot, 1) > 0:
					if slot == Net.my_slot:
						CharMemory.cover(helper.slot)
					weapons.wingman_fire(helper.pos + Vector3(0, 8, 0), t.pos + Vector3(0, 6, 0), 0.0, helper.slot)
	_lq = Hitch.lap2("weap.latchfx.peel", _lq)
	if Net.is_host():
		# The AI wing are eaten the same way (host: their damage is its own to apply).
		_wbite_t -= dt
		if _wbite_t <= 0.0:
			_wbite_t = 1.0
			for w in Game.wing:
				if w is Wingman and w.latched > 0 and w.alive and w.phase == "mech":
					bite_parts(w, _off_cockpit(w.cling_spots) if w.downed else w.cling_spots)
					swarm.clingers_move(w.slot, w.downed, w.parts)  # (to the chest when down, or off a part they've finished)
			_wreck_tick()
	_lq = Hitch.lap2("weap.latchfx.wbite", _lq)
	if player.latched <= 0 or not player.alive:
		return
	_bite_t -= dt
	if _bite_t <= 0.0:
		_bite_t = 1.0
		# Each one eats the part it holds (Swarm.CLING_PARTS): a leg until it gives, a jump unit's
		# thrust, an arm and its gun, the head's sensors, the hull. Downed, they're peeling the hull
		# toward the pilot instead (the breach timer).
		bite_parts(player, _off_cockpit(cling_spots) if player.downed else cling_spots)
		_lq = Hitch.lap2("weap.latchfx.pbite", _lq)
		if swarm.authority:
			swarm.clingers_move(player.slot, player.downed, player.parts)
		_lq = Hitch.lap2("weap.latchfx.pmove", _lq)
		sfx.play("latch", -10.0, 0.12)
		_lq = Hitch.lap2("weap.latchfx.psfx", _lq)
	_wind_t -= dt
	# Speed tears them off: flying fast, or skating hard on the ground (a chance every 1.2 s: PilotMech.SPEED_TEAR_*).
	var tear := player.speed_kmh() > PilotMech.SPEED_TEAR_KMH or (not player.noe and player.grounded and player.speed_kmh() > PilotMech.SPEED_TEAR_GROUND_KMH)
	if tear and _wind_t <= 0.0:
		_wind_t = PilotMech.SPEED_TEAR_EVERY
		if randf() < PilotMech.SPEED_TEAR_CHANCE:  # (a sure one every 1.2 s until 2026-11-11: NOE shed them as fast as they latched)
			_on_player_shook(1)


static var _jolt_log := "--joltlog" in OS.get_cmdline_user_args()  # (tests: every jolt and the shake it leaves: JOLT lines)


func _on_jolt(s: float) -> void:
	cockpit.jolt(s)
	if _jolt_log:
		print("JOLT %.2f at %.2f: trauma %.2f" % [s, mission_t, cockpit.trauma])
	if SeawallSite.tunnel_at(player.pos.x, player.pos.z, player.pos.y) == -INF:  # (the catapult's rail hammering down a launch tube: the shake, no collision thump; the Developer 2026-11-09)
		audio.thump(s)


func _on_laser_charge(_group: int) -> void:
	# Tsukikage sees the Laser-class charge on One and screams at them to get down: after the same
	# beat as the ceiling calls (_mission: CEIL_CALL_DELAY; the charge runs 2.5 s), and only if it's
	# still charging by then (a brush of the line isn't screamed at: the Developer 2026-10-16).
	if mission_t - _bark_t > DESCEND_GAP and _descend_t < 0.0:
		_descend_t = mission_t


## A Laser-class group confirmed in flight (spotted, or it fired: LaserNet.confirm_blob): the call on
## the radio and the HUD's word; the displayed ceiling drops over it from now on. (A story's secret
## Laser-class stay its own business until its "lasers_known" cue: Story._advisory_tick.)
func _on_lasers_confirmed(_blob: int, how: String) -> void:
	if hud.lasers_unknown or how == "reported":
		return
	hud.toast("LASER-CLASS CONFIRMED - CEILING DOWN" if how == "spotted" else "LASER-CLASS FIRING - CEILING DOWN", 3.0)
	if lasers.reveal_on_fire:
		return  # (reveal on fire: the call is the reveal's, _on_lasers_revealed)
	if mission_t - _confirm_call_t > 20.0:
		_confirm_call_t = mission_t
		radio.event("st_sj_02_found", true, true)  # "Got them! Laser-class, confirmed!" (no 02 to say it: the HUD alone)


## Reveal on fire (LaserNet.reveal_blob; LASERJAGD's satellites only track the wave's area): a Laser-class group
## gave itself away firing (or is in plain sight). It's on the HUD from now on, and the waypoint goes to the
## nearest one revealed. The wing calls it ("Got them! Laser-class, confirmed!"), at most every 20 s.
func _on_lasers_revealed(_blob: int, how: String) -> void:
	if hud.lasers_unknown:
		return
	hud.toast("LASER-CLASS GROUP FIRING - MARKED" if how == "fired" else "LASER-CLASS GROUP IN SIGHT - MARKED", 3.0)
	if mission_t - _confirm_call_t > 20.0:
		_confirm_call_t = mission_t
		radio.event("st_sj_02_found", true, true)


func _on_strike(_site: Vector3) -> void:
	cockpit.flash = 0.8
	hud.white = 0.8
	audio.strike()
	cockpit.jolt(1.4)
func _wreck_tick() -> void:
	for slot in swarm.latched.keys():
		if allies.is_ally_slot(slot) or (swarm.latched[slot] as Array).is_empty():
			_wreck_t.erase(slot)
			continue
		var t = player if slot == Net.my_slot else (remotes.get(slot) if remotes.has(slot) else _wingman(slot))
		if t == null or t.alive:
			_wreck_t.erase(slot)
			continue
		if not _wreck_t.has(slot):
			_wreck_t[slot] = mission_t
		elif mission_t - float(_wreck_t[slot]) >= WRECK_LET_GO:
			_wreck_t.erase(slot)
			var n: int = swarm.release(slot, t.pos)
			LogBatch.out("WRECK %.1f slot %d dead: %d off it, hunting on" % [mission_t, slot, n])


## --downlog: every half second, each downed or dead TSF still in its machine: how far it has
## moved since it went down, its ground speed, its height off the terrain and how far its
## drawn hull is off the slope (the model's up against the terrain normal).
func _log_downed() -> void:
	var half := int(mission_t * 2.0) != int((mission_t - get_physics_process_delta_time()) * 2.0)
	var all: Array = [player]
	all.append_array(Game.wing)
	for t in all:
		var down: bool = t.phase == "mech" and (not t.alive or t.downed)
		if not down:
			continue
		var pos: Vector3 = t.pos
		if not _down_at.has(t):
			_down_at[t] = pos
		if not half:
			continue
		var from: Vector3 = _down_at[t]
		var model: Node3D = player_model if t == player else t.get("model")
		var tilt := 0.0
		if model != null:
			tilt = rad_to_deg(model.global_basis.y.normalized().angle_to(Terrain.normal(pos.x, pos.z)))
		LogBatch.out("DOWNLOG %.1f %s %s moved %.2f m  speed %.2f m/s  agl %.2f m  off-slope %.1f deg  slope %.1f deg" % [mission_t,
			"ME" if t == player else String(t.callsign), "dead" if not t.alive else "downed", Vector2(pos.x - from.x, pos.z - from.z).length(),
			Vector2(t.vel.x, t.vel.z).length(), pos.y - Terrain.height(pos.x, pos.z), tilt, rad_to_deg(Terrain.normal(pos.x, pos.z).angle_to(Vector3.UP))])


func _wd_keys_tick() -> void:
	if _wd_keys.is_empty():
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--wd-keys="):
				_wd_keys = Array(a.substr(10).split(","))
		if _wd_keys.is_empty():
			_wd_keys = [""]  # (none asked: never look again)
	if _wd_keys == [""]:
		return
	if _wd_keys_t0 < 0.0:
		if story == null or story.ss == null or not story.ss.winding_down():
			return
		_wd_keys_t0 = mission_t
		LogBatch.out("WDKEYS wind-down began at %.1f s (prompt \"%s\")" % [mission_t, hud.prompt_text])
	while _wd_keys.size() > 0 and _wd_keys[0] != "" and mission_t - _wd_keys_t0 >= float(String(_wd_keys[0]).get_slice("@", 1)):
		var kn := String(_wd_keys.pop_front()).get_slice("@", 0)
		var kc := OS.find_keycode_from_string(kn)
		for down in [true, false]:
			var ev := InputEventKey.new()
			ev.keycode = kc
			ev.physical_keycode = kc
			ev.pressed = down
			Input.parse_input_event(ev)
		var rl: bool = (weapons.guns["arms"] as Array).any(func(g): return float(g.get("reload", 0.0)) > 0.0)
		LogBatch.out("WDKEYS %s pressed at %.1f s (wind-down +%.1f s): winding down %s, debrief up %s, a rifle reloading %s" % [kn, mission_t, mission_t - _wd_keys_t0,
			story.ss.winding_down(), not hud.results.is_empty(), rl])
	if _wd_keys.is_empty():
		_wd_keys = [""]


func _make_fp_ghost(liv: Dictionary) -> void:
	if _fp_ghost != null and is_instance_valid(_fp_ghost):
		_fp_ghost.queue_free()
	_fp_ghost = null
	if player_model == null or player_model.style == FP_GHOST_STYLE or not MechModel.is_v3(player_model.style) or "--fp-own-sword" in OS.get_cmdline_user_args():
		return
	_fp_ghost = MechModel.new(Color.WHITE, Color.WHITE, true, liv, Net.my_slot, FP_GHOST_STYLE)
	_fp_ghost.name = "FpSwordGhost"
	_fp_ghost.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_fp_ghost.visible = false
	_fp_ghost.trail_layer = 2  # (its slash trail is the cockpit's: the first-person arms' layer)
	world_root.add_child(_fp_ghost)


## The model the cockpit's sword is read from: the hidden Kagerou, brought in line with the machine first.
func _fp_sword_model() -> MechModel:
	if _fp_ghost == null or not is_instance_valid(_fp_ghost) or not _fp_ghost.is_inside_tree():
		return player_model
	var g := _fp_ghost
	var m := player_model
	g.global_transform = m.global_transform
	if g.shield_fitted != m.shield_fitted:
		MechV3.set_shield(g, m.shield_fitted)
	if g.hand_sword != m.hand_sword:
		g.hand_sword = m.hand_sword
		g.hand_sword_two = m.hand_sword_two
		MechV3.hold_hand_swords(g)
	g.sword_from = m.sword_from  # (which hand first: hold_sword puts it in that one; a reach across, the Developer 2026-11-18, the free hand)
	g.sword_draw_hand = m.sword_draw_hand
	if g.sword_held != m.sword_held or g.sword_two_hand != m.sword_two_hand:
		MechV3.hold_sword(g, m.sword_held, m.sword_two_hand)
	if m.sword_held and (g.sword_hand != m.sword_hand or g.sword_node() == null):
		_ghost_hand(g, m.sword_hand)
	if g.sword2_held != m.sword2_held:
		MechV3.hold_sword2(g, m.sword2_held)
	# Keep the cockpit's hidden sword rig on the same brace as the hull.
	g.half_guard = m.half_guard
	g.ram_load = m.ram_load
	g.ram_time = m.ram_time
	g.ram_drive = m.ram_drive
	g.ram_shield = m.ram_shield
	for k: String in FP_GHOST_COPY:
		var v = m.get(k)
		if v != null:
			g.set(k, v.duplicate() if v is Array else v)
	return g


## The cockpit's sword into hand h, its node with it. (hold_sword makes a missing one in the hand of the sword's own side, whatever hand
## was asked: a sword carried in the left hand with the right one empty is gripped by both, which puts it in the right, and if that
## came while the seat wasn't the view (boarding, the chase view) the cockpit looked for it in the right with the blade still in the left:
## none drawn till MMB twice. A player 2026-12-24, 0.7.10.)
func _ghost_hand(g: MechModel, h: int) -> void:
	var o := g.rifles[1 - h].get_node_or_null("sword")
	if o != null and g.rifles[h].get_node_or_null("sword") != null:  # (one in each: a stale one)
		g.rifles[1 - h].remove_child(o)
		o.queue_free()
		o = null
	g.sword_hand = 1 - h if o != null else h
	if o != null:
		MechV3.set_sword_hand(g, h)
	else:
		g._hands_state()


## The Type-79 seen from the seat (FpArms): the blade where the machine's own (hidden) model holds it,
## the first-person hands on its grip; nothing when it's stowed or the view is outside.
func _sword_fp() -> void:
	# (one trail a view: the cockpit's sword's in the seat, the machine's for the EXT CAM and the chase view. Both were drawn in both: a player
	# 2026-12-24, "shows 2 blades and 2 slash trails (in first person as well)")
	player_model.trail_layer = MoveCam.OWN_LAYER if fp_arms.visible and is_instance_valid(_fp_ghost) else 1
	var pm := _fp_sword_model() if sword.drawn and fp_arms.visible else player_model
	var held := sword.drawn and fp_arms.visible
	var sw := pm.sword_node()
	var ps = pm.style_state.get("pylon_sword")
	if held:
		pm._catch_up()
	# The blade in the hand (once the hand has it), the one still on the pylon coming over the shoulder.
	if held and sw != null and sw.visible:
		var k := 1.0  # (the first-person offset: eased in off the pylon, out going back onto it)
		if sword.act == "draw":
			k = SwordMoves.span(sword.u, SwordMoves.DRAW_TAKE, 0.85)
		elif sword.act == "sheathe":
			k = 1.0 - SwordMoves.span(sword.u, 0.15, 0.5)
		# (NOE: the brace is down at the hip, out of the sensor's sight: the cockpit's copy takes its own brace,
		# low in the corner on its side, the blade out and down 45 degrees: FpArms.sword_view)
		# (NOE's twin-blade spin, drill and buzzsaw: the machine's blades are swept out wider than the cockpit's arms reach, so
		# the cockpit's copy holds its own held-out brace, the blade level out to its side, rather than drifting out of the fist,
		# the Developer 2026-11-08: "the sword drifts out of the hand")
		var spin_fp := sword.act == "levi" or sword.act == "drill" or sword.act == "saw"
		var bs := smoothstep(0.25, 0.85, pm.stance) if sword.act == "" or sword.act == "guard" or sword.act == "sweep" or spin_fp else 0.0
		var side := -1.0 if pm.sword_brace & SwordMoves.BRACE_LEFT and not (spin_fp and pm.sword2_held) else 1.0
		fp_arms.sw_hand = pm.sword_hand
		var blade := sw.global_transform
		var palm := pm.rifles[0].global_position
		var hilt := pm.rifles[1].global_position
		if pm._sword_pose.has("half"):
			var w := float(pm._sword_pose.half)
			var grip := smoothstep(0.0, 0.25, w)
			palm = palm.lerp(blade * MechV3.half_sword_grip(w).origin, grip)
			hilt = hilt.lerp(blade * (Vector3.UP * MechV3.SWORD_UP), grip)
			# The seat's usual forward offset would push the blade through
			# the crest. Bring both hands and the blade into view together.
			var mid := fp_arms.to_local((palm + hilt) * 0.5) + fp_arms.SWORD_FP_OFFSET * k
			var shift := fp_arms.global_basis * Vector3(-mid.x, maxf(-1.25 - mid.y, 0.0), maxf(-6.2 - mid.z, 0.0)) * w
			blade.origin += shift
			palm += shift
			hilt += shift
		fp_arms.sword_view(true, blade, [palm, hilt], k, pm._sword_left, bs, side,
			pm.sword_brace & SwordMoves.BRACE_UP != 0 or spin_fp, sword.u if sword.act == "sweep" else -1.0)
	else:
		fp_arms.sword_view(false, Transform3D.IDENTITY, [])
	var s2 := pm.sword2_node()
	if fp_arms.visible and s2 != null and pm.sword2_in_hand():
		var k2 := 1.0
		if pm.sword2_act == "draw":
			k2 = SwordMoves.span(pm.sword2_u, SwordMoves.DRAW_TAKE, 0.85)
		elif pm.sword2_act == "sheathe":
			k2 = 1.0 - SwordMoves.span(pm.sword2_u, 0.15, 0.5)
		var spin2_fp := pm.sword2_act == "levi" or pm.sword2_act == "drill" or pm.sword2_act == "saw"  # (as the first's)
		var bs2 := smoothstep(0.25, 0.85, pm.stance) if pm.sword2_act == "" or pm.sword2_act == "sweep" or spin2_fp else 0.0
		fp_arms.sword2_view(true, s2.global_transform, pm.rifles[0].global_position, k2, bs2, pm.sword2_brace & SwordMoves.BRACE_UP != 0 or spin2_fp,
			pm.sword2_u if pm.sword2_act == "sweep" else -1.0)
	else:
		fp_arms.sword2_view(false, Transform3D.IDENTITY, Vector3.ZERO)
	var on_pylon := held and ps != null and (ps as Node3D).visible and pm.hand_sword == 0  # (a hand-carried sword: the pylon's spare isn't coming over)
	var dh := pm.sword_draw_hand  # (the free other hand reaching across for it, the Developer 2026-11-18; -1 the pylon's side's)
	fp_arms.py_i = dh if dh >= 0 else MechV3.sword_home(pm)  # (the arm on the sword's own side: a sword on the left pylon took the right hand off its shield. A player on 0.7.13, NDIV-9H)
	fp_arms.pylon_view(on_pylon, (ps as Node3D).global_transform if on_pylon else Transform3D.IDENTITY,
		pm.rifles[dh if dh >= 0 else MechV3.sword_home(pm)].global_position if on_pylon else Vector3.ZERO)  # (the hand on its pylon's side: the left's when the only sword's there)
	var in_hand := held and sw != null and sw.visible
	# (each hand as the weapons have it: a hand on the sword's grip is FpArms' on_grip, which comes first; a
	# hand off it (one-handed, or NOE's one-handed holds) shows what it really holds: an empty hand its fist.
	# It was "holstered unless the sword's in hand", so in NOE the free hand drew a rifle out of nowhere,
	# the Developer 2026-10-16)
	fp_arms.holstered = [weapons.holstered_arm[0], weapons.holstered_arm[1]]
	for ri in 2:  # (THE PYLON HOLSTER from the seat: the machine's holster move's timing only, FpArms.rack; the seat poses its own)
		var rto: int = player_model.holster_to[ri]
		fp_arms.rack[ri] = Vector3(rto, player_model._holster[ri] if rto >= 0 else -1.0, 0.0 if player_model._rack_on[ri] else 1.0)
	fp_arms.onehand = pm.onehand
	fp_arms.shield_on = pm.shield_fitted  # (the Type-92 from the seat)
	fp_arms.shield_side = pm.shield_side
	if pm.shield_fitted and not fp_arms.has_shield_mesh():  # (the machine's own merged mesh, once it's built)
		var shn: Node3D = pm.style_state.get("v3_shield")
		if shn != null:
			for c in shn.get_children():
				if c is MeshInstance3D and (c as MeshInstance3D).mesh != null:
					fp_arms.set_shield_mesh(c)
					break
	fp_arms.shield_block = pm.shield_block
	fp_arms.shield_broken = pm.shield_broken
func _glance_tick() -> void:
	if not _glance_test.is_finite() or mission_t < _glance_test.y or props == null:
		return
	var deg := _glance_test.x
	_glance_test = Vector2.INF
	var best: AABB
	var bd := INF
	for box: AABB in props.solids:
		var d := (box.get_center() - player.pos).length()
		if d < bd and box.size.x > 6.0 and box.size.z > 6.0:
			bd = d
			best = box
	if bd == INF:
		return
	var c := best.get_center()
	var face := c + Vector3(best.size.x * 0.5, 0, 0)  # (its +x wall)
	var into := Vector3(-1, 0, 0)
	var dir := into.rotated(Vector3.UP, deg_to_rad(deg))
	player.pos = Vector3(face.x, Terrain.height(face.x, face.z), face.z) - dir * 14.0
	player.pos.y = Terrain.height(player.pos.x, player.pos.z)
	player.vel = dir * 100.0
	player.invuln = false
	LogBatch.out("GLANCE TEST %.0f deg: at %s, at 100 m/s" % [deg, player.pos])
