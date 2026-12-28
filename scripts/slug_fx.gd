extends Node3D
## THE 120 mm SLUG'S BLAST (0.7.6, the Developer 2026-12-15: "beef up the 120mm with a better explosion effect and sound
## effect", then "very small amount of blast damage"): what it looks and sounds like at the muzzle and where it strikes,
## and the few metres of blast round the strike. Weapons makes one and calls it; the round itself (what it kills, what it
## goes through, where it stops) is Weapons' as before, and the 57 mm has none of this.
##
##   main(at, dir, what, mine)    the strike: ONE a round, where it stops or first meets something big (a fireball, a shock
##                                ring, thrown earth, smoke for a couple of seconds). what: "ground", "armour" (a
##                                Destroyer-class's crest: sparks, little smoke), "flesh", "tree", "building"
##   through(at, dir)             a body it goes through on the way: a small burst
##   muzzle(...)                  the gun's own blast, and dust off the ground under it
##   hurt(at, by, t)              the blast's damage
##
## Cheap: every puff, flash and spark is one instance in a small DefenceFx of its own (written once, the GPU animates it),
## hidden and asleep when nothing is alive in it. PARTICLES (Gore.fx_k) and the distance thin it, MAIN_MAX caps the big ones.
## --slugfx=old: the 120 mm as 0.7.5 had it, looks, sounds and no blast damage (the before / after).
## (No class_name: preloaded.)

const DefenceFxS := preload("res://scripts/defence_fx.gd")
static var old := "--slugfx=old" in OS.get_cmdline_user_args()
static var _log := "--slugfx-log" in OS.get_cmdline_user_args()

## --- The blast's damage (VERY small) ---
## BLAST_DMG at the body's edge, falling straight to 0 at BLAST_R m from it. A Soldier-class (1 hp; 0.55-1.4 by its traits)
## right beside the strike may die of it; a Tank-class (2 hp; 1.1 the weakest) is only wounded, unless it was hurt already. Nothing else is touched: not the Laser-class (its herd
## screens it from rounds), not the big kinds, no machine, vehicle, person or building.
const BLAST_R := 4.0
const BLAST_DMG := 1.05
const BLAST_KINDS := ["warrior", "tank"]

## --- The looks ---
const SIZE := 10.0  # m: about the fireball's radius
const MAIN_MAX := 5  # big strikes within MAIN_WIN s; past that they're drawn as small ones (2 on MINIMAL and below)
const MAIN_WIN := 0.9
const NEAR_D := 350.0  # past this the strike is thinner ...
const FAR_D := 1200.0  # ... and past this only its flash and a puff
const POOL := Vector3i(144, 160, 96)  # streaks, smoke, flashes
const MUZZLE_H := 26.0  # m: a muzzle lower than this over the ground kicks dust up round the feet

## --- The sounds (tools/make_slug120b.py), played on the step of the strike: Sfx, no distance delay ---
const REPORT := "slug120b"
const BOOM := "slug120_boom"
const CLANG := "slug120_clang"
const BOOM_DB := 5.0
const BOOM_OTHER_DB := -2.0
const BOOM_FALLOFF := 220.0
const BOOM_GAP_MS := 70  # other machines' strikes no closer together than this

var w  # Weapons
var fx
var _until := 0.0
var _mains := PackedFloat32Array()
var _boom_ms := -1000


func _init(weapons) -> void:
	w = weapons


func _ready() -> void:
	fx = DefenceFxS.new()
	fx.cap = POOL
	add_child(fx)
	(fx._mats[0] as ShaderMaterial).set_shader_parameter("width", 0.2)  # (the streaks: sparks, not shells)
	_until = 0.5  # (drawn, empty, for its first moments: its shaders are ready before the first round)


## Asleep when nothing in it is alive: three pools of dead instances would still be run through the vertex shader.
func _process(_dt: float) -> void:
	var on: bool = fx.now < _until
	if fx.visible != on:
		fx.visible = on
		fx.set_process(on)


func _wake(secs: float) -> void:
	_until = maxf(_until, fx.now + secs)
	if not fx.visible:
		fx.visible = true
		fx.set_process(true)


