class_name AutoConfigLogic
extends RefCounted
## AUTO-CONFIGURE GRAPHICS: the decision (scripts/auto_config.gd flies the test passes and shows the screens).
## Pure: numbers in, settings out; no scene, no autoload, so tools/autoconfig_unit.gd tests it headless on
## synthetic machines and on the Developer's laptop's own benchmark files.
##
## The model (docs/perf_audit.md; the Developer's i7-7700HQ / GTX 1060 laptop, re-derived 2026-10-23 from its four
## benchmark files): the CPU and the GPU work in parallel, so a frame costs about the larger of the two, and a GPU
## that takes more than ~2/3 of the CPU side's time starts to show:
##     frame = F + max(0, G - OVERLAP x F)      (RENDER THREAD SEPARATE: OVERLAP_SEPARATE, nearly the larger of the two)
##   F  the CPU side of a frame:  F = X + tick x ticks(frame)
##      tick  one 60 Hz physics tick (the fight: the same at any graphics setting; EFFECTS & ANIMATION trims it a
##            little, TICK_K). A frame runs as many ticks as its time spans (60 / fps; at most 2 when a tick is
##            heavy: FrameGuard), so on a slow CPU every ms of per-frame work brings more ticks into the frame:
##            the laptop's 9.3 ms tick turns 1 ms a frame into ~2.2 ms of frame.
##      X     the per-frame work: the process pass (EFFECTS & ANIMATION scales the game's part, CPU_K), the render
##            submit and the engine, and the CPU the "GPU" knobs cost (CPU_EXTRA: the TSFs MODEL DETAIL and the
##            animation LOD pose, which counts world-view pixels so it grows with the picture's height; SWARM
##            ZOOM's walking BETA; BUILDING DETAIL, VIEW DISTANCE, VEGETATION and COCKPIT SCREENS' draw submits;
##            and the window itself: the cockpit and the HUD drawn at its size).
##   G  the GPU's time a frame (world view + window), for any settings: a x fixed(settings, window) +
##      b x pixels(settings, window), the reference costs below (ms on the laptop), fitted to this machine by the
##      passes' measured GPU times, each pass at its own window; the pick is predicted at the size the player
##      plays at (env "window": the screen in BORDERLESS / FULLSCREEN, the window maximized when WINDOWED).
## The pick: the CPU knob that holds the highest steady frame rate up to the monitor's refresh (at 60 fps and
## under, with margin to spare for the lows), then the GPU knobs spend what's left without costing frames: under
## the top rung (CPU-bound) only the GPU time the CPU side hides and a sliver of CPU (CPU_SPARE); holding the top
## rung, up to its frame time. Only cost / visual knobs: never the LOOK or a style, the display knobs (vsync, cap,
## window, FOV...) or CROWD DENSITY (refugee missions only, next mission); SHADOWS and VOLUMETRIC HAZE only ever off.
## 0.7.12: room kept for the biggest missions (MISSION_CPU), ceilings by the kind of card (limits_for), advice().

const OVERLAP := 0.65  # (the laptop: NATIVE's 18 ms GPU against its 19.8 ms CPU side cost 5.4 ms a frame)
## RENDER THREAD SEPARATE: the next frame is worked out while this one is drawn, so they overlap nearly whole. Four
## players' benchmark files (2026-12-15, 0.7.4, all SEPARATE): RX 580 0.91 / 0.92, GTX 1650 0.94, RTX 3050 0.95,
## RTX 3050 Ti 0.87. At 0.65 the RX 580's 47 and 81.5 fps were predicted as 39 and 66, and it was given POTATO.
const OVERLAP_SEPARATE := 0.92
const GPU_SAFETY := 1.08  # predicted GPU times for settings not measured, padded
const CPU_SAFETY := 1.15  # predicted CPU costs of the knobs, padded
const TARGET_K := 0.92  # a target frame rate holds when the CPU side is under this share of its frame time
const LOW_MARGIN := 0.85  # at 60 fps and under: a richer CPU knob only with this much margin (the lows)
const CPU_SPARE := 0.01  # CPU-bound under the top rung: the knobs may add this share of a frame to the CPU side
const LADDER := [240, 165, 144, 120, 100, 90, 75, 60, 50, 45, 40, 30]
const FLOOR_FPS := 60  # over this, a frame-rate target is never bought with a picture under FLOOR_TIER (decide)
const FLOOR_TIER := "retro"
const CHECK_K := 0.9  # the check pass: the pick fell short under this share of its predicted frame rate (recheck)
const CHECK_GPU_K := 1.1  # ... and the GPU is why when it took over this many times its predicted time
const STALL_K := 0.4  # a pass stalled (stall_ms) when over this share of its frames was neither the CPU's work nor the GPU's
const STALL_FRAME_MS := 17.5  # ... and its frames were longer than this (under ~57 fps: a driver's own 60 Hz vsync isn't a stall)
const TICK_HZ := 60.0  # (project physics_ticks_per_second)
const HEAVY_TICK_MS := 7.0  # (FrameGuard.SPIRAL_TICK_MS: a tick over it: at most 2 a frame, else 3)
## EFFECTS & ANIMATION (CPU): the process pass's game work against STANDARD (perf audit 2026-10-21), and a physics
## tick's (the laptop 2026-10-23: 9.31 ms a tick at STANDARD, 8.90 at LOW, 9.13 at POTATO: it trims the ticks little).
const CPU_K := {"potato": 0.88, "low": 0.93, "standard": 1.0, "high": 1.03}
const TICK_K := {"potato": 0.95, "low": 0.96, "standard": 1.0, "high": 1.01}
const REF_TICK_MS := 9.3  # the laptop's tick at STANDARD: CPU_EXTRA is its; another CPU's is scaled by its own tick
## TREE DESTRUCTION RANGE (CPU) 300 M: a physics tick this much heavier (the rounds look for trees out to 300 m, not 160:
## tools/perf tsff_7, 8 TSFs firing, +10-30 ms of the weapons' CPU a second of play on ~8 ms ticks, 2-6%; 2026-12-17).
## The pick: 300 M only with EFFECTS & ANIMATION STANDARD or HIGH, the top rung held, and held still with it (decide).
const TREE_FAR_TICK_K := 1.04
## INTEGRATED GRAPHICS: the passes before the CHECK fly this tier's GPU knobs at most (pass 1 the player's own, each GPU
## knob no heavier; the probe likewise: probe_for's env "pass_cap"). A weak chip sharing the PC's memory stopped
## responding in the test meant to protect it (0.7.7, Sentry NDIV-24, 2026-12-18: an Intel Iris Xe on VULKAN lost its
## device in pass 1 at SHARP; a Core Ultra's "Arc(TM) Graphics" froze there on DIRECTX 12). The pick itself is free,
## and the CHECK flies it, so a strong one still ends where it would have.
const PASS_CAP_IGPU := "retro"
## THE BIGGEST MISSIONS against the fly-through (docs/perf_audit.md 2026-12-22 / -23, an RTX 4090 / i5-12400): SEAWALL and
## BEACHHEAD's frames 16-30% longer, their GPU time 14-24% more, some 700 MB more video memory. A target of 60 fps or under
## leaves this much room where the PC has it (_decide_room), so that those hold it too: never at the price of the target or
## of a clear picture. Over 60 none is kept (75 in the fly-through is still about 60 there).
const MISSION_CPU := 1.2
const MISSION_GPU := 1.15
const MISSION_VIDEO_MB := 700.0
static var _res := {}


static func _tree_k(sel: Dictionary) -> float:
	return TREE_FAR_TICK_K if String(sel.get("treehits", "near")) == "far" else 1.0
