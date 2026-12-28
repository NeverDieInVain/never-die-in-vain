extends Node
## XINBA'S MOD, BUILT IN: the hangar's side of his guns and racks, headless, on a test account:
##   godot --headless --audio-driver Dummy --path . res://tools/xinba_weapons_hangar.tscn -- --xinba=on
## Locked: not offered, a livery carrying it refitted. Unlocked one at a time: only that one offered, picked with the hangar's own
## buttons (LoadoutEditor), kept in the saved livery and by the sortie's. Which machines take a rack: his list. The sounds. XBH PASS / FAIL.

const GUNS := {"amws21": 1, "yf23ac": 1, "amws120": 1, "type82": 1, "j11ac": 1, "j36ac": 1, "gws9": 1, "a97": 1, "a97m2b": 1, "j36l": 0,
	"t87s": 2, "amws21s": 2, "mk57": 2, "jf120": 2, "oth1200": 2, "rail99": 2}  # (1: one hand and a pylon, 0: one hand, no pylon, 2: both hands)
const RACKS := ["pod16", "mltms18", "r376m", "aim54cpp", "phenix"]
var fails: Array = []
var n := 0
var got := {}


func check(ok: bool, what: String) -> void:
	n += 1
	if not ok:
		print("XBH FAIL  ", what)
		fails.append(what)


func _ready() -> void:
	await get_tree().process_frame
	check(Pilots.ACCOUNT_FILE != "user://account.json", "a test account")
	if not Pilots.has_pilot():
		Pilots.create("Test Pilot", "TEST", {})
	Pilots.grant_unlock("test:none", "test")  # (so the account has an "unlocks": his own boot error without)
	get_node("/root/Xinba").start()
	await get_tree().process_frame
	var ac = get_node("/root/Xinba/XinbaResearch").account
	ac.sync_native()
	ac._gates(true)
	Pilots.grant_unlock("tech:" + String(ac.tech_ids.tsf["f15"]), "test")  # (his mod locks our F-15J: without it the hangar stands an F-4, no rack slot)
	ac.sync_native()
	ac._gates(true)
	MechModel.style_default = "f15"
	print("XBH guns on his list ", ac.gun_defs.keys())
	for g: String in GUNS:
		_locked("guns", g)
	for r: String in RACKS:
		_locked("racks", r)
	print("XBH locked: hands offer ", LoadoutEditor.hand_items(), " pylons ", LoadoutEditor.pylon_items())
	var ed: LoadoutEditor = LoadoutEditor.new(Pilots.livery(), 4)
	ed.changed.connect(func(l): got = l; Pilots.set_livery(l))
	add_child(ed)
	await get_tree().process_frame
	for g: String in GUNS:
		await _gun(ed, ac, g)
	for r: String in RACKS:
		await _rack(ed, r)
	_machines()
	for k in ["xb_r77", "xb_bmpt54", "xb_p100"]:
		check(not k in Equipment.ids("racks") and not "gun:" + k in LoadoutEditor.hand_items(), "%s is never offered" % k)
	_sounds()
	print("XBH %d checks  %s" % [n, "PASS" if fails.is_empty() else "FAIL: " + "; ".join(fails)])
	get_tree().quit(0 if fails.is_empty() else 1)


func _tech(cat: String, id: String) -> String:
	return String(Equipment.item(cat, id).get("requires_tech", ""))


func _locked(cat: String, id: String) -> void:
	if id == "t87s":  # (the root of his gun tree: price 0, never locked)
		check(_tech(cat, id) == "" and "gun:t87s" in LoadoutEditor.hand_items(), "t87s is everyone's")
		return
	check(_tech(cat, id) != "" and Research.item_locked(cat, id), "%s is locked to begin with (%s)" % [id, _tech(cat, id)])
	if cat == "guns":
		check(not "gun:" + id in LoadoutEditor.hand_items() and not "pg:" + id in LoadoutEditor.pylon_items(), "%s locked: not offered" % id)
		Pilots.set_livery({"rifle": id, "rifle_r": id, "rifle_l": id, "pintle": "t87", "pylon_guns": [id, id]})
		var l := Pilots.sortie_livery()
		check(l.rifle == "type87v3" and String(l.get("rifle_l", "type87v3")) == "type87v3" and not id in Livery.pylon_guns(l), "%s locked: a saved livery with it flies the Type 87 (%s, %s)" % [id, l.rifle, Livery.pylon_guns(l)])
	else:
		Pilots.set_livery({"rack": id})
		check(not Pilots.sortie_livery().has("rack"), "%s locked: a saved livery with it flies without" % id)


