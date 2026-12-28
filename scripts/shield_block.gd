class_name ShieldBlock
extends RefCounted
## The Type-92 multipurpose additional armour's block (the Developer 2026-10-18; docs/shield_type92.md).
## The shield is fitted before the sortie (the livery's "shield": MechV3.set_shield, the Kagerou), left arm
## only, in place of the left-hand weapon.
##
##   LMB held (the hand weapons selected)    the poised block: the shield up across the chest, every hit
##                                           taken through it at BLOCK_TAKE (95% off)
##   the Type-79 out, RMB guard              the guard is the shield's: SWORD_GUARD_TAKE (the sword's own
##                                           guard takes half); a parry still turns a blow aside entirely
##   the poise (hidden)                      every blocked hit loads it by its full force; it drains
##                                           (POISE_DRAIN, after POISE_HOLD s quiet). Past POISE_MAX the
##                                           shield is knocked aside: the hit lands at BREAK_TAKE, and no
##                                           block for BREAK_T s
## Remote machines see the block from the net flags (PilotMech.SHIELD_BIT, remote_pilot.gd).

const BLOCK_TAKE := 0.05
## Where a blow must come from (the Developer 2026-10-18): the active block (LMB, or the sword's guard through
## it) only stops what comes at the front (FRONT_COS: within ~75 deg of straight ahead); just carried, the
## shield only covers the left side, where it hangs (LEFT_SIN: the blow's way from the left of the facing
## at least this much), at PASSIVE_TAKE. The blow's way: the nearest live BETA to the machine when it lands
## (a Grappler-class blow: the nearest Grappler-class); none found: the front (a blow out of nowhere, a
## sparring TSF's cut: it's in front of you).
const FRONT_COS := 0.26
const LEFT_SIN := 0.5
const PASSIVE_TAKE := 0.3
const PASSIVE_MELEE := false
const MELEE_KINDS := ["warrior", "tank", "grappler", "grappler_slam", "ram", "ram_tank", "tsf_sword"]
const FROM_R := 45.0  # m: how far to look for the BETA that struck
const SWORD_GUARD_TAKE := 0.15
const BREAK_TAKE := 0.6
const POISE_MAX := 100.0
## What a blocked hit costs the poise, by its kind (a blow's force, not its damage: the swarm's amounts are
## small and a Grappler-class's is a scale): a held block takes about eight Soldier-class blows in a quick
## run, three Grappler-class swipes, two slams.
## (2026-10-19, the Developer: "shield doesn't seem to work, I get 1 or 2 shotted by grappler": a swarm's
## Soldier-class nibbles, 12 apiece, knocked it aside every few seconds and the Grappler-class blows came through
## whole. Now the small BETA barely shake it (POISE_SMALL: and they don't hold off the poise's recovery); the big
## blows as before.)
const POISE_HIT := {"warrior": 2.0, "tank": 3.0, "ram": 40.0, "ram_tank": 25.0, "grappler": 34.0, "grappler_slam": 55.0,
	"tsf_sword": 30.0}
const POISE_OTHER := 15.0
const POISE_SMALL := 5.0  # a hit costing less than this doesn't reset the quiet before the poise drains
const POISE_HOLD := 0.8
const POISE_DRAIN := 30.0  # per second
const BREAK_T := 3.0
const RAISE_T := 0.15  # s from the press to a block that holds
## A PERFECT block (the Developer: "perfect blocks still doable"): the shield raised no more than PERFECT_T
## before a front blow lands: nothing gets through, the poise untouched, a ringing clang.
const PERFECT_T := 0.3

var main: Node
var player: PilotMech
var model: MechModel
var poise := 0.0
var broken_t := 0.0  # > 0: knocked aside, this many seconds still to recover
var _quiet := 0.0
var _up_t := 0.0  # s the block has been held
var blocking := false  # the LMB block (raised and holding)
var blocks := 0  # blows taken on the raised block, perfect or not (the simulator's CLOSE COMBAT counts them)
static var _log := "--shieldlog" in OS.get_cmdline_user_args()  # (tests: every hit through it printed)
static var _hold := "--shieldhold" in OS.get_cmdline_user_args()  # (tests: the block held throughout)


static var me: ShieldBlock = null  # (this machine's pilot's: the shared rules below find the player's shield through it)


func _init(m: Node) -> void:
	main = m
	player = m.player
	model = m.player_model
	me = self


func fitted() -> bool:
	return model != null and model.shield_fitted


## THE LASER BLOCK (the Developer 2026-10-28: "the shield blocks one laser shot and melts"): a raised Type-92 facing
## the Laser-class (within LASER_COS of the machine's front: a generous arc, ~100 degrees either side) takes the
## strike whole and melts off the arm: gone, the hand empty (no rifle came with it). Never a Heavy Laser-class's (it
## burns through). Carried, not raised: no help. Player and AI alike (laser_faces, melt; ShieldAI.laser_block).
const LASER_COS := -0.17
var melted := false


static func laser_faces(pos: Vector3, yaw: float, from: Vector3) -> bool:
	if from == Vector3.INF:
		return true  # (no source given: a raised shield's taken it)
	var to := Vector2(from.x - pos.x, from.z - pos.z)
	if to.length() < 0.5:
		return true
	var fwd := Vector2(-sin(yaw), -cos(yaw))
	return to.normalized().dot(fwd) >= LASER_COS


## Melt a model's shield off (player or AI): the sparks, the slag, the arm bare.
static func melt(mo: MechModel, at: Vector3) -> void:
	# (the slag comes off the arm: the shield's own mesh, charred and glowing, thrown down and away, ShieldHusk)
	var shn: Node3D = mo.style_state.get("v3_shield")
	if shn != null and shn.is_inside_tree():
		for c in shn.get_children():
			if c is MeshInstance3D and (c as MeshInstance3D).mesh != null:
				var out: Vector3 = (c as MeshInstance3D).global_position - Vector3(at.x, (c as MeshInstance3D).global_position.y, at.z)
				ShieldHusk.drop(c, mo.get_parent(), (out.normalized() if out.length() > 0.1 else Vector3.ZERO) * 9.0)
				break
	MechV3.set_shield(mo, false)
	mo.shield_gone = true
	mo.shield_block = false
	mo.shield_broken = false
	mo._hands_state()
	if Game.gore != null:
		for _i in 24:
			Game.gore.spark(at, Vector3(randf_range(-1, 1), randf_range(0.2, 1.4), randf_range(-1, 1)).normalized() * randf_range(15.0, 50.0))
	if Game.bombing != null:
		Game.bombing.explosion(at, 0.25)


## THE STINGER BLOCK (the Developer 2026-11-16: "Can they also tank one fort class stinger hit, the stinger should impale
## the shield and rip it away, if the player was blocking or they were positioned with shield vaguely facing the stinger"):
## a Fort-class stinger strike that would run the machine through takes the Type-92 instead, raised and facing the barb
## (LASER_COS, the laser's arc) or just carried with its face toward it (STING_COS round the carried shield's face:
## out to its side, STING_HANG forward of square). The barb rips it off the arm and carries it away (FortClass._rip);
## the machine's slammed by the cord's weight, alive. One save: the shield's gone. Player and AI alike.
const STING_COS := 0.4  # (66 deg round the carried shield's face: from just past dead ahead round to a little behind its side)
const STING_HANG := 0.6  # rad forward of straight out to its side: where the carried shield faces
var ripped: ShieldHusk = null  # (the last one torn off: the Fort's barb carries it, FortClass._rip)


## Does the shield of a machine at `yaw` (on `side`, raised or not) face a barb travelling `way`?
static func stinger_faces(yaw: float, side: int, raised: bool, way: Vector3) -> bool:
	var to := Vector2(-way.x, -way.z)  # (back along the barb: where it came from)
	if to.length() < 0.05:
		return raised  # (straight down on it: only the raised shield's over the cockpit)
	to = to.normalized()
	var fwd := Vector2(-sin(yaw), -cos(yaw))
	if raised and to.dot(fwd) >= LASER_COS:
		return true
	var out := Vector2(cos(yaw), -sin(yaw)) * (1.0 if side == 1 else -1.0)
	return to.dot(out * cos(STING_HANG) + fwd * sin(STING_HANG)) >= STING_COS


## Tear a model's shield off whole (player or AI): the arm bare, the shield's mesh left as a husk for the barb to carry.
static func rip(mo: MechModel) -> ShieldHusk:
	var h: ShieldHusk = null
	var shn: Node3D = mo.style_state.get("v3_shield")
	if shn != null and shn.is_inside_tree():
		for c in shn.get_children():
			if c is MeshInstance3D and (c as MeshInstance3D).mesh != null:
				h = ShieldHusk.drop(c, mo.get_parent(), Vector3.ZERO, false)
				break
	if h != null:
		h.held = true
	MechV3.set_shield(mo, false)
	mo.shield_gone = true
	mo.shield_block = false
	mo.shield_broken = false
	mo._hands_state()
	if Game.gore != null:
		var at := mo.global_position + Vector3(0, 7, 0)
		for _i in 16:
			Game.gore.spark(at, Vector3(randf_range(-1, 1), randf_range(0.2, 1.4), randf_range(-1, 1)).normalized() * randf_range(10.0, 35.0))
	return h


