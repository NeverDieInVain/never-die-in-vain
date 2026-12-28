class_name LoadoutEditor
extends Control
## THE TSF HANGAR (the Developer 2026-11-16: "rehaul the hangar customisation bit ... the TSF more front and centre when
## editing ... RIGHT HAND = LEFT HAND = LEFT PINTLE = RIGHT PINTLE ="): your machine big in the middle of the screen
## (drag to turn it, the wheel to zoom; picking a slot swings the camera to that part), the options round it on tabs:
##   LOADOUT  the four slots, LEFT HAND / RIGHT HAND / LEFT PYLON / RIGHT PYLON, each a short list of what can go there,
##            plus GRIP (a hand-carried sword's two-handed grip) and PYLON GUN LAYOUT (forward / overhead) when they apply.
##   PAINT    presets, the player's own saved liveries (SavedLiveries, 0.7.8), armour / frame / accent colours, pattern,
##            lights, jump units.
##   DECALS   decals placed anywhere on the armour, the player's own images too (DecalEditor, 0.7.6).
##   COCKPIT  the keepsake photo on the right-hand wall and the pinup on the left.
## Every change is applied at once (the model rebuilt) and handed out through `changed` (the owner saves it: the lobby's
## TsfTerminal, which also tells the wing, or the play-test menu's LOADOUT). `closed` when DONE / Esc.
##
## The slots are a view over Livery's own keys: the hands over shield / shield_side / shield_kind / hand_sword /
## hand_empty / rifle (Livery.apply_loadout's per-hand "hands"; EMPTY: nothing in that hand, the Developer 2026-11-16),
## the two pylons over the "pintle" load read per side (Livery.pylon_sides / pylon_with): each pylon is picked on its own,
## the other never touched (the Developer 2026-11-16: "I want to select one pintle at a time, it currently does both").
## A GUN EACH HAND (list item 40, moistbobo's ask): each hand's gun card picks that hand's own one-handed gun (Livery "rifle" the
## right's, "rifle_l" the left's: Livery.gun_of); a two-handed gun takes both hands, and says so.
## THE EQUIPMENT PICKER (list item 87, moistbobo's ask): the hands', pylons', extra arms' and racks' cards open a window of tiles
## over the hangar (scripts/equipment_picker.gd: tabs, search, favourites, the controller) instead of a list under the card;
## GRIP and PYLON GUN LAYOUT keep their short lists. Both are made from _entries(slot).

signal changed(liv: Dictionary)
signal closed

const SavedLiveries = preload("res://scripts/saved_liveries.gd")
const Saves := preload("res://scripts/named_saves.gd")
const WingLiveries := preload("res://scripts/wing_liveries.gd")

const CYAN := Color(0.45, 0.85, 1.0)
const AMBER := Color(1.0, 0.68, 0.2)
const DIM := Color(0.62, 0.8, 0.9)
const TEXT := Color(0.92, 0.95, 0.97)
const FAINT := Color(0.45, 0.58, 0.68)
const BG := Color(0.015, 0.035, 0.055, 0.86)
const BASE_H := 720.0  # (the layout's own units: 1280 x 720, scaled with the window's height)
const COL_W := 300.0
const TOP_H := 64.0
const FOOT_H := 28.0  # (what the side columns leave under them; FOOT_NARROW on a narrow window, where the middle's foot lines reach them)
const FOOT_NARROW := 56.0
const LIST_MIN := 120.0  # (an open slot's list is never squeezed under this)

## What each pylon offers (the 57 mm, obsolete, isn't: an old fit's still shows as it is till a pylon's picked).
const PYLON_ITEMS := ["p87", "sword", "none"]
const PYLON_NAMES := {"p87": "AC TYPE 87-P", "ac57": "57 MM AUTOCANNON", "sword": "TYPE-79 SWORD", "none": "EMPTY"}
const PYLON_SHORT := {"p87": "87-P", "ac57": "57 MM", "sword": "TYPE-79", "none": "EMPTY"}
const PYLON_ABOUT := {"p87": "Pylon machine gun", "ac57": "Heavy pylon cannon", "sword": "Stowed, drawn for close work", "none": "Nothing on this pylon"}


## THE PYLON GUNS (list item 6, moistbobo's ask): what a pylon offers: the 87-P, then every registry gun with a "pylon" block
## ("pg:<id>", Equipment.pylon_guns; a mod's gun a research tree locks waits), the sword, nothing.
static func pylon_items() -> Array:
	var out: Array = ["p87"]
	for id: String in Research.open_items("guns", Equipment.pylon_guns()):
		out.append("pg:" + id)
	return out + ["sword", "none"]


static func pylon_name(item: String) -> String:
	if item.begins_with("pg:"):
		return String(Equipment.gun(item.substr(3)).get("name", "?"))
	return String(PYLON_NAMES.get(item, item.to_upper()))


static func pylon_short(item: String) -> String:
	return pylon_name(item) if item.begins_with("pg:") else String(PYLON_SHORT.get(item, item.to_upper()))


static func pylon_about(item: String) -> String:
	if item.begins_with("pg:"):
		var a := String(Equipment.gun(item.substr(3)).get("about", ""))
		return a if a != "" else "Pylon gun"
	return String(PYLON_ABOUT.get(item, ""))
## A hand pick's one line (THE EQUIPMENT REGISTRY's "about": data/equipment/<category>/<id>.json); dflt when it gives none.
static func item_about(item: String, dflt := "") -> String:
	var it := Equipment.gun(item.substr(4)) if item.begins_with("gun:") else (Equipment.shield(item.substr(7)) if item.begins_with("shield:") else {})
	var a := String(it.get("about", ""))
	return a if a != "" else dflt
const SLOT_NAMES := {"hand_l": ["LEFT HAND", "左手"], "hand_r": ["RIGHT HAND", "右手"], "pylon_l": ["LEFT PYLON", "左兵装担架"],
	"pylon_r": ["RIGHT PYLON", "右兵装担架"], "grip": ["GRIP", "握り"], "sweep": ["PYLON GUN LAYOUT", "展開"], "rack": ["PAULDRON RACKS", "肩部兵装"],
	"aux_l": ["EXTRA LEFT PYLON", "左増設担架"], "aux_r": ["EXTRA RIGHT PYLON", "右増設担架"]}
const TABS := [["loadout", "LOADOUT", "兵装"], ["paint", "PAINT", "塗装"], ["advanced", "ADVANCED", "詳細塗装"], ["decals", "DECALS", "標識"], ["cockpit", "COCKPIT", "操縦席"], ["os", "OS", "機体制御"]]

var liv := {}
var number := 4
var subtitle := ""  # (a line under the title: who it's for, where it's saved)
var tab := "loadout"
var _open := ""  # the slot whose list is open ("" none)
var _note := ""  # the last pick's side effect ("SHIELD SWAPPED ...")
var _note_t := 0.0
var _photo_open := false
var _del := ""  # the saved livery whose X was pressed once (again: it goes)
var _typed := ""  # (the name being typed for a new one, kept over a refresh)
var wing_rows := true  # (PAINT's WINGMATES)

# --- the 3D view ---
var _vpc: SubViewportContainer
var _vp: SubViewport
var _cam: Camera3D
var _holder: Node3D
var mech: MechModel
var _built := {}
const TRIED_MAX := 3
var _tried: Array = []  # what the last few machines built here added to the model's caches: let go after that, or a colour picker's worth of colours (11 MB each) stays till the game's closed
var dec: DecalEditor  # (the DECALS tab)
const PaintEditor := preload("res://scripts/paint_editor.gd")
var adv: PaintEditor  # (the ADVANCED tab)
var os_tab := preload("res://scripts/os_config.gd").new(self)  # (the OS tab: the TSF OS's pylon settings and presets)
const EquipmentPicker := preload("res://scripts/equipment_picker.gd")
const PICKER_SLOTS := ["hand_l", "hand_r", "pylon_l", "pylon_r", "aux_l", "aux_r", "rack"]  # (the slots that pick in THE EQUIPMENT PICKER)
var _gear: EquipmentPicker  # (made at its first use)
const STILL_AFTER := 0.8  # s of idle before the machine is stopped, on the tabs that point at its armour
var _still_t := 0.0
var _away: Array = []  # the weapons' nodes hidden for now
var _yaw := PI - 0.45
var _pitch := 0.16
var _dist := 50.0
var _target := Vector3(0, 9.0, 0)
var _yaw_to := PI - 0.45
var _pitch_to := 0.16
var _dist_to := 50.0
var _focus := ""  # the part the camera looks at ("" the whole machine)
var _dragging := false
var _pan := Vector3.ZERO  # Ctrl + middle drag: the view slid sideways (R puts it back)
var _panning := false
var _t := 0.0

# --- the UI ---
var _root: Control  # (BASE_H units, scaled)
var _left: VBoxContainer
var _right: VBoxContainer
var _tabs_box: HBoxContainer
var _note_label: Label
var _summary: Label
var _hint: Label
const StatChart := preload("res://scripts/stat_chart.gd")
var _chart: StatChart  # (LOADOUT: the picked machine's PERFORMANCE chart)
var _lines: Control  # (the leader line from the open slot's card to its part)
var _cards := {}  # slot -> its card (the leader line's start)
var _list: ScrollContainer  # (the open slot's list: as tall as the screen leaves it, scrolled past that: _fit_list)
var _list_at := -1  # (how far down it was, kept over a pick's refresh; -1: just opened, the fitted one brought into view)


func _init(p_liv: Dictionary, p_number := 4) -> void:
	liv = Livery.normalize(p_liv)
	number = p_number
	dec = DecalEditor.new(self)
	tree_exiting.connect(dec.leave)
	adv = PaintEditor.new(self)
	tree_exiting.connect(adv.leave)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_view()
	_build_ui()


func _ready() -> void:
	resized.connect(_layout)
	_layout()
	_rebuild_model()
	refresh()
	_set_view_for_tab(true)
	# (A fit saved before the two-handed rule, the Support beside a shield / sword / empty hand: put right, as a pick would.)
	for i in 2:
		var it := hand_item(liv, i)
		var other := hand_item(liv, 1 - i)
		if not it.begins_with("gun:") and other.begins_with("gun:") and WeaponMeshes.two_handed(other.substr(4)):
			var r := with_hand(liv, i, it)
			_apply.call_deferred(r[0], r[1])
			break


# ============================================================ the slots over the livery