## GPU reference costs (the laptop, re-derived 2026-10-23 from its four files: RETRO and the NATIVE probe in a
## 1280x720 window, the old CUSTOM pick and POTATO at 1920x1009; all four within 0.15 ms):
##   G = BASE + EXTRA + WIN_MS x window megapixels + PX_MS x world-view megapixels x AA_K
const BASE_MS := 2.7
const WIN_MS := 2.24  # a megapixel of window (the cockpit drawn at the window's size, the HUD, the window's pass)
const PX_MS := 2.09  # a megapixel of world view, no AA
const AA_K := {"off": 1.0, "fxaa": 1.06, "smaa": 1.06, "msaa2": 1.7, "msaa2s": 1.75, "msaa4": 2.5, "taa": 1.2}  # (SMAA, TAA: docs/shots/image_quality)
const EXTRA := {
	"models": {"potato": -0.2, "low": 0.0, "retro": 0.4, "sharp": 1.0, "native": 1.4},
	"view": {"near": -0.3, "medium": 0.0, "far": 0.4},
	"trees": {"potato": -0.5, "near": -0.2, "medium": 0.0, "far": 0.4},
	"buildings": {"potato": -0.1, "low": 0.0, "standard": 0.2, "high": 0.5},
	"swarm": {"off": 0.0, "standard": 0.1, "high": 0.2},
	"skyfx": {"low": 0.0, "medium": 0.6, "high": 1.2},
	"gore": {"potato": -0.05, "minimal": 0.0, "reduced": 0.1, "full": 0.3},
	"particles": {"potato": -0.05, "minimal": 0.0, "reduced": 0.1, "full": 0.3},
	"shadows": {"off": 0.0, "low": 1.2, "high": 2.4},
	"vfog": {"off": 0.0, "on": 1.0},  # (an estimate, not measured)
	"screens": {"potato": -0.2, "low": 0.0, "standard": 0.4, "high": 1.2, "max": 2.3},  # (COCKPIT VIEW CLASSIC only: NEW draws no side views)
}
## CONTACT SHADING and SKY QUALITY: GPU only, by the pixel of world view: what OFF saves, ms a megapixel. The costs
## above were fitted with both ON, so ON is 0 here. Estimates: scaled from an RTX 4090 (tools --gfx-ab 2026-12-15:
## off saved 0.25 / 0.19 ms at 1080p, 0.85 / 0.41 at 4K, where SKY / WEATHER FX HIGH -> LOW saved 0.29 / 0.75
## against 1.2 here), never measured on the laptop. SKY QUALITY draws nothing at SKY / WEATHER FX LOW.
## LIT GROUND, LIGHT SHAFTS, HEAT HAZE, BETA CLARITY: all under that run's noise (0.3 ms at 4K), so next to nothing here; set
## with the rest of a tier so that a light pick is the whole of it (until 0.7.12 a POTATO pick left them on).
const PX_OFF := {"ssao": 0.6, "sky": 0.35, "litground": 0.1, "shafts": 0.05, "haze": 0.05, "clarity": 0.03}
## The order a tier sheds them in before the next tier down is tried (decide).
const SHED := ["ssao", "sky"]
## CPU costs of the "GPU" knobs: ms a frame on the laptop, against the cheapest choice (docs/perf_audit.md
## 2026-10-23). Process pass:
##   MODEL DETAIL  at a world view MODEL_REF_H lines tall, x clamp((height - 400) / 609, 0.12, 1.5): the animation
##                 LOD poses a machine by its height in world-view pixels (the i5-12400's fly-through: 1.4 full
##                 poses a frame at 480 lines, 2.9 at 1009, whatever MODEL DETAIL), and the laptop's old pick
##                 (FULL WINDOW 1009 lines, FAR) spent 3.15 ms a frame in the 'model' section against RETRO's 0.54.
##   SWARM ZOOM    the zoom inset's walking BETA (while zoomed: an average).
##   window        (not a knob) the cockpit and HUD drawn at the window's size: WIN_CPU_MS a line over 720
##                 (the laptop's POTATO at 1920x1009: +0.67 ms process pass against RETRO at 1280x720, its lighter
##                 CPU knob included).
## Render submit (the laptop's render submit + frame setup: RETRO 2.70, NATIVE's GPU knobs 2.71, the old pick 2.73,
## POTATO 1.75 ms): VIEW DISTANCE and VEGETATION most of POTATO's saving, BUILDING DETAIL and COCKPIT SCREENS
## next to nothing in COCKPIT VIEW NEW (x CLASSIC_SCREENS_K in CLASSIC: three more views to submit).
const MODEL_REF_H := 1009.0
const WIN_CPU_MS := 0.003
const CLASSIC_SCREENS_K := 4.0
## TSF ANIMATION RANGE (CPU) NEAR: MODEL DETAIL's figures below were measured with every TSF animated as FAR does (NEAR came
## 2026-12-14: the 'model' section 5.11 -> 3.67 ms with 15 TSFs, 3.08 -> 2.27 with 7, docs/perf_audit.md): x this.
const ANIM_NEAR_K := 0.73
const CPU_PROC := {
	"models": {"potato": 0.0, "low": 0.3, "retro": 0.6, "sharp": 2.4, "native": 3.0},
	"swarm": {"off": 0.0, "standard": 0.2, "high": 0.5},
}
const CPU_RENDER := {
	"view": {"near": 0.0, "medium": 0.2, "far": 0.4},
	"trees": {"potato": 0.0, "near": 0.15, "medium": 0.25, "far": 0.4},
	"buildings": {"potato": 0.0, "low": 0.0, "standard": 0.05, "high": 0.15},
	"screens": {"potato": 0.0, "low": 0.05, "standard": 0.1, "high": 0.15, "max": 0.25},
}
## The GPU knobs it sets (each one's choices cheapest first).
const GPU_KEYS := ["res", "aa", "models", "skyfx", "sky", "ssao", "litground", "shafts", "haze", "clarity", "view", "trees", "buildings", "swarm", "screens"]
## Off in every preset: a player's own ON stays at SHARP and NATIVE, and goes off with the lighter tiers (never turned on).
const ONLY_DOWN := ["shadows", "vfog"]
const CHOICES := {
	"res": ["potato", "low", "retro", "medium", "sharp", "native"], "aa": ["off", "fxaa", "msaa2", "msaa2s", "msaa4"], "models": ["potato", "low", "retro", "sharp", "native"],
	"skyfx": ["low", "medium", "high"], "sky": ["off", "on"], "ssao": ["off", "on"], "litground": ["off", "on"], "shafts": ["off", "on"], "haze": ["off", "on"], "clarity": ["off", "on"], "view": ["near", "medium", "far"], "trees": ["potato", "near", "medium", "far"],
	"buildings": ["potato", "low", "standard", "high"], "swarm": ["off", "standard", "high"], "screens": ["potato", "low", "standard", "high", "max"],
	"cpufx": ["potato", "low", "standard", "high"], "gore": ["potato", "minimal", "reduced", "full"], "particles": ["potato", "minimal", "reduced", "full"],
}
const TIERS := ["native", "sharp", "medium", "retro", "low", "potato"]
## The knobs' names in the reasons (Game.GFX's labels).
const NAMES := {"res": "RENDER RESOLUTION", "aa": "ANTI-ALIASING", "models": "MODEL DETAIL", "skyfx": "SKY / WEATHER FX", "sky": "SKY QUALITY", "ssao": "CONTACT SHADING",
	"litground": "LIT GROUND", "shafts": "LIGHT SHAFTS", "haze": "HEAT HAZE", "clarity": "BETA CLARITY", "view": "VIEW DISTANCE", "trees": "VEGETATION", "buildings": "BUILDING DETAIL",
	"swarm": "SWARM ZOOM DETAIL", "screens": "COCKPIT SCREENS", "shadows": "SHADOWS", "vfog": "VOLUMETRIC HAZE"}


## The world view's size at RENDER RESOLUTION `res` in a window `win` (main.gd _apply_quality's sizes).
static func world_size(res: String, win: Vector2i) -> Vector2:
	if res == "potato":
		if win.y <= 0:
			return Vector2(480, 270)
		var n := maxi(1, roundi(win.y / 270.0))  # (main.gd: the window over a whole number)
		return Vector2(ceilf(win.x / float(n)), ceilf(win.y / float(n)))
	if res == "low":
		return Vector2(640, 360)
	if res == "retro" or win.y <= 0:
		return Vector2(854, 480)
	if res.begins_with("fsr") or res.begins_with("dlss"):  # Manual only. DLSS may refine these estimates for the actual GPU.
		var s := preload("res://scripts/upscale_options.gd").scale_for(res, win)
		return (Vector2(win) * s).floor().max(Vector2.ONE)  # Forward+ truncates the internal size
	var h := clampi(roundi(win.y * float({"medium": 0.5, "sharp": 2.0 / 3.0}.get(res, 1.0))), mini(600 if res == "medium" else 720, win.y), win.y)
	return Vector2(roundi(h * float(win.x) / win.y), h)


## The world view's megapixels.
static func pixels(res: String, win: Vector2i) -> float:
	var s := world_size(res, win)
	return s.x * s.y / 1e6


static func _win(env: Dictionary) -> Vector2i:
	return env.get("window", Vector2i(1920, 1080))


## The settings' reference GPU cost in env's window: (fixed ms, pixel ms), laptop units.
static func ref_cost(sel: Dictionary, env: Dictionary) -> Vector2:
	var win := _win(env)
	var f := BASE_MS + WIN_MS * win.x * win.y / 1e6
	for k in EXTRA:
		if k == "screens" and String(sel.get("cockpitview", "new")) != "classic":
			continue
		f += float((EXTRA[k] as Dictionary).get(String(sel.get(k, "")), 0.0))
	var res := String(sel.get("res", "retro"))
	var mp := pixels(res, win)
	var aa := "off" if res.begins_with("fsr2") or res.begins_with("fsr31") or res.begins_with("dlss") else String(sel.get("aa", "off"))
	var px := mp * float(AA_K.get(aa, 1.0)) * PX_MS
	for k in PX_OFF:
		if String(sel.get(k, "on")) == "off" or (k == "sky" and String(sel.get("skyfx", "")) == "low"):
			px -= mp * float(PX_OFF[k])
	return Vector2(f, px)


## The settings' CPU cost a frame in env's window, laptop ms: (process pass, render submit).
static func cpu_cost(sel: Dictionary, env: Dictionary) -> Vector2:
	var win := _win(env)
	var p := WIN_CPU_MS * maxf(win.y - 720.0, 0.0)
	var h := world_size(String(sel.get("res", "retro")), win).y
	p += float((CPU_PROC["models"] as Dictionary).get(String(sel.get("models", "")), 0.0)) * clampf((h - 400.0) / (MODEL_REF_H - 400.0), 0.12, 1.5) \
		* (1.0 if String(sel.get("tsfanim", "near")) == "far" else ANIM_NEAR_K)
	p += float((CPU_PROC["swarm"] as Dictionary).get(String(sel.get("swarm", "")), 0.0))
	var r := 0.0
	for k in CPU_RENDER:
		var v := float((CPU_RENDER[k] as Dictionary).get(String(sel.get(k, "")), 0.0))
		if k == "screens" and String(sel.get("cockpitview", "new")) == "classic":
			v *= CLASSIC_SCREENS_K
		r += v
	return Vector2(p, r)


## A pass's measured GPU ms a frame (world view + window; 0: not measurable, headless or Compatibility).
static func pass_gpu(s: Dictionary) -> float:
	return float(s.get("gpu_world_ms", 0.0)) + float(s.get("gpu_window_ms", 0.0))


