extends SceneTree
## Lobby sprite lineup: renders pilots through the SAME pipeline as ChibiSprite (its sprite size, camera/light/env
## rig via ChibiSprite.add_rig, the pixel heads, nearest filter, the 1-px outline of sprite_outline.gdshader),
## side by side at native size. Saves <out>_1x.png (1:1 pixels) and <out>.png (the same upscaled 4x).
## Rows: women (every hair style, colours, skin tones, eyes) / men / woman vs man body from the front, 3/4
## and side + the captain / the meme heads / animation frames (walk, run, sit, talk, use terminal, blink...).
## Usage: godot --path . --resolution 1280x720 -s tools/preview_chibi.gd -- shots/chibi_sprites.png [outfits]
## "outfits": the outfit sheet instead (scripts/chibi_outfits.gd): the old suit / each outfit on the same heads, turnarounds, walk.
## "trial": the refine trial (Chibi look["refine"]): one hardsuit pilot, as now (top) and refined (bottom), in the same poses.

const UP := 4
const COLS := 8
const FLOOR := Color("#565a63")
const OUTLINE := Color(0.07, 0.06, 0.09)
const CAPTAIN := {"head": "human", "hair_style": 2, "hair": "#2e2240", "skin": 0, "eyes": "#8a4bd0",
	"suit": "#c0392b", "officer": true}
const SHEET := {"hair_style": 4, "hair": "#4a2e24", "skin": 1, "eyes": "#5a3a22", "suit": "#c8322e"}  # the style sheet's pilot
const MAN_A := {"body": "male", "hair_style": 0, "hair": "#1c1a24", "skin": 1, "eyes": "#2a5fd0", "suit": "#3a6fe0"}
const MAN_B := {"body": "male", "hair_style": 4, "hair": "#c99a5b", "skin": 2, "eyes": "#2e9a52", "suit": "#e07a2a"}

var frames := 0
var out := "shots/chibi_sprites.png"
var cells: Array = []  # [{vp, chibi, at, act}]
var px := Vector2i.ZERO
var feet := 0.1  # (ChibiSprite.FEET; the trial has extra rows on top for the taller body)
var n_rows := 5


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	var Ch: GDScript = load("res://scripts/chibi.gd")
	var Spr: GDScript = load("res://scripts/chibi_sprite.gd")
	px = Spr.sprite_size(Vector2i(80, 104))  # what the lounge asks for
	print("sprite size: ", px)
	var F := PI  # facing the viewer
	# [look, yaw, move, sitting, (action)]
	if "trial" in args:
		px.y += 16
		feet = 0.1 * (px.y - 16) / px.y
	var rows := _trial_rows(F) if "trial" in args else _outfit_rows(F) if "outfits" in args else [[  # women: every hair style, hair colours, skin tones, eye colours
		[SHEET, F, 0.0, false],
		[{"hair_style": 0, "hair": "#e88aa8", "skin": 0, "eyes": "#2c6ac0", "suit": "#e05a9a"}, F, 0.0, false],
		[{"hair_style": 1, "hair": "#e8e6f0", "skin": 0, "eyes": "#c0392b", "suit": "#2c6ac0"}, F, 0.0, false],
		[{"hair_style": 2, "hair": "#b8332e", "skin": 2, "eyes": "#2e9a52", "suit": "#e0b52a"}, F, 0.0, false],
		[{"hair_style": 3, "hair": "#2a3a8c", "skin": 3, "eyes": "#e0a020", "suit": "#20a0a0"}, F, 0.0, false],
		[{"hair_style": 1, "hair": "#c99a5b", "skin": 1, "eyes": "#20a5b5", "suit": "#8a52d0"}, F, 0.0, false],
		[{"hair_style": 3, "hair": "#e58fb4", "skin": 1, "eyes": "#d04a8a", "suit": "#e05a9a"}, F, 0.0, false],
		[{"hair_style": 0, "hair": "#2e6b5a", "skin": 2, "eyes": "#c9862a", "suit": "#5aa03a"}, F, 0.0, false],
	], [  # men: every hair style
		[MAN_A, F, 0.0, false],
		[{"body": "male", "hair_style": 1, "hair": "#5a3a22", "skin": 3, "eyes": "#808890", "suit": "#3a9a5a"}, F, 0.0, false],
		[{"body": "male", "hair_style": 2, "hair": "#b8332e", "skin": 0, "eyes": "#2e9a52", "suit": "#c8322e"}, F, 0.0, false],
		[{"body": "male", "hair_style": 3, "hair": "#e8d9a8", "skin": 1, "eyes": "#8a4bc9", "suit": "#e0b52a"}, F, 0.0, false],
		[MAN_B, F, 0.0, false],
		[{"body": "male", "hair_style": 0, "hair": "#c9ccd6", "skin": 2, "eyes": "#c22a2a", "suit": "#d8dce6"}, F, 0.0, false],
		[{"body": "male", "hair_style": 0, "hair": "#6b4430", "skin": 0, "eyes": "#3a2a22", "suit": "#2aa89a"}, F, 0.0, false],
		[{"body": "male", "hair_style": 4, "hair": "#3b2a22", "skin": 3, "eyes": "#2e9a52", "suit": "#e07a2a"}, F, 0.0, false],
	], [  # woman vs man: front, 3/4, side; the captain front and 3/4
		[SHEET, F, 0.0, false], [MAN_A, F, 0.0, false],
		[SHEET, F - 0.8, 0.0, false], [MAN_A, F - 0.8, 0.0, false],
		[SHEET, F * 0.5, 0.0, false], [MAN_A, F * 0.5, 0.0, false],
		[CAPTAIN, F, 0.0, false], [CAPTAIN, F + 0.8, 0.0, false],
	], [  # the meme heads (+ the captain from behind)
		[{"head": "frog", "body": "male", "suit": "#3a6fe0", "skin": 1}, F, 0.0, false],
		[{"head": "apu", "hair": "#c8322e", "suit": "#e07a2a"}, F, 0.0, false],
		[{"head": "peepo", "hair": "#2c6ac0", "suit": "#e0b52a"}, F, 0.0, false],
		[{"head": "wojak", "body": "male", "skin": 1, "suit": "#d8dce6"}, F, 0.0, false],
		[{"head": "doomer", "body": "male", "hair": "#18181c", "skin": 0, "suit": "#8a52d0"}, F, 0.0, false],
		[{"head": "doge", "suit": "#c8322e"}, F, 0.0, false],
		[{"head": "chad", "body": "male", "hair": "#e0c070", "skin": 2, "suit": "#2aa89a"}, F - 0.8, 0.0, false],
		[CAPTAIN, 0.3, 0.0, false],
	], [  # animation frames: walk, run, sit, talk, use terminal, blink, walking away, a man walking 3/4
		[SHEET, F * 0.5, 0.55, false],
		[SHEET, F * 0.5, 1.0, false],
		[SHEET, F + 0.6, 0.0, true],
		[SHEET, F - 0.3, 0.0, false, "talk"],
		[SHEET, F * 0.25, 0.0, false, "use"],
		[SHEET, F, 0.0, false, "blink"],
		[{"hair_style": 1, "hair": "#c9a25a", "skin": 1, "eyes": "#2c6ac0", "suit": "#2c6ac0"}, 0.0, 0.55, false],
		[MAN_A, F - 0.7, 0.55, false],
	]]
	n_rows = rows.size()
	var y := 0
	for row in rows:
		var x := 0
		for spec in row:
			cells.append(_cell(Ch, Spr, spec, Vector2i(x, y)))
			x += px.x
		y += px.y


