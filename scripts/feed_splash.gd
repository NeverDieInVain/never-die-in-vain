class_name FeedSplash
extends Control
## The cockpit screens' own operating screen, for when the sensor feed is off (N), the boot-up
## after boarding and the shutdown before getting out: black, green 1998 terminal text, small live
## readouts and a blinking cursor. Drawn into a small SubViewport (the cockpit owns three: the
## main front screen, the side screens, the chin / overhead strips) and re-drawn only a few times
## a second, so it costs next to nothing.
##
## mode: "off"  SENSOR FEED OFFLINE with the instrument readouts (flying on instruments)
##       "boot" the boot log scrolling in (t: seconds since power-on)
##       "down" SYSTEM STANDBY, lines going out (t: seconds since the shutdown began)
##       "fault" EJECTED (EJECTION v2, the Developer 2026-10-22): the block's away from the machine, no sensors: red
##               and amber faults, MAIN FEED LOST, the eject sequence's steps, flickering, flaring on every knock
##               (fault_flare, LastResort); the pilot's eyes are the corner POD CAM (PodFeed)

const GREEN := Color(0.32, 1.0, 0.45)
const DIM := Color(0.16, 0.55, 0.24)
const AMBER := Color(1.0, 0.72, 0.2)

var kind := "main"  # main | side | strip
var mode := "off"
var t := 0.0
var p: PilotMech
var unit := "TSF-03C RAIJIN"
var callsign := ""
static var _font: SystemFont

const BOOT := [
	[0.0, "RAIJIN MAIN OS  VER 2.31A"],
	[0.15, "(C)1998 TEIKOKU GIJUTSU-SHO"],
	[0.45, "MEMORY CHECK ....... 8192K OK"],
	[0.7, "OS LOADER .......... OK"],
	[0.95, "JUMP UNIT L/R ...... OK / OK"],
	[1.15, "FCS / ARM SERVO .... OK"],
	[1.35, "DATALINK ........... SYNC"],
	[1.55, "INS ALIGN .......... OK"],
	[1.8, "HEAD SENSOR ........ WARM-UP"],
	[2.1, "SIDE / CHIN ........ WARM-UP"],
	[2.4, "PILOT LINK ......... CONFIRMED"],
	[2.75, "SENSOR FEED ........ ONLINE"],
	[2.85, "映像開始"],
]
const RED := Color(1.0, 0.18, 0.12)
static var fault_flare := 0.0  # 0..1: a knock just landed (LastResort sets it, it decays there): the fault page flares
static var fault_step := 0  # how far the eject sequence has got (LastResort): 0 J .. 6 down
const FAULT := [
	"EJECT SEQ ......... INITIATED",
	"DOOR CHARGE ....... FIRED",
	"RAIL LOCK ......... RELEASED",
	"MOTOR ............. IGNITION",
	"MOTOR ............. BURN-OUT",
	"DROGUE ............ DEPLOYED",
	"AIRBAG ............ FIRED",
]
const DOWN := [
	[0.0, "SYSTEM STANDBY  待機"],
	[0.25, "SENSOR FEED ........ OFF"],
	[0.45, "FCS ................ SAFE"],
	[0.65, "JUMP UNIT L/R ...... IDLE"],
	[0.85, "HATCH LOCK ......... RELEASE"],
	[1.05, "BOARDING LIFT ...... ARMED"],
]