static func pass_frame(s: Dictionary) -> float:
	return 1000.0 / maxf(float(s.get("fps", 1.0)), 0.1)


## The wait in a pass's frames that neither the CPU's work nor the GPU's explains, ms a frame; 0: none worth the
## name (or the GPU wasn't timed). A player's RTX 3050 laptop, 2026-12-16: the check pass at 48.8 ms a frame, the
## CPU side 22 and the GPU 14.6 side by side, 4.1 GB of video memory in use. Not the CPU's speed: model() leaves
## such a pass out. Five healthy files: 1-3 ms, under 0.2 of a frame.
static func stall_ms(s: Dictionary) -> float:
	var g := pass_gpu(s)
	var c := float(s.get("cpu_mean_ms", 0.0))
	if g <= 0.0 or c <= 0.0:
		return 0.0
	var fr := pass_frame(s)
	var rest := fr - maxf(c + float(s.get("render_cpu_ms", 0.0)), g)
	return rest if fr > STALL_FRAME_MS and rest > STALL_K * fr else 0.0


## The window a pass flew in: its summary's (FpsBench "window"), or the pass's "win", or env "pass_window" / "window".
static func pass_window(p: Dictionary, env: Dictionary) -> Vector2i:
	var w = (p["s"] as Dictionary).get("window", null)
	if w is Vector2i and (w as Vector2i).y > 0:
		return w
	if p.get("win", null) is Vector2i and (p["win"] as Vector2i).y > 0:
		return p["win"]
	return env.get("pass_window", _win(env))


static func frame_of(f: float, g: float, ov := OVERLAP) -> float:
	return f + maxf(0.0, g - ov * f)


## The overlap in this run's thread model (env "render_thread"): the passes flew in it, and it's what's predicted for
## (a pick that turns SEPARATE on is predicted on one thread: only ever better).
static func overlap(env: Dictionary) -> float:
	return OVERLAP_SEPARATE if String(env.get("render_thread", "single")) == "separate" else OVERLAP


## How many physics ticks a frame of `ms` runs (FrameGuard's cap: 2 when a tick is heavy, else 3).
static func ticks_in(ms: float, tick: float) -> float:
	return minf(TICK_HZ * ms / 1000.0, 2.0 if tick > HEAVY_TICK_MS else 3.0)


## The CPU side at a steady `rate` fps.
static func f_at_rate(x: float, tick: float, rate: float) -> float:
	return x + tick * ticks_in(1000.0 / rate, tick)


## The frame uncapped (and its CPU side), a GPU of `g` ms: frame = F(frame) + max(0, g - ov x F(frame)).
static func op_frame(x: float, tick: float, g: float, ov := OVERLAP) -> Vector2:
	var t := x + tick
	var f := t
	for i in 40:
		f = x + tick * ticks_in(t, tick)
		t = frame_of(f, g, ov)
	return Vector2(t, f)


## The highest steady frame rate on the ladder (up to `top`) the CPU holds; 0: not even 30.
static func target_for(x: float, tick: float, top: int) -> int:
	var rungs: Array = [top]
	for r in LADDER:
		if r < top:
			rungs.append(r)
	for r in rungs:
		if f_at_rate(x, tick, r) <= TARGET_K * 1000.0 / r:
			return r
	return 0


## Pass 2's settings, from pass 1 (the player's own): GPU-bound (or already at the top): the light probe
## (preset LOW's GPU knobs: the CPU side measured clean); otherwise the heavy one (NATIVE's: how the GPU scales).
## "same": it's what pass 1 flew (a ceiling at the bottom): nothing to learn from another flight, so none is flown. env
## "probe_cap": the heavy one no heavier than that tier (a card with little video memory), whatever pass 1 flew.
## Everything else (the CPU knob, gore, particles, the look) as in pass 1. env "pass_cap" (a tier: integrated graphics,
## or a test that died on this card): both no heavier than it, so a heavy probe no heavier than pass 1 is the light one.
static func probe_for(first: Dictionary, presets: Dictionary, env: Dictionary) -> Dictionary:
	var s: Dictionary = first["s"]
	var sel: Dictionary = (first["sel"] as Dictionary).duplicate()
	var heavy := sel.duplicate()
	var lite := sel.duplicate()
	for k in GPU_KEYS:
		heavy[k] = String(presets["native"].get(k, sel.get(k, "")))
		lite[k] = String(presets["low"].get(k, sel.get(k, "")))
	var cap := String(env.get("pass_cap", ""))
	var gpu_bound := pass_gpu(s) > overlap(env) * pass_frame(s)
	if cap != "":
		heavy = capped(heavy, cap, presets)
		lite = capped(lite, cap, presets)
		if gpu_bound and _same_gpu(lite, sel):
			lite = capped(lite, "potato", presets)  # (pass 1 flew LOW already, and its GPU was the limit: lighter still shows the CPU side)
	elif String(env.get("probe_cap", "")) != "":
		heavy = capped(heavy, String(env["probe_cap"]), presets)
	var penv := {"window": pass_window(first, env)}
	var r1 := ref_cost(sel, penv)
	var rh := ref_cost(heavy, penv)
	var light := gpu_bound or stall_ms(s) > 0.0 or r1.x + r1.y >= 0.85 * (rh.x + rh.y)
	return {"sel": lite if light else heavy, "label": "LIGHT GPU SETTINGS (MEASURING THE CPU)" if light else "HEAVY GPU SETTINGS (MEASURING THE GPU)", "light": light,
		"same": _same_gpu(lite if light else heavy, sel)}


static func _same_gpu(a: Dictionary, b: Dictionary) -> bool:
	for k in GPU_KEYS + ONLY_DOWN:
		if String(a.get(k, "")) != String(b.get(k, "")):
			return false
	return true


## `sel` with every GPU knob no heavier than preset `tier`'s (a choice the auto-configure doesn't rank, FSR or SMAA /
## TAA: the tier's). The CPU knob, the tree range, gore, particles and the look as they are.
static func capped(sel: Dictionary, tier: String, presets: Dictionary) -> Dictionary:
	var out := sel.duplicate()
	for k in GPU_KEYS:
		var ch: Array = CHOICES[k]
		var top := String(presets[tier].get(k, ""))
		var j := ch.find(top)
		var i := ch.find(String(sel.get(k, "")))
		if j >= 0 and (i < 0 or i > j):
			out[k] = top
	if TIERS.find(tier) >= TIERS.find(FLOOR_TIER):
		_shut(out)
	return out


## ONLY_DOWN's knobs off.
static func _shut(sel: Dictionary) -> void:
	for k in ONLY_DOWN:
		if sel.has(k):
			sel[k] = "off"


## The GPU tier settings come to: the heaviest preset whose GPU knobs cost no more (reference costs at 1920x1080).
static func tier_of(sel: Dictionary, presets: Dictionary) -> String:
	var env := {"window": Vector2i(1920, 1080)}
	var rc := ref_cost(sel, env)
	for t in TIERS:
		var s := sel.duplicate()
		for k in GPU_KEYS:
			s[k] = String(presets[t].get(k, s.get(k, "")))
		var r := ref_cost(s, env)
		if r.x + r.y <= (rc.x + rc.y) * 1.001 + 1e-4:
			return t
	return "potato"


## The next tier down (POTATO: itself), after a crash at `t`: past MEDIUM, too close to SHARP to be the safe one.
static func lighter_tier(t: String) -> String:
	var i := TIERS.find("medium" if t == "sharp" else t)
	return String(TIERS[mini(i + 1, TIERS.size() - 1)]) if i >= 0 else "potato"


## The lighter of two tiers ("": none).
static func lighter_of(a: String, b: String) -> String:
	if a == "" or b == "":
		return b if a == "" else a
	return a if TIERS.find(a) >= TIERS.find(b) else b


## Integrated graphics (or a software / virtual adapter), from the engine's device type (RenderingDevice.DeviceType)
## and the adapter's name. The name counts too: on DIRECTX 12 the engine calls any adapter with dedicated video memory
## discrete, and Intel's and AMD's integrated chips report some. Intel: all but the Arc A-series and B570 / B580 class
## cards (a Core Ultra's "Arc(TM) Graphics", 130V / 140V / 140T, B370 / B390 are integrated; Iris Xe MAX counted with
## them). AMD: "Radeon(TM) Graphics", "Vega 8 Graphics", "RX Vega 11 Graphics", "780M", "8060S", "R7 Graphics".
## Qualcomm Adreno, ARM Mali, PowerVR, Apple; Microsoft's software renderer. A discrete card taken for integrated
## only flies lighter passes: the pick is the model's either way, and the CHECK flies it.
static func integrated_gpu(dev_type: int, vendor: String, adapter: String) -> bool:
	if dev_type in [RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU, RenderingDevice.DEVICE_TYPE_VIRTUAL_GPU, RenderingDevice.DEVICE_TYPE_CPU]:
		return true
	var v := vendor.to_lower()
	var n := adapter.to_lower()
	if v == "arm" or v == "apple":
		return true
	for w in ["adreno", "qualcomm", "mali", "powervr", "imgtec", "apple m", "basic render", "llvmpipe", "swiftshader"]:
		if v.contains(w) or n.contains(w):
			return true
	if v.contains("intel") or n.contains("intel"):
		return _re("arc(\\(tm\\))?\\s+(pro\\s+)?(a\\d{2,3}|b[5-9]\\d{2})").search(n) == null
	if n.contains("radeon") or v.contains("amd") or v.begins_with("ati"):
		return _re("radeon(\\(tm\\))?\\s+(graphics|r\\d\\s+graphics|\\d{3}m|\\d{4}s)|vega\\s*\\d+\\s+graphics").search(n) != null
	return false


