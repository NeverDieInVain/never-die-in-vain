extends Node3D
## A base room in 3D, one at a time (2026-10-24, the Developer: "the mission briefing room, hall of heroes - those will be
## the same style, just updated assets to your new method, keep them looking the same"). The rooms are Blender builds on
## the room kit (tools/blender/roomkit.py: briefing.py, hall.py -> assets/lounge/<room>/<room>.glb); this one viewer
## shows any of them with the game's camera (orthographic, 38 degrees down, from the south), its lights, the pilot (the
## game's 3D chibi at the rooms' human scale), the door, the seats (sat ON: Chibi.seat_drop(), measured seat heights)
## and the room's own extras (the Hall of Heroes' wall of names is the lounge's own HallWall, drawn into the wall).
##
## Keys: WASD walk, Shift run, F sit (the nearest seat) / get up, N the time of day (RoomLight: day / evening / night), Esc quit.
## The south door opens as you near it. --light=day|evening|night picks the time of day to start with.
## Flags (after --): --room=home_bedroom|home_living|lobby|briefing|hall|office|classroom|washroom|hangar (default briefing), --demo (walk in, sit, get up, leave, then quit).
## Coordinates: Blender (x, y, z) -> Godot (x, z, -y); the room's floor is x in -W/2..W/2, z in -D/2..D/2, the door south.
##
## STAGE mode (the single-player intro, scripts/intro.gd): set room_id (a rooms() key, or a lounge room file under
## assets/lounge/rooms/: json_room) and stage = true before adding it. Then no flags are read and nothing plays by itself:
## the intro places its cast (add_npc), walks them (walk_npc), freezes the pilot (frozen), sets the objective line, plays
## talks (play_talk -> talk_done) and asks where the pilot is (near, near_door, used).

const SCALE := 1.45
const WALK := 1.6
const RUN := 2.8
const GROW := 0.14
const CHAIRS := [[-1.65, -0.15], [-0.55, -0.15], [0.55, -0.15], [1.65, -0.15], [-1.65, -1.5], [-0.55, -1.5], [0.55, -1.5], [1.65, -1.5]]  # (Blender x, y)

