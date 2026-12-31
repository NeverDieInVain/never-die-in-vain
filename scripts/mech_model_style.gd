extends "res://scripts/mech_model_state.gd"
## Part of mech_model.gd, split by layer (tools/split_gd.py; docs/architecture/README.md).
## Layer 2 of 8: which TSF model: style families, style_for (the one choice point), forced/debug styles
## Holds no behaviour of its own beyond what was moved here verbatim; the finished
## object is mech_model.gd, which extends the top layer.



## V3 and the models built on its code (the Kagerou, "k89").
static func is_v3(st: String) -> bool:
	st = TsfCustom.base_of(st)
	return st == "v3" or is_k89(st)


## A style the game can build: a built-in one (STYLES) or a registered custom machine (TsfCustom: a mod's, the TSF BUILDER's).
static func known(st: String) -> bool:
	return st in STYLES or TsfCustom.has(st)


## The style to build this same machine again (MechModel.new's p_style): its custom id, else its style.
## shape_key: this model's key for anything cached from its own shape (stances, plates, the sword's clearance): its style, or its
## custom machine's id and revision.
func style_id() -> String:
	return custom if custom != "" else style


func shape_key() -> String:
	return TsfCustom.key(custom) if custom != "" else style


## The Kagerou and the models built from it (the Developer 2026-10-20: the TSF-Type 94 Shiranui "s94", the
## Kagerou's skeleton, gait and kit with its own sleeker shell: tools/blender/s94_torso.py): one family in the code.
static func is_k89(st: String) -> bool:
	st = TsfCustom.base_of(st)
	return st == "k89" or st == "s94" or st == "a10" or st == "a10k" or st == "f4" or st == "j16" or st == "f16" or st == "f15" or st == "t94"


## The A-10 Thunderbolt II TSA, either build: "a10k" the kitbash (THE A-10 from 2026-11-15, the Developer: "implement this guy as the
## new A10 thunderbolt, port everything over"; tools/blender/a10k_kitbash.py, a10k_rig.py, a10k_game_export.py), "a10" the old
## hand-built one (mothballed: --tsf=a10). Its guns, drums, TSA hover, AI and Javelins go by this, not by the style's name.
static func is_a10(st: String) -> bool:
	st = TsfCustom.base_of(st)
	return st == "a10" or st == "a10k"


## A model this build has the files for. The F-15 was left out of the public builds from 2026-12-11 (its maker, EXcaliburK117, was
## being asked) to 0.7.5; back from 0.7.6 (the Developer 2026-12-16: "yes hes ok with it, put it back in"). To leave it out again:
## assets/tsf/f15/* in export_presets.cfg's exclude_filter. Not in the modding kit (tools/make_modkit.py NEVER).
static func in_build(st: String) -> bool:
	st = TsfCustom.base_of(st)  # (a custom machine: its base's; an id no longer registered is not a style at all, known())
	return st != "f15" or ResourceLoader.exists("res://assets/tsf/f15/f15_torso.glb")


## `st`, or the Gekishin where this build hasn't got it.
static func built(st: String) -> String:
	return st if in_build(st) else AI_STYLE


static func style_for(who := {}) -> String:
	var st := built(_style_for(who))
	return Training.machine_for(st) if String(who.get("role", "")) == "player" and forced_style() == "" else st  # (no tutorial in a TSA; a test's --tsf= is flown as asked)


