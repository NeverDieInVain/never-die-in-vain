class_name Tutorial
extends RefCounted
## Tutorial 2 (data/missions/tutorial_02.json): Hotaru Flight's training flight runs on the story
## sequencer (scripts/story.gd); these are its extras, kept apart so the story code only calls in:
##   cues   [t, "haf_allow"] / [t, "haf_deny"]  the flight lead authorises HAF / withdraws it
##          [t, "wing_haf", true|false]         the flight into / out of High Altitude Flight
##          [t, "flank", cs, [x, y, z]]         a pilot's jump-mode spot on the lead (x right, z behind)
##          [t, "thud", cs]                     a hard landing: the slam, the dust
##          [t, "hangar", "doors" | "moveout"]  the hangar start (scripts/hangar_base.gd): the
##                                              doors roll open / the flight walks out in column
##   until  "hover": s     the player has held jump mode (on the units, in the air) for s seconds
##          "boarded": s   the hangar start: everyone aboard (the player's embark done), every
##                         cue fired and the radio quiet for s
##          "flight_down": s (, "r": m)  the player landed within r of the waypoint, every
##                         wingman down on its hardstand, the radio quiet for s
##          "in_bays": s   the walk-in done (everyone in their bays), the radio quiet for s
##          "haf": true    the player is in HAF
##          "low": m       out of HAF and under m metres over the ground
##          "landed": m    standing on the legs, stopped, within m of the beat's waypoint
##   keys   a beat's "keys": the big key banner under the reticle (hud.key_banner): a string, or
##          by the player's mode: {"walk": ..., "jump": ..., "noe": ..., "haf": ..., "done": ...}
##          (walk: on the legs; jump: on the units, JUMP MODE; done: the beat's drill is done;
##          "any": the rest); "" or a missing mode: no banner
##   pilot  walk / hover / haf / haf_climb / haf_exit / land / file: the --auto=story test pilot's
##          extra modes, and what the lead's override flies when it slaves the player's machine
##          (file: its place in the hangar's column, out of the door to the waypoint; haf_climb:
##          on the lead, up to her height, no H)

const PILOT_MODES := ["walk", "hover", "haf", "haf_climb", "haf_exit", "land", "file",
	# (Prologue I's drills and Prologue II's paint exercise: scripts/prologue.gd, Prologue.PILOT_MODES)
	"look", "slow", "run", "card", "hop", "climb", "descend", "assist", "dodge", "pivot", "fly", "arm", "shoot", "reload", "he", "pintle", "zoom", "paint"]

static var _beat := ""
static var _hover_t := 0.0
static var _press_t := -100.0  # mission time of the autopilot's last H


static func cue(s: Story, c: Array) -> void:
	var what := String(c[1])
	match what:
		"haf_allow":
			Haf.authorise(s.m, true)
		"haf_deny":
			Haf.authorise(s.m, false)
		"wing_haf":
			for wm in s.flight.values():
				wm.haf = bool(c[2])
		"flank":
			if s.flight.has(String(c[2])):
				var v: Array = c[3]
				s.flight[String(c[2])].flank = Vector3(float(v[0]), float(v[1]), float(v[2]))
		"hangar":
			if s.hangar != null:
				s.hangar.cue(String(c[2]))
		"thud":
			if s.flight.has(String(c[2])):
				var wm: Wingman = s.flight[String(c[2])]
				var d := wm.pos.distance_to(s.p.pos)
				if Game.sfx:
					Game.sfx.play("jump_land", 4.0, 0.05, d, 0.9)
				if Game.gore:
					Game.gore.dirt(wm.pos, 5.0, 24)
				wm.vel = wm.vel * 0.2
		_:
			if not Prologue.cue(s, c):  # (the prologue's drills, ranges and paint exercise)
				push_warning("story: unknown cue %s" % what)


static var _kb_beat := ""
static var _kb_text := ""
static var _kb_t := 0.0


## Story tick: the key banner (hud.key_banner) for the beat's "keys". A beat's "keys_hide": s fades
## it out (0.8 s) once it's been up s seconds (a "listen" beat: counted from the instruction heard
## out), so the screen's clear for the shooting; it comes back whenever the text changes (a new
## instruction: rifles to cannons...). The objective box keeps the reminder.
static func banner(s: Story) -> void:
	var hud: Hud = s.hud
	if not s.beat.has("keys"):
		hud.key_banner = ""
		return
	var txt := keys(s, s.beat["keys"])
	var id := String(s.beat.get("id", ""))
	if id != _kb_beat or txt != _kb_text:
		_kb_beat = id
		_kb_text = txt
		_kb_t = 0.0
	hud.key_banner = txt
	hud.key_banner_a = 1.0
	var hide := float(s.beat.get("keys_hide", -1.0))
	if hide < 0.0:
		return
	if not bool(s.beat.get("listen", false)) or Prologue.heard(s):
		_kb_t += 1.0 / Engine.physics_ticks_per_second
	hud.key_banner_a = clampf(1.0 - (_kb_t - hide) / 0.8, 0.0, 1.0)