## What hand i (0 left, 1 right) holds as a pick: "gun:<rifle>", "sword", "shield:<kind>" or "empty".
static func hand_item(l: Dictionary, i: int) -> String:
	match Livery.hand_of(l, i):
		"sword":
			return "sword"
		"empty":
			return "empty"
		"shield":
			return "shield:" + MechV3.shield_kind(l)
	return "gun:" + Livery.gun_of(l, i)  # (each hand its own: list item 40)


static func item_name(item: String) -> String:
	if item.begins_with("gun:"):
		var gq := Equipment.gun(item.substr(4))  # (the registry's name; an old design's from TYPE_NAMES)
		if not gq.is_empty():
			return String(gq["name"])
		var k := WeaponMeshes.TYPES.find(item.substr(4))
		return String(WeaponMeshes.TYPE_NAMES[k]) if k >= 0 else item.substr(4).to_upper()
	if item.begins_with("shield:"):
		return String(Equipment.shield(item.substr(7)).get("name", "?")) + " SHIELD"
	if item == "sword":
		return "TYPE-79 SWORD"
	if item == "empty":
		return "EMPTY"
	return String(PYLON_NAMES.get(item, item.to_upper()))


## The picks the hands offer: every issued gun, the Type-79, every shield, nothing (guns and shields: THE EQUIPMENT
## REGISTRY's, modded ones after the game's).
static func hand_items() -> Array:
	var out := []
	for t: String in Research.open_items("guns", WeaponMeshes.issued()):  # (RESEARCH, list item 12: an item a mod's tree locks waits till it's researched)
		out.append("gun:" + t)
	out.append("sword")
	for k: String in Research.open_items("shields", Equipment.ids("shields")):
		out.append("shield:" + k)
	out.append("empty")
	return out


## The livery with hand i set to item: [new livery, what else it changed ("" nothing)].
static func with_hand(l: Dictionary, i: int, item: String) -> Array:
	var kinds := [_kind(hand_item(l, 0)), _kind(hand_item(l, 1))]
	var old: String = kinds[i]
	var o := 1 - i
	var note := ""
	var out := l.duplicate(true)
	var k := _kind(item)
	kinds[i] = k
	if k == "shield" and kinds[o] == "shield":
		kinds[o] = old if old != "shield" else "gun"  # (one shield: the hands swap)
		note = "%s NOW HOLDS THE %s" % [["LEFT HAND", "RIGHT HAND"][o], item_name(hand_item(l, i)) if kinds[o] != "gun" or old == "gun" else "GUN"]
	# (A GUN EACH HAND, list item 40: this hand's gun only, the other's kept; Livery.normalize keeps "rifle_l" while both carry guns)
	var guns := [Livery.gun_of(l, 0), Livery.gun_of(l, 1)]
	if k == "gun":
		var t := item.substr(4)
		guns[i] = t
		if kinds[o] == "gun" and WeaponMeshes.two_handed(String(guns[o])) and not WeaponMeshes.two_handed(t):
			guns[o] = t  # (both hands were on one two-handed gun: this one in the other hand too)
			note = "%s NOW HOLDS THE %s TOO" % [["LEFT HAND", "RIGHT HAND"][o], item_name(item)]
	elif k == "shield":
		out["shield_kind"] = item.substr(7)
	# A two-handed gun (the Type 87 Support: WeaponMeshes "two_hand") is one gun in both hands, never beside a shield, a
	# sword or an empty hand (the Developer 2026-12-01 18:45: "type 87 support in hand also a shield"). Picked: both hands
	# on it. The other hand given something else: that hand's gun goes back to the AC Type 87.
	if k == "gun" and WeaponMeshes.two_handed(String(guns[i])):
		note = "TWO-HANDED: THE %s TAKES BOTH HANDS" % item_name(item)
		kinds[o] = "gun"
		guns[o] = guns[i]
	elif k != "gun" and kinds[o] == "gun" and WeaponMeshes.two_handed(String(guns[o])):
		guns[o] = WeaponMeshes.DEFAULT_RIFLE
		note = "THE SUPPORT NEEDS BOTH HANDS: %s NOW HOLDS THE %s" % [["LEFT HAND", "RIGHT HAND"][o], item_name("gun:" + WeaponMeshes.DEFAULT_RIFLE)]
	out["rifle"] = guns[1]
	out["rifle_l"] = guns[0]
	out.erase("rifle_r")
	var grip :="two" if String(l.get("hand_sword", "")) == "two" and kinds[0] == "gun" and kinds[1] == "sword" else "one"
	out = Livery.apply_loadout(out, {"hands": {"left": kinds[0], "right": kinds[1], "grip": grip}})
	return [out, note]


static func _kind(item: String) -> String:
	return item.get_slice(":", 0)


## Whether the grip choice applies: a sword in the right hand, a gun in the left (Livery hand_sword "two").
static func grip_applies(l: Dictionary) -> bool:
	return hand_item(l, 1) == "sword" and _kind(hand_item(l, 0)) == "gun"


## Pylon i's pick: "p87", "pg:<id>" (a mod's gun in its place: Livery.pylon_gun), "ac57", "sword" or "none" (Livery.pylon_side, the
## 87-P named "p87" here).
static func pylon_item(l: Dictionary, i: int) -> String:
	var s := Livery.pylon_side(String(l.get("pintle", Livery.PINTLE_DEFAULT)), i)
	if s == "t87" and Livery.pylon_gun(l, i) != "":
		return "pg:" + Livery.pylon_gun(l, i)
	return "p87" if s == "t87" else (s if s in ["ac57", "sword"] else "none")


## The pylon load with pylon i holding item, the other pylon kept: [load key, the other pylon's item if it changed ("" kept)].
## (Only an old fit's obsolete 57 mm on the other pylon changes: no load pairs it with an 87-P, sword or nothing on this
## side bar its own old ones, so it's refitted to the 87-P.)
static func pylon_pick(l: Dictionary, i: int, item: String) -> Array:
	var side := "t87" if item == "p87" or item.begins_with("pg:") else item  # (a mod's pylon gun: the 87-P's load, its gun in "pylon_guns")
	var pin := String(l.get("pintle", Livery.PINTLE_DEFAULT))
	var other := Livery.pylon_side(pin, 1 - i)
	var pair := ["", ""]
	pair[i] = side
	pair[1 - i] = other
	var k := Livery.pylon_load(String(pair[0]), String(pair[1]))
	if k != "" and k in Livery.PINTLE_ISSUED or k == "bare":
		return [k, ""]
	pair[1 - i] = "t87"
	k = Livery.pylon_load(String(pair[0]), String(pair[1]))
	return [k, "p87"] if k != "" else ["", ""]


static func _pclass(item: String) -> String:
	return "gun" if item in ["p87", "ac57"] or item.begins_with("pg:") else item


## The fit in one line: "L  AC TYPE 87      R  TYPE-79 SWORD (2H)      PYLONS  87-P / TYPE-79".
static func summary(l: Dictionary) -> String:
	var two := String(l.get("hand_sword", "")) == "two"
	return "L  %s%s      R  %s%s      PYLONS  %s / %s" % [item_name(hand_item(l, 0)), " (HIP)" if two else "", item_name(hand_item(l, 1)), " (2H)" if two else "",
		pylon_short(pylon_item(l, 0)), pylon_short(pylon_item(l, 1))]


static func has_pylon_gun(l: Dictionary) -> bool:
	return _pclass(pylon_item(l, 0)) == "gun" or _pclass(pylon_item(l, 1)) == "gun"


static func no_pylons() -> bool:
	return bool((MechModel.RIGS.get(TsfCustom.base_of(MechModel.player_style()), {}) as Dictionary).get("no_pintles", false))


# ============================================================ applying

func set_liv(l: Dictionary) -> void:
	liv = Livery.normalize(l)
	_rebuild_model()
	refresh()


func _apply(l: Dictionary, note := "") -> void:
	liv = Livery.normalize(l)
	if note != "":
		_note = note
		_note_t = 4.0
	_rebuild_model()
	changed.emit(liv)
	refresh()


## THE MACHINE (the Developer 2026-12-03: the F-15 "selectable by players from the hangar for now"): which TSF you fly, the
## SETTINGS' TSF MODEL (Game.set_tsf_model: saved, yours on every machine's screen: Net.style_of). The fit and the paint stay.
const MACHINES := [["f4", "TYPE-77 GEKISHIN  /  F-4J"], ["f15", "TYPE-89 KAGEROU  /  F-15J"], ["t94", "TYPE-94 SHIRANUI"],
	["a10k", "A-10 THUNDERBOLT II (TSA)"]]  # (list item 52: players kept trying to fly it; SETTINGS > TSF MODEL had it already)
func _pick_machine(st: String) -> void:
	if st == MechModel.style_default:
		return
	Game.set_tsf_model(st)
	_built = {}  # (the same livery on another machine: built again)
	_apply(liv)
	if _focus == "":
		_set_view_for_tab(false)  # (a taller machine: the camera further back)


func _pick_hand(i: int, item: String) -> void:
	var r := with_hand(liv, i, item)
	_apply(r[0], r[1])


func _pick_pylon(i: int, item: String) -> void:
	var r := pylon_pick(liv, i, item)
	if String(r[0]) == "":
		return
	var l := liv.duplicate(true)
	l["pintle"] = r[0]
	var pg := Livery.pylon_guns(liv)  # (THE PYLON GUNS, list item 6: this pylon's gun, the other's kept unless refitted)
	pg[i] = item.substr(3) if item.begins_with("pg:") else ""
	if String(r[1]) != "":
		pg[1 - i] = ""
	l["pylon_guns"] = pg
	_apply(l, ("%s: THE OLD 57 MM REFITTED TO THE %s" % [["LEFT PYLON", "RIGHT PYLON"][1 - i], PYLON_NAMES[r[1]]]) if String(r[1]) != "" else "")


func _pick_grip(two: bool) -> void:
	_apply(Livery.apply_loadout(liv, {"hands": {"left": "gun", "right": "sword", "grip": "two" if two else "one"}}))


## THE EXTRA PYLON ARMS (AuxPylons): the sides this machine's data hangs an extra arm on ([] none: no rows).
static func aux_sides() -> Array:
	var st := MechModel.player_style()
	return AuxPylons.mounts_of(TsfCustom.base_of(st), st if TsfCustom.has(st) else "").map(func(m): return int(m["side"]))


func _pick_aux(side: int, s: String) -> void:
	var l := liv.duplicate(true)
	var cur = l.get("aux_pylons", null)
	var ax: Array = (cur as Array).duplicate() if cur is Array and (cur as Array).size() == 2 else ["same", "same"]
	ax[side] = s
	ax = AuxPylons.clean_loads(ax)
	if ax.is_empty():
		l.erase("aux_pylons")
	else:
		l["aux_pylons"] = ax
	_apply(l)