## The outfit sheet (the hardsuit, scripts/chibi_outfits.gd): row 1 the ranks CADET..KENSEI on four women and four
## men; row 2 the six TRIM colours (+ own colour) on the style-sheet pilot; row 3 turnarounds (3/4, side, back,
## walk) of a woman and a man; row 4 the ranks from behind and seated; row 5 the old navy suit for comparison.
func _outfit_rows(F: float) -> Array:
	var ranks := ["CADET", "ROOKIE", "PILOT", "VETERAN", "ACE", "KENSEI"]
	var heads := [SHEET, {"hair_style": 0, "hair": "#e88aa8", "skin": 0, "eyes": "#2c6ac0", "suit": "#e05a9a"},
		{"hair_style": 1, "hair": "#e8e6f0", "skin": 0, "eyes": "#c0392b", "suit": "#2c6ac0"},
		{"hair_style": 2, "hair": "#b8332e", "skin": 2, "eyes": "#2e9a52", "suit": "#e0b52a"}]
	var men := [MAN_A, MAN_B, {"body": "male", "hair_style": 2, "hair": "#b8332e", "skin": 0, "eyes": "#2e9a52", "suit": "#c8322e"},
		{"body": "male", "hair_style": 4, "hair": "#3b2a22", "skin": 3, "eyes": "#2e9a52", "suit": "#e07a2a"}]
	var r1 := []
	var r2 := []
	var r3 := []
	var r4 := []
	var r5 := []
	for k in 4:
		r1.append([_hs(heads[k], ranks[k]), F, 0.0, false])
	for k in 4:
		r1.append([_hs(men[k], ranks[(k + 4) % 6]), F, 0.0, false])
	r2.append([_hs(SHEET, "PILOT"), F, 0.0, false])
	for t in ["red", "blue", "orange", "green", "white", "gold"]:
		r2.append([_hs(SHEET, "PILOT", t), F, 0.0, false])
	r2.append([_hs(MAN_A, "PILOT", "white"), F, 0.0, false])
	for lk in [SHEET, MAN_A]:
		r3.append([_hs(lk, "VETERAN", "red"), F - 0.8, 0.0, false])
		r3.append([_hs(lk, "VETERAN", "red"), F * 0.5, 0.0, false])
		r3.append([_hs(lk, "VETERAN", "red"), 0.0, 0.0, false])
		r3.append([_hs(lk, "VETERAN", "red"), F * 0.5, 0.55, false])
	for k in 6:
		r4.append([_hs(SHEET, ranks[k]), 0.0, 0.0, false])
	r4.append([_hs(SHEET, "ACE"), F + 0.6, 0.0, true])
	r4.append([_hs(MAN_A, "ROOKIE"), F - 0.6, 0.0, true])
	for k in 4:
		r5.append([heads[k], F, 0.0, false])
	for k in 4:
		r5.append([men[k], F, 0.0, false])
	return [r1, r2, r3, r4, r5]