## How strong an integrated chip is: "" (not integrated), "old" (HD / UHD, Iris Plus, a plain "Intel(R) Graphics", Vega 3-11,
## software renderers), "mid" (Iris Xe, a Core Ultra's "Arc(TM) Graphics", "Radeon(TM) Graphics", 680M, Adreno), "strong"
## (780M / 880M / 890M, 80x0S, Arc 130V / 140V / 140T, B3xx, Apple). An unknown one: "old".
static func gpu_class(dev_type: int, vendor: String, adapter: String) -> String:
	if not integrated_gpu(dev_type, vendor, adapter):
		return ""
	var n := adapter.to_lower()
	if dev_type == RenderingDevice.DEVICE_TYPE_CPU or _re("basic render|llvmpipe|swiftshader").search(n) != null:
		return "old"
	if _re("arc(\\(tm\\))?\\s+(pro\\s+)?(1[34]0[tv]|b3\\d\\d)|radeon(\\(tm\\))?\\s+(7[68]0m|8[6-9]0m|8\\d{3}s)|apple m").search(n) != null:
		return "strong"
	if _re("iris(\\(r\\))?\\s+xe|arc(\\(tm\\))?\\s+graphics|radeon(\\(tm\\))?\\s+(graphics|\\d{3}m)|adreno").search(n) != null:
		return "mid"
	return "old"


## What a card may be flown at and given, by its class, the PC's memory (GB; 0: unknown) and the card's own (MB; 0:
## unknown): {"pass": passes 1 and 2's heaviest tier, "probe": pass 2's alone, "pick": the pick's; "": no ceiling}.
## Integrated graphics are where the test's crashes are (0.7.7-0.7.11's reports to 2026-12-23: 9 of 13, all 7 lost devices;
## an Iris Xe at RETRO, UHD 620s at LOW and POTATO), and 7 of a day's 8 graphics failures in play were integrated chips on POTATO
## or RETRO already: they share the PC's memory, so with 8 GB of it they go one lighter.
static func limits_for(cls: String, ram_gb: float, vram_mb: float) -> Dictionary:
	var small := ram_gb > 0.0 and ram_gb <= 8.5
	match cls:
		"old":
			return {"pass": "potato", "probe": "", "pick": "potato" if small else "low"}
		"mid":
			return {"pass": "potato" if small else "low", "probe": "", "pick": "low" if small else "retro"}
		"strong":
			return {"pass": "low" if small else PASS_CAP_IGPU, "probe": "", "pick": "retro" if small else ""}
	if vram_mb > 0.0 and vram_mb <= 2200.0:
		return {"pass": "low", "probe": "", "pick": "retro"}
	if vram_mb > 0.0 and vram_mb <= 4400.0:
		return {"pass": "", "probe": "sharp", "pick": "sharp"}
	return {"pass": "", "probe": "", "pick": ""}


## Whether a pass that never ended points at the graphics load (then the next test, and the pick, stay under it). Not on a
## discrete card that an earlier pass of the same test measured well under its limit: an RTX 4090 at 0.7 ms of a 2 ms
## frame crashed loading pass 2 (2026-12-22, an i9-13900K), and was held to POTATO for it.
static func death_is_load(rec: Dictionary, cls: String) -> bool:
	if cls != "":
		return true
	var g := float(rec.get("gpu_ms", 0.0))
	var fr := float(rec.get("frame_ms", 0.0))
	return g <= 0.0 or fr <= 0.0 or g >= 0.5 * fr


## The settings for a PC the test isn't flown on (its flights crashed, or its chip is likely to): `tier`'s GPU knobs, the
## CPU knob by the processor's threads. decide()'s shape, "safe": true, no frame rates.
static func safe_pick(current: Dictionary, presets: Dictionary, tier: String, threads: int) -> Dictionary:
	var fx := "potato" if threads > 0 and threads <= 4 else "low"
	var sel := {}
	for k in GPU_KEYS + ONLY_DOWN:
		sel[k] = String(presets[tier].get(k, current.get(k, "")))
	if String(current.get("look", "")) == "original":
		sel["skyfx"] = "low"
		sel["sky"] = String(current.get("sky", sel["sky"]))
	sel["cpufx"] = fx
	for k in ["tsfanim", "treehits"]:
		sel[k] = "near"
	for k in ["gore", "particles", "crowd"]:
		sel[k] = String(presets["potato" if fx == "potato" else "low"].get(k, ""))
	var changes: Array = []
	for k in sel:
		if String(current.get(k, "")) != sel[k]:
			changes.append([k, String(current.get(k, "")), sel[k]])
	return {"safe": true, "sel": sel, "changes": changes, "tier": tier, "cpufx": fx, "target_fps": 0, "limit": "", "gpu_known": false,
		"reasons": ["%s's graphics settings, picked without a test flight." % tier.to_upper(), "EFFECTS & ANIMATION (CPU) %s: this processor runs %d threads." % [fx.to_upper(), threads]]}


## The graphics cards in Windows' registry (reg.exe's text for HardwareInformation.qwMemorySize and DriverDesc under the
## display class key): {name: video memory in MB (0: none said)}.
static func parse_adapters(mem_text: String, desc_text: String) -> Dictionary:
	var mem := {}
	var key := ""
	for line in mem_text.split("\n"):
		var l := line.strip_edges()
		if l.begins_with("HKEY"):
			key = l
		elif l.contains("REG_QWORD"):
			mem[key] = float(l.get_slice("REG_QWORD", 1).strip_edges().hex_to_int()) / 1048576.0
	var out := {}
	for line in desc_text.split("\n"):
		var l := line.strip_edges()
		if l.begins_with("HKEY"):
			key = l
		elif l.contains("REG_SZ"):
			var n := l.get_slice("REG_SZ", 1).strip_edges()
			out[n] = maxf(float(out.get(n, 0.0)), float(mem.get(key, 0.0)))
	return out


## A discrete card among `names` when the game runs on integrated graphics ("": none). A card's driver can outlive it.
static func other_discrete(names: Array, cls: String) -> String:
	if cls == "":
		return ""
	for n in names:
		if _re("nvidia|geforce|radeon|arc").search(String(n).to_lower()) != null and not integrated_gpu(RenderingDevice.DEVICE_TYPE_DISCRETE_GPU, "", String(n)):
			return String(n)
	return ""


## What the player can do about it, plain, the most useful first. f: {"limit": decide's, "cls", "other_gpu", "ram_gb",
## "ram_free_gb", "vram_mb", "video_mb" (the passes' peak), "stall" (ms a frame), "target", "refresh", "caps" (FPS CAP's
## choices), "mission_fps" (the pick's there), "fps_cap", "heavy_models" (STREET TREES or ARMY MODELS on DETAILED), "window" (Vector2i), "crashed"}.
static func advice(f: Dictionary) -> Array[String]:
	var out: Array[String] = []
	if String(f.get("other_gpu", "")) != "":
		out.append("The game is running on the chip built into your processor, but Windows also lists another card, %s. In Windows, open Settings > System > Display > Graphics, add the game, set it to High performance, restart it and run this test again." % String(f["other_gpu"]))
	if f.get("crashed", false):
		out.append("An earlier test crashed while the graphics card was barely working, so lower graphics settings may not help. Update your graphics driver. On an Intel 13th or 14th gen i7 or i9, update the BIOS too.")
	var free := float(f.get("ram_free_gb", 0.0))
	if free > 0.0 and free < 2.5:
		out.append("Only %.1f GB of memory was free%s. Close browsers and other programs before you play." % [free, ", and your graphics chip shares it" if String(f.get("cls", "")) != "" else ""])
	var vram := float(f.get("vram_mb", 0.0))
	var used := float(f.get("video_mb", 0.0))
	if String(f.get("cls", "")) == "" and vram > 0.0 and used > 0.0 and used + MISSION_VIDEO_MB > 0.9 * vram:
		out.append("Your graphics card has %.0f GB of its own memory and the biggest missions come close to filling it. Close browsers and other games first%s." % [vram / 1024.0,
			", and set STREET TREES and ARMY & CIVILIAN MODELS to LIGHT" if f.get("heavy_models", false) else ""])
	if float(f.get("stall", 0.0)) > 0.0:
		out.append("Something held the game up during the test. If this is a laptop, plug it in and set Windows to its best performance power mode.")
	var win: Vector2i = f.get("window", Vector2i.ZERO)
	if String(f.get("limit", "")) in ["gpu", "both"] and win.x * win.y > 2600 * 1500:
		out.append("You're playing at %dx%d. A smaller window makes the graphics card's work much lighter." % [win.x, win.y])
	var t := int(f.get("target", 0))
	var cap := int(f.get("fps_cap", 0))
	var there := float(f.get("mission_fps", 0.0))
	if t > 0 and there > 0.0 and there < 0.9 * float(f.get("refresh", 60.0)):
		var best := 0
		for c in f.get("caps", []):
			if int(c) <= there:
				best = maxi(best, int(c))
		if best >= 0.75 * there and (cap == 0 or cap > best):  # (never one that throws much of the frame rate away)
			out.append("If the frame rate jumps about, set FPS CAP to %d. A steady %d feels smoother." % [best, best])
	return out


static func _re(p: String) -> RegEx:
	if not _res.has(p):
		_res[p] = RegEx.create_from_string(p)
	return _res[p]


