extends "res://scripts/pilot_mech.gd"
## 0.7.10 reads movement, armour and thermal rates from data/tsf_stats.
## This optional supplement applies residual differences and the local pilot upgrades.
var _catalog:Dictionary={}
var _gen_rates: Dictionary = {}
var _gen_turn := 1.0
var _gen_armor := 1.0
var _gen_cool := 1.0
var _abm_net: Node
var _abm_models: Dictionary = {}
var _abm_id: String = ""
var _abm_leg := 1.0
var _abm_thrust := 1.0
var _abm_turn := 1.0
var _abm_tank := 1.0
var _abm_armor := 1.0
var _abm_noe := Vector2.ZERO
var _abm_noe_reference := -1.0
var _abm_haf := Vector2.ZERO
var _abm_heat_gain := 1.0
var _abm_cooling := 1.0
var _abm_hit_depth := 0
var _abm_trace := false
var _abm_coop := false
var _abm_ticks := 0
var _abm_scaled_step := false
var _abm_native_xz:=Vector2.ZERO
var _xb_spent:=false
var _xb_fitted:=false

func _xb_pod_factor()->float:
	return 1.0-0.05*clampi(int(get_meta(&"xb_pod_count",0)),0,2)

# Flight also works without the research mod. Its local pilot gets a live
# (endurance, handling) pair only while carrying a non-standard gun load.
func _xb_carry_scales()->Vector2:
	return get_meta(&"xb_carry",Vector2.ONE)

func _xb_handling_factor()->float:
	return _xb_pod_factor()*_xb_carry_scales().y

# Only a Type 99 charge or discharge owned by this pilot restricts tracking.
const XB_RAIL_GAIN := 0.2
func _xb_emitting()->bool:
	if not alive or phase!="mech":return false
	var fx=get_node_or_null("/root/Xinba/XinbaResearch/SpecialWeapons")
	if fx==null or fx.rail.is_empty():return false
	return is_instance_valid(fx.rail.player) and fx.rail.player==self

func _zoom_sens()->float:
	var gain:=super._zoom_sens()
	if _xb_emitting():return gain*XB_RAIL_GAIN
	if not _abm_local() or not alive:return gain
	if _xb_heavy_carried():return gain*0.7
	return gain

func _xb_heavy_carried()->bool:
	# A dropped weapon can retain its selected gun and chamber in both
	# livery and guns.arms. An empty magazine or holster is not a drop.
	var weapons: Variant = get_parent().get("weapons")
	if not is_instance_valid(weapons) or not is_instance_valid(weapons.get("model")):return false
	for side in 2:
		if not weapons.hand_gun_out(side) and weapons._rifle_type(side) in ["rail99","oth1200"]:
			return true
	return false

const XB_SHIELD_SECONDS:=5.0
var _xb_guard_left:=0.0
var _xb_arm:=""
var _xb_guard_bound:=false

func _xb_bind_interceptor(sc,guard)->void:
	if guard.has_method("_xb_protected"):guard.xb_bound=true

func _xb_bind_shield(sc,guard)->void:
	_xb_guard_bound=true
	_xb_bind_interceptor(sc,guard)
	var l=sc.get("lasers")
	if is_instance_valid(l) and "xb_bound" in l:l.xb_bound=true

func _xb_side(sc)->String:
	var w=sc.get("weapons")
	if is_instance_valid(w) and w.shield_arm in [0,1]:
		return "l_arm" if w.shield_arm==0 else "r_arm"
	if _xb_arm!="":return _xb_arm
	var model=sc.get("player_model")
	if is_instance_valid(model):
		var side=str(model.livery.get("shield_side",""))
		if side in ["left","right"]:return "l_arm" if side=="left" else "r_arm"
	return ""

func _xb_cocoon_guard()->bool:
	if not has_meta(&"xb_cocoon_active") or not alive or phase!="mech" or not is_inside_tree():return false
	var sc=get_parent()
	return sc==get_tree().current_scene and sc.get("player")==self

func _xb_cocoon_spend()->bool:
	if not _xb_cocoon_guard():return false
	var c=get_node_or_null("/root/Xinba/XinbaResearch/Cocoon")
	return is_instance_valid(c) and c.spend(self)

func _xb_cocoon_fort(what:String)->bool:
	if not _xb_cocoon_guard():return false
	var tag:=what.strip_edges().to_upper()
	return (tag in ["FORT","FORT_SLAP","FORT_ACID","FORT_STAB"] or "FORT-CLASS" in tag or "FORT CLASS" in tag or "要塞级" in tag or "要塞級" in tag) and _xb_cocoon_spend()

func _xb_laser(what:String)->bool:
	if not alive:return false
	var tag:=what.to_lower()
	if not ("laser" in tag or "光线" in tag or "光線" in tag or "激光" in tag or "レーザー" in tag):return false
	if _xb_cocoon_spend():return true
	if not _abm_local():return false
	if _xb_spent:return _xb_guard_left>0.
	var sc=get_parent()
	var guard=sc.get("shield")
	if not is_instance_valid(guard) or guard.ripped or not (guard.fitted() or (_xb_fitted and guard.melted)):return false
	return _xb_consume(guard,sc)

