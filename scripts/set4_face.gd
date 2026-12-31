class_name Set4Face
extends RefCounted
## A SET 4 PILOT'S OWN FACE SHAPES in the base: a model that carries blend shapes (glTF morph targets) with these names blinks
## and moves its mouth while it talks. A model without them, as every one in the game is, has none of this (of() gives null).
##   blink, or blink_l and blink_r    the eyes shut (a mesh with all three: blink alone)
##   mouth_open                       the mouth open
## They may be on any mesh of the model, on several at once, and are kept under a jacket (wardrobe_fit.gd). Chibi._process
## moves them (Set4Pilot.face_tick). Out of the base (Set4Figure) and in PILOT COMMS they stay at rest.
## Tests: tools/set4_face_test.gd.

const BLINK := "blink"
const BLINK_LR := ["blink_l", "blink_r"]
const MOUTH := "mouth_open"
const SHUT := 0.05   # s for the lids to close,
const HELD := 0.05   # stay shut
const OPEN := 0.09   # and open again
const GAP := Vector2(2.0, 4.5)  # s between blinks (as the old chibi's)

var _lids := []   # [[mesh, shape], ..]
var _mouth := []
var _t := 0.0
var _blink_at := randf_range(0.5, GAP.y)  # (a room out of step)
var _lid := 0.0
var _jaw := 0.0


## The model's face, or null: it has no shapes of these names.
static func of(model: Node3D) -> Set4Face:
	var lids := []
	var mouth := []
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var am := mi.mesh as ArrayMesh
		if am == null:
			continue
		var names := range(am.get_blend_shape_count()).map(func(i): return String(am.get_blend_shape_name(i)).to_lower())
		for i in names.size():
			if names[i] == BLINK or (names[i] in BLINK_LR and BLINK not in names):
				lids.append([mi, i])
			elif names[i] == MOUTH:
				mouth.append([mi, i])
	if lids.is_empty() and mouth.is_empty():
		return null
	var f := Set4Face.new()
	f._lids = lids
	f._mouth = mouth
	return f


## Each frame. shut: the eyes closed and the mouth still (the dead).
func tick(dt: float, talking: bool, shut: bool) -> void:
	_t += dt
	var since := _t - _blink_at
	if since > SHUT + HELD + OPEN:
		_blink_at = _t + randf_range(GAP.x, GAP.y)
		since = -1.0
	var lid := 0.0
	if since > 0.0:
		lid = minf(since / SHUT, 1.0) if since < SHUT + HELD else 1.0 - (since - SHUT - HELD) / OPEN
	lid = move_toward(_lid, 1.0, dt * 4.0) if shut else lid
	# (the mouth's movement of PILOT COMMS for a line with no voice clip: comms.gd _mouth)
	var jaw := absf(sin(_t * 9.0)) * (0.65 + 0.35 * sin(_t * 3.7)) if talking and not shut else 0.0
	jaw = lerpf(_jaw, jaw, 1.0 - exp(-dt * 20.0))
	if jaw < 0.002:
		jaw = 0.0
	if lid != _lid:
		_lid = lid
		_put(_lids, lid)
	if jaw != _jaw:
		_jaw = jaw
		_put(_mouth, jaw)


func _put(shapes: Array, v: float) -> void:
	for s in shapes:
		(s[0] as MeshInstance3D).set_blend_shape_value(s[1], v)
