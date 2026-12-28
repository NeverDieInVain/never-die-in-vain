class_name DecalImages
extends RefCounted
## Players' own decal images (TsfDecals "c:<id>"). An image is known by what it shows, never by a name or a path: its id is the
## first 16 bytes of the SHA-256 of its width, height and pixels, so the same picture has the same id however it was packed.
##
## MINE: PNG and JPG files in the decals folder (next to NDIV.exe in a build, user://decals in a dev run; the hangar's OPEN DECALS
## FOLDER). Each is checked by its header before it's decoded, shrunk to MAX_PX on its longer side, and packed again as a small PNG.
## One that's placed is kept in user://decals_used/<id>.png, so the livery outlives the file it came from.
##
## OTHER PLAYERS' (DecalNet): bytes from strangers. take_net() wants our own encoder's PNG and nothing else (8 bit RGBA, at most
## MAX_PX square by its header, at most MAX_BYTES, only the chunks we write), decodes it, checks the id against the pixels and
## packs it again: the bytes that came in are dropped. Held in memory for the session, never written to disk.

const MAX_PX := 128  # the longer side, after shrinking
const MAX_BYTES := 40960  # a packed image, at most (a photo that packs bigger is shrunk further)
const FILE_MAX := 12 * 1024 * 1024  # a file in the folder, bytes
const FILE_PX := 4096  # ... and its width and height
const FILES_MAX := 60  # files listed


static var _dir := ""
static func folder() -> String:
	if _dir == "":
		_dir = OS.get_executable_path().get_base_dir().path_join("decals") if OS.has_feature("template") else ProjectSettings.globalize_path("user://decals")
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--decals-dir="):  # (tests)
				_dir = a.get_slice("=", 1)
		DirAccess.make_dir_recursive_absolute(_dir)
	return _dir


static func _used_path(hash: String) -> String:
	var d := "user://decals_used" if not Crash.testing else Crash.test_path("decals_used")
	return d.path_join(hash + ".png")


# ============================================================ the pictures

static var _mine := {}  # id -> Image (null: looked for, not there)
static var _net := {}  # id -> [Image, its packed PNG]
static var net_ok := false  # may other players' images be shown now? (DecalNet: the setting and the kind of game)


## The image to draw for this id: mine, or another player's if those are shown.
static func image(hash: String) -> Image:
	var m := mine(hash)
	if m != null:
		return m
	return _net[hash][0] if net_ok and _net.has(hash) else null


static func mine(hash: String) -> Image:
	if not _mine.has(hash):
		var got: Image = null
		var p := _used_path(hash) if TsfDecals.is_hash(hash) else ""
		if p != "" and FileAccess.file_exists(p):
			var r := _unpack(FileAccess.get_file_as_bytes(p), hash)
			got = r[0]
		_mine[hash] = got
	return _mine[hash]


## A packed image to send on: my own, or one of the session's.
static func packed(hash: String) -> PackedByteArray:
	var m := mine(hash)
	if m != null:
		return m.save_png_to_buffer()
	return _net[hash][1] if _net.has(hash) else PackedByteArray()


static func has_net(hash: String) -> bool:
	return _net.has(hash)


static func net_size() -> Vector2i:  # images, bytes
	var n := 0
	for h in _net:
		n += (_net[h][1] as PackedByteArray).size()
	return Vector2i(_net.size(), n)


static func drop_net(hash := "") -> void:
	if hash == "":
		_net.clear()
	else:
		_net.erase(hash)


static func id_of(img: Image) -> String:
	var hc := HashingContext.new()
	hc.start(HashingContext.HASH_SHA256)
	var b := PackedByteArray()
	b.resize(4)
	b.encode_u16(0, img.get_width())
	b.encode_u16(2, img.get_height())
	hc.update(b)
	hc.update(img.get_data())
	return hc.finish().slice(0, 16).hex_encode()


# ============================================================ headers, read before anything is decoded

const PNG_SIG := [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]


static func _u32(b: PackedByteArray, at: int) -> int:
	return (b[at] << 24) | (b[at + 1] << 16) | (b[at + 2] << 8) | b[at + 3]


static func is_png(b: PackedByteArray) -> bool:
	if b.size() < 33:
		return false
	for i in 8:
		if b[i] != PNG_SIG[i]:
			return false
	return _u32(b, 8) == 13 and b.slice(12, 16).get_string_from_ascii() == "IHDR"


static func png_size(b: PackedByteArray) -> Vector2i:
	return Vector2i(_u32(b, 16), _u32(b, 20)) if is_png(b) else Vector2i.ZERO


