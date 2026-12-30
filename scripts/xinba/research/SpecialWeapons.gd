extends Node
## NDIV 0.7.10. Consume only the local gun's freshly emitted round.
## Single-player Type 99 has its own beam timer and reserve. NDIV animates each reload.
const IDS := {"EM-99":"rail99","1200mm":"oth1200"}
const RADIUS := 210.0
const OTH_DAMAGE := 240.0
const RAIL_INTERVAL := 0.25
const RAIL_CHARGE := 2.0
const RAIL_CUE_DB := 5.72
const RAIL_SAMPLES := 20
const RAIL_DAMAGE := 200.0
const RAIL_HIT_RADIUS := 25.5
var mk=preload("res://scripts/xinba/research/MkRounds.gd").new()
var coop
var gun_mix
var local_reports: Dictionary = {}
var sc
var guns
var net
var game
var hit
var effects
var grip
var fx_script
var blast: AudioStreamWAV
var shells: Array[Dictionary] = []
var verbose := false
var events := 0
var detonations := 0

func _ready() -> void:
	process_mode=PROCESS_MODE_PAUSABLE
	process_physics_priority=-120
	process_priority=1280
	net=get_node_or_null("/root/Net")
	game=get_node_or_null("/root/Game")
	verbose="--special-log" in OS.get_cmdline_user_args()
	# 0.7.10 owns the beam, terrain stop, visuals and replication.
	# The data-only maximum is 1600. The full build keeps J36-L's range.
	var registry=load("res://scripts/equipment.gd")
	if registry and "j36l" in registry.ids("guns",false):
		var beam=registry.gun("j36l").get("stats",{}).get("pj")
		if is_instance_valid(beam) and beam.get("range_m")==1600.:beam.range_m=2200.
	gun_mix=load("res://scripts/xinba/research/GunMix.gd").new()
	grip=load("res://scripts/xinba/research/Grip.gd").new()
	grip.debug=verbose
	hit=load("res://scripts/xinba/research/SpecialHit.gd").new()
	hit.variants=get_parent().tally.variants
	coop=load("res://scripts/xinba/research/Coop.gd").new()
	coop.setup(self)
	fx_script=load("res://scripts/xinba/research/SpecialFX.gd")
	blast=AudioStreamWAV.load_from_file("res://xinba".path_join("NDIV_Research/blast.wav"))
	for name in ["rail99", "rail99_charge"]:
		var cue := "rail99_charge.wav" if name=="rail99_charge" else "rail99_report.wav"
		var file:="res://xinba".path_join("NDIV_Research/"+cue)
		if not FileAccess.file_exists(file):continue
		var player:=AudioStreamPlayer.new()
		player.stream=AudioStreamWAV.load_from_file(file)
		if not player.stream:
			player.free()
			continue
		player.name="Report_"+name
		player.max_polyphony=1
		player.bus="SFX"
		# The proxy is silent. The two mastered cues use the same SFX gain.
		player.volume_db=RAIL_CUE_DB
		add_child(player)
		local_reports[name]=player
	if verbose: print("SPECIAL ready | explosion ",blast.get_length() if blast else -1.0)

func _play_report(name: String) -> void:
	if not local_reports.has(name):return
	var voice: AudioStreamPlayer=local_reports[name]
	voice.play()
	if verbose:print("REPORT ",name," bus=",voice.bus," seconds=",voice.stream.get_length()," playing=",voice.playing)

func _detach() -> void:
	coop.reset()
	grip.reset()
	_rail_clear()
	for voice in local_reports.values():voice.stop()
	rail_stock.clear()
	if is_instance_valid(guns) and guns.has_signal("fired") and guns.fired.is_connected(_shoot):
		guns.fired.disconnect(_shoot)
	if is_instance_valid(effects): effects.queue_free()
	shells.clear()
	get_parent().ammunition.flying.clear()
	get_parent().ammunition.trails.clear()
	get_parent().ammunition.clear_canisters()
	effects=null
	guns=null
	sc=null

