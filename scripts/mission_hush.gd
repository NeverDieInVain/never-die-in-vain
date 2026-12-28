class_name MissionHush
extends Node
## The mission's world goes quiet: the pilot's dead and the mission has handed over to something
## that isn't the battlefield (FIREFLIES' funeral; the debrief's black after a death). The world
## keeps running underneath (the wing still fighting, BETA still eating, the self-destruct's tail),
## and every sound it makes went on playing over the funeral (2026-10-10, the Developer: "I
## self-destructed during FIREFLIES but the wrenching metal sounds were audible during the funeral":
## Grappler slams and groans on the World bus, a wingmate's gurgle on the radio).
##
## How: every audio bus but Master (and `keep`) fades out and is muted, so whatever the world starts
## from now on is silent too; the players that play straight into Master (and aren't under `keep`)
## are moved onto a muted bus of their own. All of it is put back when this node leaves the tree
## (the mission scene freed: back to base / the lounge; or the hush lifted), so no bus stays muted
## into the lounge. One per mission (main): a second hush() just widens what's kept.
## Tests: --audiolog (scripts/audio_log.gd) lists what's still playing.

const HUSH_BUS := "MissionHush"

var _keep_nodes: Array = []  # subtrees whose players are left alone (the funeral)
var _keep_buses := {"Master": true, HUSH_BUS: true, Game.VOICE_BUS: true, Game.RADIO_BUS: true, Game.MUSIC_BUS: true, Game.SFX_BUS: true, Game.ALERTS_BUS: true}  # (SETTINGS > AUDIO: these five are the settings' own, never hushed; players on it are moved like Master's)
var _buses := {}  # bus name -> [volume_db, was muted]
var _moved := {}  # player -> its bus
var _fade := 0.0
var _u := 0.0
var _log := false
var _seen := 0  # AudioServer.bus_count when last scanned (buses made later are hushed too)


## Hushes the world under `host` (main): `keep` is a node whose own players stay audible (the
## funeral), `keep_buses` buses it uses besides Master. fade: s to fade out over (0: at once).
static func hush(host: Node, keep: Node = null, keep_buses: Array = [], fade := 0.0, why := "") -> MissionHush:
	var h: MissionHush = null
	for c in host.get_children():
		if c is MissionHush:
			h = c
	if h == null:
		h = MissionHush.new()
		h.name = "MissionHush"
		host.add_child(h)
	h._start(keep, keep_buses, fade, why)
	return h


func _start(keep: Node, keep_buses: Array, fade: float, why: String) -> void:
	_log = OS.get_cmdline_user_args().has("--audiolog") or (get_parent() != null and String(get_parent().get("shots_dir")) not in ["", "<null>"])
	set_process(true)
	if keep != null and not _keep_nodes.has(keep):
		_keep_nodes.append(keep)
	for b in keep_buses:
		_keep_buses[String(b)] = true
	if AudioServer.get_bus_index(HUSH_BUS) < 0:
		AudioServer.add_bus()
		var bi := AudioServer.bus_count - 1
		AudioServer.set_bus_name(bi, HUSH_BUS)
		AudioServer.set_bus_send(bi, Game.sfx_bus())
	AudioServer.set_bus_mute(AudioServer.get_bus_index(HUSH_BUS), true)
	for n in _buses.keys():
		if _keep_buses.has(n):
			_give_back(n)  # (kept now: given back)
	_scan()
	if _fade <= 0.0 and _u <= 0.0:
		_fade = maxf(fade, 0.0)  # (a second hush never un-hushes: the fade only counts the first time)
		_u = 0.0 if _fade > 0.0 else 1.0
	elif fade <= 0.0:
		_u = 1.0
	_apply()
	_move_master_players(get_parent())  # (the mission's own: never the autoloads')
	if _log:
		LogBatch.out("HUSH the mission's world audio %s (%s): %d buses, %d players off Master" % ["fading out over %.1f s" % _fade if _fade > 0.0 else "off", why, _buses.size(), _moved.size()])


func _process(dt: float) -> void:
	if AudioServer.bus_count != _seen:
		_scan()
		_apply()
	if _u >= 1.0:
		return
	_u = minf(_u + dt / maxf(_fade, 0.01), 1.0)
	_apply()


func _scan() -> void:
	_seen = AudioServer.bus_count
	for i in AudioServer.bus_count:
		var n := AudioServer.get_bus_name(i)
		if not _keep_buses.has(n) and not _buses.has(n):
			_buses[n] = [AudioServer.get_bus_volume_db(i), AudioServer.is_bus_mute(i)]


func _apply() -> void:
	for n in _buses:
		var i := AudioServer.get_bus_index(n)
		if i < 0:
			continue
		var v0: float = _buses[n][0]
		AudioServer.set_bus_volume_db(i, lerpf(v0, v0 - 50.0, _u * _u))
		AudioServer.set_bus_mute(i, true if _u >= 1.0 else bool(_buses[n][1]))


func _move_master_players(n: Node) -> void:
	for k in _keep_nodes:
		if is_instance_valid(k) and (n == k or k.is_ancestor_of(n)):
			return
	if (n is AudioStreamPlayer or n is AudioStreamPlayer2D or n is AudioStreamPlayer3D) and String(n.bus) in ["Master", Game.VOICE_BUS, Game.MUSIC_BUS, Game.SFX_BUS, Game.ALERTS_BUS]:
		_moved[n] = n.bus
		n.bus = HUSH_BUS
	for c in n.get_children():
		_move_master_players(c)


func _give_back(n: String) -> void:
	var i := AudioServer.get_bus_index(n)
	if i >= 0:
		AudioServer.set_bus_volume_db(i, float(_buses[n][0]))
		AudioServer.set_bus_mute(i, bool(_buses[n][1]))
	_buses.erase(n)


## Everything back as it was (also when the mission scene goes: _exit_tree).
func lift() -> void:
	for n in _buses.keys():
		_give_back(n)
	for p in _moved:
		if is_instance_valid(p):
			p.bus = _moved[p]
	_moved.clear()
	var hi := AudioServer.get_bus_index(HUSH_BUS)
	if hi >= 0:
		AudioServer.set_bus_mute(hi, false)
	_u = 0.0
	_fade = 0.0
	set_process(false)


func _exit_tree() -> void:
	lift()
