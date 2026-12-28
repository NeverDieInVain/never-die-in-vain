class_name RenderThread
extends RefCounted
## THE RENDER THREAD MODEL (2026-10-23, docs/perf_audit.md "Multi-threaded renderer, second try").
##
## rendering/driver/threads/thread_model "Separate" (--render-thread separate) runs the RenderingServer on its own
## thread: every RenderingServer call from the main thread is queued, and the render thread draws the last frame
## while the main thread simulates the next. Godot 4.7.2 has one engine bug there that this works around:
##
## MultiMesh physics interpolation is done by the RenderingServer's tick() and pre_draw(), which the main loop calls
## ON THE MAIN THREAD, not through the render thread's queue (servers/rendering/rendering_server_default.cpp: only
## draw() is queued). They push the interpolated buffers with RenderingDevice::buffer_update, which only the render
## thread may call ("This function (buffer_update) can only be called from the render thread", once per interpolated
## MultiMesh per frame; the update is dropped, so those MultiMeshes never reach the GPU), and they read the MultiMesh
## data the render thread is writing at the same time (a race).
##
## So with a separate render thread no MultiMesh is physics-interpolated: every MultiMeshInstance3D that enters the
## tree is switched to PHYSICS_INTERPOLATION_MODE_OFF (the node pushes that to its MultiMesh), and the instances move
## at the physics tick rate (60 Hz) instead. Node3D interpolation (the mechs, the camera, every MeshInstance3D) is the
## SceneTree's own (scene-side, on the main thread) and stays on.
##
## Godot's other render-thread hazards are the calls that return a value (get_*, viewport_get_measured_render_time_*,
## texture data, MultiMesh.get_instance_*): each one waits for the render thread to finish everything queued (a sync,
## the parallelism lost for that frame). None is made every frame in play (the FPS benchmark's render timing is read
## on the render thread: fps_bench.gd _rs_read); the rest are one-offs, profiling (--prof) or the FPS counter's
## DETAILED line (twice a second). RenderingDevice calls must be made on the render thread (call_on_render_thread:
## pilot_portrait.gd's readback).
##
## THE SETTING (SETTINGS > GRAPHICS > RENDER THREAD, Game.GFX "renderthread"): the engine reads the
## thread model once, at startup, from the project settings, so the choice is written to Godot's override.cfg and
## applies the next time the game starts: next to the executable in an exported build, in the project folder when
## run from source (res://override.cfg: that checkout only, e.g. the Play copy; every helper worktree has its own
## folder, so a pick never reaches their runs). Untracked (.gitignore). No file: project.godot's model (single).
## --render-thread on the command line beats both (the A/B runs). Tests never write it (a test-folder copy).
##
## THE DEFAULT IS SEPARATE (the Developer, 2026-11-05: "set it to always be on by default"): an exported build by
## project.godot's `driver/threads/thread_model.template=2` (the export's own headless checks pass --render-thread
## safe), a source checkout by Play.bat passing --render-thread separate. A plain source run (the editor, helpers'
## headless runs) stays SINGLE: project.godot's plain key is untouched. Picking SINGLE writes 1 to both keys, and
## Play.bat then leaves the flag off.
##
## NEVER HEADLESS: Godot 4.7.2's dummy renderer (--headless: the QA runs, a dedicated server) breaks with a
## separate render thread (mesh RIDs initialised out of order: "Attempting to initialize the wrong RID", empty
## mesh arrays, script errors). The override file isn't read by other checkouts' runs; a headless run that still
## gets one prints a warning (pass --render-thread safe).

## True when the RenderingServer runs on its own thread (the main thread is not the render thread).
static var separate := false
static var _hooked := false


## Called once at startup (Game._ready): detect the model, and with a separate render thread take every
## MultiMeshInstance3D out of the RenderingServer's physics interpolation as it enters the tree.
static func setup(tree: SceneTree) -> void:
	separate = not RenderingServer.is_on_render_thread()
	if not separate or _hooked:
		return
	if DisplayServer.get_name() == "headless":
		push_warning("RENDER THREAD separate in a headless run: Godot 4.7's dummy renderer breaks with it (mesh RID errors); run with --render-thread safe")
	_hooked = true
	LogBatch.out("RENDER THREAD separate: MultiMesh physics interpolation off (Godot 4.7 interpolates them off the render thread)")
	tree.node_added.connect(_on_node_added)
	for n in tree.root.find_children("*", "MultiMeshInstance3D", true, false):
		_on_node_added(n)