## The machine, from its passes: the CPU side from the pass the GPU left freest (a tick, the process pass, the
## render submit and engine), the GPU fitted over every pass (each at its own window). STANDARD's CPU knob.
## A stalled pass (stall_ms) is left out; with every pass stalled, the wait is taken off the CPU side.
## Returns {"ab", "tick_std", "proc_std", "eng", "speed", "p99_std", "gpu_known"}.
static func model(all: Array, env: Dictionary) -> Dictionary:
	var passes := all.filter(func(p): return stall_ms(p["s"]) <= 0.0)
	if passes.is_empty():
		passes = all
	var best := -1
	var best_r := INF
	var gpu_known := false
	for i in passes.size():
		gpu_known = gpu_known or pass_gpu(passes[i]["s"]) > 0.0
	for i in passes.size():
		var s: Dictionary = passes[i]["s"]
		var r := pass_gpu(s) / pass_frame(s) if gpu_known else pass_frame(s)
		if r < best_r:
			best_r = r
			best = i
	var bs: Dictionary = passes[best]["s"]
	var bsel: Dictionary = passes[best]["sel"]
	var bfx := String(bsel.get("cpufx", "standard"))
	var bframe := pass_frame(bs)
	var bc := float(bs.get("cpu_mean_ms", 0.0))
	var bg := pass_gpu(bs)
	var f_meas := bframe - stall_ms(bs)
	var ov := overlap(env)
	if gpu_known and bg > ov * bframe:
		f_meas = clampf((bframe - bg) / (1.0 - ov), bc, bframe)  # (GPU-bound even there: F from the overlap)
	var phys := float(bs.get("physics_ms", -1.0))
	var proc := float(bs.get("process_ms", -1.0))
	if phys < 0.0 or proc < 0.0:
		phys = 0.8 * bc  # (an older summary: the laptop's split)
		proc = bc - phys
	var ticks := float(bs.get("ticks", 0.0))
	if ticks <= 0.0:
		ticks = ticks_in(bframe, phys / maxf(TICK_HZ * bframe / 1000.0, 0.05))  # (an older summary: from its frame time)
	var tick_std := phys / maxf(ticks, 0.05) / float(TICK_K.get(bfx, 1.0)) / _tree_k(bsel)
	var speed := clampf(tick_std / REF_TICK_MS, 0.15, 5.0)  # (this CPU against the laptop's: the CPU costs' scale)
	var cc := cpu_cost(bsel, {"window": pass_window(passes[best], env)}) * speed
	var proc_std := maxf(proc - cc.x, 0.3 * proc) / float(CPU_K.get(bfx, 1.0))
	var eng := maxf(f_meas - phys - proc - cc.y, 0.0)  # (the render submit and the engine, the knobs' share out)
	var pts: Array = []  # [fixed, px, g]
	for p in passes:
		var s: Dictionary = p["s"]
		var rc := ref_cost(p["sel"], {"window": pass_window(p, env)})
		var g := pass_gpu(s)
		if not gpu_known:
			var fr := pass_frame(s)
			g = fr - (1.0 - ov) * f_meas if fr > 1.05 * f_meas else 0.6 * f_meas * (rc.x + rc.y) / maxf(_max_ref(passes, env), 0.01)
		pts.append([rc.x, rc.y, maxf(g, 0.01)])
	return {"ab": _fit(pts), "tick_std": tick_std, "proc_std": proc_std, "eng": eng, "speed": speed, "gpu_known": gpu_known, "overlap": ov,
		"p99_std": float(bs.get("cpu_p99_ms", 0.0)) / float(CPU_K.get(bfx, 1.0))}


## model()'s machine in the biggest missions: the CPU's work x kc, the GPU's x kg (MISSION_CPU, MISSION_GPU).
static func _mission(m: Dictionary, kc: float, kg: float) -> Dictionary:
	var out := m.duplicate()
	for k in ["tick_std", "proc_std", "eng", "speed"]:
		out[k] = float(m[k]) * kc
	out["ab"] = (m["ab"] as Vector2) * kg
	return out


## The per-frame CPU work at `sel` in env's window (`pad`: the knobs' costs padded by CPU_SAFETY).
static func x_of(m: Dictionary, sel: Dictionary, env: Dictionary, pad := true) -> float:
	var cc := cpu_cost(sel, env)
	return float(m["eng"]) + float(m["proc_std"]) * float(CPU_K.get(String(sel.get("cpufx", "standard")), 1.0)) + float(m["speed"]) * (cc.x + cc.y) * (CPU_SAFETY if pad else 1.0)


static func tick_of(m: Dictionary, sel: Dictionary) -> float:
	return float(m["tick_std"]) * float(TICK_K.get(String(sel.get("cpufx", "standard")), 1.0)) * _tree_k(sel)


## The frame predicted for any settings `sel` in env's window, from model() (unpadded: the unit test checks it
## against measured runs): {fps, frame_ms, cpu_ms (F), x_ms, tick_ms, gpu_ms}.
static func predict(m: Dictionary, sel: Dictionary, env: Dictionary) -> Dictionary:
	var tick := tick_of(m, sel)
	var x := x_of(m, sel, env, false)
	var g := _gpu(sel, m["ab"], env) / GPU_SAFETY
	var op := op_frame(x, tick, g, float(m["overlap"]))
	return {"fps": 1000.0 / op.x, "frame_ms": op.x, "cpu_ms": op.y, "x_ms": x, "tick_ms": tick, "gpu_ms": g}


## The decision. passes: [{"sel": {gfx key: choice id} the pass flew, "s": its FpsBench summary (its "window",
## "process_ms", "physics_ms", "ticks"; older summaries without them: estimated), "win" (optional) its window,
## "own" (optional, false: pass 1 flew lighter GPU knobs than the player's)}], the player's own settings first.
## current: the player's gfx_sel. presets: Game.PRESETS. env: {"window":
## Vector2i the size the player plays at (the pick is predicted there), "window_note": how it was found (the
## results' words), "pass_window": the passes' (when their summaries lack it), "refresh": Hz (<= 0: unknown, 60),
## "fps_cap": the player's FPS CAP (0 unlimited), "render_thread": this run's thread model ("single" / "separate"),
## "gpu_ref_cap" (optional): nothing heavier for the GPU (reference costs at the play size), "pick_cap" (optional): no GPU
## knob over that tier's (limits_for, or a test that died), "notes" (optional): lines
## for the reasons}.
## Returns {"sel": the knobs it sets, "changes": [[key, from, to]], "reasons": [..], "target_fps", "tier", "cpufx",
## "before": {fps, low1} (measured; "predicted": true when pass 1 wasn't theirs), "after": {fps, low1} (predicted, at the play size), "cpu_frame_ms",
## "game_cpu_ms", "gpu_ms", "gpu_limit_ms", "gpu_known", "pass_window", "play_window", "window_note",
## "mission": {fps, low1} (after's, estimated for the biggest missions), "limit": what holds the frame rate or the picture
## back ("cpu", "gpu", "both", "cap": the ceiling, "none"), "reserved": room kept for the biggest missions,
## "cpu_ms" (the knobs' CPU a frame over the cheapest), "cpu_limit_ms" (what they may take), "model"}.
static func decide(passes: Array, current: Dictionary, presets: Dictionary, env: Dictionary) -> Dictionary:
	var top := roundi(float(env.get("refresh", 60.0)))  # (59.94 Hz: 60)
	if top <= 0:
		top = 60
	var cap := int(env.get("fps_cap", 0))
	if cap > 0:
		top = mini(top, cap)
	if env.has("top"):
		top = mini(top, int(env["top"]))  # (recheck: the target lowered)
	top = clampi(top, 30, 360)
	var floor_tier := lighter_of(FLOOR_TIER, String(env.get("pick_cap", "")))  # (a ceiling under it: the best there is to have)
	var r := _decide_room(passes, current, presets, env, top)
	# A fast screen on a modest GPU (a player's Ryzen 7 / RTX 3050 laptop at 144 Hz, 2026-12-15: its CPU holds 144
	# fps at the lightest settings, nothing its GPU draws fits a 6.9 ms frame, so the pick was POTATO's picture):
	# over FLOOR_FPS the picture comes first. The CPU holding a rung and no tier of FLOOR_TIER or better
	# fitting there: the target steps down the ladder until one does, or to FLOOR_FPS (there: as before).
	var tried := top
	var all := [[top, r]]
	while int(r["target_fps"]) >= FLOOR_FPS and tried > FLOOR_FPS and TIERS.find(String(r["tier"])) > TIERS.find(floor_tier):
		var next := int(r["target_fps"]) if int(r["target_fps"]) < tried else 0  # (CPU-bound under the top: that rung as the top first)
		for rung in LADDER:
			if next > 0:
				break
			if rung < tried and rung >= FLOOR_FPS:
				next = rung
				break
		if next == 0:
			break
		tried = next
		r = _decide_room(passes, current, presets, env, tried)
		all.append([tried, r])
	# (not even FLOOR_FPS leaves room for FLOOR_TIER: the highest rung that keeps the tier found there)
	var kept := TIERS.find(String(r["tier"])) <= TIERS.find(floor_tier)
	if not kept:
		for a in all:
			if int(a[1]["target_fps"]) == int(a[0]) and String(a[1]["tier"]) == String(r["tier"]):
				tried = a[0]
				r = a[1]
				break
	if tried != top:
		var rs: Array = r["reasons"]
		for i in rs.size():
			if String(rs[i]).begins_with("Target:"):
				rs.insert(i + 1, "This PC's CPU could hold %d fps, but its GPU can't draw a clear picture that fast: the target is %d fps%s." % [top, tried,
					(", the picture kept at %s or better" % floor_tier.to_upper()) if kept else ""])
				break
		r["top_fps"] = top
		r["limit"] = "gpu"
	return r