static func _aux_load(l: Dictionary, side: int) -> String:
	var ax = l.get("aux_pylons", null)
	return String(ax[side]) if ax is Array and (ax as Array).size() == 2 else "same"


## THE PAULDRON RACKS (list item 32): a slot only on a machine whose data gives it mounts, with a mod's rack to fit.
static func rack_slot() -> bool:
	var st := MechModel.player_style()
	return PauldronRack.fits(TsfCustom.base_of(st), st if TsfCustom.has(st) else "")


func _pick_rack(id: String) -> void:
	var l := liv.duplicate(true)
	if id == "":
		l.erase("rack")
	else:
		l["rack"] = id
	_apply(l)


func _pick_sweep(s: String) -> void:
	var l := liv.duplicate(true)
	l["sweep"] = s
	l["sweep_v"] = 2
	_apply(l)


func _set_key(key: String, value) -> void:
	var l := liv.duplicate(true)
	l[key] = value
	_apply(l)


func _preset(i: int) -> void:
	var l := Livery.normalize(Livery.PRESETS[i][1])
	for k in ["rifle", "pintle", "shield", "shield_side", "shield_kind", "hand_sword", "hand_empty", "jump", "lights", "sweep", "sweep_v"]:
		l[k] = liv.get(k)  # (a paint preset keeps the loadout and the fittings)
	for k in ["marks", "palette", "paint", "rifle_l", "rack", "aux_pylons"]:
		if liv.has(k):
			l[k] = liv[k]  # (and the decals placed by hand: STANDARD MARKINGS on the DECALS tab puts the preset's on; and the paint by part: CLEAR ALL on the ADVANCED tab)
	_apply(l)


func _decal(slot: String, d: String) -> void:
	var l := liv.duplicate(true)
	l["decals"][slot] = d
	_apply(l)


# ============================================================ the 3D view

func _build_view() -> void:
	_vpc = SubViewportContainer.new()
	_vpc.stretch = true
	_vpc.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vpc.mouse_filter = Control.MOUSE_FILTER_STOP
	_vpc.gui_input.connect(_view_input)
	add_child(_vpc)
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vpc.add_child(_vp)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.03, 0.045, 0.06)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.62, 0.68, 0.78)
	e.ambient_light_energy = 0.55
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.fog_enabled = true
	e.fog_light_color = Color(0.03, 0.045, 0.06)
	e.fog_density = 0.006
	env.environment = e
	_vp.add_child(env)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-42, -28, 0)
	key.light_energy = 1.15
	key.shadow_enabled = true
	key.directional_shadow_max_distance = 80.0
	_vp.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-20, 150, 0)
	fill.light_energy = 0.35
	fill.light_color = Color(0.7, 0.8, 1.0)
	_vp.add_child(fill)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-10, 200, 0)
	rim.light_energy = 0.45
	rim.light_color = Color(0.55, 0.85, 1.0)
	_vp.add_child(rim)
	_vp.add_child(_floor())
	_holder = Node3D.new()
	_vp.add_child(_holder)
	_cam = Camera3D.new()
	_cam.fov = 30.0
	_cam.near = 0.5
	_cam.far = 400.0
	_vp.add_child(_cam)
	_cam.current = true


## The hangar floor: a dark deck with a faint cyan grid and the bay's ring round the machine's feet, fading out.
func _floor() -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(160, 160)
	m.mesh = pm
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = wp.xz;
	float r = length(p);
	vec2 g = abs(fract(p / 4.0 - 0.5) - 0.5) / fwidth(p / 4.0);
	float grid = 1.0 - min(min(g.x, g.y), 1.0);
	float ring = 1.0 - min(abs(r - 9.0) / fwidth(r) / 1.5, 1.0);
	float ring2 = 1.0 - min(abs(r - 9.6) / fwidth(r) / 1.0, 1.0);
	float fade = 1.0 - smoothstep(10.0, 62.0, r);
	vec3 base = vec3(0.035, 0.05, 0.065);
	vec3 col = base + vec3(0.25, 0.55, 0.7) * grid * 0.16 * fade + vec3(0.45, 0.85, 1.0) * (ring * 0.5 + ring2 * 0.22) * fade;
	col += vec3(0.05, 0.09, 0.12) * (1.0 - smoothstep(0.0, 9.0, r));
	ALBEDO = col;
	ALPHA = clamp(fade * 1.2, 0.0, 1.0);
}"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m


func _rebuild_model() -> void:
	if mech != null and _built == liv:
		return
	var out := mech != null and mech.pintles_out
	if mech != null:
		mech.queue_free()
	_built = liv.duplicate(true)
	var kept := MechModel.mesh_caches()
	var had := kept.map(func(c: Dictionary): return c.duplicate())
	MechModel.keep_parts = true  # (so the ADVANCED tab can paint it as it stands)
	mech = MechModel.new(Color.WHITE, Color.WHITE, true, liv.duplicate(true), number)
	MechModel.keep_parts = false
	_tried.append(range(kept.size()).map(func(i: int): return kept[i].keys().filter(func(k): return not had[i].has(k))))
	if _tried.size() > TRIED_MAX:
		var old: Array = _tried.pop_front()
		for i in kept.size():
			for k in old[i]:
				kept[i].erase(k)
	mech.rotation.y = PI  # (the model faces -Z; turned to face +Z, the front view's camera)
	_holder.add_child(mech)
	mech.pintles_out = out
	_still_t = 0.0
	var were := not _away.is_empty()
	_away.clear()
	if were:
		_clear_view()  # (built again under a tab that has them away)


## The machine held still, every frame, for the tabs that point at its armour (DECALS, ADVANCED): its idle is let settle, then its
## _process stops, and the weapons are out of sight and out of the pointer's way. let_go() when the tab is left.
func hold_still(dt: float) -> void:
	_still_t += dt
	if _still_t > STILL_AFTER and mech.is_processing():
		mech.set_process(false)
		_clear_view()


func _clear_view() -> void:
	var all: Array = Array(mech.rifles) + [mech.sword_node(), mech.sword2_node(), mech.style_state.get("v3_shield")]
	for pm: Dictionary in mech.style_state.get("v3_pint", []):
		all.append(pm.get("base"))
	for n in all:
		if n is Node3D and (n as Node3D).visible and not n in _away:
			(n as Node3D).visible = false
			_away.append(n)


func let_go() -> void:
	for n in _away:
		if is_instance_valid(n):
			(n as Node3D).visible = true
	_away.clear()
	_still_t = 0.0
	if mech != null and is_instance_valid(mech):
		mech.set_process(true)


func _process(dt: float) -> void:
	_t += dt
	if mech != null:
		mech.throttle = 0.0
		mech.stance = 0.0
		mech.pintles_out = tab == "loadout" and _open == "sweep"  # (the guns out to show the layout; otherwise stowed, as they ride)
	var goal := Vector3(0, 9.5, 0)
	if _focus != "" and mech != null and mech.is_inside_tree():
		var p := mech.part_world(_focus)
		if p != Vector3.INF:
			goal = goal.lerp(p, 0.6)
	var k := minf(1.0, dt * 5.0)
	_target = _target.lerp(goal + _pan, k)
	_yaw = lerp_angle(_yaw, _yaw_to, k)
	_pitch = lerpf(_pitch, _pitch_to, k)
	_dist = lerpf(_dist, _dist_to, k)
	var dir := Vector3(sin(_yaw) * cos(_pitch), sin(_pitch), cos(_yaw) * cos(_pitch))
	_cam.global_position = _target + dir * _dist
	_cam.look_at(_target, Vector3.UP)
	if _note_t > 0.0:
		_note_t -= dt
		_note_label.modulate.a = clampf(_note_t, 0.0, 1.0)
	dec.tick(dt)
	adv.tick(dt)
	_lines.queue_redraw()


## The camera for a slot: [part, yaw, pitch, distance] (yaw PI is behind the machine, the pilot's own left on the left).
const VIEWS := {"hand_l": ["l_arm", PI - 0.95, 0.14, 34.0], "hand_r": ["r_arm", PI + 0.95, 0.14, 34.0],
	"pylon_l": ["l_pintle", PI - 0.55, 0.42, 32.0], "pylon_r": ["r_pintle", PI + 0.55, 0.42, 32.0],
	"grip": ["r_arm", PI + 0.7, 0.12, 34.0], "sweep": ["back", PI - 0.4, 0.35, 40.0], "rack": ["back", PI - 0.6, 0.3, 38.0],
	"aux_l": ["back", PI - 0.75, 0.38, 42.0], "aux_r": ["back", PI + 0.75, 0.38, 42.0]}


func _set_view_for_slot(slot: String) -> void:
	if VIEWS.has(slot):
		var v: Array = VIEWS[slot]
		_focus = v[0]
		_yaw_to = v[1]
		_pitch_to = v[2]
		_dist_to = v[3]
	else:
		_set_view_for_tab(false)


func _set_view_for_tab(snap: bool) -> void:
	_focus = ""
	match tab:
		"loadout":
			_yaw_to = PI - 0.45
			_pitch_to = 0.16
		"paint", "advanced", "decals":
			_yaw_to = 0.55
			_pitch_to = 0.12
		_:
			_yaw_to = 0.0
			_pitch_to = 0.12
	_dist_to = 53.0 if TsfCustom.base_of(MechModel.style_default) == "t94" else 46.0  # (the Shiranui's antennas 2 m over the others' heads: clear of the title bar)
	if snap:
		_yaw = _yaw_to
		_pitch = _pitch_to
		_dist = _dist_to


func _view_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_MIDDLE:
		_panning = (e as InputEventMouseButton).pressed and (e as InputEventMouseButton).ctrl_pressed
		return
	if e is InputEventMouseMotion and _panning:
		var mm := e as InputEventMouseMotion
		var sc := _dist * 0.0016
		_pan = (_pan - _cam.global_basis.x * mm.relative.x * sc + _cam.global_basis.y * mm.relative.y * sc).limit_length(30.0)
		return
	if (tab == "decals" and dec.view_input(e)) or (tab == "advanced" and adv.view_input(e)):
		return
	if e is InputEventMouseButton:
		var mb := e as InputEventMouseButton
		if mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			_dragging = mb.pressed
			if mb.pressed and _open != "":
				_open = ""  # (a click on the machine closes the open list)
				refresh()
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_dist_to = maxf(12.0, _dist_to * 0.88)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_dist_to = minf(80.0, _dist_to / 0.88)
		if mb.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			get_viewport().set_input_as_handled()  # (the wheel is the hangar's: not the base's behind it)
	elif e is InputEventMouseMotion and _dragging:
		var mm := e as InputEventMouseMotion
		_yaw_to -= mm.relative.x * 0.008
		_pitch_to = clampf(_pitch_to + mm.relative.y * 0.005, -0.15, 1.1)
		_yaw = _yaw_to
		_pitch = _pitch_to


