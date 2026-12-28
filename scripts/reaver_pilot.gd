class_name ReaverPilot
extends RefCounted
## The Reaver's flight (scripts/reaver.gd): PilotMech's standard Jump Mode, adapted by Codex (NDIV - Unreal/ReaverFlight/
## game/pilot.gd, 2026-12-22). Here it takes its facing and its height over the ground, for real terrain.
# Fourth Project / pilot_mech.gd, standard Jump Mode on a flat practice floor.
# Horizontal and vertical thrust are independent. Positive local Z is reverse.
const G := 11.0
const JET_V := 44.0
const JET_RAMP := 0.15
var hover_alt := 0.08
var ajet := 0.0
var command := Vector3.ZERO
var throttle := 0.0
var overdrive := false
var run_k := 1.0  # its speed on its legs (Reaver "run_speed"; 1: the game's 34 m/s)
var jets := 2  # its jump units left (Reaver.PART_HP): one, slower; none, it runs

func lift(dt:float, h:float, vy:float, climb:float, boost:bool) -> float:
	var jv := JET_V * (1.36 if boost else 1.0)
	var up := (jv-G)*.75
	var down := (jv+G)*.75
	var cap := 48.0 if boost else 32.0
	if climb != 0.0:
		var stop := vy*absf(vy)/(2.0*(down if vy>0 else up))
		hover_alt = clampf(h+stop,.08,460.)
	var target_speed := cap
	if climb <= 0.0:
		var e := (.08 if climb<0 else hover_alt)-h
		var d := maxf(absf(e)-maxf(signf(e)*vy,0.0)*.18,0.0)
		var sink := (80.0 if boost else 60.0) if climb<0 else 90.0
		target_speed = signf(e)*minf(minf(sqrt(2.0*(down if e>=0 else up)*d),5.0*d),cap if e>=0 else sink)
	var low := -42.0*jv/JET_V if climb<0 else -jv
	var want := clampf(G+(target_speed-vy)*9.0,low,jv)
	ajet = move_toward(ajet,want,jv/JET_RAMP*dt)
	return vy+(ajet-G)*dt

func step(dt:float, face:Basis, height:float, velocity:Vector3, move:Vector3, air:bool, boost:bool, brake:bool, dash:bool, impulse:Vector3) -> Vector3:
	var dir := (face.x*move.x-face.z*move.z).limit_length()
	var h := velocity.slide(Vector3.UP)
	var top := 111.1 if boost else 97.2
	var rate := (220. if boost else 55.) if dir.length()>.1 else 60.
	if overdrive:
		top = 228. if boost else 118.
		rate = (450. if boost else 342.) if dir.length()>.1 else 180.
	if not air:
		top = 100. if boost else 34. * run_k
		rate = 220. if boost else 110.
	if jets == 1:
		top *= .62
		rate *= .65
	elif jets == 0:
		top = 42. * run_k
		rate = 90.
	if brake:
		dir = Vector3.ZERO
		rate = 660. if overdrive else 220.
	if dash:
		h = impulse.slide(Vector3.UP)
	else:
		h += (dir*top-h).limit_length(rate*dt)
	if air:
		h.y = lift(dt,height,velocity.y,move.y,boost)
		command = Vector3(move.x,clampf(ajet/(JET_V*.5),-1.,1.3),-move.z-(.8 if boost else 0.))
		throttle = maxf(.2+.8*clampf(absf(ajet)/JET_V,0.,1.),.7 if boost else .0)
		throttle = maxf(throttle, .73*dir.length())
	else:
		ajet = 0.
		hover_alt = .08
		command = Vector3(move.x,.2,-move.z) if boost else Vector3.ZERO
		throttle = .85*dir.length() if boost else 0.
	if brake and air:
		command = Vector3(move.x,.3,1.6)
		throttle = 1.0
	if dash:
		var local := face.inverse()*h.slide(Vector3.UP)/245.
		command = Vector3(local.x*1.5,command.y,local.z*1.5)
		throttle = 1.3
		if absf(impulse.y)>.01:h.y=impulse.y
	return h
