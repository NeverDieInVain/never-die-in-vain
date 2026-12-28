class_name WingPicture
extends RefCounted
## THE WING'S PICTURE (docs/wing_ai.md, the Developer 2026-11-07: "ok start work on it"). One short summary of the
## situation a wingman builds once a think (Wingman._think, every 0.3 s), so the wing's rules read the same facts
## instead of each one looking at the world for itself and clashing:
##   - the threats near it and on its path (the nearest BETA, the crowd round it, Destroyer- and Grappler-class in its
##     line, a charge coming at it);
##   - the laser ceiling over it and whether a Laser-class has it in sight;
##   - its own state: rounds in the hands, on the pylons and the 120 mm, propellant, thrust, the hull, the legs;
##   - its wingmates: how many are up, down, swamped, and the nearest one in trouble;
##   - its current order and the story's beat.
## Cheap by design: nearly every field is a value the think already worked out (Wingman._scan's one walk of the BETA
## grid, _check_calm, the ceiling trace, _dza_think); the only walk of its own is over the flight (a dozen machines).
## Nothing here runs per frame. The watchdog (WingWatch) and the decision step (WingDecide) read it as well.

# --- the threats ---
var near_me := INF  # m to the nearest live BETA (Wingman._scan)
var near_lead := INF  # m from its lead to the nearest live BETA
var near_threat := INF  # m from it or its lead to the nearest one its guns could really engage
var threat_p := Vector3.INF  # where that one is
var crowd_n := 0  # reachable BETA round it (Wingman._near_n)
var boxed := 0  # quarters round it with BETA in them (3+: boxed in)
var calm := false  # nothing near or closing (Wingman._check_calm)
var destroyer_near := false  # a Destroyer-class ahead on its line, or one charging it
var body_ahead := ""  # THE TALL BODY IN THE PATH: the answer it's flying ("hop" | "jink" | "over"), "" none read
var charge_esc := false  # stepping off a Destroyer-class's charge line (Wingman._d_esc)

# --- the sky ---
var ceiling := INF  # world height of the laser ceiling over it (INF: none)
var room := INF  # m between the ground and that ceiling
var in_sight := false  # a Laser-class has it in sight now
var agl := 0.0

# --- itself ---
var arm_rounds := 0  # rounds it can fire from its hands: living, gun-carrying arms' magazines and their spares
var pintle_rounds := 0  # rounds on pylon guns still on their mounts
var he_rounds := 0  # the Type 87s' 120 mm slugs
var dry := true  # nothing left it can fire (Wingman.dry: the same sum)
var armed := false  # an arm, or a pylon gun with rounds (Wingman._armed)
var fuel := 100.0  # % propellant
var thrust := 1.0  # the jump units' push (0: none: no fuel, both gone)
var hull := 1.0  # share of its armour left (Wingman.hull_frac)
var legs := 1.0  # Wingman._legs (0.4 legless .. 1.0 whole)
var legless := false
var crippled := false

# --- the flight ---
var mates_up := 0  # wingmates (not itself) alive in their machines
var mates_down := 0  # of those: knocked down, pinned or swamped (clingers)
var mate_help := Vector3.INF  # the nearest of those in trouble
var mate_help_d := INF
var mate_help_cs := ""
var mate_help_obj: Object = null  # that mate (a Wingman, the player, a co-op human's machine, or a pod's pilot)
var mate_help_kind := ""  # "down" | "pinned" | "swamped" | "pod"

# --- the order ---
var fight := false  # in the jump-mode fight (Wingman._fight), else formation flight
var weapons_free := true  # no hold: the story's hold_fire and the flight's WEAPONS HOLD
var post := false  # given a post to hold (a defended line, a perimeter)
var rearming := false
var going_home := false
var panic := ""
var doctrine := ""
var beat := ""  # the story's beat id ("" none)
var t := 0.0  # Wingman._t when built