## A big one to spare right now? (MAIN_MAX)
func _room() -> bool:
	var now := Time.get_ticks_msec() / 1000.0
	while not _mains.is_empty() and now - _mains[0] > MAIN_WIN:
		_mains.remove_at(0)
	if _mains.size() >= (2 if Gore.fx_k < 0.5 else MAIN_MAX):
		return false
	_mains.append(now)
	return true


func _dist(at: Vector3) -> float:
	return at.distance_to(w.player.pos) if w.player else 0.0


func main(at: Vector3, dir: Vector3, what: String, mine: bool) -> void:
	var d := _dist(at)
	_boom(d, what, mine)
	if not mine and not _room():
		through(at, dir)
		return
	if mine:
		_room()  # (always drawn, and counted)
	_wake(5.0)
	var q := Gore.fx_k
	var rich: bool = DefenceFxS.rich()
	var S := SIZE * randf_range(0.92, 1.08) * (0.85 if what == "armour" else 1.0)
	var up := Vector3.UP
	var c := at - dir * 1.5 + up * (S * 0.3 if what == "ground" else 0.0)  # (out of the face it struck)
	# The flash: a white crack, then the orange ball
	w._puff(c + up * (S * 0.3 if what == "ground" else 0.0), w._star_mat, S * 1.4, 0.08, Vector3.ZERO, true)
	fx.flash(c, S * 1.6, S * 3.2, 0.12, Color(1.0, 0.95, 0.82, 1.0), -0.05)  # (born a moment ago: the pool's puffs fade in over 0.08 s)
	fx.flash(c, S * 1.4, S * (2.5 if what != "armour" else 1.9), 0.5 if what != "armour" else 0.18, Color(1.0, 0.46, 0.12, 0.9), -0.02)
	if d > FAR_D:
		fx.smoke(c + up * S * 0.4, S * 0.7, S * 1.7, 2.2, Color(0.2, 0.18, 0.16, 0.6), 0.05)
		return
	var near := d < NEAR_D
	var gh := Terrain.ground(at)
	var low := at.y - gh < 6.0
	var foot := Vector3(at.x, gh, at.z)
	# The smoke: a short column leaning off the way it came, gone in 2-3 s. Thin on armour, so the target stays in sight.
	var ns := (6 if q >= 0.9 else (3 if q >= 0.5 else 1)) if near else 1
	if what == "armour":
		ns = mini(ns, 2)
	var soot := Color(0.1, 0.088, 0.078, 0.85 if what != "armour" else 0.5)
	for k in ns:
		var o := Vector3(randf_range(-0.22, 0.22), 0.35 + 0.28 * k, randf_range(-0.22, 0.22)) * S - dir * S * 0.2
		fx.smoke(c + o, S * 0.7, S * (1.35 + 0.1 * k), randf_range(1.9, 2.5) + 0.1 * k, soot, 0.08 + 0.05 * k)
	if what == "ground" and q >= 0.3:
		# The earth it throws up: dark, quick, up and out, and a pale skirt along the ground
		var earth := Color(0.24, 0.19, 0.14, 0.9)
		for k in ((5 if q >= 0.9 else 3) if near else 2):
			var f := float(k) / 4.0
			var o := Vector3(randf_range(-0.2, 0.2), 0.3 + 1.5 * f, randf_range(-0.2, 0.2)) * S
			fx.smoke(foot + o, S * (0.4 + 0.1 * f), S * (0.75 + 0.35 * f), randf_range(1.3, 1.9), earth, 0.02 + 0.1 * f)
	if low and near:
		var skirt := Color(0.36, 0.3, 0.235, 0.5)
		for k in (3 if q >= 0.9 else 1):
			var a := randf() * TAU
			fx.smoke(foot + Vector3(cos(a), 0.15, sin(a)) * S * 0.7, S * 0.5, S * 1.7, randf_range(1.4, 2.0), skirt, 0.05)
	# The fireball's body, over the smoke (one pool draws in the order written)
	if rich and near:
		for k in (3 if what == "armour" else 5):
			var o := Vector3(randf_range(-0.4, 0.4), randf_range(-0.1, 0.55), randf_range(-0.4, 0.4)) * S
			fx.fireball(c + o, S * randf_range(0.7, 0.95), S * randf_range(1.2, 1.6), randf_range(0.55, 0.85), randf_range(0.7, 0.9), -0.06 + 0.03 * k)
	# Sparks: a heavy shower back off armour, a fan of hot fragments from anything else
	var n := int(round((34.0 if what == "armour" else 16.0) * q * (1.0 if near else 0.4)))
	var back := -dir if what == "armour" else (up - dir * 0.4).normalized()
	for k in n:
		var v := (back + Vector3(randf_range(-1.0, 1.0), randf_range(-0.2, 1.1), randf_range(-1.0, 1.0)) * (0.95 if what == "armour" else 0.8)).normalized()
		fx.arc(at - dir, v * randf_range(22.0, 62.0), 34.0, randf_range(0.4, 1.0), randf_range(2.0, 4.5), Color(1.0, randf_range(0.62, 0.86), 0.36, 0.95))
	# The shock ring on the ground, and what it throws
	if low and q >= 0.3 and Game.bombing != null:
		Game.bombing.ring(foot + up * 0.8, S * 0.6, S * 3.6, 0.3)
	if Game.gore != null:
		if what == "ground":
			Game.gore.dirt(at, 4.0, 14 if mine else 8)
			if not mine:
				Game.gore.crater(foot, randf_range(6.0, 8.0))
		elif what == "armour":
			Game.gore.burst(at, 2.4, Color(0.62, 0.55, 0.45), 12, false)  # (plating)
		elif low:
			Game.gore.dirt(foot, 3.0, 5)
	if w.cockpit and d < 180.0:
		w.cockpit.jolt(0.16 * (1.0 - d / 180.0))