## The key banner for the beat's "keys", by what the player's machine is doing now.
static func keys(s: Story, k) -> String:
	if not (k is Dictionary):
		return String(k)
	var pk := Prologue.key_mode(s, k)  # (a drill's own states: SAFE / ARMED, rifles / cannons, zoomed...)
	if pk != "":
		return String(k[pk])
	var p: PilotMech = s.p
	var mode := "walk"
	if s.beat.has("drill") and s._drill_done(s.beat["drill"]) and k.has("done"):
		mode = "done"
	elif p.haf:
		mode = "haf"
	elif p.noe:
		mode = "noe"
	elif p.hover or (p.jets_lit and not p.grounded):
		mode = "jump"
	return String(k.get(mode, k.get("any", "")))


static func until(s: Story, u: Dictionary, to: String) -> String:
	var p: PilotMech = s.p
	var id := String(s.beat.get("id", ""))
	if id != _beat:
		_beat = id
		_hover_t = 0.0
	if u.has("hover"):
		_hover_t = _hover_t + 1.0 / Engine.physics_ticks_per_second if p.hover and not p.grounded and p.phase == "mech" else 0.0
		if _hover_t >= float(u["hover"]):
			return to
	if u.has("boarded") and (s.hangar == null or s.hangar.boarded()) and not s.m.embark.busy() 			and s._quiet_t >= float(u["boarded"]):
		return to
	if u.has("flight_down") and s.hangar != null and s.hangar.flight_down() and s._quiet_t >= float(u["flight_down"]) 			and p.grounded and not p.noe and not p.hover and p.speed_kmh() < 12.0 and s._flat(p.pos, s._waypoint()) < float(u.get("r", 30.0)):
		return to
	if u.has("in_bays") and s.hangar != null and s.hangar.in_bays() and s._quiet_t >= float(u["in_bays"]):
		return to
	if u.has("haf") and p.haf:
		return to
	if u.has("low") and not p.haf and p.agl < float(u["low"]):
		return to
	if u.has("landed") and p.grounded and not p.noe and not p.hover and p.speed_kmh() < 12.0 \
			and s._flat(p.pos, s._waypoint()) < float(u["landed"]):
		return to
	return Prologue.until(s, u, to)  # (the prologue's drills: look, walked, card, hopped...)


# --- the test pilot's extra modes (--auto=story) ---

