extends RefCounted
## Phase 3 / F-14 second pair of hardpoints. "bare" means no attachment.
## Keep coop wire IDs 2..9 stable. Code 1 belonged to retired blade mounts.
const GUNS := ["type87v3","amws21","type82","a97","j11ac","j36ac","gws9","yf23ac","a97m2b","amws120"]

const FRAMES:=["t94p3","f14"]
static func accepts(frame:String,id:String)->bool:
	if frame not in FRAMES:return false
	if id=="bare":return true
	return id=="phenix" if frame=="f14" else id in GUNS

static func valid(frame:String,ids:Array)->bool:
	return ids.size()==2 and ids[0] is String and ids[1] is String and accepts(frame,ids[0]) and accepts(frame,ids[1])

static func encode(id:String)->int:
	if id=="amws120":return 12
	if id=="a97m2b":return 11
	if id=="phenix":return 10
	if id=="bare":return 0
	var index:=GUNS.find(id)
	return index+2 if index>=0 else -1

static func decode(code:int)->String:
	if code==12:return "amws120"
	if code==11:return "a97m2b"
	if code==10:return "phenix"
	if code==0:return "bare"
	if code<2 or code>=GUNS.size()+2:return ""
	return GUNS[code-2]
