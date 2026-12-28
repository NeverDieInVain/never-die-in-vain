class_name TsfTerminal
extends RefCounted
## THE TSF TERMINAL (the lounge port, phase 9: docs/lobby_iso_port_plan.md): the hangar's way into your machine's
## loadout, paint and cockpit keepsakes, shared by the old lounge's hangar and the iso base's. Since 2026-11-16 (the
## Developer: "rehaul the hangar customisation bit") it opens THE TSF HANGAR, scripts/loadout_editor.gd: the machine big
## in the middle, the slots round it, LOADOUT / PAINT / COCKPIT tabs. This side saves each change to the pilot, repaints
## the TSF in the bay and tells the wing. The world (the lobby) answers _say / _close_panel, `panel`, `tsf` (the
## MechSprite in the bay, hidden while the editor's up) and `tsf_console` (the workbench console, or null); its UI layer
## is `_ui` (the base) or `ui` (the old lounge).

const PAINT_MAIN := ["#d6d4c7", "#e8e6e0", "#9aa3a8", "#6f8fb5", "#3a4a5e", "#5f6b4e", "#6a7a4a", "#c9b27a", "#a02420", "#7a2a2a", "#55307a", "#3a3f47", "#2a2a2e"]
const PAINT_TRIM := ["#2b3347", "#262e3c", "#1e1e22", "#16181c", "#1e1a24", "#4a4a52", "#5a4a32", "#2a3020", "#2f6a3a", "#2c5aa0", "#b03a2e", "#c9a227", "#d06a1a"]
const PAINT_ACCENT := ["#b81f1a", "#c0392b", "#e8e6e0", "#d4ad2a", "#d0c040", "#e08a20", "#2c6ac0", "#20a0a0", "#3a9a5a", "#e88aa8", "#8a3a1a", "#6a7a8a", "#1e1e22"]

var L: Object
var liv := {}
var editor: LoadoutEditor


func _init(lobby: Object) -> void:
	L = lobby


func open() -> void:
	if Pilots.is_stand_in():
		L._say("TSF TERMINAL", "訓練機はホタル小隊の塗装のまま。\nHotaru Flight's trainers keep the flight's paint. (Paint and loadout come with your own pilot, after the prologue.)", 4.0)
		return
	liv = Pilots.livery()
	_tsf_panel()


## THE TSF HANGAR up (or brought to its LOADOUT tab if it already is).
func _tsf_panel(tab := "") -> void:
	if editor != null and is_instance_valid(editor) and L.panel == editor:
		editor.set_liv(liv)
		if tab != "":
			editor._show_tab(tab)
		return
	L._close_panel()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	editor = LoadoutEditor.new(liv, Net.my_slot)
	editor.set_meta("tsf", true)
	editor.set_meta("closable", true)
	if tab != "":
		editor.tab = tab
	editor.changed.connect(func(l: Dictionary): liv = l; _save())
	editor.closed.connect(func(): if L.panel == editor: L._close_panel())
	var layer = L.get("_ui") if L.get("_ui") != null else L.get("ui")
	(layer as Node).add_child(editor)
	L.panel = editor
	if L.tsf_console != null:
		L.tsf_console.busy = true
	var bay = L.tsf
	if bay != null:
		var was: bool = bay.visible
		bay.visible = false  # (the editor shows the machine itself)
		editor.tree_exiting.connect(func(): if is_instance_valid(bay): bay.visible = was)


## The COCKPIT tab, its photo list open.
func _photo_panel() -> void:
	_tsf_panel("cockpit")
	editor._photo_open = true
	editor.refresh()


## Save the livery to the pilot, repaint the TSF in the bay, tell the wing.
func _save() -> void:
	liv = Livery.normalize(liv)
	Pilots.set_livery(liv)
	if L.tsf != null:
		L.tsf.set_livery(liv, Net.my_slot)
	Net.tell_tsf(liv)


## (tests and the old entry points: a change from outside the editor, saved and shown)
func _tsf_apply() -> void:
	_save()
	if editor != null and is_instance_valid(editor):
		editor.set_liv(liv)


func _tsf_preset(i: int) -> void:
	var keep := {}
	for k in ["rifle", "pintle", "shield", "shield_side", "shield_kind", "hand_sword", "jump", "lights", "sweep", "sweep_v", "marks", "palette", "paint"]:
		keep[k] = liv.get(k)  # (a paint preset keeps the loadout and the fittings)
	liv = Livery.normalize(Livery.PRESETS[i][1])
	for k in keep:
		if keep[k] != null:
			liv[k] = keep[k]
	_tsf_apply()


func _tsf_set(key: String, value) -> void:
	liv[key] = value
	if key == "sweep":
		liv["sweep_v"] = 2  # (picked: kept, Livery.normalize)
	_tsf_apply()


func _tsf_decal(slot: String, decal: String) -> void:
	liv["decals"][slot] = decal
	_tsf_apply()


func _tsf_shield(on: bool, side: String) -> void:
	liv["shield"] = on
	liv["shield_side"] = side
	_tsf_apply()
