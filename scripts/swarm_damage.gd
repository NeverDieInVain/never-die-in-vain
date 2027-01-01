extends "res://scripts/swarm_chunks.gd"
## Part of swarm.gd, split by layer (tools/split_gd.py; docs/architecture/README.md).
## Layer 3 of 7: hits, weak points, Destroyer armour zones, death, corpses, tumble/bury/sink, shake-off and release
## Holds no behaviour of its own beyond what was moved here verbatim; the finished
## object is swarm.gd, which extends the top layer.

## Each kind's kills in a pilot's tally (Game.stats, by KIND_I's index; _die): the RESEARCH trees pay by class (research.gd KILL_KEYS).
const KILL_STATS: Array[String] = ["tanks", "warriors", "grapplers", "destroyers", "lasers"]


## Host: is p within r of a human pilot (humans: main.gd)? No humans known (a test scene without main.gd): true.
func near_human(p: Vector3, r: float) -> bool:
	if humans.is_empty():
		return true
	if near_old:
		var q0 := humans[0]
		var r0 := 600.0 if r == ROLL_NEAR else r
		return (q0.x - p.x) * (q0.x - p.x) + (q0.z - p.z) * (q0.z - p.z) < r0 * r0
	for q in humans:
		if (q.x - p.x) * (q.x - p.x) + (q.z - p.z) * (q.z - p.z) < r * r:
			return true
	return false


## A corpse in sight (the Developer's playtest 2026-11-28: "beta (alive or dead) being suddenly unloaded noticeably right next to
## player"): within BURY_R of a pilot, or ahead of this machine's camera within SEEN_R. `view` from seen_view() (once a pass).
const SEEN_R := 3500.0
const SEEN_DOT := 0.25  # (a cone wider than the view, so a slow turn doesn't show the edge)
func seen_view() -> Array:
	var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		return []
	return [cam.global_position + Game.origin, -cam.global_basis.z]


func corpse_seen(p: Vector3, view: Array, far := SEEN_R) -> bool:
	if near_human(p, BURY_R):
		return true
	if view.is_empty():
		return false
	var dv: Vector3 = p - (view[0] as Vector3)
	var d2 := dv.length_squared()
	if d2 > far * far:
		return false
	return d2 < 1.0 or dv.dot(view[1] as Vector3) > SEEN_DOT * sqrt(d2)


func _hit_stat(by: int) -> void:
	if round_ctx is Dictionary:
		if (round_ctx as Dictionary).has("hc"):
			return
		(round_ctx as Dictionary)["hc"] = true
	elif hit_sword or not (Net.online() and by != Net.my_slot and Net.is_human(by)):
		return
	Game.add_stat(by, "hits", 1)


## Set or clear one of a creature's F_ flags (the dictionary key is set by the caller).
func _set_flag(c: Dictionary, f: int, on: bool) -> void:
	var id: int = c["id"]
	if on:
		_fl[id] |= f
	else:
		_fl[id] &= ~f


## Which claw (CLAW_BIT_L / _R) a round travelling along `from` and meeting it at `at` strikes,
## or 0: not a claw (or that claw's gone).
func _claw_zone(c: Dictionary, at: Vector3, from: Vector3) -> int:
	if at == Vector3.INF or from == Vector3.ZERO or hit_cause == CAUSE_BLAST:
		return 0
	var id: int = c["id"]
	if _fl[id] & F_DOWN or exposed(c):
		return 0  # (flat on its back, or clubs stuck in the dirt: no guard up)
	var flat := Vector2(from.x, from.z)
	var fl := flat.length()
	if -from.y > sin(deg_to_rad(CLAW_OVER_DEG)) * from.length():
		return 0  # (coming down on it from above: over the guard, onto its back; was 75 deg down, the Developer 2026-10-27:
		# "shooting one from above with 4 MGs and it was shielding them all, but its claws aren't that big")
	var yaw := float(byaw(c))
	var shield := ((_fx[c["id"]] & X_GG) != 0) and not c.has("swing")
	var planted := shield and (not _g_advances(id) or ((_fx[c["id"]] & X_SP) != 0))  # (THE SHIELDS: a bodyguard on post plants itself)
	# Coming at it from ahead: against its heading (-sin, -cos).
	if (from.x * sin(yaw) + from.z * cos(yaw)) / fl < cos(deg_to_rad(G_GUARD_ARC if planted else CLAW_ARC_DEG)):
		return 0
	return _claw_across(at - bpos(c), yaw, shield, planted, int(_cl[id]))


## The same for one of a Hive's tunnels (TunnelClaws): rel from its feet, its guard up, planted behind it, its claws lost.
static func claw_at(rel: Vector3, from: Vector3, yaw: float, shield: bool, planted: bool, lost: int) -> int:
	if -from.y > sin(deg_to_rad(CLAW_OVER_DEG)) * from.length():
		return 0
	var fl := Vector2(from.x, from.z).length()
	if (from.x * sin(yaw) + from.z * cos(yaw)) / maxf(fl, 1e-4) < cos(deg_to_rad(G_GUARD_ARC if planted else CLAW_ARC_DEG)):
		return 0
	return _claw_across(rel, yaw, shield, planted, lost)


static func _claw_across(rel: Vector3, yaw: float, shield: bool, planted: bool, lost: int) -> int:
	var lx := rel.x * cos(yaw) - rel.z * sin(yaw)
	var ax := absf(lx)
	var x0 := 0.0 if planted else (CLAW_X0 * 0.5 if shield else CLAW_X0)  # (the shield: its claws crossed over its middle)
	if ax < x0 or ax > CLAW_X1 or rel.y > CLAW_TOP * (1.2 if planted else 1.0):
		return 0
	var bit := CLAW_BIT_R if lx > 0.0 else CLAW_BIT_L
	if lost & bit:
		bit = CLAW_BIT_L if bit == CLAW_BIT_R else CLAW_BIT_R  # (one claw gone: the other covers what it can)
		if not planted or lost & bit:
			return 0
	return bit | (8 if planted else 0)


## The share of a round through claw `zone` (bit 4: the AP slug) to the body.
static func _claw_pass(zone: int) -> float:
	if zone & CLAW_RIFLE_BIT:
		return CLAW_PASS_RIFLE * (G_GUARD_PASS if zone & 8 else 1.0)  # (36 mm on a claw: mild shielding, CLAWS PROOF retired)
	return (CLAW_PASS_AP if zone & 4 else CLAW_PASS) * (G_GUARD_PASS if zone & 8 else 1.0)


## Host: a claw takes a round (raw: its whole damage).
func _claw_hit(c: Dictionary, bit: int, raw: float, body: float) -> void:
	var key := "chr" if bit == CLAW_BIT_R else "chl"
	var hp := float(c.get(key, CLAW_HP)) - raw
	c[key] = hp
	if Game.gore and hp > 0.0 and fposmod(_bt - float(c.get("cht", -9.0)), BT_WRAP) > 0.12:
		# (the claw taking it, seen: chips off its rocky back, 2026-10-26: the guard "barely seen")
		c["cht"] = _bt
		var yaw := float(byaw(c))
		var side := 1.0 if bit == CLAW_BIT_R else -1.0
		var gk := float(SIZE_K["grappler"])
		var at: Vector3 = bpos(c) + Vector3(cos(yaw), 0.0, -sin(yaw)) * side * 6.0 * gk + Vector3(-sin(yaw), 0.0, -cos(yaw)) * 6.0 * gk + Vector3(0, 6.0 * gk, 0)
		Game.gore.burst(at, 0.9, CORPSE_COLOURS["grappler"], 4)
	if claw_log:
		LogBatch.out("CLAW #%d %s claw: %.2f in, %.2f through to the body (hp %.2f), claw hp %.2f" % [c["id"], "R" if bit == CLAW_BIT_R else "L", raw, body,
			float(bhp(c)), maxf(hp, 0.0)])
	if hp <= 0.0 and balive(c):
		_claw_off(c, bit)


## A claw breaks off (host; clients: remote_claw): the stump, chitin and gore, everyone told.
func _claw_off(c: Dictionary, bit: int) -> void:
	var cl := int(_cl[c["id"]])
	if cl & bit:
		return
	cl |= bit
	_cl[c["id"]] = cl
	_claw_show(c)
	var yaw := float(byaw(c))
	var side := 1.0 if bit == CLAW_BIT_R else -1.0
	var gv2 := BetaMeshes.grappler_v2_on()  # (the v3's pincer: out to the side, low in front)
	var at: Vector3 = bpos(c) + Vector3(cos(yaw), 0.0, -sin(yaw)) * side * (7.0 if gv2 else 6.5) * float(SIZE_K["grappler"]) + Vector3(-sin(yaw), 0.0, -cos(yaw)) * (4.8 if gv2 else 7.0) * float(SIZE_K["grappler"]) + Vector3(0, (4.6 if gv2 else 7.5) * float(SIZE_K["grappler"]), 0)
	if Game.gore:
		Game.gore.burst(at, 3.2, CORPSE_COLOURS["grappler"], 22)  # the club and scythe, in pieces
		Game.gore.burst(at, 2.0, Color(0.5, 0.05, 0.04), 14)  # and the stump
	if claw_log:
		LogBatch.out("CLAW #%d %s claw shot off (claws lost %d)" % [c["id"], "R" if bit == CLAW_BIT_R else "L", cl])
	if authority and Net.online():
		Net.send_beta_claw(int(c["id"]), cl)