## Each room: its glb, size, door, light, seats {x, z, h, face, name} (the hips' place, the seat's height), blocks
## (x0, x1, z0, z1: the props' footprints), and where the demo walks.
static func rooms() -> Dictionary:
	var brief_seats := []
	var brief_blocks := []
	for c in CHAIRS:  # the chair's seat is a little west of its middle (the writing tablet on its east arm)
		brief_seats.append({"x": c[0] - 0.07, "z": -c[1] - 0.03, "h": 0.42, "face": 0.0, "name": "in a briefing chair"})
		brief_blocks.append([c[0] - 0.32, c[0] + 0.32, -c[1] - 0.3, -c[1] + 0.34])
	var class_seats := []
	var class_blocks := []
	for d in [[-1.75, 0.75], [1.75, 0.75], [-1.75, -0.95], [1.75, -0.95]]:  # (Blender x, y): two chairs behind each double desk
		class_blocks.append([d[0] - 0.72, d[0] + 0.72, -d[1] - 0.32, -d[1] + 0.32])
		class_blocks.append([d[0] - 0.62, d[0] + 0.62, -d[1] + 0.33, -d[1] + 0.8])
		for dx in [-0.35, 0.35]:
			class_seats.append({"x": d[0] + dx, "z": -d[1] + 0.58, "h": 0.47, "face": 0.0, "name": "at a desk"})
	for c in [[-1, 0.95], [-1, -0.75], [1, 0.95], [1, -0.75]]:  # the computer workstations' stools, facing their screens
		class_seats.append({"x": c[0] * 3.2, "z": -c[1] + 0.05, "h": 0.46, "face": c[0] * 1.31, "name": "at a computer"})
		class_blocks.append([-4.5 if c[0] < 0 else 3.45, -3.45 if c[0] < 0 else 4.5, -c[1] - 0.45, -c[1] + 0.45])
	return {
		"classroom": {"name": "THE CLASSROOM", "glb": "res://assets/lounge/classroom/classroom.glb", "W": 9.0, "D": 7.0, "H": 3.2,
			"door_w": 1.2, "double": false, "cam": 7.8, "target": Vector3(0, 1.25, 0.1),
			"sconces": [Vector3(-4.25, 2.2, -2.8), Vector3(4.25, 2.2, -2.8), Vector3(-2.75, 1.9, -3.2), Vector3(2.75, 1.9, -3.2)],
			"lights": [[Vector3(0, 1.9, -2.9), Color(0.45, 0.6, 1.0), 0.6, 5.0]],
			"seats": class_seats,
			"blocks": class_blocks + [[-3.65, -2.95, -3.1, -2.35], [2.5, 3.4, -2.5, -1.7], [-4.3, -3.6, 1.6, 2.3], [3.6, 4.3, 1.6, 2.3], [3.65, 4.35, -2.8, -2.1]],
			"demo_seat": 1},
		"washroom": {"name": "THE WASHROOM", "glb": "res://assets/lounge/washroom/washroom.glb", "W": 8.0, "D": 6.0, "H": 3.2,
			"door_w": 1.2, "double": false, "cam": 7.2, "target": Vector3(0, 1.25, 0.05), "sconce_e": 1.1,
			"sconces": [Vector3(-3.75, 2.2, -2.3), Vector3(3.75, 2.2, -2.3)],
			"lights": [[Vector3(0, 2.6, 0.0), Color(0.9, 0.93, 1.0), 0.7, 6.0]],
			"seats": [{"x": 0.75, "z": 0.375, "h": 0.44, "face": PI, "name": "on the bench"}, {"x": 1.4, "z": 0.375, "h": 0.44, "face": PI, "name": "on the bench"},
				{"x": 2.05, "z": 0.375, "h": 0.44, "face": PI, "name": "on the bench"}],
			"blocks": [[-3.8, -0.1, -3.0, -1.95], [0.6, 3.7, -3.0, -1.4], [-4.0, -3.42, -1.32, 0.72], [3.45, 4.0, -1.0, 1.0],
				[0.33, 2.47, 0.03, 0.67], [-3.9, -3.3, 1.3, 1.9], [3.3, 3.9, 1.3, 1.9]],
			"demo_seat": 1},
		"office": {"name": "THE C.O.'S OFFICE", "glb": "res://assets/lounge/office/office.glb", "W": 8.0, "D": 6.5, "H": 3.2,
			"door_w": 1.2, "double": false, "cam": 7.6, "target": Vector3(0, 1.25, 0.05),
			"sconces": [Vector3(-3.75, 2.2, -2.55), Vector3(3.75, 2.2, -2.55)],
			"lights": [[Vector3(0, 1.7, -2.6), Color(0.75, 0.55, 0.85), 1.0, 4.5], [Vector3(3.1, 1.6, -1.0), Color(0.45, 0.6, 1.0), 0.35, 2.0]],
			"views": [["window_view", "office"]],
			"seats": [{"x": 0.0, "z": -2.19, "h": 0.52, "face": PI, "name": "at the C.O.'s desk"},
				{"x": 3.5, "z": 1.2, "h": 0.36, "face": PI / 2, "name": "on the sofa", "legs_out": true}, {"x": 3.5, "z": 0.5, "h": 0.36, "face": PI / 2, "name": "on the sofa", "legs_out": true}],
			"blocks": [[-1.2, 1.2, -1.54, -0.46], [-0.35, 0.35, -2.5, -1.85], [-2.7, -2.0, -3.25, -2.3], [2.0, 2.7, -3.25, -2.3], [-3.7, -3.0, -3.25, -2.45],
				[3.1, 3.8, -2.4, -1.6], [-4.0, -3.35, -1.85, -0.85], [-4.0, -3.55, -0.25, 0.95], [2.9, 4.0, -1.7, -0.4], [3.05, 4.0, 0.0, 1.7], [1.9, 2.85, 0.3, 1.4]],
			"demo_seat": 1},
		"hangar": {"name": "THE HANGAR", "glb": "res://assets/lounge/hangar/hangar.glb", "W": 16.0, "D": 12.0, "H": 6.5,
			"door_w": 3.0, "double": false, "cam": 14.6, "target": Vector3(0, 3.1, 0.3), "sconce_e": 3.0,
			"sconces": [Vector3(-7.75, 2.2, -5.3), Vector3(7.75, 2.2, -5.3)],
			"lights": [[Vector3(0, 3.0, -6.5), Color(0.85, 0.6, 0.75), 3.0, 12.0], [Vector3(2.9, 1.4, -0.3), Color(0.45, 0.6, 1.0), 0.8, 2.5],
				[Vector3(-6.8, 2.7, -5.4), Color(1.0, 0.75, 0.45), 2.0, 6.0], [Vector3(6.8, 2.7, -5.4), Color(1.0, 0.75, 0.45), 2.0, 6.0],
				[Vector3(-1.85, 1.2, 5.6), Color(1.0, 0.85, 0.6), 0.6, 2.0], [Vector3(1.85, 1.2, 5.6), Color(1.0, 0.85, 0.6), 0.6, 2.0],
				[Vector3(-3.4, 3.2, -2.9), Color(1.0, 0.7, 0.35), 1.6, 4.5], [Vector3(3.4, 3.2, -2.9), Color(1.0, 0.7, 0.35), 1.6, 4.5]],
			"tsf": {"at": Vector3(0, 0, -2.4), "h": 6.8, "yaw": PI},
			"views": [["view", "hangar"]],
			"seats": [],
			"blocks": [[-4.5, -2.4, -4.95, -2.1], [2.4, 4.5, -4.95, -2.1], [-1.7, 1.7, -3.3, -1.5], [-8.0, -6.9, -4.6, 1.6], [6.9, 8.0, -4.9, 1.4],
				[-5.1, -4.1, -6.0, -4.9], [4.2, 5.2, -6.0, -4.9], [-8.0, -6.8, 1.3, 3.9], [3.8, 6.0, 3.75, 4.5], [2.4, 3.4, -0.4, 0.25],
				[-2.1, -1.6, 5.4, 5.9], [1.6, 2.1, 5.4, 5.9], [-7.2, -6.6, 4.0, 4.6], [6.6, 7.2, 4.0, 4.6]],
			"demo_spot": Vector3(2.9, 0, 0.6)},
		"home_bedroom": {"name": "HOME: MY ROOM", "glb": "res://assets/lounge/home_bedroom/home_bedroom.glb", "W": 5.0, "D": 4.5, "H": 2.6,
			"door_w": 0.9, "double": false, "cam": 5.6, "target": Vector3(0, 1.0, -0.05), "light": "day", "outfit": "civvies_me", "sconces": [],
			"lights": [[Vector3(0.35, 1.5, -1.65), Color(1.0, 0.86, 0.66), 1.4, 3.5], [Vector3(0.6, 1.1, -1.85), Color(1.0, 0.8, 0.55), 0.5, 1.5]],
			"seats": [{"x": -1.5, "z": -1.0, "h": 0.42, "face": -PI / 2, "name": "on the bed"}, {"x": 0.35, "z": -1.55, "h": 0.45, "face": 0.0, "name": "at the desk"}],
			"uses": [{"at": Vector3(1.75, 0, 0.6), "label": "the mirror", "kind": "mirror"}], "lie": {"x": -1.95, "z": -1.3, "h": 0.44, "face": PI},
			"blocks": [[-2.5, -1.4, -2.25, -0.2], [-0.25, 0.95, -2.25, -1.6], [1.35, 2.4, -2.25, -1.75], [1.85, 2.4, 0.0, 0.75]],
			"demo_seat": 0},
		"home_living": {"name": "HOME: DOWNSTAIRS", "glb": "res://assets/lounge/home_living/home_living.glb", "W": 8.0, "D": 6.0, "H": 2.6,
			"door_w": 1.0, "double": false, "cam": 7.2, "target": Vector3(0, 1.0, -0.05), "light": "day", "outfit": "civvies_me", "sconces": [],
			"lights": [[Vector3(-2.2, 2.3, -2.3), Color(1.0, 0.88, 0.7), 1.2, 4.0], [Vector3(-1.6, 2.4, -0.25), Color(1.0, 0.85, 0.65), 1.4, 4.0]],
			"seats": [{"x": -1.9, "z": 0.2, "h": 0.32, "face": 0.0, "name": "at the table"}, {"x": -1.3, "z": 0.2, "h": 0.32, "face": 0.0, "name": "at the table"},
				{"x": 1.8, "z": 0.4, "h": 0.4, "face": PI, "name": "on the sofa"}],
			"npcs": [{"look": {"body": "female", "hair_style": 1, "hair": "#3b2a22", "skin": 1, "eyes": "#3a2a22", "outfit": "civvies_mum"}, "at": Vector3(-2.0, 0, -2.25), "face": 0.0, "using": true},
				{"look": {"body": "male", "hair_style": 0, "hair": "#1c1a24", "skin": 1, "eyes": "#3a2a22", "outfit": "civvies_dad"}, "at": Vector3(-1.9, 0, -0.75), "face": PI, "seat_h": 0.32},
				{"look": {"body": "female", "hair_style": 3, "hair": "#1c1a24", "skin": 1, "eyes": "#3a2a22", "outfit": "civvies_kid"}, "at": Vector3(-1.3, 0, -0.75), "face": PI, "seat_h": 0.32, "scale": 0.82}],
			"blocks": [[-3.7, -0.7, -3.0, -2.3], [-2.4, -0.8, -0.85, 0.35], [1.0, 2.6, -0.95, -0.15], [1.25, 2.35, -1.8, -1.3], [3.0, 4.0, -3.0, -0.4],
				[-1.5, -1.1, 1.9, 2.8], [-3.9, -3.3, 1.9, 2.5]],
			"demo_seat": 0, "scene": "res://data/intro/home_breakfast.json", "scene_seat": 0},
		"lobby": {"name": "THE LOBBY", "glb": "res://assets/lounge/lobby/lobby.glb", "W": 15.0, "D": 11.0, "H": 3.6,
			"door_w": 3.0, "double": false, "cam": 11.2, "target": Vector3(0, 1.4, -0.2),
			"sconces": [Vector3(-7.25, 2.2, -4.8), Vector3(7.25, 2.2, -4.8), Vector3(-1.45, 2.2, -4.8), Vector3(1.45, 2.2, -4.8)],
			"lights": [[Vector3(5.7, 1.3, -3.9), Color(0.7, 1.0, 0.75), 1.4, 3.0], [Vector3(3.8, 1.2, -4.3), Color(0.45, 0.6, 1.0), 0.8, 2.5],
				[Vector3(-6.2, 1.0, 1.5), Color(0.45, 0.6, 1.0), 0.5, 2.0], [Vector3(6.2, 1.2, 1.2), Color(1.0, 0.7, 0.35), 0.9, 2.5],
				[Vector3(-6.9, 2.0, -1.1), Color(1.0, 0.75, 0.4), 1.6, 3.5], [Vector3(6.9, 2.0, -1.1), Color(1.0, 0.75, 0.4), 1.6, 3.5],
				[Vector3(0, 2.6, -0.6), Color(1.0, 0.85, 0.65), 0.9, 6.0]],
			"doors": [{"at": Vector3(0, 0, -5.4), "leaves": [["door_N_L", "x", -1.0], ["door_N_R", "x", 1.0]]},
				{"at": Vector3(-7.4, 0, -1.1), "leaves": [["door_W", "z", 1.6]]}, {"at": Vector3(7.4, 0, -1.1), "leaves": [["door_E", "z", 1.6]]}],
			"seats": [{"x": -0.5, "z": -2.13, "h": 0.46, "face": PI, "name": "at the mess table"}, {"x": 0.5, "z": -2.13, "h": 0.46, "face": PI, "name": "at the mess table"},
				{"x": -0.5, "z": 0.93, "h": 0.46, "face": 0.0, "name": "at the mess table"}, {"x": 0.5, "z": 0.93, "h": 0.46, "face": 0.0, "name": "at the mess table"},
				{"x": -1.58, "z": -1.18, "h": 0.46, "face": -PI / 2, "name": "at the mess table"}, {"x": -1.58, "z": -0.02, "h": 0.46, "face": -PI / 2, "name": "at the mess table"},
				{"x": 1.58, "z": -1.18, "h": 0.46, "face": PI / 2, "name": "at the mess table"}, {"x": 1.58, "z": -0.02, "h": 0.46, "face": PI / 2, "name": "at the mess table"},
				{"x": -4.6, "z": 1.0, "h": 0.39, "face": PI / 2, "name": "on the sofa", "legs_out": true}, {"x": -4.6, "z": 1.6, "h": 0.39, "face": PI / 2, "name": "on the sofa", "legs_out": true},
				{"x": -4.6, "z": 2.2, "h": 0.39, "face": PI / 2, "name": "on the sofa", "legs_out": true}],
			"blocks": [[-1.1, 1.1, -1.7, 0.5], [-0.95, 0.95, -2.4, -1.75], [-0.95, 0.95, 0.55, 1.2], [-1.85, -1.15, -1.5, 0.3], [1.15, 1.85, -1.5, 0.3],
				[-7.2, -6.5, -5.5, -4.3], [-5.2, -3.8, -4.75, -4.2], [-2.25, -1.65, -4.85, -4.25], [1.65, 2.25, -4.85, -4.25], [2.7, 4.9, -5.5, -4.0],
				[5.4, 6.4, -5.5, -3.9], [-5.05, -4.15, 0.6, 2.6], [-5.85, -5.25, 1.1, 2.1], [-6.0, -5.1, 2.3, 3.2], [-7.15, -6.1, 1.0, 2.2],
				[3.35, 5.85, 1.3, 2.7], [6.15, 7.05, 0.6, 1.5], [-2.1, -1.6, 4.9, 5.4], [1.6, 2.1, 4.9, 5.4], [-7.3, -6.7, 3.6, 4.2],
				[6.75, 7.35, -3.05, -2.45], [-7.3, -6.7, -3.1, -2.5]],
			"demo_seat": 3},
		"briefing": {"name": "THE BRIEFING ROOM", "glb": "res://assets/lounge/briefing/briefing.glb", "W": 9.0, "D": 7.0, "H": 3.2,
			"door_w": 1.2, "double": false, "cam": 7.8, "target": Vector3(0, 1.25, 0.1),
			"sconces": [Vector3(-4.25, 2.2, -2.8), Vector3(4.25, 2.2, -2.8)],
			"lights": [[Vector3(0, 1.9, -2.9), Color(0.45, 0.6, 1.0), 1.3, 5.0]],
			"seats": brief_seats,
			"blocks": brief_blocks + [[-3.95, -3.25, -3.5, -2.4], [2.6, 3.5, -2.9, -2.0], [-4.3, -3.6, 1.8, 2.5], [3.6, 4.3, 1.8, 2.5], [3.65, 4.35, -2.0, -1.3]],
			"demo_seat": 2},
		"hall": {"name": "THE HALL OF HEROES", "glb": "res://assets/lounge/hall/hall.glb", "W": 9.0, "D": 5.5, "H": 3.6,
			"door_w": 1.8, "double": true, "cam": 7.2, "target": Vector3(0, 1.45, 0.0),
			"sconces": [Vector3(-4.25, 2.2, -2.05), Vector3(4.25, 2.2, -2.05)],
			"lights": [[Vector3(-0.5, 0.95, -2.37), Color(1.0, 0.68, 0.32), 0.9, 2.2, true], [Vector3(0.58, 0.95, -2.37), Color(1.0, 0.68, 0.32), 0.9, 2.2, true],
				[Vector3(-3.7, 0.4, 1.2), Color(1.0, 0.8, 0.5), 0.8, 2.0], [Vector3(3.7, 0.4, 1.2), Color(1.0, 0.8, 0.5), 0.8, 2.0],
				[Vector3(-0.96, 1.2, 2.9), Color(1.0, 0.8, 0.5), 0.6, 1.6], [Vector3(0.96, 1.2, 2.9), Color(1.0, 0.8, 0.5), 0.6, 1.6]],
			"spots": [-2.0, -0.7, 0.7, 2.0],
			"seats": [{"x": -0.6, "z": 0.03, "h": 0.39, "face": 0.0, "name": "on the bench"}, {"x": 0.0, "z": 0.03, "h": 0.39, "face": 0.0, "name": "on the bench"},
				{"x": 0.6, "z": 0.03, "h": 0.39, "face": 0.0, "name": "on the bench"}],
			"blocks": [[-1.6, 1.6, -2.75, -2.05], [-2.75, -1.75, -2.75, -2.05], [1.75, 2.75, -2.75, -2.05], [-3.75, -3.05, -2.75, -1.95],
				[3.05, 3.75, -2.75, -1.95], [-1.0, 1.0, -0.25, 0.2], [-3.95, -3.45, 0.95, 1.45], [3.45, 3.95, 0.95, 1.45]],
			"names_wall": true, "demo_seat": 1},
	}

