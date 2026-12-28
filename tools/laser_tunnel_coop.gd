extends Node
## Two players in the Hive's tunnels with a Laser-class there (0.7.12, tools/laser_tunnel_test.gd's co-op run): each machine holds its own
## pilot over the floor where the same Laser-class has a clear line to it (the guest's further round), and both print who's charged at, by
## which, where it stands and faces, and which are resting. Run twice at once, --host and --join=127.0.0.1, with --mission=black_marrow
## --tunnel-lasers=spire_reach:1:0 and the usual --auto=stand --port= --seed= --quit=. TUNCOOP lines.

var t := 0.0
var said := 0.0
var at := Vector3.INF
var was := -1


func _ready() -> void:
	if get_parent() == get_tree().root and get_tree().current_scene == self:
		_go.call_deferred()


func _go() -> void:
	var tree := get_tree()
	var n: Node = (get_script() as GDScript).new()
	n.name = "LaserTunnelCoop"
	tree.root.add_child(n)
	tree.change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))  # (the menu: --host and --join are its)


func _physics_process(dt: float) -> void:
	var ts := TunnelSwarm.live
	if Engine.get_physics_frames() % 600 == 0:
		var up := ts != null and is_instance_valid(ts) and not ts.lasers.is_empty()
		print("TUNCOOP waiting: swarm %s, lasers %s, tunnels' rules %s, online %s, up %s, pilot %s" % [ts != null, Game.lasers != null, Game.lasers != null and Game.lasers._tun != null, Net.online(),
			[ts.released[ts.lasers[0]], ts.alive[ts.lasers[0]], ts._stale[ts.lasers[0]], ts.nav.a_mode[ts.lasers[0]], ts._t] if up else "-", [Game.player.alive, Game.player.phase] if Game.player != null else "-"])
	if ts == null or not is_instance_valid(ts) or Game.player == null or Game.lasers == null or Game.lasers._tun == null or not Net.online():
		return
	var l: LaserNet = Game.lasers
	var p: PilotMech = Game.player
	if ts.lasers.is_empty() or not ts.laser_up(ts.lasers[0]) or not p.alive or p.phase != "mech":
		return
	t += dt
	var i := ts.lasers[0]
	ts.hp[i] = 9999.0  # (the wing would have it dead in seconds)
	var lp: Vector3 = ts.nav.a_pos[i]
	if t < 4.0:
		return
	if not at.is_finite():
		var rng := RandomNumberGenerator.new()
		rng.seed = 11
		var want := p.slot
		for _k in 4000:
			var f := lp + Vector3(rng.randf_range(-160, 160), 0, rng.randf_range(-160, 160))
			f.y = Terrain.interior.floor_at(f + Vector3(0, 30, 0)) + 24.0
			if f.distance_to(lp) > 60.0 and l.LaserTunnels.body_seen(lp + Vector3(0, 4.6, 0), f, 16.0):
				want -= 1
				if want <= 0:
					at = f
					break
	# (the guest's a while after the host's: the Laser-class rests in between)
	if at.is_finite() and (Net.is_host() and t < 20.0 or not Net.is_host() and t > 24.0):
		p.pos = at
		p.vel = Vector3.ZERO
	if l.shots_fired != was or t - said > 2.0:
		said = t
		was = l.shots_fired
		var rest := []
		for id in l._ready_at:
			if l.now < float(l._ready_at[id]):
				rest.append(id - LaserNet.TUN_ID)
		print("TUNCOOP %s t %.1f level %d charge %.2f by %d alive %s; Laser-class %d at %s facing %.0f, resting %s, beams %d; the other: %s" % ["HOST" if Net.is_host() else "GUEST", t, l.level, l.charge,
			l._who_id[l.seen_by] - LaserNet.TUN_ID if l.seen_by >= 0 and l.seen_by < l._who_id.size() else -1, p.alive, i, lp.round(), rad_to_deg(float(ts.laser_rec(i)["yaw"])), rest, l.shots_fired,
			str(Game.wing.filter(func(w): return w is RemotePilot and Net.is_human(w.slot)).map(func(w): return [w.alive, (w.pos as Vector3).round(), l._tun.feet[w.slot].by if l._tun.feet.has(w.slot) else "-"]))])
