extends RefCounted
const Waves = preload("res://scripts/custom_missions/waves.gd")
const CP = preload("res://scripts/custom_missions/command_post.gd")
# Public outdoor terrain IDs only. Tunnel interiors need a level and altitude.
const MAP_NAMES = {"kitayama":"Kitayama Valley","asagiri":"Asagiri Basin","coast":"Hamanoura Coast",
	"kunihara":"Kunihara","sakaigawa":"Sakaigawa Line","seawall":"The Seawall","sado":"Sado Island","takane":"Takane",
	"dustbowl":"Dustbowl","dustbowl_flat":"Dustbowl Flat","hive":"Hive perimeter","hive_naval":"Hive Coast",
	"ashfall":"Ashfall","city_lab":"City Lab","corridor":"Corridor"}
static var MAPS = _available_maps()
const CONDITIONS = {"time":"Seconds elapsed","enter":"Group enters area","player":"Pilot enters area",
	"loss":"Casualties reach %","destroyed":"Group destroyed","lasers":"Laser-class eliminated",
	"route":"Last waypoint reached","seat":"Player takes control","protected":"Protection timer met"}
const ACTIONS = {"signal":"Radio call","stage":"New objective","spawn":"Deploy reserve","move":"Redirect allies",
	"withdraw":"Order withdrawal","advance":"Redirect BETA","hold":"Halt group","win":"Win mission","lose":"Fail mission"}
const SUBJECT = ["enter","loss","destroyed","lasers","route","seat","protected"]
const TARGET = ["spawn","move","withdraw","advance","hold"]
const MOVE = ["move","withdraw","advance"]
const MAX_EVENTS = 128


# Corridor is procedural. Other maps must actually be present in this build.
static func _available_maps() -> Dictionary:
	var available = {}
	for zone in MAP_NAMES:
		if zone == "corridor" or FileAccess.file_exists("res://data/zones/%s.json" % zone):
			available[zone] = MAP_NAMES[zone]
	return available


static func catalogue(base,zone):
	var cat = base.duplicate(true)
	cat.map = zone
	cat.terrain_version = 1
	for v in [3,2]:
		if FileAccess.file_exists("res://data/zones/%s_v%d.json" % [zone,v]):
			cat.terrain_version = v
			break
	cat.rules.allied.formations = ["line","column","wedge","diamond","echelon"]
	if zone != "kitayama":
		cat.locations = {}
		if zone != "corridor":
			for suffix in ["","_v%d" % cat.terrain_version]:
				var path = "res://data/zones/"+zone+suffix+".json"
				if not FileAccess.file_exists(path):
					continue
				var table = Mods.read_json(path)
				for k in table.get("waypoints",{}):
					var p = table.waypoints[k]
					if p is Dictionary and p.has("x") and p.has("z"):
						cat.locations[k] = {"m":[p.x,p.z],"name":p.get("name",k)}
	return cat


static func offset(g,i):
	var x = (i - (g.count-1)*0.5)*g.spacing_m
	var out = Vector2(x,0)
	match g.formation:
		"column": out = Vector2(0,i*g.spacing_m)
		"wedge": out.y = absf(x)*0.6
		"echelon": out.y = x*0.7
		"diamond":
			out = [Vector2.ZERO,Vector2(-1,1),Vector2(1,1),Vector2(0,2)][i%4]
			out = (out + Vector2(0,floori(i/4.0)*3))*g.spacing_m
	var entry = g.get("slots",{}).get(str(i),{})
	if entry.has("offset"):
		out = Vector2(entry.offset[0],entry.offset[1])
	return out.rotated(deg_to_rad(g.heading_deg))


