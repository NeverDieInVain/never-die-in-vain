class_name OwnPilot
extends RefCounted
## THE PLAYER'S OWN PILOT IN A BODY AND A PICTURE OF THEIR OWN (list item 28; the Developer 2026-12-20, from a player's
## "More character customization": what MODS > CUSTOM PILOTS gives the base's pilots, for their own too, shown in
## multiplayer). The menu: CustomPilotsPage's YOU row.
##
## THE BODY: a character from the custom_pilots folder (CustomPilots: the same files, the same reading), picked for who
## "me:<pilot id>" (KEY): Pilots stamps that on the pilot's look (stamp), so every place that draws a custom pilot from a look
## draws theirs too: the base, the radio and HUD faces, the debrief, boarding, ejected and on foot. (Not the cockpit's own
## first-person body: that's the hardsuit, built for the stick.) It never goes over the network: the look a player sends
## names the file's MD5 (IsoNet.hello_data), and a machine with the same file draws it (CustomPilots.by_md5); others see the
## stock look.
##
## THE PICTURE: any picture, kept per pilot in user://pilot_pictures/<pilot id>.png, the radio face over the body's.
## It does go over the network, small: once to everyone as the player arrives in the base (their hello), and to each player
## who arrives after (hi_back); host and guests alike, a guest's passed on by the host. At most PIC_PX square, a PNG of at most
## PIC_MAX bytes, checked by its own header and data before it's decoded (DecalImages' checks), held in memory only and
## dropped when that player leaves. SETTINGS > GAMEPLAY > OTHER PLAYERS' PICTURES (others_pics) hides them: none taken.

const KEY := "me:"
const PIC_PX := 128
const PIC_MAX := 24 * 1024
const AGAIN := 2.0  # s: one picture a player at most this often (a flood is dropped, not decoded)

static var _have := {}  # pilot id -> true: my pilots that have a picture (the folder listed once: never a path from a string sent to me)
static var _listed := false
static var _faces := {}  # who -> ImageTexture of a pilot of mine's picture (null: none)
static var _got := {}  # slot -> {"who", "tex"}: other players' pictures this session
static var _last := {}  # slot -> when their last picture came (s)
static var _wire := {}  # {"key", "png"}: my picture as it's sent
static var _shown := -1


# --- whose look is whose ---

## A pilot record's look marked as theirs (Pilots: read or made). The prologue's stand-in isn't anybody's own.
static func stamp(p: Dictionary) -> void:
	if p.get("look") is Dictionary and String(p.get("id", "")) != "" and String(p.get("premade", "")) == "":
		p["look"]["who"] = KEY + String(p["id"])


## My own pilot's who ("" none: no pilot, or the stand-in).
static func mine() -> String:
	if not Pilots.has_pilot() or Pilots.is_stand_in() or String(Pilots.me.get("id", "")) == "":
		return ""
	return KEY + String(Pilots.me["id"])


# --- my picture ---

static func _dir() -> String:
	return Crash.test_path("test_pilot_pictures") if Pilots._testing else "user://pilot_pictures"


static func _list() -> void:
	if _listed:
		return
	_listed = true
	if DirAccess.dir_exists_absolute(_dir()):
		for f in DirAccess.get_files_at(_dir()):
			if f.get_extension() == "png":
				_have[f.get_basename()] = true


## My pilot's picture file for a who of mine ("" none).
static func file_of(who: String) -> String:
	_list()
	var id := who.substr(KEY.length())
	return _dir().path_join(id + ".png") if who.begins_with(KEY) and _have.has(id) else ""


static func has_picture() -> bool:
	return file_of(mine()) != ""


## A picture chosen in the menu for my pilot (any size or shape), copied in: "" or what's wrong with it.
static func set_picture(src: String) -> String:
	var who := mine()
	if who == "":
		return "make a pilot first"
	var pic := CustomPilots._picture(FileAccess.get_file_as_bytes(src))
	if pic == null:
		return "that isn't a picture the game can read (PNG, JPG, WEBP or BMP)"
	var k := float(CustomPilots.TEX_MAX) / maxf(pic.get_width(), pic.get_height())
	if k < 1.0:
		pic.resize(maxi(int(pic.get_width() * k), 1), maxi(int(pic.get_height() * k), 1), Image.INTERPOLATE_LANCZOS)
	var id := who.substr(KEY.length())
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_dir()))
	if pic.save_png(_dir().path_join(id + ".png")) != OK:
		return "couldn't save it in %s" % ProjectSettings.globalize_path(_dir())
	_list()
	_have[id] = true
	_redraw(who)
	return ""


