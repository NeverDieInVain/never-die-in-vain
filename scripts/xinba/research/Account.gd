extends RefCounted
## One account per NDIV user directory. No reference to a campaign or pilot file.
const MK=preload("res://scripts/xinba/research/Mk57.gd")
const ATTR := ["endurance","speed","turn","armor"]
const COST := 50
const OPTIONS := ["damage","cadence","accuracy"]
const PREMIUM_PRICE := 200
const PREMIUM_RUNS := 50
const FINISH_SL := {"lost":50,"rescued":100,"alive":200}
const MAX_SLOTS := 12
var data := {"version":2,"air_slots":{},"gun_slots":{},"gun_parts":{},"carry_delta":0,"silver":0,"gold":0,"owned":{},"parts":{},"last":{},"count":0,"en":false}
var fleet: Dictionary
var entries: Dictionary = {}
var parent: Dictionary = {}
var joint_keys: Dictionary = {}
var installed: Dictionary = {}
var issue := ""
var gun_defs: Dictionary = {}
var gun_installed: Dictionary = {}

func setup(spec: Dictionary, available: Dictionary) -> void:
	fleet = spec
	installed = available
	for line in fleet.lines:
		_chain("",line.main)
		for branch in line.branches:
			_chain(branch[0],branch.slice(1))
	joint_keys.clear()
	for node in fleet.joint.choices:
		joint_keys[node[0]] = true
		_chain("",[node])
	for key in fleet.starters:
		data.owned[key] = true

func _chain(first: String, nodes: Array) -> void:
	var prev := first
	for row in nodes:
		entries[row[0]] = row
		parent[row[0]] = prev
		if row[3] in ["base","mod"]:
			prev = row[0]

func _nat(v: Variant) -> bool:
	return (v is int or v is float) and is_finite(v) and v >= 0 and v == floor(v) and v < 9007199254740992

func _valid(d: Variant) -> bool:
	if d is Dictionary:
		if not d.get("t50_foil",false) is bool:return false
		if not d.get("f47_formation",false) is bool or not d.get("f47_formation_fit",false) is bool:return false
		if not d.get("j36_speed",false) is bool:return false
		if not d.get("j20_blades",false) is bool:return false
		for id in COCOON_MODELS:
			if not d.get("cocoon_"+id,false) is bool:return false
		if not d.get("weapons",{}) is Dictionary or not d.get("pylons",{}) is Dictionary: return false
		for weapon in d.get("weapons",{}):
			if d.weapons[weapon] != true: return false
	if d is Dictionary and not d.get("recent",[]) is Array: return false
	if not d is Dictionary or d.get("version") != 2 or not d.get("en") is bool:
		return false
	if not _nat(d.get("silverTenths",0)) or d.get("silverTenths",0)>9:return false
	if not _nat(d.get("premium",0)) or d.get("premium",0)>PREMIUM_RUNS:return false
	for key in ["silver","gold","count"]:
		if not _nat(d.get(key)): return false
	for key in ["parts","owned","last","air_slots","gun_slots","gun_parts"]:
		if not d.get(key) is Dictionary: return false
	if not MK.valid(d):return false
	for key in d.owned:
		if d.owned[key] != true: return false
	for key in d.parts:
		var set1: Variant = d.parts[key]
		if not set1 is Dictionary: return false
		var total := 0
		for attr in set1:
			var pair: Variant = set1[attr]
			if not attr in ATTR or not pair is Array or pair.size() != 2: return false
			if not _nat(pair[0]) or not _nat(pair[1]) or pair[0] > 4 or pair[1] > pair[0]: return false
			total += int(pair[1])
		if not _nat(d.air_slots.get(key,0)) or total > int(d.air_slots.get(key,0)) or total > MAX_SLOTS: return false
	for key in d.air_slots:
		if not _nat(d.air_slots[key]) or d.air_slots[key]>MAX_SLOTS: return false
	for id in d.gun_slots:
		if not _nat(d.gun_slots[id]) or d.gun_slots[id]>(2 if id=="mk57" else gun_defs.get(id,{}).get("slots",0)): return false
	for id in d.gun_parts:
		var choices:Variant=d.gun_parts[id]
		if not choices is Array or choices.size()>d.gun_slots.get(id,0):return false
		for attr in choices:
			if (attr!="magazine" and attr not in OPTIONS) or choices.count(attr)>2:return false
	return true