func _input(e: InputEvent) -> void:
	if XinbaMake.board_open():
		return
	if not is_visible_in_tree():
		return
	var f := get_viewport().gui_get_focus_owner()
	if f is LineEdit and is_ancestor_of(f):  # (a name being typed: its letters aren't the hangar's keys)
		if e is InputEventKey and e.pressed and (e as InputEventKey).physical_keycode == KEY_ESCAPE:
			f.release_focus()
			get_viewport().set_input_as_handled()
		elif e is InputEventMouseButton and e.pressed and not f.get_global_rect().has_point((e as InputEventMouseButton).global_position):
			f.release_focus()
		return
	if e is InputEventKey and ((tab == "decals" and dec.key(e as InputEventKey)) or (tab == "advanced" and adv.key(e as InputEventKey))):
		get_viewport().set_input_as_handled()
		return
	if e is InputEventKey and e.pressed and not e.echo:
		match (e as InputEventKey).physical_keycode:
			KEY_ESCAPE:
				if _open != "" or _photo_open:
					_open = ""
					_photo_open = false
					_set_view_for_tab(false)
					refresh()
				else:
					closed.emit()
				get_viewport().set_input_as_handled()
			KEY_Q, KEY_E:
				var i := TABS.map(func(t): return t[0]).find(tab)
				_show_tab(String(TABS[posmod(i + (1 if (e as InputEventKey).physical_keycode == KEY_E else -1), TABS.size())][0]))
				get_viewport().set_input_as_handled()
			KEY_R:  # (free on every tab: the paint and decal keys are digits, WASD, Q / E)
				_pan = Vector3.ZERO
				if VIEWS.has(_open):
					_set_view_for_slot(_open)
				else:
					_set_view_for_tab(false)
				get_viewport().set_input_as_handled()
			KEY_F:
				_yaw_to = 0.0
				get_viewport().set_input_as_handled()
			KEY_B:
				_yaw_to = PI
				get_viewport().set_input_as_handled()


# ============================================================ the UI

func _build_ui() -> void:
	# a soft vignette over the view, the panels read against it
	var vig := ColorRect.new()
	vig.set_anchors_preset(Control.PRESET_FULL_RECT)
	vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
void fragment() {
	vec2 c = UV - 0.5;
	float side = smoothstep(0.18, 0.5, abs(c.x)) * 0.55;
	float vig = smoothstep(0.45, 0.95, length(c * vec2(1.2, 1.0))) * 0.6;
	float scan = 0.035 * (0.5 + 0.5 * sin(FRAGCOORD.y * 3.14159));
	COLOR = vec4(0.0, 0.01, 0.02, clamp(side + vig + scan, 0.0, 0.9));
}"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	vig.material = mat
	add_child(vig)
	_lines = Control.new()
	_lines.set_anchors_preset(Control.PRESET_FULL_RECT)
	_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lines.draw.connect(_draw_lines)
	add_child(_lines)
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	# the top bar: title, tabs, DONE
	var bar := PanelContainer.new()
	var bsb := StyleBoxFlat.new()
	bsb.bg_color = Color(0.01, 0.025, 0.04, 0.9)
	bsb.border_color = Color(CYAN, 0.35)
	bsb.border_width_bottom = 1
	bar.add_theme_stylebox_override("panel", bsb)
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar.offset_bottom = TOP_H - 8.0
	_root.add_child(bar)
	var title := VBoxContainer.new()
	title.position = Vector2(24, 8)
	title.add_theme_constant_override("separation", 0)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(title)
	var tr := HBoxContainer.new()
	tr.add_theme_constant_override("separation", 10)
	tr.add_child(_label("TSF HANGAR", 22, CYAN))
	var tj := _label("機体整備", 14, Color(CYAN, 0.6))
	tj.size_flags_vertical = Control.SIZE_SHRINK_END
	tr.add_child(tj)
	title.add_child(tr)
	var sub := _label(subtitle, 11, Color(AMBER, 0.85))
	sub.name = "Subtitle"
	title.add_child(sub)
	_tabs_box = HBoxContainer.new()
	_tabs_box.add_theme_constant_override("separation", 4)
	_tabs_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_tabs_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_tabs_box.offset_top = 6
	_root.add_child(_tabs_box)
	var done := _flat_button("DONE   [ESC]", 15, func(): closed.emit())
	done.name = "Done"
	done.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	done.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	done.offset_top = 12
	done.offset_right = -20
	_root.add_child(done)
	# the side columns
	_left = VBoxContainer.new()
	_left.add_theme_constant_override("separation", 8)
	_left.position = Vector2(24, TOP_H + 8)
	_left.custom_minimum_size = Vector2(COL_W, 0)
	_root.add_child(_left)
	_right = VBoxContainer.new()
	_right.add_theme_constant_override("separation", 8)
	_right.custom_minimum_size = Vector2(COL_W, 0)
	_root.add_child(_right)
	_chart = StatChart.new()
	_root.add_child(_chart)
	# the bottom: the fit in one line, the view's controls, a pick's side effect (on a dark band, over the machine's feet)
	var band := TextureRect.new()
	var bg := Gradient.new()
	bg.set_color(0, Color(0.01, 0.02, 0.03, 0.0))
	bg.set_color(1, Color(0.01, 0.02, 0.03, 0.88))
	var bt := GradientTexture2D.new()
	bt.gradient = bg
	bt.fill_from = Vector2(0, 0)
	bt.fill_to = Vector2(0, 1)
	bt.width = 4
	bt.height = 64
	band.texture = bt
	band.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	band.stretch_mode = TextureRect.STRETCH_SCALE
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	band.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	band.offset_top = -96
	_root.add_child(band)
	_root.move_child(band, 0)  # (behind the side columns: a long list's foot isn't darkened)
	_summary = _label("", 12, Color(DIM, 0.9))
	_summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_summary.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_summary.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_summary.offset_top = -48
	_summary.offset_bottom = -30
	_root.add_child(_summary)
	var hint := _label("", 11, Color(FAINT, 0.9))
	_hint = hint
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	hint.offset_top = -26
	hint.offset_bottom = -10
	_root.add_child(hint)
	_note_label = _label("", 14, AMBER)
	_note_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_note_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_note_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_note_label.offset_top = -76
	_note_label.offset_bottom = -54
	_note_label.modulate.a = 0.0
	_root.add_child(_note_label)


func _layout() -> void:
	if _root == null:
		return
	UiScale.fill_sharp(_vpc, size)
	var k := clampf(size.y / BASE_H, 0.6, 3.0)
	UiFrame.sharp(_root, k)
	_root.size = size / k
	# (each column back to its own width: a Control never shrinks by itself, so after the COCKPIT tab's 400 px right column the
	# LOADOUT cards stayed 400 wide from a place worked out for 300, past the screen's edge with their lines: the lead 2026-12-21)
	_left.size.x = _col_w(_left)
	_right.size.x = _col_w(_right)
	_right.position = Vector2(_root.size.x - 24.0 - _col_w(_right), TOP_H + 8)
	_fit_list()
	_chart.place(_left, _root.size)


## The open slot's list kept on screen (a player 2026-12-13, with many modded guns and shields: "dropdowns can't scroll, list
## content renders off screen"): whole when it fits over the foot lines with the cards under it, else cut to that and scrolled.
func _fit_list() -> void:
	if _list == null or not is_instance_valid(_list) or not _list.is_inside_tree():
		return
	var col := _right if _right.is_ancestor_of(_list) else _left
	var rest := col.get_combined_minimum_size().y - _list.get_combined_minimum_size().y
	var room := _root.size.y - col.position.y - (FOOT_H if _root.size.x >= 1100.0 else FOOT_NARROW) - rest
	var box := _list.get_child(0) as VBoxContainer
	var full := box.get_combined_minimum_size().y
	var h := minf(full, maxf(room, LIST_MIN))
	_list.custom_minimum_size.y = h
	col.size.y = 0.0  # (back to what it holds: a column doesn't shrink by itself)
	if _list_at < 0:
		var y := 0.0
		for o: Control in box.get_children():
			var oh := o.get_combined_minimum_size().y
			if o.has_meta("fitted"):
				_list_at = int(maxf(0.0, y - (h - oh) * 0.5))  # (the fitted one in the middle)
				break
			y += oh + box.get_theme_constant("separation")
	# (the bar's range now, not when the list is next laid out: put back in this frame, no flicker over a pick)
	var bar := _list.get_v_scroll_bar()
	bar.max_value = full
	bar.page = h
	_list.scroll_vertical = maxi(_list_at, 0)
	_list_at = _list.scroll_vertical


func _col_w(c: Control) -> float:
	return maxf(c.custom_minimum_size.x, c.get_combined_minimum_size().x)


func _show_tab(t: String) -> void:
	if tab == "decals" and t != tab:
		dec.leave()
	if tab == "advanced" and t != tab:
		adv.leave()
	tab = t
	_note_t = 0.0
	_note_label.modulate.a = 0.0
	_open = ""
	if _gear != null:
		_gear.shut()
	_photo_open = false
	_del = ""
	_set_view_for_tab(false)
	refresh()


## Everything round the machine, built again from the livery (cheap: a few dozen controls).
func refresh() -> void:
	if _root == null:
		return
	var sub := _root.find_child("Subtitle", true, false) as Label
	if sub:
		sub.text = subtitle if subtitle != "" else "TSF-%02d   pilot %s" % [number, String(Pilots.me.get("name", "-"))]
	for c in _tabs_box.get_children():
		c.queue_free()
	for t in TABS:
		_tabs_box.add_child(_tab_button(t[0], t[1], t[2]))
	for col in [_left, _right]:
		for c in col.get_children():
			col.remove_child(c)
			c.queue_free()
	_cards = {}
	_list = null
	_left.custom_minimum_size.x = COL_W
	_right.custom_minimum_size.x = COL_W
	_chart.show_machine(_machine() if tab == "loadout" else "")
	match tab:
		"loadout":
			_build_loadout()
		"paint":
			_build_paint()
		"advanced":
			adv.build_tab(_left, _right)
		"decals":
			dec.build_tab(_left, _right)
		"cockpit":
			_build_cockpit()
		"os":
			os_tab.build_tab(_left, _right)
	match tab:
		"decals":
			_summary.text = dec.status()
			_hint.text = dec.hint()
		"advanced":
			_summary.text = adv.status()
			_hint.text = adv.hint()
		_:
			_summary.text = summary(liv)
			_hint.text = "DRAG  turn      WHEEL  zoom      F / B  front / back      CTRL + MIDDLE DRAG  pan      R  reset view      Q / E  tabs      ESC  done"
	_note_label.text = _note
	_layout.call_deferred()
	if _gear != null and _gear.visible and _open != "" and _gear.slot == _open:  # (the livery changed under the open picker: its tiles say so)
		_gear.open(_open, SLOT_NAMES.get(_open, [_open.to_upper(), ""]), _entries(_open), true)


