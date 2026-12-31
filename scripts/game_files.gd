extends RefCounted
## DAMAGED GAME FILES (Sentry NDIV-AQ, 2026-12-31: a stretch of a player's NDIV.pck couldn't be read, FIREFLIES' funeral loaded
## models from it, and calling instantiate() on the null that load() gave closed the game: an exported build doesn't check).
## A model read through here is never null: what can't be read is an empty Node3D and the scene goes on without the piece.
## The main menu says so (Crash.damaged_file, which any encrypted file the engine can't read also sets: Menu.NOTICE_DAMAGED).
## Tests: --damaged-files=<part of a path>,<another>: those models can't be read (tools/damaged_files_test.sh).


static var _said := {}  # paths already in the log


## The scene file, or null if it can't be read.
static func scene(path: String) -> PackedScene:
	var ps: PackedScene = null
	if not _faked(path):
		ps = load(path) as PackedScene
	if ps == null and ResourceLoader.exists(path):  # (in the pack, and unreadable)
		if not _said.has(path):
			_said[path] = true
			push_warning("GAME FILES: %s can't be read, going on without it" % path)
		Crash.note_damaged(path)
	return ps


static func model(path: String) -> Node3D:
	var ps := scene(path)
	var n: Node3D = null
	if ps != null:
		n = ps.instantiate() as Node3D
	return n if n != null else Node3D.new()


## A sound's length in seconds, 0 if it can't be read.
static func sound_length(path: String) -> float:
	var st := load(path) as AudioStream
	return st.get_length() if st != null else 0.0


static func _faked(path: String) -> bool:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--damaged-files="):
			for part in a.get_slice("=", 1).split(",", false):
				if path.contains(part):
					return true
	return false