# Companion data shares the account save transaction with the game's ledger.
# Do not keep a second copy of balances or native entitlements here.
const EXTRA := "xinba_400"
const CAP := 1000000
var pilots
var tech_ids:Dictionary = {}
var native:bool = false
var read_only:bool = false
func _no_save_session()->bool:
	# Built in: a test run flies on its own account file (Pilots.ACCOUNT_FILE), so only a headless run on the real one is kept from writing.
	return DisplayServer.get_name()=="headless" and String(pilots.ACCOUNT_FILE)=="user://account.json"

var before_sortie:Array = []

func _balances()->Dictionary:
	return pilots.account.get("research",{}).get("bal",{})

func _tech(key:String, section:String)->String:
	return "tech:" + str(tech_ids[section][key])

func _pull(next:Dictionary)->void:
	next.silver = int(_balances().get("xb_sl",0))
	next.gold = int(_balances().get("xb_ge",0))
	next.owned = {}
	next.weapons = {}
	for key in fleet.starters: next.owned[key] = true
	var grants:Dictionary = pilots.account.get("unlocks",{})
	for section in tech_ids:
		var book:String = "owned" if section=="tsf" else "weapons"
		for key in tech_ids[section]:
			if grants.has(_tech(key,section)): next[book][key]=true

func _save_native(next:Dictionary, grants:Array)->bool:
	if read_only or not native or not _valid(next):return false
	var saved:Dictionary = next.duplicate(true)
	for field in ["silver","gold","owned","weapons"]:
		saved.erase(field)
	var original:Dictionary=pilots.account.duplicate(true)
	if not pilots.account.has("research"):pilots.account.research={}
	if not pilots.account.research.has("bal"):pilots.account.research.bal={}
	var balances:Dictionary = _balances()
	balances.xb_sl=clampi(int(next.silver),0,CAP)
	balances.xb_ge=clampi(int(next.gold),0,CAP)
	pilots.account[EXTRA]=saved
	# Grant only tech IDs from this pack. The game writes their account records, each with a save: after the
	# debit, so a crash between the two never leaves an item that wasn't paid for.
	for id in grants:
		if not pilots.account.get("unlocks",{}).has(id):
			pilots.grant_unlock(id)
	pilots.save_account()
	var doc:=JSON.new()
	var ok:bool=FileAccess.file_exists(pilots.ACCOUNT_FILE) and doc.parse(FileAccess.get_file_as_string(pilots.ACCOUNT_FILE))==OK and doc.data is Dictionary
	if ok:
		var d:Dictionary=doc.data
		var disk:Dictionary=d.get("research",{}).get("bal",{})
		ok=d.get(EXTRA,{})==JSON.parse_string(JSON.stringify(saved)) and disk.get("xb_sl")==balances.xb_sl and disk.get("xb_ge")==balances.xb_ge
		for id in grants:
			if not d.get("unlocks",{}).has(id):ok=false
	if not ok:
		pilots.account.clear()
		pilots.account.merge(original)
		pilots.save_account()
		issue="write"
		return false
	_pull(next)
	data=next
	_sync_bmpt_tree()
	issue=""
	return true

