extends SceneTree
## After repacking the 6 x 7 atlas, run:
## godot --headless --path . --script tools/beta_bash_mask.gd
## A colour key alone punches holes through white fur. Identify the paper that
## connects to the sides of each cell once, off the game's render thread.

const ART := "res://assets/lounge/beta_bash.png"
const OUT := "res://assets/lounge/beta_bash_paper.res"
const GRID := Vector2i(6, 7)
const INSET := 6  # BetaBashCard.art_rect


func _init() -> void:
	var art := Image.new()
	if art.load_png_from_buffer(FileAccess.get_file_as_bytes(ART)) != OK:
		push_error("Missing Beta Bash atlas")
		quit(1)
		return
	art.convert(Image.FORMAT_RGB8)
	var mask := Image.create_empty(art.get_width(), art.get_height(), false, Image.FORMAT_R8)
	var cell := art.get_size() / GRID
	for y in GRID.y:
		for x in GRID.x:
			var rect := Rect2i(Vector2i(x, y) * cell, cell).grow(-INSET)
			var paper := _paper(art.get_region(rect))
			mask.blit_rect(paper, Rect2i(Vector2i.ZERO, rect.size), rect.position)
	var err := ResourceSaver.save(ImageTexture.create_from_image(mask), OUT, ResourceSaver.FLAG_COMPRESS)
	if err != OK:
		push_error(error_string(err))
	quit(err)


func _paper(cell: Image) -> Image:
	var pixels := cell.get_data()
	var w := cell.get_width()
	var h := cell.get_height()
	var mask := PackedByteArray()
	mask.resize(w * h)
	var pending: Array[int] = []
	for y in h:
		pending.push_back(y * w)
		pending.push_back(y * w + w - 1)
	while not pending.is_empty():
		var p: int = pending.pop_back()
		if mask[p] != 0:
			continue
		mask[p] = 1  # visited, still opaque
		var offset := p * 3
		if pixels[offset] < 183 or pixels[offset + 1] < 180 or pixels[offset + 2] < 170:
			continue
		mask[p] = 255
		if p % w > 0: pending.push_back(p - 1)
		if p % w < w - 1: pending.push_back(p + 1)
		if p >= w: pending.push_back(p - w)
		if p < w * (h - 1): pending.push_back(p + w)
	return Image.create_from_data(w, h, false, Image.FORMAT_R8, mask)
