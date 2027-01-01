class_name MissionLeftovers
## WHAT A MISSION LEAVES IN VIDEO MEMORY (a player's reports 2027-01-01, a 4 GB card on DIRECTX 12: 3,784 MB in THE SEAWALL after
## 46 minutes of play, 3,286 after a restart). These caches outlive the mission, for the next one to load faster, and nothing ever
## emptied them: about 1 GB at the base, more with each new map and wing. Home again (the base's and the menu's _ready, before
## they build anything), they're let go; the next mission makes or reads its own. A mission restarted, or flown again from the
## MISSION BUILDER, never comes through here, so it still finds everything there.
## --keep-leftovers: off (A/B). Measured with tools/leak_chain.gd.

static var flown := false  # a mission was built since they were last let go


static func home() -> void:
	if not flown:
		return
	flown = false
	if "--keep-leftovers" in OS.get_cmdline_user_args():
		return
	var t0 := Time.get_ticks_usec()
	var all: Array[Dictionary] = MechModel.mesh_caches()
	all.append_array([MechModel._armour_mats, MechModel._pp_twin, MechModel._dark])
	for of: Array in [["vat", "_cache"], ["battleship", "_mat_cache"], ["industry", "_mats"], ["tac_map", "_relief"]]:
		var p := "res://scripts/%s.gd" % of[0]
		if ResourceLoader.has_cached(p):  # (not loaded, nothing in it: the menu doesn't read a warship's art for this)
			all.append(load(p).get(of[1]))
	var n := Warmup.held.size()
	Warmup.held = []
	for c in all:
		n += c.size()
		c.clear()
	print("LEFTOVERS: %d of the mission's let go in %.1f ms" % [n, (Time.get_ticks_usec() - t0) / 1000.0])
