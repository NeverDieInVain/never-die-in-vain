extends "res://scripts/a10_guns.gd"

# The stock rotary scan clock belongs to Weapons, not to the profile table.
# Carry the sub-frame remainder so a 0.25 / 1.2 s scan does not round up
# every frame. Manual aim, spin-up, heat, ammunition and cadence stay stock.
var _scan_remainder:=0.0

func auto_tick(dt:float)->void:
	var left:=float(w._auto_scan_t)
	_scan_remainder=minf(0.,left-dt) if left>0. else 0.
	super.auto_tick(dt)

func _auto_scan(me:Vector3)->void:
	super._auto_scan(me)
	w._auto_scan_t=maxf(0.,float(w._auto_scan_t)/1.2+_scan_remainder-0.00000001)

func _lay_auto(i:int,gun:Node3D,dt:float,pose:bool)->bool:
	var tracking:bool=auto_pt[i].is_finite()
	return super._lay_auto(i,gun,dt*1.2 if tracking else dt,pose)