## Redraw it with its claws as they are (on its feet; knocked over: _lay_down / _g_up do it).
func _claw_show(c: Dictionary) -> void:
	if c.has("swing"):
		(((c["swing"] as Dictionary)["mi"] as MeshInstance3D).material_override as ShaderMaterial).set_shader_parameter("claw_lost", float(_cl[c["id"]]))
	if not ((_fx[c["id"]] & X_DN) != 0) and balive(c):
		_set_lift(c, _lift[c["id"]])


## Is it open to a punish: a missed slam's recovery, clubs stuck in the dirt (hit: EXPOSED_MULT).
static func exposed(c: Dictionary) -> bool:
	var s = c.get("swing")
	return s != null and ((s["miss"] and float(s["t"]) > SLAM_WINDUP + SLAM_STRIKE) or s.get("ph", "") == "b")  # (or thrown off a pounce)


## Damage a creature. `from` is the bullet's direction (zero for rams/splash): the
## Destroyer's armoured front shrugs off fire from ahead. `at` is where it struck (the trace's
## hit_point, a burst's centre): a Destroyer's legs (weak_point) take WEAK_MULT from anywhere.
## The claw byte already identifies sword kills. The two unused bits
## distinguish a knife and a two-handed cut without changing the packet.
const HIT_KNIFE_BIT := 32
const HIT_HEAVY_BIT := 128
const BLADE_MASK := HIT_SWORD_BIT | HIT_KNIFE_BIT | HIT_HEAVY_BIT
const KNIFE_STUN := 0.075
const SWORD_STUN := 0.20
const HEAVY_STUN := 0.42
const STUN_BREAK := 0.12
var _blade_bits := 0
## A guest's round at the host (main_net.gd's hit request): its parts (BETA ARMOUR) were settled where it was fired.
var hit_remote := false
var _alog := "--armourlog" in OS.get_cmdline_user_args()  # (BETA ARMOUR: a line a hit its parts or soak changed)
var _blade_stuns := {}  # id -> (release time, latest release for this series)
var _paused_blades: Array[int] = []


## Settle damage first. A blocked hit, a kill and a Fort leg get no stun.
## Two real contacts can add their time, up to one heavy hit in a row.
func blade_hit(c: Dictionary, dmg: float, from: Vector3, by: int, at: Vector3, bits: int, claw := -1, chain_stun := 0.) -> void:
	if c.has("tun"):  # (one of a Hive's tunnels: TunnelSwarm.bodies)
		if TunnelSwarm.live != null:
			TunnelSwarm.live.blade(c, dmg, from, by, at)
		return
	var id := int(c["id"])
	var hp0 := _hp[id]
	var was_sword := hit_sword
	var old_bits := _blade_bits
	hit_sword = (bits & HIT_SWORD_BIT) != 0
	_blade_bits = bits & BLADE_MASK
	hit(c, dmg, from, by, at, claw)
	_blade_bits = old_bits
	hit_sword = was_sword
	# (THE HEAVY CUT ROCKS A DESTROYER-CLASS, its shield too: the Developer 2026-12-27, "give 2H swords a hitstun against destroyers from
	# the front". It was held up already, but a crest hit never showed it, and one its armour took whole didn't stun)
	var rocked := bits & HIT_HEAVY_BIT and dmg > 0.0 and _ki[id] == K_DESTROYER and _alive[id] != 0 and not (_fl[id] & F_LATCHED)
	if rocked:
		_d_flinch(c, true)
	if not authority:
		return
	if _alive[id] == 0 or _hp[id] <= 0.0:
		_blade_stuns.erase(id)
		return
	if (_hp[id] >= hp0 and not rocked) or _fl[id] & F_LATCHED:
		return
	var duration := KNIFE_STUN if bits == HIT_KNIFE_BIT else (HEAVY_STUN if bits & HIT_HEAVY_BIT else SWORD_STUN)
	if bits & HIT_HEAVY_BIT and chain_stun>0.:duration=chain_stun
	var window: Vector2 = _blade_stuns.get(id, Vector2.ZERO)
	if window.x <= _herd_t:
		if window.y > 0.0 and window.x >= window.y and _herd_t < window.y + STUN_BREAK:
			return
		window = Vector2(_herd_t, _herd_t + maxf(duration,HEAVY_STUN))
	window.x = minf(window.x + duration, window.y)
	_blade_stuns[id] = window


## Laser-class firing and interception have their own clock outside the AI step.
func blade_stunned(id: int) -> bool:
	return _blade_stuns.has(id) and _herd_t < (_blade_stuns[id] as Vector2).x


## Hold the current movement and attack in both the native and script
## steppers. Only mask AI during the step so other blades can still hit,
## and never clear an inert flag belonging to the story or training.
func _blade_pause() -> void:
	for id: int in _blade_stuns.keys():
		var window: Vector2 = _blade_stuns[id]
		if id >= _alive.size() or _alive[id] == 0 or _herd_t >= window.y + STUN_BREAK:
			_blade_stuns.erase(id)
		elif _herd_t < window.x and not (_fx[id] & X_INERT):
			_fx[id] |= X_INERT
			_paused_blades.append(id)


func _blade_resume() -> void:
	for id in _paused_blades:
		_fx[id] &= ~X_INERT
	_paused_blades.clear()


## (Settled here, so a client sends the host the boosted damage with no direction.)
func hit(c: Dictionary, dmg: float, from: Vector3, by := 0, at := Vector3.INF, claw := -1) -> void:
	if not (_alive[c["id"]] != 0):
		return
	if by == 0 and c.has("_hp_k"):
		dmg *= 0.02  # (a test's tougher Laser-class, --rs-clear-hp: the line's fire barely scratches them, the pilots' does)
	c["dk"] = CAUSE_SWORD if hit_sword else hit_cause  # (how it died, if this kills it: its corpse variant)
	var dmg0 := dmg
	if _tlog_on and (_fl[int(c["id"])] & F_AIR) and _lift[c["id"]] > 1.0 and Game.player != null and by == Game.player.slot:
		tl["air_hits"] = int(tl["air_hits"]) + 1
	c["dd"] = from
	var weak := weak_point(c, at)
	var bare := false
	var dz := ""
	if KIND_OF[_ki[c["id"]]] == "destroyer":
		# (its zones: d_damage; resolved here once, so a client sends the host the damage with no
		# direction, as the legs and back always did)
		var dres := d_damage(c, dmg, from, at, hit_cause)
		dmg = float(dres[0])
		dz = String(dres[1])
		if dz != "pre":
			from = Vector3.ZERO
	elif weak:
		dmg *= WEAK_MULT
		from = Vector3.ZERO
	elif back_point(c, at, from):
		bare = true
		dmg *= BACK_MULT
		from = Vector3.ZERO
	elif not hit_remote and not (PARTS_K[_ax(c["id"])] as Array).is_empty():
		# (BETA ARMOUR: a mod's parts on a small kind, settled where the round was fired, as the Destroyer-class's zones)
		var part := part_of(c, from, at, hit_cause == CAUSE_BLAST)
		if part >= 0:
			dmg *= float((PARTS_K[_ax(c["id"])][part] as Array)[1 if hit_sword or hit_cause == CAUSE_AP or hit_cause == CAUSE_BLAST else 0])
			if _alog:
				LogBatch.out("ARMOUR %s #%d %s: %.2f -> %.2f" % [KIND_OF[_ki[c["id"]]], int(c["id"]), BetaKinds.PARTS[part], dmg0, dmg])
	var mine: bool = Game.player != null and by == Game.player.slot
	if mine:  # (HIT MARKERS)
		mark_hit_ms = Time.get_ticks_msec()
		mark_weak = weak or bare
		mark_glance = dz == "crest" or (ARMOURED[_ax(c["id"])] != 0 and BetaKinds.soaked(dmg, SOAK[_ax(c["id"])]) < 0.25 * dmg0)  # (or a mod's armour turning most of it)
	# A Grappler's claws, up in front of it: a shield (GRAPPLER CLAWS). claw >= 0: a client's
	# round, its share through already taken (bits 1-2 the claw, 4 the AP slug).
	var zone := 0
	var raw := dmg
	if _ki[int(c["id"])] == K_GRAPPLER:
		if claw >= 0:
			zone = claw if claw & 3 else 0
			if zone:
				var cp := _claw_pass(zone)
				raw = dmg / cp if cp > 0.0 else 0.0  # (a 36 mm round on a claw: nothing came through, nothing to undo)
		elif not hit_sword:  # (a blade isn't turned by the claws: one cut, SwordCqb.vs, the Developer 2026-10-28)
			zone = _claw_zone(c, at, from)
			if zone:
				zone |= 4 if hit_cause == CAUSE_AP else (CLAW_RIFLE_BIT if hit_cause == CAUSE_RIFLE else 0)
				dmg *= _claw_pass(zone)
	var rs := _react_s(dmg0)
	if _ki[int(c["id"])] == K_DESTROYER and ((dz != "crest" and _armour(c, dmg, from) > 0.0) or rs == 2):
		_d_flinch(c, rs == 2)  # (a client: its own rounds; the host: everyone's; not a round glancing off the crest, but the 120 mm staggers it)
	elif _ki[int(c["id"])] != K_DESTROYER:
		_react(c, c["dd"], rs)  # (each machine its own: a client's own rounds here, the others' through react())
	if not authority:
		Net.request_hit(c["id"], dmg, from, zone | _blade_bits | (HIT_SWORD_BIT if hit_sword else 0))  # the host decides... (a blade's cut said so: a blade kill there, its corpse, the blade awards)
		_predict_hit(c, dmg, from)  # ...but if this should kill it, it dies here now
		if mine and not (_alive[c["id"]] != 0):
			mark_kill_ms = Time.get_ticks_msec()
		return
	if _fl[int(c["id"])] & F_DOWN:
		dmg *= DOWN_VULN  # knocked over: its belly up, nothing in the way
	elif _fl[int(c["id"])] & F_SWING and exposed(c):
		dmg *= EXPOSED_MULT  # a missed slam: clubs in the dirt, back and flanks open
	c["by"] = by
	_hit_stat(by)
	if _ki[int(c["id"])] == K_GRAPPLER:
		_g_shot(c, _react_s(dmg0))
	var dealt := BetaKinds.soaked(_armour(c, dmg, from), SOAK[_ax(c["id"])])  # (BETA ARMOUR: a mod's soak, last)
	if _alog and dealt != _armour(c, dmg, from):
		LogBatch.out("ARMOUR %s #%d soak: %.2f -> %.2f" % [KIND_OF[_ki[c["id"]]], int(c["id"]), _armour(c, dmg, from), dealt])
	if _glog_on and _ki[int(c["id"])] == K_GRAPPLER:
		c["g_n"] = int(c.get("g_n", 0)) + 1
		c["g_d"] = float(c.get("g_d", 0.0)) + dealt
		if zone:
			c["g_cz"] = int(c.get("g_cz", 0)) + 1
	if _dlog and KIND_OF[_ki[c["id"]]] == "destroyer":
		LogBatch.out("DHIT %s dmg %.2f  hp %.1f" % [dz.to_upper() if dz != "" else "body", dealt, float(_hp[c["id"]]) - dealt])
	_hp[c["id"]] = float(_hp[c["id"]]) - dealt
	if _ki[int(c["id"])] == K_GRAPPLER and _hp[c["id"]] > 0.0:
		_g_wound(c, at, zone != 0)
	elif _ki[int(c["id"])] == K_DESTROYER and _hp[c["id"]] > 0.0 and dz != "crest":
		_d_wound(c, at, c["dd"])  # (`from` is zeroed once its zones are resolved; dd keeps the round's line)
	if zone and not c.has("clg"):  # (a story killer's claws are guarded till its blow lands: story_claws)
		# (behind its shield the claws take the rounds on their broad rocky backs: G_GUARD_CLAW of them)
		_claw_hit(c, zone & 3, raw if zone & CLAW_RIFLE_BIT else raw * (G_GUARD_CLAW if zone & 8 else (G_GUARD_CLAW_ADV if ((_fx[c["id"]] & X_GG) != 0) else 1.0)), dmg)
	if _hp[c["id"]] <= 0.0:
		c["kd"] = dmg  # (the killing blow picks the corpse: _corpse_variant)
		_die(c)
		if mine:
			mark_kill_ms = Time.get_ticks_msec()


