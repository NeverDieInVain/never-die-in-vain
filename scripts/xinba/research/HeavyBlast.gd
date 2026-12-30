extends RefCounted
# Native racks must declare a <=60 m projectile. Only these three set the
# extended profile on their own live round, before the first physics step.
const IDS := ["aim54cpp","r376m","xb_bmpt54"]
const RADIUS := 210.0
const R376M_RADIUS := RADIUS * 0.75
# Only the three heavy missiles above. Native half-radius falloff still applies.
const POWER := 290.0

static func radius_for(id:String)->float:
	return R376M_RADIUS if id=="r376m" else RADIUS

# The stock splash callback carries radius, damage and shooter, no rack ID.
# Artillery enters xb_splash directly, never through this discriminator.
static func profile(r:float,power:float)->bool:
	return power==POWER and (r==RADIUS or r==R376M_RADIUS)

# Measure the actual target, not the lock point or its distance at launch.
# A peripheral splash keeps native falloff, even on the nearest knee.
static func covered(a,p:Vector3,r:float)->bool:
	if p.distance_squared_to(a.body_at())>r*r:return false
	for i in a.knee_hp.size():
		if p.distance_squared_to(a.knee_at(i))>r*r:return false
	return true