var R: Dictionary
var room_id := ""  # STAGE mode: the room to build (set before _ready)
var stage := false
var stage_light := ""
var stage_look := {}  # the pilot's look (the intro's: the mirror's choices)
var stage_spawn := Vector3.INF  # where the pilot stands at the start (else just inside the south door)
var stage_face := 0.0
var frozen := false  # the pilot can't move (a cutscene)
var objective := ""  # the HUD's line in stage mode
var cast := {}  # id -> Chibi (add_npc)
var _walks := {}  # id -> {path: [Vector3], speed, face}
var used := ""  # the last use's id (E on a use: the intro waits for it)
signal talk_done
signal use_pressed(id: String)
var room: Node3D
var me: Chibi
var cam: Camera3D
var hud: Label
var leaves := []  # [node, closed x, slide]
var _doors := []  # a room's other doors (R["doors"]): {at, k, leaves: [[node, axis, closed, slide]]}
var door := 0.0
var seat := {}
var _stand_at := Vector3.ZERO
var _flicker: Array[OmniLight3D] = []
var light := "evening"  # the time of day (RoomLight)
var _env: Environment
var _top: DirectionalLight3D
var _top_e := 0.5
var _lamps := []  # [light, its own energy]: sconces, lamps (low by day)
var _fills := []  # [light, its own energy]: screens, candles, lanterns
var _fill_k := 1.0
var demo := false
var _t := 0.0
var _steps: Array = []
var _target := Vector3.INF