# --- LOADOUT ---

## The machine picked (one a mod's research tree locks: flown as the Gekishin).
func _machine() -> String:
	return MechModel.style_default if not Research.style_locked(MechModel.style_default) else MechModel.AI_STYLE


func _build_loadout() -> void:
	_left.add_child(_head("MACHINE", "機体"))
	var mf := VBoxContainer.new()
	mf.add_theme_constant_override("separation", 4)
	var cur := _machine()
	for row: Array in MACHINES + TsfCustom.ids().map(func(id): return [id, TsfCustom.name_of(id)]):  # (then every custom machine: mods, the TSF BUILDER)
		if not MechModel.in_build(String(row[0])) or Research.style_locked(String(row[0])):
			continue
		var b := _chip(String(row[1]), cur == String(row[0]), _pick_machine.bind(String(row[0])))
		b.custom_minimum_size = Vector2(COL_W, 26)
		mf.add_child(b)
	_left.add_child(mf)
	_stats_panel(_left, cur)
	_slot(_left, "hand_l")
	_slot(_left, "pylon_l")
	if grip_applies(liv):
		_slot(_left, "grip")
	_slot(_right, "hand_r")
	_slot(_right, "pylon_r")
	if has_pylon_gun(liv) and not no_pylons():
		_slot(_right, "sweep")
	if rack_slot():
		_slot(_right, "rack")
	for sd in aux_sides():
		_slot(_left if int(sd) == 0 else _right, "aux_l" if int(sd) == 0 else "aux_r")  # (THE EXTRA PYLON ARMS: a machine that has them)


## TSF STATS (list item 13; TsfStats.panel_rows): the picked machine's armour and main movement against the standard,
## read-only, always shown; a figure a mod has changed in amber.
func _stats_panel(col: VBoxContainer, id: String) -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 1)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for r: Array in TsfStats.panel_rows(id):
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var k := _label(String(r[0]), 11, Color(DIM, 0.75))
		k.custom_minimum_size = Vector2(66, 0)
		h.add_child(k)
		for fig: Array in r[3]:
			h.add_child(_label(String(fig[0]), 11, AMBER if bool(fig[1]) else TEXT))
		v.add_child(h)
	col.add_child(v)


## A slot: its card (what's fitted), and under it, while it's open, the list of what can go there.
func _slot(col: VBoxContainer, slot: String) -> void:
	var value := ""
	var detail := ""
	var disabled := ""
	match slot:
		"hand_l", "hand_r":
			var i := 0 if slot == "hand_l" else 1
			var it := hand_item(liv, i)
			value = item_name(it)
			if it.begins_with("shield:") and MechModel.is_a10(MechModel.player_style()):
				value = item_name("gun:" + Livery.gun_of(liv, i))  # (no Type-92 on the kitbash: MechV3.ASSETS; its rifle stays in that hand)
				detail = "No shield on this TSF: rifle carried"
			elif Livery.hand_of(liv, i) == "holstered":
				detail = "On the hip: both hands on the sword"
			elif it.begins_with("gun:"):
				detail = item_about(it, "Assault cannon")
			elif it == "sword":
				detail = "Drawn from the launch, no pylon"
			elif it == "empty":
				detail = "Nothing in this hand"
			else:
				detail = item_about(it, "Arm shield")
		"pylon_l", "pylon_r":
			var i := 0 if slot == "pylon_l" else 1
			value = pylon_name(pylon_item(liv, i))
			detail = pylon_about(pylon_item(liv, i))
			if MechModel.is_a10(MechModel.player_style()):
				value = String(A10Guns.GUN["name"])  # (its shoulder rotaries are its pylon guns, nothing else: list item 52, A10Guns.fit)
				disabled = "Fixed to the hull: rotaries only"
			elif no_pylons():
				disabled = "This TSF has no pylons"
		"grip":
			var two := String(liv.get("hand_sword", "")) == "two"
			value = "TWO-HANDED" if two else "ONE-HANDED"
			detail = "Rifle on the hip, both hands on the sword" if two else "Sword right, rifle left"
		"sweep":
			var fwd := String(liv.get("sweep", "forward")) == "forward"
			value = "FORWARD" if fwd else "OVERHEAD"
			detail = "Beside the hull, level" if fwd else "Carried over the shoulders"
		"aux_l", "aux_r":
			var ld := _aux_load(liv, 0 if slot == "aux_l" else 1)
			value = AuxPylons.load_name(ld)
			detail = "AUTO all round or FORWARD on the triggers: %s" % KeyBinds.short("aux_auto")
		"rack":
			var rk := Equipment.rack(String(liv.get("rack", "")))
			value = String(rk.get("name", "NONE"))
			detail = String(rk.get("about", "")) if not rk.is_empty() else "Nothing on the shoulders"
			if detail == "":
				detail = "%d a shoulder, salvo of %d" % [int(rk["missiles"]), int(rk["salvo"])]
	var card := _card(slot, value, detail, disabled)
	col.add_child(card)
	_cards[slot] = card
	if _open == slot and not slot in PICKER_SLOTS:
		col.add_child(_picker(slot))


func _toggle(slot: String) -> void:
	_open = "" if _open == slot else slot
	_list_at = -1
	if _open == "":
		_set_view_for_tab(false)
	else:
		_set_view_for_slot(slot)
	refresh()
	if _open in PICKER_SLOTS:
		_show_picker(_open)
	elif _gear != null:
		_gear.shut()


## THE EQUIPMENT PICKER for a slot (the camera already on its part).
func _show_picker(slot: String) -> void:
	if _gear == null:
		_gear = EquipmentPicker.new(self)
		_gear.chosen.connect(_gear_chosen)
		_gear.dismissed.connect(_gear_dismissed)
		_root.add_child(_gear)  # (last: over the columns and the bars)
	_gear.open(slot, SLOT_NAMES.get(slot, [slot.to_upper(), ""]), _entries(slot))


## A tile picked: the window shut and the pick fitted, the camera left on the part so the change is seen.
func _gear_chosen(e: Dictionary) -> void:
	_gear.shut()
	_open = ""
	if bool(e["current"]):
		refresh()
	else:
		(e["cb"] as Callable).call()


func _gear_dismissed() -> void:
	_open = ""
	_set_view_for_tab(false)
	refresh()


## A slot's short list under its card (GRIP, PYLON GUN LAYOUT; any slot's, from _entries).
func _picker(slot: String) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.01, 0.03, 0.05, 0.92)
	sb.border_color = Color(AMBER, 0.55)
	sb.border_width_left = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.set_content_margin_all(6)
	pc.add_theme_stylebox_override("panel", sb)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list = ScrollContainer.new()
	_list.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_list.add_child(box)
	_style_bar(_list.get_v_scroll_bar())
	_list.get_v_scroll_bar().value_changed.connect(_list_scrolled.bind(_list))
	pc.add_child(_list)
	for e: Dictionary in _entries(slot):
		box.add_child(_option(String(e["name"]), String(e["about"]), String(e["also"]), bool(e["current"]), String(e["why_not"]), e["cb"], String(e["node"])))
	return pc


