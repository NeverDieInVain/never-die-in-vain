extends Control
## One of the three console displays: weapons, damage diagram, mech status.

const CYAN := Color(0.45, 0.85, 1.0)
const DIM := Color(0.2, 0.42, 0.55)
const RED := Color(1.0, 0.25, 0.2)
const AMBER := Color(1.0, 0.66, 0.2)

var kind := "weapons"
var player: PilotMech
var _acc := 0.0
var _font := Game.own_font()  # (its own shaped-text cache: Game.own_font)


func _ready() -> void:
	_render_once()


## The screen's SubViewport renders only when we redraw (10 Hz), not every frame.
func _render_once() -> void:
	var vp := get_parent() as SubViewport
	if vp:
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func _process(delta: float) -> void:
	_acc += delta
	if _acc > 0.1:
		_acc = 0.0
		queue_redraw()
		_render_once()


func _draw() -> void:
	var t0 := Hitch.t()  # (--cpuprof / --hitchlog)
	_draw_mfd()
	Hitch.lap("mfd_draw", t0)


func _draw_mfd() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.05, 0.08))
	draw_rect(Rect2(Vector2(3, 3), size - Vector2(6, 6)), DIM, false, 1.0)
	if player == null:
		return
	var f: Font = _font
	if not player.alive:
		draw_string(f, Vector2(40, 90), Lang.t("NO SIGNAL"), HORIZONTAL_ALIGNMENT_LEFT, -1, 26, RED)
		return
	match kind:
		"weapons":
			var wpn = Game.weapons
			var y := 26
			for slot in ["arms", "pintles"]:
				var active: bool = slot == "arms" or wpn.use_pintles
				for i in 2:
					var g: Dictionary = wpn.guns[slot][i]
					var ok: bool = wpn.gun_ok(slot, i)
					var col := (CYAN if active else DIM) if ok else RED
					draw_rect(Rect2(10, y - 13, 10, 10), col)
					draw_string(f, Vector2(26, y), Lang.t(String(g["name"]) if ok else "%s  %s" % [g["name"], "OFFLINE" if player.downed else "LOST"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, col)
					if ok and wpn.safe[slot]:
						draw_string(f, Vector2(112, y - 1), Lang.t("SAFE"), HORIZONTAL_ALIGNMENT_LEFT, -1, HudLore.safe_word(f, 12, 68.0)[1], AMBER)  # (clear of the rounds, right)
					if g.has("mag") and ok:  # magazine fed: rounds / spare magazines
						var rl := Weapons.reload_phase(g)
						var sp := int(g["spare"])
						if rl >= 0.0:
							draw_string(f, Vector2(150, y - 2), Lang.t("RELOAD"), HORIZONTAL_ALIGNMENT_RIGHT, 90, 12, AMBER)
							draw_rect(Rect2(170, y + 1, 70, 3), Color(AMBER, 0.25))
							draw_rect(Rect2(170, y + 1, 70 * rl, 3), AMBER)
						elif int(g["left"]) <= 0 and sp <= 0:
							draw_string(f, Vector2(150, y), Lang.t("NO AMMO"), HORIZONTAL_ALIGNMENT_RIGHT, 90, 13, RED)
						elif sp <= 0:
							draw_string(f, Vector2(150, y), Lang.t("%d LAST" % int(g["left"])), HORIZONTAL_ALIGNMENT_RIGHT, 90, 14, AMBER)
						else:
							var low: bool = int(g["left"]) < int(g["mag"]) * 0.15
							draw_string(f, Vector2(150, y), "%d /%d" % [int(g["left"]), sp], HORIZONTAL_ALIGNMENT_RIGHT, 90, 15, AMBER if low else col)
					elif not g.get("melee", false):
						var low: bool = int(g["left"]) < int(g["ammo"]) * 0.15
						draw_string(f, Vector2(150, y), Lang.t(str(g["left"])), HORIZONTAL_ALIGNMENT_RIGHT, 90, 15, AMBER if low else col)
					y += 22
				y += 8
			draw_string(f, Vector2(10, 160), Lang.t(("ARMS + PINTLES" if wpn.use_pintles else "ARMS") + "   FIRE %s" % wpn.mode_text()), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, DIM)
			var ms := "MASTER ARM  %s / %s" % ["SAFE" if wpn.safe["arms"] else "ARMED", "SAFE" if wpn.safe["pintles"] else "ARMED"]
			draw_string(f, Vector2(10, 138), Lang.t(ms), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, AMBER if wpn.safe["arms"] or wpn.safe["pintles"] else DIM)
		"damage":
			# Front and rear damage diagrams, each part coloured by its integrity.
			Paperdoll.draw(self, f, Vector2(4, 12), 0.95, player.part_ratio, Time.get_ticks_msec() * 0.001, DIM)
			var names := ["head", "torso", "l_arm", "r_arm", "l_leg", "r_leg", "l_jump", "r_jump"]
			var labels := ["HEAD", "TORSO", "L.ARM", "R.ARM", "L.LEG", "R.LEG", "L.JUMP", "R.JUMP"]
			for i in names.size():
				var y := 18 + i * 17
				var v: float = player.part_ratio(names[i])
				var st := Paperdoll.state(names[i], v)
				draw_string(f, Vector2(140, y), Lang.t(labels[i] if v > 0.0 or st == Paperdoll.OK else ("%s OFF" % labels[i] if st == 1 else "%s LOST" % labels[i])), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, _part_col(v) if st == Paperdoll.OK else RED)
				draw_rect(Rect2(200, y - 8, 48, 7), DIM, false, 1.0)
				if st == Paperdoll.OK:
					draw_rect(Rect2(200, y - 8, 48 * v, 7), _part_col(v))
				else:
					Paperdoll.fill(self, Rect2(200, y - 8, 48, 7), names[i], v, 1.0)
			if player.latched > 0:
				draw_string(f, Vector2(140, 162), Lang.t("HULL x%d" % player.latched), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, RED)
		"status":
			var me: String = String(Net.roster[player.slot]["name"]) if Net.online() and Net.roster.has(player.slot) else "SHIRANUI"
			draw_string(f, Vector2(14, 30), Lang.t("F-04J  0%d %s" % [player.slot, me]), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, CYAN)
			draw_string(f, Vector2(14, 58), Lang.t("MODE  " + Hud.mode_text(player)), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, CYAN)
			_bar(f, 84, "PROP", player.propellant / 100.0, AMBER if player.propellant < 25.0 else CYAN)
			_bar(f, 110, "HEAT", player.heat / 100.0, RED if player.overheated else (AMBER if player.heat > 70.0 else CYAN))
			draw_string(f, Vector2(14, 146), Lang.t(_assist_text()), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, CYAN if _assist_on() else AMBER)


## The assist the X key works right now: NOE terrain follow, or jump mode's terrain assist.
func _assist_on() -> bool:
	return player.assist if player.noe else (player.hover and player.hover_assist)


func _assist_text() -> String:
	if not _assist_on():
		return "ASSIST OFF"
	return "ASSIST ON  %dm" % roundi(player.noe_agl if player.noe else player.hover_alt)


func _part_col(v: float) -> Color:
	return Paperdoll.col(v)  # (the damage scale, green to dark red)


func _bar(f: Font, y: float, label: String, v: float, col: Color) -> void:
	draw_string(f, Vector2(14, y), Lang.t(label), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, col)
	draw_rect(Rect2(70, y - 12, 170, 12), DIM, false, 1.0)
	draw_rect(Rect2(72, y - 10, 166 * clampf(v, 0.0, 1.0), 8), col)
