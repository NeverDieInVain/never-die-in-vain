extends SceneTree
## THE FINISHED PORTRAITS (2026-12-25: assets/portraits/pilot/nd001.., scripts/pilot_gen.gd, scripts/pilot_portrait.gd): every
## face has its pictures, recruits match theirs, an older save's crew get one once, the player's pilot never does.
##   Godot --headless --path . -s tools/pilot_bank_test.gd -- bank [saves=<folder of COPIES of server.json files>]
##   ... -- bank oldmod --mods-dir=<dir> --mods=<id>   with a mod that has its own pictures g05, shigure and kurenai and patches
##                                                      g12's skin to 3 in data/pilot_pool.json, as one made for 0.7.11
var bad := 0
var n := 0
const PERSON := ["portrait", "hair_style", "set4_hair", "hair_tint", "hair", "eyes", "skin", "who"]  # (what of a look a new face changes)


func _initialize():
	_run.call_deferred()


func _ok(good: bool, what: String) -> void:
	n += 1
	if not good:
		bad += 1
		print("PILOT BANK FAIL: ", what)


func _run():
	var args := OS.get_cmdline_user_args()
	var pilots = root.get_node("Pilots")
	pilots._testing = true
	var gen = load("res://scripts/pilot_gen.gd")
	var art = load("res://scripts/pilot_portrait.gd")
	var bank: Dictionary = gen.pool()["portraits"]
	if "oldmod" in args:
		_old_mod(gen, art, bank)
	else:
		_faces(gen, art, bank)
	for a in args:
		if a.begins_with("saves="):
			for f in DirAccess.get_files_at(a.get_slice("=", 1)):
				_save(a.get_slice("=", 1).path_join(f), gen, art, bank, pilots)
	print("PILOT BANK %s: %d checks, %d bad" % ["PASS" if bad == 0 else "FAIL", n, bad])
	quit(0 if bad == 0 else 1)


func _faces(gen, art, bank: Dictionary) -> void:
	for id in bank:
		for s in ["", "_talk", "_casual", "_casual_talk"]:
			_ok(ResourceLoader.exists(art.DIR + id + s + ".png"), "%s%s is there" % [id, s])
	var used := {}
	var heads := {}
	for k in 1500:
		var m: Dictionary = gen.generate(1709, k, {"portrait": used})
		var lk: Dictionary = m["look"]
		if lk["head"] != "human":
			heads[lk["head"]] = true
			_ok(art.texture(lk) != null, "a %s head's picture" % lk["head"])
			continue
		var pd: Dictionary = bank.get(lk["portrait"], {})
		used[lk["portrait"]] = true
		for f in ["body", "set4_hair", "hair", "eyes", "skin", "hair_style"]:
			_ok(pd.has(f) and lk[f] == pd[f], "%s: %s" % [lk["portrait"], f])
		_ok(gen.voice_def(m["voice"])["gender"] == pd.get("body") and m["origin"] == pd.get("origin"), "%s: voice and name" % lk["portrait"])
	_ok(used.size() == bank.size(), "every face drawn (%d of %d)" % [used.size(), bank.size()])
	_ok(not heads.has("frog") and not heads.has("doge"), "Dog and Frog are the players' only")
	print("PILOT BANK recruits: %d faces, heads %s" % [used.size(), heads.keys()])
	# what isn't there, and who isn't the bank's
	_ok(art.paired_path("nd999") == "" and art.paired_path("../x") == "" and art.paired_path("") == "", "no such face")
	_ok(art.layer_id({"portrait": "nd999", "body": "male"}) != "" and art.texture({"portrait": "nd999", "body": "male"}) != null, "a missing face falls back")
	for id in gen.OLD_FACES:
		_ok(art.layer_id({"portrait": id}) == id and art.paired_path(id) == "", "%s still drawn as it was" % id)
	for h in ["frog", "doge"]:
		_ok(art.MOODS[h].has(art.layer_id({"head": h, "suit": "#123456"})), "%s's face" % h)
	var t = art.texture({"portrait": "nd001"}, true)
	_ok(t != null and t == art.texture({"portrait": "nd001"}, true), "a finished picture is held, not loaded at every ask")
	_ok(art.texture({"portrait": "nd001"}, false, true).resource_path.ends_with("nd001_casual.png"), "casual")