## _decide_at's pick with room kept for the biggest missions (MISSION_CPU, MISSION_GPU), where that costs neither the target
## nor a tier under SHARP; otherwise on the fly-through's own figures.
static func _decide_room(passes: Array, current: Dictionary, presets: Dictionary, env: Dictionary, top: int) -> Dictionary:
	var r := _decide_at(passes, current, presets, env, top)
	if int(r["target_fps"]) <= 0 or int(r["target_fps"]) > FLOOR_FPS:
		return r
	var e := env.duplicate()
	e["room"] = true
	var r2 := _decide_at(passes, current, presets, e, top)
	var floor_i := maxi(TIERS.find(String(r["tier"])), TIERS.find("sharp"))
	return r2 if int(r2["target_fps"]) == int(r["target_fps"]) and TIERS.find(String(r2["tier"])) <= floor_i else r


## The CHECK pass (scripts/auto_config.gd: the pick itself flown, before the results): did it hold? The model is
## fitted to two passes and is linear; a pick can still miss it (a player's RTX 3050 laptop, 2026-12-15: NATIVE's
## GPU knobs picked, 19.6 ms of GPU a frame in flight, 49 fps; 4.3 GB of video memory in use, which the game can't
## weigh against the card's: only what's used is readable). check: {"sel", "s", "win"} the pass at the pick; prev:
## decide()'s result. Held: {}. Short (under CHECK_K of the frame rate predicted for the pass's own window, and at
## the size played at under the target): the pick again, with the check pass in the fit, and
##   the GPU over its prediction (CHECK_GPU_K): nothing as heavy for the GPU as the first pick scaled down by how
##     far over its limit it measured (env "gpu_ref_cap", reference costs);
##   otherwise (the CPU side): the target lowered to the ladder rung the pick did hold (env "top").
## The player's own settings stay ("keep": true, no changes) when the pick flew slower than they did (pass 1; never when
## pass 1 wasn't theirs and their frame rate is only predicted), and
##   it stalled, or it's no heavier than theirs (so nothing it changed explains it: 2026-12-16, 83 fps before, 20 at the pick), or
##   it, or the step down's prediction, is under 60 fps (or the top rung).
## The new result carries "stepped": {fps, low1 (the first pick's, measured), pred (predicted), gpu, gpu_pred, tier,
## stall (stall_ms)}.
static func recheck(passes: Array, check: Dictionary, prev: Dictionary, current: Dictionary, presets: Dictionary, env: Dictionary) -> Dictionary:
	var v: Dictionary = check["s"]
	var t := int(prev["target_fps"])
	var pv := predict(prev["model"], check["sel"], {"window": pass_window(check, env)})
	var fps := float(v.get("fps", 0.0))
	# (the pass's shortfall, at the size played at, in the fight the target is for)
	var at_play := float((prev["mission" if prev.get("reserved", false) else "after"] as Dictionary)["fps"]) * fps / maxf(float(pv["fps"]), 0.1)
	var g := pass_gpu(v)
	var stall := stall_ms(v)
	var stepped := {"fps": fps, "low1": float(v.get("low1_fps", 0.0)), "pred": float(pv["fps"]), "gpu": g, "gpu_pred": float(pv["gpu_ms"]), "tier": String(prev["tier"]), "stall": stall}
	var own_fps := float(prev["before"]["fps"])
	# (their own settings never flown, only predicted (integrated graphics): never kept on the strength of that)
	var own_known := not bool((prev["before"] as Dictionary).get("predicted", false))
	var slower := own_known and fps < CHECK_K * own_fps
	var floor_fps := CHECK_K * minf(float(FLOOR_FPS), float(prev.get("top_fps", t if t > 0 else FLOOR_FPS)))
	if slower and (stall > 0.0 or not _heavier(check["sel"], current, {"window": pass_window(check, env)})):
		return _keep(prev, current, stepped)
	if t <= 0 or fps >= CHECK_K * float(pv["fps"]) or at_play >= float(t):
		return _keep(prev, current, stepped) if slower and fps < floor_fps else {}
	var env2 := env.duplicate()
	var over := g / maxf(float(pv["gpu_ms"]), 0.01)
	var why := ""
	if bool(prev["gpu_known"]) and g > 0.0 and (over > CHECK_GPU_K or stall > 0.0):
		var full := current.duplicate()
		full.merge(prev["sel"], true)
		var rc := ref_cost(full, {"window": _win(env)})
		env2["gpu_ref_cap"] = minf(float(env.get("gpu_ref_cap", INF)), (rc.x + rc.y) * clampf(float(prev["gpu_limit_ms"]) / maxf(float(prev["gpu_ms"]) * over, 0.01), 0.3, 0.95))
		why = "its GPU time was %.1f ms a frame where %.1f was predicted, so the new pick is lighter on the GPU" % [g, float(pv["gpu_ms"])]
		if stall > 0.0:
			why = "%.0f ms of each frame was spent waiting, on neither the CPU nor the GPU, so the new pick is lighter on the GPU" % stall
	else:
		var rung := 30
		for r in LADDER:
			if r <= at_play:
				rung = r
				break
		env2["top"] = mini(rung, t)
		why = "the CPU side ran slower than predicted, so the target is lower"
	var out := decide(passes + [check], current, presets, env2)
	var full2 := current.duplicate()
	full2.merge(out["sel"], true)
	var fps2 := float(predict(out["model"], full2, {"window": pass_window(check, env)})["fps"])
	if own_known and fps2 < CHECK_K * own_fps and fps2 < floor_fps:
		return _keep(prev, current, stepped)
	(out["reasons"] as Array).insert(0, "CHECKED IN FLIGHT: the first pick (%s) flew at %.0f fps where %.0f was predicted: %s." % [String(prev["tier"]).to_upper(), fps, float(pv["fps"]), why])
	out["stepped"] = stepped
	return out


## Any of `sel`'s costs (the GPU's, the CPU's, the CPU knob) over `own`'s.
static func _heavier(sel: Dictionary, own: Dictionary, env: Dictionary) -> bool:
	var g := ref_cost(sel, env)
	var g0 := ref_cost(own, env)
	var c := cpu_cost(sel, env)
	var c0 := cpu_cost(own, env)
	return g.x + g.y > 1.02 * (g0.x + g0.y) or c.x + c.y > 1.02 * (c0.x + c0.y) \
		or float(CPU_K.get(String(sel.get("cpufx", "standard")), 1.0)) > float(CPU_K.get(String(own.get("cpufx", "standard")), 1.0)) \
		or _tree_k(sel) > _tree_k(own)


## recheck()'s result when the player's own settings beat the pick: nothing changes, and why.
static func _keep(prev: Dictionary, current: Dictionary, stepped: Dictionary) -> Dictionary:
	var out := prev.duplicate()
	var sel := {}
	for k in prev["sel"]:
		sel[k] = String(current.get(k, prev["sel"][k]))
	var own_fps := float(prev["before"]["fps"])
	var reasons: Array[String] = ["The settings picked for this PC (%s) ran at %.0f fps in the check. Your own ran at %.0f, so yours stay." % [String(stepped["tier"]).to_upper(), float(stepped["fps"]), own_fps]]
	if float(stepped["stall"]) > 0.0:
		reasons.append("Something held the game up during the check: %.0f ms of each frame was spent waiting, on neither the CPU nor the GPU. Full video memory, another program or a laptop on battery can do that. Close other programs, plug in, and run the test again." % float(stepped["stall"]))
	out.merge({"keep": true, "sel": sel, "changes": [], "reasons": reasons, "stepped": stepped, "after": prev["before"]}, true)
	return out