static func autopilot(s: Story, a: Dictionary, mode: String) -> Dictionary:
	if bool(s.beat.get("listen", false)) and not Prologue.heard(s):
		return Prologue.listen(s, a)  # (the test pilot hears the drill's instruction out first)
	if mode in Prologue.PILOT_MODES:
		return Prologue.autopilot(s, a, mode)
	var p: PilotMech = s.p
	var m = s.m
	var wp: Vector3 = s.hud.waypoint
	var steer := wp
	var d := s._flat(p.pos, wp)
	var hs := Vector2(p.vel.x, p.vel.z).length()
	match mode:
		"walk":
			a["noe"] = false
			a["w"] = 1.0 if d > 12.0 else 0.0
		"file":
			a["noe"] = false
			if s.hangar != null:
				var fs: Array = s.hangar.file_step(p)
				steer = fs[0]
				var df := s._flat(p.pos, steer)
				var err := absf(wrapf(atan2(-(steer - p.pos).x, -(steer - p.pos).z) - p.yaw, -PI, PI))
				a["w"] = 1.0 if fs[1] and df > 3.0 and hs < 10.0 and err < 0.5 else 0.0
			else:
				a["w"] = 1.0 if d > 12.0 and hs < 8.0 else 0.0
		"hover":
			a["noe"] = false
			steer = p.pos + p.flat_forward() * 100.0
			if not p.hover:
				# A tap on the ground, a second tap at the top of the leap: the units light (jump mode).
				a["jump"] = p.grounded or (p._leg_air and p.vel.y < 9.0 and p.vel.y > 0.0)
		"haf", "haf_exit", "haf_climb":
			a["noe"] = true
			var lb := Basis(Vector3.UP, s.lead.yaw)
			var spot: Vector3 = s.lead.pos + lb * Vector3(-120, 0, 160)
			steer = spot + Vector3(s.lead.vel.x, 0, s.lead.vel.z) * 3.0
			var ahead: float = (p.pos - spot).dot(lb * Vector3(0, 0, -1))
			# (HAF can't go under HAF_SLOW, 170 m/s, and she starts it at 100: past her spot the test pilot flies her
			# heading on S and lets her come up, never a U-turn at 8 deg/s (it went 4 km wide: the follow calls, the
			# slave warning); off S once she's as fast; 2026-10-20 audit)
			var lv_haf := Vector2(s.lead.vel.x, s.lead.vel.z).length()
			if p.haf and ahead > 0.0:
				steer = p.pos + lb * Vector3(0, 0, -1000.0) + (spot - p.pos) * Vector3(0.3, 0, 0.3)
			a["w"] = -1.0 if p.haf and ahead > 60.0 and hs > lv_haf - 5.0 else 1.0
			if not p.haf:
				# NOE: her speed, plus a little to close up (never shooting past and hunting back).
				var lv := Vector2(s.lead.vel.x, s.lead.vel.z).length()
				var want_v := lv - clampf(ahead * 0.3, -80.0, 40.0)
				a["w"] = 1.0 if hs < want_v - 5.0 else (-0.6 if hs > want_v + 15.0 else 0.0)
			# Fallen behind: the boost, held (hysteresis: never flickered).
			var behind := s._flat(p.pos, spot)
			a["boost"] = ahead < 0.0 and behind > (200.0 if p.boosting else 400.0) and p.heat < 70.0
			if mode == "haf_climb":
				# Up to the lead's height with her (Space on the assist), no H yet.
				var want: float = s.lead.agl
				a["jump"] = p.agl < want - 15.0
				a["descend"] = p.agl > want + 40.0
			elif mode == "haf":
				var no_h: bool = s._no_haf and not s.slave  # (--no-haf: the test pilot never presses H)
				if not p.haf:
					a["jump"] = p.agl < maxf(345.0, s.lead.agl - 15.0)  # climb on the assist
					if not no_h and p.haf_allowed and p.agl >= PilotMech.HAF_MIN_AGL + 10.0 and m.mission_t - _press_t > 1.5:
						_press_t = m.mission_t
						a["haf_press"] = true
			else:
				if p.haf and m.mission_t - _press_t > 1.5:
					_press_t = m.mission_t
					a["haf_press"] = true  # H: out of HAF, then C down to the deck
				a["descend"] = p.agl > 40.0
		"land":
			if p.noe:
				# Run in on the pad, slowing as it comes, low; close in, up into jump stance (the
				# units' retro-brake does the rest).
				var want := clampf(d * 0.25, 15.0, 80.0)
				a["noe"] = d > 160.0
				a["w"] = 1.0 if hs < want - 4.0 else (-1.0 if hs > want + 4.0 else 0.0)
				a["descend"] = p.agl > 12.0
			else:
				a["noe"] = false
				if not p.grounded:
					# On the units: over to the pad on the terrain assist, then C held through it
					# (assist off after a second) down onto the legs.
					var settle := d < 18.0 and hs < 6.0
					if not settle and not (p.hover and p.hover_assist):
						p.set_hover(true)  # X
					a["descend"] = settle
					a["w"] = 1.0 if d > 18.0 and hs < 30.0 else 0.0
				else:
					a["w"] = 1.0 if d > 12.0 else 0.0
	var d2 := steer - p.pos
	a["turn"] = clampf(wrapf(atan2(-d2.x, -d2.z) - p.yaw, -PI, PI), -0.6, 0.6)
	if m.shots_dir != "" and fmod(m.mission_t, 3.0) < 1.0 / 60.0:
		LogBatch.out("TUT %.1f %s: %.0f m to waypoint, %d km/h, agl %.1f, noe %s hover %s grounded %s haf %s; lead %.0f m, %.0f m/s" % [m.mission_t, mode, d, roundi(p.speed_kmh()), p.agl, p.noe, p.hover, p.grounded, p.haf, s._flat(p.pos, s.lead.pos), Vector2(s.lead.vel.x, s.lead.vel.z).length()])
	if s.hud.results.size() > 0 and m.quit_at <= 0.0:
		m.quit_at = m.mission_t + 6.0
	return a