## The player's: a Fort-class stinger travelling `way` that would run the machine through: taken on the shield (true,
## torn away: `ripped`), or not (false).
func stinger_block(way: Vector3) -> bool:
	ripped = null
	if not fitted() or not player.alive or player.phase != "mech":
		return false
	if not stinger_faces(float(player.yaw), model.shield_side, model.shield_block and broken_t <= 0.0, way):
		return false
	melted = true
	ripped = rip(model)
	_shield_lost()
	main.cockpit.jolt(1.6)
	_sfx("sword_clang", 10.0)
	main.hud.toast("SHIELD TORN AWAY - IT TOOK A FORT-CLASS STINGER", 4.0)
	LogBatch.out("SHIELD STINGER BLOCK: the player's Type-92 took a Fort-class stinger and was torn away")
	return true


# --- What the shield is for besides the save (the Developer 2026-11-19: "shields currently feel a bit weak and useless,
# the only benefits are the extra life saves but otherwise a gun is absolutely the better choice"; "try all 4") ---

## 1. THE BASH (MMB with the shield fitted: the grip key, which does nothing else then): the shield punched out in front.
## Small BETA in BASH_R and the front cone (BASH_COS) are thrown off their feet (Swarm._fling) and held off attacking
## BASH_STUN s; a Grappler-class reels (Swarm.parry_stun, BASH_G_STUN); and the last clinger on the shield's side of
## the hull (its arm, the torso, the head) is knocked off alive. BASH_CD s between bashes; not while knocked aside.
const BASH_R := 15.0
const BASH_COS := 0.45  # (about 63 deg either side of straight ahead)
const BASH_CD := 1.1
const BASH_FLING := 14.0  # m/s the small ones go flying at
const BASH_STUN := 1.8
const BASH_G_STUN := 1.1
const BASH_POSE := 0.35  # s the shield's held up and out for the blow
const BASH_KINDS := ["tank", "warrior"]
var bashes := 0
var plates := PLATES  # (the Type-92's reactive plates left: THE PLATES)
var _had_shield := false
var _bash_cd := 0.0
var _bash_t := 0.0


## THE JIAN STRIKES BACK ON ITS OWN (the Developer 2026-12-04: "unlike the other round shield, when this blocks it doesnt use
## reactive plates, but it instead does an auto-bash which kills tank class outright, and stuns and injures grappler class.
## But the auto block only works when actively blocking"): a blow from a small BETA or a Grappler-class taken on the RAISED
## Jian (the block held, not just carried) throws its bash by itself: the same blow as the key's (the edge: the small ones in
## front cut down, a Grappler-class cut and reeling), BASH_CD apart, without the key's step forward. Carried, not raised:
## nothing of this (the Tank-class that leap at that side still bounce off it alive: deflects, below). The poise builds as
## ever: it has no plates, a heavy enough blow still knocks it aside.
const AUTO_BASH_KINDS := ["warrior", "tank", "grappler", "grappler_slam"]
var auto_bashes := 0


func bash(auto := false) -> void:
	if not fitted() or broken_t > 0.0 or _bash_cd > 0.0 or not player.alive or player.phase != "mech" or player.downed:
		return
	if auto:
		auto_bashes += 1
	_bash_cd = BASH_CD
	_bash_t = BASH_POSE
	bashes += 1
	main.cockpit.gesture("bash")
	main.cockpit.jolt(0.6)
	_sfx("sword_clang", 4.0)
	var fwd: Vector3 = player.flat_forward()
	if player.grounded and not auto:
		player.vel += fwd * 6.0  # (the weight behind it: a short shove forward)
	bash_hits(player.slot, player.pos, fwd, player.flat_right() * (1.0 if model.shield_side == 1 else -1.0), model.shield_side, edged(model))
	if main.has_method("self_cleared") and _bash_off:
		main.self_cleared()


static var _bash_off := false  # (the last bash_hits knocked a clinger off)


## The bash's blow (player and AI): from a machine on `slot` at `pos` facing `fwd`, its shield out to `side` (unit, flat).
## Host only (a client: the BETA are the host's). Returns how many it moved.
static func bash_hits(slot: int, pos: Vector3, fwd: Vector3, side: Vector3, shield_side: int, edge := false) -> int:
	_bash_off = false
	var sw = Game.swarm
	if sw == null:
		return 0
	if not sw.authority:  # (a guest's bash: the host's BETA flung, reeled, cut: cq, docs/MP_AUDIT.md 9)
		sw.cq_send("sb", {"pos": pos, "fwd": fwd, "side": side, "ss": shield_side, "edge": edge})
		return 0
	var cut := 0
	var thrown := 0
	var reeled := 0
	for c in sw.near(pos, BASH_R):
		if not Swarm.balive(c) or Swarm.blatched(c) or Swarm.bair(c):
			continue
		var k := String(Swarm.bkind(c))
		if not (k in BASH_KINDS or k == "grappler"):
			continue
		var to: Vector3 = Swarm.bpos(c) - pos
		to.y = 0.0
		if to.length() < 0.5 or to.normalized().dot(fwd) < BASH_COS:
			continue
		if k == "grappler":
			if edge:  # (THE JIAN'S EDGE on a Grappler-class: cut, EDGE_G_DMG of its 6, and reeling longer)
				sw.hit_cause = Swarm.CAUSE_AP
				sw.hit(c, EDGE_G_DMG, -to.normalized(), slot, Swarm.bpos(c) + Vector3(0, 6, 0))
			if Swarm.balive(c):
				sw.parry_stun(c, pos, EDGE_G_STUN if edge else BASH_G_STUN)
			reeled += 1
		elif edge:
			_edge_kill(sw, c, to.normalized(), slot)  # (THE JIAN'S EDGE: cut down where it stands)
			cut += 1
		else:
			sw._fling(c, to.normalized(), BASH_FLING)
			sw._cd[int(c["id"])] = maxf(float(sw._cd[int(c["id"])]), BASH_STUN)
			thrown += 1
	if TunnelSwarm.live != null:
		var tb: Array = TunnelSwarm.live.bash(pos, fwd, BASH_R, BASH_COS, EDGE_DMG if edge else 0.0, EDGE_G_DMG if edge else 0.0, BASH_FLING, BASH_STUN, EDGE_G_STUN if edge else BASH_G_STUN, slot)
		cut += int(tb[0])
		thrown += int(tb[1])
		reeled += int(tb[2])
	var ck := bash_clinger_k(sw, slot, shield_side)
	if ck >= 0:
		var c: Dictionary = sw.take_latched_at(slot, ck)
		if not c.is_empty():
			var land: Vector3 = pos + (fwd + side).normalized() * 14.0
			if edge:
				sw.crush_taken(c, Vector3(land.x, Terrain.height(land.x, land.z), land.z))  # (the edge through it as it comes off)
				if Game.gore != null:
					Game.gore.burst(pos + side * 5.0 + Vector3(0, 9, 0), 1.2, Color(0.55, 0.06, 0.05), 14)
			else:
				sw.toss_land(c, land, BASH_STUN)
			_bash_off = true
	LogBatch.out("SHIELD BASH slot %d (%s): %d cut down, %d thrown, %d Grappler-class reeling, %s" % [slot, "JIAN'S EDGE" if edge else "TYPE-92",
		cut, thrown, reeled, "a clinger knocked off" if _bash_off else "no clinger in reach"])
	return cut + thrown + reeled + (1 if _bash_off else 0)


## THE JIAN'S EDGE (the Developer 2026-11-19: "the shield bash for the jian shield uses its edge so it kills tank class
## outright"; "the jian is offensive shield, the rounder shield is more defensive"): a small one in the bash cut down.
const EDGE_DMG := 10.0
const EDGE_G_DMG := 3.0  # (a Grappler-class has 6: two punches kill it; 2.0 first, the Developer 2026-12-04: "change to 3hp for grap")
const EDGE_G_STUN := 2.0


static func _edge_kill(sw, c: Dictionary, dir: Vector3, slot: int) -> void:
	sw.hit_cause = Swarm.CAUSE_AP
	sw.hit_sword = true  # (the blade's corpses: split open)
	sw.hit(c, EDGE_DMG, -dir, slot, Swarm.bpos(c) + Vector3(0, 2, 0))
	sw.hit_sword = false


## Whose shield has the edge (the Jian's) rather than the reactive plates (the Type-92's): the registry's "style" "edged".
static func edged(mo: MechModel) -> bool:
	return mo != null and String(Equipment.shield(MechV3.shield_kind(mo.livery)).get("style", "plates")) == "edged"