## decide()'s pick for a top frame rate of `top` (the monitor's, the FPS CAP's, or a rung decide() stepped down to).
static func _decide_at(passes: Array, current: Dictionary, presets: Dictionary, env: Dictionary, top: int) -> Dictionary:
	var reasons: Array[String] = []
	var play := _win(env)
	var penv := {"window": play}
	var cap := int(env.get("fps_cap", 0))
	var m0 := model(passes, env)  # (the fly-through, as measured)
	var kc := MISSION_CPU if env.get("room", false) else 1.0
	var kg := MISSION_GPU if env.get("room", false) else 1.0
	var m := _mission(m0, kc, kg)  # (what the pick has to hold)
	var gpu_known: bool = m0["gpu_known"]
	var pick_cap := String(env.get("pick_cap", ""))
	# --- the CPU knob: the highest steady rate, the GPU knobs at their CPU floor (LOW's; POTATO's for POTATO's
	# CPU knob); ties: the richest that keeps its margin.
	var floors := {}
	var tgt := {}
	var best_t := -1
	for fx in ["high", "standard", "low", "potato"]:
		var fl := current.duplicate()
		for k in GPU_KEYS:
			fl[k] = String(presets["potato" if fx == "potato" else "low"].get(k, fl.get(k, "")))
		fl["cpufx"] = fx
		fl["treehits"] = "near"  # (the tree range decided after the CPU knob, below)
		floors[fx] = fl
		tgt[fx] = target_for(x_of(m, fl, penv), tick_of(m, fl), top)
		if fx != "potato":
			best_t = maxi(best_t, int(tgt[fx]))
	var ab: Vector2 = m["ab"]
	var cpufx := "low"
	if best_t == 0:
		# (POTATO's CPU knob only as the last resort: LOW can't hold 30 fps; it may still reach it)
		cpufx = "potato"
		best_t = int(tgt["potato"])
	elif best_t > 0:
		for fx in ["high", "standard", "low"]:
			if int(tgt[fx]) != best_t:
				continue
			if best_t > 60 or f_at_rate(x_of(m, floors[fx], penv), tick_of(m, floors[fx]), best_t) <= LOW_MARGIN * 1000.0 / best_t or fx == "low":
				cpufx = fx
				break
		if float(m0["p99_std"]) > 2.5 * 1000.0 / best_t:
			cpufx = "low"  # (spiky: the worst CPU frames far past the budget)
	var t := int(tgt[cpufx])
	# --- TREE DESTRUCTION RANGE (CPU): 300 M where the CPU has room for it (TREE_FAR_TICK_K): the CPU knob STANDARD or
	# HIGH, the top rung held, and held still with the heavier tick (at 60 fps and under, with LOW_MARGIN to spare).
	var trees := "near"
	if t > 0 and t == top and cpufx in ["standard", "high"]:
		var fl2: Dictionary = (floors[cpufx] as Dictionary).duplicate()
		fl2["treehits"] = "far"
		if f_at_rate(x_of(m, fl2, penv), tick_of(m, fl2), t) <= (TARGET_K if t > 60 else LOW_MARGIN) * 1000.0 / t:
			trees = "far"
			floors[cpufx] = fl2
	var tick := tick_of(m, floors[cpufx])
	var x0 := x_of(m, floors[cpufx], penv)
	var budget := 1000.0 / (t if t > 0 else 30)
	var op0 := op_frame(x0, tick, 0.0)
	# What the knobs may cost. CPU (x_lim): within the target's frame; and CPU-bound under the top rung, only a
	# sliver over the floor (every ms there is frames). GPU (_g_lim, per pick): holding the top rung, up to its
	# frame time (frames past it are thrown away); under it, only what hides under the CPU side.
	var at_top := t == top
	var x_lim := TARGET_K * budget - tick * ticks_in(budget, tick)
	if not at_top:
		x_lim = minf(x_lim, x0 + CPU_SPARE * op0.x)
	x_lim = maxf(x_lim, x0)
	var lim := {"x_lim": x_lim, "tick": tick, "allowed": maxf(op0.x, (0.95 if kg > 1.0 else 0.9) * budget) if at_top else 0.0, "ref_cap": float(env.get("gpu_ref_cap", INF)), "overlap": float(m["overlap"])}
	# --- the GPU knobs: the richest preset's that fits, then one step at a time on the rest while it fits.
	var custom := _custom(current, presets)
	var locked: Array = []
	if String(current.get("look", "")) == "original":
		locked.append("skyfx")  # (SKY / WEATHER FX LOW is part of LOOK ORIGINAL: the player's look)
		locked.append("sky")  # (nothing to draw at SKY / WEATHER FX LOW)
	var screens_free := String(current.get("cockpitview", "new")) != "classic"
	var base := current.duplicate()
	base["cpufx"] = cpufx
	base["treehits"] = trees
	base["tsfanim"] = "near"  # (FAR decided last, below)
	for k in ["gore", "particles"]:
		var want := "potato" if cpufx == "potato" else ("minimal" if t == 0 else ("reduced" if cpufx == "low" and t <= 60 else "full"))
		var own := String(current.get(k, "full"))
		if custom and CHOICES[k].find(want) > CHOICES[k].find(own):
			want = own  # (CUSTOM: the player's own gore / particles only ever lowered)
		base[k] = want
	var tier := ""
	var sel := {}
	var shed: Array[String] = []
	for tr in TIERS:
		if pick_cap != "" and TIERS.find(tr) < TIERS.find(pick_cap):
			continue
		var cand := base.duplicate()
		if TIERS.find(tr) >= TIERS.find(FLOOR_TIER):
			_shut(cand)
		for k in GPU_KEYS:
			if not k in locked:
				cand[k] = String(presets[tr].get(k, cand.get(k, "")))
		# (a tier that doesn't fit sheds CONTACT SHADING, then SKY QUALITY too, before the next tier down is tried:
		# the Developer 2026-12-15, "Yes, add them")
		var ok := _fits(m, cand, penv, lim)
		for k in SHED:
			if ok:
				break
			if k in locked or String(cand.get(k, "off")) == "off":
				continue
			cand[k] = "off"
			shed.append(k)
			ok = _fits(m, cand, penv, lim)
		if ok:
			tier = tr
			sel = cand
			break
		shed.clear()
	if tier == "":
		tier = "potato"  # (nothing fits: the lightest there is, POTATO's GPU knobs)
		sel = base.duplicate()
		_shut(sel)
		for k in GPU_KEYS:
			if not k in locked:
				sel[k] = String(presets["potato"].get(k, CHOICES[k][0]))
	# (one step at a time, the cheapest first: spare time goes on several small things before one big one; a step's
	# CPU counts double: on a CPU-bound PC it's frames). ANTI-ALIASING waits while the resolution can still go up: a sharper
	# picture before smoother edges on a coarse one.
	var steps: Array[String] = []
	var more := tier != "potato"
	while more:
		more = false
		var pick := {}
		var pick_c := INF
		var pick_k := ""
		var res_up := false  # (GPU_KEYS has "res" before "aa")
		for k in GPU_KEYS:
			if k in locked or (k == "screens" and screens_free):
				continue
			var i: int = CHOICES[k].find(String(sel.get(k, "")))
			if i < 0 or i + 1 >= CHOICES[k].size():
				continue
			if pick_cap != "" and i + 1 > CHOICES[k].find(String(presets[pick_cap].get(k, ""))):
				continue
			var cand := sel.duplicate()
			cand[k] = String(CHOICES[k][i + 1])
			if not _fits(m, cand, penv, lim):
				continue
			if k == "res":
				res_up = true
			if k == "aa" and res_up:
				continue
			var cost := _gpu(cand, ab, penv) + 2.0 * x_of(m, cand, penv)
			if cost < pick_c:
				pick = cand
				pick_c = cost
				pick_k = k
		if pick_k != "":
			sel = pick
			if not pick_k in steps:
				steps.append(pick_k)
			more = true
	# --- TSF ANIMATION RANGE (CPU): FAR like the tree range, where the top rung holds with it and everything else.
	if at_top and t > 0 and cpufx in ["standard", "high"]:
		var cand := sel.duplicate()
		cand["tsfanim"] = "far"
		if x_of(m, cand, penv) + tick * ticks_in(budget, tick) <= (TARGET_K if t > 60 else LOW_MARGIN) * budget and _fits(m, cand, penv, lim):
			sel = cand
	# (reported in the fly-through's terms, what was measured; the biggest missions' beside them)
	var xm := x_of(m, sel, penv)
	var gm := _gpu(sel, ab, penv) / GPU_SAFETY
	var opm := op_frame(xm, tick, gm, float(m["overlap"]))
	var x_after := x_of(m0, sel, penv)
	var g_after := gm / kg
	var g_lim := _g_lim(xm, lim) / kg
	var tick0 := tick_of(m0, sel)
	var op := op_frame(x_after, tick0, g_after, float(m0["overlap"]))
	var f := op.y
	var gpu_short := tier != "native" or not shed.is_empty()
	var limit := "none"
	if not at_top:
		limit = "both" if gm > float(m["overlap"]) * opm.x else "cpu"
	elif pick_cap != "" and tier == pick_cap:
		limit = "cap"
	elif gpu_short:
		# (which of the two the next tier up is too much for: its models, animated in full at more pixels, cost the CPU)
		var up := sel.duplicate()
		for k in GPU_KEYS:
			up[k] = String(presets[TIERS[maxi(TIERS.find(tier) - 1, 0)]].get(k, up.get(k, "")))
		limit = "cpu" if x_of(m, up, penv) > x_lim and gm * 2.0 < g_lim * kg else "gpu"
	# --- before / after
	var first: Dictionary = passes[0]["s"]
	var fr_before := pass_frame(first)
	var before := {"fps": float(first.get("fps", 0.0)), "low1": float(first.get("low1_fps", 0.0))}
	var pw := pass_window(passes[0], env)
	if not bool(passes[0].get("own", true)):
		# (pass 1 flew lighter GPU knobs than the player's, "pass_cap": theirs predicted in its window, the lows in step)
		var q := predict(m0, current, {"window": pw})
		before = {"fps": float(q["fps"]), "low1": float(first.get("low1_fps", 0.0)) * fr_before / float(q["frame_ms"]), "predicted": true}
	var after := {"fps": 1000.0 / op.x, "low1": float(first.get("low1_fps", 0.0)) * fr_before / op.x}
	# (with no room held back for them, estimated all the same)
	var opb := opm
	if kc == 1.0:
		opb = op_frame(x_after * MISSION_CPU, tick0 * MISSION_CPU, g_after * MISSION_GPU, float(m0["overlap"]))
	var mission := {"fps": 1000.0 / opb.x, "low1": float(first.get("low1_fps", 0.0)) * fr_before / opb.x}
	# --- the reasons, plain
	var note := String(env.get("window_note", ""))
	if pw != play:
		reasons.append("Measured in a %dx%d window, predicted for %dx%d%s: the GPU's work grows with the pixels, the CPU's with the picture's height (more machines animated in full)." % [pw.x, pw.y, play.x, play.y,
			(" (%s)" % note) if note != "" else ""])
	else:
		reasons.append("Measured and predicted at %dx%d%s." % [play.x, play.y, (" (%s)" % note) if note != "" else ""])
	for line in env.get("notes", []):  # (scripts/auto_config.gd: integrated graphics, or a test that died on this card)
		reasons.append(String(line))
	reasons.append("CPU side of a frame: %.1f ms (a physics tick %.1f ms, %.1f a frame; the rest %.1f ms a frame) at EFFECTS & ANIMATION %s." % [f, tick0, ticks_in(op.x, tick0), x_after, cpufx.to_upper()])
	if t > 0:
		reasons.append("Target: a steady %d fps (%s%s)." % [t, ("monitor %d Hz" % roundi(float(env.get("refresh", 60.0)))) if float(env.get("refresh", 0.0)) > 0.0 else "monitor refresh unknown: 60 Hz assumed",
			(", your FPS CAP %d" % cap) if cap > 0 else ""])
		if kc > 1.0:
			reasons.append("Room kept for the biggest missions: they cost the CPU about %d%% and the GPU about %d%% more than the test flight." % [roundi((MISSION_CPU - 1.0) * 100.0), roundi((MISSION_GPU - 1.0) * 100.0)])
		else:
			reasons.append("The biggest missions are heavier than the test flight: about %d fps there, with dips." % roundi(float(mission["fps"])))
	else:
		reasons.append("This PC's CPU can't hold 30 fps in the heaviest fight even at the lightest settings: everything set to its lightest.")
	if cpufx == "potato":
		reasons.append("EFFECTS & ANIMATION (CPU) POTATO: even LOW can't hold 30 fps here, so the CPU's visual work is cut furthest (animations further apart, fewer sounds, the HUD redrawn less often; the fight itself is identical).")
	elif cpufx == "low":
		reasons.append("EFFECTS & ANIMATION (CPU) LOW: fewer close-up animations and sounds at once, to keep the frame rate (the fight itself is identical).")
	elif cpufx == "high":
		reasons.append("EFFECTS & ANIMATION (CPU) HIGH: the CPU has room to spare.")
	if trees == "far":
		reasons.append("TREE DESTRUCTION RANGE (CPU) 300 M: the CPU holds %d fps with it too." % t)
	else:
		reasons.append("TREE DESTRUCTION RANGE (CPU) 160 M: the CPU can't spare the extra for 300 M.")
	if not at_top and t > 0:
		reasons.append("The CPU sets the frame rate here, and MODEL DETAIL, SWARM ZOOM, BUILDING DETAIL, VIEW DISTANCE, VEGETATION and COCKPIT SCREENS cost CPU too: they get %.1f ms of it over their lightest (they take %.1f)." % [(x_lim - x0) / kc, (xm - x0) / kc])
	if gpu_known:
		var ms := PackedStringArray()
		for p in passes:
			ms.append("%.1f" % pass_gpu(p["s"]))
		reasons.append("GPU measured %s ms a frame; at %dx%d it may take up to %.1f ms without costing frames -> %s." % [" / ".join(ms), play.x, play.y, g_lim,
			("%s GPU settings" % tier.to_upper()) if tier != "potato" else "the lightest GPU settings (POTATO)"])
	else:
		reasons.append("The GPU couldn't be timed here (read off the frame times instead) -> %s GPU settings." % tier.to_upper())
	if not steps.is_empty():
		var names := PackedStringArray()
		for k in steps:
			names.append(String(NAMES.get(k, k.to_upper())))
		reasons.append("Spare time spent on: %s." % ", ".join(names))
	var off := PackedStringArray()
	for k in shed:
		if String(sel.get(k, "")) == "off":
			off.append("CONTACT SHADING" if k == "ssao" else "SKY QUALITY")
	if not off.is_empty():
		reasons.append("%s off: the GPU can't fit %s's picture with %s on, and off costs less of the picture than the next step down." % [" and ".join(off), tier.to_upper(), "it" if off.size() == 1 else "them"])
	if String(sel.get("tsfanim", "near")) == "far":
		reasons.append("TSF ANIMATION RANGE (CPU) FAR: the CPU has room for it.")
	for k in ONLY_DOWN:
		if String(current.get(k, "off")) != "off" and String(sel.get(k, "off")) == "off":
			reasons.append("%s off: the picture's sharpness comes first at %s." % [NAMES[k], tier.to_upper()])
	if "skyfx" in locked:
		reasons.append("SKY / WEATHER FX left as it is (part of your LOOK ORIGINAL).")
	# --- RENDER THREAD (scripts/render_thread.gd): on one thread the render submit is the main thread's too.
	# CPU-bound under the target's top rung (the monitor, or the FPS CAP) there: SEPARATE (it takes the submit off
	# the main thread, and draws one frame while the next is worked out). Never back to SINGLE (the player's pick).
	var rt_own := String(current.get("renderthread", "single"))
	var rt := rt_own
	if rt_own != "separate" and String(env.get("render_thread", "single")) != "separate" and t < top:
		rt = "separate"
		reasons.append("RENDER THREAD SEPARATE: on one thread the CPU side can't reach %d fps; the renderer on its own thread takes the drawing work off it. Applies the next time the game starts." % top)
	reasons.append("Left alone: LOOK and every style, VSYNC / FPS CAP / WINDOW / FOV%s." % ("" if tier == "potato" and cpufx == "potato" else ", CROWD DENSITY"))
	var out_sel := {}
	var changes: Array = []
	var keys: Array = GPU_KEYS + ["cpufx", "tsfanim", "treehits", "gore", "particles"]
	for k in ONLY_DOWN:
		if String(current.get(k, "off")) != String(sel.get(k, "off")):
			keys.append(k)
	if tier == "potato" and cpufx == "potato" and presets.has("potato"):
		keys.append("crowd")  # (the whole of POTATO: its refugee crowd figures too)
		sel["crowd"] = String(presets["potato"]["crowd"])
		reasons.append("POTATO all round: CROWD DENSITY %s too (fewer figures drawn for the same refugees)." % String(presets["potato"]["crowd"]).to_upper())
	for k in keys:
		out_sel[k] = String(sel.get(k, ""))
		if String(current.get(k, "")) != out_sel[k]:
			changes.append([k, String(current.get(k, "")), out_sel[k]])
	if rt != rt_own:
		out_sel["renderthread"] = rt
		changes.append(["renderthread", rt_own, rt])
	return {"sel": out_sel, "changes": changes, "reasons": reasons, "target_fps": t, "tier": tier, "cpufx": cpufx,
		"before": before, "after": after, "cpu_frame_ms": f, "game_cpu_ms": tick0 * ticks_in(op.x, tick0) + float(m0["proc_std"]) * float(CPU_K[cpufx]),
		"mission": mission, "limit": limit, "reserved": kc > 1.0,
		"gpu_ms": g_after, "gpu_limit_ms": g_lim, "gpu_known": gpu_known, "fit": m0["ab"], "pass_window": pw, "play_window": play, "window_note": note,
		"cpu_ms": (xm - x0) / kc, "cpu_limit_ms": (x_lim - x0) / kc, "model": m0}