static func _g_advances(id: int) -> bool:
	return fmod(float(id) * 0.6180339887 + 0.21, 1.0) < 0.45


func _g_shot(c: Dictionary, s: int) -> void:
	if fposmod(_bt - float(c.get("gs0", -99.0)), BT_WRAP) > G_GUARD_WIN:
		c["gs0"] = _bt
		c["gsn"] = 0
	c["gsn"] = int(c.get("gsn", 0)) + 1  # (.get: a gs0 carried over without its count threw: 2026-11-05 audit)
	c["gsl"] = _bt
	if not ((_fx[c["id"]] & X_GG) != 0) and (int(c["gsn"]) >= G_GUARD_N or s > 0) and not c.has("swing"):
		_fx[c["id"]] |= X_GG
		if grapp_log:
			LogBatch.out("GGUARD #%d up, %s" % [c["id"], "advancing" if _g_advances(int(c["id"])) else "planted"])


## Its hit reactions' guard code (swarm.gdshader react_get g): an advancing guard 4 (5 dropping it).
func _gcode(c: Dictionary, g: int) -> int:
	if _ki[int(c["id"])] == K_GRAPPLER and _g_advances(int(c["id"])):
		return 4 if g == 1 or g == 2 else (5 if g == 3 else g)
	return g


## Another machine's round (no damage here: the host settles it) seen striking one (weapons.gd).
func react(c: Dictionary, dir: Vector3, dmg := 1.0) -> void:
	if not balive(c):
		return
	var rs := _react_s(dmg)
	if _ki[int(c["id"])] != K_DESTROYER:
		_react(c, dir, rs)
	elif rs == 2:
		_d_flinch(c, true)


## How heavy a hit is for its reaction: 0 a light round (36 mm, 20 mm), 1 a heavy one (the 57 mm, an AP
## slug, a burst), 2 the 120 mm (a big slug or HE).
func _react_s(dmg: float) -> int:
	if dmg >= 15.0 or (hit_cause == CAUSE_BLAST and dmg >= 9.0):
		return 2
	if dmg >= 3.5 or hit_cause == CAUSE_AP or hit_cause == CAUSE_BLAST:
		return 1
	return 0


func _react(c: Dictionary, from: Vector3, s: int) -> void:
	var id := int(c["id"])
	if _vnf.size() > id and _vnf[id] == 1 and bkind(c) != "grappler":
		c["rxt"] = _bt  # (hit all the same: a hanger's cue)
		return  # (this one never flinches: it takes it and comes on)
	if _fl[id] & (F_AIR | F_SWING | F_DOWN | F_LATCHED) or ((_fl[c["id"]] & F_AIR) != 0) or _lift[c["id"]] > 0.05 or c.has("swing"):
		return
	var me := _me()
	var pos: Vector3 = bpos(c)
	if not is_finite(me.x) or Vector2(pos.x - me.x, pos.z - me.z).length_squared() > REACT_R * REACT_R:
		return
	var age := fposmod(_bt - float(c["rxt"]), BT_WRAP) if c.has("rxt") else 99.0
	var g := int(c.get("rxg", 0))
	var ng := g
	if _ki[id] == K_GRAPPLER:
		if fposmod(_bt - float(c.get("gw0", -99.0)), BT_WRAP) > G_GUARD_WIN:
			c["gw0"] = _bt
			c["gwn"] = 0
		c["gwn"] = int(c.get("gwn", 0)) + 1
		c["glast"] = _bt
		if (g == 0 or g == 3) and (int(c["gwn"]) >= G_GUARD_N or s > 0):
			ng = 1
		elif g == 1:
			if age < G_GUARD_UP + 0.05:
				return  # (still raising them)
			ng = 2
	if ng == g and s <= int(c.get("rxs", -1)) and age < float(REACT_AGAIN[s]):
		return
	var d := 0
	var src := Vector2(-from.x, -from.z)
	if src.length_squared() > 1e-4:
		var yaw := float(byaw_or(c, 0.0))
		var fa := src.dot(Vector2(-sin(yaw), -cos(yaw)))
		var ra := src.dot(Vector2(cos(yaw), -sin(yaw)))
		d = (0 if fa > 0.0 else 2) if absf(fa) >= absf(ra) else (1 if ra > 0.0 else 3)
	if _rx_log:
		LogBatch.out("REACT %s #%d s%d d%d g%d hp %.1f" % [bkind(c), id, s, d, ng, float(bhp(c))])
	c["rxs"] = s
	c["rxg"] = ng
	c["rxt"] = _bt
	c["rxy"] = -(1.0 + _bt + 1024.0 * float(1 + s + 3 * d + 12 * _gcode(c, ng)))
	if not c.get("rxl", false):
		c["rxl"] = true
		_rx.append(c)
	_rx_write(c)


func _rx_write(c: Dictionary) -> void:
	if _ki[int(c["id"])] == K_LASER:
		_laser_write(c)
	else:
		_set_lift(c, _lift[c["id"]])


func _rx_clear(c: Dictionary, write: bool) -> void:
	for k in RX_KEYS:
		c.erase(k)
	if write:
		_rx_write(c)


## The reactions playing: a Grappler-class's guard dropped when the fire on it stops; a finished one's
## code cleared (its instance written clean: the shader's clock wraps every BT_WRAP s).
func _react_tick() -> void:
	for i in range(_rx.size() - 1, -1, -1):
		var c: Dictionary = _rx[i]
		var id := int(c["id"])
		if not (_alive[c["id"]] != 0) or not c.has("rxt") or _fl[id] & (F_AIR | F_SWING | F_DOWN | F_LATCHED) or c.has("swing"):
			_rx_clear(c, false)  # (dead, in the air, swinging, knocked over: its own writes have the instance)
			_rx.remove_at(i)
			continue
		var g := int(c.get("rxg", 0))
		if g == 1 or g == 2:
			if fposmod(_bt - float(c.get("glast", _bt)), BT_WRAP) > G_GUARD_HOLD:
				c["rxg"] = 3
				c["rxs"] = 0
				c["rxt"] = _bt
				c["rxy"] = -(1.0 + _bt + 1024.0 * float(1 + 12 * _gcode(c, 3)))
				_rx_write(c)
			continue
		if fposmod(_bt - float(c["rxt"]), BT_WRAP) > REACT_T:
			_rx_clear(c, true)
			_rx.remove_at(i)
