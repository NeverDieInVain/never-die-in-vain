extends RefCounted
const NAMES = ["Sandbox","Laserjagd","Defensive line","Fighting retreat","Hive assault","Convoy escort","Search and rescue","Survival"]
const BRIEFS = [
	"Place any forces. The battle continues until you leave.",
	"Eliminate the Laser-class in the marked herd. Keep at least one machine operational.",
	"Hold the line for three minutes. At half strength the reserve deploys.",
	"Hold for 30 seconds, then withdraw. Get one tank through the exit.",
	"Destroy the screen, then reach the marked perimeter with a surviving TSF.",
	"Get the convoy to the northern checkpoint. At least one vehicle must arrive.",
	"Reach the isolated section to release it. Cover its withdrawal to the rally point.",
	"Survive repeated assaults for four minutes. Keep at least one TSF operational."
]


static func point(p):
	return [roundi(p.x),roundi(p.y)]


static func ally(unit,n,p,form="line",orders=[]):
	return {"unit":unit,"count":n,"at":point(p),"formation":form,"heading_deg":0,"spacing_m":65,"orders":orders}


static func herd(n,p,to):
	return {"unit":"beta_mixed","count":n,"at":point(p),"width_m":450,"formation":"front","heading_deg":180,
		"orders":[{"do":"advance","to":point(to)}]}


static func anchor(zone):
	if zone=="sado":
		return Vector2(500,300)  # Dry Kuninaka plain. Sado uses named roads instead of a procedural spine.
	if zone=="kitayama":
		return Vector2(-300,1950)
	if zone=="hive":
		return Vector2(0,4400)
	if zone=="hive_naval":
		return Vector2(0,4400)
	# Prefer a stretch of dry, gentle ground on the map's main access route.
	var best = Vector2.ZERO
	var cost = INF
	for z in range(-9000,10000,1500):
		for delta in [-500,0,500,-3000,3000]:
			var x = Terrain.road_x(z) + delta
			if absf(x)>11500:
				continue
			var score = absf(z)*0.0001 + absf(delta)*0.0005
			var h = Terrain.height(x,z)
			for y in range(-2400,2401,300):
				var a = Terrain.height(x,z+y)
				score += absf(h-a)/60
				if a<Terrain.sea_level or Terrain.zone_at(x,z+y).b>0.3:
					score += 500
				h = a
			if score<cost:
				cost = score
				best = Vector2(x,z)
	return best


static func make(zone,index,at):
	var p = {"format":"ndiv.plan.1","map":zone,"title":NAMES[index],"briefing":BRIEFS[index],"seed":42,
		"groups":{},"start":{"view":"spectator","takeover":[]},"objectives":[],"events":[]}
	if index==0:
		return p
	var g = p.groups
	var e = p.events
	var north = at+Vector2(0,-1450)
	var south = at+Vector2(0,1400)
	g["raven"] = ally("f15",4,south+Vector2(-300,0),"wedge",[{"do":"move","to":point(at+Vector2(-200,-200))}])
	p.start.takeover = ["raven"]
	g["assault"] = herd(145,north+Vector2(0,-650),at)
	var opening = ["free","hunt","defend","retreat","assault","escort","rescue","survive"][index]
	e.append({"id":"brief","when":"time","value":0,"action":"stage","text":BRIEFS[index],"cue":opening})
	if index in [2,3,5,6]:
		g["steel"] = ally("mbt",4,at)
	if index in [1,4]:
		g.raven.orders[0].to = point(north)
		g.assault.orders = []
		g.assault.at = point(north)
		g.assault.count = 75
		e[0].to = point(north)
	match index:
		1:
			g.assault.lasers = 5
			e.append({"id":"lost","when":"destroyed","source":"raven","action":"lose","cue":"flight_lost"})
			e.append({"id":"clear","when":"lasers","source":"assault","action":"win","cue":"success_hunt"})
		2:
			g["reserve"] = ally("a10",3,south,"line",[{"do":"move","to":point(at+Vector2(180,40))}])
			g.reserve.reserve = true
			e.append({"id":"assist","when":"loss","source":"steel","value":50,"action":"spawn","target":"reserve","cue":"reinforce"})
			p.objectives.append({"id":"hold","type":"protect","group":"steel","min_alive":1,"seconds":180})
		3:
			g.assault.at = point(north)
			g.assault.orders[0].to = point(south)
			e.append({"id":"break","when":"time","value":30,"action":"withdraw","target":"steel","to":point(south),"cue":"withdraw"})
			e.append({"id":"cover","after":"break","when":"time","value":2,"action":"stage","text":"Cover Steel until the tanks reach the rally point.","to":point(south),"cue":"cover"})
		4:
			var gate = north+Vector2(0,-900)
			e.append({"id":"lost","when":"destroyed","source":"raven","action":"lose","cue":"flight_lost"})
			e.append({"id":"push","when":"destroyed","source":"assault","action":"move","target":"raven","to":point(gate),"cue":"advance"})
			e.append({"id":"gate","when":"time","value":0,"after":"push","action":"stage","text":"Reach the perimeter.","to":point(gate)})
			e.append({"id":"breach","when":"enter","source":"raven","point":point(gate),"radius":260,"after":"gate","action":"win","cue":"success"})
		5:
			g.steel = ally("mbt",6,south,"column",[{"do":"move","to":point(at)},{"do":"move","to":point(north)}])
			g.assault.at = point(at+Vector2(1600,-300))
			e[0].to = point(north)
		6:
			g.steel = ally("mbt",2,north,"line")
			g.raven.orders[0].to = point(north)
			g.assault.at = point(north+Vector2(1900,-500))
			g.assault.orders[0].to = point(north)
			e[0].to = point(north)
			e.append({"id":"link","when":"enter","source":"raven","point":point(north),"radius":340,"action":"withdraw","target":"steel","to":point(south),"cue":"found"})
			e.append({"id":"escape","after":"link","when":"time","value":1,"action":"stage","text":"Get the survivors to the rally point.","to":point(south),"cue":"evacuate"})
			e.append({"id":"lost","when":"destroyed","source":"raven","action":"lose","cue":"flight_lost"})
		7:
			p.objectives.append({"id":"stand","type":"protect","group":"raven","min_alive":1,"seconds":240})
			for i in [1,2,3]:
				var key = "wave_%d" % i
				g[key] = herd(100+50*i,north+Vector2(350 if i%2 else -350,0),at)
				g[key].arrival_s = i*52
				e.append({"id":key,"when":"time","value":i*52,"action":"signal","cue":"wave"})
	if index in [3,5,6]:
		var finish = {"id":"safe","when":"enter","source":"steel","point":point(north if index==5 else south),"radius":220,"action":"win","cue":"convoy_safe" if index==5 else "success_evac"}
		if index!=5:
			finish.after = "break" if index==3 else "link"
		e.append({"id":"overrun","when":"destroyed","source":"steel","action":"lose","cue":"lost"})
		e.append(finish)
	return p
