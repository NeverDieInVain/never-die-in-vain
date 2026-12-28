extends Node
## Two players and the Laser-class with buildings between them (0.7.12, tools/laser_solid_test.gd's co-op run): each machine holds its own
## pilot behind a building it puts up on both, over the Laser-class's line but hidden from every one of them, for 20 s, then lifts it clear of the roof. Both
## print who's charged at and every beam: none in the first part on either, the same ones on both in the second. Run twice at once, --host
## and --join=127.0.0.1, on a mission with Laser-class and buildings (--mission=<id> --auto=stand --invuln --port= --seed= --quit=).
## SOLIDCOOP lines.

var t := 0.0
var said := 0.0
var at := Vector3.INF
var up := 0.0
var was := -1
var tries := 0


func _ready() -> void:
	if get_parent() == get_tree().root and get_tree().current_scene == self:
		_go.call_deferred()


func _go() -> void:
	var tree := get_tree()
	var n: Node = (get_script() as GDScript).new()
	n.name = "LaserSolidCoop"
	tree.root.add_child(n)
	tree.change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))


func _physics_process(dt: float) -> void:
	if Engine.get_physics_frames() % 600 == 0 and Game.lasers != null and Game.props != null and not at.is_finite():
		print("SOLIDCOOP waiting: %d Laser-class up, tallest building %.0f m, %d looks for a place" % [Game.lasers.sites.size(), Game.props.tallest, tries])
	if Swarm._cur == null or not is_instance_valid(Swarm._cur) or Game.player == null or Game.lasers == null or not Net.online() or Game.lasers.sites.is_empty():
		return
	var l: LaserNet = Game.lasers
	var p: PilotMech = Game.player
	if not p.alive or p.phase != "mech" or Game.props == null:
		return
	l.ignore_asleep = false
	var who := "HOST" if Net.is_host() else "GUEST"
	if not at.is_finite():
		if tries == 0:
			_try(l)
			print("SOLIDCOOP %s behind a building at %s, %d tries, %d Laser-class, %d halls" % [who, at.round(), tries, l.sites.size(), Game.props.solids.size()])
		return
	t += dt
	# (hidden for 20 s, then up over the roof: the host first, the guest 14 s later)
	if t > (20.0 if Net.is_host() else 34.0):
		up = minf(up + 20.0 * dt, 90.0)
	p.pos = at + Vector3(0, up, 0)
	p.vel = Vector3.ZERO
	if l.shots_fired != was or t - said > 2.5:
		said = t
		was = l.shots_fired
		print("SOLIDCOOP %s t %.1f up %.0f level %d alarm %d charge %.2f by a building %s; beams seen %d; resting %s; the other at %s" % [who, t, up, l.level, l.alarm(), l.charge, l.masked and l.by_solid, l.shots_fired,
			l._ready_at.keys().filter(func(id): return l.now < float(l._ready_at[id])),
			str(Game.wing.filter(func(w): return w is RemotePilot and Net.is_human(w.slot)).map(func(w): return (w.pos as Vector3).round()))])


## A place over the Laser-class's line and in their sight, and a hall 70 m wide and 45 m high (a works' box, Props.solids, the same on both
## machines) put up in front of it. Each slot has its own seed, so both machines make both players' halls.
func _try(l: LaserNet) -> void:
	var mid := Vector3.ZERO
	for e in l.sites:
		mid += e / l.sites.size()
	mid = mid.snapped(Vector3(200, 200, 200))
	for slot in [3, 4]:
		var r := RandomNumberGenerator.new()
		r.seed = 11 + slot
		for _k in 3000:
			tries += 1
			var a := r.randf() * TAU
			var d := r.randf_range(900.0, 2500.0)
			var f := Vector3(mid.x + cos(a) * d, 0, mid.z + sin(a) * d)
			f.y = Terrain.height(f.x, f.z) + 14.0
			var q := l.feet_burn(f.x, f.z, 16.0)
			if int(q[1]) < 0 or f.y <= float(q[0]) + 6.0:
				continue
			var c := f + (mid - f).normalized() * Vector3(45, 0, 45)
			Game.props.solids.append(AABB(Vector3(c.x - 35, Terrain.height(c.x, c.z) - 20.0, c.z - 35), Vector3(70, 65, 70)))
			if slot == Game.player.slot:
				at = f
			break
