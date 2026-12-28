extends SceneTree
## Assembles pilot portraits (PilotPortrait) for a spread of looks, neutral and speaking, and saves a
## contact sheet. Usage: godot --path . --resolution 1280x720 -s tools/preview_portraits.gd -- shots/portraits.png

const CELL := 192
const LOOKS := [
	{"body": "female", "hair_style": 4, "hair": "#3b2a22", "skin": 1, "eyes": "#3a2a1a"},   # the style sheet's pilot
	{"body": "female", "hair_style": 0, "hair": "#e88aa8", "skin": 0, "eyes": "#2c6ac0"},
	{"body": "female", "hair_style": 1, "hair": "#e8e0d0", "skin": 0, "eyes": "#c0392b"},
	{"body": "female", "hair_style": 2, "hair": "#c0392b", "skin": 2, "eyes": "#3a9a5a"},
	{"body": "female", "hair_style": 3, "hair": "#2c5aa0", "skin": 3, "eyes": "#e0a020"},
	{"body": "male", "hair_style": 0, "hair": "#1c1a24", "skin": 1, "eyes": "#2a5fd0"},
	{"body": "male", "hair_style": 1, "hair": "#c9a25a", "skin": 2, "eyes": "#3a9a5a"},
	{"body": "male", "hair_style": 2, "hair": "#5a3a22", "skin": 3, "eyes": "#808890"},
	{"body": "male", "hair_style": 3, "hair": "#7a4ab0", "skin": 0, "eyes": "#8a4ac0"},
	{"body": "male", "hair_style": 4, "hair": "#b0b4c0", "skin": 1, "eyes": "#c0392b"},
	{"head": "frog", "portrait": "frog"}, {"head": "frog", "portrait": "frog_smug"}, {"head": "peepo", "hair": "#2c6ac0"},
	{"head": "wojak", "skin": 1}, {"head": "doomer", "hair": "#18181c", "skin": 0}, {"head": "doge", "portrait": "doge"}, {"head": "doge", "portrait": "doge_smug"},
	{"head": "chad", "hair": "#e0c070", "skin": 2},
]

var frames := 0
var texs: Array = []
var out := "shots/portraits.png"


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]


func _process(_d: float) -> bool:
	frames += 1
	if frames == 1:  # the main loop isn't up yet in _init
		var PP: GDScript = load("res://scripts/pilot_portrait.gd")
		for l in LOOKS:
			texs.append([PP.texture(l, false), PP.texture(l, true)])
	if frames == 8:
		var cols := 9
		var rows := ceili(LOOKS.size() / float(cols)) * 2
		var canvas := Image.create(cols * CELL, rows * CELL, false, Image.FORMAT_RGBA8)
		for i in texs.size():
			for k in 2:
				var img: Image = (texs[i][k] as Texture2D).get_image()
				img.resize(CELL, CELL, Image.INTERPOLATE_LANCZOS)
				canvas.blit_rect(img, Rect2i(0, 0, CELL, CELL), Vector2i((i % cols) * CELL, ((i / cols) * 2 + k) * CELL))
		canvas.save_png(out)
		print("saved ", out)
		quit()
	return false
