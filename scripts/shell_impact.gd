class_name ShellImpact
## A big gun's shell or a heavy rocket landing (the Developer on the trailer, 2026-10-25: the barrage's "explosions weak
## and tiny"): one shared look for every heavy round in the game, the fleet's 46 cm shells on the beach
## (scripts/bombardment.gd), the army's 155 mm guns and rocket trucks (scripts/allies.gd) and the corps' far barrage
## behind the front (scripts/front_life.gd). What a heavy shell does to the ground: a white-hot flash and a fireball,
## then a column of earth and smoke thrown straight up and hanging, a dust skirt rolling out along the ground, a
## shockwave ring racing across it, hot fragments flung out, clods and the crater (Gore), and smoke drifting off.
##
## Cheap: every puff, flash and fragment is one instance in a DefenceFx's GPU-animated rings (written once, never
## stepped; it can be born in the future: `delay`), the ring one of Bombing's pooled billboards. LOD by the camera's
## distance (near / mid / far: the far ones a flash, the fireball, a column and the skirt) and the graphics page's
## PARTICLES (Gore.fx_k: FULL 1, REDUCED 0.6, MINIMAL 0.35) thins it further.
##   ShellImpact.blast(fx, at, size, delay, light, cam, kind, dir)
##                                              size: m, about the visible blast's radius (46 cm ~38, 155 mm ~18)
##   kind (the Developer 2026-12-10: "a better explosion visual and sound so we know what it was"): HEAVY (0) the shared
##   look as it was (the far barrage, the front's flights, the landing craft); SHELL a 155 mm HE shell: a sharp white
##   crack of a flash, a tall narrow column of dark earth; ROCKET: a wide, low, fiery burst, a flatter fan of sparks, burning
##   bits on the ground and its smoke trail coming down into it (dir: the way it flew); NAVAL a 46 cm battleship shell:
##   a huge flash, a towering column, a wide base surge, a long pall. SHELL / ROCKET / NAVAL also leave a 3D crater with
##   debris (Gore.pit -> ImpactPits). MORTAR: the crater's kind only (the defences' mortars draw their own burst).
##   ShellImpact.throw_tanks(swarm, at, r, n)   the nearest Tank-class flung end over end as they die (Swarm tumbles)

const NEAR_D := 1800.0
const DefenceFxS := preload("res://scripts/defence_fx.gd")
static var kick_off := "--kickup=off" in OS.get_cmdline_user_args()
const MID_D := 5000.0
## --impacts=old: every kind drawn and heard as before 2026-12-10 (the shared HEAVY look, no 3D crater; ExplosionAudio's old
## kinds): the A/B for the cost test.
static var old_look := "--impacts=old" in OS.get_cmdline_user_args()
const HEAVY := 0
const SHELL := 1
const ROCKET := 2
const MORTAR := 3
const NAVAL := 4
## Per kind: column height / width / puffs, fireball size, fragments (count and how flat), skirt width, the flash's size.
const SHAPE := {
	HEAVY: {"ch": 1.0, "cw": 1.0, "cn": 1.0, "fb": 1.0, "fr": 1.0, "flat": 0.0, "sk": 1.0, "fl": 1.0},
	SHELL: {"ch": 1.6, "cw": 0.62, "cn": 1.0, "fb": 0.6, "fr": 0.8, "flat": 0.0, "sk": 0.85, "fl": 1.0},
	ROCKET: {"ch": 0.32, "cw": 1.35, "cn": 0.4, "fb": 1.5, "fr": 2.6, "flat": 1.0, "sk": 1.4, "fl": 1.2},
	NAVAL: {"ch": 1.25, "cw": 1.0, "cn": 1.0, "fb": 1.15, "fr": 1.4, "flat": 0.0, "sk": 1.4, "fl": 1.15},
}