## A fresh shield's plates (the Type-92's PLATES; a modded shield's "plates"; an edged one none).
static func plates_of(mo: MechModel) -> int:
	if mo == null:
		return PLATES
	return int(Equipment.shield(MechV3.shield_kind(mo.livery)).get("plates", PLATES))


## THE TYPE-92'S REACTIVE PLATES (the Developer 2026-11-19: "that shield has reactive plates, so when the block would be
## broken otherwise e.g. by a grappler, the plates 'fire' and either stun or kill the attacker, it has ~7 charges"): a blow
## that would knock the Type-92 aside (the poise past POISE_MAX) fires a plate instead: the block holds (the poise
## cleared), and the BETA that struck (the nearest in front, of the blow's kind) takes the blast: a small one killed, a
## Grappler-class PLATE_G_DMG (of its 6) and reeling PLATE_G_STUN s (two plates kill it). PLATES a shield; then the
## block breaks as before. The Jian's has none. Player and AI; a fresh shield (the supply drop) a fresh set.
const PLATES := 7
const PLATE_G_DMG := 3.5
const PLATE_G_STUN := 2.5


## The plate's blast drawn (each machine its own): PlateBurst off the shield's face on `mo`, else in front of `pos`.
## (docs/MP_AUDIT.md 2: a plate's burst was seen and heard on its own machine alone.) A burst off a machine that's this
## game's own (the player's, the host's AI wing's) goes to the others (fx "splt", on_fx); one the host works for a guest's
## shield (cq) has no picture of its own: the guest's comes.
static var _fx_quiet := false
static var _fx_from_net := false
static func on_fx(pos: Vector3, fwd: Vector3) -> void:
	var best: MechModel = null
	var bd := 40.0
	for w in Game.wing:
		if is_instance_valid(w) and w.get("model") is MechModel and (w.pos as Vector3).distance_to(pos) < bd:
			bd = (w.pos as Vector3).distance_to(pos)
			best = w.model
	_fx_from_net = true
	plate_fx(best, pos, fwd.normalized() if fwd.length() > 0.1 else Vector3.FORWARD)
	_fx_from_net = false


static func plate_fx(mo: MechModel, pos: Vector3, fwd: Vector3) -> void:
	if _fx_quiet:
		return
	if mo != null and not _fx_from_net and Net.online():
		Net.send_fx("splt", pos, fwd)
	var at := Game.to_render(pos + fwd * 5.0 + Vector3(0, 8, 0))
	var parent: Node = Game.world_root
	if mo != null:
		var shn: Node3D = mo.style_state.get("v3_shield")
		if shn != null and shn.is_inside_tree():
			at = shn.global_position + fwd * 1.5
		if mo.get_parent() != null:
			parent = mo.get_parent()
	PlateBurst.spawn(parent, at, fwd)
	plate_crack(at + Game.origin)
	if Game.gore != null:
		var g := at + Game.origin  # (the gore's frame is the game's: Game.to_render undone)
		for _i in 14:
			Game.gore.spark(g, (fwd + Vector3(randf_range(-0.6, 0.6), randf_range(-0.2, 0.6), randf_range(-0.6, 0.6))).normalized() * randf_range(25.0, 60.0))


## THE CRACK (the Developer 2026-11-20: "give the reactive plates a sharper explosive crack"): the plate's charge heard
## as a hard, short detonation, not the dull boom it had (shell_blast): a sharp metal crack on top (ap_hit, pitched up), a
## short explosive bang under it (expl_part, pitched up so it snaps rather than rolls) and the fragments' crackle
## (spark_burst). `at` in the game's frame; heard from wherever the player is.
static func plate_crack(at: Vector3) -> void:
	if Game.sfx == null:
		return
	var d := 0.0
	if Game.player != null:
		d = at.distance_to(Game.player.pos)
	Game.sfx.play("ap_hit", 6.0, 0.05, d, 1.25, 120.0)
	Game.sfx.play("expl_part", 3.0, 0.05, d, 1.3, 160.0)
	Game.sfx.play("spark_burst", 0.0, 0.08, d, 1.1, 80.0)


## A plate fires from a machine at `pos` facing `yaw`, at what struck it (`kind`: the blow's). Host's BETA only.
static func plate_fire(slot: int, pos: Vector3, yaw: float, kind: String, mo: MechModel = null) -> void:
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	plate_fx(mo, pos, fwd)
	var sw = Game.swarm
	if sw == null:
		return
	if not sw.authority:  # (a guest's plate: what struck it hurt on the host)
		sw.cq_send("sp", {"pos": pos, "yaw": yaw, "kind": kind})
		return
	var best := {}
	var bd := FROM_R
	for c in sw.near(pos, FROM_R) + TunnelSwarm.grapplers(pos, FROM_R):
		var k := String(Swarm.bkind(c))
		if not Swarm.balive(c) or Swarm.blatched(c) or k == "destroyer" or k == "laser":
			continue
		if kind.begins_with("grappler") != (k == "grappler"):
			continue
		var to: Vector3 = Swarm.bpos(c) - pos
		to.y = 0.0
		var d := to.length()
		if d < bd and (d < 0.5 or (to / d).dot(fwd) >= FRONT_COS):
			bd = d
			best = c
	if best.is_empty():
		LogBatch.out("SHIELD PLATE slot %d fired at a %s blow: nothing in front to take it" % [slot, kind])
		return
	sw.hit_cause = Swarm.CAUSE_BLAST
	if best.has("tun"):
		TunnelSwarm.live.hit(int(best["tun"]), PLATE_G_DMG, Vector3.INF, -fwd, slot, Swarm.CAUSE_BLAST)
		TunnelSwarm.renew(best)
		if Swarm.balive(best):
			sw.parry_stun(best, pos, PLATE_G_STUN)
	elif String(Swarm.bkind(best)) == "grappler":
		sw.hit(best, PLATE_G_DMG, -fwd, slot, Swarm.bpos(best) + Vector3(0, 8, 0))
		if Swarm.balive(best):
			sw.parry_stun(best, pos, PLATE_G_STUN)
	else:
		sw.hit(best, EDGE_DMG, -fwd, slot, Swarm.bpos(best) + Vector3(0, 2, 0))
	LogBatch.out("SHIELD PLATE slot %d fired: %s #%d %s" % [slot, Swarm.bkind(best), int(best["id"]), "killed" if not Swarm.balive(best) else "hurt and reeling"])


## THE PLATE ON A POUNCE (the Developer 2026-11-20: "it should use reactive plates blowing out to kill grappler" ... "make it
## 1 plate for grappler they have less mass than destroyer"): the player's raised Type-92 with a plate left, a Grappler-class
## wrestling the machine: one plate fires into it and kills it. True: a plate fired (the throw-off carries on as ever).
## No plate left: false, the shield only throws it off. The kill is the host's (as plate_brace's).
func pounce_plate() -> bool:
	if not fitted() or not model.shield_block or model.shield_broken or edged(model) or plates <= 0:  # (raised: the same "up" that throws it off, not the block's RAISE_T hold)
		return false
	var yaw := float(player.yaw)
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	plate_fx(model, player.pos, fwd)
	plates -= 1
	main.cockpit.jolt(1.2)
	var sw = Game.swarm
	var c: Dictionary = sw.pouncer_on(player.slot) if sw != null and sw.authority else {}
	if sw != null and not sw.authority:
		sw.cq_send("pp", {})  # (a guest's: the host kills the one wrestling this slot)
	if c.is_empty() and sw != null and sw.authority and TunnelSwarm.live != null:
		c = TunnelSwarm.live.pounced(player.slot)
	if c.has("tun"):
		TunnelSwarm.live.hit(int(c["tun"]), 9999.0, Vector3.INF, -fwd, player.slot, Swarm.CAUSE_BLAST)
		TunnelSwarm.renew(c)
	elif not c.is_empty():
		sw.hit_cause = Swarm.CAUSE_BLAST
		sw.hit(c, 9999.0, -fwd, player.slot, Swarm.bpos(c) + Vector3(0, 8, 0))
	LogBatch.out("SHIELD PLATES slot %d: one plate %s a pouncing Grappler-class (%d left)" % [player.slot, "killed" if not c.is_empty() and not Swarm.balive(c) else "fired at", plates])
	return true


## The last clinger on slot's hull the shield can reach (its own arm, the torso, the head): its index, -1 none.
static func bash_clinger_k(sw, slot: int, shield_side: int) -> int:
	var list: Array = sw.latched.get(slot, [])
	var arm := Swarm.CLING_PARTS.find("r_arm" if shield_side == 1 else "l_arm")
	for k in range(list.size() - 1, -1, -1):
		var part := int((list[k] as Dictionary).get("part", 0))
		if part == arm or part == 0 or part == 1:
			return k
	return -1


