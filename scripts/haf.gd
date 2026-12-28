class_name Haf
extends RefCounted
## HAF, High Altitude Flight: the glue around PilotMech's flight mode (the flying itself is in
## pilot_mech.gd: toggle_haf, _haf_flight). Who may fly it (command-locked: the mission JSON's
## "haf": true, or a story cue haf_allow / haf_deny), what the pilot hears and sees when it
## changes, and AI wingmen flying it when ordered (story cue "wing_haf").
##
## Design numbers (pilot_mech.gd HAF_*): engage at 300 m AGL or above, drops back to NOE under
## 240 m; 300 m/s cruise (1080 km/h), 333 m/s on boost (1200 km/h), 170 m/s holding S; 8 deg/s
## of yaw (a ~2 km turn radius, ~4 g); Space / C move the altitude hold at 28 m/s; 0.14 %/s of
## propellant at cruise. Up there every Laser-class group with a sight line sees you (laser_net.gd
## does the rest): it's for laser-free sky only.

const MESSAGES := {
	"locked": "HAF LOCKED — NO AUTHORISATION",
	"low": "HAF: CLIMB ABOVE %d m" % int(PilotMech.HAF_MIN_AGL),
	"on": "HIGH ALTITUDE FLIGHT",
	"off": "HAF OFF — NOE FLIGHT",
	"dropped": "HAF DISENGAGED — BELOW %d m" % int(PilotMech.HAF_DROP_AGL),
	"revoked": "HAF AUTHORISATION WITHDRAWN",
	"auth": "HAF AUTHORISED  [U]",
	# (a TSA's refusals, PilotMech.tsa_low: the A-10 is "a fat TSA so no fast flight, no dashes", the Developer 2026-12-20)
	"tsa_haf": "TSA — NO HAF",
	"tsa_dash": "TSA — NO DASHES",
	"tsa_spin": "TSA — NO SPINS OR VAULTS",
}
const TONES := {"locked": "deny", "low": "deny", "on": "on", "off": "off", "dropped": "off", "revoked": "deny", "auth": "auth",
	"tsa_haf": "deny", "tsa_dash": "deny", "tsa_spin": "deny"}


## main.gd: the player's machine changed mode or refused (PilotMech.haf_event).
static func on_event(m, what: String) -> void:
	_flash(m, what)
	if what in ["locked", "low"] and m.shots_dir != "":
		LogBatch.out("HAF %.1f refused: %s (agl %d)" % [m.mission_t, what, roundi(m.player.agl)])
	elif m.shots_dir != "":
		LogBatch.out("HAF %.1f %s (agl %d, %d km/h)" % [m.mission_t, what, roundi(m.player.agl), roundi(m.player.speed_kmh())])


static func _flash(m, what: String) -> void:
	var hud: Hud = m.hud
	hud.haf_msg = String(MESSAGES.get(what, what))
	hud.haf_msg_t = 2.6 if what == "locked" else 2.0
	if m.audio != null and TONES.has(what):
		m.audio.tone(String(TONES[what]))


## Authorisation from the mission or the flight lead. Withdrawn mid-flight, the machine drops back
## to NOE on its next step; wingmen in HAF come down with it.
static func authorise(m, on: bool) -> void:
	var p: PilotMech = m.player
	if p.haf_allowed == on:
		return
	p.haf_allowed = on
	if on:
		_flash(m, "auth")
	elif p.haf:
		pass  # (PilotMech.step ends it and says "revoked")
	if not on:
		for wm in Game.wing:
			if wm is Wingman:
				wm.haf = false
	if m.shots_dir != "":
		LogBatch.out("HAF %.1f authorisation %s" % [m.mission_t, "granted" if on else "withdrawn"])