func _g_wound(c: Dictionary, at: Vector3, claw: bool) -> void:
	if Game.gore == null:
		return
	var pos: Vector3 = bpos(c)
	var dir: Vector3 = c.get("dd", Vector3.ZERO)
	dir = dir.normalized() if dir.length() > 0.01 else Vector3.FORWARD
	var p := at if at != Vector3.INF else pos + Vector3(0, 7.0 * float(SIZE_K["grappler"]), 0)
	p -= dir * (2.0 if claw else 3.5) * float(SIZE_K["grappler"])
	p.y = clampf(p.y, pos.y + 2.0 * float(SIZE_K["grappler"]), pos.y + 13.0 * float(SIZE_K["grappler"]))
	if claw:
		Game.gore.burst(p, 1.2, Color(0.12, 0.14, 0.16), 8, false)  # (black chitin chipped off the claw)
		return
	var hurt := 1.0 - clampf(float(bhp(c)) / _hp0(c["id"]), 0.0, 1.0)
	# (a big wound every G_WOUND_STEP of its health lost, not every round: at ~30 rounds a kill (the 2026-10-16
	# retune) a gush a round was a fountain; each round still has its own spurt where it went in)
	var step := floori(hurt / G_WOUND_STEP)
	if step <= int(c.get("ws", 0)):
		return
	c["ws"] = step
	Game.gore.gush(p, (-dir + Vector3(0, 0.35, 0)).normalized(), 2.5 + 2.0 * hurt)
	Game.gore.burst(p, 1.4 + 1.2 * hurt, CORPSE_COLOURS["grappler"], 10)
	_blv[c["id"]] = maxf(float((_blv[c["id"]] if (_fx[c["id"]] & X_BL) != 0 else 0.0)), 0.25 + 0.75 * hurt)  # (how hard it bleeds: _g_bleed)
	_fx[c["id"]] |= X_BL
func _d_wound(c: Dictionary, at: Vector3, from: Vector3) -> void:
	if Game.gore == null:
		return
	if not c.has("hpm"):
		c["hpm"] = float(bhp(c)) + 2.0  # (its own full health, near enough: each one's varies)
	var hurt := 1.0 - clampf(float(bhp(c)) / float(c["hpm"]), 0.0, 1.0)
	var step := floori(hurt / D_WOUND_STEP)
	if step <= int(c.get("ws", 0)):
		return
	c["ws"] = step
	var pos: Vector3 = bpos(c)
	var p := at if at != Vector3.INF else pos + Vector3(0, 9.0, 0)
	var out := -from.normalized() if from.length() > 0.01 else Vector3.UP
	p += out * 1.0  # (out of its hide, not inside it)
	Game.gore.gush(p, (out + Vector3(0, 0.4, 0)).normalized(), 3.0 + 2.5 * hurt)
	Game.gore.burst(p, 1.6 + 1.4 * hurt, CORPSE_COLOURS["destroyer"], 12)
	_blv[c["id"]] = maxf(float((_blv[c["id"]] if (_fx[c["id"]] & X_BL) != 0 else 0.0)), 0.3 + 0.7 * hurt)
	_fx[c["id"]] |= X_BL
func _g_bleed(c: Dictionary, dt: float) -> void:
	var t := float(c.get("blt", 0.0)) - dt
	if t > 0.0:
		c["blt"] = t
		return
	c["blt"] = BLEED_EVERY * randf_range(0.7, 1.3) / maxf(float(_blv[c["id"]]), 0.25)
	if Game.gore == null:
		return
	var pos: Vector3 = bpos(c)
	var big := 1.7 if bkind(c) == "destroyer" else 1.0  # (its bulk: the runs come off its flanks, not out of its belly)
	var a := randf() * TAU
	var o := Vector3(cos(a), 0.0, sin(a)) * randf_range(1.0, 5.0) * big
	Game.gore.spurt(pos + o + Vector3(0, randf_range(4.0, 8.0) * big, 0), Vector3(o.x * 0.1, -1.0, o.z * 0.1).normalized(), 0.5 * big)
	Game.gore.blood(pos + o, (1.5 + 2.5 * float(_blv[c["id"]])) * big)


## BETA ARMOUR (0.7.10): which of a small BETA's parts a round strikes (BetaKinds.PARTS: 0 front, 1 flank, 2 back, 3 legs),
## -1 none. legs: passing under LEGS_H of its height (as trace() has it: a Tank-class where it's drawn, off the ground if it
## leaps), from any side; not a
## blast's (its centre isn't where it strikes). Else its line against its facing: within 45 degrees of head on the front,
## of straight behind the back, between them the flank. No line (a ram, a burst under it, a scripted kill): none.
func part_of(c: Dictionary, from: Vector3, at: Vector3, blast: bool) -> int:
	var k: int = _ki[c["id"]]
	if at != Vector3.INF and not blast:
		var base: float = bpos(c).y + (float(_lift[c["id"]]) if k == K_TANK else 0.0)
		if at.y - base < LEGS_H[k] * 2.0 * float(_HALF_H[KIND_OF[k]]):
			return 3
	var fl := Vector2(-from.x, -from.z)
	if fl.length_squared() < 1e-6:
		return -1
	var yaw := float(byaw(c))
	var d := fl.normalized().dot(Vector2(-sin(yaw), -cos(yaw)))
	return 0 if d > 0.7071 else (2 if d < -0.7071 else 1)


## BETA ARMOUR: what a hit of `dmg` along `from` takes off it, all told but the zones and parts hit() settles first (a
## Destroyer-class's crest by its line, a mod's soak). The allies' shells use it to see if one kills outright.
static func dealt(c: Dictionary, dmg: float, from: Vector3) -> float:
	return BetaKinds.soaked(_armour(c, dmg, from), SOAK[_axs(c)])


## BETA ARMOUR: no soak and no parts on its kind (the game's, every kind): a shortcut that kills it outright may.
static func plain(c: Dictionary) -> bool:
	return ARMOURED[_axs(c)] == 0


## The Destroyer's armoured crest for a caller with no hit point (a direction only): fire (or blast)
## from inside its frontal arc glances (D_CREST's heavy share). (hit() resolves its zones first:
## d_damage, from = 0 after.) (Self-destructs and bombs kill outright.)
static func _armour(c: Dictionary, dmg: float, from: Vector3) -> float:
	if bkind(c) == "destroyer" and from != Vector3.ZERO and frontal(c, from):
		return dmg * float(D_CREST[1])
	return dmg


## A round (or burst) striking a Destroyer: [the damage it does, the zone: "crest", "flank", "back",
## "legs", "belly", or "pre" (already resolved: no hit point and no direction: a client's round
## at the host)]. cause: CAUSE_RIFLE (small calibre), CAUSE_AP (the 120 mm slug) or CAUSE_BLAST.
## The zones and their multipliers: D_CREST .. D_BELLY (above).
static func d_damage(c: Dictionary, dmg: float, from: Vector3, at: Vector3, cause: int) -> Array:
	var hv := 1 if cause == CAUSE_AP or cause == CAUSE_BLAST else 0
	if at == Vector3.INF:
		if from == Vector3.ZERO:
			return [dmg, "pre"]
		if frontal(c, from):
			return [dmg * float(D_CREST[hv]), "crest"]
		return [dmg * float(D_FLANK[hv]) * D_SIDE_BACK_K, "flank"]
	var zone := d_zone(c, at, from)
	match zone:
		"legs":
			return [dmg * float(D_LEG[hv]), zone]
		"belly":
			return [dmg * float(D_BELLY[hv]), zone]
		"back":
			return [dmg * float(D_BACK[hv]) * D_SIDE_BACK_K, zone]
		"crest":
			if cause == CAUSE_AP and from != Vector3.ZERO:
				var n: Vector3 = crest_point(c, at)[1]
				if -from.normalized().dot(n) > D_CREST_SQUARE:
					return [dmg * D_CREST_AP_SQUARE, zone]
			return [dmg * float(D_CREST[hv]), zone]
	return [dmg * float(D_FLANK[hv]) * D_SIDE_BACK_K, "flank"]


## Which of a Destroyer's zones a hit at `at` (world) travelling along `from` strikes (d_damage).
static func d_zone(c: Dictionary, at: Vector3, from: Vector3) -> String:
	if weak_point(c, at):
		return "legs"
	var yaw := float(byaw(c))
	var rel: Vector3 = at - bpos(c)
	var lx := rel.x * cos(yaw) - rel.z * sin(yaw)
	var lz := rel.x * sin(yaw) + rel.z * cos(yaw)
	if rel.y < D_BELLY_Y and lz > D_BELLY_Z:
		return "belly"
	if back_point(c, at, from):
		return "back"
	for row in D_CREST_COVER:
		if lz <= float(row[0]):
			return "crest" if rel.y >= float(row[1]) else "flank"
	return "flank"


## Does damage travelling along `dir` strike a Destroyer's shield (come from inside its frontal
## arc)? Plunging straight down doesn't count: that's the soft back behind the shield.
static func frontal(c: Dictionary, dir: Vector3) -> bool:
	var flat := Vector2(dir.x, dir.z)
	if flat.length() < 0.25 * dir.length():
		return false
	var yaw := float(byaw(c))
	return -flat.normalized().dot(Vector2(-sin(yaw), -cos(yaw))) > cos(deg_to_rad(CREST_ARC_DEG))


## Does a hit (or burst) at `at` (world) strike a Destroyer's weak point: one of its soft legs,
## splayed out low at the sides, below the shield's brow and outside its lip? Its local height
## and lateral offset decide, from whichever side it came.
static func weak_point(c: Dictionary, at: Vector3) -> bool:
	if bkind(c) != "destroyer" or at == Vector3.INF:
		return false
	var yaw := float(byaw(c))
	var rel: Vector3 = at - bpos(c)
	if _D_VAT and rel.x * sin(yaw) + rel.z * cos(yaw) < D_LEG_Z:
		return false  # (ahead of its legs: the beak, the blades)
	return absf(rel.x * cos(yaw) - rel.z * sin(yaw)) > D_LIP_X and rel.y < D_RIM_Y


