extends Node
## A MOD'S OWN SETTINGS' check (scripts/mods.gd "--- a mod's own settings ---"): the example mod's two switches as they come (one on,
## one off) or as --mod-setting= puts them, what the game then reads, the MOD SETTINGS page's rows, the multiplayer key and the
## fingerprint; then settings that can't be used, and one whose files a mod may not carry. Prints MODSETTINGS PASS / FAIL. Run (headless):
##   godot --headless --audio-driver Dummy --path . res://tools/mod_settings_check.tscn -- --mods-dir=<repo>/mods_example --mods=example_settings
##   and with --mod-setting=example_settings/hard_rounds=off --mod-setting=example_settings/cheap_hats=on

const GUN := "res://data/equipment/guns/amws21.json"
const WARDROBE := "res://data/wardrobe.json"

const ModsDiff := preload("res://scripts/mods_diff.gd")

var fails: Array = []


func check(ok: bool, what: String) -> void:
	print("MODSETTINGS %s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		fails.append(what)


func _price(w: Variant) -> int:
	for it in w["items"]:
		if it["id"] == "hat_boonie":
			return int(it["price"])
	return -1


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var rounds := not "--mod-setting=example_settings/hard_rounds=off" in args
	var hats := "--mod-setting=example_settings/cheap_hats=on" in args
	var m: Dictionary = Mods.find_mod("example_settings")
	check(m.get("loaded", false) and m.settings.size() == 2, "the example is loaded with two settings: %s" % [m.get("settings")])
	var raw_gun = JSON.parse_string(FileAccess.get_file_as_string(GUN))
	var raw_w = JSON.parse_string(FileAccess.get_file_as_string(WARDROBE))
	check((Mods.read_json(GUN) != raw_gun) == rounds, "the gun's patch is %s" % ("in" if rounds else "out"))
	check(_price(Mods.read_json(WARDROBE)) == (5 if hats else _price(raw_w)) and _price(raw_w) > 5, "the hat costs %d" % _price(Mods.read_json(WARDROBE)))
	check(not Array(Mods.files_of(m)).any(func(f): return String(f).begins_with("options/")), "options/ isn't counted as files of its own: %s" % [Mods.files_of(m)])
	check((Mods.mp_key() != "") == rounds, "the multiplayer key goes by the switched-on data: '%s'" % Mods.mp_key())
	check((ModsDiff.fingerprint(m) != "") == rounds, "so does the fingerprint: '%s'" % ModsDiff.fingerprint(m))
	# --- the page ---
	var page := SettingsRows.ids(SettingsRows.page("mods"))
	check("# EXAMPLE: SETTINGS" in page and "mod:example_settings/hard_rounds" in page and "mod:example_settings/cheap_hats" in page, "the page lists them: %s" % [page])
	var r := SettingsRows.row("mod:example_settings/hard_rounds")
	check(r["label"] == "HARDER AMWS-21 ROUNDS" and String(r["value"].call()) == ("ON" if rounds else "OFF"), "its row: %s %s" % [r["label"], r["value"].call()])
	# --- settings that can't be used ---
	var bad := {"id": "bad", "settings": []}
	Mods._read_settings(bad, [{"id": "ok_one"}, {"id": "Bad Id"}, {"id": "ok_one"}, {"id": "half", "default": "yes"}, "words", {"name": "NO ID"}])
	check(bad.settings.size() == 1 and bad["set_bad"].size() == 5, "five bad ones left out, each with a reason: %s" % [bad["set_bad"]])
	Mods._read_settings(bad, "on")
	check(bad["set_bad"].size() == 1, "\"settings\" that isn't a list: %s" % [bad["set_bad"]])
	# --- files a mod may not carry, hidden in options/ ---
	var path := ProjectSettings.globalize_path(Crash.test_path("settings_bad.zip"))
	var zp := ZIPPacker.new()
	zp.open(path)
	zp.start_file("options/sneak/data/master_server.json")
	zp.write_file("{}".to_utf8_buffer())
	zp.close_file()
	zp.close()
	var sneak := {"id": "settings_bad", "zip": path, "settings": []}
	Mods._read_settings(sneak, [{"id": "sneak", "default": true}, {"id": "empty"}])
	Mods._mount_settings(sneak)
	var said: Array = Mods.problems.get("settings_bad", [])
	check(not sneak.has("set_zip") and not sneak.settings[0]["on"] and said.size() == 2, "network settings in options/ are refused, no files is said: %s" % [said])
	print("MODSETTINGS %s" % ("PASS" if fails.is_empty() else "FAIL: " + "; ".join(fails)))
	get_tree().quit()