## An Image handed to ImageTexture.update() that the caller keeps writing (set_pixel next tick): with a separate
## render thread the update runs later, on that thread, reading the Image while the main thread writes it (a torn
## picture, or an empty one mid copy-on-write: "p_image.is_null() || p_image->is_empty()"). It gets its own copy
## there; with the default model the update is done at once and the Image is passed as it is.
static func img(i: Image) -> Image:
	return i.duplicate() as Image if separate else i


## THE READ-BACK WAIT (NDIV-1S, 2026-12-18): what's asked of the RenderingServer this frame (a SubViewport's UPDATE_ONCE,
## a redraw) is drawn by this frame's draw. RenderingServer.frame_post_draw is no sign of that with a separate render
## thread: the render thread hands it to the main thread as a deferred call, so the next one or two to come can be the
## frames before's (both inside this same frame when the main thread is the slow one), and a picture read back after
## them is the old one (the HALL OF HEROES wall kept showing the page before, in 0.7.7). Engine.get_frames_drawn()
## counts the draws handed to the renderer, on the main thread: once it's past the count when asked, this frame's draw
## is queued, and a read-back (texture data waits for everything queued before it) comes after it. With the default
## model the draw is done there and then. Await it after asking, before reading. Headless draws nothing: no wait. A
## window that draws nothing (minimised) is waited on `most` frames at most.
static func drawn(tree: SceneTree, most := 60) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var asked := Engine.get_frames_drawn()
	for _f in most:
		await tree.process_frame
		if Engine.get_frames_drawn() > asked:
			return


## Godot's override file (read at startup): beside the executable when exported, else the project folder's.
static func override_path() -> String:
	if OS.has_feature("template"):
		return OS.get_executable_path().get_base_dir().path_join("override.cfg")
	return ProjectSettings.globalize_path("res://override.cfg")


const KEY := "rendering/driver/threads/thread_model"
## (the GFX choice ids for the thread models: 1 Safe = single, 2 Separate)
const IDS := {1: "single", 2: "separate"}
## The choice picked this session (""): none, the startup one stands.
static var _picked := ""


## Where the choice is written: the real override file, or a test run's own copy (never the real one).
static func file_path() -> String:
	return override_path() if OS.get_cmdline_user_args().is_empty() and not Crash.testing else Crash.test_path("render_thread.cfg")


## The choice that applies at the next start ("single" / "separate"): picked this session, else the override
## file's pick, else what this run is using (the default: SEPARATE from Play.bat / an exported build).
static func chosen() -> String:
	if _picked != "":
		return _picked
	var cf := ConfigFile.new()
	if cf.load(file_path()) == OK and cf.has_section_key("rendering", "driver/threads/thread_model"):
		return String(IDS.get(int(cf.get_value("rendering", "driver/threads/thread_model")), "single"))
	return running()


## What this run is actually using.
static func running() -> String:
	return "separate" if separate else "single"


## A restart is due: the choice isn't what's running.
static func restart_due() -> bool:
	return chosen() != running()


## SETTINGS > RESET TO DEFAULTS: no pick, so project.godot's own from the next start (SEPARATE in an exported build).
static func reset() -> void:
	_clear(["driver/threads/thread_model", "driver/threads/thread_model.template"])
	_picked = "separate" if OS.has_feature("template") else running()


## Keys taken out of the override file's [rendering] (RenderApi's are in it too), the rest kept.
static func _clear(keys: Array) -> void:
	var cf := ConfigFile.new()
	if cf.load(file_path()) != OK:
		return
	for k: String in keys:
		if cf.has_section_key("rendering", k):
			cf.erase_section_key("rendering", k)
	cf.save(file_path())


## Pick one (the settings page): written to the override file at once, used from the next start.
static func choose(id: String) -> void:
	if not id in IDS.values():
		return
	_picked = id
	var cf := ConfigFile.new()
	cf.load(file_path())  # (anything else in it kept)
	cf.set_value("rendering", "driver/threads/thread_model", 2 if id == "separate" else 1)
	# (project.godot's ".template" default (SEPARATE in an exported build) beats a plain key, so it's set too)
	cf.set_value("rendering", "driver/threads/thread_model.template", 2 if id == "separate" else 1)
	var err := cf.save(file_path())
	LogBatch.out("RENDER THREAD %s chosen (from the next start): %s%s" % [id.to_upper(), file_path(), "" if err == OK else " NOT SAVED (error %d)" % err])


static func _on_node_added(n: Node) -> void:
	if n is MultiMeshInstance3D and n.physics_interpolation_mode != Node.PHYSICS_INTERPOLATION_MODE_OFF:
		n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