func bind_native(owner:Node, folder:String)->bool:
	# The Pilots autoload populates its account at ready, after _enter_tree.
	pilots=owner
	issue="native"
	if not is_instance_valid(pilots) or not pilots.get("account") is Dictionary or not pilots.has_method("save_account") or not pilots.has_method("grant_unlock"):return false
	var ids:=JSON.new()
	if ids.parse(FileAccess.get_file_as_string(folder.path_join("tech_ids.json")))!=OK or not ids.data is Dictionary:return false
	tech_ids=ids.data
	for section in ["tsf","guns","racks"]:
		if not tech_ids.get(section) is Dictionary:return false
	var a:Dictionary=pilots.account
	if not a.get("research",{}) is Dictionary or not a.get("unlocks",{}) is Dictionary:return false
	if not a.has("unlocks"):a.unlocks={} # (a new pilot's account: nothing unlocked yet)
	if not a.get("research",{}).get("bal",{}) is Dictionary:return false
	read_only=_no_save_session()
	# Read 0.7.10 account data only. Initialising the UI must not write the account.
	issue="corrupt"
	if a.has(EXTRA) and not a[EXTRA] is Dictionary:return false
	var cur:Dictionary=a.get(EXTRA,data).duplicate(true)
	if not a.has(EXTRA):cur.en=not str(pilots.get_node("/root/Game").get_setting("display","language","en")).begins_with("zh") # (no choice of his board's language saved yet: the game's)
	_pull(cur)
	if not MK.valid(cur):cur.erase(MK.KEY)
	if not _valid(cur):return false
	# The old J-8F starter never had a research ID. Tag the account in
	# memory before the next native save so new players don't inherit it
	# when they restart after their first purchase.
	if not read_only and not a.has("xinba_j8_tree") and tech_ids.tsf.has("j8f"):
		var legacy:bool=a.has(EXTRA) or a.unlocks.keys().any(func(k):return str(k).begins_with("tech:xb_"))
		a["xinba_j8_tree"]=true
		if legacy and not cur.owned.has("j8f"):
			pilots.grant_unlock(_tech("j8f","tsf"))
			_pull(cur)
	_migrate_carry(cur)
	data=cur
	native=true
	issue=""
	_gates(true)
	if read_only:print("Research | read-only test session, no account writes")
	return true

func sync_native()->bool:
	if not native:return false
	var next:Dictionary=data.duplicate()
	_pull(next)
	if next.silver==data.silver and next.gold==data.gold and next.owned==data.owned and next.weapons==data.weapons:return _gates()
	data=next
	_gates(true)
	return true

func begin_sortie()->void:
	if read_only or not native:return
	sync_native()
	before_sortie=[int(data.silver),int(data.gold),int(pilots.account.get("sorties",0))]

func _commit(next:Dictionary)->bool:
	if read_only or not native or issue!="" or not _valid(next):return false
	# A TSF-NET purchase on the same frame must never be overwritten.
	if sync_native():return false
	var grants:Array=[]
	for section in tech_ids:
		var book:String="owned" if section=="tsf" else "weapons"
		for key in tech_ids[section]:
			if next[book].has(key) and not data[book].has(key):
				if not rank_ok(key):return false
				grants.append(_tech(key,section))
	return _save_native(next,grants)



func key_for(id: String) -> String:
	# "a10" and "a10k" are separate native models in 0.7.11.
	# They share one research grant. Keep A-10C separate.
	if id in ["a10","A10","A10K","A-10","A-10K"]:return "a10k"
	return str(fleet.policies.nativeAliases.get(id,id))

# Check the complete roster, not just enabled packs. A disabled pack
# cannot erase a prerequisite.
func bmpt_ready() -> bool:
	if not installed.has("bmpt") or not entries.has("bmpt"):
		return false
	for other in fleet.joint.bmptRequiresAll:
		if not data.owned.has(other):
			return false
	return true

func locked(id: String) -> bool:
	var k := key_for(id)
	if k=="bmpt" and not bmpt_ready(): return true
	return entries.has(k) and not data.owned.has(k)

const XB_RANKS=preload("res://scripts/pilot_ranks.gd")
const XB_HIDDEN:=["f47","su57_022","j36","xf2000a","t94p3","su30t4","oth1200","rail99"]
var xb_labels:Dictionary={}
var xb_last_flags:=-1