## What a slot offers, one Dictionary a pick: "item", "id" (the search's), "name", "about", "also" (what else the pick changes),
## "current" (fitted), "why_not" (why it can't go: greyed), "cb" (fits it), "node" (its row's or tile's name: Opt_<item>), "tab" and
## "fav" (THE EQUIPMENT PICKER's: EquipmentPicker.tab_of / fav_of of "sort", the item its tab goes by; "" for a "nothing" pick).
func _entries(slot: String) -> Array:
	var out: Array = []
	var add := func(item: String, id: String, nm: String, about: String, also: String, current: bool, why_not: String, cb: Callable, node: String, sort: String) -> void:
		out.append({"item": item, "id": id, "name": nm, "about": about, "also": also, "current": current, "why_not": why_not, "cb": cb, "node": node,
			"tab": EquipmentPicker.tab_of(sort), "fav": EquipmentPicker.fav_of(sort)})
	match slot:
		"hand_l", "hand_r":
			var i := 0 if slot == "hand_l" else 1
			var cur := hand_item(liv, i)
			var other := hand_item(liv, 1 - i)
			for it: String in hand_items():
				if it.begins_with("shield:") and MechModel.is_a10(MechModel.player_style()):
					continue  # (the A-10: no shield mount, MechV3.ASSETS)
				var also := ""
				if it.begins_with("gun:") and other.begins_with("gun:") and other != it and WeaponMeshes.two_handed(it.substr(4)):
					also = "TWO-HANDED: TAKES BOTH HANDS"
				elif it.begins_with("gun:") and other.begins_with("gun:") and other != it and WeaponMeshes.two_handed(other.substr(4)):
					also = "ALSO: %s TO %s" % [["LEFT HAND", "RIGHT HAND"][1 - i], item_name(it)]  # (off the two-handed gun: a one-handed one each hand)
				elif it.begins_with("shield:") and other.begins_with("shield:"):
					also = "SWAPS WITH THE %s" % ["LEFT HAND", "RIGHT HAND"][1 - i]
				elif it.begins_with("gun:") and WeaponMeshes.two_handed(it.substr(4)) and not other.begins_with("gun:"):
					also = "TWO-HANDED: TAKES BOTH HANDS"
				elif not it.begins_with("gun:") and other.begins_with("gun:") and WeaponMeshes.two_handed(other.substr(4)):
					also = "ALSO: %s TO %s" % [["LEFT HAND", "RIGHT HAND"][1 - i], item_name("gun:" + WeaponMeshes.DEFAULT_RIFLE)]
				var about := item_about(it) if it.begins_with("gun:") else ("Drawn from the launch" if it == "sword" else ("Nothing in this hand" if it == "empty" else item_about(it, "Arm shield")))
				add.call(it, it.get_slice(":", 1) if it.contains(":") else it, item_name(it), about, also, it == cur, "", _pick_hand.bind(i, it), "Opt_" + it.replace(":", "_"), it)
		"pylon_l", "pylon_r":
			var i := 0 if slot == "pylon_l" else 1
			var cur := pylon_item(liv, i)
			for it: String in pylon_items():
				var r := pylon_pick(liv, i, it)
				var also := ("ALSO: %s OLD 57 MM TO THE %s" % [["LEFT PYLON", "RIGHT PYLON"][1 - i], PYLON_NAMES[r[1]]]) if String(r[1]) != "" else ""
				add.call(it, it.get_slice(":", 1) if it.contains(":") else it, pylon_name(it), pylon_about(it), also, it == cur, "" if String(r[0]) != "" else "No load fits", _pick_pylon.bind(i, it), "Opt_" + it.replace(":", "_"), it)
		"grip":
			var two := String(liv.get("hand_sword", "")) == "two"
			add.call("one", "one", "ONE-HANDED", "Sword right, rifle left", "", not two, "", _pick_grip.bind(false), "Opt_one", "")
			add.call("two", "two", "TWO-HANDED", "Both hands on the sword, rifle on the hip", "", two, "", _pick_grip.bind(true), "Opt_two", "")
		"sweep":
			var fwd := String(liv.get("sweep", "forward")) == "forward"
			add.call("forward", "forward", "FORWARD", "Gun arms beside the hull, level", "", fwd, "", _pick_sweep.bind("forward"), "Opt_forward", "")
			add.call("overhead", "overhead", "OVERHEAD", "Guns carried over the shoulders", "", not fwd, "", _pick_sweep.bind("overhead"), "Opt_overhead", "")
		"aux_l", "aux_r":
			var sd := 0 if slot == "aux_l" else 1
			var cur := _aux_load(liv, sd)
			add.call("same", "same", AuxPylons.load_name("same"), "Whatever the %s pylon carries" % ["left", "right"][sd], "", cur == "same", "", _pick_aux.bind(sd, "same"), "Opt_aux_same", "")
			add.call("t87", "t87", AuxPylons.load_name("t87"), "36 mm, 4,000 rounds", "", cur == "t87", "", _pick_aux.bind(sd, "t87"), "Opt_aux_t87", "p87")
			add.call("ac57", "ac57", AuxPylons.load_name("ac57"), "Armour-piercing, 120 rounds", "", cur == "ac57", "", _pick_aux.bind(sd, "ac57"), "Opt_aux_ac57", "ac57")
			for id: String in Research.open_items("guns", Equipment.pylon_guns()):
				add.call(id, id, AuxPylons.load_name(id), pylon_about("pg:" + id), "", cur == id, "", _pick_aux.bind(sd, id), "Opt_aux_" + id, "pg:" + id)
			add.call("empty", "empty", AuxPylons.load_name("empty"), "Nothing on this arm", "", cur == "empty", "", _pick_aux.bind(sd, "empty"), "Opt_aux_empty", "")
		"rack":
			var cur := String(liv.get("rack", ""))
			add.call("", "none", "NONE", "Nothing on the shoulders", "", cur == "", "", _pick_rack.bind(""), "Opt_rack_none", "")
			for id: String in Research.open_items("racks", Equipment.ids("racks")):
				var rk := Equipment.rack(id)
				var about := String(rk.get("about", ""))
				add.call(id, id, String(rk["name"]), about if about != "" else "Missile rack", "SALVO: %s" % KeyBinds.short("rack_fire"), cur == id, "", _pick_rack.bind(id), "Opt_rack_" + id, "rack:" + id)
	return out


func _list_scrolled(v: float, of: ScrollContainer) -> void:
	if of == _list and _list_at >= 0:  # (not before it's placed: _fit_list)
		_list_at = int(v)


## The list's scroll bar: a thin cyan one, amber while it's held.
func _style_bar(sb: ScrollBar) -> void:
	for k: Array in [["scroll", Color(CYAN, 0.08)], ["scroll_focus", Color(CYAN, 0.08)], ["grabber", Color(CYAN, 0.45)], ["grabber_highlight", Color(CYAN, 0.8)], ["grabber_pressed", AMBER]]:
		var s := StyleBoxFlat.new()
		s.bg_color = k[1]
		s.content_margin_left = 3
		s.content_margin_right = 3
		sb.add_theme_stylebox_override(k[0], s)


# --- PAINT ---

func _build_paint() -> void:
	_left.add_child(_head("PRESETS", "塗装見本"))
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 4)
	g.add_theme_constant_override("v_separation", 4)
	for i in Livery.PRESETS.size():
		var b := _chip(String(Livery.PRESETS[i][0]), _is_preset(i), _preset.bind(i))
		b.custom_minimum_size = Vector2(COL_W * 0.5 - 2.0, 26)
		g.add_child(b)
	_left.add_child(g)
	_build_mine()
	_left.add_child(_head("PATTERN", "迷彩"))
	var pf := HFlowContainer.new()
	pf.add_theme_constant_override("h_separation", 4)
	pf.add_theme_constant_override("v_separation", 4)
	for i in Livery.PATTERNS.size():
		pf.add_child(_chip(Livery.PATTERN_NAMES[i], liv["pattern"] == Livery.PATTERNS[i], _set_key.bind("pattern", Livery.PATTERNS[i])))
	_left.add_child(pf)
	_left.add_child(_head("LIGHTS", "灯火"))
	var lf := HBoxContainer.new()
	lf.add_theme_constant_override("separation", 4)
	for lk: String in Livery.LIGHTS:
		var sw := _swatch(Color(String(Livery.LIGHTS[lk])), String(liv.get("lights", Livery.LIGHTS_DEFAULT)) == lk, _set_key.bind("lights", lk))
		sw.tooltip_text = lk.to_upper()
		sw.custom_minimum_size = Vector2(32, 22)
		lf.add_child(sw)
	_left.add_child(lf)
	_left.add_child(_head("JUMP UNITS", "跳躍ユニット"))
	var jf := HBoxContainer.new()
	jf.add_theme_constant_override("separation", 4)
	var plain := String(liv.get("jump", "detail")) == "plain"
	jf.add_child(_chip("DETAILED", not plain, _set_key.bind("jump", "detail")))
	jf.add_child(_chip("PLAIN", plain, _set_key.bind("jump", "plain")))
	_left.add_child(jf)
	for row in [["ARMOUR", "装甲", TsfTerminal.PAINT_MAIN, "main"], ["FRAME / TRIM", "フレーム", TsfTerminal.PAINT_TRIM, "trim"], ["ACCENT", "差し色", TsfTerminal.PAINT_ACCENT, "accent"]]:
		_right.add_child(_head(row[0], row[1]))
		var sg := GridContainer.new()
		sg.columns = 7
		sg.add_theme_constant_override("h_separation", 4)
		sg.add_theme_constant_override("v_separation", 4)
		for c: String in row[2]:
			var sw := _swatch(Color.html(c), Color.html(c).is_equal_approx(Livery.col(liv, row[3])), _set_key.bind(row[3], c))
			sw.custom_minimum_size = Vector2(39, 20)
			sg.add_child(sw)
		_right.add_child(sg)
	if mech != null and PaintEditor.TsfPaint.has_own(mech):
		_right.add_child(_small("This TSF has its own textures. To put these colours on it, use the ADVANCED tab."))
	if wing_rows:
		_build_wing()
	if mech != null and mech.style_state.has("v3_dest"):
		return  # (its decals have a tab of their own)
	_right.add_child(_head("DECALS", "標識"))  # (the oldest models: the fixed slots)
	var dg := GridContainer.new()
	dg.columns = 2
	dg.add_theme_constant_override("h_separation", 8)
	dg.add_theme_constant_override("v_separation", 3)
	for i in Livery.SLOTS.size():
		var slot: String = Livery.SLOTS[i]
		var l := _label(Livery.SLOT_NAMES[i], 12, DIM)
		l.custom_minimum_size = Vector2(96, 0)
		dg.add_child(l)
		var ob := OptionButton.new()
		ob.name = "Decal_" + slot  # (tests find it: the hangar test's decal list)
		_style_option(ob)
		ob.custom_minimum_size = Vector2(COL_W - 104.0, 24)
		for n in Livery.DECAL_NAMES:
			ob.add_item(n)
		ob.selected = maxi(Livery.DECALS.find(String(liv["decals"].get(slot, "none"))), 0)
		ob.item_selected.connect(func(k: int): _decal(slot, Livery.DECALS[k]))
		dg.add_child(ob)
	_right.add_child(dg)


## MY LIVERIES: the saved ones, two a row (a click puts one on; X, then X again, deletes it), and a name to save this one under.
func _build_mine() -> void:
	_left.add_child(_head("MY LIVERIES", "自作塗装"))
	var mine := SavedLiveries.all()
	if not mine.is_empty():
		var g := GridContainer.new()
		g.columns = 2
		g.add_theme_constant_override("h_separation", 4)
		g.add_theme_constant_override("v_separation", 4)
		for e: Dictionary in mine:
			var nm := String(e["name"])
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 2)
			var b := _chip(nm, SavedLiveries.worn(liv, e["liv"]), _wear.bind(nm))
			b.name = "Wear"
			b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED  # (the player's own words)
			b.tooltip_text = nm
			b.clip_text = true
			b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			b.custom_minimum_size = Vector2(COL_W * 0.5 - 28.0, 26)
			row.add_child(b)
			var x := _chip("X", _del == nm, _delete_mine.bind(nm))
			x.name = "Delete"
			x.tooltip_text = "Delete this livery"
			x.custom_minimum_size = Vector2(24, 26)
			row.add_child(x)
			g.add_child(row)
		_left.add_child(g)
	_left.add_child(_name_row("LiveryName", Lang.t("name this livery"), _typed, SavedLiveries.index_of, func(t: String): _typed = t, _save_mine))


## WINGMATES: a list a pilot, and one for all of them: their own paint, or any of MY LIVERIES (WingLiveries).
func _build_wing() -> void:
	_right.add_child(_head("WINGMATES", "僚機"))
	if Net.role == "client":
		_right.add_child(_small("The host picks the wing's paint."))
		return
	if PilotGen.roster().is_empty():
		PilotGen.ensure()
	var crew := WingLiveries.crew()
	if SavedLiveries.all().is_empty() and not crew.any(func(m): return m.has(WingLiveries.KEY)):
		_right.add_child(_small("Save a livery under MY LIVERIES, then put it on a wingmate here."))
		return
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 3)
	_wing_row(g, "WHOLE WING", crew)
	for m: Dictionary in crew:
		_wing_row(g, PilotGen.shown_callsign(m), [m])
	var room := 300.0 if mech != null and mech.style_state.has("v3_dest") else 118.0  # (the oldest models' decal lists come under it)
	if g.get_combined_minimum_size().y > room:
		var sc := ScrollContainer.new()
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		sc.custom_minimum_size = Vector2(COL_W, room)
		sc.add_child(g)
		_right.add_child(sc)
	else:
		_right.add_child(g)
	_right.add_child(_small("Worn in sorties, not in story missions. Decals and painted parts only show on the TSF they were made on."))