static func check_group(r,id,g):
	var herd = g.unit=="beta_mixed"
	var flight = g.unit in ["f4","f15"]
	if not g.get("reserve",false) is bool or (g.get("reserve",false) and g.get("arrival_s",0)>0):
		return r.fail(id+" needs either an event reserve or a timed arrival.")
	if g.has("lasers") and (not herd or not r.whole(g.lasers,0,g.count)):
		return r.fail(id+" needs a Laser-class count within the herd size.")
	if g.has("repeat_s") and (not herd or g.get("lasers",0)>0 or not r.whole(g.repeat_s,5,86400)):
		return r.fail(id+" needs a herd without Laser-class and a wave interval of 5 to 86400 seconds.")
	if not Waves.validate(r,id,g):
		return false
	if not g.get("slots",{}) is Dictionary or (herd and g.has("slots")):
		return r.fail(id+" has invalid formation slots.")
	for k in g.get("slots",{}):
		var s = g.slots[k]
		if not k.is_valid_int() or str(k.to_int())!=k or k.to_int()<0 or k.to_int()>=g.count:
			return r.fail(id+" has a slot outside its unit count.")
		if not r.fields(s,[],["offset","pilot","loadout","pylons","policy","skill"],id+" slot "+k):
			return false
		if s.has("offset") and (not s.offset is Array or s.offset.size()!=2 or not r.number(s.offset[0],-8000,8000) or not r.number(s.offset[1],-8000,8000)):
			return r.fail(id+" has an invalid offset.")
		if not flight and s.size()>int(s.has("offset")):
			return r.fail("Only TSF slots support pilot settings.")
		if not s.get("pilot","") is String or s.get("pilot","").length()>24 or "\n" in s.get("pilot",""):
			return r.fail("Call signs can use up to 24 characters.")
		if s.get("loadout","STRIKER") not in ["STRIKER","VANGUARD","GUNNER"] or s.get("pylons","cannon") not in ["cannon","bare","t87","t87sword","dualsword"]:
			return r.fail("Unknown TSF equipment.")
		if s.get("policy","engage") not in ["engage","silent","guard"] or s.get("skill","regular") not in ["rookie","regular","veteran"]:
			return r.fail("Unknown pilot behaviour.")
	return true


static func check_events(r):
	var events = r.plan.get("events",[])
	if not events is Array or events.size()>MAX_EVENTS:
		return r.fail("Use at most 128 mission events.")
	var ids = {}
	var spawns = {}
	var groups = r.plan.groups
	for e in events:
		if not r.fields(e,["id","when","action"],["source","target","point","radius","value","after","to","cue","text","radio"],"Event"):
			return false
		if not r.valid_id(e.id) or ids.has(e.id) or e.when not in CONDITIONS or e.action not in ACTIONS:
			return r.fail("Each event needs a unique ID, trigger and action.")
		if e.has("after") and (not r.valid_id(e.after) or not ids.has(e.after)):
			return r.fail(e.id+" must depend on an earlier event.")
		ids[e.id] = true
		for k in ["source","target"]:
			if e.has(k) and (not r.valid_id(e[k]) or not groups.has(e[k])):
				return r.fail(e.id+" references a missing group.")
		if e.when in SUBJECT and not e.has("source"):
			return r.fail(e.id+" needs a trigger group.")
		if e.action in TARGET and not e.has("target"):
			return r.fail(e.id+" needs a receiving group.")
		if e.when=="lasers" and groups[e.source].get("lasers",0)<1:
			return r.fail(e.id+" needs a herd containing Laser-class.")
		if e.when=="seat" and e.source not in r.plan.start.takeover:
			return r.fail(e.id+" needs a flyable group.")
		if e.when=="protected" and not r.plan.objectives.any(func(o): return o.group==e.source):
			return r.fail(e.id+" needs a protection objective.")
		if e.when in ["time","loss"] and not e.has("value"):
			return r.fail(e.id+" needs a time or loss threshold.")
		if e.has("value") and not r.whole(e.value,1 if e.when=="loss" else 0,100 if e.when=="loss" else 86400):
			return r.fail(e.id+" has an invalid threshold.")
		if (e.when in ["enter","player"] and not e.has("point")) or (e.action in MOVE and not e.has("to")):
			return r.fail(e.id+" needs a map position.")
		for k in ["point","to"]:
			if e.has(k) and not r.location(e[k]):
				return r.fail(e.id+" has an invalid map position.")
		if not r.number(e.get("radius",250),1,32000):
			return r.fail(e.id+" needs a valid radius.")
		if e.action=="spawn":
			if not groups[e.target].get("reserve",false):
				return r.fail(e.id+" must deploy a group marked as a reserve.")
			spawns[e.target] = true
		if e.action in MOVE and (e.action=="advance") != (groups[e.target].unit=="beta_mixed"):
			return r.fail("Use advance for BETA and move or withdraw for allies.")
		if e.has("radio") and (not e.radio is String or e.radio.strip_edges().is_empty() or e.radio.length()>150 or "\n" in e.radio or "\r" in e.radio):
			return r.fail(e.id+" needs a single radio line of 1–150 characters.")
		if e.has("cue") and (not e.cue is String or not CP.LINES.has(e.cue)):
			return r.fail(e.id+" has an unknown CP cue.")
		if not e.get("text","") is String or e.get("text","").length()>100 or (e.action=="stage" and e.get("text","").strip_edges()=="") or (e.action=="signal" and not e.has("cue") and not e.has("radio")):
			return r.fail(e.id+" needs an objective or radio cue.")
	for k in groups:
		if groups[k].get("reserve",false) and not spawns.has(k):
			return r.fail("Add a Deploy reserve event for "+k+".")
	return true