func _xb_consume(guard,sc)->bool:
	if _xb_cocoon_spend():return true
	if _xb_spent:return _xb_guard_left>0.
	_xb_arm=_xb_side(sc)
	var loss:=float(parts.get(_xb_arm,0.))
	if loss<=0.:return false
	_xb_spent=true
	_xb_guard_left=XB_SHIELD_SECONDS
	if guard.fitted() and is_instance_valid(sc.player_model):guard.melt(sc.player_model,pos)
	guard.melted=true
	guard.blocking=false
	if is_instance_valid(sc.get("weapons")):sc.weapons.shield_melted=true
	# A generic arm hit would spill 25% into the pylon. This is a fixed
	# component loss. Notify the same damage listeners without that spill.
	parts[_xb_arm]=0.
	damaged.emit(_xb_arm,loss)
	_xb_hold_laser(sc)
	if _abm_trace:print("ABM shield lost ",_xb_arm," ",parts)
	return true

func _xb_hold_laser(sc)->void:
	var l=sc.get("lasers")
	if not is_instance_valid(l):return
	l._charging=false
	l._charge_t=0.
	l.charge=0.
	l._firing=false
	l._shot_id=-1
	l._aim_id=-1
	l.level=0
	l._lvl_hold=0.
	l.in_sight=false
	l.seen_by=-1

func _xb_guard_tick(dt:float)->void:
	var sc=get_parent()
	if _xb_guard_left>0.:
		_xb_guard_left=maxf(0.,_xb_guard_left-dt) if alive and _abm_local() else 0.
		if _xb_guard_left>0.00001:
			_xb_hold_laser(sc)
		else:
			_xb_guard_left=0.
		return
	if _xb_spent or not alive or _xb_cocoon_guard() or not _abm_local():return
	var guard=sc.get("shield")
	if not is_instance_valid(guard):return
	if _xb_fitted and guard.melted and not guard.ripped:
		_xb_consume(guard,sc)
		return
	_xb_fitted=guard.fitted()
	if _xb_fitted:
		_xb_arm=_xb_side(sc)
		if not _xb_guard_bound:_xb_bind_shield(sc,guard)

func kill(what:String)->void:
	if _xb_cocoon_fort(what) or _xb_laser(what):return
	super.kill(what)

var _abm_previous_xz := Vector2.ZERO

func abm_start(net: Node, profiles: Dictionary, requested: String, spec:Dictionary={}) -> void:
	_catalog=spec
	_abm_net = net
	_abm_models = profiles
	_abm_trace = "--abm-log" in OS.get_cmdline_user_args()
	var pilot := get_node_or_null("/root/Xinba/XinbaResearch")
	_abm_coop = pilot != null and pilot.get("started") == true and pilot.get("cooperates") == true
	_abm_select(requested)

func _abm_select(id: String) -> void:
	if _abm_id == id:
		return
	_xb_set_speed(false)
	_abm_id = id
	var generation:=int(_catalog.get("roster",{}).get(id,{}).get("generation",0))
	_xb_roll_rate=1.3 if id=="f47" else (1.2 if generation==3 else (1.1 if generation==2 else 1.0))
	_gen_rates = _catalog.get("generations",{}).get(_catalog.get("roster",{}).get(id,{}).get("rules",""),{})
	var profile: Dictionary = _abm_models.get(id,{})
	var before_speed:=float(profile.get("noe_cruise",0.))
	var pilot := get_node_or_null("/root/Xinba/XinbaResearch")
	# Only re-read the fitted traits on a change of chassis.
	var perks:Array=_catalog.get("roster",{}).get(id,{}).get("perks",[])
	if is_instance_valid(pilot) and is_instance_valid(pilot.get("account")):
		var book=pilot.account
		perks=book.fleet.balance.roster.get(book.key_for(id),{}).get("perks",perks)
	_xb_impact_factor=.75 if "carbon_blade" in perks else (.90 if "contact" in perks else 1.)
	if pilot != null and pilot.has_method("apply_profile"):
		profile = pilot.call("apply_profile",id,profile)
	_xb_speed_ratio=float(profile.get("noe_cruise",0.))/before_speed if before_speed>0. else 1.
	var tsa_traits:Dictionary=_catalog.get("tsa_special",{}).get(id,{})
	_xb_tsa_scale=float(tsa_traits.get("scale",1.))
	_xb_tsa_relief=float(tsa_traits.get("heavy_delta",0.))
	_xb_speed_ratio*=_xb_tsa_scale
	_abm_leg = float(profile.get("leg",1.0))
	_abm_thrust = float(profile.get("thrust",1.0))
	_abm_turn = float(profile.get("turn",1.0))
	_abm_tank = float(profile.get("fuel",1.0))
	_abm_armor = float(profile.get("armor",1.0))
	_abm_noe = Vector2(float(profile.get("noe_cruise",0.0)),float(profile.get("noe_boost",0.0)))
	_abm_haf = Vector2(float(profile.get("haf_cruise",0.0)),float(profile.get("haf_boost",0.0)))
	_abm_heat_gain = float(profile.get("heat_gain",1.0))
	_abm_cooling = float(profile.get("cooling",1.0))
	if not _gen_rates.is_empty():
		var raw: Dictionary = _gen_rates
		_gen_turn = _abm_turn / float(raw.turn)
		_gen_armor = _abm_armor / float(raw.armor)
		_gen_cool = _abm_cooling / float(raw.cooling)
	if _abm_trace: print("ABM speed ",id," HAF ",_abm_haf," NOE ",_abm_noe," heat ",_abm_heat_gain)
	print("ABM player %s | legs %.3f thrust %.3f turn %.3f fuel %.3f armor %.3f" % [id,_abm_leg,_abm_thrust,_abm_turn,_abm_tank,_abm_armor])