func _physics_process(dt: float) -> void:
	var stage=get_tree().current_scene
	if not is_instance_valid(stage) or not stage.is_node_ready() or not stage.has_method("my_tsf") or not is_instance_valid(net):
		if is_instance_valid(guns) or not shells.is_empty() or is_instance_valid(effects): _detach()
		return
	if not is_instance_valid(sc) or sc!=stage or not is_instance_valid(guns) or sc.get("weapons")!=guns:
		_detach()
		sc=stage
		guns=sc.get("weapons")
		if not is_instance_valid(guns) or not guns.has_signal("fired"):return
		guns.fired.connect(_shoot)
		gun_mix.bind(guns)
	gun_mix.update(sc)
	if not get_parent().ammunition.trails.is_empty():get_parent().ammunition.trail_step(self)
	if net.online():
		if coop.poll():
			coop.inner_tick()
			_rail_step(dt)
			coop.advance(dt)
			mk.advance(self,dt)
			get_parent().ammunition.release(self,dt)
		return
	if not coop.members.is_empty():
		coop.reset()
		_rail_clear()
		rail_stock.clear()
	get_parent().ammunition.release(self,dt)
	mk.advance(self,dt)
	get_parent().ammunition.advance(self,dt)
	_rail_step(dt)
	if shells.is_empty():return
	for i in range(shells.size()-1,-1,-1):
		var shell: Dictionary=shells[i]
		var step := minf(shell.left,shell.speed*dt)
		var contact: Dictionary=hit.oth_contact(sc,shell.p,shell.dir,step)
		shell.left-=step
		shell.p=contact.point
		if not contact.ok:
			shells.remove_at(i)
		elif contact.did_hit or shell.left<=0.001:
			shells.remove_at(i)
			var result: Dictionary=hit.explode(sc,contact.point,shell.damage,RADIUS,contact.get("direct_fort"),shell.dir,-1,contact)
			if not result.ok:continue
			detonations+=1
			if is_instance_valid(effects): effects.explode(contact.point,RADIUS)
			_sound(contact.point)
			if verbose:print("SPECIAL boom ",detonations," contact=",contact.did_hit," hit=",result.hits.size()," killed=",result.kills," radius=",RADIUS," distance=",shell.start.distance_to(contact.point)," direct_fort=",contact.has("direct_fort")," forts=",result.forts)

func _sound(p: Vector3, gain:float=0.0) -> void:
	if not blast:return
	var s:=AudioStreamPlayer.new()
	var dist: float=sc.player.pos.distance_to(p)
	s.volume_db=gain+clampf(-3.0-20.0*log(1.0+dist/240.0)/log(10.0),-30.0,-3.0)
	if AudioServer.get_bus_index("SFX")>=0:s.bus="SFX"
	s.stream=blast
	sc.add_child(s)
	s.finished.connect(s.queue_free)
	s.play()

