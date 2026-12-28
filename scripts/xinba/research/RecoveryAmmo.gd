extends RefCounted
## Xinba • Recovery accounting in rounds.  x = 36 mm reserve, y = all 120 mm.
## The owner of a wreck subtracts only add()'s return value from its finite stock.
const TRACK := &"xb_recovered_mags"

static func _cal(g: Dictionary) -> int:
	var c := str(g.get("calibre","")).to_lower().replace(" ","")
	if c == "120mm" or (g.get("slug",false) and is_equal_approx(float(g.get("cal",0)),2.4)): return 1
	if c == "36mm": return 0
	# Vanilla 87 and AMWS-21 variants have no calibre tag.
	if c == "" and g.get("sound","") == "rifle" and float(g.get("cal",0)) == 1.: return 0
	return -1

static func _barrels(w) -> Array:
	var out := []
	if not is_instance_valid(w) or not w.get("guns") is Dictionary: return out
	var pending:Dictionary=w.get_meta(TRACK,{})
	# Auxiliary arms live outside w.guns. Their array can contain only the
	# right side, so use the mount's side for a stable per-calibre key.
	for bank in ["arms","pintles","aux"]:
		if bank == "pintles" and (w.get("a10")): continue
		var inner:bool = bank == "aux"
		var guns = w.guns.get(bank,[])
		var mounts:Array = []
		if inner:
			var aux = w.get("aux")
			if not is_instance_valid(aux) or not aux.get("arms") is Array: continue
			mounts = aux.arms
			guns = aux.get("guns")
		if not guns is Array: continue
		for i in guns.size():
			if bank == "arms" and w.get("shield_arm") == i: continue
			var side:int = i
			if inner:
				if i >= mounts.size() or not mounts[i] is Dictionary: continue
				side = int(mounts[i].get("side",-1))
				if side not in [0,1]: continue
			var gun = guns[i]
			if not gun is Dictionary or gun.is_empty(): continue
			# Stock G swaps selected fields inside the physical gun. It can
			# leave extension fields on the wrong barrel, so index our records
			# by bank, side and calibre, and check identity on re-equipping.
			# A two-hand gun's dummy arm can still have a full 120 mm alt.
			var primary = gun.get("alt",{}) if gun.get("slug",false) else gun
			if not primary is Dictionary or int(primary.get("ammo",0)) <= 0: continue
			if not inner and w.has_method("gun_ok") and not w.gun_ok(bank,i): continue
			for g in [gun,gun.get("alt",{})]:
				if not g is Dictionary or int(g.get("mag",0)) <= 0 or int(g.get("ammo",0)) <= 0: continue
				var kind := _cal(g)
				if kind < 0: continue
				var size := int(g.mag)
				# A stock secondary can draw one spare. The inner 120 mm
				# feed is fired directly and has no native reload transaction.
				var capacity := size if g.get("slug",false) else maxi(0,int(g.ammo)-size)
				var key:int = (8 if inner else (0 if bank=="arms" else 4)) + side*2 + kind
				var rec:Dictionary = pending.get(key,{})
				if not is_same(rec.get("root"),gun): rec = {}
				out.append({"gun":g,"key":key,"root":gun,"rec":rec,"kind":kind,"capacity":capacity,"hand":i if bank=="arms" else -1,"active":is_same(g,gun),"direct":inner and kind==1 and g.get("mod","")!="amws120"})
	return out

static func _reserve(slot: Dictionary) -> int:
	var g:Dictionary = slot.gun
	var n := maxi(0,int(g.get("spare",0))) * int(g.mag)
	return maxi(0,n-int(slot.rec.get("short",0)))

static func available(w) -> Vector2i:
	var stock := Vector2i.ZERO
	for slot in _barrels(w):
		var g:Dictionary = slot.gun
		stock[slot.kind] += _reserve(slot)
		if slot.kind == 1:
			stock.y += clampi(int(g.get("left",0)),0,int(g.mag))
			var loading:=int(slot.rec.get("loading",0))
			# Native JF-120 also removes a spare as soon as reloading starts.
			if loading==0 and float(g.get("reload",0.))>0.:
				loading = int(g.mag)
				if int(g.spare)==0: loading -= int(slot.rec.get("short",0))
			stock.y += loading
	return stock

