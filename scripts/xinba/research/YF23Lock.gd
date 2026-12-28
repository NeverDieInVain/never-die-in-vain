extends "res://scripts/missile_lock.gd"
## Only the shooter knows which candidate the stock seeker is tracking.
## Never edit a shared rack/gun config, a projectile or a remote pilot.
const STEALTH_SECONDS:=6.
var _xb_normal_cfg:RefCounted
var _xb_target_cfg:RefCounted

func _init(weapons):
	super(weapons)

func _xb_restore()->void:
	if not _xb_target_cfg:return
	if cfg==_xb_target_cfg:cfg=_xb_normal_cfg
	_xb_normal_cfg=null
	_xb_target_cfg=null

func _pick()->void:
	_xb_restore()
	super._pick()
	# Twelve 60 Hz steps sum just below 0.2 in binary floating point.
	var pod=w.get("pauldron")
	if cand!=null and pod!=null and pod.id in ["pod16","mltms18"] and pk==pod.pk:
		cand_t=maxf(cand_t,1.e-9)
	if not (cand is RemotePilot) or not is_instance_valid(cand):return
	var body=cand.get("model")
	if not is_instance_valid(body) or not body.has_method("style_id"):return
	# Evaluate the target, never the shooter's own stealth rating.
	var xp=w.get("xb_pilot")
	if not is_instance_valid(xp) or "stealth" not in xp.attack_bonus.perks_for(body.style_id()):return
	if cfg==null or cfg.get_script()==null:return
	_xb_normal_cfg=cfg
	_xb_target_cfg=cfg.get_script().new()
	for prop in cfg.get_script().get_script_property_list():
		if prop.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			_xb_target_cfg.set(prop.name,cfg.get(prop.name))
	_xb_target_cfg.set("time_s",STEALTH_SECONDS)
	cfg=_xb_target_cfg
	# Native 1/60 steps sum to 5.99999999999998 after 360 frames.
	# Keep the full 6.0 s threshold and guard that boundary from rounding.
	cand_t=maxf(cand_t,1.e-9)

func tick(dt:float,ok:bool)->void:
	super.tick(dt,ok)
	if _xb_target_cfg and (cfg!=_xb_target_cfg or not is_instance_valid(cand)):_xb_restore()

func _xb_aim(t,hh:float)->Vector3:
	if t is Dictionary and t.has("seeker"):return t.seeker._aim(t)
	return super._at(t,hh)

func draw(hud:Object,f:Object,w0:float,h:float)->void:
	var rack=w.get("pauldron")
	# Native HUD delegates painting to a separate canvas. Let the cue canvas
	# paint our seeker on its own draw pass, preserving all other stock sights.
	if rack!=null and rack.has_method("xb_owns_hud") and rack.xb_owns_hud() and pk==rack.pk and holds(0):return
	super.draw(hud,f,w0,h)