## One of the bodies on the way: a short spit of fire and sparks out the far side.
func through(at: Vector3, dir: Vector3) -> void:
	var d := _dist(at)
	if d > FAR_D:
		return
	_wake(2.0)
	var q := Gore.fx_k
	w._puff(at, w._star_mat, randf_range(5.5, 7.0), 0.07)
	fx.flash(at, 4.0, 8.0, 0.14, Color(1.0, 0.9, 0.7, 1.0), -0.05)
	if d > NEAR_D or q < 0.3:
		return
	fx.flash(at + dir * 1.5, 3.5, 6.5, 0.3, Color(1.0, 0.5, 0.16, 0.9), -0.03)
	fx.smoke(at + dir * 2.0, 1.4, 3.6, 0.8, Color(0.2, 0.15, 0.13, 0.45), 0.03)
	for k in int(round(5.0 * q)):
		var v := (dir + Vector3(randf_range(-0.5, 0.5), randf_range(-0.1, 0.6), randf_range(-0.5, 0.5))).normalized()
		fx.arc(at, v * randf_range(35.0, 80.0), 22.0, randf_range(0.25, 0.5), 3.0, Color(1.0, 0.76, 0.4, 0.9))


## The strike, heard the step it lands.
func _boom(d: float, what: String, mine: bool) -> void:
	if w.sfx == null or w.player == null:
		return
	var now := Time.get_ticks_msec()
	if not mine and (d > 1500.0 or now - _boom_ms < BOOM_GAP_MS):
		return
	_boom_ms = now
	w.sfx.play(CLANG if what == "armour" else BOOM, BOOM_DB if mine else BOOM_OTHER_DB, 0.05, d, 1.0, BOOM_FALLOFF)
	if _log:
		LogBatch.out("SLUGFX boom %s %s at %.0f m, physics step %d" % [what, "mine" if mine else "other", d, Engine.get_physics_frames()])