## A wingman in HAF: its height over the ground ahead (the leader's, never under the HAF floor),
## and the sky's price: above a Laser-class sight line it's seen, charged and burned like anyone.
static func wing_vertical(wm: Wingman, leader, lasers: LaserNet, dt: float) -> void:
	var ground := Terrain.height(wm.pos.x, wm.pos.z)
	var ahead := ground
	for t in PilotMech.HAF_LOOK:
		ahead = maxf(ahead, Terrain.height(wm.pos.x + wm.vel.x * t, wm.pos.z + wm.vel.z * t))
	var alt := maxf(float(leader.agl), PilotMech.HAF_MIN_AGL + 40.0)
	var vy := clampf((ahead + alt - wm.pos.y) * 0.9, -PilotMech.HAF_CLIMB, PilotMech.HAF_RECOVER)
	wm.vel.y = lerpf(wm.vel.y, vy, minf(dt * 2.0, 1.0))
	wm.pos.y = maxf(wm.pos.y + wm.vel.y * dt, ground)
	wm.agl = wm.pos.y - ground
	var res: Array = wm._ceil_res
	# (only down a line clear of BETA: LaserNet.shooter_at; masked, the charge holds)
	var sh: int = lasers.shooter_at(wm.pos, LaserNet.body_top(wm.model.stance), int(res[4]), wm.slot) if not lasers.sites.is_empty() and int(res[4]) >= 0 and wm.pos.y > float(res[3]) + 2.0 else -2
	if wm._xcall_tick(sh >= 0, dt):
		wm._say("st_sj_%s_kp_laser" % wm.callsign, Wingman.XCALL_T - 1.0)  # (the warning: THE FAIR DEATH AUDIT)
	if sh >= 0:
		wm._charge += dt
		if wm._charge >= lasers.charge_at(sh, LaserNet.CHARGE_TIME) and wm._end_t < 0.0:
			wm._charge = -99.0
			lasers.fire_at_wingman(wm, sh, true)
	elif sh == -1:
		wm._charge = maxf(wm._charge - dt * LaserNet.MASK_BLEED, 0.0) if wm._charge > 0.0 else wm._charge
	else:
		wm._charge = maxf(wm._charge - dt, 0.0)


# --- the 'haf' autopilot (--auto=haf): the mode's whole behaviour, for tests and recordings ---
# 1 s: H while locked (refused); 2 s: authorised; 2.5 s: H on the deck (too low); then a climb to
# 330 m and H (engaged), a straight cruise, a hard turn, and C until it drops out under 240 m.
# --haf-stay keeps it up there (a long cruise, e.g. into a Laser-class group's sight).

static func autopilot(m) -> Dictionary:
	var p: PilotMech = m.player
	var t: float = m.mission_t
	var k: Dictionary = m._auto_keys
	var a := {"noe": true, "w": 1.0}
	if _once(k, "haf_locked", t >= 1.0):
		a["haf_press"] = true
	if _once(k, "haf_auth", t >= 2.0):
		authorise(m, true)
	if _once(k, "haf_low", t >= 2.5):
		a["haf_press"] = true
	if t > 3.0 and not k.has("haf_on"):
		a["jump"] = p.agl < 335.0  # climb on the assist
		if p.agl >= 330.0:
			k["haf_on"] = t
			a["haf_press"] = true
		return a
	if not k.has("haf_on"):
		return a
	var since: float = t - float(k["haf_on"])
	var stay := "--haf-stay" in OS.get_cmdline_user_args()
	if since > 12.0 and since < 20.0 and not stay:
		a["turn"] = 0.6  # a hard left: it slides wide
	if since > 24.0 and not stay:
		a["descend"] = p.haf or p.agl > 60.0  # down through 240 m: back to NOE, then on down
	if m.shots_dir != "" and fmod(t, 2.0) < 1.0 / 60.0:
		LogBatch.out("HAF %.1f haf=%s agl %d  %d km/h  yaw %.0f  ceil margin %d  laser level %d" % [t, p.haf, roundi(p.agl), roundi(p.speed_kmh()), rad_to_deg(p.yaw), roundi(minf(m.lasers.margin, 9999.0)), m.lasers.level])
	return a


static func _once(k: Dictionary, key: String, cond: bool) -> bool:
	if cond and not k.has(key):
		k[key] = true
		return true
	return false
