extends SceneTree
## The WARDROBE on lobby sprites (the real ChibiSprite pipeline: pixel heads, the cosmetic overlay, its shaders,
## the 3D items): rows of outfits on human and meme heads, front and 3/4. Needs a window (a renderer):
##   godot --path . --resolution 1280x720 -s tools/preview_wardrobe.gd -- shots/wardrobe_lineup.png
## Saves the frame 1:1 and 2x (the pixel art stays crisp); quits by itself after ~3 s.

const OUTFITS := [
	{"hat": "hat_crown", "aura": "aura_halo", "hair": "hair_starlight", "acc": "acc_mantle"},
	{"hair": "hair_flame", "eyes": "eye_aviators", "acc": "acc_redscarf"},
	{"hat": "hat_helmet", "face": "face_camo", "acc": "acc_dogtags"},
	{"hat": "hat_peaked", "eyes": "eye_monocle", "face": "face_stache", "acc": "acc_medals"},
	{"hat": "hat_catears", "eyes": "eye_visor", "aura": "aura_orbitals"},
	{"hat": "hat_kabuto", "face": "face_oni", "acc": "acc_wings"},
	{"hat": "hat_beanie", "eyes": "eye_laser", "aura": "aura_raincloud"},
	{"hat": "hat_tophat", "eyes": "eye_3d", "aura": "aura_peepdrone"},
	{"hat": "hat_hachimaki", "face": "face_kitsune", "aura": "aura_fireflies"},
	{"hat": "hat_ballcap", "eyes": "eye_goggles", "acc": "acc_headphones", "aura": "aura_petals"},
]
const HEADS := [["human", "female", 1], ["human", "male", 0], ["frog", "female", 0], ["apu", "male", 0], ["doge", "female", 0],
	["wojak", "male", 0], ["chad", "male", 0], ["peepo", "female", 0], ["doomer", "male", 0], ["human", "female", 4]]
var out := "shots/wardrobe_lineup.png"
var frames := 0


func _init() -> void:
	if OS.get_cmdline_user_args().size() > 0:
		out = OS.get_cmdline_user_args()[0]
	var bg := ColorRect.new()
	bg.color = Color("#565a63")
	bg.size = Vector2(1280, 720)
	root.add_child(bg)
	var Spr: GDScript = load("res://scripts/chibi_sprite.gd")
	for r in 2:
		for i in OUTFITS.size():
			var h: Array = HEADS[i]
			var lk := {"head": h[0], "body": h[1], "hair_style": h[2], "hair": ["#3b2a22", "#1c1a24", "#c99a5b", "#e58fb4"][i % 4],
				"suit": ["#c8322e", "#3a6fe0", "#e0b52a", "#2aa89a"][i % 4], "skin": i % 3, "cos": OUTFITS[i]}
			var s: Node2D = Spr.new(Vector2i(80, 104), lk)
			s.position = Vector2(70 + i * 120, 300 + r * 330)
			s.scale = Vector2(1.6, 1.6)
			s.set("facing", PI if r == 0 else PI * 0.72)
			root.add_child(s)


func _process(_dt: float) -> bool:
	frames += 1
	if frames == 150:
		var img := root.get_texture().get_image()
		if img == null:
			print("no image (headless: run it in a window)")
			return true
		DirAccess.make_dir_recursive_absolute(out.get_base_dir())
		img.save_png(out)
		var big := img.duplicate()
		big.resize(img.get_width() * 2, img.get_height() * 2, Image.INTERPOLATE_NEAREST)
		big.save_png(out.trim_suffix(".png") + "_2x.png")
		print("saved ", out)
		return true
	return false