func _shoot(_calibre: float) -> void:
	gun_mix.update(sc)
	gun_mix.update.call_deferred(sc)
	if not is_instance_valid(guns) or not is_instance_valid(sc) or sc!=get_tree().current_scene:return
	# Native auxiliary primaries do not change last_slot. Never treat their
	# ordinary 36 mm rounds as the last hand weapon's special projectile.
	if guns.get("xb_aux_in_flight")==true:return
	# A special shot must never consume an earlier same-frame tracer.
	var previous= guns.get("xb_before_special")
	if previous!=null and previous>=0 and guns._tracers.size()<=previous:return
	if mk.intercept(self,_calibre):return
	if guns.get("xb_primary_120")!=true and not guns._tracers.is_empty() and is_equal_approx(_calibre,1.):
		var tr:Dictionary=guns._tracers.back()
		if guns.last_slot=="pintles":return
		if guns.last_slot=="arms" and guns.last_gun in [0,1]:
			var actual:Dictionary=guns.guns.arms[guns.last_gun]
			if actual.get("slug",false) or actual.get("calibre","")=="J36-L":return
			if not is_equal_approx(float(actual.get("cal",1.)),1.) or float(tr.get("dmg",0.))<12.:return
	if net.online():
		coop.fire()
		get_parent().fit.pair_shot(self,_calibre)
		return
	get_parent().ammunition.fire(self)
	get_parent().fit.pair_shot(self,_calibre)
	if guns.last_slot!="arms" or not guns.guns.has("arms") or not guns.get("_tracers") is Array or guns._tracers.is_empty():return
	var idx:=int(guns.last_gun)
	if idx<0 or idx>=guns.guns.arms.size():return
	var id:=str(IDS.get(str(guns.guns.arms[idx].get("calibre","")),""))
	if id.is_empty() or not is_instance_valid(sc.get("player")):return
	var t: Dictionary=guns._tracers.back()
	if not t.get("mine",false) or t.get("by",-1)!=sc.player.slot or t.get("age",-1)!=0 or t.get("dmg",0)<=0.0 or t.get("life",0)<=0.0:return
	var p: Vector3=t.start
	var dir: Vector3=t.vel.normalized()
	var speed: float=t.vel.length()
	var reach: float=t.life*speed
	var damage: float=t.dmg
	var gain:=float(guns.guns.arms[idx].get("gs",{}).get("xb_damage",1.))
	var shell:=id=="oth1200"
	var res: Dictionary
	if shell:
		damage=OTH_DAMAGE*gain
		res=hit.oth_contact(sc,p,dir,reach)
		if res.ok:shells.append({"start":p,"p":p,"dir":dir,"left":reach,"speed":speed,"damage":damage})
	elif id=="rail99":
		damage=RAIL_DAMAGE*gain
		res=_rail_begin(idx,p,dir,damage)
	else:
		res=hit.pierce(sc,id,p,dir,damage)
	if not res.ok:return
	# Preserve the stock pool's ownership. Never erase a tracer while it is being emitted.
	t.life=0.0
	t.dmg=0.0
	t.pen=0.0
	t.splash=0.0
	prepare_fx()
	if id=="rail99":return
	events+=1
	if is_instance_valid(effects):
		effects.fire(id,p,res.point,res.hits)
	if verbose:print("SPECIAL shot ",id," event=",events," side=",idx," distance=",p.distance_to(res.point)," hit=",res.hits.size()," killed=",res.kills," fx=",is_instance_valid(effects)," damage=",damage)


const RAIL_RADIUS := 1.68
const RAIL_TIME := 5.0
const RAIL_SPARES := 5
var rail: Dictionary={}
var rail_stock: Dictionary={}

# Only the firing hand holds a physical gun. Initialise from a fresh
# stock loadout once; re-binding this same gun must preserve used rounds.
func _rail_equip() -> void:
	var arms= guns.guns.get("arms",[])
	for i in arms.size():
		var g=arms[i]
		if not g is Dictionary or g.get("calibre","")!="EM-99" or g.get("ammo",0)<=0 or guns.hand_gun_out(i):
			rail_stock.erase(i)
			continue
		if rail_stock.has(i) and is_same(g,rail_stock[i].gun) and int(g.mag)==1:continue
		var fresh:bool=int(g.mag)>1 and g.left==g.mag and g.reload<=0.0
		var limit:=maxi(0,RAIL_SPARES+int(get_parent().account.carry_delta("rail99")))
		g.gs=g.gs.duplicate(true)
		g.gs.snd_fire="res://xinba/NDIV_Research/rail_trigger.wav"
		g.gs.mag=1
		g.gs.spares=limit
		g.gs.reload=10.0
		g.mag=1
		g.left=clampi(int(g.left),0,1)
		g.spare=limit if fresh else clampi(int(g.spare),0,limit)
		g.ammo=1+limit
		rail_stock[i]={"gun":g,"limit":limit,"loading":g.reload>0.0}
		if verbose:print("RAIL equip slot=",i," mag=",g.mag," spare=",g.spare," reload=",guns.reload_time(g))

func _rail_stock_sync() -> void:
	for i in rail_stock:
		var rec:Dictionary=rail_stock[i]
		var g:Dictionary=rec.gun
		if guns.hand_gun_out(i) or not is_same(g,guns.guns.arms[i]):continue
		if not rail.is_empty() and rail.idx==i:
			# Keep the cell seated until the discharge ends. During this
			# interval neither an empty-trigger nor R can start a reload.
			g.reload=0.0
			g.cool=maxf(0.0,RAIL_TIME-rail.age)
		if int(g.mag)!=1:continue
		g.spare=clampi(int(g.spare),0,rec.limit)
		g.ammo=1+rec.limit
		if verbose and (g.reload>0.0)!=rec.loading:
			print("RAIL reload ", "start" if g.reload>0.0 else "end", " spare=",g.spare," frame=",Engine.get_physics_frames())
		rec.loading=g.reload>0.0

