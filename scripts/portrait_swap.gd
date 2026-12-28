class_name PortraitSwap
extends RefCounted
## A PICTURE OF THE PLAYER'S OWN FOR A CHARACTER'S FACE (the Developer 2026-12-23: "just allow a manual swap option (that only
## that player sees not multiplayered)", "a simpler quicker in game one from the chat screen", "a small button, opens file
## explorer"): CHANGE PICTURE by their portrait in the chat (CharChat), ORIGINAL puts it back. No custom model needed
## (MODS > CUSTOM PILOTS is for that); a picture chosen here goes over a custom character's.
##
## Kept as user://portrait_swaps/<key>.png. The key is the portrait's own file name for the cast ("kurenai", "hq", the Zero
## wing's "01".."03"), "gen_<id>" for a pilot of the roster. Seen in the chat, on the radio, and wherever CustomPilots
## gives a pilot's face (the base, the mission board, the debrief). NOTHING OF IT GOES OVER THE NETWORK.

static var folder := "user://portrait_swaps"  # (tests: their own)
static var _have := {}  # key -> true: the folder, listed once (the radio asks every frame)
static var _listed := false
static var _faces := {}  # key -> ImageTexture (null: a file that can't be read)


static func _list() -> void:
	if _listed:
		return
	_listed = true
	if Pilots._testing and folder == "user://portrait_swaps":
		folder = Crash.test_path("test_portrait_swaps")
	if DirAccess.dir_exists_absolute(folder):
		for f in DirAccess.get_files_at(folder):
			if f.get_extension() == "png":
				_have[f.get_basename()] = true


## A character's key by their chat id ("kurenai", "kagari", "gen:<id>") and their sheet's portrait ("" none).
static func key_of(cid: String, portrait := "") -> String:
	var k := cid.trim_prefix("zero:")
	if PilotGen.ZERO.has(k):
		return "0%d" % int(PilotGen.ZERO[k]["slot"])
	if cid.begins_with("gen:"):
		return CustomPilots._id("gen_" + cid.substr(4))
	return CustomPilots._id(portrait if portrait != "" else cid)


## The key for a look's or a roster member's "who" ("zero:kagari", a generated pilot's id); "" for a player's own pilot.
static func key_of_who(who: String) -> String:
	if who == "" or who.begins_with(OwnPilot.KEY):
		return ""
	return key_of(who if who.begins_with("zero:") else "gen:" + who)


static func has(key: String) -> bool:
	_list()
	return _have.has(key)


## The picture chosen for this key, or null.
static func face(key: String) -> Texture2D:
	_list()
	if _have.is_empty() or not _have.has(key):
		return null
	if not _faces.has(key):
		var tex := ImageTexture.create_from_image(Image.create(CustomPilots.FACE, CustomPilots.FACE, false, Image.FORMAT_RGBA8))
		_faces[key] = tex if CustomPilots._face_file(_file(key), tex) else null
	return _faces[key]


static func _file(key: String) -> String:
	return folder.path_join(key + ".png")


## A picture chosen for this key (any size or shape: cut square), copied in: "" or what's wrong with it.
static func set_picture(key: String, src: String) -> String:
	_list()
	var pic := CustomPilots._picture(FileAccess.get_file_as_bytes(src))
	if pic == null:
		return "that isn't a picture the game can read (PNG, JPG, WEBP or BMP)"
	var k := float(CustomPilots.TEX_MAX) / maxf(pic.get_width(), pic.get_height())
	if k < 1.0:
		pic.resize(maxi(int(pic.get_width() * k), 1), maxi(int(pic.get_height() * k), 1), Image.INTERPOLATE_LANCZOS)
	var at := ProjectSettings.globalize_path(folder)
	DirAccess.make_dir_recursive_absolute(at)
	if pic.save_png(_file(key)) != OK:
		return "couldn't save it in %s" % at
	_have[key] = true
	_faces.erase(key)
	return ""


## Back to the original; the copy goes to the recycle bin (the player's own file is never touched).
static func clear_picture(key: String) -> bool:
	if not has(key) or OS.move_to_trash(ProjectSettings.globalize_path(_file(key))) != OK:
		return false
	_have.erase(key)
	_faces.erase(key)
	return true