## A save from before: everything but the face as it was, once, and the same after a restart.
func _save(path: String, gen, art, bank: Dictionary, pilots) -> void:
	var before = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not before is Dictionary or not before.has(gen.KEY):
		return
	pilots.me = {"id": "bank-test", "callsign": "KESTREL", "look": {"body": "male", "portrait": "g05", "hair": "#112233", "hair_style": 2}}
	var mine := JSON.stringify(pilots.me)
	pilots.server = before.duplicate(true)
	# (a candidate of before too)
	var c: Dictionary = gen.generate(77, 3, {})
	c["look"]["portrait"] = "g14" if c["look"]["body"] == "male" else "g09"
	for k in ["set4_hair", "hair_tint"]:
		c["look"].erase(k)
	(pilots.server[gen.KEY].get_or_add("cands", []) as Array).append(c)
	var was: Dictionary = pilots.server[gen.KEY].duplicate(true)
	gen.ensure()
	var seen := {}
	var moved := []
	var now: Dictionary = pilots.server[gen.KEY]
	for m in now["members"] + now["cands"]:
		if m.has("zero"):
			continue
		var pt := String(m["look"].get("portrait", ""))
		_ok(not seen.has(pt), "%s: nobody shares %s" % [path.get_file(), pt])
		seen[pt] = true
		var o := {}
		for x in was["members"] + was.get("cands", []):
			if x["id"] == m["id"]:
				o = x
		if o.is_empty():
			continue  # (a new recruit topping the roster up)
		_ok(bank.has(pt) and bank[pt]["body"] == o["look"]["body"], "%s %s: a new face of the same body (%s)" % [path.get_file(), m["id"], pt])
		for k in o:
			_ok(k == "look" or k in ["flight", "class", "class_done"] or JSON.stringify(o[k]) == JSON.stringify(m.get(k)), "%s %s keeps %s" % [path.get_file(), m["id"], k])
		for k in o["look"]:
			_ok(k in PERSON or JSON.stringify(o["look"][k]) == JSON.stringify(m["look"].get(k)), "%s %s keeps its look's %s" % [path.get_file(), m["id"], k])
		moved.append("%s %s>%s (skin %s>%s, %s>%s)" % [m["callsign"], o["look"].get("portrait"), pt, o["look"].get("skin"), m["look"]["skin"], o["look"].get("hair"), m["look"]["hair"]])
	_ok(JSON.stringify(now["fallen"]) == JSON.stringify(was["fallen"]), "%s: the fallen as they were" % path.get_file())
	for k in before:
		if k != gen.KEY:
			_ok(JSON.stringify(before[k]) == JSON.stringify(pilots.server[k]), "%s: %s as it was" % [path.get_file(), k])
	_ok(JSON.stringify(pilots.me) == mine, "the player's own pilot isn't touched")
	# saved, and a restart
	_ok(pilots.SERVER_FILE != "user://server.json", "a test's own save file (%s)" % pilots.SERVER_FILE)
	var once := JSON.stringify(JSON.parse_string(JSON.stringify(now["members"].map(func(m): return m["look"]))))
	pilots.server = JSON.parse_string(FileAccess.get_file_as_string(pilots.SERVER_FILE))
	gen.ensure()
	_ok(JSON.stringify(pilots.server[gen.KEY]["members"].map(func(m): return m["look"])) == once, "%s: the same faces after a restart" % path.get_file())
	print("PILOT BANK %s: %s" % [path.get_file(), "; ".join(moved)])


func _old_mod(gen, art, bank: Dictionary) -> void:
	_ok(bank.has("g05") and bank["g05"]["skin"] == 2 and bank["g05"]["body"] == "female", "a face the mod has a picture of stays in the pool")
	_ok(bank.has("g12") and int(bank["g12"]["skin"]) == 3 and bank["g12"]["body"] == "male" and bank["g12"]["origin"] == "jp", "a patch on an old entry is laid on it")
	_ok(not bank.has("g07") and not bank.has("nd001"), "the other old faces out; one the mod takes out is out")
	var crew := []
	for f in ["g05", "g12", "g07"]:
		crew.append({"id": f, "look": {"body": gen.OLD_FACES[f][0], "portrait": f, "hair": "#112233", "skin": 1}})
	gen._upgrade_portraits(crew)
	_ok(crew[0]["look"]["portrait"] == "g05" and crew[1]["look"]["portrait"] == "g12", "the pilots who wear those keep them")
	_ok(String(crew[2]["look"]["portrait"]).begins_with("nd"), "another gets a new face")
	var seen := {}
	for k in 900:
		seen[gen.generate(5, k, {"portrait": seen})["look"]["portrait"]] = true
	_ok(seen.has("g05") and seen.has("g12"), "recruits can still have them")
	var P := "res://assets/portraits/"
	_ok(not art.variant(P + "shigure", "_talk") and not art.variant(P + "shigure", "_casual"), "the mod's Shigure isn't swapped for the game's as she speaks or changes")
	_ok(not art.variant(P + "kurenai", "_talk") and art.variant(P + "yashiro", "_talk"), "nor Kurenai; one it leaves alone has both")
	var hud = load("res://scripts/hud.gd").new()
	_ok(hud._portrait("shigure") != null and hud._portrait("shigure_talk") == null, "the radio the same")
	hud.free()
	root.get_node("Pilots").me = {"id": "bank-test", "callsign": "KESTREL", "look": {}}
	for id in ["shirasagi", "kurenai"]:
		var cc = load("res://scripts/char_chat.gd").new()
		root.add_child(cc)
		cc.open(id, "[happy] Hello.", {"where": "the hangar", "base_outfit": "casual"})
		var file: String = cc._npc_tex.resource_path if cc._npc_tex.resource_path != "" else "a plain picture"
		_ok(("_casual" in file) == (id == "shirasagi"), "%s in the chat: %s" % [id, file])
		cc.free()