## The refine trial: one pilot (the style sheet's, hardsuit, VETERAN, red trim) front, 3/4, side, back, walk, run,
## seated, 3/4 from behind; row 1 as the game has it, row 2 with look["refine"].
func _trial_rows(F: float) -> Array:
	var rows := []
	for rf in [false, true]:
		var lk := _hs(SHEET, "VETERAN", "red")
		if rf:
			lk["refine"] = true
		rows.append([[lk, F, 0.0, false], [lk, F - 0.8, 0.0, false], [lk, F * 0.5, 0.0, false], [lk, 0.0, 0.0, false],
			[lk, F * 0.5, 0.55, false], [lk, F - 0.8, 1.0, false], [lk, F + 0.6, 0.0, true], [lk, 0.6, 0.0, false]])
	return rows


## A look in the hardsuit at a rank, with a trim colour ("" = the pilot's own).
static func _hs(lk: Dictionary, rank: String, trim := "") -> Dictionary:
	var d := lk.duplicate()
	d["outfit"] = "hardsuit"
	d["rank"] = rank
	if trim != "":
		d["trim"] = trim
	return d


func _cell(Ch: GDScript, Spr: GDScript, spec: Array, at: Vector2i) -> Dictionary:
	var vp := SubViewport.new()
	vp.size = px
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(vp)
	var c: Node3D = Ch.new()
	vp.add_child(c)
	c.setup(spec[0])
	c.rotation.y = spec[1]
	c.move = spec[2]
	c.sitting = spec[3]
	var act: String = spec[4] if spec.size() > 4 else ""
	c.talking = act == "talk"
	c.using = act == "use"
	if spec[3]:
		var bx := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.45, 0.42, 0.45)
		bx.mesh = bm
		bx.position = Vector3(0, 0.21, 0) + Basis(Vector3.UP, spec[1]) * Vector3(0, 0, 0.12)
		vp.add_child(bx)
	Spr.add_rig(vp, px, Spr.PX_PER_M, feet)  # identical to ChibiSprite
	return {"vp": vp, "chibi": c, "at": at, "act": act}


func _process(_d: float) -> bool:
	frames += 1
	if frames >= 3 and frames < 40:
		for c in cells:
			# settle the pose blends now (a snapshot can't wait for them to ease in); hold blink / talk frames
			var ch: Node3D = c.chibi
			ch.set("_sit", 1.0 if ch.sitting else 0.0)
			ch.set("_move_s", ch.move)
			ch.set("_talk", 1.0 if ch.talking else 0.0)
			ch.set("_use", 1.0 if ch.using else 0.0)
			if frames == 3:
				ch.set("_phase", 1.2)
			ch.set("_t", 0.12 if c.act == "talk" else 0.5)  # sin(13 t) > 0: the mouth is open
			ch.set("_blink_at", 0.45 if c.act == "blink" else 1e9)
	if frames == 40:
		var w := COLS * px.x
		var h := n_rows * px.y
		var canvas := Image.create(w, h, false, Image.FORMAT_RGBA8)
		canvas.fill(FLOOR)
		for c in cells:
			var img: Image = c.vp.get_texture().get_image()
			img.convert(Image.FORMAT_RGBA8)
			_blit(canvas, img, c.at)
		canvas.save_png(out.get_basename() + "_1x.png")
		var big := canvas.duplicate() as Image
		big.resize(w * UP, h * UP, Image.INTERPOLATE_NEAREST)
		big.save_png(out)
		big.get_region(Rect2i(0, 0, 4 * px.x * UP, px.y * UP)).save_png(out.get_basename() + "_zoom.png")
		print("saved ", out)
		quit()
	return false


## Composites img at 1:1, alpha-thresholded and outlined like shaders/sprite_outline.gdshader (alpha ~0.8 =
## an outline already drawn into the pixel-head art: shown, not outlined again).
func _blit(canvas: Image, img: Image, at: Vector2i) -> void:
	var sw := img.get_width()
	var sh := img.get_height()
	for y in sh:
		for x in sw:
			var col := img.get_pixel(x, y)
			var o: Color
			if col.a >= 0.5:
				o = Color(col.r, col.g, col.b, 1.0) if col.a > 0.9 else OUTLINE
			else:
				var a := 0
				if x > 0 and img.get_pixel(x - 1, y).a > 0.9: a += 1
				if x < sw - 1 and img.get_pixel(x + 1, y).a > 0.9: a += 1
				if y > 0 and img.get_pixel(x, y - 1).a > 0.9: a += 1
				if y < sh - 1 and img.get_pixel(x, y + 1).a > 0.9: a += 1
				if a == 0:
					continue
				o = OUTLINE
			canvas.set_pixel(at.x + x, at.y + y, o)