static func _style_for(who: Dictionary) -> String:
	var forced := forced_style()
	if DebugScenes.current != "" and who.has("slot") and String(who.get("role", "")) != "player" and _dbg_wing.has(int(who["slot"])):
		return _dbg_wing[int(who["slot"])]  # (a debug scene's wing machine of its own type, the Developer 2026-12-04: "me controlling the F15 but have an F4 standing nearby")
	if forced != "":
		return forced
	if _assign == null:
		_assign = {}
		if FileAccess.file_exists(TSF_ASSIGN):
			var d = Mods.read_json(TSF_ASSIGN)
			if d is Dictionary:
				_assign = d
	for k in [["pilots", "pilot"], ["slots", "slot"], ["flights", "flight"], ["roles", "role"]]:
		if who.has(k[1]) and _assign.has(k[0]):
			var st := String((_assign[k[0]] as Dictionary).get(str(who[k[1]]), ""))
			if known(st):
				return st
	if String(who.get("role", "")) == "wingman" and String(who.get("flight", "")) == "wing":  # (your own flight's AI pilot: the TSF the host gave them on the MISSION BOARD)
		var own := PilotGen.tsf_at(int(who.get("slot", 0)))
		if known(own):
			return own
	# The SETTINGS pick is your own machine's (and the hangar's, the menu's: no who); everyone else flies AI_STYLE unless
	# tsf_models.json names theirs (the Developer 2026-12-06: "if i choose a TSF, it shouldnt cause all allies to be the
	# same TSF, make the F4 phantom default unless otherwise specified").
	if who.is_empty() or String(who.get("role", "")) == "player":
		return style_default if known(style_default) and not Research.style_locked(style_default) else AI_STYLE  # (a custom machine whose mod has gone, or one a mod's research tree locks: the default one)
	return AI_STYLE


## The machine every AI flies (wingmen, the other flights, escorts, relief, cutscenes, wrecks) unless TSF_ASSIGN names
## another, or the host gave that roster pilot one on the MISSION BOARD (PilotGen.tsf_at): the Type-77 / F-4J Gekishin.
const AI_STYLE := "f4"


## This pilot's own machine (the cockpit, the player's model): the same who a co-op guest's RemotePilot asks for the slot.
static func player_style() -> String:
	return style_for({"slot": Net.my_slot, "flight": "wing", "role": "player"})


## Your machine as the other players' PCs are told it (after your livery: Net.style_of): its style, or for a custom machine
## "<id>~<base>": a PC with the same mod shows it, one without shows its base machine. No file is ever sent.
## (The pick itself, not a tutorial's stand-in for it: the others' PCs work that out themselves, Training.machine_for.)
static func wire_style() -> String:
	var st := built(_style_for({"slot": Net.my_slot, "flight": "wing", "role": "player"}))
	return "%s~%s" % [st, TsfCustom.base_of(st)] if TsfCustom.has(st) else st


## What a wire_style() means on this PC ("" if nothing it knows).
static func from_wire(w: String) -> String:
	var st := w.get_slice("~", 0)
	if known(st):
		return st
	var base := w.get_slice("~", 1) if w.contains("~") else ""
	return base if base in TsfCustom.BASES else ""


## The model with no one in particular in mind (the hangar's default, the menu): style_for({}).
static func default_style() -> String:
	return style_for({})


## (The run's --tsf= names, picked out once: the style is asked several times a tick.)
static var _tsf_args := Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return a.begins_with("--tsf=")).map(func(a: String) -> String: return a.substr(6).to_lower())


## A test's forced model for every machine: the last --tsf=..., else a debug scene's player "tsf"; "" if none.
static func forced_style() -> String:
	var out := ""
	if DebugScenes.current != "":  # (a debug scene's own machine: its player "tsf", e.g. the F-4 test)
		if DebugScenes.current != _dbg_scene:  # (looked up once a scene: preset() parses the whole scene file, and this is asked
			# all the time; every debug scene ran at ~22 fps, the Developer 2026-11-10)
			_dbg_scene = DebugScenes.current
			var dp: Dictionary = DebugScenes.preset(_dbg_scene)
			_dbg_style = String((dp.get("player", {}) as Dictionary).get("tsf", ""))
			_dbg_wing = {}
			for dw in dp.get("wing", []):  # (a wing machine of another type beside yours: "wing" [{"tsf": "f4"}])
				if known(String((dw as Dictionary).get("tsf", ""))):
					_dbg_wing[DebugScenes.wing_slot(int(dw["slot"]), dp)] = String(dw["tsf"])
		if known(_dbg_style):
			out = _dbg_style
	for st: String in _tsf_args:  # (the last --tsf= wins: tools/trailer/capture.sh passes its own first)
		if known(st):
			out = st
	return out
