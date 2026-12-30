class_name RenderApi
extends RefCounted
## THE RENDERER: DIRECTX 12 (the default in an exported build) or VULKAN (2026-12-12, two players with AMD cards
## crashed at every mission load: Windows put both crashes at the same place inside amdvlk64.dll 32.0.32029.2010,
## AMD's Vulkan driver. With DirectX 12 that driver is never loaded).
##
## THE DEFAULT IS DIRECTX 12 (the Developer 2026-12-13: "on by default, option to switch to vulkan in graphics settings"):
## project.godot's `rendering_device/driver.template="d3d12"`, exported builds only. A run from the project folder stays
## on Vulkan (driver.windows, the engine's default).
##
## The engine reads it at startup, so a pick is kept in the override file beside the executable, with RENDER THREAD's
## (scripts/render_thread.gd: which file, and why tests never write the real one). Both keys are written: in an
## exported build ".template" beats ".windows". --rendering-driver d3d12 / vulkan on the command line beats both.
## A PC that can't start the one picked gets the other (Godot's own fallback). The release engine has to be built with d3d12=yes (tools/engine/README.md).

const IDS := ["vulkan", "d3d12"]
const KEY := "rendering_device/driver"

## Which renderers this platform has. Linux has Vulkan only: DirectX 12 is Windows-only.
static func ids() -> Array:
	return ["vulkan"] if OS.get_name() != "Windows" else IDS

## Why the override file's RENDERER is what it is (0.7.9, RenderFallback's "Renderer pick" in the crash reports): its
## [ndiv] section keeps the pick the game last wrote there ("renderer_set", "" after RESET TO DEFAULTS) and why, with
## when ("renderer_why"). The engine reads them as two project settings nothing uses. A RENDERER the game didn't write
## (0.7.8 and before, or something else) has none, or not the same.
const WHY_SECTION := "ndiv"
## The choice picked this session (""): none, the startup one stands.
static var _picked := ""


## What this run is using.
static func running() -> String:
	return "d3d12" if RenderingServer.get_current_rendering_driver_name() == "d3d12" else "vulkan"


## The choice that applies at the next start: picked this session, else the override file's, else what's running.
static func chosen() -> String:
	if _picked != "":
		return _picked
	var cf := ConfigFile.new()
	if cf.load(RenderThread.file_path()) == OK and cf.has_section_key("rendering", KEY + ".template"):
		var id := String(cf.get_value("rendering", KEY + ".template"))
		return id if id in ids() else running()
	return running()


static func restart_due() -> bool:
	return not on_opengl() and chosen() != running()


## The card started neither, so Godot fell back to OpenGL (player reports NDIV-1Y, NDIV-Q: a GTX 550 Ti, an Intel HD
## 4600). Both picks end there, so no restart is ever "due" and the hint says so; running() still answers "vulkan".
static func on_opengl() -> bool:
	return RenderingServer.get_current_rendering_method() == "gl_compatibility"


## SETTINGS > RESET TO DEFAULTS: no pick, so project.godot's own from the next start (DIRECTX 12 in an exported build).
static func reset() -> void:
	RenderThread._clear([KEY + ".windows", KEY + ".template"])
	_picked = "d3d12" if (OS.has_feature("template") and OS.get_name() == "Windows") else running()
	var cf := ConfigFile.new()
	if cf.load(RenderThread.file_path()) == OK:  # (no file: nothing to say)
		cf.set_value(WHY_SECTION, "renderer_set", "")
		cf.set_value(WHY_SECTION, "renderer_why", "cleared by SETTINGS' RESET TO DEFAULTS, %s" % Time.get_datetime_string_from_system(false, true))
		cf.save(RenderThread.file_path())


## Pick one: written to the override file at once, used from the next start. `why` is kept beside it (the settings page:
## picked in SETTINGS; RenderFallback: the switch after a crash). The save's result: not OK, nothing changes.
static func choose(id: String, why := "picked in SETTINGS") -> Error:
	if not id in ids():
		return ERR_INVALID_PARAMETER
	var path := RenderThread.file_path()
	var cf := ConfigFile.new()
	cf.load(path)  # (anything else in it kept)
	cf.set_value("rendering", KEY + ".windows", id)
	cf.set_value("rendering", KEY + ".template", id)
	cf.set_value(WHY_SECTION, "renderer_set", id)
	cf.set_value(WHY_SECTION, "renderer_why", "%s, %s" % [why, Time.get_datetime_string_from_system(false, true)])
	var err := cf.save(path)
	if err == OK:
		_picked = id
	LogBatch.out("RENDERER %s chosen (from the next start): %s%s" % [id.to_upper(), path, "" if err == OK else " NOT SAVED (error %d)" % err])
	return err
