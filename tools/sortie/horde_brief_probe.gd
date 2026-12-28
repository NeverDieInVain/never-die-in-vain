extends RefCounted
## Compile one LASERJAGD: HORDE roll and print what its briefing map has to draw from: every formation (group, nest,
## centre, half-size, count, Laser-class, asleep / late) and every briefing step (line, title, elements). For
## authoring the HORDE briefing (the Developer 2026-12-01).
##   godot --headless --audio-driver Dummy --path . -- --horde-brief-probe [--zone=coast] [--seed=N] [--grade=B]  (main.gd)


static func run() -> void:
	var zone := "kitayama"
	var seed := 4201
	var grade := "B"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--zone="):
			zone = a.substr(7)
		elif a.begins_with("--seed="):
			seed = int(a.substr(7))
		elif a.begins_with("--grade="):
			grade = a.substr(8)
	var tpl = JSON.parse_string(FileAccess.get_file_as_string("res://data/missions/hunt_laser_horde.json"))
	var r := SortieGen.roll(tpl, seed, {"zone": zone}, grade)
	var cm := SortieGen.compile(tpl, r)
	print("HORDE PROBE zone=%s seed=%d grade=%s picks=%s intel=%s" % [zone, seed, grade, JSON.stringify(r.get("picks", {})), r.get("intel", "")])
	var i := 0
	for f in cm.get("formations", []):
		var c := Vector2(float(f.get("wx", f.get("x", 0.0))), float(f.get("z", 0.0)))
		print("FORM %d group=%s nest=%s c=(%d,%d) r=(%d,%d) n=%d lasers=%d asleep=%s late=%s keys=%s" % [i, f.get("group", ""), f.get("nest", "-"),
			c.x, c.y, float(f.get("rx", 0)), float(f.get("rz", 0)), int(f.get("count", 0)), int(f.get("lasers", 0)), f.get("asleep", false), f.get("late", "-"),
			",".join(PackedStringArray((f as Dictionary).keys()))])
		i += 1
	for st in cm.get("briefing", []):
		print("STEP line=%s title=%s do=%s" % [st.get("line", ""), st.get("title", ""), JSON.stringify(st.get("do", [])).left(300)])
	print("ALLIES ", JSON.stringify(cm.get("allies", [])).left(1500))
	print("BRIEFER ", JSON.stringify(cm.get("briefer", {})), " PARAMS ", JSON.stringify(cm.get("params", [])))
	# Kurenai's newcomer welcome (PilotGen.welcome_steps): two made-up recruits, one a transferred flight lead.
	var news := [{"id": "t1", "callsign": "DOGE", "ja": "ドージ", "rank": "2ND LT.", "k": 1, "look": {}},
		{"id": "t2", "callsign": "TOMBSTONE", "ja": "トゥームストーン", "rank": "CAPT.", "k": 2, "look": {}, "transfer": {"lead": true, "from": "Shiden Flight"}}]
	for w in PilotGen.welcome_steps(news):
		var miss := (w.get("clips", []) as Array).filter(func(c): return not ResourceLoader.exists(String(c)))
		var secs := 0.0
		for c in w.get("clips", []):
			if ResourceLoader.exists(String(c)):
				secs += (load(String(c)) as AudioStream).get_length()
		print("WELCOME clips %s  missing %s  voice %.1f s" % [JSON.stringify(w.get("clips", [])), JSON.stringify(miss), secs])
		print("WELCOME ja ", w.get("ja", ""))
		print("WELCOME en ", w.get("en", ""))