func _wing_row(g: GridContainer, title: String, who: Array) -> void:
	var one := who.size() == 1
	var l := _label(title, 12, DIM)
	l.custom_minimum_size = Vector2(96, 0)
	l.clip_text = true
	g.add_child(l)
	var ob := OptionButton.new()
	ob.name = "Wing_" + (String(who[0]["id"]) if one else "all")
	_style_option(ob)
	ob.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED  # (the player's own words)
	ob.custom_minimum_size = Vector2(COL_W - 104.0, 24)
	ob.clip_text = true
	ob.fit_to_longest_item = false
	ob.add_item(Lang.t("DEFAULT"))
	var picks := [""]
	var worn := []  # what each of them has on: a place in the list
	var had := []
	for e: Dictionary in SavedLiveries.all():
		ob.add_item(String(e["name"]))
		picks.append(String(e["name"]))
		had.append(WingLiveries.entry(String(e["name"]), e["liv"]))
	for m: Dictionary in who:
		var at := 0
		if m.has(WingLiveries.KEY):
			at = had.find(m[WingLiveries.KEY]) + 1
			if at == 0 and one:  # (one that's been deleted since: still on them)
				ob.add_item(WingLiveries.name_of(m))
				at = ob.item_count - 1
			elif at == 0:
				at = -1
		if not at in worn:
			worn.append(at)
	if worn.size() == 1 and int(worn[0]) >= 0:
		ob.select(worn[0])
	else:
		ob.select(-1)
		ob.text = Lang.t("MIXED")
	var ids := who.map(func(m): return String(m["id"]))
	ob.item_selected.connect(func(k: int):
		if k < picks.size():
			_paint_wing(ids, String(picks[k]), title))
	g.add_child(ob)


func _paint_wing(ids: Array, nm: String, who: String) -> void:
	var why := WingLiveries.give(ids, nm)
	if why != "":
		_say_note(why)
	elif nm == "":
		_say_note("DEFAULT PAINT:  %s" % who)
	else:
		var look: Dictionary = SavedLiveries.all()[SavedLiveries.index_of(nm)]["liv"]  # (the saved one: what they keep is only for machines they may fly)
		var miss := WingLiveries.crew().any(func(m): return String(m["id"]) in ids and WingLiveries.misses(m, look))
		_say_note(("PAINTED:  %s   (MADE ON ANOTHER TSF: COLOURS ONLY)" if miss else "PAINTED:  %s") % who)
	refresh.call_deferred()  # (not under the list being picked from)


## A name to type and a button that saves what's on the machine under it (REPLACE while the name is one already there).
func _name_row(id: String, hint: String, typed: String, index_of: Callable, on_typed: Callable, save: Callable) -> Control:
	var sr := HBoxContainer.new()
	sr.add_theme_constant_override("separation", 4)
	var ed := LineEdit.new()
	ed.name = id
	ed.placeholder_text = hint
	ed.max_length = Saves.NAME_MAX
	ed.text = typed
	ed.custom_minimum_size = Vector2(COL_W - 84.0, 26)
	ed.add_theme_font_override("font", Game.font)
	ed.add_theme_font_size_override("font_size", 12)
	var box := _sb(BG, Color(CYAN, 0.22), 1, 1)
	box.content_margin_left = 8
	box.content_margin_right = 8
	box.content_margin_top = 2
	box.content_margin_bottom = 2
	var lit := box.duplicate() as StyleBoxFlat
	lit.border_color = CYAN
	ed.add_theme_stylebox_override("normal", box)
	ed.add_theme_stylebox_override("focus", lit)
	sr.add_child(ed)
	var sv := _chip("SAVE", false, func(): save.call(ed.text))
	sv.name = "Save"
	sv.custom_minimum_size = Vector2(80, 26)
	sr.add_child(sv)
	ed.text_changed.connect(func(t: String):
		on_typed.call(t)
		sv.text = Lang.t("REPLACE") if int(index_of.call(Saves.clean_name(t))) >= 0 else "SAVE")
	ed.text_submitted.connect(save)
	return sr


func _wear(nm: String) -> void:
	var i := SavedLiveries.index_of(nm)
	if i >= 0:
		_del = ""
		_apply(SavedLiveries.put_on(liv, SavedLiveries.all()[i]["liv"]))


func _save_mine(t: String) -> void:
	var nm := Saves.clean_name(t)
	if nm == "":
		nm = SavedLiveries.free_name()
	var was := SavedLiveries.index_of(nm) >= 0
	if SavedLiveries.keep(nm, liv):
		_typed = ""
		if was:
			WingLiveries.renew(nm)
		_say_note(("REPLACED:  %s" if was else "SAVED:  %s") % nm)
	else:
		_say_note("%d LIVERIES AT MOST: DELETE ONE FIRST" % SavedLiveries.MAX)
	_del = ""
	refresh.call_deferred()  # (not under the button being pressed)


func _delete_mine(nm: String) -> void:
	if _del != nm:
		_del = nm
		_say_note("PRESS X AGAIN TO DELETE:  %s" % nm)
	else:
		_del = ""
		SavedLiveries.remove(nm)
		_say_note("DELETED:  %s" % nm)
	refresh.call_deferred()


func _say_note(t: String) -> void:
	_note = t
	_note_t = 4.0
	_note_label.text = t


func _is_preset(i: int) -> bool:
	var p := Livery.normalize(Livery.PRESETS[i][1])
	for k in ["main", "trim", "accent", "pattern"]:
		if String(p[k]).to_lower() != String(liv[k]).to_lower():
			return false
	return true


# --- COCKPIT ---

func _build_cockpit() -> void:
	_right.custom_minimum_size.x = 400.0
	_right.add_child(_head("COCKPIT PHOTO", "写真"))
	_right.add_child(_small("Taped up on your cockpit's right-hand wall, opposite Ace's polaroid. Only you see it.", 400.0))
	var owned := KeepsakePhoto.owned()
	var chosen := KeepsakePhoto.chosen()
	var pb := _card("photo", (String(KeepsakePhoto.info(String(chosen["id"])).get("name", "?")).to_upper() + "   " + String(KeepsakePhoto.PLACES[chosen["place"]]["name"])) if not chosen.is_empty()
		else "NONE  (%d unlocked)" % owned.size(), "Choose a photo" if not _photo_open else "Close the list", "")
	pb.name = "CockpitPhoto"
	(pb as Button).text = "NONE" if chosen.is_empty() else String(KeepsakePhoto.info(String(chosen["id"])).get("name", "?")).to_upper()  # (tests read it; the label shows over it)
	pb.add_theme_color_override("font_color", Color(0, 0, 0, 0))
	pb.add_theme_color_override("font_hover_color", Color(0, 0, 0, 0))
	pb.add_theme_color_override("font_focus_color", Color(0, 0, 0, 0))
	pb.add_theme_color_override("font_pressed_color", Color(0, 0, 0, 0))
	_right.add_child(pb)
	if _photo_open:
		if owned.is_empty():
			_right.add_child(_small("No photos yet. A partner gives you one when you've promised yourselves to each other.", 400.0))
		var grid := GridContainer.new()
		grid.columns = 4
		grid.add_theme_constant_override("h_separation", 8)
		grid.add_theme_constant_override("v_separation", 8)
		for id in [""] + owned:
			grid.add_child(_photo_card(String(id), chosen))
		_right.add_child(grid)
		if not chosen.is_empty():
			_right.add_child(_head("PLACE", "位置"))
			var pr := HFlowContainer.new()
			pr.add_theme_constant_override("h_separation", 4)
			pr.add_theme_constant_override("v_separation", 4)
			for k in KeepsakePhoto.PLACE_ORDER:
				var pk: String = k
				var b := _chip(String(KeepsakePhoto.PLACES[pk]["name"]), String(chosen["place"]) == pk, func(): KeepsakePhoto.choose(String(chosen["id"]), pk); refresh())
				b.name = "Place_" + pk
				pr.add_child(b)
			_right.add_child(pr)
	_right.add_child(_head("COCKPIT PINUP", "ピンナップ"))
	_right.add_child(_small("The cover on the left-hand wall (the commissary sells more).", 400.0))
	var uf := HFlowContainer.new()
	uf.add_theme_constant_override("h_separation", 4)
	uf.add_theme_constant_override("v_separation", 4)
	var pin := CockpitPinup.chosen()
	for pk: String in CockpitPinup.available():
		var b := _chip(("> " if pin == pk else "") + String(CockpitPinup.NAMES[pk]), pin == pk, func(): CockpitPinup.choose(pk); refresh())
		b.name = "Pinup_" + (pk if pk != "" else "none")
		uf.add_child(b)
	_right.add_child(uf)


func _photo_card(id: String, chosen: Dictionary) -> Control:
	var on: bool = (chosen.is_empty() and id == "") or (not chosen.is_empty() and String(chosen["id"]) == id)
	var card := VBoxContainer.new()
	card.add_theme_constant_override("separation", 2)
	var frame := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.93, 0.91, 0.86) if id != "" else Color(0.08, 0.1, 0.13)
	sb.border_color = AMBER if on else Color(CYAN, 0.2)
	sb.set_border_width_all(2)
	sb.content_margin_left = 4
	sb.content_margin_right = 4
	sb.content_margin_top = 4
	sb.content_margin_bottom = 12
	frame.add_theme_stylebox_override("panel", sb)
	var pic := TextureRect.new()
	pic.custom_minimum_size = Vector2(80, 80)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	pic.texture = KeepsakePhoto.picture(id) if id != "" else null
	frame.add_child(pic)
	card.add_child(frame)
	var nm := String(KeepsakePhoto.info(id).get("name", "")).to_upper() if id != "" else "NONE"
	var b := _chip(("> " if on else "") + nm, on, func(): KeepsakePhoto.choose(id); refresh())
	b.name = "Photo_" + (id.replace(":", "_") if id != "" else "none")
	b.custom_minimum_size = Vector2(88, 22)
	card.add_child(b)
	return card


# ============================================================ widgets