static func font() -> SystemFont:
	if _font == null:
		_font = SystemFont.new()
		_font.font_names = PackedStringArray(["Consolas", "Lucida Console", "MS Gothic", "Courier New"])
		_font.antialiasing = TextServer.FONT_ANTIALIASING_NONE
		_font.hinting = TextServer.HINTING_NORMAL
	return _font


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.0, 0.012, 0.004))
	var f := font()
	var fs := 12 if kind == "main" else 11
	var lh := float(fs) + 3.0
	var cursor_on := fmod(t, 0.8) < 0.45
	var x := 8.0
	var y := 6.0 + lh
	match mode:
		"boot":
			var shown := 0
			for l in BOOT:
				if t >= float(l[0]):
					shown += 1
			var lines: Array = BOOT.slice(0, shown) if kind == "main" else BOOT.slice(maxi(shown - 6, 0), shown)
			for l in lines:
				draw_string(f, Vector2(x, y), Lang.t(String(l[1])), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, GREEN)
				y += lh
			if cursor_on:
				draw_rect(Rect2(x, y - fs + 1, fs * 0.55, fs), GREEN)
			if kind == "main" and shown < BOOT.size():
				var k := clampf(t / float(BOOT[-1][0]), 0.0, 1.0)  # a progress bar along the bottom
				draw_rect(Rect2(8, size.y - 16, size.x - 16, 8), DIM, false, 1.0)
				draw_rect(Rect2(10, size.y - 14, (size.x - 20) * k, 4), GREEN)
		"down":
			for l in DOWN:
				if t >= float(l[0]):
					draw_string(f, Vector2(x, y), Lang.t(String(l[1])), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, GREEN if l != DOWN[0] else AMBER)
					y += lh
			if cursor_on:
				draw_rect(Rect2(x, y - fs + 1, fs * 0.55, fs), GREEN)
		"fault":
			_fault(f, fs, lh, cursor_on)
		_:
			_offline(f, fs, lh, cursor_on)


