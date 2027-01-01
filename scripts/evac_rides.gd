extends RefCounted
## Stable order for the pod selector, practice presets and negative boarding codes.
enum { SCOOTER, HOPPER, BMX, MANUAL, ELECTRIC }
const IDS := ["weev", "hopper", "bmx", "manual", "electric"]
## Ground speed and takeoff impulse in m/s. The hopper builds both on contact.
## The scooter keeps pace with Tank-class (80 km/h) and outruns them on boost: tools/weev_speed_test.gd.
const CRUISE := [23.0, 0.0, 14.0, 4.0, 16.0]
const BOOST := [38.0, 0.0, 25.0, 43.0, 0.0]
const LAUNCH := [21.5, 0.0, 18.5, 14.0, 0.0]
const LABEL := ["W.E.E.V.", "MR HOPPY", "BMX", "MANUAL", "ELECTRIC"]
const TITLE := ["WARTIME EMERGENCY EGRESS VEHICLE", "MR HOPPY   /   SPACE BOUNCER", "BMX   /   SCRAMBLER", "MANUAL CHAIR   /   CO₂", "ELECTRIC CHAIR   /   TYPE 86"]
const TIP := ["Electric scooter • boost and drift", "Keep bouncing for height and distance", "Pedal hard, bunny hop and spin the bars", "Slow push rims • explosive extinguisher boost", "Steady drive • no special moves"]
const TRICKS := [
	["", "BACKFLIP", "FRONTFLIP", "LEFT 360", "RIGHT 360", "TAILWHIP"],
	["", "BACK TUCK", "FRONT TUCK", "ORBIT LEFT", "ORBIT RIGHT", "STAR JUMP"],
	["", "BACKFLIP", "FRONTFLIP", "LEFT 360", "RIGHT 360", "BARSPIN"],
	["", "BACKFLIP", "FRONTFLIP", "LEFT ROLL", "RIGHT ROLL", "NO HANDS"],
	[""]
]
# Eight codes per ride leave the scooter's original -1 through -6 untouched.
const STRIDE := 8
const JET_BIT := 64

static func kind(code: int) -> int:
	return clampi((code & (JET_BIT - 1)) >> 3, SCOOTER, ELECTRIC)

static func stunt(code: int) -> int:
	var index := code % STRIDE
	return index if index >= 0 and index < TRICKS[kind(code)].size() else 0