static func matches(b,e,elapsed):
	var g = b.groups.get(e.get("source",""))
	if e.when in SUBJECT and not g.active:
		return false
	match e.when:
		"time": return elapsed>=int(e.value)*b.hz
		"seat": return b.owner_slot and b.seats[b.owner_slot].group==e.source
		"route": return g.order=="hold" and b.count(g)>0
		"loss":
			var strength=g.get("strength",g.spec.count)
			return (strength-b.count(g))*100>=strength*e.value
		"destroyed": return b.count(g)==0
		"protected":
			for o in b.plan.objectives:
				if o.group==e.source and b.results.get(o.id)!="passed":
					return false
			return true
		"lasers":
			for c in g.members:
				if Swarm.balive(c) and Swarm.bkind(c)=="laser":
					return false
			return true
		"player":
			return b.owner_slot and b.flat(b.seats[b.owner_slot].pilot.pos).distance_to(b.mark(e.point))<=e.get("radius",250)
		"enter":
			var p = b.mark(e.point)
			var radius = e.get("radius",250)
			for f in g.get("forts",[]):
				if not f.dead and b.flat(f.pos).distance_to(p)<=radius:
					return true
			for u in g.members:
				if g.kind=="herd":
					if Swarm.balive(u) and b.flat(b._target_pos(u)).distance_to(p)<=radius:
						return true
				elif u.alive and b.flat(u.pos).distance_to(p)<=radius:
					return true
	return false


static func step(b):
	for e in b.plan.get("events",[]):
		if b.fired.has(e.id) or (e.has("after") and not b.fired.has(e.after)):
			continue
		if not matches(b,e,b.tick-b.fired.get(e.get("after",""),0)):
			continue
		b.fired[e.id] = b.tick
		b.last_event = e.id.replace("_"," ").capitalize()
		if e.has("cue") or e.has("radio"):
			b.cp.say(e.get("cue",""),e.action in ["win","lose"],e.get("radio",""))
		match e.action:
			"spawn":
				b.released[e.target] = true
				b._arrivals()
			"move","withdraw","advance","hold":
				b.redirect(e.target,e.action,e.get("to"))
			"stage":
				b.stage = e.text
				b.stage_mark = e.get("to")
			"win","lose":
				b.status = "passed" if e.action=="win" else "failed"
				b.results[e.id] = b.status
				if not e.has("cue") and not e.has("radio"):
					b.cp.say("success" if b.status=="passed" else "failure",true)
				return