## Does a hit at `at` (world) travelling along `from` strike a Destroyer's bare back, flanks or
## rear: behind the frill (D_BACK_Z), above the legs, from outside the frontal arc (or with no
## direction: a burst)? The legs are weak_point's.
static func back_point(c: Dictionary, at: Vector3, from: Vector3) -> bool:
	if bkind(c) != "destroyer" or at == Vector3.INF:
		return false
	if from != Vector3.ZERO and frontal(c, from):
		return false
	var yaw := float(byaw(c))
	if _D_VAT and from != Vector3.ZERO:
		# (v12: from behind, or plunging; a round from the side into its haunch is the flank's)
		var d := from.normalized()
		if d.dot(Vector3(-sin(yaw), 0.0, -cos(yaw))) <= D_BACK_FWD and d.y > -0.6:
			return false
	var rel: Vector3 = at - bpos(c)
	return rel.x * sin(yaw) + rel.z * cos(yaw) > D_BACK_Z and rel.y >= D_RIM_Y


## The shield at height ly (local): [centre ahead, edge ahead, edge half-width] (D_FRILL).
static func _frill(ly: float) -> Array:
	for i in D_FRILL.size() - 1:
		var r0: Array = D_FRILL[i]
		var r1: Array = D_FRILL[i + 1]
		if ly <= float(r1[0]) or i == D_FRILL.size() - 2:
			var k := clampf((ly - float(r0[0])) / (float(r1[0]) - float(r0[0])), 0.0, 1.0)
			return [lerpf(float(r0[1]), float(r1[1]), k), lerpf(float(r0[2]), float(r1[2]), k), lerpf(float(r0[3]), float(r1[3]), k)]
	return D_FRILL[0].slice(1)


## How far ahead of the middle the shield's face is at (lx, ly): bowed, centre forward.
static func _frill_ahead(lx: float, ly: float) -> float:
	var f := _frill(ly)
	var u := clampf(absf(lx) / float(f[2]), 0.0, 1.0)
	return lerpf(float(f[0]), float(f[1]), u * u)


## The point on a Destroyer's shield facing a round that struck at `at` (world), and the
## shield's outward normal there, following its curvature both across and up (so a glance off
## the bowed face kicks out sideways, off the swept-back top upward).
static func crest_point(c: Dictionary, at: Vector3) -> Array:
	var yaw := float(byaw(c))
	var pos: Vector3 = bpos(c)
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var lo := float(D_FRILL[0][0])
	var hi := float(D_FRILL[D_FRILL.size() - 1][0])
	var ly := clampf(at.y - pos.y, lo, hi)
	var w := float(_frill(ly)[2])
	var lx := clampf((at - pos).dot(right), -w, w)
	var ahead := _frill_ahead(lx, ly)
	# The surface's slopes: d(ahead)/dx across, d(ahead)/dy up.
	var sx := (_frill_ahead(lx + 0.5, ly) - _frill_ahead(lx - 0.5, ly)) / 1.0
	var sy := (_frill_ahead(lx, minf(ly + 0.5, hi)) - _frill_ahead(lx, maxf(ly - 0.5, lo))) / (minf(ly + 0.5, hi) - maxf(ly - 0.5, lo))
	var n := (fwd - right * sx - Vector3.UP * sy).normalized()
	return [pos + right * lx + Vector3.UP * ly + fwd * ahead, n]


## A burst's damage to everything within `radius` of `at` (host): each takes it from the
## direction of the blast, so a shell bursting on or ahead of a Destroyer's shield doesn't hurt it.
## A burst low beside a Destroyer's legs (weak_point) catches them.
func splash_hit(at: Vector3, radius: float, dmg: float, by := 0) -> void:
	if not FortClass.all.is_empty():
		FortClass.splash_all(at, radius, dmg, FortClass.BLAST_LEG_K if by > 0 else 1.0)  # (by: a pilot's) (not in the swarm: their knees and bodies, FortClass.splash)
	HeavyLaser.splash_all(at, radius, dmg)
	if not Reaver.all.is_empty():
		Reaver.splash_all(at, radius, dmg)
	if not BigCreature.all.is_empty():
		BigCreature.splash_all(at, radius, dmg)  # (BIG BETA FOR MODS)
	if not AlphaTank.all.is_empty():
		AlphaTank.splash_all(at, radius, dmg)  # (a mod's only: the cavern's takes none)
	var was := hit_cause
	hit_cause = CAUSE_BLAST
	for c in near(at, radius):
		hit(c, dmg, _blast_dir(c, at), by, at)
	if authority and not fall_b.is_empty():
		call(&"_fall_burst", at, radius, dmg, by)  # Implemented by the derived swarm_core.gd layer.
	hit_cause = was


static func _blast_dir(c: Dictionary, at: Vector3) -> Vector3:
	var d: Vector3 = bpos(c) + Vector3(0, float(_HALF_H[bkind(c)]), 0) - at
	return d.normalized() if d.length() > 0.5 else Vector3.ZERO


## A swinging Grappler uses its own mesh while its swarm instances are hidden.
func _release_swing(c: Dictionary, s: Dictionary) -> void:
	(s["mi"] as Node).queue_free()
	c.erase("swing")
	_pouncing.erase(c)
	_set_flag(c, F_SWING, false)


## Call after _place (which can change slots) and the new pose's custom data.
## Neither distance should interpolate from the hidden transform or stale claws.
func _snap_after_swing(c: Dictionary) -> void:
	var id := int(c["id"])
	(_mmv[id] as MultiMesh).reset_instance_physics_interpolation(_idx[id])
	(_ffv[id] as MultiMesh).reset_instance_physics_interpolation(_fi[id])


## Burst, gibs and a corpse left lying where it fell. `quiet` skips the gore (mass deaths).
func _die(c: Dictionary, quiet := false) -> void:
	_alive[c["id"]] = 0
	if _atk.size() > int(c["id"]) and _atk[int(c["id"])] != 0:
		_atk[int(c["id"])] = 0
		_attn_t = 0.0  # (a claimant down: the next nearest takes its place on the next tick)
	if ((_fl[c["id"]] & F_LATCHED) != 0):
		_unlatch_dead(c)
	if _tlog_on and c.has("lt0"):
		c.erase("lt0")
		if _lift[c["id"]] > 0.5:
			tl["air_kill"] = int(tl["air_kill"]) + 1
	var interrupted := c.has("swing")
	if interrupted:
		_release_swing(c, c["swing"])
	if authority:
		Game.add_stat(int(c.get("by", 0)), "kills", 1)
		if KIND_OF[_ki[c["id"]]] == "laser":
			Game.add_stat(int(c.get("by", 0)), "lasers", 1)
		elif KIND_OF[_ki[c["id"]]] == "destroyer":
			Game.add_stat(int(c.get("by", 0)), "destroyers", 1)  # (the AWARDS: scripts/awards.gd)
		else:
			Game.add_stat(int(c.get("by", 0)), KILL_STATS[_ki[c["id"]]], 1)  # (tanks / warriors / grapplers: RESEARCH's per-class pay, scripts/research.gd)
		if int(c.get("dk", 0)) == CAUSE_SWORD:
			Game.add_stat(int(c.get("by", 0)), "blade", 1)
	var k: String = KIND_OF[_ki[c["id"]]]
	var h := float(KINDS[k]["h"])
	# Killed in the air (a leaping Tank-class): its body tumbles on down out of the air along its
	# arc (_tumble) and only then lies down as a corpse where it hits the ground.
	var lift0 := _lift[c["id"]] if k == "tank" and not ((_fl[c["id"]] & F_LATCHED) != 0) and not c.has("hide_at") else 0.0
	c.erase("hide_at")
	var tumble := lift0 > TUMBLE_MIN_LIFT
	var v0: Vector3 = Vector3.ZERO
	if tumble:
		v0 = c["lv"] if ((_fl[c["id"]] & F_AIR) != 0) and c.has("lv") else c.get("avl", Vector3.ZERO)
	_fl[c["id"]] &= ~F_AIR
	_lift[c["id"]] = 0.0
	c.erase("at")
	_fx[c["id"]] &= ~X_WU
	_fx[c["id"]] &= ~X_DWU
	c.erase("flung")
	_fx[c["id"]] &= ~X_DN
	c.erase("ax")
	c.erase("alv")
	c.erase("avl")
	c.erase("gpin")
	_gz[c["id"]] = 0.0
	_set_flag(c, F_AIR | F_SWING | F_WIND | F_DOWN, false)
	var up := 0.0 if fall_b.is_empty() else fall_y(c)  # (shot out of the air: its blood up there; the body falls on with the herd, limp)
	if not (_det[c["id"]] != 0):
		_pos[c["id"]] = (blobs[_bl[c["id"]]]["pos"] as Vector3) + _off[c["id"]]
		blobs[_bl[c["id"]]]["pinned"].append(c)  # (a detached one is pinned already)
	elif not authority and not (blobs[_bl[c["id"]]]["pinned"] as Array).has(c):
		# (A guest's detached one is a puppet, put where the snapshots say and pinned by nobody: dead, it lay in its formation's
		# space and rode along with it till its corpse mesh took over, 40 s for a Destroyer-class (D_CORPSE_HOLD). The Developer
		# 2026-12-16, a guest: "destroyers moving along despite being dead")
		blobs[_bl[c["id"]]]["pinned"].append(c)
	if not tumble:
		_off_pod(c, k)
	if CORPSE_MESHES.has(k) and not _no_var:
		if new_look and not tumble:
			# (the new look: it dies on its live mesh first, thrashing, collapsing and curling up
			# (swarm.gdshader dying(), from its fall's time), and its corpse mesh takes over when
			# that's played out: _settle_falls, DEATH_T)
			c["mvd"] = _corpse_variant(c)
		else:
			c["mv"] = _corpse_variant(c)  # (_place moves it into its corpse mesh's chunk)
			_dead_bucket(c)  # (near the player: its own variant; far: the kind's one shared corpse)
	_place(c)
	if tumble and _tumble_start(c, lift0, v0):
		_hide(c)  # (its corpse is laid down where it lands)
	else:
		_corpse(c)
	if interrupted:
		_snap_after_swing(c)
	var centre: Vector3 = _pos[c["id"]] + Vector3(0, h * 0.5 + lift0 + up, 0)
	if not quiet:
		_splat(centre, h)
	elif Game.gore and randf() < 0.3:
		Game.gore.blood(_pos[c["id"]] + Vector3(0, up, 0), h * 2.0)
	if Game.gore and not quiet:
		var body: Color = CORPSE_COLOURS.get(k, Color(0.6, 0.2, 0.15))
		if k == "destroyer":
			# The long body bursts; frill plates crack off the front.
			var fwd := Vector3(-sin(float(_yaw[c["id"]])), 0, -cos(float(_yaw[c["id"]])))
			Game.gore.burst(_pos[c["id"]] - fwd * 3.0 + Vector3(0, 7.0 + up, 0), 7.0, Color(0.44, 0.14, 0.15) if not new_look else Color(0.5, 0.36, 0.22), 30)
			Game.gore.burst(_pos[c["id"]] + fwd * 12.0 + Vector3(0, 11.0 + up, 0), 4.5, body, 12)
		else:
			Game.gore.burst(centre, clampf(h * 0.55, 1.8, 7.0), body, 14 if h < 4.0 else 36)
	_puppet_remove(c)
	FlightRecorder.note_kill(int(c["id"]), int(KIND_I.get(k, 0)), _pos[c["id"]], int(c.get("dk", CAUSE_NONE)))  # (the replays show them die)
	if authority and Net.online():
		Net.send_killed(c["id"])
	killed.emit(k, _pos[c["id"]])