# TSA airframes retain their stock mode limits. Only the fitted upgrades apply.
func _xb_tsa_component()->bool:
	return _abm_id=="a10k" and phase=="mech" and is_instance_valid(_abm_net) and (_abm_coop or _abm_net.call("online")==false)

var _xb_tsa_scale:=1.0
var _xb_tsa_relief:=0.0
var _xb_speed_ratio:=1.0
var _xb_native_speed:Dictionary={}
var _xb_scaled_speed:Dictionary={}
const XB_MODEL_SPEEDS:=["mv_walk","mv_run","mv_leg_jump","mv_skim","mv_hover_speed","mv_hover_top"]
const XB_TSA_SPEEDS:=["mv_tsa_walk","mv_tsa_run","mv_leg_jump","mv_tsa_speed","mv_tsa_top"]

func _xb_set_speed(active:bool)->void:
	# Initial TSF multipliers are assigned by the game *after* abm_start.
	# Apply a component on the resolved fields. This also covers the jump
	# impulse between ticks and re-binds after a native movement reset.
	if not active or is_equal_approx(_xb_speed_ratio,1.0):
		if _xb_native_speed.is_empty():return
		for field in _xb_native_speed:
			if is_equal_approx(float(get(field)),float(_xb_scaled_speed[field])):
				set(field,_xb_native_speed[field])
		_xb_native_speed.clear()
		_xb_scaled_speed.clear()
		return
	for field in (XB_TSA_SPEEDS if _abm_id=="a10k" else XB_MODEL_SPEEDS):
		var current:=float(get(field))
		if _xb_scaled_speed.has(field) and is_equal_approx(current,float(_xb_scaled_speed[field])):continue
		_xb_native_speed[field]=current
		_xb_scaled_speed[field]=current*_xb_speed_ratio
		set(field,_xb_scaled_speed[field])

func _abm_local() -> bool:
	return _abm_id not in ["a10","a10k"] and is_instance_valid(_abm_net) and (_abm_coop or _abm_net.call("online") == false) and phase == "mech"

