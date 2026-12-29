class_name XinbaLighting
extends RefCounted
## XINBA'S LIGHTING, the game's side of it (scripts/xinba/light/Light.gd draws it): settings.cfg [gameplay] xinba_light.
## Off with nothing saved (the Developer 2026-12-28: "lighting off, but with a clear option to toggle on, and presets apply it
## accordingly"). Picking a preset, or AUTO-CONFIGURE's APPLY, sets it: on from MEDIUM up, off below. After that it's the
## player's: MOD SETTINGS > XINBA'S LIGHTING, Alt+F7 and his F8 board all change this one setting.

const DEFAULT := false
const TIERS := ["medium", "sharp", "native"]  # the presets that turn it on


static func node() -> Node:
	return (Engine.get_main_loop() as SceneTree).root.get_node_or_null("XinbaLight")


## His mod runs, and this renderer can draw it.
static func can() -> bool:
	return node() != null and node().is_supported()


static func saved() -> bool:
	return Game.get_setting("gameplay", "xinba_light", DEFAULT) == true


static func fits(tier: String) -> bool:
	return tier in TIERS


## Saved, and live at once. Without his mod it's only saved, for when it's turned on.
static func choose(on: bool) -> void:
	Game.save_setting("gameplay", "xinba_light", on)
	if node() != null:
		node().set_enabled(on)


## On or off for now, not saved (AUTO-CONFIGURE's flights). trial(saved()) ends it.
static func trial(on: bool) -> void:
	if node() != null:
		node().trial(on)