func rank_needed(id:String)->int:
	var k:=key_for(id)
	if k in XB_HIDDEN:return 2
	if joint_keys.has(k) or k in fleet.starters:return 0
	if int(fleet.get("balance",{}).get("roster",{}).get(k,{}).get("generation",0))==3:return 1
	return 0

func _flags()->int:
	if not is_instance_valid(pilots) or not pilots.get("me") is Dictionary:return 0
	var p:Dictionary=pilots.me
	if p.is_empty():return 0
	var military:int=XB_RANKS.rank_index(str(p.get("rank","")))
	var cls:int=XB_RANKS.index(str(p.get("class","ROOKIE")))
	return (1 if military>=XB_RANKS.rank_index("1ST LT.") else 0) | (2 if cls>=XB_RANKS.index("ACE") else 0)

func rank_ok(id:String)->bool:
	var k:=key_for(id)
	if data.owned.has(k) or data.get("weapons",{}).has(k):return true
	var need:=rank_needed(k)
	return need==0 or (_flags() & need)!=0

func classified(id:String)->bool:
	return rank_needed(id)==2 and not rank_ok(id)

# Only the pack's own nodes, retaining the native parent list, costs and grants.
# Restore labels when switching pilots or receiving a promotion.
# TSF-NET renders this live list. Keep the node and its purchase record
# intact while a prerequisite (including a newly added TSF) is missing.
func _sync_bmpt_tree()->void:
	if not native:return
	var rs=load("res://scripts/research.gd")
	var tree:Dictionary=rs.tree("xb_tsf")
	var id:String=tech_ids.tsf.get("bmpt","")
	if id.is_empty() or not tree.get("nodes") is Array or rs.node(id).is_empty():return
	if bmpt_ready():
		if not tree.nodes.has(id):tree.nodes.append(id)
	else:
		tree.nodes.erase(id)

func _gates(force:=false)->bool:
	var flags:=_flags()
	if not force and xb_last_flags==flags:return false
	xb_last_flags=flags
	_sync_bmpt_tree()
	var rs=load("res://scripts/research.gd")
	for section in ["tsf","guns"]:
		for k in tech_ids[section]:
			var need:=rank_needed(k)
			if not need:continue
			var id:String=tech_ids[section][k]
			var row:Dictionary=rs.node(id)
			if row.is_empty():continue
			if not xb_labels.has(id):xb_labels[id]=[row.name,row.desc,row.broken]
			var old:Array=xb_labels[id]
			if rank_ok(k):
				row.name=old[0]
				row.desc=old[1]
				row.broken=old[2]
			else:
				row.name="？？？" if need==2 else old[0]
				row.desc="需要 ACE 卫士 / ACE class required" if need==2 else "需要中尉军衔 / 1ST LT. rank required"
				row.broken="xb_rank"
	return true

func allowed(k: String) -> bool:
	if k=="bmpt": return bmpt_ready()
	return installed.has(k) and entries.has(k) and entries[k][3] in ["mod","base"]

func prerequisites(k:String)->Array:
	var required:Array=[]
	if parent.get(k,"")!="":required.append(parent[k])
	required.append_array(fleet.get("additionalRequirements",{}).get(k,[]))
	return required

func missing_parent(k:String)->String:
	for p in prerequisites(k):
		if locked(p):return p
	return ""

func can_buy(k: String) -> bool:
	return rank_ok(k) and allowed(k) and locked(k) and missing_parent(k)=="" and int(data.gold if joint_keys.has(k) else data.silver) >= int(entries[k][4])

func unlock(k: String) -> bool:
	if not can_buy(k): return false
	var next := data.duplicate(true)
	if joint_keys.has(k):
		next.gold = int(data.gold) - int(entries[k][4])
	else:
		next.silver = int(data.silver) - int(entries[k][4])
	next.owned[k] = true
	return _commit(next)

func level(k: String, attr: String, index := 1) -> int:
	return int(data.parts.get(k,{}).get(attr,[0,0])[index])