func _ready() -> void:
	var id := "briefing"
	if stage:
		id = room_id
	else:
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--room="):
				id = a.substr(7)
		demo = "--demo" in OS.get_cmdline_user_args()
	R = rooms()[id] if rooms().has(id) else json_room(id)
	if R.is_empty():
		R = rooms()["briefing"]
	get_viewport().msaa_3d = Viewport.MSAA_4X
	_lights()
	room = (load(R["glb"]) as PackedScene).instantiate()
	add_child(room)
	RoomsWorld.crisp(room)  # (hard cut-out decals, crisp textures: as the lounge's rooms)
	for nm in (["door_L", "door_R"] if R["double"] else ["door_leaf"]):
		var n := room.find_child(nm, true, false) as Node3D
		if n != null:
			var slide: float = (R["door_w"] / 2.0 if R["double"] else R["door_w"] * 0.93) * (1.0 if nm == "door_R" else -1.0)
			leaves.append([n, n.position.x, slide])
	for d in R.get("doors", []):  # (the lobby: the briefing door, the side doorways)
		var dd := {"at": d["at"], "k": 0.0, "leaves": []}
		for l in d["leaves"]:
			var n := room.find_child(l[0], true, false) as Node3D
			if n != null:
				dd["leaves"].append([n, l[1], n.position.x if l[1] == "x" else n.position.z, l[2]])
		_doors.append(dd)
	if R.get("names_wall", false):
		_names_wall()
	for f in R.get("furniture", []):  # (a lounge bedroom: the catalogue's default pieces)
		var fid := String(f["item"])
		var fpath := "res://assets/lounge/bedroom/items/%s.glb" % ("shelf" if fid == "shelf2" else fid)
		if ResourceLoader.exists(fpath):
			var fn: Node3D = (load(fpath) as PackedScene).instantiate()
			fn.position = Vector3(float(f["x"]), 0, float(f["z"]))
			fn.rotation.y = deg_to_rad(float(f.get("yaw", 0)))
			room.add_child(fn)
	if R.has("tsf"):
		_tsf(R["tsf"])
	light = stage_light if stage and stage_light != "" else (RoomLight.from_args() if "--light=" in " ".join(OS.get_cmdline_user_args()) else String(R.get("light", "evening")))
	_apply_light()
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.size = LobbyLayout.cam_at(float(R["cam"]), float(R["D"]), float(R["H"]), RoomsWorld.ROOM_TILT)  # (the rooms' steeper camera, framed the same)
	var t := deg_to_rad(RoomsWorld.ROOM_TILT)
	cam.transform = Transform3D(Basis(Vector3.RIGHT, -t), R["target"] + Vector3(0, sin(t), cos(t)) * 25.0)
	cam.far = 70.0
	add_child(cam)
	cam.current = true
	me = Chibi.new()
	add_child(me)
	my_look = Chibi.default_look()
	my_look["outfit"] = String(R.get("outfit", "hardsuit"))
	my_look["rank"] = "PILOT"
	if stage and not stage_look.is_empty():
		my_look.merge(stage_look, true)
	me.setup(my_look)
	me.scale = Vector3.ONE * SCALE
	_outline(me)
	for npc in ([] if stage else R.get("npcs", [])):  # (people placed in the room: the family at home; the intro places its own)
		var c := Chibi.new()
		add_child(c)
		var lk := Chibi.default_look()
		lk.merge(npc["look"], true)
		c.setup(lk)
		c.scale = Vector3.ONE * SCALE * float(npc.get("scale", 1.0))
		_outline(c)
		c.position = npc["at"]
		c.rotation.y = float(npc.get("face", 0.0))
		if npc.has("seat_h"):
			c.sitting = true
			c.position.y = float(npc["seat_h"]) - c.seat_drop() * SCALE * float(npc.get("scale", 1.0))
		c.using = bool(npc.get("using", false))
	var Dh: float = R["D"] / 2.0
	me.position = Vector3(0, 0, Dh + 1.0) if demo else Vector3(0, 0, Dh - 0.9)
	me.rotation.y = 0.0
	if stage and stage_spawn != Vector3.INF:
		me.position = stage_spawn
		me.rotation.y = stage_face
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Label.new()
	hud.position = Vector2(14, 10)
	hud.add_theme_font_size_override("font_size", 16)
	hud.add_theme_color_override("font_outline_color", Color.BLACK)
	hud.add_theme_constant_override("outline_size", 5)
	layer.add_child(hud)
	if stage:
		pass  # (the intro drives it)
	elif R.has("scene"):  # (a story scene's talk: sit the pilot at their place, then the dialogue)
		_steps.append([0.6, func():
			var st: Dictionary = R["seats"][int(R.get("scene_seat", 0))]
			_stand_at = Vector3(st["x"], 0, st["z"] + 0.6)
			_sit(st)])
		_steps.append([1.6, func(): _start_scene(String(R["scene"]))])
	elif demo:
		_demo_steps()


