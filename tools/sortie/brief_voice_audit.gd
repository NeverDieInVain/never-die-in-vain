extends RefCounted
## Is every briefing read by the one who's giving it? (The Developer 2026-12-12: "kuzes voice is apparenetly female (kurenais)":
## CULLING OPERATION: THE LINE took LASERJAGD: HORDE's briefing from its base, Capt. Kurenai's recordings, with Col. Kuze at the
## lectern.) Every mission, a sortie on each of its zones at each of its grades: each step's line has to be its briefer's
## (data/briefing_lines.json "speaker": none is Capt. Kurenai).
##   godot --headless --audio-driver Dummy --path . -- --brief-voice-audit  (main.gd)   BRIEF VOICE AUDIT: PASS / FAIL

const WHO := {"": "kurenai", "HQ": "hq", "S1": "s1"}  # a line's speaker -> the portrait of who says it


static func run() -> void:
	var who := {}
	for l in JSON.parse_string(FileAccess.get_file_as_string("res://data/briefing_lines.json"))["lines"]:
		who[String(l["id"])] = String(WHO.get(String(l.get("speaker", "")), "?"))
	var bad := {}
	var silent := {}
	var n := 0
	for f in DirAccess.get_files_at("res://data/missions"):
		if not f.ends_with(".json"):
			continue
		var m: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/missions/" + f))
		var id := f.get_basename()
		if not m.has("sortie"):
			n += _check(id, m, who, bad, silent)
			continue
		var gr := SortieGen.definition(String(m["sortie"])).get("grades", {}) as Dictionary
		var letters: Array = (gr.get("order", []) as Array).filter(func(g): return gr.get(g) is Dictionary and bool((gr[g] as Dictionary).get("allowed", true)))
		if letters.is_empty():
			letters = [""]
		for z in m.get("zones", {"": 1}):
			for g in letters:
				for s in 2:
					n += _check(id, SortieGen.compile(m, SortieGen.roll(m, 4201 + s, {"zone": z} if String(z) != "" else {}, String(g))), who, bad, silent)
	for k in silent:
		print("BRIEF VOICE not recorded (subtitle only): %s: %s" % [k, ", ".join(PackedStringArray((silent[k] as Dictionary).keys()))])
	for k in bad:
		print("BRIEF VOICE WRONG %s" % k)
	print("BRIEF VOICE AUDIT: %s  (%d briefings, %d wrong)" % ["PASS" if bad.is_empty() and n > 0 else "FAIL", n, bad.size()])


static func _check(id: String, m: Dictionary, who: Dictionary, bad: Dictionary, silent: Dictionary) -> int:
	if (m.get("briefing", []) as Array).is_empty():
		return 0
	for st in m["briefing"]:
		var ln := String(st.get("line", ""))
		if ln == "":
			continue
		var by := String((st.get("briefer", m.get("briefer", {})) as Dictionary).get("portrait", "kurenai"))
		if String(who.get(ln, "no such line")) != by:
			bad["%s: %s is %s's, the briefer is %s" % [id, ln, who.get(ln, "no such line"), by]] = true
		elif not ResourceLoader.exists("res://audio/briefing/%s.wav" % ln):
			if not silent.has(id):
				silent[id] = {}
			silent[id][ln] = true
	return 1
