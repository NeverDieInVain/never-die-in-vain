extends SceneTree
## Every WARDROBE item in the real renderer (ChibiSprite: the lounge's pipeline, 1 texel = 1 sprite pixel): one
## PNG per item, a column per head (human f/m in every hair style, each meme head) and a row per view (front,
## 3/4, side, 3/4 back, back; then walking at 3/4 front and 3/4 back, mid-stride). Hairstyles get columns of
## hats over them instead (a clip hat, a tall hat, ears, the halo). Needs a window; quits by itself.
##   godot --path . --audio-driver Dummy --resolution 1200x924 -s tools/cosmetics_sheet.gd -- OUT_DIR [ids|slot:x|all] [--from N --count N]
## tools/pixel_heads/cosmetics_sheets.py labels and tiles the PNGs into contact sheets per slot.

const CELL := Vector2i(80, 120 + ChibiSprite.HEADROOM)  # (the sprite: 80 x 120 asked + the headroom)
const HEADS := [["human", "female", 0], ["human", "female", 1], ["human", "female", 2], ["human", "female", 3], ["human", "female", 4],
	["human", "male", 0], ["human", "male", 1], ["human", "male", 4], ["frog", "female", 0], ["apu", "male", 0], ["peepo", "female", 0],
	["wojak", "male", 0], ["doomer", "male", 0], ["doge", "female", 0], ["chad", "male", 0]]
const HAIR_HATS := ["", "hat_beanie", "hat_helmet", "hat_peaked", "hat_tophat", "hat_catears", "hat_crown", "aura_halo"]
const VIEWS := [PI, PI * 0.75, PI * 0.5, PI * 0.25, 0.0, PI * 0.75, PI * 0.25]  # facing (PI = towards the camera)
const WALK_ROWS := 2

var out := "shots/cos"
var todo: Array = []
var sprites: Array = []
var frame := 0
var cur := ""


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	var sel := a[1] if a.size() > 1 else "all"
	var from := 0
	var count := 999
	for i in a.size():
		if a[i] == "--from":
			from = int(a[i + 1])
		if a[i] == "--count":
			count = int(a[i + 1])
	for it in Cosmetics.items():
		var id := String(it["id"])
		if sel == "all" or (sel.begins_with("slot:") and String(it["slot"]) == sel.substr(5)) or id in sel.split(","):
			todo.append(id)
	todo = todo.slice(from, from + count)
	DirAccess.make_dir_recursive_absolute(out)
	var bg := ColorRect.new()
	bg.color = Color("#4a4e57")
	bg.size = Vector2(4000, 4000)
	root.add_child(bg)
	print("cosmetics_sheet: ", todo.size(), " items")


func _look(h: Array, i: int) -> Dictionary:
	return {"head": h[0], "body": h[1], "hair_style": h[2], "hair": ["#3b2a22", "#1c1a24", "#c99a5b", "#e58fb4", "#8a3a2a"][i % 5],
		"suit": ["#c8322e", "#3a6fe0", "#e0b52a", "#2aa89a"][i % 4], "skin": i % 3}


func _build(id: String) -> void:
	var it := Cosmetics.item(id)
	var cols: Array = []
	if String(it["render"]) == "hair":
		for hat in HAIR_HATS:
			for body in ["female", "male"]:
				var lk := _look(["human", body, 0], cols.size())
				lk["cos"] = {"hair": id}
				if hat != "":
					lk["cos"][Cosmetics.item(hat)["slot"]] = hat
				cols.append(lk)
		cols = cols.slice(0, 15)
	else:
		for i in HEADS.size():
			var h: Array = HEADS[i]
			var lk := _look(h, i)
			lk["cos"] = {String(it["slot"]): id}
			cols.append(lk)
	for c in cols.size():
		for r in VIEWS.size():
			var s := ChibiSprite.new(CELL, cols[c])
			s.position = Vector2(c * CELL.x + CELL.x * 0.5, r * CELL.y + CELL.y - 12)  # (the feet: 12 px up from the bottom)
			s.facing = VIEWS[r]
			if r >= VIEWS.size() - WALK_ROWS:
				s.chibi.move = 0.55
				s.chibi._move_s = 0.55
				s.chibi._phase = 1.2 + c * 0.7
			root.add_child(s)
			sprites.append(s)


func _process(_dt: float) -> bool:
	frame += 1
	if cur == "":
		if todo.is_empty():
			print("cosmetics_sheet: done")
			return true
		cur = todo.pop_front()
		_build(cur)
		frame = 0
		return false
	if frame == 5:
		var img := root.get_texture().get_image()
		if img == null:
			print("no image (headless: run it in a window)")
			return true
		img = img.get_region(Rect2i(0, 0, CELL.x * 15, CELL.y * VIEWS.size()))
		img.save_png(out.path_join(cur + ".png"))
		for s in sprites:
			s.queue_free()
		sprites.clear()
		print("saved ", cur)
		cur = ""
	return false
