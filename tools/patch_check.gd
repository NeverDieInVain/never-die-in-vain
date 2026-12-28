extends Node
## PATCH FILES' check (the 0.7.10 list's item 1, scripts/mods.gd "--- patch files ---", docs/MODDING.md "Patch files"): the example
## patch mod through the mod system (Mods.read_json, the equipment registry, the wardrobe), then two test mods mounted on top (one
## more patch on the same files and on another mod's own file, one of bad patches that must be skipped), and the multiplayer key.
## Network settings (Mods.NET_LOCKED): a patch on data/master_server.json or servers.json is skipped, a mod carrying either whole
## is refused by the mount check (Mods.scan), and the public list's address stays the game's.
## MOD COMPATIBILITY (the Developer 2026-12-21): the key goes by each patched file as read, so another load order that makes the
## same files makes the same key (and one that changes a file another); a research-only mod leaves the key alone; mod.json
## "requires" (Mods._requires, ordered()'s needs-first order, needs_missing).
## THE SAFETY CHECK's memory (the Developer 2026-12-21: "Fix it"): a zip swapped for one with the same name, size and date but a
## script in it is checked again and refused; one that hasn't changed is remembered.
## Test saves only. Prints PATCHTEST PASS / FAIL. Run (headless, ~10 s):
##   godot --headless --audio-driver Dummy --path . res://tools/patch_check.tscn -- --mods-dir=<repo>/mods_example --mods=example_equipment,example_patch
## Without --mods (any other argument, e.g. -- --patch-nomod): nothing is patched, read_json reads the game's files, the key is "".

const GUN := "res://data/equipment/guns/amws21.json"
const WARDROBE := "res://data/wardrobe.json"  # (looks only: in Mods.LOCAL_ONLY since f070ace61, so its patches count nowhere in the key)
const STATS := "res://data/tsf_stats/f4.json"  # (example_equipment patches its pauldron_mounts)
const CARBINE := "res://data/equipment/guns/t87_carbine.json"  # (example_equipment's own file: a patch goes on after a mod's whole file)

var fails: Array = []


