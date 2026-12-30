extends "res://scripts/aux_pylons.gd"
## 0.7.10 calls Weapons.shoot_aux *before* it debits the gun and sets firing.
## Present a separate feed to that native tick. GunFit commits real 120 mm
## rounds only after successful spawn/relay. Never let it consume a 36 mm round.
var xb_bound:=false # the game's own arms until GunFit binds a Type-94 Phase 3's
var _main:=[{},{}]
var _feed:=[{},{}]
func _tick_reload(g:Dictionary,dt:float)->void:
	if xb_bound and g.get("mod","")=="amws120" and float(g.get("reload",0.))>3.:
		g.reload=3.-.00001
	super._tick_reload(g,dt)

func tick(dt:float,held:Array,live:bool)->void:
	if not xb_bound:
		super.tick(dt,held,live)
		return
	# The bay replaces the actor on a render frame. Until Weapons binds
	# the new AuxPylons, even the native stowed pose touches the old nodes.
	if not is_instance_valid(model) or model.is_queued_for_deletion() or not model.is_inside_tree():
		return
	if not is_instance_valid(w) or not is_instance_valid(w.model) or w.model!=model or not is_same(arms,model.style_state.get("aux")):
		return
	w.aux_mode="auto" if w.pintle_auto else "fwd"
	if not w.xb_inner(0) and not w.xb_inner(1):
		super.tick(dt,held,live)
		return
	var n:=mini(2,mini(arms.size(),guns.size()))
	var mask:=0
	var frame:=Engine.get_physics_frames()
	for j in n:
		if not w.xb_inner(j):continue
		var main:Dictionary=guns[j]
		if not main.has("alt") or not main.alt.get("slug",false):continue
		var sub:Dictionary=main.alt
		if not is_same(_main[j],main):
			_main[j]=main
			_feed[j]=main.duplicate(false)
		var feed:Dictionary=_feed[j]
		feed.xb_feed120=true
		feed.alt=sub
		feed.rate=sub.rate
		feed.mag=sub.mag
		feed.ammo=sub.ammo
		feed.left=sub.left
		feed.spare=0
		feed.reload=0.
		# Manual pairs keep the normal same-side trigger. In AUTO, let the
		# native arm decide independently about line of sight, friendlies,
		# arc and target. Respect the same cooldown across both modes.
		var ready:bool=w.pintle_auto and sub.left>0 and int(sub.get("xb_next",0))<=frame
		feed.cool=0. if ready else 1.
		if float(main.get("reload",0.))>0.:_tick_reload(main,dt)
		main.cool=maxf(0.,float(main.get("cool",0.))-dt)
		guns[j]=feed
		mask|=1<<j
	super.tick(dt,held,live)
	for j in n:
		if mask&(1<<j):guns[j]=_main[j]
	# With staggered cooldowns or an empty outer gun, a held trigger must
	# still reach the inner 120 mm. GunFit checks readiness per barrel,
	# including an existing same-frame shot from the outer fired signal.
	if not live or w.pintle_auto or not w.use_pintles or not is_instance_valid(w.xb_pilot):return
	var host=w.xb_pilot.get_node_or_null("SpecialWeapons")
	if not is_instance_valid(host) or host.guns!=w:return
	for i in mini(2,held.size()):
		if held[i]:w.xb_pilot.fit._extra_shot(host,i)