# NDIV tests >=24 m/s after it integrates the final gravity step.
# The inclusive thresholds use the same airframe data as the F8 panel.
# An aircraft already too fast before this step never gets the allowance.
var _xb_touch_margin:=0.
func step(dt: float) -> void:
	var carry_heavy := false
	_xb_guard_tick(dt)
	var controlled := (_abm_local() or (_xb_tsa_relief>0. and _xb_tsa_component())) and alive and blast == 0 and latched <= 0
	if _abm_local() or (_xb_tsa_relief>0. and _xb_tsa_component()):
		var model: Variant = get_parent().get("player_model")
		if is_instance_valid(model) and model.has_method("style_id"):
			_abm_select(str(model.call("style_id")))
			carry_heavy = _xb_heavy_carried()
	# Heavy weapon speed limits are separate from missile pod handling.
	var factor:=minf(1.,0.5+float(_gen_rates.get("heavy_delta",_xb_tsa_relief))) if carry_heavy else 1.
	var pods:=_xb_handling_factor() if controlled else 1.
	# Restore the previous native velocity, even on the first frame after
	# jettison. Preserve impulses written by the game in the meantime.
	if _abm_scaled_step and controlled:
		if Vector2(vel.x,vel.z).is_equal_approx(_abm_previous_xz):
			vel.x = _abm_native_xz.x
			vel.z = _abm_native_xz.y
		else:
			controlled = false
	_abm_scaled_step = false
	if _abm_id=="a10c" and phase=="mech":
		# Stock rotary fitting reasserts TSA. Keep the A-10's ground and
		# hover limits, lifting only the NOE/HAF gate on this variant.
		# 0.7.11 gives the donor TSA its own low NOE thrust, drag and
		# disabled boost. Reset just those three values on the flying variant
		# when weapons are fitted. The stats kit supplies the TSA scale.
		if tsa_low or mv_noe_boost<=0.:
			mv_noe_thrust=NOE_THRUST*_xb_tsa_scale
			mv_noe_boost=NOE_BOOST*_xb_tsa_scale
			mv_noe_drag=NOE_DRAG/maxf(.01,_xb_tsa_scale)
		tsa_low=false
		mv_skim=float(_xb_native_speed.get("mv_run",mv_run))
		mv_hover_speed=mv_tsa_speed
		mv_hover_top=mv_tsa_top
		mv_hover_accel=mv_tsa_accel
		mv_hover_boost=mv_tsa_accel
		mv_hover_brake=mv_tsa_brake
	_xb_set_speed(_abm_local() or _xb_tsa_component())
	var before_xz := Vector2(pos.x,pos.z)
	var xb_previous_vel:=vel
	var heat_before: float = heat
	var was_locked: bool = overheated
	var testing := not _gen_rates.is_empty() and controlled and dt>0.
	var y0 := vel.y
	var yaw0 := yaw
	var was_grounded := grounded
	# These are NDIV's unmodified maximum slew rates in radians per second.
	# Only the turn integrator sees the resistance. Do not change acceleration,
	# pod or heavy movement penalties, fuel, zoom preference or future steps.
	var rail_drag:=_xb_emitting() and blast==0 and latched<=0 and hd_phase==0 and dt>0.
	var base_ground:float=mv_ground_turn
	var base_noe:float=mv_noe_turn
	if rail_drag:
		mv_ground_turn=base_ground*XB_RAIL_GAIN
		mv_noe_turn=base_noe*XB_RAIL_GAIN
	if _abm_id in ["j36","f47"] and controlled and not was_grounded and y0<0.:
		if -y0<=LAND_SAFE*float(_gen_rates.get("landing",1.))+.00001:
			# F-47 still gains nearly a full gravity tick at 200 km/h.
			# Preserve the existing J-36 allowance at its higher speed.
			_xb_touch_margin=clampf((G if _abm_id=="f47" else 10.)*dt,0.,1./3.6)
	super.step(dt)
	_xb_touch_margin=0.
	_xb_evasion_attitude(dt)
	if rail_drag:
		mv_ground_turn=base_ground
		mv_noe_turn=base_noe
		# A beam can start midway through a turn. Limit residual inertia too.
		if alive and phase=="mech" and blast==0 and pivot_t<0. and formation.is_empty():
			var limit:float=(HAF_TURN if haf else (base_noe if noe and not grounded else base_ground))*_load_agility()*XB_RAIL_GAIN
			var arc:=angle_difference(yaw0,yaw)
			if absf(arc)<.5 and absf(arc)>limit*dt:
				yaw=yaw0+clampf(arc,-limit*dt,limit*dt)
			yaw_rate=clampf(yaw_rate,-limit,limit)
	if testing and alive and phase=="mech" and blast==0 and hd_phase==0:
		_xb_kinematics(dt,xb_previous_vel)
		_gen_motion(dt,yaw0,y0,was_grounded)
		_gen_thermal(heat_before,was_locked,dt)
	if not is_equal_approx(pods,1.) and controlled and alive and phase=="mech" and blast==0 and latched<=0 and hd_phase==0 and pivot_t<0. and formation.is_empty() and dt>0.:
		_xb_pod_accel(dt,xb_previous_vel,pods)
	if factor<1.0 and controlled and alive and phase == "mech" and blast == 0 and latched <= 0 and dt > 0.0:
		var dxz := Vector2(pos.x,pos.z) - before_xz
		# Never scale a teleport. Vertical fall, jump, lift, heat and yaw stay native.
		if dxz.length() <= maxf(20.0, dt * 1000.0):
			_abm_native_xz=Vector2(vel.x,vel.z)
			pos.x = before_xz.x + dxz.x * factor
			pos.z = before_xz.y + dxz.y * factor
			vel.x *= factor
			vel.z *= factor
			_abm_previous_xz = Vector2(vel.x,vel.z)
			_abm_scaled_step = true
	if _gen_rates.is_empty() and (_abm_heat_gain != 1.0 or _abm_cooling != 1.0) and (_abm_local() or _xb_tsa_component()) and alive:
		_abm_thermal(heat_before,was_locked,dt)
	if _abm_trace:
		_abm_ticks += 1
		if _abm_ticks % 30 == 1:
			print("ABM tick %d %s horizontal %.4f turn %.3f prop %.4f leg %.3f thrust %.3f agility %.3f heat %.3f boost %s lock %s noe %s haf %s" % [_abm_ticks,_abm_id,Vector2(vel.x,vel.z).length(),rad_to_deg(yaw_rate),propellant,leg_factor(),thrust_factor(),_load_agility(),heat,boosting,overheated,noe,haf])

func leg_factor() -> float:
	if not _gen_rates.is_empty() and _abm_local() and (float(parts.get("l_leg",100.))<=0.) != (float(parts.get("r_leg",100.))<=0.):
		return (1.-float(_gen_rates.leg_loss))*_abm_leg
	return super.leg_factor() * (_abm_leg if _abm_local() else 1.0)

func _base_thrust() -> float:
	return super._base_thrust() * (_abm_thrust if _abm_local() else 1.0)

func _load_agility() -> float:
	var pods:=_xb_handling_factor() if _abm_local() or _xb_tsa_component() else 1.
	if not _gen_rates.is_empty() and _abm_local() and not haf:
		# Native move.noe_turn is capped at 2x. Apply only the missing fraction in NOE.
		var residual:=float(_gen_rates.get("noe_turn_residual",1.)) if noe and not grounded else 1.
		return super._load_agility()*_gen_turn*pods*residual
	return super._load_agility() * (_abm_turn if _abm_local() or _xb_tsa_component() else 1.0)*pods