## 2. THE CARRIED SHIELD KEEPS THEM OFF: a Tank-class leaping (or grabbing as it's run into) at the hull on the shield's
## side (DEFLECT_COS round straight out to that side), or at the front with the shield raised (LASER_COS, the block's arc),
## is knocked away by it instead of latching on (Swarm._fly / _contact: flung). Not low down (the legs: under DEFLECT_Y0)
## or over the head. Player and AI alike; not while it's knocked aside.
const DEFLECT_COS := 0.3  # (about 72 deg round straight out to the shield's side: not straight ahead)
const DEFLECT_Y0 := 4.5  # m over the machine's feet: below it, the legs
const DEFLECT_Y1 := 17.0
const DEFLECT_STUN := 2.0  # s a knocked-away one waits before it tries again


static func model_of(p) -> MechModel:
	if p == null:
		return null
	if me != null and p == me.player:
		return me.model
	if p is Wingman:
		return (p as Wingman).model
	if p is RemotePilot:  # (another human's machine: its shield's fit, block and break come with its state. docs/MP_AUDIT.md 10: it was
		# null here, so the host's leaping Tank-class were never turned by a guest's shield, and it covered nobody)
		return (p as RemotePilot).model
	return null


static func deflects(p, at: Vector3) -> bool:
	var mo := model_of(p)
	if mo == null or not mo.shield_fitted or mo.shield_broken or p.get("phase") != "mech":
		return false
	var rel: Vector3 = at - (p.sim_pos as Vector3)
	if rel.y < DEFLECT_Y0 or rel.y > DEFLECT_Y1:
		return false
	var to := Vector2(rel.x, rel.z)
	if to.length() < 0.05:
		return false
	to = to.normalized()
	var yaw := float(p.yaw)
	var fwd := Vector2(-sin(yaw), -cos(yaw))
	if mo.shield_block and to.dot(fwd) >= LASER_COS:
		return true
	var out := Vector2(cos(yaw), -sin(yaw)) * (1.0 if mo.shield_side == 1 else -1.0)
	return to.dot(out) >= DEFLECT_COS


## 3. THE BRACE. The player's raised shield takes a charge on the same
## sliding or jet-assisted guard as the swords, absorbing all damage.
## BRACE_SLIDE / BRACE_ARM remain the legacy response for AI machines.
const BRACE_SLIDE := 7.0
const BRACE_ARM := 10.0


## The Destroyer-class that struck a machine at `pos` facing `yaw` from its front (FRONT_COS), stopped dead; {} none.
static func brace_stop(pos: Vector3, yaw: float, stop := true) -> Dictionary:
	var sw = Game.swarm
	if sw == null:
		return {}
	var best := {}
	var bd := SHOVE_R
	var fwd := Vector2(-sin(yaw), -cos(yaw))
	for c in sw.near(pos, SHOVE_R) + TunnelSwarm.rammers(pos):
		if String(Swarm.bkind(c)) != "destroyer" or not Swarm.balive(c):
			continue
		var to := Vector2(Swarm.bpos(c).x - pos.x, Swarm.bpos(c).z - pos.z)
		if to.length() < bd and to.length() > 0.5 and to.normalized().dot(fwd) >= FRONT_COS:
			bd = to.length()
			best = c
	if best.is_empty():
		return {}
	if best.has("tun"):
		return best  # (the tunnels': its blow has stopped it already, TunnelSwarm._attack)
	if sw.authority and stop:
		Swarm.set_bv(best, 0.0)
		sw._d_flinch(best, true)
	elif stop:
		sw.cq_send("ds", {"id": int(best["id"]), "plate": 0})  # (a guest's brace: the host stops it)
	return best


## THE PLATES ON A CHARGE (the Developer 2026-11-20: "when blocking a destroyer, have it use up 2 charges but it kills the
## destroyer and stops their charge, if only one charge left it stops the charge but destroyer is just stunned"): a Destroyer-
## class braced on a raised Type-92 with plates left. Two plates: it's killed where it stands. One: stopped and stunned,
## held PLATE_D_STUN s before it moves again. Returns the plates used.
## ONE PLATE A CHARGE (the Developer 2026-11-27, playtest report #14: "change reactive plate useage to 1 per destroyer
## charge imo"): PLATE_D_COST plates a charge (was 2), player and AI alike: the one plate kills it where it stands and
## stops the charge, as the two did. (One charge is one Destroyer-class's ram on that machine: the blow's dedupe,
## DestroyerImpact.DEDUPE_MS, and the Destroyer-class dead, so no second plate goes on it.) With fewer than
## PLATE_D_COST left (never, at 1) the old last-plate rule: stopped and stunned only.
const PLATE_D_COST := 1
const PLATE_D_STUN := 3.0
## THE SLIDE (the Developer 2026-11-20: "add a backwards slide when you stop a destroyer charge with your reactive plates
## block"): on its feet, the charge's weight drives the machine back away from the Destroyer-class, braced and ploughing
## (PilotMech.skidding: the slide marks, dirt, scrape and rumble), from PLATE_SLIDE_V eased off to a stop over
## PLATE_SLIDE_T (about 18 m; 9 m till the Developer 2026-11-28: "knocked back further ... about double what it is now":
## 18 m/s over 1.0 s -> 26 over 1.4). In the air it's the glance as before.
const PLATE_SLIDE_V := 26.0  # m/s (94 km/h)
const PLATE_SLIDE_T := 1.4
var _slide_t := 0.0
var _slide_dir := Vector3.ZERO


static func plate_brace(slot: int, pos: Vector3, yaw: float, d: Dictionary, left: int, mo: MechModel = null) -> int:
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var used := mini(PLATE_D_COST, left)
	plate_fx(mo, pos, fwd)
	for k in range(1, used):
		plate_fx(mo, pos + fwd.cross(Vector3.UP) * 1.5 * k, fwd)  # (a further plate beside the first: none at PLATE_D_COST 1)
	var sw = Game.swarm
	if sw == null or d.is_empty() or not Swarm.balive(d):
		return used
	if d.has("tun"):  # (the tunnels': a guest's goes to the host from there)
		if used == PLATE_D_COST and TunnelSwarm.live != null:
			TunnelSwarm.live.hit(int(d["tun"]), 9999.0, Vector3.ZERO, Vector3.ZERO, slot)
			LogBatch.out("SHIELD PLATES slot %d: %d plate(s) killed a tunnel Destroyer-class #%d mid-charge" % [slot, used, int(d["tun"])])
		return used
	if not sw.authority:  # (a guest's plates on a charge: the host kills or stuns it)
		if used > 0:
			sw.cq_send("ds", {"id": int(d["id"]), "plate": 1 if used == PLATE_D_COST else 2})
		return used
	if used == PLATE_D_COST:
		sw.hit_cause = Swarm.CAUSE_BLAST
		sw.hit(d, 9999.0, Vector3.ZERO, slot)
		LogBatch.out("SHIELD PLATES slot %d: %d plate(s) killed a Destroyer-class #%d mid-charge" % [slot, used, int(d["id"])])
	else:
		d["dst"] = float(sw._herd_t) + PLATE_D_STUN
		LogBatch.out("SHIELD PLATES slot %d: the last plate stopped a Destroyer-class #%d, stunned %.1f s" % [slot, int(d["id"]), PLATE_D_STUN])
	return used


## The host: a guest's shield on the host's BETA (Swarm.cq_apply passes its shield ops on; docs/MP_AUDIT.md 9: the bash, the
## reactive plates and the Destroyer-class brace were the host's only, a guest's plate spent and nothing hurt).
##   sb {pos, fwd, side, ss, edge}  the bash          sp {pos, yaw, kind}  a plate at what struck it
##   pp {}                          a plate into the Grappler-class wrestling it
##   ds {id, plate}                 that Destroyer-class's charge braced: plate 0 stopped, 1 killed, 2 stopped and stunned
static func cq(slot: int, op: String, d: Dictionary) -> bool:
	var sw = Game.swarm
	if sw == null or not sw.authority:
		return false
	var v3 := func(k: String, fb: Vector3) -> Vector3:
		var v = d.get(k)
		return v if v is Vector3 and (v as Vector3).is_finite() else fb
	_fx_quiet = true  # (its plates' bursts are its own machine's to show: fx "splt")
	var done := _cq(slot, op, d, v3)
	_fx_quiet = false
	return done