## Back to the body's face (or the pilot's own); the picture goes to the recycle bin.
static func clear_picture() -> void:
	var f := file_of(mine())
	if f == "" or OS.move_to_trash(ProjectSettings.globalize_path(f)) != OK:
		return
	_have.erase(mine().substr(KEY.length()))
	_redraw(mine())


## Every face already on screen changes with it (the radio face is one texture, drawn into again).
static func _redraw(who: String) -> void:
	changed()
	var tex = _faces.get(who)
	if tex != null and file_of(who) != "" and CustomPilots._face_file(file_of(who), tex):
		return
	_faces.erase(who)


## Something my picture is made from changed (CustomPilots: a character's picture): made again when it's next sent.
static func changed() -> void:
	_wire = {}


# --- faces ---

## The picture for a look's who: a pilot of mine's, else another player's (if they're shown); null: none (the body's face, or
## the pilot's own, as before).
static func face(who: String) -> Texture2D:
	if not who.begins_with(KEY):
		return null
	if not _faces.has(who):
		var f := file_of(who)
		var tex: ImageTexture = null
		if f != "":
			tex = ImageTexture.create_from_image(Image.create(CustomPilots.FACE, CustomPilots.FACE, false, Image.FORMAT_RGBA8))
			if not CustomPilots._face_file(f, tex):
				tex = null
		_faces[who] = tex
	if _faces[who] != null:
		return _faces[who]
	return _theirs(who)


static func _theirs(who: String) -> Texture2D:
	if _got.is_empty():
		return null
	if Net.role == "solo":
		drop_all()
		return null
	for s in _got:
		if String(_got[s]["who"]) == who:
			return _got[s]["tex"]
	return null


# --- between players ---

static func shown() -> bool:
	if _shown < 0:
		_shown = 0 if String(Game.get_setting("gameplay", "others_pics", "shown")) == "hidden" else 1
	return _shown == 1


static func set_shown(on: bool) -> void:
	_shown = 1 if on else 0
	Game.save_setting("gameplay", "others_pics", "shown" if on else "hidden")
	if not on:
		drop_all()


static func drop_all() -> void:
	_got.clear()
	_last.clear()


## My picture as it's sent: the one chosen for my pilot, else my body's (CUSTOM PILOTS); empty: none.
static func wire_picture() -> PackedByteArray:
	var who := mine()
	if who == "":
		return PackedByteArray()
	var f := file_of(who)
	if f == "":
		var id := CustomPilots.picked(who)
		f = CustomPilots.picture_file(id) if id != "" else ""
	if f == "" or not FileAccess.file_exists(f):
		return PackedByteArray()
	var key := "%s|%s|%d" % [who, f, FileAccess.get_modified_time(f)]
	if String(_wire.get("key", "")) != key:
		_wire = {"key": key, "png": encode(CustomPilots._picture(FileAccess.get_file_as_bytes(f)))}
	return _wire["png"]


## My look as the others get it: with my body's MD5 if I've picked one they might have too.
static func wire_look() -> Dictionary:
	if not Pilots.has_pilot():
		return {}
	var lk: Dictionary = (Pilots.me.get("look", {}) as Dictionary).duplicate()
	var id := CustomPilots.picked(mine()) if mine() != "" else ""
	if id != "" and String(CustomPilots.state(id)["error"]) == "":
		lk["body_md5"] = CustomPilots.md5_of(id)
	return lk


## My picture to everyone (to_slot -1) or one player; nothing if I've none.
static func send_face(to_slot := -1) -> void:
	if not Net.online():
		return
	var b := wire_picture()
	if not b.is_empty():
		Net.send_lounge("face", {"png": b}, to_slot)


