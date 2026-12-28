extends Node
## Two players, HIVE BEACH: HORDE's FOB and supply call (player reports NDIV-7S and NDIV-7B): the FOB's landing craft sail at T0 on both
## machines, the host's convoy_call comes 1 s before their ramps are down, as in the mission. Each machine prints its vehicles in id order:
## the two lists must be the same. Then the guest calls the supply salvo twice (the first too early: refused, and told why; the second
## goes out on where the guest is, Laser-class within 3 km or not). Run twice at once, --host
## and --join=127.0.0.1 (--mission=hive_landing_horde --auto=stand --invuln --port= --seed= --quit=).
## --coop-old (the host): the call as it was before 0.7.13. COOPREP lines.

const T0 := 6.0
const ETA := 6.0
var ran := false
var called := false
var listed := false
var asks := 0


func _ready() -> void:
	if get_parent() == get_tree().root and get_tree().current_scene == self:
		_go.call_deferred()


func _go() -> void:
	var tree := get_tree()
	var n: Node = (get_script() as GDScript).new()
	n.name = "CoopReports"
	tree.root.add_child(n)
	tree.change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))


func _physics_process(dt: float) -> void:
	if Game.player == null or Game.allies == null or not Net.online():
		return
	var m = Game.player.get_parent()
	while m != null and not ("mission_t" in m and "story" in m):
		m = m.get_parent()
	if m == null or m.story == null or m.story.rs == null:
		return
	var t: float = m.mission_t
	if m.story.carrier != null and m.story.carrier.busy():
		m.story.rs.tick(dt)  # (still on the carrier's deck, where the story doesn't tick yet)
	var who := "HOST" if Net.is_host() else "GUEST"
	if not ran and t >= T0:
		ran = true
		var mis: Dictionary = m.story.ss.mission.duplicate(true)
		mis["landing_craft"]["waves"]["fob"]["eta"] = ETA
		LandingCraft.run(m, mis, "fob")
		print("COOPREP %s %.1f the FOB's craft sail" % [who, t])
	if Net.is_host() and t >= 27.0 and m.story.rs.cfg.has("request"):
		m.story.rs.cfg["request"]["min_t"] = 0.0  # (the guns ready between the guest's two calls)
	if ran and not called and Net.is_host() and t >= T0 + ETA + LandingCraft.RAMP_S - 1.0:
		called = true
		if "--coop-old" in OS.get_cmdline_user_args():
			m.story.rs._convoy_setup(m.story.rs.cfg["convoy"])  # (as it was: set up at once, on the host alone)
		m.story.rs.cue([0.0, "convoy_call"])
		print("COOPREP HOST %.1f convoy_call: %d trucks yet, %s" % [t, m.story.rs.trucks.size(), m.story.rs.cv_state])
	if ran and not listed and t >= T0 + ETA + LandingCraft.RAMP_S + 4.0:
		listed = true
		var out := []
		for u in Game.allies.vehicles:
			out.append("%d %s" % [u.id, u.type])
		print("COOPREP %s %.1f %s, vehicles: %s" % [who, t, m.story.rs.cv_state, ", ".join(out.slice(-16))])
	if not Net.is_host() and asks < 2 and t >= 24.0 + 6.0 * asks:
		asks += 1
		m.story.rs.request_input()
		print("COOPREP GUEST %.1f supply call %d" % [t, asks])
		get_tree().create_timer(2.0).timeout.connect(func(): print("COOPREP GUEST HUD: ", m.hud.get("haf_msg"), " | canisters here ", m.story.rs.drops.size()))