static func _cq(slot: int, op: String, d: Dictionary, v3: Callable) -> bool:
	var sw = Game.swarm
	match op:
		"sb":
			var fwd: Vector3 = v3.call("fwd", Vector3.FORWARD)
			var side: Vector3 = v3.call("side", Vector3.RIGHT)
			if not d.get("pos") is Vector3 or fwd.length() < 0.5:
				return false
			bash_hits(slot, v3.call("pos", Vector3.ZERO), fwd.normalized(), side.normalized() if side.length() > 0.1 else Vector3.RIGHT, int(d.get("ss", 1)), bool(d.get("edge", false)))
			return true
		"sp":
			if not d.get("pos") is Vector3:
				return false
			plate_fire(slot, v3.call("pos", Vector3.ZERO), float(d.get("yaw", 0.0)), String(d.get("kind", "")), null)
			return true
		"pp":
			var c: Dictionary = sw.pouncer_on(slot)
			if c.is_empty() and TunnelSwarm.live != null:
				c = TunnelSwarm.live.pounced(slot)
				if not c.is_empty():
					TunnelSwarm.live.hit(int(c["tun"]), 9999.0, Vector3.INF, Vector3.ZERO, slot, Swarm.CAUSE_BLAST)
					return true
			if c.is_empty():
				return false
			sw.hit_cause = Swarm.CAUSE_BLAST
			sw.hit(c, 9999.0, Vector3.ZERO, slot, Swarm.bpos(c) + Vector3(0, 8, 0))
			return true
		"ds":
			var id := int(d.get("id", -1))
			if id < 0 or id >= sw.creatures.size():
				return false
			var c: Dictionary = sw.creatures[id]
			if String(Swarm.bkind(c)) != "destroyer" or not Swarm.balive(c):
				return false
			var plate := int(d.get("plate", 0))
			if plate == 1:
				sw.hit_cause = Swarm.CAUSE_BLAST
				sw.hit(c, 9999.0, Vector3.ZERO, slot)
			else:
				Swarm.set_bv(c, 0.0)
				sw._d_flinch(c, true)
				if plate == 2:
					c["dst"] = float(sw._herd_t) + PLATE_D_STUN
			LogBatch.out("SHIELD slot %d (a guest's): a Destroyer-class #%d %s" % [slot, id, ["stopped", "killed by its plate", "stopped and stunned by its last plate"][clampi(plate, 0, 2)]])
			return true
	return false


## THE PLATES ON A FORT-CLASS CRASH (the Developer's playtest 2026-11-21, HORDE: "instant death slow crash with fort class
## WITH shield blocked, give me a reactive plate charge as well here like with destroyers"): flown into a Fort-class's leg
## or hide with the Type-92 raised and its face toward what was hit (within FORT_CRASH_COS of the machine's front), the
## plates take the crash: one plate for a crash that would only hurt, two (or the last) for one that would kill. The
## block holds, nothing is broken, and the machine is blown back off the hide. The Fort-class shrugs the blast off.
## `n`: the push out of it (from the surface toward the machine); `v`: the crash's speed into it (m/s, after hardness).
const FORT_CRASH_COS := 0.25  # (~75 degrees either side of the nose)
const FORT_CRASH_KICK := 14.0  # m/s blown back off the hide


func fort_crash(n: Vector3, v: float) -> bool:
	if not fitted() or broken_t > 0.0 or player.downed or player.phase != "mech" or not model.shield_block or not blocking:
		return false
	if edged(model) or plates <= 0 or v < PilotMech.CRASH_HARMLESS:
		return false
	var fwd: Vector3 = player.flat_forward()
	var into := Vector3(-n.x, 0.0, -n.z)
	if into.length() > 0.1 and into.normalized().dot(fwd) < FORT_CRASH_COS:
		return false  # (hit with its side or back: the shield wasn't between)
	var used := mini(2 if v >= PilotMech.CRASH_LETHAL else 1, plates)
	plates -= used
	poise = 0.0
	plate_fx(model, player.pos, fwd)
	if used == 2:
		plate_fx(model, player.pos + fwd.cross(Vector3.UP) * 1.5, fwd)
	var along: Vector3 = player.vel + n * maxf(-player.vel.dot(n), 0.0)  # (what of its speed ran along the hide)
	player.vel = along * 0.4 + n * FORT_CRASH_KICK
	main.cockpit.jolt(1.4)
	_sfx("sword_clang", 6.0)
	LogBatch.out("SHIELD PLATES: the player's Type-92 took a Fort-class crash at %.0f m/s (%d plate%s, %d left)" % [v, used, "" if used == 1 else "s", plates])
	return true


## 4. COVERING THE WING: a laser strike (or a Fort-class stinger) at a machine is taken by a raised shield in its way, held
## by another machine of the wing within COVER_R of it and within COVER_LINE of the line it came along. The shield-bearer's
## own rules decide (laser_block / stinger_block: raised and facing it), and it pays (melted, torn away).
const COVER_R := 30.0
const COVER_LINE := 9.0


## Machines (the player and the AI wing) that could stand between `target` (at `at`) and something coming from `from`.
static func coverers(target, at: Vector3, from: Vector3) -> Array:
	var out := []
	if from == Vector3.INF:
		return out
	var cands: Array = []
	if me != null and me.player != null:
		cands.append(me.player)
	cands.append_array(Game.wing)
	var a := Vector2(at.x, at.z)
	var f := Vector2(from.x, from.z)
	var line := f - a
	if line.length() < 1.0:
		return out
	var dir := line.normalized()
	for w in cands:
		if w == target or not is_instance_valid(w) or not w.alive or w.get("phase") != "mech":
			continue
		var mo := model_of(w)
		if mo == null or not mo.shield_fitted or not mo.shield_block:
			continue
		var q := Vector2((w.pos as Vector3).x, (w.pos as Vector3).z) - a
		var along := q.dot(dir)
		if along < 0.0 or along > COVER_R or along > line.length():
			continue  # (behind the target, too far up the line, or past what fired)
		if absf(q.dot(Vector2(-dir.y, dir.x))) > COVER_LINE:
			continue
		out.append(w)
	return out


## A laser at `target` (at `at`) from `from`: taken by a raised shield in its way (true: melted, the target untouched).
static func cover_laser(target, at: Vector3, from: Vector3, heavy: bool) -> bool:
	if heavy:
		return false
	for w in coverers(target, at, from):
		var ok := false
		if me != null and w == me.player:
			ok = me.laser_block(from, false)
		elif w is Wingman and (w as Wingman).shield != null:
			ok = (w as Wingman).shield.laser_block(from, false)
		elif w is RemotePilot:
			# (another human's raised shield in the way: it takes it here, and its own machine is told to melt it: the fx "scov",
			# main's _on_fx -> that pilot's laser_block)
			ok = laser_faces(w.pos, float(w.yaw), from)
			if ok:
				Net.send_fx("scov", Vector3(float(w.slot), 0.0, 0.0), from)
		if ok:
			LogBatch.out("SHIELD COVER: %s's raised Type-92 took the laser meant for %s" % [who_name(w), who_name(target)])
			return true
	return false


static func who_name(w) -> String:
	if me != null and w == me.player:
		return "the player"
	if w is Wingman:
		return String((w as Wingman).callsign)
	if w is RemotePilot:
		return "0%d" % int(w.slot)
	return "?"


## The shield let go or a fresh one taken (SwordCqb.let_go_hand, Resupply._gear_apply): no longer "lost", its hand an ordinary one.
func let_go() -> void:
	melted = false
	_hand_freed = false
	broken_t = 0.0
	blocking = false
	var w = main.get("weapons")
	if w != null:
		w.shield_arm = -1
		w.shield_melted = false


## The shield gone (melted, torn away): a drawn Type-79 takes both hands (SwordCqb.shield_lost).
func _shield_lost() -> void:
	var sw = main.get("sword")
	if sw != null and sw.has_method("shield_lost"):
		sw.shield_lost()


## THE SHOVE (the Developer 2026-10-28: "with shield make the hit shove the TSF aside but not knock over (if blocking, or
## the charge is on the shield side of the TSF) ... and mild damage to the TSF spread out"): a Destroyer-class blow
## taken on the Type-92 (raised and the Destroyer-class in front, or on the shield's side whatever) throws the machine
## aside, away from it, at SHOVE_V m/s, no fall, no stun; SHOVE_DMG on every part (the shield arm SHOVE_ARM), and the
## shield knocked aside for BREAK_T s (the next one isn't stopped). A melted shield, a broken one: nothing.
## THE PLATE ON A SHOVE (the Developer 2026-11-27, after a knock-down into two more of a line: "if you have reactive
## plates they should stop the shield being knocked aside maybe until used up"): while the Type-92 has a plate left, a
## shove spends ONE (shove_plate) and the shield is NOT knocked aside: no BREAK_T, the block can be raised at once for the
## next of the line. No plates left (or the Jian's, which has none): knocked aside BREAK_T s as before. The shove's own
## damage and throw are the same either way. The plate only saves the shield: the Destroyer-class is NOT killed, stopped
## or stunned by it and runs on (as a plate fired by a broken poise never touches one: plate_fire skips the Destroyer-
## class; killing it is the braced block's, THE PLATES ON A CHARGE, PLATE_D_COST). Player and AI alike (ShieldAI).
const SHOVE_V := 26.0
const SHOVE_DMG := 6.0
const SHOVE_ARM := 14.0
const SHOVE_R := 50.0  # m: the Destroyer-class that struck, looked for this far
const SHOVE_PARTS := ["head", "torso", "l_arm", "r_arm", "l_leg", "r_leg"]