# Scale the speed gained this step only. The old whole-velocity multiplier
# also cut top speed. Keep braking, knockback, gravity and jump impulses intact.
func _xb_pod_accel(dt:float,before:Vector3,pods:float)->void:
	var flat:=Vector2(vel.x,vel.z)
	var gain:=flat.length()-Vector2(before.x,before.z).length()
	if gain<=0. or gain>dt*550.:return
	var penalty:=flat.normalized()*gain*(1.-pods)
	vel.x-=penalty.x
	vel.z-=penalty.y
	pos.x-=penalty.x*dt
	pos.z-=penalty.y*dt

func _burn(amount: float) -> void:
	# Stock already accounts for tank size and the NOE burn ratio.
	if not _abm_local() and not _xb_tsa_component():
		super._burn(amount)
		return
	if not _gen_rates.is_empty():
		amount *= float(_gen_rates.fuel) * float(_gen_rates.get("burn_residual",1.))
		if not noe or haf:
			# The generation-specific fuel-efficiency bonus was NOE-only.
			amount *= .0005/float(_gen_rates.get("generation_burn",_gen_rates.burn))
	super._burn(amount/(_abm_tank*_xb_carry_scales().x))

var _xb_impact_factor:=1.
var _xb_crashing:=false

# Native crash() supplies its own terrain-dependent title. Keep thresholds,
# speed, knockback, callbacks and forced destruction entirely native.
func crash(speed:float,what:String)->void:
	if _xb_cocoon_fort(what):return
	var prior:=_xb_crashing
	_xb_crashing=true
	super.crash(speed,what)
	_xb_crashing=prior

func _xb_impact(part:String,what:String,from_dir:Vector3)->bool:
	if _xb_crashing:return true
	var tag:=what.strip_edges().to_upper()
	if tag=="IMPACT":return part in ["legs","l_leg","r_leg"]
	# A direct collision with a Grappler has an incoming vector. Its claws,
	# swipe and slam share the class name but use an undirected damage call.
	if tag=="GRAPPLER-CLASS":return not from_dir.is_zero_approx()
	if tag.begins_with("COLLISION:"):return true
	return tag in [
		"CRASHED INTO THE HERD","DESTROYER-CLASS","DESTROYER-CLASS CHARGE",
		"GRAPPLER-CLASS CONTACT","DESTROYER-CLASS CONTACT","GRAPPLER BODY CONTACT",
		"CLIPPED BY A DESTROYER-CLASS","TRAMPLED BY A DESTROYER-CLASS",
		"RAMMED","TSF COLLISION","COLLISION","GROUND COLLISION","SEA COLLISION",
		"POLE STRIKE","TREE STRIKE","WALL STRIKE","CABLE STRIKE","BUILDING STRIKE",
		"SLAMMED INTO THE GROUND","FALL"
	]

func take_damage(part: String, amount: float, what: String, from_dir := Vector3.ZERO) -> void:
	if amount>0.0 and (_xb_cocoon_fort(what) or _xb_laser(what)):return
	# A back hit can recurse into a jump unit. Only scale the initial hit.
	var applied := amount
	if _abm_hit_depth == 0 and (_abm_local() or _xb_tsa_component()):
		if _gen_rates.is_empty():
			applied /= _abm_armor
		else:
			# Keep the native torso gauge. Only convert directional effective HP.
			# Jump units and limbs retain the stock component HP of sheet 2.
			applied /= _gen_armor
			if part=="torso":
				var frontal := from_dir.length_squared()>.00001 and flat_forward().dot(from_dir.normalized())>.35
				applied *= float(_gen_rates.hull)/(float(_gen_rates.front)*.60 if frontal else float(_gen_rates.side))
		if _xb_impact_factor < 1. and amount>0. and _xb_impact(part,what,from_dir):
			applied*=_xb_impact_factor
		# Keep HUD, repair, networking and component thresholds normalized.
	_abm_hit_depth += 1
	super.take_damage(part,applied,what,from_dir)
	_abm_hit_depth -= 1

func _abm_thermal(before: float, was_locked: bool, dt: float) -> void:
	# Keep the native heat gauge and lockout. Only scale sustained booster heat.
	if heat > before and boosting and not was_locked and hd_phase == 0:
		var rate: float = HEAT_RATE * (1.8 if one_jump_lost() else 1.0)
		if latched > 0 and hover and absf(_axis("back","fwd","w")) + absf(_axis("left","right","d")) < 0.1:
			rate *= LOAD_HEAT
		var increment: float = rate * dt
		if heat < 100.0:
			increment = minf(heat - before,increment)
		# At the cap the base update has truncated the increment.
		# Using the full last timestep avoids asymptotically approaching 100.
		heat = minf(100.0, maxf(before,heat - increment) + increment * _abm_heat_gain)
		overheated = heat >= 99.99999
		if overheated:
			heat = 100.0
	elif heat < before:
		heat = maxf(heat - minf(before - heat,COOL_RATE * dt) * (_abm_cooling - 1.0),0.0)
		if heat <= 0.00001:
			heat = 0.0
			overheated = false