func slots(k: String) -> int:
	var n := 0
	for attr in ATTR: n += level(k,attr)
	return n

# An empty paid slot can be refitted with any compatible part without further charge.
func _open(next:Dictionary,book:String,id:String,used:int,cap:int,action:String)->bool:
	var paid:=int(data[book].get(id,0))
	if used>=cap:return false
	if action=="equip":return used<paid
	if action!="buy" or paid!=used or int(data.gold)<COST:return false
	next.gold=int(data.gold)-COST
	next[book][id]=paid+1
	return true

func part(k: String, attr: String, action: String) -> bool:
	if issue!="" or not allowed(k) or locked(k) or not attr in ATTR: return false
	var next:=data.duplicate(true)
	var on:=level(k,attr)
	if action=="remove":
		if on<=0:return false
		on-=1
	else:
		if on>=4 or not _open(next,"air_slots",k,slots(k),MAX_SLOTS,action):return false
		on+=1
	if not next.parts.has(k):next.parts[k]={}
	next.parts[k][attr]=[on,on]
	return _commit(next)

# Signed adjustments to stock reserves. Never treat a shoulder pod as a gun.
func carry_supported(id:String)->bool:
	return gun_defs.has(id) and gun_defs[id].has("stats") and gun_defs[id].has("slots") and not gun_defs[id].get("pod",false) and not tech_ids.get("racks",{}).has(id)

func _carry_valid(v:Variant)->bool:
	return (v is int or v is float) and is_finite(v) and v>=-1 and v<=2 and v==floor(v)

func _migrate_carry(cur:Dictionary)->void:
	# Archive the previous fits in the account copy only. The first normal
	# save persists the archive. Never infer a global load from a single gun.
	if not _carry_valid(cur.get("carry_delta")):cur.carry_delta=0
	for id in cur.gun_parts:
		var parts:Array=cur.gun_parts[id]
		var extras:=parts.count("magazine")
		if extras==0:continue
		if not cur.get("legacy_magazine_fits") is Dictionary:cur.legacy_magazine_fits={}
		if not cur.legacy_magazine_fits.has(id):cur.legacy_magazine_fits[id]=parts.duplicate()
		for i in extras:parts.erase("magazine")

func carry_level()->int:
	var value:Variant=data.get("carry_delta",0)
	return int(value) if _carry_valid(value) else 0

func carry_delta(id:String)->int:
	return carry_level() if carry_supported(id) else 0

func set_carry(delta:int)->bool:
	if read_only or not native or issue!="" or not _carry_valid(delta):return false
	if delta==carry_level():return true
	var next:=data.duplicate(true)
	next.carry_delta=delta
	return _commit(next)

func upgrade_limit(_id:String,attr:String)->int:
	return 2 if attr in OPTIONS else 0

func gun_upgrade(id:String, attr:String, action:String)->bool:
	if id=="mk57":return false
	if issue!="" or not gun_installed.has(id) or gun_locked(id) or attr not in OPTIONS:return false
	var cap:=int(gun_defs.get(id,{}).get("slots",0))
	if cap<=0:return false
	var next:=data.duplicate(true)
	var picks:Array=next.gun_parts.get(id,[])
	if action=="remove":
		if attr not in picks:return false
		picks.erase(attr)
	else:
		if picks.count(attr)>=upgrade_limit(id,attr) or not _open(next,"gun_slots",id,picks.size(),cap,action):return false
		picks.append(attr)
	next.gun_parts[id]=picks
	return _commit(next)

func factor(k: String, attr: String) -> float:
	return 1.0 + level(k,attr) * 0.05