## The way to throw a machine at `pos` / `yaw` (its shield on `side`, raised or not) off the Destroyer-class that
## struck it, flat and unit, or ZERO (none near, or it came at the machine where the shield isn't).
## TO THE SIDE OF ITS PATH (2026-11-27): the throw is out of its lane, across the way it's running (SHOVE_ACROSS of it,
## the rest away from it), to the side of its line the machine already stands; struck dead centre (under SHOVE_CENTRE
## off its line) a side is picked: the one the machine faces, or head on / from dead astern the one away from the
## shield's arm (the shield rolls it off, as THE GLANCE). It read the creature's "vel", which the swarm's creatures
## don't carry (theirs are "yaw" and "v"), so this never ran: every shove went straight away from the Destroyer-class,
## which struck from in front of its own nose is straight on down its lane, under the next of the line.
## shove_from / shove_path: the last throw's way to the Destroyer-class and its heading (flat, unit; the plate's blast, the log).
const SHOVE_ACROSS := 0.8
const SHOVE_CENTRE := 0.2
static var shove_from := Vector3.ZERO
static var shove_path := Vector3.ZERO


static func shove_dir(pos: Vector3, yaw: float, side: int, raised: bool) -> Vector3:
	var sw = Game.swarm
	if sw == null:
		return Vector3.ZERO
	var best := {}
	var bd := SHOVE_R
	for c in sw.near(pos, SHOVE_R) + TunnelSwarm.rammers(pos):
		if String(Swarm.bkind(c)) != "destroyer" or not Swarm.balive(c):
			continue
		var d := Vector2(Swarm.bpos(c).x - pos.x, Swarm.bpos(c).z - pos.z).length()
		if d < bd:
			bd = d
			best = c
	if best.is_empty():
		return Vector3.ZERO
	var to := Vector3(Swarm.bpos(best).x - pos.x, 0.0, Swarm.bpos(best).z - pos.z)
	if to.length() < 0.5:
		return Vector3.ZERO
	to = to.normalized()
	var b := Basis(Vector3.UP, yaw)
	var right: float = to.dot(b.x)
	var fwd: float = to.dot(-b.z)
	var on_side := (right > 0.0) == (side == 1)
	if not (on_side or (raised and fwd >= FRONT_COS)):
		return Vector3.ZERO
	# (off it, and out across the way it's going so the machine's thrown clear of its path, not under it)
	var away := -to
	shove_from = to
	shove_path = Vector3.ZERO
	if float(Swarm.bv_or(best, 0.0)) > 1.0:
		var path := Vector3(-sin(float(Swarm.byaw(best))), 0.0, -cos(float(Swarm.byaw(best))))  # (its heading: Swarm._charge's fwd)
		shove_path = path
		var side_off := away - path * away.dot(path)
		if side_off.length() > SHOVE_CENTRE:
			side_off = side_off.normalized()
		else:
			# (dead centre: the side the machine faces; square to its path, the side away from the shield's arm)
			side_off = path.cross(Vector3.UP)
			var pick := side_off.dot(-b.z)
			if absf(pick) < 0.3:
				pick = side_off.dot(b.x) * (-1.0 if side == 1 else 1.0)
			if pick < 0.0:
				side_off = -side_off
		away = (side_off * SHOVE_ACROSS + away * (1.0 - SHOVE_ACROSS)).normalized()
	return away


## THE PLATE ON A SHOVE: a shove taken by `mo`'s shield with `left` plates: true, one is spent (the caller takes it off
## its count and leaves the shield on the arm: no BREAK_T); false, none to spend (the Jian's, or used up): knocked aside.
## The plate's blast is drawn toward the Destroyer-class (shove_from) and heard (plate_fx), and that is all it does: the
## Destroyer-class isn't hurt, stopped or stunned.
static func shove_plate(slot: int, mo: MechModel, pos: Vector3, left: int, who: String) -> bool:
	if edged(mo) or left <= 0:
		return false
	plate_fx(mo, pos, shove_from if shove_from != Vector3.ZERO else Vector3.FORWARD)
	LogBatch.out("SHIELD PLATES slot %d: one plate took a Destroyer-class shove for %s: the shield NOT knocked aside (%d left); the Destroyer-class runs on" % [slot, who, left - 1])
	return true


## (the log's: how far off the Destroyer-class' own heading the last throw went, degrees: 0 straight down its lane, 90 square out of it)
static func shove_off_deg(dir: Vector3) -> float:
	if shove_path == Vector3.ZERO:
		return -1.0
	return rad_to_deg(acos(clampf(dir.dot(shove_path), -1.0, 1.0)))


## The player's: a Destroyer-class blow taken on the shield (true: thrown aside, the blow's done) or not.
func destroyer_shove(kind: String, part := "") -> bool:
	if not fitted() or broken_t > 0.0 or player.downed or player.phase != "mech" or player._dimp_t > 0.0:
		return false
	var air := not player.grounded
	if model.shield_block and blocking:
		# (raised and facing it: THE PLATES fire, else on its feet THE BRACE, else in the air THE GLANCE)
		var plated := not edged(model) and plates > 0
		# The charging prow identifies itself. Catch that one even in a herd.
		# A live plate still fires immediately, leaving only the recoil to ride.
		if (kind == "destroyer_ram" or kind == "destroyer") and main.sword != null and main.sword.brace_ram(part, true, plated):
			_slide_t = 0.0
			poise = 0.0
			if plated:
				var attacker: Dictionary = main.sword.ram_by
				plates -= plate_brace(player.slot, player.pos, player.yaw, attacker, plates, model)
			return true
		var ram_dir := shove_dir(player.pos, float(player.yaw), model.shield_side, true)  # (before the brace stops it: its path)
		var d := brace_stop(player.pos, float(player.yaw), plated or not air)
		var ram := 0.0 if d.is_empty() else ram_speed(player.vel, player.pos, Swarm.bpos(d))
		if not d.is_empty() and plated:
			# (THE PLATES ON A CHARGE: one plate (PLATE_D_COST) kills it where it stands; the block holds)
			var used := plate_brace(player.slot, player.pos, float(player.yaw), d, plates, model)
			plates -= used
			player._dimp_t = DestroyerImpact.DEDUPE_MS / 1000.0
			if air:
				player.vel = glance_vel(player.vel, player.pos, Swarm.bpos(d), model.shield_side, float(player.yaw))
			else:
				var away: Vector3 = player.pos - Swarm.bpos(d)
				away.y = 0.0
				_slide_dir = away.normalized() if away.length() > 0.5 else -player.flat_forward()
				_slide_t = PLATE_SLIDE_T  # (THE SLIDE: driven back on its feet, ploughing, update())
				player._hd_abort()  # (a dash that met it on its feet is over: the Forefront style's burnt on 1.2 s, held in place by the slide: the Developer 2026-12-17)
			poise = 0.0
			main.cockpit.jolt(1.4)
			if ram >= RAM_SPEED:
				_ram(ram_dir, d, ram)
			LogBatch.out("SHIELD BRACE: the player's plates (%d used, %d left) met a Destroyer-class %s%s" % [used, plates, kind, " in the air" if air else ""])
			return true
		if not d.is_empty():
			player._dimp_t = DestroyerImpact.DEDUPE_MS / 1000.0
			if air:
				player.vel = glance_vel(player.vel, player.pos, Swarm.bpos(d), model.shield_side, float(player.yaw))
			else:
				var back: Vector3 = -player.flat_forward()
				player.vel = Vector3(back.x * BRACE_SLIDE, player.vel.y, back.z * BRACE_SLIDE)
			_knocked(0.0)
			main.cockpit.jolt(1.6)
			_sfx("sword_clang", 10.0)
			if ram >= RAM_SPEED:
				_ram(ram_dir, d, ram)
			LogBatch.out("SHIELD %s: the player's raised Type-92 met a Destroyer-class %s" % ["GLANCE" if air else "BRACE (stopped dead)", kind])
			return true
	var dir := shove_dir(player.pos, float(player.yaw), model.shield_side, model.shield_block)
	if dir == Vector3.ZERO:
		return false
	player._dimp_t = DestroyerImpact.DEDUPE_MS / 1000.0
	if air:
		player.vel = glance_vel(player.vel, player.pos, player.pos - dir * 10.0, model.shield_side, float(player.yaw))
	else:
		player.vel = Vector3(dir.x * SHOVE_V, maxf(player.vel.y, 2.0), dir.z * SHOVE_V)
	for pt in SHOVE_PARTS:
		player.take_damage(pt, SHOVE_ARM if pt == ("r_arm" if model.shield_side == 1 else "l_arm") else SHOVE_DMG, "DESTROYER-CLASS")
	var kept := shove_plate(player.slot, model, player.pos, plates, "the player")
	if kept:
		plates -= 1  # (THE PLATE ON A SHOVE: one plate, the shield stays on the arm and can be raised at once)
		poise = 0.0
	else:
		_knocked(0.0)
	main.cockpit.jolt(1.3)
	_sfx("sword_clang", 8.0)
	LogBatch.out("SHIELD SHOVE: the player's Type-92 took a Destroyer-class %s: %s %.0f deg off its path; %s" % [kind, "glanced off" if air else "thrown aside", shove_off_deg(dir),
		("one plate spent (%d left), the shield holds (not knocked aside: %.1f s)" % [plates, broken_t]) if kept else ("no plate, the shield knocked aside %.1f s" % broken_t)])
	return true