func _process(_delta: float) -> void:
	if is_instance_valid(guns) and guns.has_method("xb_inner_flash"):
		guns.xb_flash.after_pose()
		guns.xb_world.after_frame()
		gun_mix._seat(sc)
	# NDIV restores local hull visibility on the render tick, even after ejection.
	var recovery=get_parent().recovery
	if recovery and not recovery.track.local_wreck.is_empty() and is_instance_valid(sc) and recovery.sid==sc.get_instance_id():
		if recovery.track.retired.has(recovery.track.local_wreck) and is_instance_valid(sc.player_model) and sc.player_model.visible:
			recovery.track.hide_hull(sc.player,sc.player_model)
	grip.fit(sc)
	grip.models(get_parent(),get_tree().current_scene)
	# Publish the logical stock to the HUD after native hip pooling.
	if not rail_stock.is_empty() and is_instance_valid(guns) and is_instance_valid(net) and (not net.online() or coop.active):
		_rail_stock_sync()
		# First-person arms animate after the weapon physics tick. Re-seat
		# the visible beam after recoil, look and camera changes, without extra hits.
		if not rail.is_empty() and is_instance_valid(effects) and is_instance_valid(sc) and sc==get_tree().current_scene:
			var pose:=_rail_pose(rail.idx)
			if not pose.is_empty():
				if rail.age<0.0:
					effects.rail_charge(pose.p,pose.d,RAIL_CHARGE+rail.age)
					return
				var length:float=rail.p.distance_to(rail.end)
				effects.rail_update(pose.p,pose.p+pose.d*length,RAIL_RADIUS,rail.age,RAIL_TIME,[])

func _rail_clear() -> void:
	for voice in local_reports.values():voice.stop()
	# A charged cell stays in the chamber while it is discharging. Consume
	# it here even if the owner is lost or the scene changes mid-beam.
	if not rail.is_empty():
		rail.gun.left=0
		rail.gun.cool=0.0
	rail.clear()
	if is_instance_valid(effects):effects.rail_stop()

func _rail_pose(idx: int) -> Dictionary:
	var m=sc.get("player_model")
	var root=game.get("world_root") if is_instance_valid(game) else null
	if not is_instance_valid(m) or not is_instance_valid(root) or idx>=m.rifles.size() or not is_instance_valid(m.rifles[idx]):return {}
	# FPArms.muzzle is already expressed in simulation coordinates, unlike the external model.
	var fp=sc.get("fp_arms")
	var chase=sc.get("chase_view")
	if is_instance_valid(fp) and fp.is_visible_in_tree() and not (is_instance_valid(chase) and chase.visible) and fp.has_method("muzzle"):
		var rifles=fp.get("_rifle")
		if rifles is Array and idx<rifles.size() and is_instance_valid(rifles[idx]) and rifles[idx].is_visible_in_tree():
			var tip:Vector3=fp.muzzle("arms",idx,false)
			var dir:Vector3=-(root.global_basis.inverse()*rifles[idx].global_basis.z).normalized()
			if tip.is_finite() and not dir.is_zero_approx():return {"p":tip,"d":dir}
	return {"p":root.to_local(m.rifle_muzzle(idx,false)),"d":(root.global_basis.inverse()*m.rifle_bore(idx)).normalized()}

func _rail_quiet_proxy()->void:
	# The native rifle also requests a 36 mm casing sound on its fired
	# callback. Suppress only the just-created clank for this proxy shot.
	for voice in gun_mix.voices:
		if not is_instance_valid(voice) or not voice.playing or not voice.stream:continue
		if voice.stream.resource_path.begins_with("res://audio/sfx/ac36_clank_") and voice.get_playback_position()<.045:
			voice.stop()