func tune(id: String, base: Dictionary) -> Dictionary:
	var k := key_for(id)
	if not allowed(k) or locked(k) or slots(k) == 0: return base
	var row := base.duplicate()
	for field in ["armor","turn"]:
		row[field] = float(row.get(field,1.0)) * factor(k,field)
	row.heat_gain = float(row.get("heat_gain",1.0)) / factor(k,"endurance")
	row.fuel = float(row.get("fuel",1.0)) * factor(k,"endurance")
	var ref := {"haf_cruise":300.0,"haf_boost":333.0,"noe_cruise":166.56,"noe_boost":277.81}
	for field in ref:
		var value := float(row.get(field,0))
		if value > 0 or factor(k,"speed") > 1.0:
			row[field] = (value if value > 0 else float(ref[field])) * factor(k,"speed")
	return row

func language() -> bool:
	var next := data.duplicate(true)
	next.en = not data.en
	return _commit(next)

func gun_locked(id: String) -> bool:
	return gun_defs.has(id) and not gun_defs[id].starter and not data.get("weapons",{}).has(id)

func gun_count() -> int:
	var count := 0
	for id in gun_defs:
		if not gun_locked(id): count += 1
	return count

# Dual calibre controls the G key. Pylons take only one-handed dual guns.
func fits_pylon(id: String) -> bool:
	return gun_defs.has(id) and (gun_defs[id].dual or gun_defs[id].get("pylon",false)) and not gun_defs[id].two

func can_mount(id: String) -> bool:
	return gun_installed.has(id) and fits_pylon(id) and not gun_locked(id)

func pylon(model: String, side: int) -> String:
	var pair: Variant = data.get("pylons",{}).get(model,[])
	if pair is Array and pair.size()==2 and pair[side] is String and can_mount(pair[side]): return pair[side]
	return "type87v3"

func set_pylon(model: String, side: int, id: String) -> bool:
	if issue!="" or model in ["","su30t4"] or side not in [0,1] or not can_mount(id): return false
	var next := data.duplicate(true)
	if not next.has("pylons"): next.pylons = {}
	var pair := [pylon(model,0),pylon(model,1)]
	pair[side]=id
	next.pylons[model]=pair
	return _commit(next)

func gun_available(id: String) -> bool:
	if not rank_ok(id) or not gun_defs.has(id) or not gun_installed.has(id): return false
	var prev: String = gun_defs[id].parent
	return prev == "" or (gun_defs.has(prev) and not gun_locked(prev))

func buy_gun(id: String) -> bool:
	if not issue.is_empty() or not gun_locked(id) or not gun_available(id): return false
	var price := int(gun_defs[id].price)
	if price <= 0 or int(data.silver) < price: return false
	var next := data.duplicate(true)
	if not next.has("weapons"): next.weapons = {}
	next.silver = int(data.silver) - price
	next.weapons[id] = true
	return _commit(next)

func balance_text()->String:
	return silver_text(data.silver,data.get("silverTenths",0))

func silver_text(whole:int,frac:int)->String:
	return str(whole)+("."+str(frac) if frac!=0 else "")

func remaining()->int:
	return int(data.get("premium",0))

func buy_premium()->bool:
	if issue!="" or remaining()>0 or data.gold<PREMIUM_PRICE:return false
	var next:=data.duplicate(true)
	next.gold=int(data.gold)-PREMIUM_PRICE
	next.premium=PREMIUM_RUNS
	return _commit(next)