## THE RAM (the Developer 2026-12-14: "shield is a bit too OP, dash boosting into a charging destroyer with shield block raised
## should fling you / knock you down briefly. Not death, shields are still good, but not just charge with zero impact reaction"):
## the raised block met a Destroyer-class with the machine's own speed at it RAM_SPEED or more (a hard boost or a dash: a walk
## or a run never is). The block does all it did (the plate fires and kills it, or the brace / the glance), and then the
## machine's thrown: RAM_FLING m/s off it and out of its path (shove_dir), RAM_UP up, tumbling (PilotMech.throw_tumble): it
## comes down on its side and lies stunned a moment (the tumble's own slam: a few points off the legs and the hull, then
## the get-up), or from high up comes out of it in the air. The AI's: flung and flat RAM_STUN_AI s (ShieldAI).
## BY SPEED (the Developer 2026-12-16: "shield got overnerfed, i got pinballed even at low speed collisions"; it was all of it
## from 150 km/h up): under RAM_SPEED no throw at all (the block's own slide or glance), from there the throw grows (ram_k)
## to the whole of it at RAM_FULL. Off the ground it keeps its feet up to about 420 km/h; past that it lands on its side.
const RAM_SPEED := 78.0  # m/s (280 km/h) of its own, at the Destroyer-class
const RAM_FULL := 125.0  # m/s (450 km/h)
const RAM_FLING := Vector2(12.0, 30.0)  # (x at RAM_SPEED, y at RAM_FULL; all of these)
const RAM_UP := Vector2(3.0, 7.0)
const RAM_SPIN := Vector2(0.4, 2.2)  # rad/s, by ram_k squared (landing on its feet snaps it upright: only a little lean to lose): at full, off the ground, it lands about on its side (over SLAM_ROLL)
const RAM_TUMBLE := Vector2(0.7, 1.6)
const RAM_STUN_AI := Vector2(0.5, 2.0)


## How much of a ram `sp` m/s is (0 at RAM_SPEED, 1 from RAM_FULL up).
static func ram_k(sp: float) -> float:
	return clampf((sp - RAM_SPEED) / (RAM_FULL - RAM_SPEED), 0.0, 1.0)


## A ram's number (a Vector2 above) at `sp` m/s.
static func ram_v(span: Vector2, sp: float) -> float:
	return lerpf(span.x, span.y, ram_k(sp))


## A machine's own flat speed at the Destroyer-class at `dpos` (m/s; 0 going away).
static func ram_speed(vel: Vector3, pos: Vector3, dpos: Vector3) -> float:
	var to := Vector3(dpos.x - pos.x, 0.0, dpos.z - pos.z)
	return maxf(Vector3(vel.x, 0.0, vel.z).dot(to.normalized()), 0.0) if to.length() > 0.1 else 0.0


## The way a ram's thrown (flat, unit): shove_dir's, or straight back off the Destroyer-class.
static func ram_way(dir: Vector3, pos: Vector3, dpos: Vector3, yaw: float) -> Vector3:
	if dir != Vector3.ZERO:
		return Vector3(dir.x, 0.0, dir.z).normalized()
	var away := Vector3(pos.x - dpos.x, 0.0, pos.z - dpos.z)
	return away.normalized() if away.length() > 0.5 else Vector3(sin(yaw), 0.0, cos(yaw))


func _ram(dir: Vector3, d: Dictionary, sp: float) -> void:
	var way := ram_way(dir, player.pos, Swarm.bpos(d), float(player.yaw))
	_slide_t = 0.0  # (no braced slide: it's off its feet)
	player.vel = way * ram_v(RAM_FLING, sp)
	player.throw_tumble(Vector3.UP * ram_v(RAM_UP, sp), lerpf(RAM_SPIN.x, RAM_SPIN.y, ram_k(sp) * ram_k(sp)) * (-1.0 if model.shield_side == 1 else 1.0), ram_v(RAM_TUMBLE, sp), "SHIELD RAM")
	main.cockpit.jolt(lerpf(1.5, 2.0, ram_k(sp)))
	LogBatch.out("SHIELD RAM: the player flew its raised shield into a Destroyer-class at %.0f km/h: flung %.0f m/s, tumbling %s" % [sp * 3.6, ram_v(RAM_FLING, sp), "yes" if player.tumble_t > 0.0 else "NO (refused)"])


## THE GLANCE (the Developer 2026-11-20: "check what happens when you fly into a destroyer with shield raised for block,
## needs de-janking": the shove set the velocity outright, a 365 km/h flight turned into a 94 km/h throw straight back
## in one tick, the boost still pulling it on into the Destroyer again). In the air the shield skids off its crest: the
## speed into it gone (GLANCE_OUT m/s back off it), the speed across it kept (GLANCE_KEEP) and, head on, turned off to one
## side (GLANCE_SIDE at least: away from the shield's side, the shield rolling the machine round the crest), a lift
## (GLANCE_UP) over its shoulder. One smooth change of course, not a stop and reverse.
const GLANCE_KEEP := 0.8
const GLANCE_OUT := 9.0
const GLANCE_SIDE := 22.0
const GLANCE_UP := 6.0


static func glance_vel(vel: Vector3, pos: Vector3, dpos: Vector3, side: int, yaw: float) -> Vector3:
	var n := Vector3(pos.x - dpos.x, 0.0, pos.z - dpos.z)
	n = n.normalized() if n.length() > 0.1 else -Vector3(-sin(yaw), 0.0, -cos(yaw))
	var flat := Vector3(vel.x, 0.0, vel.z)
	var into := minf(flat.dot(n), 0.0)  # (its speed at the Destroyer: < 0)
	var across := (flat - n * flat.dot(n)) * GLANCE_KEEP
	var tan := n.cross(Vector3.UP)  # (one way round the crest)
	var s := signf(across.dot(tan))
	if s == 0.0:
		var right := Vector3(cos(yaw), 0.0, -sin(yaw))
		s = signf(tan.dot(right)) * (-1.0 if side == 1 else 1.0)  # (head on: rolled off away from the shield's side)
	var need := maxf(GLANCE_SIDE, -into * 0.55)  # (the faster it came in, the more of it carried round the side)
	if across.length() < need:
		across = tan * s * need
	return across + n * GLANCE_OUT + Vector3.UP * maxf(vel.y, 0.0) + Vector3.UP * GLANCE_UP


## The player's: a laser strike from `from` on a raised shield facing it: taken (true) and melted, or not (false).
func laser_block(from: Vector3, heavy := false) -> bool:
	if heavy or not fitted() or broken_t > 0.0 or not model.shield_block or not player.alive or player.phase != "mech":
		return false
	if not laser_faces(player.pos, float(player.yaw), from):
		return false
	melted = true
	melt(model, player.pos + Vector3(0, 7, 0))
	_shield_lost()
	main.cockpit.jolt(1.2)
	main.hud.white = 0.6
	main.audio.static_burst()
	main.hud.toast("SHIELD MELTED - IT TOOK A LASER STRIKE", 4.0)  # (the Developer's playtest 2026-11-21: "i lost my shield earlier": nothing said why)
	LogBatch.out("SHIELD LASER BLOCK: the player's Type-92 took a laser strike and melted")
	return true


## tests: --shield-off=<s>: the shield taken off that long in (one capture run shows the shield, then the swords).
static var _off_at := _arg_f("--shield-off=")
var _clock := 0.0
var _hand_freed := false  # (the lost shield's hand made an empty hand once: update)
static var _plates_arg := _arg_f("--plates=")


static func _arg_f(k: String) -> float:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(k):
			return float(a.substr(k.length()))
	return -1.0