func _lights() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.012, 0.016, 0.03)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.42, 0.47, 0.62)
	e.ambient_light_energy = 0.55
	e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	e.ssao_enabled = true
	e.ssao_radius = 0.6
	e.ssao_intensity = 1.4
	env.environment = e
	add_child(env)
	_env = e
	var top := DirectionalLight3D.new()
	top.rotation_degrees = Vector3(-75, 15, 0)
	top.light_energy = 0.5 if R["H"] < 3.4 else 0.32  # (the hall: dimmer, the candles and lamps carry it)
	_top = top
	_top_e = top.light_energy
	top.light_color = Color(0.82, 0.88, 1.0)
	top.shadow_enabled = true
	top.directional_shadow_max_distance = 25.0
	add_child(top)
	for s in R["sconces"]:
		var sc := _omni(s, Color(1.0, 0.62, 0.3), R.get("sconce_e", 2.2), 5.0, true)
		_lamps.append([sc, sc.light_energy])
	for l in R.get("lights", []):
		var o := _omni(l[0], l[1], l[2], l[3], false)
		if l.size() > 4 and l[4]:
			_flicker.append(o)
		else:
			_fills.append([o, o.light_energy])
	for x in R.get("spots", []):  # the little lamps over the wall of names, pooling down it
		var sp := SpotLight3D.new()
		sp.position = Vector3(x, 2.55, -R["D"] / 2.0 + 0.35)
		sp.rotation_degrees = Vector3(-70, 0, 0)
		sp.light_color = Color(1.0, 0.78, 0.5)
		sp.light_energy = 2.2
		sp.spot_range = 2.6
		sp.spot_angle = 32.0
		add_child(sp)
		_lamps.append([sp, sp.light_energy])


## The time of day: the lights (RoomLight) and the views out (a window, the hangar door).
func _apply_light() -> void:
	RoomLight.apply(light, _env, _top, _top_e, _lamps, _fills)
	_fill_k = float(RoomLight.P[light]["fill_k"])
	for v in R.get("views", []):
		RoomLight.swap_view(room, v[0], v[1], light)


func _omni(at: Vector3, col: Color, e: float, r: float, shadow: bool) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = at
	l.light_color = col
	l.light_energy = e
	l.omni_range = r
	l.omni_attenuation = 1.2
	l.shadow_enabled = shadow
	add_child(l)
	return l


# ---------------------------------------------------------------- the Hall of Heroes' wall of names
## The lounge's own HallWall (scripts/hall_wall.gd: the plaques, the names fitted to them, the pages), drawn into a
## SubViewport the size of its bare-wall patch, whose texture goes on the room's plaque_field.
class _HallHost:
	var area := "hall"


var _hall_host := _HallHost.new()


func _names_wall() -> void:
	var field := room.find_child("plaque_field", true, false) as MeshInstance3D
	if field == null:
		return
	var vp := SubViewport.new()
	vp.size = Vector2i(870, 228)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var hw := HallWall.new(_hall_host)
	hw.position = -HallWall.PATCH_AT
	vp.add_child(hw)
	hw.refresh()
	var m := StandardMaterial3D.new()
	m.albedo_texture = vp.get_texture()
	m.roughness = 0.8
	field.material_override = m


# ---------------------------------------------------------------- the hangar's TSF
## Your TSF in the bay: the game's own MechModel (its default style and colours), scaled to t["h"] metres tall: deliberately
## not to scale (the Developer: "mech visible but not truly to scale"; GPT's review: ~7.2 m reads huge beside a 1.57 m
## pilot and still fits the gantry and the hangar door behind it).
func _tsf(t: Dictionary) -> void:
	var mech := MechModel.new()
	var holder := Node3D.new()
	holder.position = t["at"]
	holder.rotation.y = float(t.get("yaw", 0.0))  # (MechModel faces -Z: turned to face the room)
	add_child(holder)
	holder.add_child(mech)
	var top := 0.0
	for n in mech.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh != null and mi.is_visible_in_tree():
			var bb: AABB = mi.global_transform * mi.mesh.get_aabb()
			top = maxf(top, bb.end.y - holder.global_position.y)
	if top > 0.1:
		holder.scale = Vector3.ONE * (float(t["h"]) / top)


# ---------------------------------------------------------------- walking, the door, the seats
func _free(x: float, z: float) -> bool:
	var X: float = R["W"] / 2.0 - 0.22
	var Z: float = R["D"] / 2.0
	if absf(x) > X or z < -Z + 0.22:
		return false
	if z > Z - 0.2 and (R.get("json", false) or absf(x) > R["door_w"] / 2.0 - 0.15 or door < 0.8):
		return false
	for b in R["blocks"]:
		if x > b[0] - GROW and x < b[1] + GROW and z > b[2] - GROW and z < b[3] + GROW:
			return false
	return true


func _seat_near(reach := 0.95) -> Dictionary:
	var best := {}
	var bd := reach
	for s in R["seats"]:
		var d := Vector2(me.position.x - s["x"], me.position.z - s["z"]).length()
		if d < bd:
			best = s
			bd = d
	return best


func _sit(s: Dictionary) -> void:
	_stand_at = Vector3(me.position.x, 0, me.position.z)
	seat = s
	me.sitting = true
	var lift: float = s["h"] - me.seat_drop() * SCALE
	me.dangle = lift > 0.03
	me.legs_out = bool(s.get("legs_out", false))
	me.rotation.y = s["face"]
	create_tween().tween_property(me, "position", Vector3(s["x"], lift, s["z"]), 0.3)