func settle(rows: Array, slot: int, token: String,counts:Array=[],success:=false,rescued:=false,allow_extra:=false) -> bool:
	if slot <= 0 or token.is_empty() or token in data.get("recent",[]) or data.last.get("token","") == token: return false
	if read_only or not native or before_sortie.size()!=3:return false
	sync_native()
	var native_sl:=maxi(0,int(data.silver)-int(before_sortie[0]))
	var native_ge:=maxi(0,int(data.gold)-int(before_sortie[1]))
	# Pilot authorizes fallback only after a real personal debrief has
	# settled. Either currency appearing is evidence of a native payment.
	var unpaid:=native_sl==0 and native_ge==0
	var extra:=allow_extra and unpaid
	if unpaid and not extra and int(pilots.account.get("sorties",0))<=int(before_sortie[2]):return false
	for row in rows:
		if not row is Array or row.size() < 11 or row[0] != slot: continue
		if not _nat(row[3]) or not _nat(row[10]): return false
		var kills := int(row[3])
		var lasers := int(row[10])
		var rate:Dictionary=fleet.currency.rates
		var c:=counts.duplicate() if counts.size()==7 else [0,0,0,0,0,0,0]
		for n in c:
			if not _nat(n):return false
		# The native row counts destroyers separately. Fortresses are actors,
		# so they can score even if the swarm kill column is zero.
		var budget:=maxi(0,kills-lasers)
		if extra:
			# Per-seat class totals can be more complete than the custom HUD.
			# In Game.stats ordinary lasers are swarm kills. Heavy lasers
			# and fortresses are separate actors tracked by Tally.
			if row.size()>11 and _nat(row[11]):c[3]=maxi(c[3],int(row[11]))
			c[5]=maxi(c[5],lasers)
			budget=int(c[0])+int(c[1])+int(c[2])+int(c[3])
			kills=maxi(kills,budget+int(c[5]))
			lasers=int(c[5])
		else:
			if row.size()>11 and _nat(row[11]):c[3]=int(row[11])
			c[5]=maxi(c[5],lasers-c[6])
		var tenths:=0
		var sl:=[rate.silverPerSoldier,rate.silverPerTank,rate.silverPerGrappler,rate.silverPerDestroyer]
		for i in [3,2,1,0]:
			c[i]=mini(c[i],budget)
			budget-=c[i]
			tenths+=int(c[i])*roundi(float(sl[i])*10.)
		var gold:=native_ge
		var native_finish:=50 if success and native_sl>=50 else 0
		if extra or (allow_extra and counts.size()==7):
			# Pilot only authorizes a verified personal debrief. When the
			# native game has already paid, only the seat's confirmed tally
			# can justify a top-up. Keep the full fallback for unpaid sorties.
			var confirmed:Array=c if extra else counts
			var earned_ge:=int(confirmed[4])*int(rate.goldPerFort)+int(confirmed[5])*int(rate.goldPerLaser)+int(confirmed[6])*int(rate.goldPerHeavyLaser)
			# The existing ledger credits gold - native_ge in one transaction.
			gold=maxi(native_ge,earned_ge)
		if not extra:
			# Preserve the game's whole-currency award and the pack's fractions.
			tenths=(native_sl-native_finish)*10+tenths%10
		# One receipt includes both bonuses and consumes exactly one valid sortie.
		if not row[2] is bool:return false
		# Co-op can report a lost airframe alongside a recovered pilot.
		var safe_pilot:bool=rescued or str(row[8]).to_upper() in ["RESCUED","SAVED"]
		var outcome:="rescued" if safe_pilot else ("alive" if row[2] else "lost")
		var paid_run:=remaining()>0
		var completion:=int(FINISH_SL[outcome]) if native_finish>0 or (extra and success) else 0
		if paid_run:
			tenths=roundi(tenths*1.5)
			completion*=2
		var kill_tenths:=tenths
		tenths+=completion*10
		var silver:=floori(tenths/10.0)
		var next := data.duplicate(true)
		next.last = {"token":token,"kills":kills,"lasers":lasers,"silver":silver,"silverTenths":tenths%10,"gold":gold,"byClass":c,
			"success":success,"status":outcome,"premium":paid_run,"completion":completion,"killTenths":kill_tenths}
		next.premium=maxi(0,remaining()-1)
		if not next.has("recent"): next.recent = []
		next.recent.append(token)
		if next.recent.size() > 64: next.recent.pop_front()
		var total:=int(data.get("silverTenths",0))+tenths
		next.silver = int(data.silver)+floori(total/10.)-native_sl
		next.silverTenths=total%10
		next.gold = int(data.gold)+gold-native_ge
		next.count = int(data.count)+1
		if not _commit(next):return false
		# A second callback (even with a fresh token) cannot settle the same
		# sortie. Leave the snapshot intact on write failure for a retry.
		before_sortie.clear()
		return true
	return false

