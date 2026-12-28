class_name TypingGuard
extends RefCounted
## One answer to "is a text field taking the keys": a LineEdit / TextEdit with keyboard focus (chat, the OS console, a
## name box, a mod field), or the pilot's type_hold up (Comms, the OS console). Direct key readers (radio wheel, tactical
## map, the base's E / G / R / X keys, F-keys) stand down while it's true. Cheap: the viewport's focus owner, no scene scan.
## (players 2026-12 "typing in chat drives the unit": a Chinese input method sends composition keys the LineEdit doesn't
## take, and they fell through to the game's key handlers.)


static func active() -> bool:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return false
	var g := tree.root.get_node_or_null("Game")
	var p = g.get("player") if g != null else null
	if p != null and is_instance_valid(p) and int(p.get("type_hold")) > 0:
		return true
	var f := tree.root.gui_get_focus_owner()
	if f == null:
		return false
	if f is LineEdit:
		return (f as LineEdit).editable and f.is_visible_in_tree()
	if f is TextEdit:
		return (f as TextEdit).editable and f.is_visible_in_tree()
	return false
