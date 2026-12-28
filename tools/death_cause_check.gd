extends SceneTree
## Headless check of DeathCause's kind -> label table and its record helpers:
##   Godot --headless --audio-driver Dummy --path . --script tools/death_cause_check.gd
## Prints DEATHCAUSE PASS or DEATHCAUSE FAIL.


func _init() -> void:
	var bad := []
	var want := {
		"grappler": "CRUSHED: GRAPPLER-CLASS", "grappler_slam": "CRUSHED: GRAPPLER-CLASS", "grappler_part": "CRUSHED: GRAPPLER-CLASS",
		"destroyer": "CRUSHED: DESTROYER-CLASS", "destroyer_clip": "CRUSHED: DESTROYER-CLASS", "destroyer_part": "CRUSHED: DESTROYER-CLASS",
		"tank": "DEVOURED: TANK-CLASS", "warrior": "DEVOURED: SOLDIER-CLASS",
		"ram": "CRASHED INTO THE HERD", "ram_tank": "CRASHED INTO THE HERD",
		"nonsense": "OVERRUN", "": "OVERRUN"}
	for k in want:
		if DeathCause.for_kind(k) != want[k]:
			bad.append("for_kind(%s) = %s, want %s" % [k, DeathCause.for_kind(k), want[k]])
	var eq := [
		[DeathCause.normalize("GRAPPLER-CLASS"), "CRUSHED: GRAPPLER-CLASS"],
		[DeathCause.normalize("DESTROYER-CLASS"), "CRUSHED: DESTROYER-CLASS"],
		[DeathCause.normalize("LASER STRIKE"), "LASER STRIKE"],
		[DeathCause.normalize("OVERRUN"), "OVERRUN"],
		[DeathCause.family("DEVOURED: TANK-CLASS"), "devoured"],
		[DeathCause.family("DEVOURED: SOLDIER-CLASS"), "devoured"],
		[DeathCause.family("CRUSHED: GRAPPLER-CLASS"), "crushed"],
		[DeathCause.family("Destroyer-class"), "crushed"],  # (an old hall record: the bare class name)
		[DeathCause.family("DESTROYER-CLASS"), "crushed"],
		[DeathCause.family("CRASHED INTO THE HERD"), "herd"],
		[DeathCause.family("Overrun"), "overrun"],
		[DeathCause.family("LASER STRIKE"), ""],
		[DeathCause.human("CRUSHED: GRAPPLER-CLASS"), "Crushed by a Grappler-class"],
		[DeathCause.human("OVERRUN"), "Overrun"],
		[DeathCause.sentence("DEVOURED: TANK-CLASS"), "devoured by tank-class"],
		[DeathCause.sentence("Overrun"), "overrun"],
		[DeathCause.sentence("Laser strike"), "laser strike"],
		[DeathCause.tidy("Killed in action"), "Killed in action"],
		[DeathCause.tidy("CRASHED INTO THE HERD"), "Crashed into the herd"],
		[DeathCause.hall("Laser strike"), "Laser Strike"],
		[DeathCause.same("CRUSHED: GRAPPLER-CLASS", "Crushed by a Grappler-class"), true],
		[DeathCause.same("GRAPPLER-CLASS", "CRUSHED: GRAPPLER-CLASS"), true],
		[DeathCause.same("CRUSHED: GRAPPLER-CLASS", "CRUSHED: DESTROYER-CLASS"), false],
		[DeathCause.same("LASER STRIKE", "Laser strike"), true],
		]
	for e in eq:
		if e[0] != e[1]:
			bad.append("got %s, want %s" % [e[0], e[1]])
	# the after-action's table names the labels it can pick (read raw: --script has no autoloads)
	var R = JSON.parse_string(FileAccess.get_file_as_string("res://data/after_action.json"))
	for lab in ["OVERRUN", "DEVOURED: TANK-CLASS", "DEVOURED: SOLDIER-CLASS", "CRUSHED: GRAPPLER-CLASS", "CRUSHED: DESTROYER-CLASS"]:
		if not (R["causes"] as Dictionary).has(lab):
			bad.append("after_action.json has no cause %s" % lab)
	print("DEATHCAUSE %s%s" % ["FAIL " if not bad.is_empty() else "PASS", str(bad) if not bad.is_empty() else ""])
	quit(1 if not bad.is_empty() else 0)