func _stand() -> void:
	seat = {}
	me.sitting = false
	me.dangle = false
	me.legs_out = false
	create_tween().tween_property(me, "position", _stand_at, 0.3)


func _process(dt: float) -> void:
	_t += dt
	if _t > 1.5 and _shot_path() != "":  # --shot=<png>: the room settled, one screenshot, quit (the time-of-day sheets)
		get_viewport().get_texture().get_image().save_png(_shot_path())
		get_tree().quit()
		set_process(false)
		return
	while not _steps.is_empty() and _t >= float(_steps[0][0]):
		(_steps.pop_front()[1] as Callable).call()
	for i in _flicker.size():  # the candles
		_flicker[i].light_energy = (0.9 + sin(_t * 9.0 + i * 2.1) * 0.08 + sin(_t * 23.0 + i) * 0.05) * _fill_k
	var dir := Vector3.ZERO
	var speed := WALK
	if demo and _target != Vector3.INF:
		var d := _target - me.position
		d.y = 0
		if d.length() > 0.05:
			dir = d.normalized()
		else:
			_target = Vector3.INF
	elif not demo and seat.is_empty() and _talk == null and not frozen and _mirror == null:
		if Input.is_key_pressed(KEY_W): dir.z -= 1
		if Input.is_key_pressed(KEY_S): dir.z += 1
		if Input.is_key_pressed(KEY_A): dir.x -= 1
		if Input.is_key_pressed(KEY_D): dir.x += 1
		speed = RUN if Input.is_key_pressed(KEY_SHIFT) else WALK
		dir = dir.normalized()
	if dir != Vector3.ZERO and seat.is_empty():
		var step := dir * speed * dt
		var np := me.position
		if demo or _free(np.x + step.x, np.z):
			np.x += step.x
		if demo or _free(np.x, np.z + step.z):
			np.z += step.z
		me.position = np
		me.rotation.y = atan2(-dir.x, -dir.z)
		me.move = lerpf(me.move, speed / RUN, minf(dt * 8.0, 1.0))
	else:
		me.move = lerpf(me.move, 0.0, minf(dt * 8.0, 1.0))
	_tick_walks(dt)
	var near_door := me.position.distance_to(Vector3(0, 0, R["D"] / 2.0)) < 1.7
	door = move_toward(door, 1.0 if near_door else 0.0, dt * 1.6)
	var k := smoothstep(0.0, 1.0, door)
	for lf in leaves:
		(lf[0] as Node3D).position.x = lf[1] + lf[2] * k
	for d in _doors:
		var someone := me.position.distance_to(d["at"]) < 1.8
		for id in cast:
			someone = someone or (cast[id] as Node3D).position.distance_to(d["at"]) < 1.8
		d["k"] = move_toward(d["k"], 1.0 if someone else 0.0, dt * 1.6)
		var dk := smoothstep(0.0, 1.0, d["k"])
		for l in d["leaves"]:
			var n: Node3D = l[0]
			if l[1] == "x":
				n.position.x = l[2] + l[3] * dk
			else:
				n.position.z = l[2] + l[3] * dk
	var s: String = R["name"] + "  -  WASD walk, Shift run, F sit / get up, N light: " + RoomLight.NAMES[light] + ", Esc quit"
	if not seat.is_empty():
		s += "\n[F] get up"
	else:
		var st := _seat_near()
		if not st.is_empty():
			s += "\n[F] sit " + String(st["name"])
		var u := _use_near()
		if not u.is_empty():
			s += "\n[E] " + String(u["label"])
	if stage:
		s = objective
		if objective != "" and _talk == null and not frozen:
			var u2 := _use_near()
			if not u2.is_empty() and seat.is_empty():
				s += "\n[E] " + String(u2["label"])
			elif seat.is_empty() and not _seat_near().is_empty() and R.get("free_seats", true):
				s += "\n[F] sit " + String(_seat_near()["name"])
			elif not seat.is_empty():
				s += "\n[F] get up"
	hud.text = "" if demo else s


func _unhandled_input(ev: InputEvent) -> void:
	if demo or not (ev is InputEventKey) or not ev.pressed or ev.echo:
		return
	if stage and (_talk != null or frozen) and ev.keycode != KEY_ESCAPE:
		return
	match ev.keycode:
		KEY_ESCAPE:
			if stage:
				use_pressed.emit("__esc")
			else:
				get_tree().quit()
		KEY_N:
			light = RoomLight.next(light)
			_apply_light()
		KEY_E:
			var u := _use_near()
			if not u.is_empty() and seat.is_empty() and _mirror == null:
				if u["kind"] == "mirror":
					_open_mirror()
				elif stage:
					used = String(u.get("id", u["label"]))
					use_pressed.emit(used)
		KEY_F:
			if not seat.is_empty():
				_stand()
			else:
				var st := _seat_near()
				if not st.is_empty():
					_sit(st)


func _demo_steps() -> void:
	var Dh: float = R["D"] / 2.0
	var at := func(t: float, f: Callable): _steps.append([t, f])
	at.call(0.4, func(): _target = Vector3(0.0, 0, Dh - 1.3))
	if R["seats"].is_empty():  # (no seats: walk up to a spot, look about, leave)
		var sp: Vector3 = R["demo_spot"]
		at.call(2.6, func(): _target = sp)
		at.call(7.5, func(): _target = Vector3(0.0, 0, Dh - 1.0))
		at.call(10.5, func(): _target = Vector3(0.0, 0, Dh + 1.2))
		at.call(13.0, func(): get_tree().quit())
		return
	var st: Dictionary = R["seats"][R["demo_seat"]]
	at.call(2.2, func(): _target = Vector3(st["x"], 0, st["z"] + 0.55))
	at.call(4.0, func(): _sit(st))
	at.call(8.0, func(): _stand())
	at.call(8.6, func(): _target = Vector3(0.0, 0, Dh - 1.0))
	at.call(10.0, func(): _target = Vector3(0.0, 0, Dh + 1.2))
	at.call(12.5, func(): get_tree().quit())


func _shot_path() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			return a.substr(7)
	return ""


func _outline(c: Node3D) -> void:
	var ol := ShaderMaterial.new()
	ol.shader = preload("res://shaders/chibi_outline3d.gdshader")
	for n in c.find_children("*", "MeshInstance3D", true, false):
		if not ((n as MeshInstance3D).material_override is ShaderMaterial):
			(n as MeshInstance3D).material_overlay = ol


# ---------------------------------------------------------------- uses (R["uses"]: {at, label, kind}); the mirror
var my_look := {}
var _mirror: Control = null


