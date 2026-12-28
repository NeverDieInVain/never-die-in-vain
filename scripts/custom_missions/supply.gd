extends "res://scripts/resupply.gd"
## A custom mission owns the clock and seats. Reuse the game's physical
## rockets, interception, cargo, HUD and loading sequence without a story.
var interval_ticks: int
var site: Vector3
var launches := 0
var last_slot := 0


func configure(b):
	m = b.main
	s = self # The drops use the story's horizontal distance helper.
	name = "MissionSupply"
	_mat = Meshes.material()
	_pod_load()
	interval_ticks = int(b.plan.supply.interval_s) * b.hz
	site = b.mark(b.plan.supply.at)
	_log = false


func _flat(a: Vector3, b: Vector3) -> float:
	return _flat2(a,b)


func _pilots() -> Array:
	# In observer mode m.player still points at the last machine.
	return super._pilots() if m.director.owner_slot else []


func _say(_id: String, _urgent: bool) -> void:
	# Story radio belongs to its own cast. Mission CP handles these calls.
	pass


func step(b, dt: float):
	_t += dt
	if b.tick > 0 and b.tick % interval_ticks == 0:
		launches += 1
		# Split the pair across the road so landing by the first canister
		# doesn't put the pilot underneath the second. Spread successive pairs.
		var row = [0,-1,1,-2,2][(launches-1)%5]
		var center = site + Vector3.BACK*row*24.0
		var opts = {"quiet":true,"sigma":2.0,"wild":0.0,"wind_hi":3.0,"fail":0.0,"torn":0.0}
		_fire(center + Vector3.LEFT*23.0,1,opts)
		var first = _salvo[0]
		_fire(center + Vector3.RIGHT*23.0,1,opts)
		_salvo.push_front(first)
		b.cp.say("supply")
	if b.owner_slot != last_slot:
		last_slot = b.owner_slot
		_opening.clear()
		_open_t.clear()
		m.hud.supply = {}
		m.hud.supply_marks = []
		Game.supply_link = 0
		if _marker != null:
			_marker.hide_all()
	if not drops.is_empty():
		_drops_tick(dt)
		if b.owner_slot:
			_local_tick(dt)