## The GPU time a pick with per-frame CPU `x` may take (lim: decide's).
static func _g_lim(x: float, lim: Dictionary) -> float:
	var tick := float(lim["tick"])
	var t := maxf(op_frame(x, tick, 0.0).x, float(lim["allowed"]))
	return t - (1.0 - float(lim["overlap"])) * (x + tick * ticks_in(t, tick))


static func _fits(m: Dictionary, sel: Dictionary, env: Dictionary, lim: Dictionary) -> bool:
	var x := x_of(m, sel, env)
	var rc := ref_cost(sel, env)
	return x <= float(lim["x_lim"]) + 1e-4 and _gpu(sel, m["ab"], env) <= _g_lim(x, lim) and rc.x + rc.y <= float(lim.get("ref_cap", INF))


static func _max_ref(passes: Array, env: Dictionary) -> float:
	var mx := 0.0
	for p in passes:
		var rc := ref_cost(p["sel"], {"window": pass_window(p, env)})
		mx = maxf(mx, rc.x + rc.y)
	return mx


## a, b: G = a x fixed + b x pixels (least squares over the passes; one pass, or a fit that makes no sense:
## one scale for both).
static func _fit(pts: Array) -> Vector2:
	var sg := 0.0
	var sr := 0.0
	for q in pts:
		sg += float(q[2])
		sr += float(q[0]) + float(q[1])
	var s := sg / maxf(sr, 0.01)
	if pts.size() < 2:
		return Vector2(s, s)
	var ff := 0.0
	var fp := 0.0
	var pp := 0.0
	var fg := 0.0
	var pg := 0.0
	for q in pts:
		ff += q[0] * q[0]
		fp += q[0] * q[1]
		pp += q[1] * q[1]
		fg += q[0] * q[2]
		pg += q[1] * q[2]
	var det := ff * pp - fp * fp
	if absf(det) < 1e-4 * ff * pp:
		return Vector2(s, s)
	var a := (fg * pp - pg * fp) / det
	var b := (pg * ff - fg * fp) / det
	if a <= 0.2 * s or b <= 0.2 * s or a > 5.0 * s or b > 5.0 * s:
		return Vector2(s, s)
	return Vector2(a, b)


## Predicted GPU ms for `sel` in env's window, padded by GPU_SAFETY.
static func _gpu(sel: Dictionary, ab: Vector2, env: Dictionary) -> float:
	var rc := ref_cost(sel, env)
	return (ab.x * rc.x + ab.y * rc.y) * GPU_SAFETY


## The player's settings match no preset (CUSTOM).
static func _custom(current: Dictionary, presets: Dictionary) -> bool:
	for q in presets:
		var same := true
		for k in presets[q]:
			if String(current.get(k, "")) != String(presets[q][k]):
				same = false
				break
		if same:
			return false
	return true
