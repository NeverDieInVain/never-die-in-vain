extends RefCounted
## Mission CP. Only reviewed IDs can load audio. Plans never contain file paths.
const LINES = {
	"standby": "Stand by. I'm waiting on the word to send you in.",
	"control": "Radio check. Can you hear me?",
	"begin": "You've got the go-ahead. Move out.",
	"deploy": "Get into position.",
	"defend": "Hold that line. Don't let them through to the units behind you.",
	"hunt": "Find those Laser-class and take them out.",
	"retreat": "We're pulling back a section at a time. Cover them.",
	"assault": "Punch through to the Hive entrance.",
	"escort": "Stay with the convoy. Don't let anything get between you and them.",
	"rescue": "One of ours is cut off. Go get them.",
	"survive": "Help's on the way. I need you to hold till they get there.",
	"intercept": "Cut them off before they reach the line.",
	"recon": "Have a look at the spot I've marked. Tell me what you see.",
	"free": "I'll leave this one to you.",
	"mark": "There. I've marked it for you.",
	"waypoint": "You're clear to head for the next waypoint.",
	"reached": "That's the waypoint.",
	"rally": "Get everyone back to the rally point.",
	"arrived": "That's far enough. Stand by.",
	"route": "I've sent you a new route. Take a look.",
	"alternate": "You won't get through that way. Take the other route.",
	"cross": "There's a crossing up ahead. Keep it clear.",
	"passage": "The crossing's clear. Go while you can.",
	"zone_in": "You're in the area now.",
	"zone_out": "You're leaving the area.",
	"off_course": "Check your heading. You're going the wrong way.",
	"return": "Bring it home.",
	"extract": "Head for the pickup point.",
	"exit_open": "We've got a way out. The evac route's open.",
	"new": "Something's come up. Check your display.",
	"update": "Change of plan. Listen up.",
	"priority": "Whatever you're doing, this comes first.",
	"secondary": "If you can spare anyone, I've got one more job.",
	"cancel": "Scratch that last order.",
	"resume": "Back to what you were doing.",
	"phase": "Right. Let's move on to the next phase.",
	"wait": "Stay put until I give you the word.",
	"go": "Go! Go now!",
	"complete": "That's it. You're clear to move on.",
	"secondary_ok": "That takes care of the second job.",
	"secondary_lost": "Leave it. We still have the main job to do.",
	"partial": "That's one part done. Keep going.",
	"remaining": "Just one more to go.",
	"all_clear": "That's the lot. We're done here.",
	"failed": "We didn't get it.",
	"fallback_plan": "We're going to the backup plan.",
	"contact": "Contact. I've got BETA moving in.",
	"wave": "Here comes another wave.",
	"mass": "I've got a lot of BETA up ahead. A lot.",
	"north": "They're coming in from the north.",
	"south": "I've got movement to the south.",
	"east": "More coming in from the east.",
	"west": "Watch the west. Here they come.",
	"flank": "They're coming round your flank!",
	"rear": "Behind you!",
	"breach": "They're through! They've broken the line!",
	"inside": "We've got BETA inside the perimeter!",
	"laser": "Laser-class! Get down!",
	"laser_left": "I've still got one Laser-class out there.",
	"laser_down": "That Laser-class is down.",
	"sky_clear": "I'm not picking up any more Laser-class in your sector.",
	"heavy": "Heavy Laser-class! Keep your heads down!",
	"fort": "Fort-class coming your way. Give it some room.",
	"destroyers": "Destroyer-class coming straight at you!",
	"close": "They're on top of you!",
	"thinning": "They're thinning out now.",
	"sector_clear": "Sector looks clear. Check for stragglers.",
	"advance": "Move up to the point I've marked.",
	"push": "The line's moving up. Stay with them.",
	"hold": "Hold right there.",
	"withdraw": "Break contact. Pull back.",
	"cover": "Cover them while they pull out.",
	"last_line": "This is as far as we fall back. Hold here.",
	"reserve": "I'm sending in the reserves.",
	"reinforce": "We've got reinforcements coming your way.",
	"support": "Your support's here.",
	"supply": "Supply rockets are on the way. Stay clear till they land.",
	"relief": "There's your relief. Let them take over.",
	"join": "Get over to them and link up.",
	"convoy_move": "Convoy's rolling.",
	"convoy_stop": "Hang on. The convoy's stopped.",
	"convoy_hit": "They're hitting the convoy!",
	"convoy_safe": "Last vehicle's through. They're clear.",
	"beacon": "I've got a distress call. It's one of ours.",
	"found": "There they are. Get them out of there.",
	"evacuate": "They're getting people out now.",
	"safe": "They're clear. You got them out.",
	"lost_signal": "I had them a second ago. I've lost the signal.",
	"timer": "Start the clock.",
	"halfway": "You're halfway there.",
	"five_min": "Five minutes to go.",
	"two_min": "Two minutes left.",
	"one_min": "One minute to go.",
	"thirty": "Thirty seconds.",
	"ten": "Ten seconds.",
	"five": "Five seconds.",
	"time_up": "Time's up.",
	"window": "If you're going, go now. There's not much time left.",
	"delay": "We're running late. I need you to hang on a little longer.",
	"damage": "One of ours is getting hit hard.",
	"loss": "We just lost one.",
	"half": "We've lost half our people.",
	"last": "Just one left. Stay with them.",
	"lost": "We've lost the unit we were covering.",
	"flight_lost": "I'm getting nothing from any of them. We've lost the flight.",
	"abort": "Call it off. Get out of there.",
	"success": "That's the job done. Come on home.",
	"success_cost": "We got it done. Bring the rest of them home.",
	"success_hold": "You held. That gave us the time we needed.",
	"relieved": "There they are. The tanks are moving up. You can pull back.",
	"success_hunt": "That was the last one. You can come home.",
	"success_evac": "Last one's out. You can pull back now.",
	"failure": "We couldn't do it. Break off.",
	"failure_line": "The line's gone. Everyone, fall back!",
	"failure_time": "Too late. Break off and get clear.",
	"end": "End of exercise. Stand down."
}
var radio: Radio
var sequence := 0


func _init(channel: Radio):
	radio = channel


static func recording(id):
	if not LINES.has(id):
		return null
	var path = "user://mission_cp/" + id + ".ogg"
	if FileAccess.file_exists(path):
		return AudioStreamOggVorbis.load_from_file(path)
	path = "res://audio/mission_cp/" + id + ".ogg"
	return load(path) if ResourceLoader.exists(path) else null


func say(id, interrupt = false, line = ""):
	if line == "" and not LINES.has(id):
		return
	# Use the sortie's story priority and the same CP speaker, audio and
	# transcript as a campaign call. A terminal call replaces pending traffic.
	if interrupt:
		radio.queue.clear()
		radio.cut()
	if line:
		# Never turn player text into a resource ID or play a stock take over it.
		sequence += 1
		radio.say("st_builder_cp_line_%d" % sequence, "CP", line, interrupt, true)
	else:
		radio.say("st_builder_cp_" + id, "CP", LINES[id], interrupt, true, recording(id))