func _noe_moves(dt: float, side_raw: float, side_in: float, fwd_in: float, dodge: bool, fr: Vector3) -> Vector3:
	_abm_noe_reference = -1.0
	var native := super._noe_moves(dt,side_raw,side_in,fwd_in,dodge,fr)
	if Game.aero_trial or _abm_noe.x <= 0.0 or not _abm_local() or not alive or not noe or haf or not formation.is_empty():
		return native
	if units_cut or jump_lost or one_jump_lost() or propellant <= 0.0 or overheated or latched > 0 or grounded:
		return native
	if dodge or hd_phase != 0 or blast != 0 or _kick_t > 0.0 or pivot_t >= 0.0 or noe_ride or fwd_in < -0.05:
		return native
	# Keep the half-throttle maneuvering regime. At full throttle, smoothly
	# adjust straight-line NOE speed to its separate, lower-altitude target.
	var power := maxf(fwd_in,cruise)
	var ramp := smoothstep(0.6,1.0,power)
	if ramp <= 0.0:
		return native
	var horizontal := Vector3(vel.x,0.0,vel.z)
	var speed := horizontal.length()
	var axis := flat_forward()
	var alignment := horizontal.dot(axis)/speed if speed>1.0 else 1.0
	var control := smoothstep(0.84,0.985,alignment) * (1.0 - smoothstep(0.05,0.55,absf(side_in)))
	if control <= 0.0:
		return native
	var thrust := thrust_factor()
	var health := clampf(thrust/_abm_thrust,0.0,1.0)
	var force := (NOE_THRUST*power + (NOE_BOOST if boosting else 0.0))*thrust
	# 0.7.10 scales thrust AND drag to keep the selected dry top speed.
	# The stock step integrates both after _noe_moves returns, so remove only
	# that predicted longitudinal acceleration from the desired custom curve.
	var resistance:=NOE_DRAG
	if _xb_tsa_scale<1.:
		force=(mv_noe_thrust*power+(mv_noe_boost if boosting else 0.))*thrust
		resistance=mv_noe_drag
	if not _gen_rates.is_empty():
		var acceleration:=float(_gen_rates.noe_acc)/NOE_THRUST
		var speed_factor:=float(_gen_rates.noe_cruise)/sqrt(NOE_THRUST/NOE_DRAG)
		if _abm_id=="j36":
			force=(mv_noe_thrust*power+(mv_noe_boost if boosting else 0.))*thrust
			resistance=mv_noe_drag
		else:
			force*=acceleration
			resistance*=acceleration/(speed_factor*speed_factor)
	var nominal := sqrt(force/resistance)
	var target := lerpf(nominal,(_abm_noe.y if boosting else _abm_noe.x)*health,ramp)
	# The parent assigns _noe_ref after this call. Carry the current target
	# across that assignment only when the straight-line controls fully apply.
	if ramp >= 1.0 and control >= 1.0:
		_abm_noe_reference = target
	# Add longitudinal thrust before engine integration. No direct changes to
	# position, velocity, altitude, brake, turn, formation or collision handling.
	var drag := minf(speed*speed*resistance,maxf(NOE_DRAG_MAX,force))
	if not _gen_rates.is_empty():
		# Preserve native momentum in a committed turn. Straight acceleration resumes on exit.
		if not boosting and (absf(yaw_rate)>.12 or absf(angle_difference(yaw,yaw_target))>.10):return native
		var peak:=float(_gen_rates.noe_wet_acc if boosting else _gen_rates.noe_acc)*thrust
		if _abm_id=="j36":peak/=_abm_thrust
		var needed:=clampf((target-speed)*3.75,-NOE_BRAKE,peak)
		return native+axis*(needed+drag-force)*control*ramp
	var available := (26.0 if boosting else 33.0) * health * ramp * _xb_tsa_scale
	var correction := clampf((target-speed)*0.92 + drag-force,-20.0 * ramp,available)
	return native + axis * correction * control

func _noe_overspeed(dt: float) -> void:
	# Keep the native post-dash drag and reset timer. Their reference needs
	# to match the current target, or the brake fights cruise indefinitely.
	var original := _noe_ref
	if _noe_over and hd_phase == 0 and _abm_noe_reference > 0.0:
		_noe_ref = _abm_noe_reference
	super._noe_overspeed(dt)
	_noe_ref = original
	_abm_noe_reference = -1.0