func _use_near() -> Dictionary:
	for u in R.get("uses", []):
		if me.position.distance_to(u["at"]) < 1.0:
			return u
	return {}


## The mirror (the intro's bedroom at home, 2026-10-24: "customises appearance in a mirror"): body, hair, colours, skin
## and clothes, on the pilot as you pick; DONE keeps it.
func _open_mirror() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var p := PanelContainer.new()
	p.position = Vector2(24, 90)
	layer.add_child(p)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	p.add_child(box)
	_mirror = p
	var title := Label.new()
	title.text = "THE MIRROR"
	title.add_theme_font_size_override("font_size", 20)
	box.add_child(title)
	var rows := [["MODEL", "refined", [false, true], ["Classic", "Refined"]], ["MATURE HEAD", "mature", [false, true], ["Off", "On"]],
		["BODY", "body", Chibi.BODIES, Chibi.BODY_NAMES], ["HAIR", "hair_style", null, Chibi.HAIR_STYLES],
		["FACE", "age", Chibi.AGES, Chibi.AGE_NAMES],
		["HAIR COLOUR", "hair", Chibi.HAIR_COLOURS, null], ["EYES", "eyes", Chibi.EYE_COLOURS, null],
		["SKIN", "skin", null, ["1", "2", "3", "4"]], ["CLOTHES", "outfit", ["civvies_me", "casual", "hardsuit"], ["Hoodie", "Base casual", "Flight suit"]]]
	var shows := []  # (every row's label refresh: the hair names follow the body)
	for r in rows:
		var key: String = r[1]
		var vals: Array = r[2] if r[2] != null else range((r[3] as Array).size())
		var names: Array = r[3] if r[3] != null else vals
		var b := Button.new()
		var show := func():
			var i := vals.find(my_look.get(key, vals[0]))
			var nm: Array = Chibi.hair_names(String(my_look.get("body", "female")) == "male", bool(my_look.get("refined", false)), 				bool(my_look.get("mature", false))) if key == "hair_style" else names
			b.text = "%s:  %s" % [r[0], String(nm[maxi(i, 0)])]
		show.call()
		b.pressed.connect(func():
			var i := vals.find(my_look.get(key, vals[0]))
			my_look[key] = vals[(i + 1) % vals.size()]
			me.setup(my_look)
			_outline(me)
			for sh in shows:
				sh.call())
		shows.append(show)
		box.add_child(b)
	var done := Button.new()
	done.text = "DONE"
	done.pressed.connect(func():
		layer.queue_free()
		_mirror = null
		used = "mirror"
		use_pressed.emit("mirror"))
	box.add_child(done)


# ---------------------------------------------------------------- a story scene's talk (StoryDialogue)
var _talk: StoryDialogue = null
var sibling := "mei"  # (the intro: the player's younger sibling, mei / kenji)


func _start_scene(path: String, extra := {}) -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_talk = StoryDialogue.new()
	layer.add_child(_talk)
	var fem := String(my_look.get("body", "female")) == "female"
	var vars := {"sib": sibling, "sibname": "MEI" if sibling == "mei" else "KENJI",
		"onee": "Onee-chan" if fem else "Onii-chan", "onee_ja": "お姉ちゃん" if fem else "お兄ちゃん"}
	vars.merge(extra, true)
	var data: Dictionary = StoryDialogue.load_scene(path) if not path.begins_with("{") else JSON.parse_string(path)
	_talk.start(data, vars)
	_talk.finished.connect(func():
		_talk = null
		layer.queue_free()
		if not stage:
			_stand()
		talk_done.emit())
	if demo:  # (the demo: the talk plays itself, the first choice each time)
		var tm := Timer.new()
		tm.wait_time = 1.4
		tm.autostart = true
		add_child(tm)
		tm.timeout.connect(func():
			if _talk == null:
				tm.queue_free()
				get_tree().quit()
				return
			if _talk._choosing:
				(_talk._choices.get_child(0) as Button).pressed.emit()
			else:
				_talk.advance()
				if _talk != null:
					_talk.advance())


# ---------------------------------------------------------------- STAGE mode (the intro: scripts/intro.gd)
## A talk (data/intro/<scene>.json, or a JSON string of one) with the intro's vars; talk_done when it's over.
func play_talk(path: String, vars := {}) -> void:
	_start_scene(path, vars)


## Someone in the room: a cast id (talked to, walked), a look (Chibi.default_look keys), where, facing, and opts:
## seat_h (sat on something that high), scale, using (hands on a console), lying.
func add_npc(id: String, look: Dictionary, at: Vector3, face := 0.0, opts := {}) -> Chibi:
	if cast.has(id):
		(cast[id] as Node).queue_free()
	var c := Chibi.new()
	add_child(c)
	var lk := Chibi.default_look()
	lk.merge(look, true)
	c.setup(lk)
	var k := float(opts.get("scale", 1.0))
	c.scale = Vector3.ONE * SCALE * k
	_outline(c)
	c.position = at
	c.rotation.y = face
	if opts.has("seat_h"):
		c.sitting = true
		var lift := float(opts["seat_h"]) - c.seat_drop() * SCALE * k
		c.dangle = lift > 0.03
		c.legs_out = bool(opts.get("legs_out", false))
		c.position.y = lift
	c.using = bool(opts.get("using", false))
	cast[id] = c
	return c


func remove_npc(id: String) -> void:
	if cast.has(id):
		(cast[id] as Node).queue_free()
		cast.erase(id)
		_walks.erase(id)


## Walk a cast member (or "me") along points (Vector3, y ignored) at speed m/s; at the end, face `face` (NAN: as it walked).
## Through the props: the path's the intro's to lay clear of them. A seated one stands first.
func walk_npc(id: String, path: Array, speed := WALK, face := NAN) -> void:
	var c: Chibi = me if id == "me" else cast.get(id)
	if c == null:
		return
	if c.sitting or c.lying:
		c.sitting = false
		c.lying = false
		c.dangle = false
		c.legs_out = false
		c.position.y = 0.0
	if id == "me":
		seat = {}
	_walks[id] = {"path": path.duplicate(), "speed": speed, "face": face}


func walking(id: String) -> bool:
	return _walks.has(id)


func _tick_walks(dt: float) -> void:
	for id in _walks.keys():
		var w: Dictionary = _walks[id]
		var c: Chibi = me if id == "me" else cast.get(id)
		if c == null or (w["path"] as Array).is_empty():
			if c != null:
				c.move = 0.0
				if not is_nan(float(w["face"])):
					c.rotation.y = float(w["face"])
			_walks.erase(id)
			continue
		var to: Vector3 = w["path"][0]
		var d := Vector3(to.x - c.position.x, 0, to.z - c.position.z)
		var step := float(w["speed"]) * dt
		if d.length() <= step:
			c.position = Vector3(to.x, 0, to.z)
			(w["path"] as Array).pop_front()
		else:
			c.position += d.normalized() * step
			c.rotation.y = atan2(-d.x, -d.z)
		c.move = float(w["speed"]) / RUN