func _rail_begin(idx: int, p: Vector3, d: Vector3, damage: float) -> Dictionary:
	var pose := _rail_pose(idx)
	var g: Dictionary=guns.guns.arms[idx]
	var origin: Vector3=pose.get("p",p)
	var direction: Vector3=pose.get("d",d)
	# One uninterrupted aiming restriction. Negative age is the charge phase.
	rail={"age":-RAIL_CHARGE,"p":origin,"dir":direction,"damage":damage,"due":{},"sample":0,
		"idx":idx,"gun":g,"player":sc.player,"end":origin,"bodies":0,"released":false,
		"start_frame":Engine.get_physics_frames()}
	_rail_quiet_proxy()
	_rail_quiet_proxy.call_deferred()
	_play_report("rail99_charge")
	g.cool=RAIL_TIME+RAIL_CHARGE
	g.left=1
	if verbose:print("RAIL charge frame=",rail.start_frame," spare=",g.spare)
	return {"ok":true,"point":origin,"ids":[],"hits":[],"kills":0}

func _rail_span(p:Vector3,d:Vector3) -> Dictionary:
	# Track the current ground stop between pulses without applying extra damage.
	var r:Dictionary={"ok":true,"point":p+d*hit.RAIL_RANGE,"ids":[],"hits":[],"kills":0}
	hit._clip(get_node("/root/Terrain"),p,r.point,r)
	return r

func _rail_trace(a:Dictionary,damage:float,owner:int=-1)->Dictionary:
	var res:Dictionary={}
	# Quantise on shot time. A fire-rate upgrade must not add beam pulses.
	while a.sample<RAIL_SAMPLES and a.age+0.000001>=a.sample*RAIL_INTERVAL:
		var t:float=a.sample*RAIL_INTERVAL
		res=hit.rail_volume(sc,a.p,a.dir,damage,RAIL_HIT_RADIUS,t,RAIL_INTERVAL,a.due,owner)
		if not res.ok:return res
		a.sample+=1
		if verbose:print("RAIL pulse frame=",Engine.get_physics_frames()," index=",a.sample," age=",t," owner=",owner," killed=",res.kills)
	return _rail_span(a.p,a.dir) if res.is_empty() else res

func _rail_emit()->void:
	var res:Dictionary=_rail_span(rail.p,rail.dir) if net.online() else _rail_trace(rail,rail.damage)
	if not res.ok:
		_rail_clear()
		return
	rail.end=res.point
	rail.bodies+=res.ids.size()
	if not rail.released:
		rail.released=true
		events+=1
		if local_reports.has("rail99_charge"):local_reports.rail99_charge.stop()
		_play_report("rail99")
		if is_instance_valid(effects):effects.fire("rail99",rail.p,rail.end,[])
		if verbose:
			print("RAIL on frame=",Engine.get_physics_frames()," diameter=",2*RAIL_RADIUS," hit_diameter=",2*RAIL_HIT_RADIUS," left=",rail.gun.left)
			print("SPECIAL shot rail99 event=",events," side=",rail.idx," distance=",rail.p.distance_to(rail.end)," hit=",res.hits.size()," killed=",res.kills," fx=",is_instance_valid(effects)," damage=",rail.damage)
	if is_instance_valid(effects):effects.rail_update(rail.p,rail.end,RAIL_RADIUS,rail.age,RAIL_TIME,res.hits)

func _rail_step(dt: float) -> void:
	_rail_equip()
	if not rail.is_empty():
		var idx: int=rail.idx
		var pose := _rail_pose(idx)
		if not is_instance_valid(sc.player) or not is_instance_valid(rail.player) or sc.player!=rail.player or not sc.player.alive or not rail_stock.has(idx) or not is_same(rail_stock[idx].gun,rail.gun) or pose.is_empty():
			_rail_clear()
		else:
			if rail.start_frame!=Engine.get_physics_frames():rail.age+=dt
			if absf(rail.age)<0.000001:rail.age=0.0
			rail.p=pose.p
			rail.dir=pose.d
			if rail.age>=RAIL_TIME-0.000001:
				var g: Dictionary=rail.gun
				if verbose:print("RAIL off frame=",Engine.get_physics_frames()," duration=",rail.age," contacts=",rail.bodies," samples=",rail.sample)
				_rail_clear()
				g.reload=0.0
				if g.spare>0 and g.left==0:guns.start_reload(idx,"empty")
			elif rail.age>=0.0:
				_rail_emit()
	_rail_stock_sync()


func prepare_fx() -> void:
	if not is_instance_valid(effects) and is_instance_valid(game):
		var world=game.get("world_root")
		if is_instance_valid(world):
			effects=fx_script.new()
			world.add_child(effects)
