extends RefCounted
# Native racks must declare a <=60 m projectile. Only these three set the
# extended profile on their own live round, before the first physics step.
const IDS := ["aim54cpp","r376m","xb_bmpt54"]
const RADIUS := 210.0
# One 120 HP joint at half radius after the stock 50% distance loss.
const POWER := 240.0
const PROFILE := [RADIUS,POWER]

# The stock splash callback carries radius, damage and shooter, no rack ID.
# Artillery enters xb_splash directly, never through this discriminator.
static func profile(r:float,power:float)->bool:
	return r==RADIUS and power==POWER

# Measure the actual target, not the lock point or its distance at launch.
# A peripheral splash keeps native falloff, even on the nearest knee.
static func covered(a,p:Vector3,r:float)->bool:
	if p.distance_squared_to(a.body_at())>r*r:return false
	for i in a.knee_hp.size():
		if p.distance_squared_to(a.knee_at(i))>r*r:return false
	return true
