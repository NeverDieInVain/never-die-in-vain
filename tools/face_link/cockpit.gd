extends "res://scripts/main.gd"
## Exercise the same HUD opt-in used during normal gameplay. All audio,
## subtitles and squelch go through Radio. Only the patrol chatter is replaced.
const Calls = preload("res://tools/face_link/calls.gd")
const PLAYLIST = ["st_s1_easy","st_s3_points","st_s2_jinx","st_s7_paddies","st_s2_akita","st_s5_quiet"]
# Optional matching takes for the two camera sizes, using the same radio and voice asset.
var _compare := "--compare-comms" in OS.get_cmdline_user_args()
var _playlist := PLAYLIST
var _link_bank = Calls.new()
var _next_call := 0
var _next_at := 1.0

func _ready():
	await super._ready()
	if not hud or not radio: return
	if story != null and story.beat.get("id","")=="patrol2":
		story.beat = story.beat.duplicate()
		story.beat["cues"] = []
	radio.SCRIPT.clear()
	radio.allowed = {}
	if _compare:
		_playlist = ["st_s2_akita", "st_s2_akita"]
		Game.pilot_comms = Game.CommsMode.CAMERA
		_next_at = 5.0
	for id in _playlist:
		radio.allowed[_link_bank.lines[id].speaker] = true
	radio.tail_scale = .21
	print("LINK ready frame ",Engine.get_process_frames()," cockpit=",cockpit.lore," HUD=",Game.gfx("hudstyle"))
	radio.line_started.connect(func(who): print("LINK line ",who," frame ",Engine.get_process_frames()))
	radio.line_ended.connect(func(): _next_at = mission_t+(1.6 if _compare else .32))

func _process(dt: float):
	super._process(dt)
	if _building or not radio or mission_t<=_next_at: return
	if not radio.current.is_empty() or not radio.queue.is_empty(): return
	if _next_call==_playlist.size():
		if mission_t>_next_at+.38: get_tree().quit()
		return
	if _compare and _next_call == 1:
		Game.pilot_comms = Game.CommsMode.VN
	var id = _playlist[_next_call]
	var data = _link_bank.lines[id]
	radio.say(id,data.speaker,data.en,false,true,load("res://audio/radio/"+id+".wav"))
	_next_call+=1
	_next_at = mission_t+1.