static func _room(slot: Dictionary) -> int:
	var g:Dictionary = slot.gun
	# Do not modify a reserve underneath the native reload transaction.
	if float(g.get("reload",0.)) > 0. or int(slot.rec.get("loading",0)) > 0: return 0
	if slot.direct: return maxi(0,int(g.mag)-maxi(0,int(g.left)))
	return maxi(0,int(slot.capacity)-_reserve(slot))

static func room(w) -> Vector2i:
	var space := Vector2i.ZERO
	for slot in _barrels(w): space[slot.kind] += _room(slot)
	return space

static func add(w, stock:Vector2i) -> Vector2i:
	var taken := Vector2i.ZERO
	if not is_instance_valid(w): return taken
	var pending:Dictionary=w.get_meta(TRACK,{})
	var slots:=_barrels(w)
	# Magazines are side-specific. Prioritise an empty hand over a loaded
	# hand, then repeat for pylons. Keep equal priorities deterministic.
	for slot in slots:
		# Hands first. Then empty outer / inner guns, then loaded ones.
		var loaded_penalty:int = 4 if slot.hand>=0 else 8
		slot.priority = slot.key + (loaded_penalty if int(slot.gun.get("left",0))>0 else 0)
		if slot.hand<0: slot.priority+=4
	slots.sort_custom(func(a,b):return a.priority<b.priority)
	for slot in slots:
		var k:int = slot.kind
		var n := mini(stock[k]-taken[k],_room(slot))
		if n <= 0: continue
		var g:Dictionary = slot.gun
		if slot.direct:
			# Preserve the existing cooldown, selection and projectiles in flight.
			g.left += n
			taken[k] += n
			continue
		var rounds := _reserve(slot)+n
		# Store the shortfall in the last magazine only. Neither the currently
		# loaded magazine nor the player's AP/HE/CAN selector is changed.
		var mags := ceili(float(rounds)/float(g.mag))
		g.spare = mags
		pending[slot.key] = {"root":slot.root,"short":mags*int(g.mag)-rounds,"prev":mags,"loading":0}
		taken[k] += n
	if taken != Vector2i.ZERO and not pending.is_empty(): w.set_meta(TRACK,pending)
	return taken

static func tick(w) -> void:
	if not is_instance_valid(w) or not w.has_meta(TRACK): return
	var pending:Dictionary=w.get_meta(TRACK)
	var keep := false
	for slot in _barrels(w):
		var g:Dictionary = slot.gun
		var m:Dictionary = slot.rec
		if m.is_empty(): continue
		var size := int(g.mag)
		# Empty, selected secondary barrels lack the usual auto-reload path.
		# Start the stock hand animation. Pylons already do this themselves.
		if slot.active and slot.hand >= 0 and slot.kind == 1 and int(g.left)==0 and int(g.spare)>0 and float(g.reload)<=0. and m.loading==0 and w.has_method("start_reload"):
			w.start_reload(slot.hand,"empty")
		if int(g.spare) < int(m.prev) and m.loading==0:
			m.loading = size
			m.before = int(g.left)
			if int(g.spare)==0:
				m.loading -= int(m.short)
				m.short = 0
		elif m.loading>0 and float(g.reload)<=0.:
			if not slot.active and int(g.left)==int(m.before):
				# Switching barrels during reload cancels the animation and clears
				# its timer. Return that exact magazine once to the inactive barrel.
				if int(g.spare)==int(m.prev):
					g.spare += 1
					if int(m.prev)==0: m.short = size-int(m.loading)
			else:
				# Preserve any shot fired on the same tick the reload finished.
				g.left = maxi(0,int(g.left)-(size-int(m.loading)))
			m.loading = 0
		m.prev = int(g.spare)
		if m.prev==0 and m.loading==0: pending.erase(slot.key)
		else: keep = true
	if not keep: w.remove_meta(TRACK)