## A body is never left heaped on a landed escape pod (the Developer 2026-11-21, HORDE: "some heaping"): one dying over it,
## or latched on it, is laid down just clear of it, on the side it died on.
func _off_pod(c: Dictionary, k: String) -> void:
	var r := float(KINDS[k]["r"]) * 0.6 + POD_CLEAR
	for t in targets:
		if t == null or not is_instance_valid(t) or t.get("phase") != "pod" or float(t.agl) > 4.0:
			continue
		var tp: Vector3 = t.pos
		var p: Vector3 = bpos(c)
		var d := Vector2(p.x - tp.x, p.z - tp.z)
		if d.length() >= r:
			continue
		var dir := d.normalized() if d.length() > 0.2 else Vector2.from_angle(_hash01(float(c["id"]) * 0.73) * TAU)
		var np := Vector2(tp.x, tp.z) + dir * r
		set_bpos(c, Vector3(np.x, Terrain.height(np.x, np.y), np.y))
		return


func _bury_tick(dt: float) -> void:
	_bury_t -= dt
	if _bury_t > 0.0:
		return
	_bury_t = BURY_EVERY
	var over := _dead_fifo.size() - _corpse_cap
	if over <= 0:
		return
	var done := 0
	var looked := 0
	var i := 0
	var view := seen_view()
	while i < _dead_fifo.size() and done < mini(over, BURY_PER_TICK) and looked < BURY_PER_TICK * 4:
		looked += 1
		var c: Dictionary = _dead_fifo[i]
		if balive(c) or c.get("buried", false) or int(c.get("mv", 0)) == 0:
			_dead_fifo.remove_at(i)  # (revived, or not a corpse-chunk corpse: not ours to keep count of)
			continue
		if corpse_seen(bpos(c), view):
			i += 1  # (in sight of a pilot, or ahead of the camera: left where it is for now)
			continue
		_dead_fifo.remove_at(i)
		_bury(c)
		done += 1
	if done > 0 and (_prof_on or OS.get_cmdline_user_args().has("--corpselog")):
		LogBatch.out("SWARM %.1f buried %d corpses (%d on the map, cap %d, %d buried so far)" % [_bt, done, _dead_fifo.size(), _corpse_cap, buried_n])


func trample_near(p2: Vector2, r: float, n: int) -> void:
	var sz := _dead_fifo.size()
	if sz == 0:
		return
	for k in mini(SINK_LOOK, sz):
		_sink_i = (_sink_i + 1) % sz
		var c: Dictionary = _dead_fifo[_sink_i]
		if (_alive[c["id"]] != 0) or c.get("buried", false) or c.has("sinking") or int(c.get("mv", 0)) == 0:
			continue
		if Vector2(_pos[c["id"]].x - p2.x, _pos[c["id"]].z - p2.y).length() > r:
			continue
		c["sinking"] = true
		_sink.append([c, -SINK_WAIT])
		n -= 1
		if n <= 0:
			return


func _sink_tick(dt: float) -> void:
	var i := _sink.size() - 1
	while i >= 0:
		var e: Array = _sink[i]
		var c: Dictionary = e[0]
		e[1] = float(e[1]) + dt
		if balive(c) or c.get("buried", false):
			c.erase("sinking")
			_sink.remove_at(i)
		elif float(e[1]) >= SINK_S:
			c.erase("sinking")
			_sink.remove_at(i)
			_bury(c)
		elif float(e[1]) > 0.0 and _mmv[c["id"]] is MultiMesh:
			var id := int(c["id"])
			var xf: Transform3D = _xfm[id]
			xf.origin.y -= SINK_V * dt
			_xfm[id] = xf
			(_mmv[c["id"]] as MultiMesh).set_instance_transform(int(_idx[c["id"]]), xf)
		i -= 1


func _bury(c: Dictionary) -> void:
	var k: String = bkind(c)
	var gr = _graves.get(k)
	if gr == null:
		gr = _new_chunk(blobs[bblob(c)], k, Vector2i(-99999, -99999), [], MV_FAR)
		for mi in gr["mi"]:
			(mi as Node3D).visible = false
		gr["grave"] = true
		_graves[k] = gr
	var old: Dictionary = _chv[c["id"]]
	var i: int = _idx[c["id"]]
	var ol: Array = old["list"]
	if i >= ol.size() or not is_same(ol[i], c):
		i = ol.find(c)
		if i < 0:
			return
	var omm: MultiMesh = old["mm"]
	var cd := _cdm[int(c["id"])]
	var last := ol.size() - 1
	if i != last:
		var lc: Dictionary = ol[last]
		omm.set_instance_transform(i, _xfm[int(lc["id"])])
		omm.set_instance_custom_data(i, _cdm[int(lc["id"])])
		ol[i] = lc
		_idx[lc["id"]] = i
		_soa_slot(lc)
	ol.resize(last)
	omm.visible_instance_count = last
	if last == 0:
		for mi in old["mi"]:
			(mi as Node3D).visible = false
	var nl: Array = gr["list"]
	var j := nl.size()
	var nmm: MultiMesh = gr["mm"]
	if j >= nmm.instance_count:
		_grow(gr, j)
		nmm = gr["mm"]
	nl.append(c)
	nmm.set_instance_custom_data(j, cd)
	nmm.visible_instance_count = 0  # (a grave: never drawn)
	_chv[c["id"]] = gr
	_idx[c["id"]] = j
	_mmv[c["id"]] = nmm
	_soa_slot(c)
	c["buried"] = true
	c.erase("db")  # (out of its draw bucket: _rebucket drops it)
	buried_n += 1


## THE LEFT CORPSES (swarm_state.gd): a copy of corpse c, as it's drawn now, left lying in its left-corpse chunk before its creature is
## revived. Its real variant's mesh (not the far stand-in: the chunk's own LOD nodes draw it far off, as any corpse chunk's).
func _leave_corpse(c: Dictionary) -> void:
	var mv := int(c.get("mv", 0))
	if mv <= 0 or c.get("buried", false) or c.has("sinking") or _dead_root == null:
		return  # (not lying in a corpse chunk: nothing drawn to leave)
	var id := int(c["id"])
	var xf: Transform3D = _xfm[id]
	if xf.origin.y < -10.0:
		return  # (hidden: _hide's)
	var k := _dk(id)
	var cell := Vector2i(floori(xf.origin.x / LEFT_CELL), floori(xf.origin.z / LEFT_CELL))
	var key := _chunk_key(cell, k, mv)
	var ch = _left.get(key)
	if ch == null:
		ch = _new_chunk(blobs[bblob(c)], k, cell, [], mv, LEFT_CELL)
		_left_lod(ch["mi"])
		ch["n"] = 0
		ch["xf"] = []
		ch["cd"] = []
		_left[key] = ch
	var n := int(ch["n"])
	var mm: MultiMesh = ch["mm"]
	if left_n >= _left_max() and n > 0:  # (endless waves on one spot, all of it in sight: over the oldest of its chunk, one by one)
		var o := int(ch.get("old", 0)) % n
		mm.set_instance_transform(o, xf)
		mm.set_instance_custom_data(o, _cdm[id])
		ch["xf"][o] = xf
		ch["cd"][o] = _cdm[id]
		ch["old"] = o + 1
		ch["t"] = Time.get_ticks_msec()
		return
	if n >= mm.instance_count:
		var nm := MultiMesh.new()
		nm.transform_format = MultiMesh.TRANSFORM_3D
		nm.use_custom_data = true
		nm.mesh = mm.mesh
		nm.instance_count = maxi(mm.instance_count * 2, 16)
		for i in n:
			nm.set_instance_transform(i, ch["xf"][i])  # (our own copy: reading the MultiMesh back waits for the render thread)
			nm.set_instance_custom_data(i, ch["cd"][i])
		for mi in ch["mi"]:
			(mi as MultiMeshInstance3D).multimesh = nm
		ch["mm"] = nm
		mm = nm
	mm.set_instance_transform(n, xf)
	mm.set_instance_custom_data(n, _cdm[id])
	ch["xf"].append(xf)
	ch["cd"].append(_cdm[id])
	mm.visible_instance_count = n + 1
	if n == 0:
		for mi in ch["mi"]:
			(mi as Node3D).visible = true
	ch["n"] = n + 1
	ch["t"] = Time.get_ticks_msec()
	left_n += 1
	if left_n > LEFT_CAP * _corpse_k() and Time.get_ticks_msec() >= _left_trim_at:
		_left_trim_at = Time.get_ticks_msec() + LEFT_TRIM_MS
		_left_trim()


