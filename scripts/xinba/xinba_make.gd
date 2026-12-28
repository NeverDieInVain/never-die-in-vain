class_name XinbaMake
extends RefCounted
## XINBA'S MOD, BUILT IN: the sortie's machine, weapons and BETA, made as his classes from the start. His mod waited for each to
## enter the tree and swapped its script (set_script) with its fields carried over; the game now asks here instead of <Class>.new().
## Off (XinbaContent.on() false, or his research couldn't start), each is the game's own.
## His classes behave as the game's until his controllers bind them (xb_bonus, xb_bound), at the moment the swap used to happen.

const DIR := "res://scripts/xinba/"


static func _node(n: String) -> Node:
	return (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Xinba/" + n) if XinbaContent.on() else null


## His research controller (Pilot.gd), once it runs; else null.
static func host() -> Node:
	var h := _node("XinbaResearch")
	return h if h != null and h.started else null


## Is his F8 board up? It's an autoload's, so the hangar's _input hears a key first: it asks here and leaves it to the board.
static func board_open() -> bool:
	var h := host()
	return h != null and is_instance_valid(h.board) and h.board.expanded


## His lighting, put up before the first frame's warm-up (main_prof.gd), so its setting up and its pipelines are behind the loading
## screen: seven frames later, as he had it, they were two frozen frames of ~150 ms as the mission began.
static func light_up(main: Node) -> void:
	var l: Node = main.get_node_or_null("/root/XinbaLight") if XinbaContent.on() else null
	if l != null:
		l.begin(main)


## The player's machine (Tuning.gd): its figures are set as it enters `level`, before its _ready.
static func pilot(level: Node) -> PilotMech:
	var flight := _node("FrameStats")
	if flight == null or not flight.flies(level):
		return PilotMech.new()
	var p: PilotMech = load(DIR + "performance/Tuning.gd").new()
	p.tree_entered.connect(flight.begin.bind(p, level), CONNECT_ONE_SHOT)
	return p


static func weapons() -> Weapons:
	var h := host()
	if h == null:
		return Weapons.new()
	var w: Weapons = load(DIR + "research/PodKeys.gd").new()
	w.xb_pilot = h
	return w


static func swarm() -> Swarm:
	return Swarm.new() if host() == null else load(DIR + "research/Xb_swarm.gd").new()


static func fort(main, at: Vector3, yaw: float) -> FortClass:
	return FortClass.new(main, at, yaw) if host() == null else load(DIR + "research/Xb_fort_class.gd").new(main, at, yaw)


static func heavy_laser(main, at: Vector3, yaw: float) -> HeavyLaser:
	return HeavyLaser.new(main, at, yaw) if host() == null else load(DIR + "research/Xb_heavy_laser.gd").new(main, at, yaw)


static func lasers() -> LaserNet:
	return LaserNet.new() if _node("FrameStats") == null else load(DIR + "performance/PlayerLaser.gd").new()


static func shield(main: Node) -> ShieldBlock:
	return ShieldBlock.new(main) if _node("FrameStats") == null else load(DIR + "performance/Shield.gd").new(main)


static func chaff() -> Chaff:
	return Chaff.new() if host() == null else load(DIR + "research/TacEffects.gd").Cover.new()


static func resupply() -> Resupply:
	return Resupply.new() if host() == null else load(DIR + "research/TacEffects.gd").Delivery.new()


static func sidearm() -> Node:
	return load("res://scripts/sidearm.gd").new() if host() == null else load(DIR + "research/CAWS.gd").new()


static func aux_pylons() -> AuxPylons:
	return AuxPylons.new() if host() == null else load(DIR + "research/P3Aux.gd").new()