func check(ok: bool, what: String) -> void:
	print("PATCHTEST %s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		fails.append(what)


func _raw(path: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _ids(w: Variant) -> Array:
	return (w["items"] as Array).map(func(it): return String(it["id"])) if w is Dictionary else []


func _item(w: Variant, id: String) -> Dictionary:
	for it in w["items"]:
		if String(it["id"]) == id:
			return it
	return {}


func _ready() -> void:
	if not "--mods=example_equipment,example_patch" in OS.get_cmdline_user_args():
		check(Mods.patches.is_empty(), "no mod: nothing patched")
		check(Mods.read_json(GUN) == _raw(GUN) and Mods.read_json("data/wardrobe.json") == _raw(WARDROBE), "no mod: read_json reads the game's own files")
		check(Mods.read_json("res://data/no_such_file.json") == null, "no mod: a missing file reads as null")
		check(Mods.mp_key() == "", "no mod: the multiplayer key is empty (\"%s\")" % Mods.mp_key())
		_end()
		return
	# --- the example, through the mod system ---
	var base_w = _raw(WARDROBE)
	check(Mods.patches.size() == 3 and Mods.patched(GUN) and Mods.patched("data/wardrobe.json") and Mods.patched("data/tsf_stats/f4.json"), "the examples' three patches found (example_equipment's f4 TSF STATS too): %s" % [Mods.patches.keys()])
	var g = Mods.read_json(GUN)
	check(g is Dictionary and float(g["stats"]["dmg"]) == 1.8, "the gun's damage patched: %s" % [g.get("stats") if g is Dictionary else g])
	check(g is Dictionary and g["name"] == "AMWS-21" and g["points"] == _raw(GUN)["points"], "the gun's other keys are the game's")
	check(float(Equipment.gun_stats("amws21").get("dmg", 0)) == 1.8, "the equipment registry reads it: %s" % [Equipment.gun_stats("amws21")])
	var w = Mods.read_json(WARDROBE)
	check(_ids(w).size() == _ids(base_w).size() + 1 and _ids(w)[-1] == "example_range_hat", "the hat added at the end of the list: %d items" % _ids(w).size())
	check(int(_item(w, "example_range_hat").get("price", 0)) == 90 and w["slots"] == base_w["slots"] and w["tiers"] == base_w["tiers"], "the hat's fields, the catalogue's other keys the game's")
	check(Cosmetics.item("example_range_hat").get("name", "") == "Range Hat" and Cosmetics.price("example_range_hat") == 90, "the wardrobe (COMMISSARY) has it")
	(g["stats"] as Dictionary)["dmg"] = 99.0
	check(float(Mods.read_json(GUN)["stats"]["dmg"]) == 1.8, "each caller gets its own copy")
	var k1 := Mods.mp_key()
	var saved: Dictionary = Mods.patches
	Mods.patches = {}
	Mods._mp_key = "?"
	var k0 := Mods.mp_key()
	Mods.patches = saved
	Mods._mp_key = "?"
	check(k1 != "" and k0 != k1 and Mods.mp_key() == k1, "a patch changes the multiplayer key: %s without, %s with" % [k0, k1])
	check(_line_files() == ["data/equipment/guns/amws21.json", "data/tsf_stats/f4.json"] and Mods.mp_names().contains("Example: Patch Files"),
		"the key's patch lines, the wardrobe's (looks only) left out: %s; the host lists %s" % [Mods.patch_lines(), Mods.mp_names()])
	# --- two more mods on top: one more patch on each file, and a mod of bad patches ---
	var dir := ProjectSettings.globalize_path(Crash.test_path("patchmods"))
	DirAccess.make_dir_recursive_absolute(dir)
	var b := _zip(dir.path_join("patch_test_b.zip"), "patch_test_b", {
		"data/equipment/guns/amws21.json": "{\"stats\": {\"rate\": 20}, \"about\": null}",
		"data/wardrobe.json": JSON.stringify({"items": {"__merge_by_id": [{"id": "example_range_hat", "price": 60},
			{"id": "hat_bucket", "__remove": true},
			{"id": "patch_test_cap", "name": "Test Cap", "slot": "head", "tier": "C", "price": 10, "desc": null, "model": "res://assets/wardrobe/hats/hat_boonie.glb"}]}}),
		"data/equipment/guns/t87_carbine.json": "{\"about\": \"Patched over a mod's own file\"}",
		"data/tsf_stats/f4.json": "{\"pauldron_mounts\": []}",
		"data/controls_card.json": "{\"patch_test\": true}",
	})
	var bad := _zip(dir.path_join("patch_test_bad.zip"), "patch_test_bad", {
		"data/equipment/guns/amws21.json": "{ \"stats\": {\"dmg\": 50",
		"data/wardrobe.json": "{\"slot_names\": {\"__merge_by_id\": [{\"id\": \"x\"}]}}",
		"data/pilot_ranks.json": "{\"classes\": {\"__merge_by_id\": [{\"name\": \"no id\"}]}}",
		"data/equipment/guns/t87s.json": "{\"points\": {\"__merge_by_id\": [], \"rake\": 1}}",
		"data/no_such_file.json": "{}",
		"data/notes.txt": "a note",
		"data/master_server.json": "{\"url\": \"https://patched.invalid\"}",
		"data/servers.json": "{\"servers\": [{\"host\": \"patched.invalid\"}]}",
	}, {"patches/patch_test_b/data/awards.json": "{\"awards\": null}"})
	for z: String in [b, bad]:
		check(ProjectSettings.load_resource_pack(z, true), "mounted %s" % z.get_file())
		var id := z.get_file().get_basename()
		Mods.active.append({"file": z, "zip": z, "id": id, "name": id, "version": "1.0", "ok": true, "loaded": true, "folder": false})
	Mods.reset_patches()
	var n := {}
	for t: String in Mods.patches:
		n[t.trim_prefix("res://data/")] = (Mods.patches[t] as Array).map(func(p): return p["mod"])
	check(n == {"equipment/guns/amws21.json": ["example_patch", "patch_test_b"], "wardrobe.json": ["example_patch", "patch_test_b", "patch_test_bad"],
		"equipment/guns/t87_carbine.json": ["patch_test_b"], "controls_card.json": ["patch_test_b"], "pilot_ranks.json": ["patch_test_bad"],
		"equipment/guns/t87s.json": ["patch_test_bad"], "tsf_stats/f4.json": ["example_equipment", "patch_test_b"]}, "patches in load order; not JSON, no such file, another mod's folder, a .txt left out: %s" % [n])
	g = Mods.read_json(GUN)
	check(float(g["stats"]["dmg"]) == 1.8 and float(g["stats"]["rate"]) == 20.0 and not (g as Dictionary).has("about") and g["name"] == "AMWS-21", "the second patch layered on the first (null removed a key): %s" % [g])
	w = Mods.read_json(WARDROBE)
	var hat := _item(w, "example_range_hat")
	check(int(hat.get("price", 0)) == 60 and hat.get("name", "") == "Range Hat", "a record merged by id: %s" % [hat])
	check(not _ids(w).has("hat_bucket") and _ids(w)[-1] == "patch_test_cap" and not _item(w, "patch_test_cap").has("desc"), "one removed, one added (its null key left out): %s" % [_ids(w)])
	check(w["slot_names"] == base_w["slot_names"] and _ids(w).size() == _ids(base_w).size() + 1, "the bad wardrobe patch skipped whole")
	check(Mods.read_json("res://data/pilot_ranks.json") == _raw("res://data/pilot_ranks.json"), "a record with no id: the patch skipped")
	check(Mods.read_json("res://data/equipment/guns/t87s.json") == _raw("res://data/equipment/guns/t87s.json"), "__merge_by_id with other keys / not on a list: skipped")
	var c = Mods.read_json(CARBINE)
	check(c is Dictionary and c["about"] == "Patched over a mod's own file" and float(c["stats"]["rate"]) == 24.0, "a patch on a mod's own whole file")
	var k2 := Mods.mp_key()
	check(k2 != "" and k2 != k1, "another patch, another key: %s" % k2)
	check(_line_files() == ["data/equipment/guns/amws21.json", "data/equipment/guns/t87_carbine.json", "data/equipment/guns/t87s.json", "data/pilot_ranks.json",
		"data/tsf_stats/f4.json"], "LOCAL_ONLY's files (controls_card, wardrobe) left out of the key, a line a patched file: %s" % [_line_files()])
	# --- MOD COMPATIBILITY: the load order, research trees, requires ---
	_order_key(GUN, true, k2, "amws21's two patches change different keys: the other order, the same key")
	_order_key(STATS, false, k2, "the F-4's two patches both set pauldron_mounts: the other order, another key")
	_order_key(WARDROBE, true, k2, "the wardrobe's patches set one hat's price each, but it's looks only: the other order, the same key")
	var research := _zip(dir.path_join("research_test.zip"), "research_test", {}, {"data/research/research_test.json": "{\"tree\": \"research_test\"}"})
	check(ProjectSettings.load_resource_pack(research, true), "mounted research_test.zip")
	Mods.active.append({"file": research, "zip": research, "id": "research_test", "name": "research_test", "version": "1.0", "ok": true, "loaded": true, "folder": false})
	Mods._mp_key = "?"
	check(Mods.mp_key() == k2 and not Mods.mp_names().contains("research_test"), "a research-only mod leaves the key alone: %s" % Mods.mp_key())
	Mods.active.pop_back()
	check(not Mods._keyed("data/research/x.json") and Mods._keyed("data/research.json") and Mods._keyed("data/equipment/guns/x.json") and not Mods._keyed("data/controls_card.json") \
		and not Mods._keyed("data/wardrobe.json"), "the key's files: research/ and LOCAL_ONLY out, the rest in")
	_requires_check()
	_picture_check(dir, k2)
	# --- network settings: no mod changes where the game connects ---
	check(not Mods.patched("data/master_server.json") and not Mods.patched("data/servers.json"), "patches on master_server.json / servers.json skipped")
	check(Mods.read_json("res://data/master_server.json") == _raw("res://data/master_server.json"), "master_server.json reads as the game's")
	var whole := _zip(dir.path_join("net_test_whole.zip"), "net_test_whole", {}, {"data/master_server.json": "{\"url\": \"https://whole.invalid\"}"})
	var cased := _zip(dir.path_join("net_test_cased.zip"), "net_test_cased", {}, {"Data/Servers.json": "{\"servers\": []}"})
	check(Mods.scan(whole).contains(Mods.NET_LOCKED_WHY) and Mods.scan(cased).contains(Mods.NET_LOCKED_WHY), "a mod carrying either whole is refused: %s | %s" % [Mods.scan(whole), Mods.scan(cased)])
	check(Mods.scan(b) == "", "a mod of patches passes the check")
	_swap_check(dir.path_join("swap_test.zip"))
	var was: bool = Crash.testing
	Crash.testing = false  # (master_url reads the file only outside tests)
	var url := Hosting.master_url()
	Crash.testing = was
	check(url != "" and url == String(_raw("res://data/master_server.json")["url"]).strip_edges().trim_suffix("/"), "the public list's address is the game's: %s" % url)
	_end()


## A mission's picture on the board (the Developer 2026-12-22: "allow mission image json replacement option for mods"): a patch on
## "board_art" with a new plain picture at a path the game hasn't got shows it and leaves the key alone; a junk file shows none;
## a patch that also changes the mission changes the key.
func _picture_check(dir: String, k: String) -> void:
	const SEA := "res://data/missions/seawall.json"
	var img := Image.create(12, 8, false, Image.FORMAT_RGB8)
	var z := _zip(dir.path_join("picture_test.zip"), "picture_test", {"data/missions/seawall.json": "{\"board_art\": \"res://mod_assets/picture_test/sea.png\"}"},
		{"mod_assets/picture_test/junk.png": "not a picture"})
	var zp := ZIPPacker.new()
	zp.open(z, ZIPPacker.APPEND_ADDINZIP)
	zp.start_file("mod_assets/picture_test/sea.png")
	zp.write_file(img.save_png_to_buffer())
	zp.close_file()
	zp.close()
	check(Mods.scan(z) == "" and ProjectSettings.load_resource_pack(z, true), "mounted picture_test.zip")
	Mods.active.append({"file": z, "zip": z, "id": "picture_test", "name": "picture_test", "version": "1.0", "ok": true, "loaded": true, "folder": false})
	Mods.reset_patches()
	var m := MissionBoard.load_mission("seawall")
	var pic := Mods.picture(String(m["board_art"]))
	check(pic != null and pic.get_size() == Vector2(12, 8), "the mission shows the mod's new picture: %s" % [pic])
	check(Mods.picture("res://mod_assets/picture_test/junk.png") == null and Mods.picture("res://no/such.png") == null and Mods.picture("user://x.png") == null, "junk, no file, outside res://: no picture")
	check(Mods.picture(String(_raw(SEA)["board_art"])) != null, "the game's own picture still loads")
	check(Mods.mp_key() == k, "a picture-only patch leaves the multiplayer key alone: %s" % Mods.mp_key())
	(Mods.patches[SEA] as Array)[0]["data"] = {"board_art": "res://x.png", "order": 1}
	Mods._merged.clear()
	Mods._mp_key = "?"
	check(Mods.mp_key() != k, "one that changes the mission too changes it")
	Mods.active.pop_back()
	Mods.reset_patches()


## The files the key's patch lines name, in their order.
func _line_files() -> Array:
	return Array(Mods.patch_lines()).map(func(l: String): return l.trim_prefix("patch ").get_slice(":", 0))


## One file's patches laid on in the other order: the key the same as k (same) or not; then put back.
func _order_key(path: String, same: bool, k: String, what: String) -> void:
	var list: Array = Mods.patches[path]
	list.reverse()
	Mods._merged.clear()
	Mods._mp_key = "?"
	var k3 := Mods.mp_key()
	list.reverse()
	Mods._merged.clear()
	Mods._mp_key = "?"
	check((k3 == k) == same and Mods.mp_key() == k, "%s: %s, %s" % [what, k, k3])


## mod.json "requires" on made-up mods (Mods.found swapped for them, then put back): the list read, needs first in the load
## order, a loop of needs left as listed, and what's missing named.
func _requires_check() -> void:
	check(Mods._requires(["Req_B", "req_b", "bad id!", "own", 3], "own") == ["req_b", "3"] and Mods._requires("req_b", "x") == ["req_b"] \
		and Mods._requires({"a": 1}, "x") == [], "requires read: ids, lower case, each once, not its own, a word works")
	var keep := Mods.found
	var fake: Array[Dictionary] = [
		{"file": "a", "id": "req_a", "name": "A", "ok": true, "requires": ["req_b"]},
		{"file": "b", "id": "req_b", "name": "B", "ok": true, "requires": []},
		{"file": "c", "id": "req_c", "name": "C", "ok": true, "requires": ["req_none", "req_d"]},
		{"file": "d", "id": "req_d", "name": "D", "ok": false, "status": "SKIPPED: made for game version 0.5", "requires": []},
		{"file": "e", "id": "req_e", "name": "E", "ok": true, "requires": ["req_f"]},
		{"file": "f", "id": "req_f", "name": "F", "ok": true, "requires": ["req_e"]},
	]
	Mods.found = fake
	var ids := Mods.ordered(["req_a", "req_b", "req_c", "req_d", "req_e", "req_f"]).map(func(m): return m.id)
	check(ids == ["req_b", "req_a", "req_d", "req_c", "req_f", "req_e"], "needs load first (B above A, D above C), a loop as far as it goes: %s" % [ids])
	var all := ["req_a", "req_b", "req_c", "req_e", "req_f"]
	check(Mods.needs_missing(fake[0], ["req_a"], ["req_a"]) == PackedStringArray(["B (not ticked)"]) and Mods.needs_missing(fake[0], all, all).is_empty(),
		"B not ticked: named; ticked: nothing missing")
	var miss := Mods.needs_missing(fake[2], all, all)
	check(miss.size() == 2 and miss[0].contains("not in the mods folder") and miss[1] == "D (made for game version 0.5)", "a mod not found, one skipped: %s" % [miss])
	check(Mods.needs_missing(fake[4], all, ["req_e"]) == PackedStringArray(["F (didn't load before it)"]), "a loop: the later one's need didn't load first")
	Mods.found = keep


## A zip that passed, swapped for one of the same name, size and date with a script in it (names of one length, the same bytes
## in both; written again till the two dates fall in one second): refused. Unchanged: its result comes from the memory.
func _swap_check(path: String) -> void:
	var body := "extends Node\n"
	var same := false
	var first := ""
	for i in 10:
		_zip(path, "swap_test", {}, {"assets/swap_test/x.txt": body})
		var was := [FileAccess.get_size(path), FileAccess.get_modified_time(path)]
		first = Mods.scan(path)
		_zip(path, "swap_test", {}, {"assets/swap_test/xx.gd": body})
		if was == [FileAccess.get_size(path), FileAccess.get_modified_time(path)]:
			same = true
			break
	check(same and first == "", "swap test: a clean zip passed, then one of the same name, size and date in its place")
	var why := Mods.scan(path)
	check(why.contains("carries code"), "the swapped zip is checked again and refused: '%s'" % why)
	var cf := ConfigFile.new()
	var file := Mods.CHECKED.replace(".cfg", "_test.cfg")
	cf.load(file)
	cf.set_value(path.md5_text(), "result", "from memory")
	cf.save(file)
	check(Mods.scan(path) == "from memory", "an unchanged zip isn't checked twice")
	cf.erase_section(path.md5_text())
	cf.save(file)


## A test mod: mod.json and patches/<id>/<rel> for each of files, plus others at their own paths.
func _zip(path: String, id: String, files: Dictionary, others := {}) -> String:
	var zp := ZIPPacker.new()
	zp.open(path)
	var all := {"mod.json": JSON.stringify({"id": id, "name": id, "version": "1.0", "game_version": "0.7"})}
	for rel: String in files:
		all["patches/%s/%s" % [id, rel]] = files[rel]
	all.merge(others)
	for f: String in all:
		zp.start_file(f)
		zp.write_file(String(all[f]).to_utf8_buffer())
		zp.close_file()
	zp.close()
	return path


func _end() -> void:
	print("PATCHTEST %s" % ("PASS" if fails.is_empty() else "FAIL: " + "; ".join(fails)))
	get_tree().quit()