## Per physics tick, after SwordCqb.update (it sets the hands' holster state: the left's rifle is the shield).
func update(dt: float) -> void:
	_clock += dt
	if _slide_t > 0.0:
		_slide_t = maxf(_slide_t - dt, 0.0)
		if player.hd_phase != HardDash.PHASE_NONE:
			_slide_t = 0.0  # (a dash pressed since: it goes, the slide's done)
		elif player.grounded and player.phase == "mech" and not player.downed:
			var sv := PLATE_SLIDE_V * _slide_t / PLATE_SLIDE_T  # (eased off evenly: ploughs to a stop)
			player.vel = Vector3(_slide_dir.x * sv, player.vel.y, _slide_dir.z * sv)
			player.skidding = sv > 2.0  # (feet braced and ploughing: the slide marks, the dirt, the scrape, the seat)
			player.hop_crouch = maxf(player.hop_crouch, 0.8 * _slide_t / PLATE_SLIDE_T)
		else:
			_slide_t = 0.0
	if _off_at >= 0.0 and _clock >= _off_at and fitted():
		_off_at = -1.0
		MechV3.set_shield(model, false)
	var w0 = main.get("weapons")
	if melted and not fitted() and not _hand_freed:
		# (lost: the hand's an empty hand like any other, so H + its click takes a pylon's Type 87 into it - the
		# Developer 2026-11-20 #3: "lost a shield should be able to draw a gun into my hands from pylons but i cant")
		_hand_freed = true
		model.gun_dropped[model.shield_side] = true
	var bare: bool = melted and not fitted() and bool(model.gun_dropped[model.shield_side])  # (lost, nothing taken into it yet)
	if w0 != null:
		w0.shield_arm = model.shield_side if fitted() or bare else -1
		w0.shield_melted = melted
	if bare and w0 != null:
		w0.holstered_arm[model.shield_side] = true  # (melted off: the hand stays empty till it takes a pylon's gun)
	if fitted() and not _had_shield:
		plates = plates_of(model) if _plates_arg < 0.0 else int(_plates_arg)  # (a fresh shield: a fresh set of plates; tests: --plates=n)
	_had_shield = fitted()
	if not fitted():
		blocking = false
		player.shield_code = PilotMech.SHIELD_GONE if melted else 0
		player.shield_blocking = false
		return
	var w = main.get("weapons")
	if w != null:
		w.holstered_arm[model.shield_side] = true  # (no rifle in the shield's hand: it's on the shield's grip)
	broken_t = maxf(broken_t - dt, 0.0)
	_bash_cd = maxf(_bash_cd - dt, 0.0)
	_bash_t = maxf(_bash_t - dt, 0.0)
	_quiet += dt
	if _quiet > POISE_HOLD:
		poise = maxf(poise - POISE_DRAIN * dt, 0.0)
	var sword_two: bool = main.sword != null and main.sword.drawn and not main.sword.one_hand()  # (one-handed, the Type-79's in the right: LMB is still the shield's)
	var live: bool = player.input_enabled and player.phase == "mech" and player.alive and not (main.sword != null and main.sword.chord_held()) and not Input.is_action_pressed("holster")
	# (the block's button: the shield hand's, RMB for the right (the default, the Developer 2026-10-19), LMB the left)
	var lmb: bool = live and not sword_two and Input.is_action_pressed("fire_r" if model.shield_side == 1 else "fire_l") and not (w != null and w.pintles_over_melee())
	lmb = lmb or bool(player.auto.get("shield", false)) or (_hold and player.alive)
	_up_t = _up_t + dt if lmb and broken_t <= 0.0 else 0.0
	blocking = _up_t >= RAISE_T
	# (the bash's moment: the Type-92 up and out as in its block; the Jian punched out blade first, MechModel.shield_punch)
	model.shield_block = (lmb and broken_t <= 0.0) or _sword_guard() or (_bash_t > 0.0 and not edged(model))
	model.shield_punch = _bash_t > 0.0 and edged(model)
	model.shield_broken = broken_t > 0.0
	player.shield_code = PilotMech.SHIELD_BROKEN if model.shield_broken else (PilotMech.SHIELD_UP if model.shield_block else 0)
	player.shield_blocking = model.shield_block and not model.shield_broken  # (up: a walk at most; carried: no cost)


## A hostile TSF's round (kind "tsf_round", THE TSF FIGHT): where it came from in the world, set by TsfFight for the
## call (_from: the block faces the front), and when one was last turned (TsfFight: no hull hit sound on top of it).
static var round_way := Vector3.ZERO
static var round_blocked_ms := 0
var _deflect_ms := 0


func _sword_guard() -> bool:
	var s = main.sword
	return s != null and s.drawn and s.act == "guard" and broken_t <= 0.0


## The hit through the shield: raw the blow as it came, after the amount left after the sword's defend
## (a parry: 0, already handled). Returns what gets through.
func defend(kind: String, raw: float, after: float) -> float:
	var got := _defend(kind, raw, after)
	if _log:
		LogBatch.out("SHIELD %s from %s block %s raw %.1f after-sword %.1f -> %.1f  poise %.0f  broken %.1f" % [kind, _from(kind), blocking, raw, after, got, poise, broken_t])
	return got


## The blow's way, flat, in the machine's frame: x right, y forward (unit); Vector2.ZERO unknown.
func _from(kind: String) -> Vector2:
	if kind == "tsf_round":
		if round_way == Vector3.ZERO:
			return Vector2.ZERO
		var rv := Vector2(round_way.dot(player.flat_right()), round_way.dot(player.flat_forward()))
		return rv.normalized() if rv.length() > 0.01 else Vector2.ZERO
	var sw = main.get("swarm")
	if sw == null:
		return Vector2.ZERO
	var best := {}
	var bd := FROM_R
	for c in sw.near(player.pos, FROM_R) + TunnelSwarm.bodies(player.pos, FROM_R):
		if kind.begins_with("grappler") and String(Swarm.bkind(c)) != "grappler":
			continue
		var d := Swarm.bpos(c).distance_to(player.pos)
		if d < bd:
			bd = d
			best = c
	if best.is_empty():
		return Vector2.ZERO
	var to: Vector3 = Swarm.bpos(best) - player.pos
	var v := Vector2(to.dot(player.flat_right()), to.dot(player.flat_forward()))
	return v.normalized() if v.length() > 0.01 else Vector2.ZERO


func _defend(kind: String, raw: float, after: float) -> float:
	if not fitted() or broken_t > 0.0 or after <= 0.0:
		return after
	var sg := _sword_guard()
	var from := _from(kind) if kind != "tsf_sword" else Vector2.ZERO
	var rv := Reaver.striking  # (THE REAVER's blade: from where it is, and all of it on the shield)
	if rv != null:
		var rt: Vector3 = rv.pos - player.pos
		from = Vector2(rt.dot(player.flat_right()), rt.dot(player.flat_forward())).normalized()
	if not blocking and not sg:
		# carried, not blocking: nothing in melee (the Developer 2026-10-18: "maybe have the passive shield do
		# nothing in melee"); PASSIVE_MELEE false. (Kept: only the left side, where it hangs, at PASSIVE_TAKE.)
		if kind in MELEE_KINDS and not PASSIVE_MELEE:
			return after
		if from == Vector2.ZERO or from.x > -LEFT_SIN:
			return after
		_poise_hit(kind)
		if poise > POISE_MAX and not _plate(kind):
			return _knocked(raw)
		_block_sfx(kind, -4.0)
		return raw * PASSIVE_TAKE
	if from != Vector2.ZERO and from.y < FRONT_COS:
		return after  # (the block faces the front: a blow from the side or behind gets round it)
	blocks += 1
	if blocking and edged(model) and kind in AUTO_BASH_KINDS and _bash_cd <= 0.0:
		bash(true)  # (THE JIAN STRIKES BACK ON ITS OWN)
	if blocking and _up_t <= PERFECT_T + RAISE_T:
		_quiet = 0.0
		_block_sfx(kind, 6.0)
		var h = main.get("hud")
		if h != null and kind != "tsf_round":  # (a burst of rounds: no toast a round)
			h.toast("PERFECT BLOCK")
		if rv != null:
			rv.parried_by_player()
		return 0.0
	_poise_hit(kind)
	if poise > POISE_MAX and not _plate(kind):
		return _knocked(raw)
	_block_sfx(kind, -2.0)
	if rv != null:
		rv.shielded()
		player.jolt.emit(0.7)
		return 0.0
	return raw * (SWORD_GUARD_TAKE if sg else BLOCK_TAKE)


## The block about to break: a reactive plate fires instead (the Type-92 with plates left: true, the poise cleared).
func _plate(kind: String) -> bool:
	if edged(model) or plates <= 0:
		return false
	plates -= 1
	poise = 0.0
	_quiet = 0.0
	plate_fire(player.slot, player.pos, float(player.yaw), kind, model)
	main.cockpit.jolt(1.0)
	return true


func _poise_hit(kind: String) -> void:
	var ph := float(POISE_HIT.get(kind, POISE_OTHER))
	if ph >= POISE_SMALL:
		_quiet = 0.0
	poise += ph


func _knocked(raw: float) -> float:
	poise = 0.0
	broken_t = BREAK_T
	_up_t = 0.0
	_sfx("sword_clang", 4.0)
	return raw * BREAK_TAKE


## The blow turned, heard: the clang; a round ("tsf_round") its own deflection off the plate (the Developer 2026-11-27:
## "Shield needs proper bullet deflection sounds"), DEFLECT_MS apart at most (a burst is 14 rounds a second).
const DEFLECT_MS := 70


func _block_sfx(kind: String, db: float) -> void:
	if kind != "tsf_round":
		_sfx("sword_clang", db)
		return
	var now := Time.get_ticks_msec()
	round_blocked_ms = now
	if now - _deflect_ms < DEFLECT_MS:
		return
	_deflect_ms = now
	_sfx("shield_deflect", -1.0)


func _sfx(name: String, db: float) -> void:
	var s = main.get("sfx")
	if s != null:
		s.play_hull(name, db, 0.06)
