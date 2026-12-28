extends Node3D
## A cinematic scene's stand-in for Game.player (scripts/bombard_scene.gd): the camera's ear and eye. The game's
## systems read a few things off the player: where it is (ExplosionAudio's and LaserAudio's listener, so the
## thunder arrives late with distance; Gore's and the corpses' detail, by distance), and whether it's alive and
## low enough to be caught by a blast (never: alive is false). Nothing else of a PilotMech is used offline.

var pos := Vector3.ZERO
var sim_pos := Vector3.ZERO
var vel := Vector3.ZERO
var alive := false
var agl := INF
var slot := -1
var yaw := 0.0  # (LaserAudio pans the beams' roar by it: the camera's heading)


func kill(_why := "") -> void:
	pass
