extends Node
## Generated pilots (scripts/pilot_gen.gd): prints rosters for several seeds, checks generation is
## deterministic, and saves a contact sheet of a roster's portraits (recoloured, neutral + talking)
## and every face in the pool. With voice banks present it also assembles every bark category for a
## roster (subtitles + lengths) and writes a few sample WAVs next to the sheet.
## Usage: godot --path . --resolution 1280x720 res://tools/preview_pilotgen.tscn -- --pilotgen-test <out dir> [seed ...]
## (A scene, not -s: it needs the autoloads. --pilotgen-test puts Pilots on the test saves; the
## roster here lives in memory only.)

const CELL := 160

var out := "shots/pilotgen"
var seeds := [1, 42, 9001, 31337]
var frames := 0
var members: Array = []
var texs: Array = []
## --stress: the portraits asked for one pilot a frame while the main thread is loaded (30-70 ms a frame), as the game
## asks for them (the roster, the HUD): a read-back taken before its viewport was drawn shows here (the Developer
## 2026-11-20: "totally glitched, dont line up, wrong characters, stuff overlapping, pink pixels").
var stress := false


func _ready() -> void:
	var args := Array(OS.get_cmdline_user_args()).filter(func(a): return not String(a).begins_with("--"))
	if args.size() > 0:
		out = args[0]
	if args.size() > 1:
		seeds = []
		for a in args.slice(1):
			seeds.append(int(a))
	DirAccess.make_dir_recursive_absolute(out)
	PilotGen.run_test(seeds)
	# A 12-pilot roster from the first seed (as a base would recruit them over several losses).
	var taken := {"callsign": {}, "portrait": {}, "voice": {}}
	for k in 12:
		var p := PilotGen.generate(int(seeds[0]), k, taken)
		taken["callsign"][p["callsign"]] = true
		taken["portrait"][p["look"]["portrait"]] = true
		taken["voice"][p["voice"]] = true
		members.append(p)
	stress = "--stress" in OS.get_cmdline_user_args()
	if not stress:
		for m in members:
			texs.append([m, PilotPortrait.texture(m["look"]), PilotPortrait.texture(m["look"], true)])
	_calls()


## Every bark category of three pilots on one sortie, assembled (no radio: wing ZERO), printed; a few saved.
func _calls() -> void:
	PilotGen._slots = {1: members[0], 2: members[1], 3: members[2]}
	PilotGen.live = true
	var any := false
	for s in PilotGen._slots:
		if PilotGen.voice_ready(String(PilotGen._slots[s]["voice"])):
			any = true
	if not any:
		print("PILOTGEN (no voice banks for this roster yet: no calls assembled)")
		PilotGen.live = false
		return
	PilotRadio.dump_all()
	var n := 0
	for c in [["n_drinks", 1, 2], ["c_hit", 2, -1], ["c_fire", 3, 4], ["n_react_dead", 1, 3], ["c_grief", 2, 4], ["onme", 3, -1], ["kill", 1, -1], ["n_behind", 2, 1]]:
		var b := PilotRadio.build(int(c[1]), String(c[0]), int(c[2]))
		if b.is_empty():
			continue
		var path := out.path_join("call_%02d_%s_%s.wav" % [n, c[0], PilotGen._slots[int(c[1])]["callsign"].replace(" ", "_")])
		(b[0] as AudioStreamWAV).save_to_wav(path)
		print("PILOTGEN wrote %s: %s" % [path.get_file(), String(b[1]).replace("\n", "  |  ")])
		n += 1
	PilotGen.live = false


func _process(_dt: float) -> void:
	frames += 1
	if stress:
		OS.delay_msec(30 + (frames * 37) % 41)
		if texs.size() < members.size():
			var m: Dictionary = members[texs.size()]
			texs.append([m, PilotPortrait.texture(m["look"]), PilotPortrait.texture(m["look"], true)])
			return
		if frames < members.size() + 20:
			return
	if frames == 8 or (stress and frames == members.size() + 20):
		_sheet()
		get_tree().quit()


func _sheet() -> void:
	# roster: neutral + talking per pilot, captioned
	var cols := 6
	var rows := ceili(texs.size() * 2.0 / cols)
	var img := Image.create(cols * CELL, rows * (CELL + 18), false, Image.FORMAT_RGBA8)
	img.fill(Color(0.05, 0.06, 0.1))
	for i in texs.size():
		for f in 2:
			var k := i * 2 + f
			var t: Texture2D = texs[i][1 + f]
			var im := t.get_image() if t else null
			if im == null:
				continue
			im.convert(Image.FORMAT_RGBA8)
			im.resize(CELL, CELL, Image.INTERPOLATE_BILINEAR)
			img.blit_rect(im, Rect2i(0, 0, CELL, CELL), Vector2i((k % cols) * CELL, (k / cols) * (CELL + 18)))
	img.save_png(out.path_join("roster_portraits.png"))
	var f := FileAccess.open(out.path_join("roster.txt"), FileAccess.WRITE)
	for m in members:
		f.store_line(PilotGen.describe(m))
	print("PILOTGEN wrote %s" % out.path_join("roster_portraits.png"))
