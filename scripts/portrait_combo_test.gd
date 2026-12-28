extends Control
## A portrait bust in a few looks (2026-11-02, the Developer: "show me one example first"): PilotPortrait.texture for
## each combination of skin, eyes and hair below, side by side; a shot into the path given (-- <png> <bust id>).

const POOL := [["g16", 3], ["g18", 2], ["g27", 3], ["g07", 3]]  # (the generated faces at their own pool skin)
const COMBOS := [[1, "#2c6ac0", "#3b2a22", "#ff7a1a"], [0, "#3a9a5a", "#c89a5a", "#2a8ad8"], [2, "#3a2a1a", "#1c1a1c", "#c8322e"], [3, "#8a4ac0", "#6e2a22", "#e8e8f0"]]


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var bust := args[1] if args.size() > 1 else "s4_fbob"
	var texs := []
	var cell := 384.0
	var cols := 4
	if bust == "all":  # (every set 4 hairstyle, each in another skin, eyes and trim: the real look path, set4_hair)
		cell = 240.0
		cols = 8
		var eyes := ["#3a2a1a", "#2c6ac0", "#3a9a5a", "#c0392b", "#e0a020", "#8a4ac0", "#808890"]
		var trims := ["#c8322e", "#2c6ac0", "#e0a020", "#3a9a5a", "#8a4ac0", "#e8e8f0", "#20a5b5", "#ff7a1a"]
		var k := 0
		for b in ["female", "male"]:
			for h in Set4Pilot.hairs(b == "male") + (Set4Pilot.SPECIAL_M if b == "male" else []):
				var look := {"body": b, "skin": k % 4, "eyes": eyes[k % eyes.size()], "suit": trims[k % trims.size()]}
				Set4Pilot.set_hair(look, Set4Pilot.hairs(b == "male").find(h))
				if h == "receding":
					look["set4_hair"] = h
				texs.append(PilotPortrait.texture(look, k % 3 == 2))
				k += 1
	elif bust == "layered":  # (the player's base + hair layers: each made style in four looks)
		cell = 240.0
		cols = 8
		var k := 0
		var list := [["female", "bob"], ["female", "ponytail"], ["male", "crewcut"]]
		var tones := [0, 1, 2, 3]
		if "--all-styles" in args:  # (every style, light and dark skin)
			list = []
			for h in Set4Pilot.HAIR_F:
				list.append(["female", h])
			for h in Set4Pilot.HAIR_M + Set4Pilot.SPECIAL_M:
				list.append(["male", h])
			tones = [0, 3]
		for c in list:
			for t in tones:
				var look := {"body": c[0], "skin": t, "eyes": ["#2c6ac0", "#3a9a5a", "#3a2a1a", "#8a4ac0"][t], "suit": ["#ff7a1a", "#2c6ac0", "#c8322e", "#e8e8f0"][t]}
				Set4Pilot.set_hair(look, Set4Pilot.hairs(c[0] == "male").find(c[1]))
				look["set4_hair"] = c[1]
				look["hair"] = ["#3b2a22", "#c89a5a", "#1c1a1c", "#6e2a22"][t]
				texs.append(PilotPortrait.texture(look))
				k += 1
	elif bust == "pool":
		for c in POOL:
			texs.append(PilotPortrait.texture({"portrait": c[0], "skin": c[1], "eyes": "#3a2a1a", "hair": "#1c1a1c", "suit": "#ff7a1a"}))
	elif bust == "gen":  # (the 36 generated faces, each in another skin, eyes, hair and trim)
		cell = 160.0
		cols = 12
		var eyes := ["#3a2a1a", "#2c6ac0", "#3a9a5a", "#c0392b", "#e0a020", "#8a4ac0", "#808890"]
		var hairs := ["#3b2a22", "#1c1a1c", "#6b4a32", "#c89a5a", "#6e2a22", "#7a4a2e", "#a0a0a8"]
		var trims := ["#c8322e", "#2c6ac0", "#e0a020", "#3a9a5a", "#8a4ac0", "#e8e8f0", "#20a5b5", "#ff7a1a"]
		for k in 36:
			var look := {"portrait": "g%02d" % k, "skin": k % 4, "eyes": eyes[k % eyes.size()], "hair": hairs[k % hairs.size()], "suit": trims[k % trims.size()]}
			texs.append(PilotPortrait.texture(look, k % 4 == 3))
	else:
		for c in COMBOS:
			var look := {"portrait": bust, "skin": c[0], "eyes": c[1], "hair": c[2], "suit": c[3], "body": "female"}
			texs.append(PilotPortrait.texture(look))
	for i in texs.size():
		var r := TextureRect.new()
		r.texture = texs[i]
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.position = Vector2((i % cols) * (cell + 8) + 8, (i / cols) * (cell + 8) + 8)
		r.size = Vector2(cell, cell)
		add_child(r)
	await get_tree().create_timer(1.5).timeout
	await RenderingServer.frame_post_draw
	if not args.is_empty():
		get_viewport().get_texture().get_image().save_png(args[0])
	get_tree().quit()
