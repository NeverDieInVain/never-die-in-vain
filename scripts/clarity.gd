class_name Clarity
extends RefCounted
## BETA CLARITY (Game.GFX "clarity"; the Developer 2026-11-11, the visual-clarity trial: "the sand, air and BETA all
## sit in similar brightness, so the living BETA don't separate or feel grounded"). Cheap changes, all behind the one
## knob, OFF on POTATO (its preset), each in the shared system that owns it (never per mission):
##   - the living BETA darker (swarm.gdshader, fort.gdshader: the global `clarity`.x; the far herd's dust tint less)
##   - under a grey sky (overcast / rain / storm) the sun's direction ~32 degrees up instead of ~70, its light the
##     sky's as before: a lit and a shaded side on the bodies; and the height fog's veil over the near ground thinned,
##     the distance fog (the far haze on the wall and the mountains) untouched (Weather._clarity)
##   - a soft contact blob under the big BETA stronger (Grappler, Destroyer), and one under each Fort-class
##     (BetaShadows: the same MultiMesh)
##   - big cloud shadows drifting over the land under a grey sky (Weather: the existing cloud_shade global, broken up)
##   - wet sand by the sea darker, smoother, faint ripples (beach_ground.gdshaderinc: `clarity`.y)
## No shadow maps, no SSAO. --gfx=clarity:off / on for an A/B (not saved).
## The TONEMAP (TRIAL) knob ("tonetrial", display): AgX instead of filmic, cooler shadows, warmer highlights
## (Weather.set_tier). Default OFF.

## Living BETA's albedo with CLARITY on (1: unchanged); the Fort-class's own (its hide is paler than the swarm's).
const BETA_DARK := 0.82
const FORT_DARK := 0.6


static func on() -> bool:
	return String(Game.gfx_sel.get("clarity", "off")) == "on"


static func agx() -> bool:
	return String(Game.gfx_sel.get("tonetrial", "off")) == "agx"


## The shaders' switch (main.gd's quality pass, live).
static func apply() -> void:
	var k := 1.0 if on() else 0.0
	RenderingServer.global_shader_parameter_set(&"clarity", Vector4(k, k, BETA_DARK, FORT_DARK))


static func reset() -> void:
	RenderingServer.global_shader_parameter_set(&"clarity", Vector4.ZERO)
