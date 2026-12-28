extends Node
## Time to kill one Destroyer-class, one TSF firing, by direction, range, aim and weapon (headless).
## Rounds leave the guns with the weapon's spread plus an aim wobble, strike its hit volume
## (Swarm._d_enter on Swarm.D_BOXES: the game's own trace) and do what Swarm.hit would do to them:
## Swarm.d_damage (the zones: crest, flanks, back, legs and belly) when it has it, else the old rules
## (--rules=old: legs and back x1.5, anything from the frontal arc nothing). It stands still, square
## to the shooter's line as each direction says. KINDS hp.
##   godot --headless --audio-driver Dummy --path . res://tools/destroyer_ttk.tscn -- --x [--rules=old] [--runs=24]
## Prints TTK lines (mean / worst seconds; "-" never inside 60 s) and the share of rounds by zone.

const RIFLE := {"name": "rifles", "guns": 2, "rate": 18.0, "dmg": 1.5, "spread": 0.004, "cause": 1}
const CANNON := {"name": "cannons", "guns": 2, "rate": 2.4, "dmg": 25.0, "spread": 0.002, "cause": 2}  # (AP_DMG x AP_BIG into the big ones)
const DIRS := {"front": 0.0, "front-quarter": 40.0, "flank": 90.0, "rear-quarter": 140.0, "rear": 180.0}
const RANGES := [100.0, 200.0, 300.0]
const WOBBLE := 0.6  # m (1 sigma) the pilot's aim wanders on the target
const GUN_H := 12.0  # m: the guns' height (a standing TSF's arms)
var old := false
var runs := 24
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "--rules=old":
			old = true
		elif a.begins_with("--runs="):
			runs = int(a.substr(7))
	rng.seed = 7
	var hp0 := float(Swarm.KINDS["destroyer"]["hp"])
	print("TTK rules %s, hp %.0f, %d runs each" % ["old" if old else "new (Swarm.d_damage)", hp0, runs])
	for w in [RIFLE, CANNON]:
		for dn in DIRS:
			for aim in ["centre", "body", "legs", "back"]:
				if aim == "back" and DIRS[dn] < 90.0:
					continue
				var line := "TTK %-7s %-13s aim %-6s" % [w["name"], dn, aim]
				var zones := {}
				for r in RANGES:
					var times := []
					for k in runs:
						times.append(_one(w, float(DIRS[dn]), r, aim, hp0, zones))
					times.sort()
					var mean := 0.0
					var n := 0
					for t in times:
						if t < 60.0:
							mean += t
							n += 1
					line += "  %3dm %s" % [int(r), ("%5.1fs (worst %5.1f)" % [mean / n, times[-1]]) if n == times.size() else ("%2d/%d dead" % [n, times.size()])]
				var tot := 0
				for z in zones:
					tot += int(zones[z])
				var zs := ""
				for z in zones:
					zs += " %s %d%%" % [z, roundi(100.0 * float(zones[z]) / maxf(tot, 1))]
				print(line + "   |" + zs)
	get_tree().quit()


## One engagement: seconds to kill (60: not inside a minute).
func _one(w: Dictionary, deg: float, rng_m: float, aim: String, hp0: float, zones: Dictionary) -> float:
	var c := {"kind": "destroyer", "pos": Vector3.ZERO, "yaw": 0.0, "hp": hp0, "alive": true}
	# the shooter at `deg` from its heading (0: dead ahead, -z), on its +x side
	var a := deg_to_rad(deg)
	var gun := Vector3(sin(a), 0.0, -cos(a)) * rng_m + Vector3(0, GUN_H, 0)
	var target := Vector3(0, 9.0, 0)
	match aim:
		"legs":
			target = Vector3(9.5, 2.5, -3.0) if deg < 120.0 else Vector3(9.0, 2.5, 13.0)
		"back":
			target = Vector3(0, 12.0, 10.0)
		"body":
			target = Vector3(0, 9.0, 8.0)  # (its middle behind the crest)
	var dt := 1.0 / (float(w["rate"]) * float(w["guns"]))
	var t := 0.0
	while t < 60.0:
		t += dt
		var p := target + Vector3(rng.randfn(0, WOBBLE), rng.randfn(0, WOBBLE), rng.randfn(0, WOBBLE))
		var dir := (p - gun).normalized()
		var sp := float(w["spread"])
		dir = (dir + Vector3(rng.randf_range(-sp, sp), rng.randf_range(-sp, sp), rng.randf_range(-sp, sp))).normalized()
		var hit_t := Swarm._d_enter(c, gun, dir, rng_m * 2.0, 0.0)
		if hit_t == INF:
			zones["miss"] = int(zones.get("miss", 0)) + 1
			continue
		var at := gun + dir * hit_t
		var dmg := float(w["dmg"])
		var got := 0.0
		var zone := ""
		if old:
			if Swarm.weak_point(c, at):
				got = dmg * Swarm.WEAK_MULT
				zone = "legs"
			elif Swarm.back_point(c, at, dir):
				got = dmg * Swarm.BACK_MULT
				zone = "back"
			elif Swarm.frontal(c, dir):
				got = 0.0
				zone = "crest"
			else:
				got = dmg
				zone = "flank"
		else:
			var res: Array = (Swarm as GDScript).call("d_damage", c, dmg, dir, at, int(w["cause"]))
			got = float(res[0])
			zone = String(res[1])
		zones[zone] = int(zones.get(zone, 0)) + 1
		c["hp"] = float(c["hp"]) - got
		if float(c["hp"]) <= 0.0:
			return t
	return 60.0