## EJECTED: the machine's gone from under the screens. Mostly black, broken: error lines, the eject sequence's steps,
## a big MAIN FEED LOST that flickers; every knock (fault_flare) floods it red and tears the lines.
func _fault(f: Font, fs: int, lh: float, cursor_on: bool) -> void:
	var w := size.x
	var flare := fault_flare
	var glitch := randf() < 0.18 + 0.6 * flare
	if flare > 0.05:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.5, 0.0, 0.0, 0.55 * flare))
	if randf() < 0.12 and flare < 0.05:
		return  # (a dropped frame: just black)
	var x := 8.0 + (randf_range(-6.0, 6.0) if glitch else 0.0)
	var y := 6.0 + lh
	if kind == "main":
		draw_string(f, Vector2(x, y), Lang.t("SYS FAULT 0x%04X   DATALINK LOST   HULL BUS OPEN" % (0x3E00 + int(t * 7.0) % 255)), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, AMBER)
		draw_line(Vector2(8, y + 5), Vector2(w - 8, y + 5), DIM, 1.0)
		var cy := size.y * 0.36
		if fmod(t, 0.7) < 0.5 or flare > 0.3:
			draw_string(f, Vector2(0, cy), Lang.t("MAIN FEED LOST"), HORIZONTAL_ALIGNMENT_CENTER, w, fs + 12, RED)
			draw_string(f, Vector2(0, cy + 26), "主映像 喪失  /  緊急脱出", HORIZONTAL_ALIGNMENT_CENTER, w, fs + 4, RED)
		var ry := cy + 52
		for i in mini(fault_step + 1, FAULT.size()):
			draw_string(f, Vector2(w * 0.5 - 150 + (randf_range(-4, 4) if glitch else 0.0), ry + i * lh), Lang.t(FAULT[i]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, AMBER if i == fault_step else DIM)
		draw_string(f, Vector2(0, size.y - 10), Lang.t("EYE FEED: POD CAM 1"), HORIZONTAL_ALIGNMENT_CENTER, w, fs, GREEN if cursor_on else DIM)
	elif kind == "side":
		draw_string(f, Vector2(x, y), Lang.t("SENSOR"), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, DIM)
		y += lh
		if fmod(t + 0.3, 0.9) < 0.6:
			draw_string(f, Vector2(x, y), Lang.t("NO SIGNAL"), HORIZONTAL_ALIGNMENT_LEFT, -1, fs + 4, RED)
		y += lh + 6
		draw_string(f, Vector2(x, y), Lang.t("ERR %02d-%03d" % [int(t) % 60, int(t * 37.0) % 1000]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, AMBER)
	else:
		if fmod(t, 0.5) < 0.3:
			draw_string(f, Vector2(x, y), Lang.t("EJECT SEQ  /  MAIN FEED LOST  /  映像喪失"), HORIZONTAL_ALIGNMENT_LEFT, -1, fs + 2, RED)
		y += lh + 4
		if p:
			draw_string(f, Vector2(x, y), Lang.t("POD ALT %4d m   %4d km/h" % [roundi(p.agl), roundi(p.speed_kmh())]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, AMBER)
	if glitch:
		var gy := randf_range(0.0, size.y)
		draw_rect(Rect2(0, gy, w, randf_range(2.0, 9.0)), Color(0.8, 0.1, 0.05, 0.35))


## The feed-off screen: who and what this is, the feed's state, the readouts to fly by.
func _offline(f: Font, fs: int, lh: float, cursor_on: bool) -> void:
	var x := 8.0
	var y := 6.0 + lh
	var head := "SENSOR FEED OFFLINE"
	if kind == "main":
		# Laid out round the HUD: the headline across the middle band (only the reticle's there),
		# the readouts in two columns below it.
		var w := size.x
		draw_string(f, Vector2(x, y), Lang.t("%s  %s" % [unit, callsign]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, DIM)
		draw_string(f, Vector2(0, y), Lang.t("MAIN OS 2.31A  "), HORIZONTAL_ALIGNMENT_RIGHT, w, fs, DIM)
		draw_line(Vector2(x, y + 5), Vector2(w - 8, y + 5), DIM, 1.0)
		var cy := size.y * 0.42
		draw_string(f, Vector2(0, cy), Lang.t(head), HORIZONTAL_ALIGNMENT_CENTER, w, fs + 10, GREEN)
		draw_string(f, Vector2(0, cy + 26), "映像停止", HORIZONTAL_ALIGNMENT_CENTER, w, fs + 6, GREEN)
		var rows := _rows()
		var ry := cy + 56
		for i in rows.size():
			var col := int(i / 4.0)
			draw_string(f, Vector2(w * 0.5 - 190 + col * 200, ry + (i % 4) * lh), Lang.t(rows[i]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, GREEN)
		draw_string(f, Vector2(0, size.y - 10), Lang.t("N : RESTORE FEED"), HORIZONTAL_ALIGNMENT_CENTER, w, fs, DIM)
		if cursor_on:
			draw_rect(Rect2(w * 0.5 + 64, size.y - 10 - fs + 1, fs * 0.55, fs), GREEN)
	elif kind == "side":
		draw_string(f, Vector2(x, y), Lang.t("SIDE SENSOR"), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, DIM)
		y += lh
		draw_string(f, Vector2(x, y), Lang.t("STANDBY"), HORIZONTAL_ALIGNMENT_LEFT, -1, fs + 4, GREEN)
		y += lh + 6
		draw_string(f, Vector2(x, y), "映像停止", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, GREEN)
		y += lh * 1.5
		var rows := _rows()
		for i in mini(rows.size(), 7):
			draw_string(f, Vector2(x, y), Lang.t(rows[i]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs - 1, DIM)
			y += lh - 1
		if cursor_on:
			draw_rect(Rect2(x, y - fs + 1, fs * 0.55, fs), GREEN)
	else:
		draw_string(f, Vector2(x, y), Lang.t(head) + " / 映像停止", HORIZONTAL_ALIGNMENT_LEFT, -1, fs + 2, GREEN)
		y += lh + 4
		if p:
			draw_string(f, Vector2(x, y), Lang.t("ALT %4d m   SPD %4d km/h   HDG %03d" % [roundi(p.agl), roundi(p.speed_kmh()), _hdg()]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, GREEN)
		if cursor_on:
			draw_rect(Rect2(x, y + 4, fs * 0.55, fs), GREEN)


func _hdg() -> int:
	return posmod(roundi(rad_to_deg(-p.yaw)), 360) if p else 0


func _rows() -> Array:
	if p == null:
		return []
	var mode_txt := Hud.mode_text(p) + ("  ASSIST" if p.hover and p.hover_assist and not p.noe else "")
	return [
		"HDG ........ %03d" % _hdg(),
		"ALT AGL .... %d m" % roundi(p.agl),
		"SPEED ...... %d km/h" % roundi(p.speed_kmh()),
		"MODE ....... %s" % mode_txt,
		"PROP ....... %d %%" % roundi(p.propellant),
		"HEAT ....... %d %%" % roundi(p.heat),
		"DATALINK ... OK",
		"FCS ........ OK",
	]