## Past LEFT_CAP: the left-corpse chunks nobody can see (its middle and corners out of every pilot's BURY_R and out of this machine's
## view), the oldest first, dropped whole till it's under the cap again (or none can go yet: the next corpse left tries again).
func _left_trim() -> void:
	var view := seen_view()
	var far := SEEN_R * _corpse_k()
	var keys: Array = _left.keys()
	keys.sort_custom(func(a, b): return int(_left[a]["t"]) < int(_left[b]["t"]))
	for key in keys:
		if left_n <= LEFT_CAP * _corpse_k():
			return
		var ch: Dictionary = _left[key]
		var r: Rect2 = ch["rect"]
		var seen := false
		for q in [r.get_center(), r.position, r.position + Vector2(r.size.x, 0.0), r.position + Vector2(0.0, r.size.y), r.end]:
			if corpse_seen(Vector3(q.x, 0.0, q.y), view, far):
				seen = true
				break
		if seen:
			continue
		left_n -= int(ch["n"])
		for mi in ch["mi"]:
			(mi as Node).queue_free()
		_left.erase(key)


static func _tri_count(m: Mesh) -> int:
	var a := m.surface_get_arrays(0)
	var idx = a[Mesh.ARRAY_INDEX]
	return ((idx as PackedInt32Array).size() if idx != null and not (idx as PackedInt32Array).is_empty() else (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3


## A few buckets a tick: any the player has come near to (or left) are drawn the other way.
func _rebucket() -> void:
	var n := _dc_keys.size()
	if n == 0:
		return
	var me := _me()
	var m2 := Vector2(me.x, me.z)
	for k in mini(REBUCKET_PER_TICK, n):
		_dc_i = (_dc_i + 1) % n
		var key: Vector2i = _dc_keys[_dc_i]
		if _tumbles.size() > 0 and _tumbling_in(key):
			continue  # (one of its corpses is still falling out of the air: _tumble lays it down)
		var bk: Dictionary = _dead_cells[key]
		var d := ((Vector2(key) + Vector2(0.5, 0.5)) * DEAD_CELL).distance_to(m2)
		var near: bool = bk["near"]
		if near and d > CORPSE_NEAR_R + CORPSE_HYST:
			near = false
		elif not near and d < CORPSE_NEAR_R - CORPSE_HYST:
			near = true
		if near == bool(bk["near"]):
			continue
		bk["near"] = near
		var list: Array = bk["list"]
		for i in range(list.size() - 1, -1, -1):
			var c: Dictionary = list[i]
			if balive(c) or int(c.get("mv", 0)) == 0 or c.get("db") != key:
				list.remove_at(i)  # (revived, or died again elsewhere)
				if c.get("db") == key:
					c.erase("db")
				continue
			c["mf"] = not near
			_place(c)  # (into the other chunk: a corpse doesn't move, so only its slot does)


static func _corpse_meshes(kind: String, v: int) -> Array:
	match kind:
		"tank":
			return [BetaMeshes.tank_dead(v), BetaMeshes.tank_dead_far()]
		"warrior", "grappler", "destroyer", "laser":
			return [BetaMeshes.corpse_variant(kind, v - 1), BetaMeshes.corpse_far(kind)]
	return []


## Which corpse mesh a death leaves (1..n): by the killing blow when this machine knows it
## (c["kd"], its damage: heavy rounds and blasts blow limbs off and tear it apart, rifle fire
## splits it or snaps the stalk), else from its id. (A client that didn't make the kill may pick
## another variant than the host: cosmetic.)
func _corpse_variant(c: Dictionary) -> int:
	var k: String = bkind(c)
	var h := _hash01(float(c["id"]) * 0.731 + 0.19)
	var kd := float(c.get("kd", -1.0))
	c.erase("kd")
	if k == "tank" and int(c.get("dk", CAUSE_NONE)) == CAUSE_SWORD:
		return 5  # (hacked almost in two: tank_v2_extra dead5)
	if k == "tank" and kd >= 0.0:
		var pool: Array = BetaMeshes.TANK_DEAD_HEAVY if kd >= 3.5 else BetaMeshes.TANK_DEAD_LIGHT
		return int(pool[mini(int(h * pool.size()), pool.size() - 1)])
	if k == "grappler" and int(_cl[c["id"]]) != 0:
		# Claws shot off: the variant with that arm gone, never mirrored (_corpse) so it stays
		# on that side: 0 the right arm gone, 3 the left, 2 both.
		c["cnm"] = true
		var cl := int(_cl[c["id"]])
		return 1 + (2 if cl == 3 else (0 if cl == CLAW_BIT_R else 3))
	var pick: Dictionary = CORPSE_PICK.get(k, {})
	var cause := int(c.get("dk", CAUSE_NONE))
	var fits: Array = pick.get(cause, [])
	if pick.has("rear") and cause != CAUSE_BLAST and cause != CAUSE_SWORD:
		var d: Vector3 = c.get("dd", Vector3.ZERO)
		var yaw := float(byaw(c))
		if d.length() > 0.1 and d.normalized().dot(Vector3(-sin(yaw), 0.0, -cos(yaw))) > 0.35:
			fits = pick["rear"]  # (travelling the way it faced: shot from behind)
	if not fits.is_empty():
		return 1 + int(fits[mini(int(h * fits.size()), fits.size() - 1)])
	if k == "tank" and BetaMeshes.tank_v2_on():
		return int(BetaMeshes.TANK_DEAD_ANY[mini(int(h * BetaMeshes.TANK_DEAD_ANY.size()), BetaMeshes.TANK_DEAD_ANY.size() - 1)])  # (the sword's, 5, not last any more)
	var nv := int(CORPSE_MESHES[k]) - (1 if k in ["tank", "grappler", "destroyer"] else 0)  # (not the sword's: only a sword leaves that)
	return 1 + mini(int(h * float(nv)), nv - 1)


## The falls that are over: written settled (a handful a frame at most; nothing once they lie still).
func _settle_falls() -> void:
	_fall_i = _settle_list(_falling, _fall_i, 1.0, false)
	if _fall_i == _falling.size() and _fall_i > 0:
		_falling.clear()
		_fall_i = 0
	elif _fall_i > 256:  # a steady stream of deaths never empties it: drop the settled head
		_falling = _falling.slice(_fall_i)
		_fall_i = 0
	if not _falling_dd.is_empty():
		_fall_ddi = _settle_list(_falling_dd, _fall_ddi, maxf(_settle_d, D_CORPSE_HOLD), false)
		if _fall_ddi == _falling_dd.size():
			_falling_dd.clear()
			_fall_ddi = 0
		elif _fall_ddi > 64:
			_falling_dd = _falling_dd.slice(_fall_ddi)
			_fall_ddi = 0
	if not _falling_d.is_empty():
		_fall_di = _settle_list(_falling_d, _fall_di, _settle_d, false)
		if _fall_di == _falling_d.size():
			_falling_d.clear()
			_fall_di = 0
		elif _fall_di > 64:
			_falling_d = _falling_d.slice(_fall_di)
			_fall_di = 0
	if _fade_i < _fading.size():
		_fade_i = _settle_list(_fading, _fade_i, DEAD_FADE_T + 0.1, true)
		if _fade_i == _fading.size():
			_fading.clear()
			_fade_i = 0
		elif _fade_i > 256:
			_fading = _fading.slice(_fade_i)
			_fade_i = 0


## One settle list (_falling, _falling_d, _fading) from index i: the entries `after` s old done;
## returns the new index. A fall that's over goes into its corpse mesh (c["mvd"]) still carrying
## its fall's time and on to _fading; `settle` (_fading's): written settled (z = 0).
func _settle_list(falling: Array, i0: int, after: float, settle: bool) -> int:
	var fi := i0
	while fi < falling.size():
		var e: Array = falling[fi]
		if fposmod(_bt - float(e[1]), BT_WRAP) < after:
			break
		fi += 1
		var c: Dictionary = e[0]
		if balive(c) or float(c.get("dt", -1.0)) != float(e[1]):
			continue  # revived (or fell again since)
		var i: int = _idx[c["id"]]
		var ol: Array = _chv[c["id"]]["list"]
		if i >= ol.size() or not is_same(ol[i], c):
			continue  # gone from its chunk (or its slot is stale): leave it be
		var mm := _mmv[c["id"]] as MultiMesh
		var data := _cdm[int(c["id"])]
		if settle:
			data.b = 0.0
		else:
			_fading.append(e)
			if not c.has("mvd"):
				continue
		if c.has("mvd"):
			# (the new look) Its death played out on the live mesh: its prebuilt corpse now,
			# lying still where it fell (into the corpse chunks, as _die does without it).
			c["mv"] = int(c["mvd"])
			c.erase("mvd")
			_dead_bucket(c)
			_place(c)
			mm = _mmv[c["id"]] as MultiMesh
		mm.set_instance_custom_data(_idx[c["id"]], data)
		_cdm[int(c["id"])] = data
		(_ffv[c["id"]] as MultiMesh).set_instance_custom_data(_fi[c["id"]], data)
	return fi


## A clinger killed where it holds on (a shot, a splash: hit() / _mass_*, not shake_off / release / the
## blast, which take it off the hull first): off the pilot's list and the count sent again. It used to stay
## on the list dead: the pilot still "carried" it (pinned under it, its weight, the model's clinger, the
## wingman's "GET IT OFF!" every 12 s while pinned) until a shake happened to pop it.
func _unlatch_dead(c: Dictionary) -> void:
	_fl[c["id"]] &= ~F_LATCHED
	_set_flag(c, F_LATCHED, false)
	for slot in latched.keys():
		var list: Array = latched[slot]
		for i in list.size():
			if is_same(list[i], c):
				list.remove_at(i)
				var at := Vector3.INF
				for t in targets:
					if t.slot == slot:
						at = t.sim_pos
				if at != Vector3.INF:
					var a := randf() * TAU
					set_bpos(c, Vector3(at.x + cos(a) * 6.0, 0.0, at.z + sin(a) * 6.0))  # (it drops off beside the machine)
				set_bdet(c, true)
				latched_changed.emit(slot, list.size())
				return


var _pouncing: Array = []  # (the Grappler-class mid-pounce: _pounced_on, pounce_break)


## Drop any Grappler-class whose pounce was cut short some other way (killed, knocked down, parried, a
## guest's remote kill: its "swing" gone) - left in, it broke every pounce_break after it (the Developer
## 2026-11-20 #5: "i blocked this grappler but he still downed me").
func _prune_pouncing() -> void:
	for i in range(_pouncing.size() - 1, -1, -1):
		var c: Dictionary = _pouncing[i]
		var s = c.get("swing")
		if not (s is Dictionary) or int(s.get("a", -1)) != ATK_POUNCE or not bool(balive_or(c, false)):
			_pouncing.remove_at(i)


## Host: the pilot in this slot broke free (a sword stroke, the shield, a hard dash: main_combat; any shake: shake_off).
func pounce_break(slot: int) -> void:
	_prune_pouncing()
	if TunnelSwarm.live != null:
		TunnelSwarm.live.swings.pounce_break(slot)
	for c in _pouncing:
		var s: Dictionary = c["swing"]
		if s["p"] != null and s["p"].slot == slot and s["ph"] == "w":
			s["brk"] = true


## The Grappler-class wrestling the machine in this slot ({} none): ShieldBlock.pounce_plate's target.
func pouncer_on(slot: int) -> Dictionary:
	_prune_pouncing()
	for c in _pouncing:
		var s: Dictionary = c["swing"]
		if s["p"] != null and s["p"].slot == slot and s["ph"] == "w":
			return c
	return {}


## Host: an AI wingman breaking free after t s on it (main_combat, by chance).
func pounce_break_after(slot: int, t: float) -> void:
	_prune_pouncing()
	if TunnelSwarm.live != null:
		TunnelSwarm.live.swings.pounce_break_after(slot, t)
	for c in _pouncing:
		var s: Dictionary = c["swing"]
		if s["p"] != null and s["p"].slot == slot and s["ph"] == "w":
			s["wb"] = t


## Shake latched creatures off a pilot (a hard dodge, a boosted jump, wingman fire). Host only.
## Returns how many came off.
func shake_off(slot: int, n: int) -> int:
	pounce_break(slot)  # (a Grappler-class wrestling it: thrown off too; n 0 from a sword stroke / the shield, main_combat)
	var list: Array = latched.get(slot, [])
	var near = null
	for t in targets:
		if t.slot == slot:
			near = t
	var done := 0
	while done < n and not list.is_empty():
		var c: Dictionary = list.pop_back()
		set_bhp(c, 0.0)
		set_bdet(c, true)
		_fl[c["id"]] &= ~F_LATCHED
		_set_flag(c, F_LATCHED, false)
		var a := randf() * TAU
		var at: Vector3 = near.sim_pos if near else bpos(c)
		set_bpos(c, Vector3(at.x + cos(a) * 9.0, 0.0, at.z + sin(a) * 9.0))
		_die_q.append(c)  # (THE SHAKE-OFF QUEUE: its death a tick or two on, _die_q_tick)
		done += 1
	if done > 0:
		latched_changed.emit(slot, list.size())
	return done


func _die_q_tick() -> void:
	var k := 0
	while k < DIE_Q_PER_TICK and not _die_q.is_empty():
		var c: Dictionary = _die_q.pop_front()
		if balive(c):
			_die(c)
		k += 1


## Allied ground units (scripts/allies.gd) are prey too: main.gd adds the ones in contact to
## the targets (slot >= Allies.SLOT_BASE). When one is destroyed, the Tank-class clinging to it
## let go ALIVE and hunt on from beside the wreck (host). Returns how many.
func release(slot: int, at: Vector3) -> int:
	var list: Array = latched.get(slot, [])
	if list.is_empty():
		return 0
	# (Array.has() compares Dictionaries by value: one pass by identity flag instead.)
	for c in list:
		c["rel"] = true
	for c in _active:
		if c.has("rel"):
			c.erase("rel")  # still in the active list (latched on only just now)
	for c in list:
		var id: int = c["id"]
		_fl[c["id"]] &= ~F_LATCHED
		_set_flag(c, F_LATCHED, false)
		set_bdet(c, true)
		var a := randf() * TAU
		var x := at.x + cos(a) * 7.0
		var z := at.z + sin(a) * 7.0
		set_bpos(c, Vector3(x, Terrain.height(x, z), z))
		_cd[id] = randf_range(LEAP_CD_MIN, LEAP_CD_MAX)  # (off a wreck: it hunts on, no pounce for a while)
		_nd[id] = 0.0
		if c.has("rel"):
			c.erase("rel")
			_active.append(c)
		_set_lift(c, 0.0)
		_place(c)
	var n := list.size()
	latched[slot] = []
	latched_changed.emit(slot, 0)
	return n


func _puppet_remove(c: Dictionary) -> void:
	var i: int = c.get("pi", -1)
	if i < 0:
		return
	var last: Dictionary = _plist.pop_back()
	if last != c:
		_plist[i] = last
		last["pi"] = i
	c["pi"] = -1


## Client: my own round hit it. Keep a running estimate of its health; if this should kill
## it, it dies here and now (gore, sound, the kill) without waiting a round trip for the host.
## The host's kill message then finds it already dead. If the host never kills it (it was
## already dead to another cause, or our estimate was wrong), a later snapshot that still has
## it brings it back (_revive).
func _predict_hit(c: Dictionary, dmg: float, from: Vector3) -> void:
	set_bhp(c, float(bhp(c)) - dealt(c, dmg, from))
	if bhp(c) > 0.0:
		return
	# The host will have handled our hit by about: its newest snapshot time + the time since
	# + a round trip. Snapshots taken well after that still showing it alive mean "no".
	var lnow := Time.get_ticks_usec() / 1000000.0
	c["pk"] = _newest_ht + (lnow - _last_arr) + Net.rtt_s() + 0.25
	predicted += 1
	c["kd"] = dmg
	_die(c)


## How fast formation `b` walks its Laser-class (their custom data's z: the walk's speed, negative; 0 standing).
func _laser_drive(b: Dictionary) -> float:
	if b.get("asleep", false):
		return 0.0
	# (its formation's own drive, or (host) its measured travel: a formation a story driver moves by hand
	# has no vel, and its Laser-class slid along standing)
	var v: Vector3 = b["vel"] if not b.get("engaged", false) else Vector3.ZERO
	var av: Vector3 = b.get("av", Vector3.ZERO)
	return -snappedf(maxf(Vector2(v.x, v.z).length(), Vector2(av.x, av.z).length() if av.length() > 0.8 else 0.0), 0.5)


func _laser_write(c: Dictionary) -> void:
	var x := 0.0
	if c.has("lfs"):
		x = -(1.0 + float(c["lfs"]))
	elif c.has("lre"):
		x = -(2000.0 + float(c["lre"]))
	var z := 0.0
	if not bdet(c):
		z = _laser_drive(blobs[bblob(c)])
	elif c.has("lv"):
		z = -snappedf(float(c["lv"]), 0.5)  # (broken off, walking after its group: _laser_follow)
	var data := Color(x, _cy(c, _lift[c["id"]]), z, float(_ph[c["id"]]))
	if c.get("lcd") == data:
		return
	c["lcd"] = data
	(_mmv[c["id"]] as MultiMesh).set_instance_custom_data(_idx[c["id"]], data)
	_cdm[int(c["id"])] = data
	(_ffv[c["id"]] as MultiMesh).set_instance_custom_data(_fi[c["id"]], data)