## Built once a think, after Wingman._scan and _check_calm (the threat fields: the same walk).
func refresh(w, leader) -> void:
	t = w._t
	near_me = w._near_me
	near_lead = w._near_lead
	near_threat = w._near_threat
	threat_p = w._threat_p
	crowd_n = w._near_n
	boxed = w._box_sides
	calm = w._calm
	charge_esc = w._d_esc != Vector3.ZERO
	ceiling = w._ceiling
	in_sight = bool(w._ceil_res[2]) if (w._ceil_res as Array).size() > 2 else false
	agl = w.agl
	room = ceiling - Terrain.surface(w.pos.x, w.pos.z) if ceiling < 1.0e6 else INF
	var parts: Dictionary = w.parts
	var ar := 0
	var pr := 0
	for i in 2:
		if i != w.shield_arm and float(parts["l_arm" if i == 0 else "r_arm"]) > 0.0:
			ar += int(w.ammo["rifle"][i]) + int(w.spare_mags[i]) * int(w.rmag)
		if float(parts["l_pintle" if i == 0 else "r_pintle"]) > 0.0:
			pr += int(w.ammo["cannon"][i])
	arm_rounds = ar
	pintle_rounds = pr
	he_rounds = int(w.he[0]) + int(w.he[1])
	dry = w.dry()
	armed = w._armed()
	fuel = w.propellant
	thrust = w._thrust()
	hull = w.hull_frac()
	legs = w._legs()
	legless = w._legless()
	crippled = w._crippled()
	var up := 0
	var down := 0
	var hd := INF
	var hp := Vector3.INF
	var hcs := ""
	var hobj: Object = null
	var hkind := ""
	var mine: bool = OtherWing.owns(int(w.slot))
	for o in Game.wing:
		if o == w or o == null or not is_instance_valid(o) or not o.alive:
			continue
		var kind := ""
		# Most contacts are AI machines. Read their live flags directly.
		# A landed pod or a network pilot still needs the general checks.
		var mate := o as Wingman
		if mate != null and mate.phase == "mech":
			up += 1
			if mate.pinned:
				kind = "pinned"
			elif mate.downed:
				kind = "down"
			elif mate.latched >= 2:
				kind = "swamped"
			else:
				continue
		else:
			var pod := PodCarry.grabbable(o)
			if o.phase != "mech" and not pod:
				continue
			if o.phase == "mech":
				up += 1
			kind = "pod" if pod else _trouble(o)
		if kind != "" and OtherWing.owns(int(o.slot)) == mine:
			down += 1
			var d: float = (o.pos as Vector3).distance_to(w.pos)
			if d < hd:
				hd = d
				hp = o.pos
				hcs = String(o.callsign)
				hobj = o
				hkind = kind
	# (the human pilot is in Game.wing on a client only: on the host / solo the player is Game.player)
	var p = Game.player
	var ppod: bool = PodCarry.grabbable(p)  # (THE POD CARRY: the human's own pod, landed, them still in it)
	if p != null and is_instance_valid(p) and p.alive and (p.phase == "mech" or ppod) and not Game.wing.has(p):
		if p.phase == "mech":
			up += 1
		var pk := _trouble(p) if not ppod else "pod"
		if pk != "" and not mine:
			down += 1
			var dp: float = (p.pos as Vector3).distance_to(w.pos)
			if dp < hd:
				hd = dp
				hp = p.pos
				hcs = "player"
				hobj = p
				hkind = pk
	mates_up = up
	mates_down = down
	mate_help = hp
	mate_help_d = hd
	mate_help_cs = hcs
	mate_help_obj = hobj
	mate_help_kind = hkind
	fight = w._fight
	weapons_free = not w.hold_fire and not WeaponsOrder.held_for(w)
	post = w.story_post != Vector3.INF
	rearming = w.rearming
	going_home = w.going_home
	panic = w.panic
	doctrine = w.doctrine
	beat = WingWatch.beat_id


## A machine in trouble: "down" (knocked over, legless on the ground), "pinned", "swamped" (2+ clingers), or "".
static func _trouble(o) -> String:
	if o.phase != "mech":
		return ""
	if o.get("pinned") == true:
		return "pinned"
	if o.get("downed") == true:
		return "down"
	if int(o.get("latched") if o.get("latched") != null else 0) >= 2:
		return "swamped"
	return ""


## Rounds left in all: the hands, the pylons, the 120 mm.
func rounds() -> int:
	return arm_rounds + pintle_rounds + he_rounds


## One line for the logs (WINGDUMB, WINGDECIDE).
func brief() -> String:
	return "near %s threat %s crowd %d | ceil %s%s | rounds hand %d pylon %d he %d%s | fuel %.0f%% hull %.0f%% legs %.2f%s | mates %d up %d in trouble | %s%s%s%s" % [
		"-" if near_me == INF else "%.0fm" % near_me, "-" if near_threat == INF else "%.0fm" % near_threat, crowd_n,
		"none" if room == INF else "%.0fm" % room, " SEEN" if in_sight else "", arm_rounds, pintle_rounds, he_rounds, " DRY" if dry else "",
		fuel, hull * 100.0, legs, " LEGLESS" if legless else "", mates_up, mates_down, "fight" if fight else "formation",
		"" if weapons_free else " HOLD", " post" if post else "", (" beat " + beat) if beat != "" else ""]
