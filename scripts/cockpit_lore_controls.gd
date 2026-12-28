class_name LoreControls
extends Node
## Type-92. Deck presses use the whole hand. Thumb presses ride the moving
## grip, overlap the trigger, and never use its queue of contact sounds.
const MAP := {
	# LEFT DECK
	"scrn": "k0",  # F7: screen look
	"kbd": "k0",  # O: the keyboard
	"visor": "k1",  # Tab: the tactical map
	"voice": "k2",  # B
	"track": "k2",  # next music track
	"form": "k3",  # F
	"noe": "k4",  # NOE
	"hover": "k5",  # hover
	"assist": "k5",  # .. and the flight assist
	"chaff": "k6",  # Y
	"units": "k7",  # C C: the jump units' master
	"sply": "k7",  # the supply link
	"blade_l": "k8",  # 5 + LMB: the left pylon's sword
	"guard": "k9",  # self-destruct: the finger on it while it asks ..
	"sdsw": "k9",  # .. pressed home ..
	"sdab": "k9",  # .. and the abort
	# RIGHT DECK
	"feed": "k0",  # N: the sensor feed
	"lcam": "k1",  # M: the LASER-CLASS camera
	"order": "k2",  # music channel / scripted power-down
	"haf": "k3",  # U: High Altitude Flight
	"blade": "k8",  # 5: the right pylon's sword
}
const HELD := ["guard"]  # the finger stays down until the classic job ends
const BACKLOG := 2  # presses waiting on one hand before a new one is left out (a deck press is 0.87 s)

var ck: Cockpit
var rig: Node3D  # (assets/cockpit/type92.gd)
var _dress: CockpitDress
var _clicks: Array = [[], []]  # per side: the click of each press waiting, in the rig's own order
var _hold: Array = ["", ""]  # per side: the HELD job a finger is down for
var _trig: Array = [false, false]  # per side: the trigger is held for the fire button


func _ready() -> void:
	rig.connect(&"contact", _on_contact)


func _process(_dt: float) -> void:
	if _dress == null:
		if ck == null or ck.dress == null:
			return
		_dress = ck.dress
		_dress.hand_job.connect(_on_job)
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var a: Vector3 = _dress._stick_ang[i]  # (x: back +, forward -; z: right -)
		rig.call(&"set_stick", i, Vector2(-a.z / 0.35, -a.x / (0.6 if i == 0 else 0.7)))
		rig.call(&"set_pedal", i, 0.6 * float(_dress._press[i]) + 0.5 * maxf(0.0, _dress._rud * s))
		var busy: bool = rig.action[i] != "" or not (rig.queues[i] as Array).is_empty()
		if _hold[i] != "":
			var cur: Dictionary = _dress._task[i]
			if cur.get("name", "") != _hold[i]:
				_hold[i] = ""
				rig.call(&"release", i)
		if _trig[i] and not _dress.fire[i]:
			rig.call(&"release", i)
			_trig[i] = false
		elif _dress.fire[i] and not _trig[i] and not busy:
			_trig[i] = bool(rig.call(&"press", i, "trigger", true))
			if _trig[i]:
				_clicks[i].append("")


## CockpitDress has started a hand job (a pod switch, a button, a thumb on its grip).
func _on_job(side: int, job: String, tk: Dictionary) -> void:
	if job in rig.caps:
		if rig.call(&"tap_thumb", side, job):
			tk["lore"] = true
		return
	var id: String = MAP.get(job, "")
	if id == "":
		return
	if _trig[side] or _hold[side] != "":  # (that finger comes off first)
		rig.call(&"release", side)
		_trig[side] = false
		_hold[side] = ""
	if (rig.queues[side] as Array).size() >= BACKLOG:
		if _dress._glog:
			LogBatch.out("LORE RIG %s: left out, %s hand busy" % [job, "right" if side == 1 else "left"])
		return  # (the classic job keeps its own click)
	var held := job in HELD
	if not rig.call(&"press", side, id, held):
		return
	if held:
		_hold[side] = job
	_clicks[side].append(tk.get("snd", ""))
	tk["lore"] = true  # (CockpitDress._contact: the click is this rig's to play)
	if _dress._glog:
		LogBatch.out("LORE RIG %s: %s %s%s" % [job, "right" if side == 1 else "left", id, " (held)" if held else ""])


func _on_contact(side: int, control: String) -> void:
	var q: Array = _clicks[side]
	var snd := ""
	if control in rig.caps:
		# Fire selector already plays its own detent. Safety changes have no classic thumb job.
		snd = CockpitDress.GESTURES.get(control, {}).get("snd", "sw_button")
	elif not q.is_empty():
		snd = q.pop_front()
	if snd != "" and Game.sfx != null:
		Game.sfx.play(snd, -9.0 if snd == "sw_heavy" else -13.0, 0.04)
	if _dress != null and _dress._glog:
		LogBatch.out("LORE RIG contact: %s %s%s" % ["right" if side == 1 else "left", control, (" (%s)" % snd) if snd != "" else ""])