func _label(t: String, sz: int, col: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_override("font", Game.font)
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _small(t: String, w := COL_W) -> Label:
	var l := _label(t, 11, Color(DIM, 0.75))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(w, 0)
	return l


## A section heading: the English in amber, the Japanese after it, a thin rule under both.
func _head(en: String, jp: String) -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.add_child(_label(en, 13, AMBER))
	var j := _label(jp, 11, Color(AMBER, 0.5))
	j.size_flags_vertical = Control.SIZE_SHRINK_END
	h.add_child(j)
	v.add_child(h)
	var rule := ColorRect.new()
	rule.color = Color(CYAN, 0.25)
	rule.custom_minimum_size = Vector2(0, 1)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(rule)
	return v


func _sb(bg: Color, border: Color, left := 2, others := 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.border_width_left = left
	s.border_width_top = others
	s.border_width_right = others
	s.border_width_bottom = others
	s.content_margin_left = 12
	s.content_margin_right = 10
	s.content_margin_top = 6
	s.content_margin_bottom = 6
	return s


## A slot's card: the caption (EN + JP), what's fitted, a line about it; lit on hover, amber while its list is open.
func _card(slot: String, value: String, detail: String, disabled: String) -> Button:
	var b := Button.new()
	b.name = "Slot_" + slot
	b.custom_minimum_size = Vector2(COL_W, 62)
	b.focus_mode = Control.FOCUS_NONE
	var open := _open == slot or (slot == "photo" and _photo_open)
	var normal := _sb(BG, Color(CYAN, 0.18), 3)
	normal.border_color = AMBER if open else Color(CYAN, 0.2)
	normal.border_width_left = 4 if open else 3
	if open:
		normal.bg_color = Color(0.06, 0.05, 0.02, 0.92)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.06, 0.16, 0.22, 0.92)
	hover.border_color = AMBER
	hover.border_width_left = 4
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.add_theme_stylebox_override("hover_pressed", hover)
	b.add_theme_stylebox_override("disabled", normal)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	m.add_theme_constant_override("margin_left", 14)
	m.add_theme_constant_override("margin_right", 10)
	m.add_theme_constant_override("margin_top", 5)
	m.add_theme_constant_override("margin_bottom", 5)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(v)
	var cap := HBoxContainer.new()
	cap.add_theme_constant_override("separation", 6)
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var names: Array = SLOT_NAMES.get(slot, ["COCKPIT PHOTO", "写真"]) if slot != "photo" else ["CURRENT PHOTO", ""]
	cap.add_child(_label(String(names[0]), 11, Color(AMBER, 0.9)))
	cap.add_child(_label(String(names[1]), 10, Color(AMBER, 0.45)))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap.add_child(sp)
	cap.add_child(_label("CLOSE  ^" if open else ("" if disabled != "" else "CHANGE  >"), 10, Color(CYAN, 0.55 if not open else 0.9)))
	v.add_child(cap)
	var val := _label(value, 18, TEXT if disabled == "" else Color(FAINT, 0.8))
	val.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS  # (a mod's long name ends in ..., inside the card)
	v.add_child(val)
	var dl := _label(disabled if disabled != "" else detail, 11, Color(DIM, 0.7) if disabled == "" else Color(1, 0.45, 0.35, 0.8))
	dl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS  # (a mod's long line ends in ..., inside the card)
	v.add_child(dl)
	if disabled != "":
		b.disabled = true
	else:
		b.pressed.connect(func(): _photo_toggle() if slot == "photo" else _toggle(slot))
	return b


func _photo_toggle() -> void:
	_photo_open = not _photo_open
	refresh()


## One entry in a slot's list: the current one marked (amber bar, amber name); what else it changes in amber
## underneath; one that can't be fitted greyed with why.
func _option(title: String, about: String, also: String, current: bool, why_not: String, cb: Callable, nm: String) -> Button:
	var b := Button.new()
	b.name = nm
	b.custom_minimum_size = Vector2(COL_W - 24.0, 38 if also == "" else 48)  # (as wide as the list; the 10 over: its scroll bar)
	if current:
		b.set_meta("fitted", true)
	b.focus_mode = Control.FOCUS_NONE
	var normal := _sb(Color(AMBER, 0.1) if current else Color(0, 0, 0, 0), AMBER if current else Color(0, 0, 0, 0), 3, 0)
	var hover := _sb(Color(CYAN, 0.14), CYAN, 3, 0)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover if not current else normal)
	b.add_theme_stylebox_override("pressed", hover)
	b.add_theme_stylebox_override("hover_pressed", hover)
	b.add_theme_stylebox_override("disabled", normal)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	m.add_theme_constant_override("margin_left", 12)
	m.add_theme_constant_override("margin_right", 8)
	m.add_theme_constant_override("margin_top", 3)
	m.add_theme_constant_override("margin_bottom", 3)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(v)
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tl := _label(title, 14, AMBER if current else (TEXT if why_not == "" else Color(FAINT, 0.6)))
	tl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS  # (a mod's long name ends in ..., the FITTED tag kept)
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(tl)
	h.add_child(_label("FITTED" if current else (why_not if why_not != "" else ""), 10, Color(AMBER, 0.8) if current else Color(1, 0.45, 0.35, 0.8)))
	v.add_child(h)
	var ab := _label(about, 10, Color(DIM, 0.65))
	ab.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS  # (a long one ends in ..., not cut at the list's edge)
	v.add_child(ab)
	if also != "" and not current:
		var al := _label(also, 10, Color(AMBER, 0.85))
		al.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		v.add_child(al)
	if why_not != "":
		b.disabled = true
	elif not current:
		b.pressed.connect(cb)
	return b


func _chip(t: String, on: bool, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", Game.font)
	b.add_theme_font_size_override("font_size", 12)
	var normal := _sb(Color(AMBER, 0.14) if on else BG, AMBER if on else Color(CYAN, 0.22), 1, 1)
	normal.content_margin_left = 8
	normal.content_margin_right = 8
	normal.content_margin_top = 3
	normal.content_margin_bottom = 3
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.06, 0.16, 0.22, 0.95)
	hover.border_color = CYAN if not on else AMBER
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.add_theme_stylebox_override("hover_pressed", hover)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_color_override("font_color", AMBER if on else DIM)
	b.add_theme_color_override("font_hover_color", AMBER if on else TEXT)
	b.add_theme_color_override("font_pressed_color", AMBER)
	b.pressed.connect(cb)
	return b


func _swatch(c: Color, on: bool, cb: Callable) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.border_color = AMBER if on else Color(0, 0, 0, 0.6)
	s.set_border_width_all(3 if on else 1)
	var h := s.duplicate() as StyleBoxFlat
	h.border_color = AMBER if on else CYAN
	h.set_border_width_all(3 if on else 2)
	b.add_theme_stylebox_override("normal", s)
	b.add_theme_stylebox_override("hover", h)
	b.add_theme_stylebox_override("pressed", h)
	b.add_theme_stylebox_override("hover_pressed", h)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.pressed.connect(cb)
	return b


func _flat_button(t: String, sz: int, cb: Callable) -> Button:
	var b := _chip(t, false, cb)
	b.add_theme_font_size_override("font_size", sz)
	return b


func _tab_button(id: String, en: String, jp: String) -> Button:
	var on := tab == id
	var b := Button.new()
	b.name = "Tab_" + id
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(132, 44)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(AMBER, 0.08) if on else Color(0, 0, 0, 0)
	normal.border_color = AMBER if on else Color(CYAN, 0.0)
	normal.border_width_bottom = 3
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(CYAN, 0.12) if not on else normal.bg_color
	hover.border_color = AMBER if on else Color(CYAN, 0.6)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.add_theme_stylebox_override("hover_pressed", hover)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", -2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var a := _label(en, 16, AMBER if on else DIM)
	a.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(a)
	var j := _label(jp, 10, Color(AMBER if on else DIM, 0.55))
	j.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(j)
	b.add_child(v)
	if not on:
		b.pressed.connect(_show_tab.bind(id))
	return b


func _style_option(ob: OptionButton) -> void:
	ob.focus_mode = Control.FOCUS_NONE
	ob.add_theme_font_override("font", Game.font)
	ob.add_theme_font_size_override("font_size", 12)
	var n := _sb(BG, Color(CYAN, 0.22), 1, 1)
	n.content_margin_top = 2
	n.content_margin_bottom = 2
	var h := n.duplicate() as StyleBoxFlat
	h.bg_color = Color(0.06, 0.16, 0.22, 0.95)
	h.border_color = CYAN
	ob.add_theme_stylebox_override("normal", n)
	ob.add_theme_stylebox_override("hover", h)
	ob.add_theme_stylebox_override("pressed", h)
	ob.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	ob.add_theme_color_override("font_color", TEXT)
	ob.add_theme_color_override("font_hover_color", AMBER)
	var pm := ob.get_popup()
	var ps := StyleBoxFlat.new()
	ps.bg_color = Color(0.01, 0.03, 0.05, 0.97)
	ps.border_color = Color(CYAN, 0.5)
	ps.set_border_width_all(1)
	ps.set_content_margin_all(4)
	pm.add_theme_stylebox_override("panel", ps)
	var hs := StyleBoxFlat.new()
	hs.bg_color = Color(CYAN, 0.18)
	pm.add_theme_stylebox_override("hover", hs)
	pm.add_theme_font_override("font", Game.font)
	pm.add_theme_font_size_override("font_size", 12)
	pm.add_theme_color_override("font_color", DIM)
	pm.add_theme_color_override("font_hover_color", AMBER)


## The leader line: from the open slot's card to its part on the machine (a dot on the part).
func _draw_lines() -> void:
	if tab == "decals":
		dec.draw(_lines)
		return
	if tab != "loadout" or _open == "" or not _cards.has(_open) or not VIEWS.has(_open) or mech == null or not mech.is_inside_tree():
		return
	var card := _cards[_open] as Control
	if not is_instance_valid(card) or not card.is_inside_tree():
		return
	var p := mech.part_world(String(VIEWS[_open][0]))
	if p == Vector3.INF or _cam.is_position_behind(p):
		return
	var sp := _cam.unproject_position(p) * _vpc.scale.x  # (the SubViewport is in real pixels: UiScale.fill_sharp)
	var r := card.get_global_rect()
	var from := Vector2(r.end.x if r.position.x < size.x * 0.5 else r.position.x, r.position.y + r.size.y * 0.5) - global_position
	var k := _root.scale.x
	var elbow := Vector2(lerpf(from.x, sp.x, 0.35), from.y)
	_lines.draw_polyline(PackedVector2Array([from, elbow, sp]), Color(AMBER, 0.7), 1.5 * k, true)
	_lines.draw_arc(sp, 6.0 * k, 0, TAU, 24, Color(AMBER, 0.9), 1.5 * k, true)
	_lines.draw_circle(sp, 2.0 * k, AMBER)
