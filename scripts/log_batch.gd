class_name LogBatch
## The story's and the radio's log lines (STORY ..., RADIO ..., RADIOLOG ...) held for the frame and printed
## as one block (main.gd: flush() at the top of each frame and on the way out). With
## application/run/flush_stdout_on_print on, every print() is a flush of its own: ~2 ms each headless
## (tools/qa_sweep's runs), so a beat that starts with a dozen cues spent ~25 ms of one frame on its log
## (FIREFLIES' Laser-class beat; the Developer 2026-10-18: "find and fix the frame spike"). One print a
## frame costs one flush. Off the main loop (a test tool, the lounge): printed at once, as before.
## The sortie's own lines (SORTIE ..., RESUPPLY ...: story_sortie.gd, resupply.gd) come through here too
## (2026-10-22: each fire mission's print was a 2-3 ms frame in bench_lj_hold's measurements).
## hold (the FPS benchmark's run, scripts/fps_bench.gd): nothing printed until the run's results (a
## print mid-benchmark is a hitch of its own that isn't the game's), HOLD_MAX lines at most.

const HOLD_MAX := 20000

static var _buf := PackedStringArray()
static var on := false  # (main.gd sets it while a mission runs: something flushes every frame)
static var hold := false
## (LoadingScreen sets it while it's up: the build, and the mission's first frames drawn behind it) A line is printed at
## once: a freeze there kept the frame's lines in _buf, lost (NDIV-42, 2026-12-21: two freezes on LINE CULL's first
## frames whose logs stopped at the LOAD line). A few flushes under the screen cost nothing anyone sees.
static var direct := false


static func out(line: String) -> void:
	if on and (hold or not direct):
		_buf.append(line)
		return
	if not _buf.is_empty() and not hold:
		print("\n".join(_buf))  # (what was held first: the order kept)
		_buf.clear()
	print(line)


static func flush() -> void:
	if _buf.is_empty() or (hold and _buf.size() < HOLD_MAX):
		return
	print("\n".join(_buf))
	_buf.clear()
