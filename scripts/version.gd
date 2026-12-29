class_name Version
## The game's version, from ONE place: project.godot's application/config/version (bump it
## there for each alpha). The build tag (short git hash + date) comes from res://version_build.gd,
## written by tools/stamp_version.sh before an export (git-ignored); without it (a dev run from
## the project folder) it's read straight from .git, and failing that it's "dev".
##
## Multiplayer: Net compares number() and Net.NET_PROTOCOL in the join handshake; the build
## tag is shown but doesn't have to match.
##
## Test flag: --fakeversion=0.3.9 pretends to be another version (build "fake"), for the
## mismatch test.

static var _number := ""
static var _build := ""
static var _date := ""


## "0.4.0-alpha"
static func number() -> String:
	_load()
	return _number


## "abc1234" (or "abc1234+" when stamped from a tree with uncommitted changes), or "dev".
static func build() -> String:
	_load()
	return _build


## "0.4.0-alpha (build abc1234)"
static func full() -> String:
	return "%s (build %s)" % [number(), build()]


## "v0.4.0-alpha  abc1234": the small corner text.
static func short() -> String:
	return "v%s  %s" % [number(), build()]


## What a client sends the host when it joins (see Net._hello).
static func wire() -> Dictionary:
	var d := {"v": number(), "b": build(), "p": Net.NET_PROTOCOL, "lm": Landmarks.enabled(), "lobby": LobbyLayout.wire(), "eq": Mods.mp_key()}  # (lm: the landmarks' hard collision must match; lobby: the same lobby, LobbyLayout.variant; eq: the same gameplay mods, Mods.mp_key: data/ files and modded equipment)
	var xb: String = preload("res://scripts/xinba/xinba_content.gd").wire()
	if xb != "":
		d["xb"] = xb  # (Xinba's built-in mod on or off: a refusal over it says so, Net.xinba_mismatch_text; "eq" is still the check)
	if Mods.code_mod() != "":
		d["cm"] = 1  # (a game running scripts that aren't the game's, Mods.code_mod: the host is told, Net._apply_hello; the Developer 2026-12-19)
	return d


static func describe(v: String, b: String) -> String:
	return "%s (%s)" % [v, b]


static func _load() -> void:
	if _number != "":
		return
	_number = String(ProjectSettings.get_setting("application/config/version", "0.0.0"))
	_build = "dev"
	if ResourceLoader.exists("res://version_build.gd"):
		var s = load("res://version_build.gd")
		if s:
			var c: Dictionary = s.get_script_constant_map()
			_build = String(c.get("BUILD", "dev"))
			_date = String(c.get("DATE", ""))
	else:
		var h := _git_head()
		if h != "":
			_build = h + "-dev"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--fakeversion="):
			_number = a.substr(14)
			_build = "fake"


## The checked-out commit's short hash, read from .git (dev runs from the project folder only).
static func _git_head() -> String:
	var git := ProjectSettings.globalize_path("res://.git")
	if FileAccess.file_exists(git):  # a worktree: ".git" is a file pointing at the real one
		var line := FileAccess.get_file_as_string(git).strip_edges()
		if not line.begins_with("gitdir:"):
			return ""
		git = line.substr(7).strip_edges()
	if not FileAccess.file_exists(git.path_join("HEAD")):
		return ""
	var head := FileAccess.get_file_as_string(git.path_join("HEAD")).strip_edges()
	if head.begins_with("ref:"):
		var ref := head.substr(4).strip_edges()
		var common := git
		if FileAccess.file_exists(git.path_join("commondir")):
			common = git.path_join(FileAccess.get_file_as_string(git.path_join("commondir")).strip_edges()).simplify_path()
		head = ""
		for base in [git, common]:
			if FileAccess.file_exists(base.path_join(ref)):
				head = FileAccess.get_file_as_string(base.path_join(ref)).strip_edges()
				break
		if head == "" and FileAccess.file_exists(common.path_join("packed-refs")):
			for l in FileAccess.get_file_as_string(common.path_join("packed-refs")).split("\n"):
				if l.ends_with(" " + ref):
					head = l.get_slice(" ", 0)
					break
	return head.substr(0, 7) if head.length() >= 7 else ""