func _haf_flight(dt: float, fwd_in: float, climb: bool, sink: bool) -> Vector3:
	# Only adjust the speed reference during the high-altitude control step.
	# Native formation pacing, braking, acceleration, terrain and damage still apply.
	if not _abm_local() or _abm_haf.x <= 0.0:
		return super._haf_flight(dt,fwd_in,climb,sink)
	var saved := _abm_thrust
	if not formation.is_empty() or fwd_in < -0.1:
		_abm_thrust = 1.0
	else:
		_abm_thrust = _abm_haf.y / HAF_BOOST_SPEED if boosting else _abm_haf.x / HAF_SPEED
	var result := super._haf_flight(dt,fwd_in,climb,sink)
	_abm_thrust = saved
	if _xb_tsa_scale<1. and formation.is_empty() and fwd_in>0. and not units_cut and not jump_lost and not overheated and propellant>0.:
		var f:=flat_forward()
		var target:=_abm_haf.y if boosting else _abm_haf.x
		if target>vel.dot(f) and result.dot(f)>0.:
			result-=f*result.dot(f)*(1.-_xb_tsa_scale)
	if not _gen_rates.is_empty() and formation.is_empty() and fwd_in>.8 and not units_cut and not jump_lost and not one_jump_lost() and not overheated and propellant>0.:
		var axis:=flat_forward()
		var gap:=(_abm_haf.y if boosting else _abm_haf.x)-vel.dot(axis)
		var peak:=float(_gen_rates.haf_wet_acc if boosting else _gen_rates.haf_acc)*thrust_factor()
		if _abm_id=="j36":peak/=_abm_thrust
		if gap>0. and result.dot(axis)>0.:
			result+=axis*(minf(peak,gap/maxf(dt,.0001))-result.dot(axis))
	return result

func _gen_thermal(before:float,locked:bool,dt:float)->void:
	# Native heat/cooling includes the configured generation. Add pilot upgrades only.
	if heat>before and boosting and not locked and _abm_heat_gain!=1.:
		var mult:=1.8 if one_jump_lost() else 1.
		var gain:=float(_gen_rates.gain)*100.*dt*mult
		var extra:=maxf(heat-before-gain,0.)
		heat=minf(100.,before+extra+gain*_abm_heat_gain)
		overheated=heat>=99.99999
		if overheated:heat=100.
	elif heat<before and (locked or _gen_cool!=1.):
		var delta:=100.*dt/float(_gen_rates.recover) if locked else before-heat
		heat=maxf(0.,before-delta*_gen_cool)
		if heat<.0001:
			heat=0.
			overheated=false

func _gen_motion(dt:float,old_yaw:float,old_y:float,was_grounded:bool)->void:
	if Game.aero_trial or pivot_t>=0. or not formation.is_empty() or latched>0 or haf:return
	if noe and not grounded and not was_grounded and not units_cut and not jump_lost and not one_jump_lost() and propellant>0. and not boosting and not overheated:
		if vel.y>0. and Input.is_action_pressed("jump"):
			var rise:=float(_gen_rates.rise)
			vel.y=minf(vel.y,rise)
			if rise>34. and vel.y>33.8:vel.y=rise
		elif vel.y<0. and Input.is_action_pressed("descend") and old_y<=0.:
			var sink:=float(_gen_rates.sink)
			# Native terminal dive varies with horizontal drag. Assist only at high descent rates.
			if vel.y < -65.:
				vel.y=maxf(vel.y-maxf(0.,sink-80.)*6.75*dt*smoothstep(65.,75.,-vel.y),-sink)
	if grounded or noe:
		var arc:=angle_difference(old_yaw,yaw)
		var cap:=deg_to_rad(float(_gen_rates.ground_turn if grounded else _gen_rates.air_turn))*_gen_turn*_xb_handling_factor()
		if absf(arc)>cap*dt and absf(arc)<.11:
			yaw=old_yaw+clampf(arc,-cap*dt,cap*dt)
			yaw_rate=clampf(yaw_rate,-cap,cap)
		if noe and not grounded and not boosting and absf(arc)>.00001 and absf(arc)<.1 and Input.is_action_pressed("fwd"):
			# 60 and 70 deg/s cost different amounts of speed on the stock flight controller.
			# Reference 90-degree corner at 166 m/s, with normal thrust still active.
			var baseline:=lerpf(.99620662827,.98713242864,clampf((float(_gen_rates.air_turn)-60.)/10.,0.,1.))
			var fraction:=minf(absf(arc),cap*dt)/(PI*.5)
			var retention:=pow(float(_gen_rates.keep_speed)/baseline,1.34*fraction)
			vel.x*=retention
			vel.z*=retention

# Scale the impact sent to the native landing logic, never the airspeed tape.
func _land(vn:float,hurt:float=-1.0)->void: # (below 0: judged by vn, as the game's)
	var safe:=float(_gen_rates.get("landing",1.)) if _abm_local() else 1.
	if _abm_id in ["j36","f47"] and safe>1. and maxf(vn,hurt)<=LAND_SAFE*safe+_xb_touch_margin+.00001:
		super._land(minf(LAND_SAFE-.0001,vn/safe),minf(LAND_SAFE-.0001,hurt/safe))
		return
	super._land(vn/safe,hurt/safe)