## The gun going off: `k` its size (the pilot's own from the seat 1, seen from outside 0.75-0.85), `own` the pilot's.
## The flash rides with the gun (Weapons' own pools, `vel`); the dust stays where it's kicked up.
func muzzle(at: Vector3, dir: Vector3, k: float, vel: Vector3, own: bool) -> void:
	var d := _dist(at)
	if d > FAR_D:
		return
	var side := dir.cross(Vector3.UP).normalized()
	w._puff(at + dir * 2.0 * k, w._star_mat, randf_range(15.0, 19.0) * k, 0.08, vel, true)
	w._puff(at + dir * 7.0 * k, w._flash_mat, randf_range(7.0, 9.0) * k, 0.09, vel, true)
	w._puff(at + dir * 12.0 * k, w._flash_mat, randf_range(4.5, 6.0) * k, 0.07, vel, true)
	for sg: float in [-1.0, 1.0]:  # (the brake's jets, out and a little back)
		w._puff(at + (side * sg * 4.0 - dir * 1.0) * k, w._flash_mat, randf_range(4.5, 6.0) * k, 0.07, vel, true)
	var q := Gore.fx_k
	if d > NEAR_D:
		return
	_wake(3.0)
	for n in int(round(8.0 * q)):
		var v := (dir + Vector3(randf_range(-0.35, 0.35), randf_range(-0.25, 0.35), randf_range(-0.35, 0.35))).normalized()
		fx.arc(at + dir * 2.0, vel + v * randf_range(60.0, 130.0), 15.0, randf_range(0.15, 0.35), 3.5, Color(1.0, 0.7, 0.35, 0.85))
	# The blast on the ground round the feet
	var under := at - dir * 7.0  # (back from the muzzle: about where the machine stands)
	var gh := Terrain.ground(under)
	var h := at.y - gh
	if h > MUZZLE_H or h < -2.0:
		return
	var g := 1.0 - 0.5 * clampf(h / MUZZLE_H, 0.0, 1.0)
	under.y = gh
	var flat := Vector3(dir.x, 0.0, dir.z).normalized()
	if q >= 0.3 and Game.bombing != null:
		Game.bombing.ring(under + flat * 6.0 + Vector3(0, 0.6, 0), 5.0, 34.0 * g, 0.32)
	var np := 9 if q >= 0.9 else (5 if q >= 0.5 else 2)
	var a0 := randf() * TAU
	for n in np:
		var a := a0 + TAU * (float(n) + randf_range(-0.25, 0.25)) / np
		var o := Vector3(cos(a), 0.0, sin(a)) * randf_range(5.0, 9.0) + flat * 4.0
		fx.smoke(under + o + Vector3(0, 1.2, 0), 4.5 * g, randf_range(11.0, 14.0) * g, randf_range(1.2, 1.9), Color(0.42, 0.36, 0.285, 0.34), randf_range(0.0, 0.06))
	if own and Game.gore != null:
		Game.gore.dirt(under + flat * 8.0, 1.6, 4)


## The blast on what's beside the strike (BLAST_R, BLAST_DMG). Once a round, and only by the machine whose round it is
## (Weapons asks only for a damaging one): a client's goes to the host BETA by BETA, as every hit of its own does.
## `t`: the round, so this never counts as a second hit for ACCURACY.
func hurt(at: Vector3, by: int, t: Dictionary) -> void:
	var sw: Swarm = Game.swarm
	var tun = TunnelSwarm.live
	if tun != null:
		for i in tun.n:
			if tun.alive[i] != 0 and String(tun.kind[i]) in BLAST_KINDS:
				var dm := blast_at(tun._centre(i).distance_to(at) - float(tun.hit_r[i]))
				if dm > 0.0:
					tun.hit(i, dm, at, Vector3.ZERO, by)
	if sw == null:
		return
	var counted := t.has("hc")
	t["hc"] = true
	var cause := sw.hit_cause
	var weak := sw.mark_weak  # (the round's own hit marker stands)
	var glance := sw.mark_glance
	sw.hit_cause = Swarm.CAUSE_BLAST
	for c in sw.near(at, BLAST_R + 8.0):
		var kind := String(Swarm.bkind(c))
		if not kind in BLAST_KINDS:
			continue
		var mid: Vector3 = Swarm.bpos(c) + Vector3(0, float(Swarm.KINDS[kind]["h"]) * 0.5 + float(Swarm.blift_or(c, 0.0)), 0)
		var away := mid - at
		var dm := blast_at(away.length() - float(Swarm.KINDS[kind]["h"]) * 0.5)
		if dm > 0.0:
			var was := float(Swarm.bhp_or(c, 0.0))
			sw.hit(c, dm, away.normalized(), by)
			if _log:
				LogBatch.out("SLUGFX blast %s #%d %.1f m off: %.2f, hp %.2f -> %s" % [kind, int(c["id"]), away.length(), dm, was,
					"%.2f" % float(Swarm.bhp_or(c, 0.0)) if bool(Swarm.balive_or(c, false)) else "dead"])
	sw.hit_cause = cause
	sw.mark_weak = weak
	sw.mark_glance = glance
	if not counted:
		t.erase("hc")


## The blast's damage `d` m from a body's edge.
static func blast_at(d: float) -> float:
	return BLAST_DMG * clampf(1.0 - maxf(d, 0.0) / BLAST_R, 0.0, 1.0)