## Sit a cast member (or "me") on a seat dictionary {x, z, h, face, legs_out}.
func sit_on(id: String, st: Dictionary) -> void:
	if id == "me":
		_sit(st)
		return
	var c: Chibi = cast.get(id)
	if c == null:
		return
	c.sitting = true
	var lift: float = float(st["h"]) - c.seat_drop() * SCALE
	c.dangle = lift > 0.03
	c.legs_out = bool(st.get("legs_out", false))
	c.rotation.y = float(st["face"])
	create_tween().tween_property(c, "position", Vector3(st["x"], lift, st["z"]), 0.3)


## The pilot lies down on R["lie"] (the bed): {x, h, z, face}.
func lie_down() -> void:
	if not R.has("lie"):
		return
	var l: Dictionary = R["lie"]
	_stand_at = Vector3(me.position.x, 0, me.position.z)
	seat = {"lie": true}
	me.sitting = false
	me.dangle = false
	me.lying = true
	me.rotation.y = float(l["face"])
	create_tween().tween_property(me, "position", Vector3(l["x"], l["h"], l["z"]), 0.4)


## Something to press E on: {id, at, label} (use_pressed(id) when it's pressed).
func add_use(id: String, at: Vector3, label: String) -> void:
	if not R.has("uses"):
		R["uses"] = []
	R["uses"].append({"id": id, "at": at, "label": label, "kind": "use"})


func clear_uses() -> void:
	R["uses"] = (R.get("uses", []) as Array).filter(func(u): return u["kind"] == "mirror")


func near(at: Vector3, r: float) -> bool:
	return Vector2(me.position.x - at.x, me.position.z - at.z).length() < r


func near_door(at: Vector3) -> bool:
	return near(at, 1.1)


## Turn someone to face another (or a point).
func face_to(id: String, at: Vector3) -> void:
	var c: Chibi = me if id == "me" else cast.get(id)
	if c != null:
		var d := at - c.position
		c.rotation.y = atan2(-d.x, -d.z)


func pos_of(id: String) -> Vector3:
	var c: Chibi = me if id == "me" else cast.get(id)
	return c.position if c != null else Vector3.ZERO


## A lounge room file (assets/lounge/rooms/<file>.json, tools/rooms_export.py) as a rooms() entry: its r3d block (the
## glb, size, camera, lights), its props' footprints as blocks, its seats; a bedroom with the catalogue's default
## furniture (and the bed's lying place). Its doors are the r3d leaves, opening for anyone near (no south door of its own).
static func json_room(file: String) -> Dictionary:
	var path := "res://assets/lounge/rooms/%s.json" % file
	if not FileAccess.file_exists(path):
		return {}
	var j: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var r: Dictionary = j["r3d"]
	var W := float(r["W"])
	var D := float(r["D"])
	var at := func(px: float, py: float) -> Vector3: return Vector3(px / 100.0 - W / 2.0, 0, py / 100.0 - D / 2.0)
	var out := {"name": String(j.get("name", file)), "glb": r["glb"], "W": W, "D": D, "H": float(r["H"]), "door_w": 0.0, "double": false,
		"cam": float(r["cam"]), "target": Vector3(r["target"][0], r["target"][1], r["target"][2]), "light": String(r.get("light", "evening")),
		"sconce_e": float(r.get("sconce_e", 2.2)), "json": true, "seats": [], "blocks": [], "doors": [], "door_at": {}}
	var sc := []
	for v in r.get("sconces", []):
		sc.append(Vector3(v[0], v[1], v[2]))
	out["sconces"] = sc
	var ls := []
	for l in r.get("lights", []):
		ls.append([Vector3(l[0][0], l[0][1], l[0][2]), Color(String(l[1])), float(l[2]), float(l[3])])
	out["lights"] = ls
	for pr in j.get("props", []):
		var c = pr.get("coll")
		if c == null:
			c = pr["rect"]
		var a: Vector3 = at.call(float(c[0]), float(c[1]))
		out["blocks"].append([a.x, a.x + float(c[2]) / 100.0, a.z, a.z + float(c[3]) / 100.0])
	for st in j.get("seats", []):
		var a: Vector3 = at.call(float(st["at"][0]), float(st["at"][1]))
		out["seats"].append({"x": a.x, "z": a.z, "h": float(st.get("h", 0.45)), "face": float(st.get("face", 0.0)), "name": "on the " + String(st.get("group", "seat"))})
	for d in j.get("doors", []):
		var g: Array = d["gate"]
		var a: Vector3 = at.call(float(g[0]) + float(g[2]) / 2.0, float(g[1]) + float(g[3]) / 2.0)
		a.x = clampf(a.x, -W / 2.0 + 0.3, W / 2.0 - 0.3)
		a.z = clampf(a.z, -D / 2.0 + 0.3, D / 2.0 - 0.3)
		out["door_at"][String(d["id"])] = a
		var lv: Array = (r.get("leaves", {}) as Dictionary).get(String(d["id"]), [])
		if not lv.is_empty():
			out["doors"].append({"at": a, "leaves": lv})
	if file == "bedroom":
		out["views"] = [["window_view", "bedroom"]]  # (the window's day / evening / night art, as bedroom.gd swaps it)
	if String(r.get("furniture", "")) == "default":
		var cat: Dictionary = Mods.read_json("res://data/bedroom_catalog.json")
		out["furniture"] = cat["default_layout"]["furniture"]
		out["blocks"] = []
		for f in cat["default_layout"]["furniture"]:
			var it: Dictionary = cat["furniture"][String(f["item"])]
			var fx := float(f["x"])
			var fz := float(f["z"])
			var sz: Array = it.get("size", [0.6, 0.6])
			out["blocks"].append([fx - float(sz[0]) / 2.0, fx + float(sz[0]) / 2.0, fz - float(sz[1]) / 2.0, fz + float(sz[1]) / 2.0])
			for st in it.get("seats", []):
				out["seats"].append({"x": fx + float(st["x"]), "z": fz + float(st["z"]), "h": float(st["h"]), "face": float(st["face"]), "name": String(st["name"])})
			if it.has("lie"):
				var l: Dictionary = it["lie"]
				out["lie"] = {"x": fx + float(l["x"]), "z": fz + float(l["z"]), "h": float(l["h"]), "face": float(l["face"])}
	return out