## The camera's world position (the render camera if there is one; the pilot's otherwise).
static func cam_pos() -> Vector3:
	var ml := Engine.get_main_loop() as SceneTree
	var vp := ml.root if ml != null else null
	var cam := vp.get_camera_3d() if vp != null else null
	if cam != null:
		return cam.global_position + Game.origin  # (render space back to the world: the floating origin)
	if Game.player != null:
		return Game.player.pos
	return Vector3.ZERO


## The blast at `at` (the ground), `size` m; `delay` s from now (a shell still in flight); light: the scene's ambient
## on the smoke (1 day, ~0.3 night). Returns the LOD it was drawn at (0 near, 1 mid, 2 far).
static func blast(fx, at: Vector3, size: float, delay := 0.0, light := 1.0, cam := Vector3.INF, kind := HEAVY, dir := Vector3.ZERO) -> int:
	if fx == null:
		return 2
	if old_look:
		kind = HEAVY
	var K: Dictionary = SHAPE.get(kind, SHAPE[HEAVY])
	var CH: float = K["ch"]
	var CW: float = K["cw"]
	var q := Gore.fx_k
	var c := cam if cam != Vector3.INF else cam_pos()
	var d := Vector2(at.x - c.x, at.z - c.z).length()
	var lod := 0 if d < NEAR_D else (1 if d < MID_D else 2)
	var S := size
	var up := Vector3.UP
	# The flash and the fireball (a white-hot core, the orange ball rolling up out of it, a second gout after it)
	match kind:
		SHELL:
			# (a 155 mm: a hard white crack of a flash, quick, the fire small under the earth it throws up)
			fx.flash(at + up * S * 0.5, S * 1.3, S * 3.4, 0.12, Color(1.0, 0.98, 0.92, 0.95), delay)
			fx.flash(at + up * S * 0.6, S * 0.9, S * 1.9, 0.5, Color(1.0, 0.55, 0.18, 0.6), delay + 0.02)
		ROCKET:
			# (a rocket: a wide, low, fiery burst, yellow to deep orange, lasting)
			fx.flash(at + up * S * 0.3, S * 1.5, S * 3.8, 0.25, Color(1.0, 0.86, 0.5, 0.9), delay)
			fx.flash(at + up * S * 0.45, S * 1.9, S * 3.3, 1.1, Color(1.0, 0.42, 0.1, 0.75), delay + 0.03)
			if lod < 2:
				fx.flash(at + up * S * 0.25, S * 1.4, S * 2.6, 1.4, Color(1.0, 0.3, 0.06, 0.5), delay + 0.12)
		_:
			var fl: float = K["fl"]
			fx.flash(at + up * S * 0.4, S * 1.2 * fl, S * 3.0 * fl, 0.2, Color(1.0, 0.94, 0.8, 0.85), delay)
			fx.flash(at + up * S * 0.7, S * 1.3 * fl, S * 2.5 * fl, 0.8, Color(1.0, 0.48, 0.12, 0.7), delay + 0.03)
			if lod < 2 and q >= 0.5:
				fx.flash(at + up * S * 1.5, S * 0.8, S * 1.7, 1.0, Color(1.0, 0.36, 0.08, 0.55), delay + 0.15)
	var rich: bool = DefenceFxS.rich()
	if rich and lod < 2:
		# (PARTICLES FULL) The black smoke of the burnt charge boiling up through the dust (the fireballs: below)
		var soot := _lit(Color(0.075, 0.068, 0.062, 0.9), light)
		for k in (4 if lod == 0 else 2):
			var o := Vector3(randf_range(-0.35, 0.35), 0.0, randf_range(-0.35, 0.35)) * S
			fx.smoke(at + o + up * S * (0.9 + 0.55 * k), S * 0.75, S * (1.7 + 0.2 * k), randf_range(7.0, 10.0), soot, delay + 0.2 + 0.1 * k)
	# The column: earth and smoke thrown straight up, a dusty pillar (the puffs born bottom to top as it climbs,
	# narrow and dense so it reads as a column, not a haze), then thinning out
	var nc := (7 if q >= 0.9 else (4 if q >= 0.5 else 3)) if lod == 0 else (3 if lod == 1 else 2)
	var cj := 0.12 if not rich else 0.3  # (rich: the column's puffs wander and overlap more, so it isn't a stack of beads)
	if rich and lod == 0:
		nc += 5  # (rich: twice as many, overlapping half their size: one rolling column, not a string of beads)
	nc = maxi(int(round(nc * float(K["cn"]))), 2)
	var dirt := _lit(Color(0.4, 0.34, 0.27, 0.93) if not rich else Color(0.3, 0.26, 0.21, 0.93), light)  # (dusty: it has to read against smoke and haze; rich: sootier, the lit puffs carry their own light)
	if kind == SHELL:
		dirt = _lit(Color(0.3, 0.25, 0.19, 0.95) if not rich else Color(0.23, 0.19, 0.15, 0.95), light)  # (dark earth thrown up)
	elif kind == ROCKET:
		dirt = _lit(Color(0.36, 0.34, 0.32, 0.85) if not rich else Color(0.26, 0.25, 0.24, 0.85), light)  # (greyer: the warhead's smoke)
	for k in nc:
		var f := float(k) / maxf(nc - 1, 1)
		var h := S * (0.4 + (3.8 if not rich else 3.2) * f * CH)  # (rich: a little lower, so its top puffs stay in the column)
		var j := Vector3(randf_range(-cj, cj), 0.0, randf_range(-cj, cj)) * S * CW
		var sk := (randf_range(1.0, 1.45) if rich else 1.0) * CW
		fx.smoke(at + up * h + j, S * (0.7 + 0.3 * f) * sk, S * (1.3 + 0.9 * f) * sk, randf_range(6.0, 9.0), dirt, delay + 0.03 + f * 0.35 * CH)
	# The kick-up (the Developer 2026-10-29: "can HE artillery rounds landing have a little puff dirt kickup"): the
	# earth thrown out of the hole at the instant it lands, a ring of quick dark puffs low round the base, at every
	# distance (the clods below are near only), bursting out and settling in a couple of seconds
	# (held up off the ground, or the billboards sink into it; a second, higher set a beat later: the spray going up)
	var kick := _lit(Color(0.09, 0.065, 0.04, 1.0), light)  # (linear: it draws a good deal paler than it reads here)
	var nk_k := 0 if kick_off else 1  # (--kickup=off: the cost test's before)
	var nk := (6 if lod == 0 else (5 if lod == 1 else 4)) * nk_k
	for k in nk:
		var a := TAU * (float(k) + randf_range(-0.3, 0.3)) / nk
		var o := Vector3(cos(a), 0.0, sin(a)) * S * randf_range(0.5, 0.8)
		fx.smoke(at + o + up * S * randf_range(0.6, 0.9), S * 0.4, S * randf_range(1.3, 1.6), randf_range(2.2, 3.0), kick, delay + 0.01)
	for k in 3 * nk_k:
		var a := randf() * TAU
		var o := Vector3(cos(a), 0.0, sin(a)) * S * randf_range(0.3, 0.7)
		fx.smoke(at + o + up * S * randf_range(1.6, 2.2), S * 0.3, S * randf_range(1.0, 1.2), randf_range(1.8, 2.4), kick, delay + 0.12)
	# The dust skirt: the base surge rolling out low along the ground, paler
	var skirt := _lit(Color(0.5, 0.43, 0.34, 0.6), light)
	var SK: float = K["sk"]
	fx.smoke(at + up * S * 0.15, S * 0.8, S * 3.0 * SK, 5.0, skirt, delay + 0.06)
	if lod == 0 and q >= 0.5:
		for k in 2:
			var a := randf() * TAU
			fx.smoke(at + Vector3(cos(a), 0.0, sin(a)) * S * 1.2 * SK + up * S * 0.1, S * 0.5, S * 1.8 * SK, 4.0, skirt, delay + 0.12)
	if kind == ROCKET and lod < 2:
		# (a rocket) Its smoke trail coming down into the burst: a short line of pale puffs back up the way it flew
		var bk := -dir.normalized() if dir.length() > 0.1 else Vector3(0.3, 0.9, 0.0).normalized()
		var trail := _lit(Color(0.82, 0.81, 0.78, 0.6), light)
		for k in (5 if lod == 0 else 2):
			var t := float(k + 1)
			fx.smoke(at + bk * (S * 0.5 + t * S * 1.2), S * 0.22, S * (0.42 + 0.05 * t), randf_range(5.0, 7.0), trail, maxf(delay - 0.02 * t, 0.0))
		# and burning bits of it scattered on the ground round the hole, flickering out
		if lod == 0:
			for k in 3:
				var a := randf() * TAU
				var o := Vector3(cos(a), 0.0, sin(a)) * S * randf_range(0.5, 1.3)
				fx.flash(at + o + up * 1.0, S * 0.12, S * 0.22, randf_range(1.4, 2.4), Color(1.0, 0.5, 0.15, 0.8), delay + randf_range(0.1, 0.3))
	if kind == NAVAL and lod < 2:
		# (a 46 cm shell) The base surge: a wide ring of dust rolling out low round it
		var surge := _lit(Color(0.5, 0.43, 0.34, 0.4), light)
		for k in (4 if lod == 0 else 2):
			var a := TAU * float(k) / 4.0 + randf_range(-0.3, 0.3)
			fx.smoke(at + Vector3(cos(a), 0.0, sin(a)) * S * 1.5 + up * S * 0.2, S * 0.8, S * 2.2, randf_range(5.0, 7.0), surge, delay + 0.25)
	# The pall drifting off over it after (near / mid, or FULL): faint, so a barrage's don't fog the beach over
	if lod < 2 or q >= 0.9:
		fx.smoke(at + up * S * 4.5, S * 1.0, S * 2.6, 14.0, _lit(Color(0.19, 0.17, 0.15, 0.3), light), delay + 1.2)
	if rich and lod == 0:
		# (rich) The smoke lingering low over the spot after, drifting off downwind: a battlefield fills with it as a fight
		# goes on (two big soft puffs; the smoke pool's ring caps it)
		for k in 2:
			var o := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)) * S
			fx.smoke(at + o + up * S * (0.8 + 0.6 * k), S * 1.6, S * 3.4, randf_range(18.0, 24.0), _lit(Color(0.27, 0.25, 0.23, 0.32), light), delay + 2.0 + k)
	if rich and lod < 2:
		# (PARTICLES FULL, the Developer 2026-11-11 "battle effects") The fireball as a body, not only light: the additive
		# flashes wash out to nothing over sunlit sand, so a few opaque, HDR-hot billows (the smoke pool's mix blend) roll up
		# out of the ground, ragged and cooling from yellow to a dull red, and the black HE smoke boils up out of them
		# (the burnt explosive, under the paler dust and earth of the column).
		# (Written last: one pool draws its puffs in the order written, and the dust and smoke above would bury it.)
		# (a core of two big billows on top of each other, and smaller ones thrown out unevenly to one side and up: a ragged,
		# lopsided ball of fire, not three even lobes)
		var lean := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)).normalized() * S
		var FB: float = K["fb"]
		var lo := 0.6 if kind == ROCKET else 1.0  # (a rocket's fire rolls out low and wide)
		for k in 2:
			fx.fireball(at + lean * 0.1 * k + up * S * (0.55 + 0.25 * k) * lo, S * 0.85 * FB, S * 1.55 * FB, 1.2 + 0.2 * k, 1.0 - 0.1 * k, delay + 0.02 + 0.04 * k)
		for k in 4:
			var o := (lean * randf_range(0.25, 0.6) + Vector3(randf_range(-0.3, 0.3), 0.0, randf_range(-0.3, 0.3)) * S) * (1.0 if k < 3 else -0.5) * (1.6 if kind == ROCKET else 1.0)
			fx.fireball(at + o + up * S * randf_range(0.25, 0.85) * lo, S * randf_range(0.45, 0.65) * FB, S * randf_range(0.85, 1.15) * FB, randf_range(0.7, 1.1), randf_range(0.6, 0.95),
				delay + 0.03 + randf_range(0.0, 0.12))
	# Hot fragments flung out (additive streaks: only the glowing ones show; the earth is Gore's clods below)
	var nf := int(round((10 if lod == 0 else (3 if lod == 1 else 0)) * q * float(K["fr"])))
	var vs := sqrt(S / 38.0)
	var flat: float = K["flat"]
	var spark := Color(1.0, 0.78, 0.4, 0.95) if kind == ROCKET else Color(1.0, 0.6, 0.25, 0.9)
	for k in nf:
		var a := randf() * TAU
		var hz := randf_range(25.0, 70.0) * (1.0 + 0.6 * flat)
		var v := Vector3(cos(a) * hz, randf_range(40.0, 110.0) * (1.0 - 0.55 * flat), sin(a) * hz) * vs
		fx.arc(at + up * 2.0, v, 18.0, randf_range(1.6, 3.0), 6.0 * vs, spark, delay + 0.02)
	if delay > 0.0 or lod == 2:
		return lod  # (the ring, the clods and the crater are now-only and near-only)
	# The shockwave racing out over the ground
	if Game.bombing != null and Game.bombing.has_method("ring"):
		Game.bombing.ring(at + up * 1.5, S * 0.6, S * 7.5, 0.6)
	if Game.gore != null:
		# (SHELL / ROCKET / NAVAL: the 3D crater and its debris, ImpactPits, with its own scorched floor: the flat decal lay over
		# it and hid it; the decal only where no pit is made)
		if kind == HEAVY or not Game.gore.pit(at, kind, dir):
			Game.gore.crater(at, S * 0.75)
		Game.gore.dirt(at, S * 0.35, int(6 + 10 * q) if lod == 0 else 4)
	return lod