# Permanent, paid once, stored on the native companion ledger.
# This is separate from the twelve ordinary module sockets.
const J20_BLADES_COST := 200

func j20_blades_unlocked() -> bool:
	return data.owned.has("j20") and data.get("j20_blades", false) == true

func buy_j20_blades() -> bool:
	if read_only or not native or issue != "":return false
	sync_native()
	if not allowed("j20") or locked("j20") or j20_blades_unlocked() or int(data.gold) < J20_BLADES_COST:return false
	var next := data.duplicate(true)
	next.gold = int(data.gold) - J20_BLADES_COST
	next.j20_blades = true
	return _commit(next)

const SPEED_COST:=200
func speed_unlocked()->bool:
	return data.get("j36_speed",false)==true and data.owned.has("j36")

func buy_speed()->bool:
	if read_only or not native or issue!="":return false
	sync_native()
	if not allowed("j36") or locked("j36") or speed_unlocked() or int(data.gold)<SPEED_COST:return false
	var next:=data.duplicate(true)
	next.gold=int(data.gold)-SPEED_COST
	next.j36_speed=true
	return _commit(next)

const FOIL_MODEL:="su57_022"
const FOIL_COST:=200
func foil_unlocked()->bool:
	return data.get("t50_foil",false)==true and data.owned.has(FOIL_MODEL)

func buy_foil()->bool:
	if read_only or not native or issue!="":return false
	sync_native()
	if not allowed(FOIL_MODEL) or locked(FOIL_MODEL) or foil_unlocked() or int(data.gold)<FOIL_COST:return false
	var next:=data.duplicate(true)
	next.gold=int(data.gold)-FOIL_COST
	next.t50_foil=true
	return _commit(next)

const COCOON_MODELS:=["su37ub","su47e"]
const COCOON_COST:=200
func cocoon_unlocked(k:String)->bool:
	return k in COCOON_MODELS and data.get("cocoon_"+k,false)==true and data.owned.has(k)

func buy_cocoon(k:String)->bool:
	if k not in COCOON_MODELS or read_only or not native or issue!="":return false
	sync_native()
	if not allowed(k) or locked(k) or cocoon_unlocked(k) or int(data.gold)<COCOON_COST:return false
	var next:=data.duplicate(true)
	next.gold=int(data.gold)-COCOON_COST
	next["cocoon_"+k]=true
	return _commit(next)

# Testing never spends a premium use, mutates fractions/counters or creates
# a paid receipt. A vanilla credit may already have arrived by debrief. Limit
# this reversal to a positive change to this pack's two currencies during that
# very sortie. No other account keys or currencies are reset.
func skip_range()->bool:
	if read_only or not native or before_sortie.size()!=3:return true
	sync_native()
	var next:=data.duplicate(true)
	next.silver=mini(int(data.silver),int(before_sortie[0]))
	next.gold=mini(int(data.gold),int(before_sortie[1]))
	if next.gold!=data.gold or next.silver!=data.silver:
		if not _commit(next):return false
	before_sortie.clear()
	return true

# Paid once, equipped separately from the normal sockets. Missing keys mean an old save.
const FORMATION_PRICE:=200
func formation_owned()->bool:
	return data.get("f47_formation",false)==true and data.owned.has("f47")

func formation_fitted()->bool:
	return formation_owned() and data.get("f47_formation_fit",false)==true and allowed("f47")

func fit_formation(enable:bool,purchase:=false)->bool:
	if read_only or not native or issue!="":return false
	sync_native()
	if not allowed("f47") or locked("f47"):return false
	var next:=data.duplicate(true)
	if purchase:
		if not enable or formation_owned() or int(data.gold)<FORMATION_PRICE:return false
		next.gold=int(data.gold)-FORMATION_PRICE
		next.f47_formation=true
	elif not formation_owned() or formation_fitted()==enable:
		return false
	next.f47_formation_fit=enable
	return _commit(next)