func _gun(ed, ac, g: String) -> void:
	var before := LoadoutEditor.hand_items().size()
	if g != "t87s":
		ac.pilots.grant_unlock("tech:" + _tech("guns", g), "test")
	ac.sync_native()
	ac._gates(true)
	check(not ac.gun_locked(g), "%s unlocked in his ledger" % g)
	check("gun:" + g in LoadoutEditor.hand_items() and LoadoutEditor.hand_items().size() == before + (0 if g == "t87s" else 1), "%s unlocked: it alone is new" % g)
	check(("pg:" + g in LoadoutEditor.pylon_items()) == (GUNS[g] == 1), "%s on a pylon: %s" % [g, GUNS[g] == 1])
	check(WeaponMeshes.two_handed(g) == (GUNS[g] == 2), "%s two-handed: %s" % [g, GUNS[g] == 2])
	ed.set_liv(Livery.normalize({"pintle": "t87"}))
	ed._pick_hand(0, "gun:" + g)
	await get_tree().process_frame
	var l := Pilots.sortie_livery()
	check(Livery.gun_of(l, 0) == g or GUNS[g] == 2 and l.rifle == g, "%s picked for the left hand, saved and flown (%s / %s)" % [g, l.get("rifle_l", "-"), l.rifle])
	if GUNS[g] != 2:
		check(Livery.gun_of(l, 1) == "type87v3", "%s: the right hand keeps its own" % g)
	ed._pick_hand(1, "gun:" + g)
	l = Pilots.sortie_livery()
	check(l.rifle == g, "%s picked for the right hand" % g)
	if GUNS[g] == 1:
		ed._pick_pylon(1, "pg:" + g)
		await get_tree().process_frame
		check(Livery.pylon_guns(Pilots.sortie_livery()) == ["", g], "%s picked for the right pylon alone: %s" % [g, Livery.pylon_guns(Pilots.sortie_livery())])


func _rack(ed, r: String) -> void:
	Pilots.grant_unlock("tech:" + _tech("racks", r), "test")
	check(LoadoutEditor.rack_slot(), "the F-15 has the rack slot")
	var ids := (ed._entries("rack") as Array).map(func(e): return e.id)
	check(r in ids and ids.size() == RACKS.find(r) + 2, "%s unlocked: offered (%s)" % [r, ids])
	ed._pick_rack(r)
	await get_tree().process_frame
	check(Pilots.sortie_livery().get("rack", "") == r, "%s picked, saved and flown" % r)
	check((ed.mech.style_state.get("racks_p", []) as Array).size() == 2, "%s drawn on both shoulders in the hangar" % r)


func _machines() -> void:
	var yes: Array = []
	var no: Array = []
	for st: String in MechModel.RIGS.keys() + TsfCustom.ids():
		(yes if PauldronRack.fits(TsfCustom.base_of(st), st if TsfCustom.has(st) else "") else no).append(st)
		if TsfCustom.has(st):
			var d = JSON.parse_string(FileAccess.get_file_as_string("res://xinba/tsf/%s/tsf.json" % st))
			if d is Dictionary:
				check((st in yes) == (not (d.get("pauldron_mounts", []) as Array).is_empty()), "%s takes a rack as his tsf.json says" % st)
	check("f15" in yes and "t94" in yes, "the F-15 and the Type 94 take a rack (his patches)")
	print("XBH racks fit %d: %s\nXBH racks don't fit: %s" % [yes.size(), yes, no])


func _sounds() -> void:
	var fx = load("res://scripts/rifle_fx.gd").new()
	add_child(fx)
	for who in [["Equipment.sound_takes (amws120, jf120 fire)", Equipment.sound_takes("slug120b")], ["RifleFx (the 120 mm's report)", fx._load("slug120b")]]:
		var s: Array = who[1].map(func(a): return "%s %.2f s" % [a.resource_path, a.get_length()])
		print("XBH sound %s: %s" % [who[0], s])
		check(who[1].size() == 3 and who[1].all(func(a): return a.resource_path.begins_with("res://xinba/audio/sfx/slug120b_") and absf(a.get_length() - 1.22) < 0.01), "%s plays his three takes" % who[0])
	var sfx = load("res://scripts/sfx.gd").new()
	add_child(sfx)
	check((sfx._takes("slug120b") as Array).all(func(a): return a.resource_path.begins_with("res://xinba/")), "Sfx plays his takes")
	for g: String in GUNS:
		var st := Equipment.gun_stats(g)
		for k in ["snd_fire", "snd_reload"]:
			if st.has(k):
				var tk := Equipment.sound_takes(st[k])
				print("XBH sound %s %s: %s, %d takes, %.2f s" % [g, k, st[k], tk.size(), tk[0].get_length() if not tk.is_empty() else -1.0])
				check(not tk.is_empty(), "%s %s loads" % [g, k])
	check(not Equipment.sound_takes("res://xinba/NDIV_Research/rail_trigger.wav").is_empty(), "the rail gun's silent trigger loads")
	var Side = load("res://scripts/xinba/research/CAWS.gd")
	var c = Side.new()
	c.spec = Side.item("caws")
	check(c._model() != null, "the CAWS has its model")
	c.free()
