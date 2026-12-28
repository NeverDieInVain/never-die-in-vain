class_name CutsceneNotes
extends RefCounted
## The Developer's notes on a cutscene, frame by frame (the viewer's N key: scripts/cutscene_viewer.gd).
## One file per cutscene beside its data, so Claude reads them straight from the repo:
##   data/cutscenes/notes/<id>.json       {"cutscene", "notes": [{n, frame, t, text, status, at, shot, cam}]}
##   data/cutscenes/notes/<id>/note_NNN.png   the frame as it looked when the note was made
## (data/cutscenes/notes has a .gdignore: the editor doesn't import the stills.) An exported build can't
## write res://: there they go to user://cutscene_notes/ instead.
##
## A note: n (its number, never reused), frame and t (s) it's pinned to, text, status ("open" until
## Claude has done it: "done", with "reply" saying what changed), at (when it was written), shot (the
## still's file name), cam (the free camera's [x, y, z, yaw, pitch] if the Developer was looking from
## somewhere else, else absent).

var id := ""
var notes: Array = []


static func dir() -> String:
	return "user://cutscene_notes/" if OS.has_feature("template") else "res://data/cutscenes/notes/"


static func load_for(p_id: String) -> CutsceneNotes:
	var n := CutsceneNotes.new()
	n.id = p_id
	var p := dir() + p_id + ".json"
	if FileAccess.file_exists(p):
		var d = JSON.parse_string(FileAccess.get_file_as_string(p))
		if d is Dictionary:
			n.notes = d.get("notes", [])
	n.notes.sort_custom(func(a, b): return int(a["frame"]) < int(b["frame"]) or int(a["frame"]) == int(b["frame"]) and int(a["n"]) < int(b["n"]))
	return n


func save() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir()))
	var f := FileAccess.open(dir() + id + ".json", FileAccess.WRITE)
	if f == null:
		push_error("CutsceneNotes: can't write %s" % (dir() + id + ".json"))
		return
	f.store_string(JSON.stringify({"cutscene": id, "about": "The Developer's notes, frame by frame (scripts/cutscene_notes.gd).", "notes": notes}, " "))


func next_n() -> int:
	var n := 0
	for o: Dictionary in notes:
		n = maxi(n, int(o["n"]))
	return n + 1


## A new note at a frame (img: the frame's still, saved beside it). Returns it.
func add(frame: int, t: float, text: String, img: Image, cam = null) -> Dictionary:
	var n := next_n()
	var o := {"n": n, "frame": frame, "t": snappedf(t, 0.001), "text": text, "status": "open",
		"at": Time.get_datetime_string_from_system(false, true)}
	if img != null:
		var sd := dir() + id
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(sd))
		var fn := "note_%03d.png" % n
		if img.save_png(sd + "/" + fn) == OK:
			o["shot"] = id + "/" + fn
	if cam != null:
		o["cam"] = cam
	notes.append(o)
	notes.sort_custom(func(a, b): return int(a["frame"]) < int(b["frame"]) or int(a["frame"]) == int(b["frame"]) and int(a["n"]) < int(b["n"]))
	save()
	return o


func remove(n: int) -> void:
	for i in notes.size():
		if int(notes[i]["n"]) == n:
			notes.remove_at(i)
			break
	save()


func set_status(n: int, status: String) -> void:
	for o: Dictionary in notes:
		if int(o["n"]) == n:
			o["status"] = status
	save()


func edit(n: int, text: String) -> void:
	for o: Dictionary in notes:
		if int(o["n"]) == n:
			o["text"] = text
	save()