static func _lit(col: Color, light: float) -> Color:
	return Color(col.r * light, col.g * light, col.b * light, col.a)


## The Tank-class nearest a blast, up to n of them within r, flung up and out end over end as they die (the swarm's
## own tumble: Swarm._die with a lift and a throw; capped by Swarm.TUMBLE_MAX). Host / single player only (the
## clients see them die as ever). Returns how many. `only_dead`: just the ones the blast is already killing
## (Callable(c) -> bool), so the throw never adds a kill.
static func throw_tanks(sw, at: Vector3, r: float, n: int, only_dead := Callable()) -> int:
	if sw == null or n <= 0 or not sw.authority:
		return 0
	var thrown := 0
	for b: Dictionary in sw.blobs:
		if thrown >= n:
			break
		var bp: Vector3 = b["pos"]
		if absf(at.x - bp.x) > (b["ext"] as Vector2).x + r or absf(at.z - bp.z) > (b["ext"] as Vector2).y + r:
			continue
		for c: Dictionary in b["pending"]:
			if thrown >= n:
				break
			if not Swarm.balive(c) or Swarm.bdet(c) or Swarm.bkind(c) != "tank":
				continue
			var w: Vector3 = bp + Swarm.boff(c)
			var d := Vector2(w.x - at.x, w.z - at.z)
			if d.length() > r or (only_dead.is_valid() and not only_dead.call(c)):
				continue
			var out := Vector3(d.x, 0.0, d.y).normalized() if d.length() > 0.5 else Vector3.RIGHT
			var k := 1.0 - d.length() / r
			Swarm.set_blift(c, 3.0)
			Swarm.set_bair(c, true)
			c["lv"] = out * randf_range(20.0, 40.0) * (0.6 + 0.6 * k) + Vector3(0, randf_range(18.0, 30.0) * (0.6 + 0.6 * k), 0)
			c["dk"] = Swarm.CAUSE_BLAST
			c["by"] = 0
			Swarm.set_bhp(c, 0.0)
			sw._die(c, false)
			thrown += 1
	return thrown