## A JPEG's size from its frame header, (0, 0) if it isn't one.
static func jpg_size(b: PackedByteArray) -> Vector2i:
	if b.size() < 12 or b[0] != 0xFF or b[1] != 0xD8:
		return Vector2i.ZERO
	var at := 2
	while at + 9 < b.size():
		if b[at] != 0xFF:
			return Vector2i.ZERO
		var k := b[at + 1]
		if k == 0xFF:
			at += 1
			continue
		if k >= 0xC0 and k <= 0xCF and k != 0xC4 and k != 0xC8 and k != 0xCC:
			return Vector2i((b[at + 7] << 8) | b[at + 8], (b[at + 5] << 8) | b[at + 6])
		if k == 0xD9 or k == 0xDA:
			return Vector2i.ZERO
		at += 2 + ((b[at + 2] << 8) | b[at + 3])
	return Vector2i.ZERO


## Are these bytes a PNG as our own encoder writes it, small enough? "" yes, else why not. Nothing is decoded.
static func net_png_fault(b: PackedByteArray) -> String:
	if b.size() > MAX_BYTES:
		return "too many bytes (%d)" % b.size()
	if not is_png(b):
		return "not a PNG"
	var sz := png_size(b)
	if sz.x < 1 or sz.y < 1 or sz.x > MAX_PX or sz.y > MAX_PX:
		return "its header says %d x %d" % [sz.x, sz.y]
	if b[24] != 8 or b[25] != 6 or b[26] != 0 or b[27] != 0 or b[28] != 0:
		return "not 8 bit RGBA"
	var at := 33
	var data := 0
	while at + 12 <= b.size():
		var n := _u32(b, at)
		var k := b.slice(at + 4, at + 8).get_string_from_ascii()
		if n > b.size() - at - 12:
			return "a chunk runs past its end"
		match k:
			"IDAT":
				data += n
			"sRGB", "gAMA", "cHRM":
				if n > 32 or data > 0:
					return "a chunk we never write"
			"IEND":
				return "" if n == 0 and data > 0 and at + 12 == b.size() else "bad ending"
			_:
				return "a chunk we never write"
		at += 12 + n
	return "no ending"


## The bytes a PNG's rows take unpacked, from its header: each row's pixels and a filter byte. 0: no such kind of PNG.
static func _rows_size(b: PackedByteArray) -> int:
	var sz := png_size(b)
	var bits: int = int({0: 1, 2: 3, 3: 1, 4: 2, 6: 4}.get(b[25], 0)) * b[24]  # a pixel: channels x depth
	if bits == 0 or not b[24] in [1, 2, 4, 8, 16] or b[28] > 1:
		return 0
	var passes := [[0, 0, 1, 1]]  # first x, first y, step x, step y
	if b[28] == 1:  # (interlaced: seven smaller pictures, Adam7)
		passes = [[0, 0, 8, 8], [4, 0, 8, 8], [0, 4, 4, 8], [2, 0, 4, 4], [0, 2, 2, 4], [1, 0, 2, 2], [0, 1, 1, 2]]
	var n := 0
	for p: Array in passes:
		var w := (sz.x - int(p[0]) + int(p[2]) - 1) / int(p[2])
		var h := (sz.y - int(p[1]) + int(p[3]) - 1) / int(p[3])
		if w > 0 and h > 0:
			n += h * (1 + (w * bits + 7) / 8)
	return n


## A PNG bomb has an honest header and data that unpacks to a thousand times what it needs (the decoder reads it all the same).
## Does the data unpack to exactly the picture's rows? Stops as soon as it's over. Any kind of PNG whose size has been checked.
static func _unpacks_to_size(b: PackedByteArray) -> bool:
	var z := PackedByteArray()
	var at := 33
	while at + 12 <= b.size():
		var n := _u32(b, at)
		var k := b.slice(at + 4, at + 8).get_string_from_ascii()
		if k == "IEND" or n > b.size() - at - 12:
			break
		if k == "IDAT":
			z.append_array(b.slice(at + 8, at + 8 + n))
		at += 12 + n
	var want := _rows_size(b)
	return want > 0 and not z.is_empty() and z.decompress_dynamic(want, FileAccess.COMPRESSION_DEFLATE).size() == want


