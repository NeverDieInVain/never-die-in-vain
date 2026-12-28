extends RefCounted
## The test mission for tools/own_radio: KITAYAMA empty, own speakers, an own CP, sounds from OUT/files.

const Own := preload("res://scripts/custom_missions/own_radio.gd")


static func build(dir: String, own_cp := true) -> Dictionary:
	var d := {"format": "ndiv.variant.1", "title": "OWN RADIO TEST", "base": "open_kitayama", "zone": "kitayama", "grade": "B", "seed": 1, "sounds": {}, "changes": {"events": [],
		"radio": {"speakers": {"kaji": {"name": "LT. KAJI", "role": "cp", "face": "cp_fleet"}, "mori": {"name": "SGT. MORI", "role": "officer", "face": ""}}, "cp_lines": {}}}}
	var ids := {}
	for f in ["tone16.wav", "tone.mp3", "game.mp3", "vbr.mp3"]:
		var r: Dictionary = Own.import_file(dir + "/files/" + f)
		d["sounds"][r["id"]] = {"name": r["name"], "s": r["s"], "data": r["data"]}
		ids[f] = "own:" + String(r["id"])
	if own_cp:
		d["changes"]["radio"]["cp"] = "kaji"
		d["changes"]["radio"]["cp_lines"]["cp_op_hold_position"] = ids["vbr.mp3"].substr(4)
	var acts := [["packsay", "CP", "One. A WAV, from CP.", ids["tone16.wav"]], ["packsay", "@mori", "Two. An MP3, from an officer of the maker's.", ids["tone.mp3"]],
		["packsay", "@mori", "Three. Words alone."], ["packsay", "@civ_woman", "Four. There are still people on the bridge! Please, send somebody.", ids["game.mp3"]],
		["say", "cp_op_hold_position"], ["say", "cp_op_success_held"]]
	for k in Own.READY:
		acts.append(["packsay", "@" + k, "This is %s." % k])
	for i in acts.size():
		d["changes"]["events"].append({"id": "e%d" % i, "when": {"t": 4 + i * 6}, "do": [acts[i]]})
	return d


## For someone who joins later: the WAV and the MP3 by turns, every 10 s.
static func late(dir: String) -> Dictionary:
	var d := build(dir)
	var all: Array = d["changes"]["events"]
	d["changes"]["events"] = range(40).map(func(i): return {"id": "l%d" % i, "when": {"t": 5 + i * 10}, "do": [["packsay", "@mori", "Late %d." % i, all[i % 2]["do"][0][3]]]})
	return d