func _xb_kinematics(dt:float,before:Vector3)->void:
	if not _gen_rates.has("landing") or not formation.is_empty() or pivot_t>=0. or latched>0:return
	if float(_gen_rates.vertical_accel)>1. and not grounded and not units_cut and not jump_lost and propellant>0. and Input.is_action_pressed("jump") and vel.y>before.y:
		# Increase positive lift acceleration only. Keep the mode's own cap.
		var gained:=vel.y-before.y
		if before.y>=0. and gained<dt*500. and not one_jump_lost():
			var ceiling:float=mv_boost_climb if boosting else mv_climb
			if noe and not boosting and not haf:ceiling=float(_gen_rates.rise)
			if vel.y<ceiling:vel.y=minf(ceiling,vel.y+gained*(float(_gen_rates.vertical_accel)-1.))
	if float(_gen_rates.braking)>=1. or not Input.is_action_pressed("back") or Input.is_action_pressed("fwd"):return
	var v:=Vector2(before.x,before.z)
	var next:=Vector2(vel.x,vel.z)
	var speed:=v.length()
	if speed<.05 or v.dot(next)<=0. or before.dot(flat_forward())<=0.:return
	var axis:=v/speed
	var forward:=next.dot(axis)
	var delta:=speed-forward
	if delta<=0. or delta>dt*550.:return
	# Distance reduction requires reciprocal deceleration. Only add to
	# active braking, never to reverse or lateral thrust.
	var extra:=minf(forward,delta*(1./float(_gen_rates.braking)-1.))
	vel.x-=axis.x*extra
	vel.z-=axis.y*extra
	pos.x-=axis.x*extra*dt
	pos.z-=axis.y*extra*dt

# Held Q/E takes its multiplier from move.roll_rate. These two separate
# manoeuvres keep the stock input, lateral kick and resource clocks.
var _xb_roll_rate:=1.0

func _pivot_step(dt:float)->void:
	if _xb_roll_rate>1.0 and pivot_t>=0.0 and absf(pivot_turn)<PI+.001 and not turn_held and is_equal_approx(pivot_len,turn_len) and _abm_local():
		pivot_len=turn_len/_xb_roll_rate-1.0e-9
	super._pivot_step(dt)

# Finish the visible 360 earlier. Keep the stock sideslip window, so bank
# steering resumes on exactly the same physics tick as an unmodified roll.
var _xb_br_time:=0.0
func _noe_attitude(dt:float,roll_in:float,up3:Vector3,climb:bool,sink:bool)->Vector3:
	if _xb_roll_rate>1.0 and br_t>=0.0 and noe and not haf and dt>0.0 and _abm_local():
		if br_t==0.0:_xb_br_time=0.0
		_xb_br_time+=dt
		var phase:=minf(BR_T-0.0001,_xb_br_time*_xb_roll_rate)
		if _xb_br_time>=BR_T-1.0e-8:phase=BR_T+1.0e-9
		br_t=maxf(0.0,phase-dt)
	else:_xb_br_time=0.0
	return super._noe_attitude(dt,roll_in,up3,climb,sink)

# Type 99 uses the same local charge/discharge window as the sight.
# Only veto a new double-tap. Held bank, pivots and active rolls stay native.
func _xb_rail_starting()->bool:
	# The pilot step precedes weapon dispatch on the opening frame.
	if not _abm_local() or not alive or not (Input.is_action_pressed("fire_l") or Input.is_action_pressed("fire_r")):return false
	var fx=get_node_or_null("/root/Xinba/XinbaResearch/SpecialWeapons")
	if not is_instance_valid(fx) or fx.rail_stock.is_empty() or not is_instance_valid(fx.guns) or fx.sc!=get_parent():return false
	var w=fx.guns
	var trigger:int=w.long_trigger()
	if trigger not in [0,1] or not Input.is_action_pressed("fire_l" if trigger==0 else "fire_r"):return false
	for i in fx.rail_stock:
		var g:Dictionary=fx.rail_stock[i].gun
		if g.left>0 and g.cool<=0. and g.reload<=0. and w.gun_ok("arms",i):return true
	return false

func _barrel_taps()->void:
	if _xb_emitting() or _xb_rail_starting():
		_qe_tap.fill(-100.)
		_qe_prev[0]=_q_key
		_qe_prev[1]=_e_key
		return
	super._barrel_taps()

# A hyperdash leaves NOE, so the native barrel timer would freeze. Add
# only the roll to the outgoing pose, not to the next flight integration.
var _xb_bank_clock:=-1.
var _xb_bank_sign:=0.
var _xb_bank_out:=0.
func _xb_cocoon_roll(direction:Vector3)->bool:
	if not _xb_cocoon_guard() or br_t>=0. or pivot_t>=0. or _xb_bank_clock>=0.:return false
	if _xb_emitting() or _xb_rail_starting():return false
	var lateral:=direction.dot(Vector3.RIGHT.rotated(Vector3.UP,yaw))
	_xb_bank_sign=1. if lateral<0. else -1.
	_xb_bank_clock=0.
	_xb_bank_out=0.
	barrel_rolls+=1
	return true

func _xb_evasion_attitude(dt:float)->void:
	if _xb_bank_clock<0.:return
	if not alive or phase!="mech" or blast!=0 or br_t>=0. or pivot_t>=0.:
		_xb_bank_clock=-1.
		return
	_xb_bank_clock+=maxf(dt,0.)
	var t:=_xb_bank_clock*maxf(1.,_xb_roll_rate)/BR_T
	if t>=1.-1e-7:
		_xb_bank_clock=-1.
		return
	var phi:=TAU*t
	_xb_bank_out=_xb_bank_sign*(phi-sin(phi))