## Checked, decoded and held against its id: [Image or null, why not].
static func _unpack(b: PackedByteArray, hash: String) -> Array:
	var bad := net_png_fault(b)
	if bad != "":
		return [null, bad]
	if not _unpacks_to_size(b):
		return [null, "its data isn't the size its header says"]
	var sz := png_size(b)
	var img := Image.new()
	if img.load_png_from_buffer(b) != OK or img.is_empty():
		return [null, "won't decode"]
	if img.get_size() != sz or img.has_mipmaps():
		return [null, "not what its header says"]
	if img.get_format() != Image.FORMAT_RGBA8:
		return [null, "not 8 bit RGBA"]
	if id_of(img) != hash:
		return [null, "not the image it's named for"]
	return [img, ""]


## Another player's image, whole, off the wire: "" taken, else why it's refused.
static func take_net(hash: String, b: PackedByteArray) -> String:
	if not TsfDecals.is_hash(hash):
		return "bad id"
	var r := _unpack(b, hash)
	if r[0] == null:
		return r[1]
	var again: PackedByteArray = (r[0] as Image).save_png_to_buffer()  # (packed by us: theirs goes no further)
	if again.size() > MAX_BYTES + 4096:
		return "too many bytes packed again"
	_net[hash] = [r[0], again]
	return ""


# ============================================================ the decals folder

static var _read := {}  # "path|modified|bytes" -> the entry


## The image files in the folder, names only (what read_file then takes one at a time).
static func files() -> Array:
	var out := []
	for f in DirAccess.get_files_at(folder()):
		if f.get_extension().to_lower() in ["png", "jpg", "jpeg"]:
			out.append(f)
	out.sort_custom(func(a, b): return String(a).naturalnocasecmp_to(b) < 0)
	return out


## One file: {"file", "hash", "img"}, or {"file", "why"} when it can't be used (said under its name in the hangar).
static func read_file(f: String) -> Dictionary:
	var p := folder().path_join(f.get_file())
	var key := "%s|%d" % [p, FileAccess.get_modified_time(p)]
	if _read.has(key):
		return _read[key]
	var e := {"file": f.get_file()}
	var fa := FileAccess.open(p, FileAccess.READ)
	if fa == null:
		e["why"] = "can't be opened"
	elif fa.get_length() > FILE_MAX:
		e["why"] = "too big a file: %d MB, at most %d" % [fa.get_length() / 1048576, FILE_MAX / 1048576]
	else:
		var b := fa.get_buffer(fa.get_length())
		var png := is_png(b)
		var sz := png_size(b) if png else jpg_size(b)
		if sz == Vector2i.ZERO:
			e["why"] = "not a PNG or JPG image"
		elif sz.x > FILE_PX or sz.y > FILE_PX:
			e["why"] = "too large: %d x %d, at most %d x %d" % [sz.x, sz.y, FILE_PX, FILE_PX]
		elif png and not _unpacks_to_size(b):
			e["why"] = "damaged: its data isn't the size its header says"
		else:
			var img := Image.new()
			var err := img.load_png_from_buffer(b) if png else img.load_jpg_from_buffer(b)
			if err != OK or img.is_empty():
				e["why"] = "damaged: it can't be read"
			else:
				img = shrink(img)
				if img == null:
					e["why"] = "nothing in it: every pixel is see-through"
				else:
					e["hash"] = id_of(img)
					e["img"] = img
					_mine[e["hash"]] = img
	if fa != null:
		fa.close()
	_read[key] = e
	return e


## RGBA, no larger than MAX_PX and packing into MAX_BYTES; null if there's nothing to see in it.
static func shrink(src: Image) -> Image:
	var img := src.duplicate() as Image
	if img.is_compressed():
		return null
	img.clear_mipmaps()
	img.convert(Image.FORMAT_RGBA8)
	if img.is_invisible():
		return null
	for px: int in [MAX_PX, 96, 64, 48]:
		var big := maxi(img.get_width(), img.get_height())
		if big > px:
			img.fix_alpha_edges()
			img.resize(maxi(1, roundi(float(img.get_width()) * px / big)), maxi(1, roundi(float(img.get_height()) * px / big)), Image.INTERPOLATE_LANCZOS)
		if img.save_png_to_buffer().size() <= MAX_BYTES:
			break
	# (thin or faint art shrunk to nothing the half-alpha cut would show)
	var d := img.get_data()
	for i in range(3, d.size(), 4):
		if d[i] >= 128:
			return img
	return null


## This image is on a TSF: kept with the saves, whatever becomes of its file.
static func keep(hash: String) -> void:
	var m := mine(hash)
	if m == null or FileAccess.file_exists(_used_path(hash)):
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_used_path(hash).get_base_dir()))
	var f := FileAccess.open(_used_path(hash), FileAccess.WRITE)
	if f:
		f.store_buffer(m.save_png_to_buffer())