## Another player's picture (IsoNet: their lounge "face", Net has checked it's theirs). Taken only as theirs: for the who their
## hello's look carries, which comes first on the same channel.
static func take(slot: int, data: Dictionary) -> void:
	if slot == Net.my_slot or Net.role == "solo":
		return
	if not Net.roster_changed.is_connected(_on_roster):
		Net.roster_changed.connect(_on_roster)
	var now := Time.get_ticks_msec() / 1000.0
	if _last.has(slot) and now - float(_last[slot]) < AGAIN:
		return
	_last[slot] = now
	if not shown():
		return
	var b: PackedByteArray = data["png"] if data.get("png") is PackedByteArray else PackedByteArray()
	var lk = Net.looks.get(slot, {})
	var who := String((lk as Dictionary).get("who", "")) if lk is Dictionary else ""
	var why := "no pilot of theirs known here" if not who.begins_with(KEY) else check(b)
	var img: Image = decode(b) if why == "" else null
	if img == null:
		LogBatch.out("OWN PILOT refused slot %d's picture: %s" % [slot, why if why != "" else "it won't decode"])
		return
	_got[slot] = {"who": who, "tex": ImageTexture.create_from_image(_framed(img))}
	LogBatch.out("OWN PILOT slot %d's picture: %d x %d, %d bytes" % [slot, img.get_width(), img.get_height(), b.size()])


## Players gone: their pictures with them.
static func _on_roster() -> void:
	if Net.role == "solo":
		drop_all()
		return
	for s in _got.keys():
		if not Net.roster.has(s) and not Net.lobby_roster.has(s):
			_got.erase(s)
			_last.erase(s)


# --- the picture on the wire: a small PNG ---

## A picture as it's sent: cut square (the middle of a wide one, the top of a tall one, as the radio face), PIC_PX or smaller
## till it packs into PIC_MAX. Empty: it won't.
static func encode(src: Image) -> PackedByteArray:
	if src == null or src.is_empty():
		return PackedByteArray()
	var pic := src.duplicate() as Image
	if pic.is_compressed():
		pic.decompress()
	var s := mini(pic.get_width(), pic.get_height())
	pic = pic.get_region(Rect2i((pic.get_width() - s) / 2, 0, s, s))
	pic.convert(Image.FORMAT_RGBA8)
	for px in [PIC_PX, 112, 96, 80, 64, 48]:
		var p := pic.duplicate() as Image
		p.resize(px, px, Image.INTERPOLATE_LANCZOS)
		var b := p.save_png_to_buffer()
		if check(b) == "":
			return b
	return PackedByteArray()


## Are these bytes a picture as encode writes it? "" yes, else why not. Nothing is decoded.
static func check(b: PackedByteArray) -> String:
	if b.size() > PIC_MAX:
		return "too many bytes (%d)" % b.size()
	var sz := DecalImages.png_size(b)
	if sz == Vector2i.ZERO:
		return "not a PNG"
	if sz.x < 1 or sz.y < 1 or sz.x > PIC_PX or sz.y > PIC_PX:
		return "its header says %d x %d" % [sz.x, sz.y]
	var bad := DecalImages.net_png_fault(b)
	if bad != "":
		return bad
	if not DecalImages._unpacks_to_size(b):
		return "its data isn't the size its header says"
	return ""


## The picture in bytes sent to me, checked then decoded; null: refused.
static func decode(b) -> Image:
	if not b is PackedByteArray or check(b) != "":
		return null
	var img := Image.new()
	if img.load_png_from_buffer(b) != OK or img.is_empty() or img.get_size() != DecalImages.png_size(b) or img.get_format() != Image.FORMAT_RGBA8:
		return null
	return img


## On the radio faces' backdrop (PilotPortrait's), square.
static func _framed(pic: Image) -> Image:
	var s := mini(pic.get_width(), pic.get_height())
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	for y in s:
		img.fill_rect(Rect2i(0, y, s, 1), PilotPortrait.BG_TOP.lerp(PilotPortrait.BG_BOTTOM, float(y) / s))
	img.blend_rect(pic, Rect2i((pic.get_width() - s) / 2, 0, s, s), Vector2i.ZERO)
	return img
