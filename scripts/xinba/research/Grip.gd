extends RefCounted
## NDIV 0.7.9 | independent cockpit and exterior supports.
const FITS:={
	"t87s":[Vector3(-.56,-.64,-3.70),1.046764,0.],
	"amws21s":[Vector3(-.58,-.34,-5.05),1.046764,0.],
	"jf120":[Vector3(-.77,-.14,-3.36),1.49,1.02],
	"oth1200":[Vector3(-.61,-.21,-3.18),1.50,1.17],
	"rail99":[Vector3(-.76,-.40,-3.71),1.44,.98],
	"mk57":[Vector3(-.82,-.03,-4.57),1.43,.97]
}
var prior:Dictionary={}
var sample:=0
var debug:=false
func reset()->void:
	for entry in prior.values():
		var n=entry[0]
		if is_instance_valid(n) and n.transform.is_equal_approx(entry[1]):n.transform=entry[2]
	prior.clear()
func _apply(n:Node3D,world:Transform3D)->void:
	var old:=n.transform
	n.global_transform=world
	prior[n.get_instance_id()]=[n,n.transform,old]

func fit(sc)->void:
	reset()
	if not is_instance_valid(sc) or not sc.is_inside_tree():return
	var fp=sc.get("fp_arms")
	if not is_instance_valid(fp) or not fp.is_visible_in_tree():return
	if is_instance_valid(sc.get("sword")) and sc.sword.drawn and sc.sword.dual():
		_fit_j20_handles(sc,fp)
		return
	if not fp.get("_two_gun"):return
	var model=sc.get("player_model")
	if not is_instance_valid(model):return
	var key:String=str(model.livery.get("rifle",""))
	if not FITS.has(key) or fp._rifle.size()<2 or fp._fore.is_empty() or fp._own_pose.is_empty():return
	var gun=fp._rifle[1]
	var arm=fp._fore[0]
	var pose=fp._own_pose[0].get("support",[])
	if pose.is_empty() or not is_instance_valid(arm) or not is_instance_valid(gun):return
	var palm=pose[0]
	if not is_instance_valid(palm) or not palm.is_visible_in_tree() or not arm.is_visible_in_tree() or not gun.is_visible_in_tree():return
	if not palm.mesh or not arm.mesh:return
	var lens:Transform3D=gun.global_transform
	var relative:Transform3D=lens.affine_inverse()*palm.global_transform
	var center:Vector3=palm.get_aabb().get_center()
	var target:Vector3=FITS[key][0]
	# Roll the forearm about its native elbow so the wrist travels
	# exactly as far as the support palm on the separate cockpit rig.
	var travel:Vector3=FP_TRAVEL[key]
	target+=travel
	var drift:float=(relative*center).distance_to(target)
	if not is_finite(drift):return
	var pipe:Transform3D=arm.global_transform
	var bounds:AABB=arm.get_aabb()
	var span:float=pipe.basis.z.length()*bounds.size.z
	if span<2.5 or span>12.0:return
	# Change only the wrist end of the forearm. The elbow remains at the native IK result.
	var dir:=pipe.basis.z.normalized()
	var sign_at:=1. if dir.dot(lens*target-pipe.origin)>0.0 else -1.
	var elbow:float=bounds.position.z if sign_at>0. else bounds.end.z
	var oldz:=pipe.basis.z
	var cut:=minf(span*.23,FITS[key][2])
	pipe.basis.z*=1.-cut/span
	pipe.origin+=(oldz-pipe.basis.z)*elbow
	var pivot:=pipe*Vector3(0,0,elbow)
	var length:=bounds.size.z*sign_at
	var full:=pipe.basis.z*length
	var desired:=full+lens.basis*travel
	if desired.length()<1.:return
	pipe.basis=Basis(Quaternion(full.normalized(),desired.normalized()))*pipe.basis
	pipe.basis.z=desired/length
	pipe.origin=pivot-pipe.basis.z*elbow
	_apply(arm,pipe)
	var size:float=FITS[key][1]
	relative.basis=relative.basis.orthonormalized().scaled(Vector3.ONE*size)
	relative.origin=target-relative.basis*center
	_apply(palm,lens*relative)
	sample+=1
	if debug and sample%60==1:print("COCKPIT ",key," ",sample," shift=",drift," span=",span," end=",sign_at," gap=",(pipe*Vector3(0,0,bounds.end.z if sign_at>0 else bounds.position.z)).distance_to(lens*target))

var articulated:Array=[]
func restore_links()->void:
	for socket in _a97_visible:
		if is_instance_valid(socket):socket.hide()
	_a97_visible.clear()
	for entry in articulated:
		var n=entry[0]
		if is_instance_valid(n) and n.transform.is_equal_approx(entry[1]):n.transform=entry[2]
	articulated.clear()

func _pose_link(n:Node3D,xf:Transform3D)->void:
	var before:=n.transform
	n.global_transform=xf
	articulated.append([n,n.transform,before])

# The shoulder contacts are in the moving torso's coordinate system.
# Stock coordinates are in the weapon mesh, including the two stock-sized supports.
const REST:={
	"m78":Vector3(2.4147,2.6055,-0.186),
	"f47":Vector3(2.9307,2.6406,-0.2243),
	"f15actv":Vector3(2.9480,2.7999,-0.2863),
	"su57_022":Vector3(3.5379,2.9085,-0.0977),
	"j8":Vector3(2.9716,3.6848,-0.4406),
	"fc31":Vector3(3.5188,3.5909,0.0434),
	"t94p3":Vector3(2.35,4.24,0.0),
	"j8f":Vector3(2.9142,3.7905,-0.7601),
	"j9":Vector3(1.6904,4.5807,-0.694),
	"j10":Vector3(1.9655,4.4636,0.1877),
	"j10b":Vector3(2.5806,4.0894,0.6076),
	"j11":Vector3(1.6417,4.6113,-1.0111),
	"j16od":Vector3(3.0193,4.5884,0.0723),
	"j20":Vector3(1.4378,4.5772,-0.5718),
	"j36":Vector3(2.0884,3.9873,-0.1798),
	"j10x":Vector3(1.5836,4.1985,0.3527),
	"jf17":Vector3(1.2608,4.1552,-0.5629),
	"f4usa":Vector3(2.849,3.6645,0.3969),
	"f15us":Vector3(1.2895,4.2345,-0.5217),
	"f16w":Vector3(1.666,4.2064,0.0986),
	"f22a":Vector3(1.8024,4.0528,-0.0717),
	"f5":Vector3(2.4302,3.8857,0.5868),
	"f15e":Vector3(2.1373,3.9429,-0.0769),
	"f4":Vector3(2.878,3.3328,0.2163),
	"f15":Vector3(2.0817,3.131,-0.0417),
	"t94":Vector3(2.5689,3.946,-0.1146),
	"type00a":Vector3(2.0141,3.8251,-0.288),
	"type00f":Vector3(2.0141,3.8251,-0.288),
	"t941c":Vector3(2.6836,4.2868,0.0304),
	"mig21":Vector3(2.4988,3.924,-0.0747),
	"su27":Vector3(1.4771,4.2301,-0.408),
	"su37m2":Vector3(1.4679,4.2246,-0.3992),
	"su47e":Vector3(2.6584,4.465,0.3238),
	"mig29":Vector3(2.9158,3.8397,0.2129),
	"mig29ovt":Vector3(1.7732,4.2981,0.6201),
	"su37ub":Vector3(1.4679,4.2246,-0.3992),
	"fck1":Vector3(2.4828,3.9402,0.4609),
	"lavi":Vector3(1.5836,4.1985,0.3527),
	"rafale":Vector3(2.6855,4.0441,0.5774),
	"ef2000":Vector3(1.3648,4.5638,-0.7119),
	"t97":Vector3(1.8917,4.5169,0.1498),
	"xfj01":Vector3(2.5719,3.6172,0.2638),
	"f18e":Vector3(1.87,4.05,-.47),
	"f14":Vector3(2.4825,4.1887,0.3668),
	"mig23":Vector3(2.5318,3.6344,-0.0573),
	"yf23":Vector3(3.5518,3.7633,1.3179)
}
const STOCK:={
	"t87s":Vector3(0.0,0.74424,6.1838),
	"amws21s":Vector3(0.0,1.20242,4.49864),
	"mk57":Vector3(0.0,1.34,4.28659),
	"jf120":Vector3(0.0,1.0,7.40501),
	"oth1200":Vector3(0.0,1.02,4.39678),
	"rail99":Vector3(0.0,2.2,5.20143)
}
const SUPPORT:={
	"mk57":Vector3(-0.61675,-0.15465,-2.52585),
	"jf120":Vector3(-0.81169,-0.89026,-2.39823),
	"oth1200":Vector3(-0.61675,-0.80834,-2.49518),
	"rail99":Vector3(-0.61675,-1.12528,-2.52178),
	"t87s":Vector3(-0.61675,-0.84185,-1.90585),
	"amws21s":Vector3(-0.61675,-1.12304,-2.46196)
}

const FP_TRAVEL := {
	"mk57":Vector3(.03,.11,-1.45), "jf120":Vector3(.05,.12,-1.23),
	"oth1200":Vector3(.02,.15,-1.45), "rail99":Vector3(.03,.12,-1.49),
	"t87s":Vector3(.04,.05,-1.08), "amws21s":Vector3(.04,.02,-.85)
}
# Slide the support wrist forward on the fore-end, following the changing
# height of the handguard. The rail and OTH have a step ahead of the grip.
const FORWARD_SUPPORT := {
	"mk57":Vector3(.02,.18,-1.42), "jf120":Vector3(.06,.22,-1.08),
	"oth1200":Vector3(.04,.44,-1.36), "rail99":Vector3(.01,.22,-1.19),
	"t87s":Vector3(.03,.04,-1.04), "amws21s":Vector3(.02,.16,-.99)
}
func _body(g:Node3D)->MeshInstance3D:
	var last=g.get_meta(&"xb_stock_mesh") if g.has_meta(&"xb_stock_mesh") else null
	if last is WeakRef:
		var obj=last.get_ref()
		if is_instance_valid(obj) and obj.is_visible_in_tree() and g.is_ancestor_of(obj):return obj
	for mesh in g.find_children("*","MeshInstance3D",true,false):
		if mesh.mesh and mesh.is_visible_in_tree() and mesh.get_aabb().size.z>10.:
			g.set_meta(&"xb_stock_mesh",weakref(mesh))
			return mesh
	return null

# Keep upper arm and forearm lengths intact. Resolve elbows down and out,
# without rotating the weapon, either wrist, or the shoulder armour mount.
func _solve(points:Array,goal:Vector3,side:float)->Array:
	var up:Transform3D=points[0]
	var fore:Transform3D=points[1]
	var hand:Transform3D=points[2]
	var a:=fore.origin-up.origin
	var b:=hand.origin-fore.origin
	var span:=goal-up.origin
	var d:=span.length()
	var axis:=span/d
	var along:=(d*d+a.length_squared()-b.length_squared())/(2.*d)
	var pole:=Vector3(.86,-1.,.40) if side>0. else Vector3(-.42,-1.,.05)
	pole=pole.slide(axis)
	if pole.length_squared()<.0001:pole=Vector3.BACK.slide(axis)
	var joint:=up.origin+along*axis+pole.normalized()*sqrt(maxf(0.,a.length_squared()-along*along))
	up.basis=Basis(Quaternion(a.normalized(),(joint-up.origin).normalized()))*up.basis
	fore.basis=Basis(Quaternion(b.normalized(),(goal-joint).normalized()))*fore.basis
	fore.origin=joint
	hand.origin=goal
	return [up,fore,hand]

const DUAL := ["type87v3","amws21","type82","gws9","j11ac","a97","yf23ac","j36ac","a97m2b","amws120"]
# Both hands and receivers are children of the forearm. Swing the wrist
# inward from the elbow, then offset the grip within the wrist guard.
# Preserve the original gun-to-hand relationship and the world bore axis.
func _single(m,id:String)->void:
	if m.gun_two_hand or m.rifle_two_hand or m.arms.size()!=2 or m.forearms.size()!=2 or m.hands.size()!=2 or m.rifles.size()!=2:return
	var root:Transform3D=m.torso.global_transform
	var inv:=root.affine_inverse()
	for i in 2:
		var code:String=str(m.livery.get("rifle_l" if i==0 else "rifle_r",""))
		if code.is_empty():code=str(m.livery.get("rifle",""))
		if not code in DUAL:continue
		var fore:Node3D=m.forearms[i]
		var hand:Node3D=m.hands[i]
		var gun:Node3D=m.rifles[i]
		if not is_instance_valid(fore) or not is_instance_valid(hand) or not is_instance_valid(gun):continue
		if not fore.is_visible_in_tree() or not gun.is_visible_in_tree() or gun.get_parent()!=fore or hand.get_parent()!=fore:continue
		var elbow:=inv*fore.global_transform
		var palm:=inv*hand.global_transform
		var bore:=inv*gun.global_transform
		var reach:=palm.origin-elbow.origin
		var support:=code=="amws120" and id=="t94p3" and gun.has_node("finger_hand")
		if code=="a97m2b" or support:
			# The parked hand of a Workshop mesh can be on the opposite side.
			# Measure this arm against its own rigid rifle mount instead.
			reach=bore.origin-elbow.origin
		if reach.length()<.5 or reach.length()>8.:continue
		var side:=1. if i==1 else -1.
		var dir:=(-bore.basis.x*side).normalized()
		if dir.x*side>-.28 or (bore.origin.x if code=="a97m2b" or support else palm.origin.x)*side<1.:continue
		var gap:=clampf(reach.length()*.093,.23,.39)
		if id in ["ef2000","yf23","f15us","fck1"]:gap+=.075
		var bend:=gap*.48
		var lateral:=gap*.52
		if code=="a97m2b":
			# Clear the rear magazine with the wrist while sharing part of
			# the travel with the elbow. Keep the muzzle axis and forearm length.
			lateral=1.00
			bend=.50
		if support:
			# Move the receiver outside the cuff. Keep the barrel parallel.
			lateral=-.60
			bend=-.09
		var end:=(reach+dir*bend).normalized()*reach.length()
		var shift:=end-reach+dir*lateral
		if support:shift-=bore.basis.y.normalized()*.15
		elbow.basis=Basis(Quaternion(reach.normalized(),end.normalized()))*elbow.basis
		palm.origin+=shift
		bore.origin+=shift
		var fingers=m.style_state.get("finger_hands",[])
		var glove=fingers[i].get("node") if i<fingers.size() and fingers[i] is Dictionary else null
		var relative:Transform3D=gun.global_transform.affine_inverse()*glove.global_transform if is_instance_valid(glove) and glove.is_inside_tree() else Transform3D.IDENTITY
		_pose_link(fore,root*elbow)
		_pose_link(hand,root*palm)
		_pose_link(gun,root*bore)
		if support and is_instance_valid(glove):_support_hand(gun,glove,side)
		if code=="a97m2b":_a97_socket(fore,root*bore,side)
		if is_instance_valid(glove) and glove.is_visible_in_tree() and not gun.is_ancestor_of(glove) and not hand.is_ancestor_of(glove):
			_pose_link(glove,gun.global_transform*relative)

# Short stepped wrist spindle between the inner grip and the forearm cuff.
# Shared geometry, private transforms. Restore/hide with the pose when changing
# weapon, stowing a hand or rebuilding a remote body.
var _a97_wrist_mesh:ArrayMesh
var _a97_visible:Array[MeshInstance3D]=[]
func _a97_socket(fore:Node3D,bore:Transform3D,side:float)->void:
	var sleeve:=fore.get_node_or_null("XB97Wrist") as MeshInstance3D
	if not sleeve:
		if not _a97_wrist_mesh:
			var st:=SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			var rings:=[Vector2(.28,.222),Vector2(.35,.222),Vector2(.378,.255),Vector2(.416,.255),Vector2(.434,.189),Vector2(.701,.189),Vector2(.753,.254),Vector2(1.12,.254)]
			for turn in 10:
				var near:=Vector3(0.,cos(TAU*turn/10.),sin(TAU*turn/10.))
				var far:=Vector3(0.,cos(TAU*(turn+1)/10.),sin(TAU*(turn+1)/10.))
				for j in rings.size()-1:
					var v:Vector2=rings[j]
					var u:Vector2=rings[j+1]
					var a:=Vector3.RIGHT*v.x+near*v.y
					var b:=Vector3.RIGHT*u.x+near*u.y
					var c:=Vector3.RIGHT*u.x+far*u.y
					var d:=Vector3.RIGHT*v.x+far*v.y
					var tint:=Color("465574") if j in [0,2,6] else Color("202735")
					for p in [a,b,c,a,c,d]:
						st.set_color(tint)
						st.add_vertex(p)
			st.generate_normals()
			_a97_wrist_mesh=st.commit()
			var mat:=StandardMaterial3D.new()
			mat.vertex_color_use_as_albedo=true
			mat.vertex_color_is_srgb=true
			mat.metallic=.34
			mat.roughness=.52
			mat.cull_mode=BaseMaterial3D.CULL_DISABLED
			_a97_wrist_mesh.surface_set_material(0,mat)
		sleeve=MeshInstance3D.new()
		sleeve.name="XB97Wrist"
		sleeve.mesh=_a97_wrist_mesh
		fore.add_child(sleeve)
	var axis:=Vector3(side,0.,.275).normalized()
	sleeve.global_transform=bore*Transform3D(Basis(Quaternion(Vector3.RIGHT,axis)),Vector3(0.,0.,-.334))
	sleeve.show()
	_a97_visible.append(sleeve)


# Small frames share the same grips in weapon space. Keep the stock fixed
# and move the two wrists independently, within each arm's reach.
const COMPACT := {
	"j9":1, "j8f":1, "j10":1, "j10b":1, "j10x":1, "jf17":1,
	"f4usa":1, "f15us":1, "f16w":1, "f5":1, "f15e":1, "f4":1,
	"f15":1, "mig21":1, "fck1":1, "lavi":1, "rafale":1, "mig23":1
}
const OFFSETS := {
	"mk57":   [Vector3(-.29,-.33,-1.08), Vector3(-.15,.23,-.19)],
	"jf120":  [Vector3(-.07,-.065,-.12), Vector3(-.075,.035,-.155)],
	"oth1200":[Vector3(-.08,-.08,-.17), Vector3(.045,-.015,.08)],
	"rail99": [Vector3(-.08,-.075,-.12), Vector3(-.115,.07,-.26)],
	"t87s":   [Vector3(-.04,-.04,-.1), Vector3(-.04,.05,-.02)],
	"amws21s":[Vector3(-.04,-.04,-.1), Vector3(-.08,.045,-.05)]
}
# Per-frame clearance from the posed model. Each pair contains an elbow
# swing about shoulder-to-wrist and a roll about elbow-to-wrist, in degrees.
# Left pair first. Both bone lengths and the two palm transforms stay fixed.
const CLEARANCE := {
	"f15":{"oth1200":Vector4i(0,0,-5,24)},
	"f15e":{"oth1200":Vector4i(0,0,-5,8)},
	"f15us":{"jf120":Vector4i(0,0,-5,0)},
	"f4":{"jf120":Vector4i(0,0,-15,-32), "mk57":Vector4i(15,40,0,0), "oth1200":Vector4i(0,0,-10,-24)},
	"f4usa":{"jf120":Vector4i(0,0,5,24), "oth1200":Vector4i(-10,-24,0,0)},
	"f5":{"jf120":Vector4i(0,0,0,8), "oth1200":Vector4i(0,0,-15,-24)},
	"j10":{"jf120":Vector4i(0,0,-5,0), "oth1200":Vector4i(0,0,-5,-24)},
	"j10b":{"jf120":Vector4i(0,0,-5,0)},
	"j8f":{"jf120":Vector4i(0,0,-5,-8), "mk57":Vector4i(10,32,0,0), "oth1200":Vector4i(0,0,0,24)},
	"j9":{"jf120":Vector4i(0,0,-10,24), "oth1200":Vector4i(0,0,-20,-40), "rail99":Vector4i(10,-16,0,0), "t87s":Vector4i(0,0,-20,32)},
	"jf17":{"jf120":Vector4i(0,0,-5,-8), "oth1200":Vector4i(5,8,0,0), "rail99":Vector4i(0,8,0,0)},
	"mig21":{"jf120":Vector4i(0,0,-5,8), "oth1200":Vector4i(0,0,-20,-56)},
	"mig23":{"jf120":Vector4i(0,0,0,16), "mk57":Vector4i(0,0,-5,-8), "oth1200":Vector4i(0,0,5,40), "t87s":Vector4i(0,0,0,8)},
	"rafale":{"mk57":Vector4i(0,0,-5,8), "oth1200":Vector4i(0,0,0,40), "rail99":Vector4i(0,0,-10,-64)}
}
func _clear_forearm(chain:Array,elbow:int,roll:int,weight:float)->void:
	var shoulder:Vector3=chain[0].origin
	var wrist:Vector3=chain[2].origin
	if elbow!=0:
		var rotate:=Basis((wrist-shoulder).normalized(),deg_to_rad(elbow*weight))
		chain[0].basis=rotate*chain[0].basis
		chain[1].origin=shoulder+rotate*(chain[1].origin-shoulder)
		chain[1].basis=rotate*chain[1].basis
	if roll!=0:
		var axis:Vector3=(wrist-chain[1].origin).normalized()
		chain[1].basis=Basis(axis,deg_to_rad(roll*weight))*chain[1].basis

# The two-handed pose can roll a pauldron all the way to 45 degrees
# while the arm reaches across the torso. Keep the arm solve independent.
const PAD_FREE := 6.0 * PI / 180.0
const PAD_EASE := 4.0 * PI / 180.0

func _limit_pad(rel:Transform3D,weight:float)->Transform3D:
	var q:=rel.basis.get_rotation_quaternion().normalized()
	if q.w<0.:q=-q
	var angle:=q.get_angle()
	if angle<=PAD_FREE:return rel
	# Preserve small motion exactly. Smoothly approach 10 degrees on the
	# shortest arc, never changing the socket origin or its original scale.
	var edge:=PAD_FREE+PAD_EASE*(1.-exp(-(angle-PAD_FREE)/PAD_EASE))
	var t:=lerpf(1.,edge/angle,weight)
	rel.basis=Basis(Quaternion.IDENTITY.slerp(q,t)).scaled_local(rel.basis.get_scale())
	return rel

func brace(m)->void:
	if not is_instance_valid(m) or not m.is_visible_in_tree() or not m.has_method("style_id"):return
	_support_visuals(m)
	_brace_arms(m)
	# This also covers rigs without a custom stock contact in REST.
	if not is_instance_valid(m.torso) or m.style_id()=="bmpt":return
	# Only seat an existing plate. Keep both elbow and weapon transforms intact.
	var fit_in:=0.
	match m.style_id():
		"f18e":fit_in=.47
		"mig29ovt":fit_in=.28
	var two:bool=m.rifle_two_hand and m.gun_two_hand and not m._two_armless and m._two_k>.001
	if not two and fit_in==0.:return
	var pads:Array=m.style_state.get("v3_pads",[])
	var root:Transform3D=m.torso.global_transform
	var inv:=root.affine_inverse()
	var weight:=smoothstep(0.,.55,float(m._two_k))
	for i in mini(2,pads.size()):
		var pad:=pads[i] as Node3D
		if not is_instance_valid(pad) or not pad.is_visible_in_tree():continue
		if i<m.arms.size() and is_instance_valid(m.arms[i]) and pad.is_ancestor_of(m.arms[i]):continue
		var pose:=inv*pad.global_transform
		var fixed:=_limit_pad(pose,weight) if two else pose
		if fit_in>0. and m.arms.size()>i and is_instance_valid(m.arms[i]):fixed.origin.x=(inv*m.arms[i].global_position).x+(fit_in if i==0 else -fit_in)
		if fit_in>0. or not fixed.basis.is_equal_approx(pose.basis):_pose_link(pad,root*fixed)

func _brace_arms(m)->void:
	var id:String=m.style_id()
	var key:String=str(m.livery.get("rifle",""))
	if not REST.has(id):return
	if not STOCK.has(key):
		_single(m,id)
		return
	# The first live muzzle read can finish a deferred native pose. Let it
	# finish before we measure the links or attach the continuous rail beam.
	if key=="rail99" and m.rifles.size()>=2 and is_instance_valid(m.rifles[1]) and m.has_method("rifle_muzzle"):
		m.rifle_muzzle(1,false)
	if not m.rifle_two_hand or not m.gun_two_hand or m._two_armless or m._two_k<.65:return
	if m.arms.size()<2 or m.forearms.size()<2 or m.hands.size()<2 or m.rifles.size()<2:return
	var gun:Node3D=m.rifles[1]
	if not is_instance_valid(gun) or not gun.is_visible_in_tree() or gun.get_parent()!=m.forearms[1]:return
	var mesh:=_body(gun)
	if not mesh:return
	var root:Transform3D=m.torso.global_transform
	var inv:=root.affine_inverse()
	var aim:=inv*gun.global_transform
	var contact:Vector3=inv*(mesh.global_transform*STOCK[key])
	var weight:=smoothstep(.65,.995,float(m._two_k))
	var shift:Vector3=(REST[id]-contact)*weight
	var links:=[]
	var goals:=[]
	for i in 2:
		var arm:Node3D=m.arms[i]
		var fore:Node3D=m.forearms[i]
		var hand:Node3D=m.hands[i]
		if not is_instance_valid(arm) or not is_instance_valid(fore) or not is_instance_valid(hand):return
		if fore.get_parent()!=arm or hand.get_parent()!=fore or not arm.is_visible_in_tree() or not fore.is_visible_in_tree():return
		var first:=inv*arm.global_transform
		var next:=inv*fore.global_transform
		var end:=inv*hand.global_transform
		var a:=first.origin.distance_to(next.origin)
		var b:=next.origin.distance_to(end.origin)
		if minf(a,b)<.1:return
		links.append([first,next,end,absf(a-b)+.02,a+b-.02])
		var target:=end.origin
		if i==0:
			if id=="j10b":target=target.lerp(aim*SUPPORT[key],weight)
			# Short arms may stop before the far end of the fore-end.
			# Solve the line/sphere intersection before moving the stock.
			var reach:=a+b-.08
			var to_wrist:=target+shift-first.origin
			var travel:Vector3=aim.basis*FORWARD_SUPPORT[key]
			var line:=travel.normalized()
			var span2:=reach*reach-to_wrist.slide(line).length_squared()
			if span2>0.:
				var step:=sqrt(span2)-to_wrist.dot(line)
				target+=line*clampf(step,-.38,travel.length())*weight
		goals.append(target)
	# Project onto the two reach intervals in unusual poses (steep aim,
	# recoil, transitions). A single translation keeps both grips on the gun.
	for k in 6:
		var fitted:=true
		for i in 2:
			var q:Vector3=goals[i]+shift-links[i][0].origin
			var dist:=q.length()
			if dist<.001:return
			var diff:=clampf(dist,links[i][3],links[i][4])-dist
			if absf(diff)>.0002:
				shift+=q*(diff/dist)
				fitted=false
		if fitted:break
	for i in 2:
		var goal:Vector3=goals[i]+shift
		var len_now:float=goal.distance_to(links[i][0].origin)
		if len_now<links[i][3]-.019 or len_now>links[i][4]+.019:return
	var compact:=COMPACT.has(id)
	var angles:=Vector4i.ZERO
	if compact and CLEARANCE.has(id):angles=CLEARANCE[id].get(key,Vector4i.ZERO)
	var wrist_delta:=Vector3.ZERO
	if compact:
		for i in 2:
			var offset:Vector3=aim.basis*OFFSETS[key][i]*weight
			if i==0 and key=="mk57":
				# Shorter reach: take the support immediately below the magazine.
				if id in ["f15us","jf17","f15"]:
					var ledge:=Vector3(-2.0,-.93,-3.23) if id=="f15" else Vector3(-1.64,-.60,-3.05)
					offset=(aim*ledge-goals[i])*weight
				elif id in ["f4","j8f","f5","j9","j10","mig21"]:
					offset=aim.basis*Vector3(-.34,-.35,-1.19)*weight
			var base:Vector3=goals[i]+shift-links[i][0].origin
			if (base+offset).length_squared()>links[i][4]*links[i][4]:
				var dir:=offset.normalized()
				var room:float=links[i][4]*links[i][4]-base.slide(dir).length_squared()
				offset=dir*clampf(sqrt(maxf(room,0.))-base.dot(dir),0.,offset.length())
			if (base+offset).length_squared()<links[i][3]*links[i][3]:continue
			goals[i]+=offset
			if i==1:wrist_delta=offset
	for i in 2:
		var solved:=_solve(links[i],goals[i]+shift,1. if i==1 else -1.)
		if angles!=Vector4i.ZERO:_clear_forearm(solved,angles[2*i],angles[2*i+1],weight)
		if id in ["ef2000"]:
			# Keep the pad facing outward instead of inheriting the twisted
			# wrist roll. The upper arm follows the very same elbow pivot.
			var bone:Vector3=links[i][0].basis.inverse()*(links[i][1].origin-links[i][0].origin)
			var reach:Vector3=solved[1].origin-solved[0].origin
			solved[0].basis=Basis(Quaternion(bone.normalized(),reach.normalized())).scaled_local(links[i][0].basis.get_scale().abs())
		_pose_link(m.arms[i],root*solved[0])
		if id in ["ef2000"]:
			var pads=m.style_state.get("v3_pads",[])
			if i<pads.size() and is_instance_valid(pads[i]):
				var pad:Node3D=pads[i]
				var fixed:Transform3D=root.affine_inverse()*pad.global_transform
				var tilt:=Basis.IDENTITY.slerp(solved[0].basis.orthonormalized(),.12)
				fixed.basis=tilt.scaled_local(fixed.basis.get_scale())
				fixed=_limit_pad(fixed,1.)
				_pose_link(pad,root*fixed)
		_pose_link(m.forearms[i],root*solved[1])
		_pose_link(m.hands[i],root*solved[2])
	aim.origin+=shift
	_pose_link(gun,root*aim)
	# The visible trigger glove rides on the weapon on the current rig.
	# A glove parented to the wrist already moved with its solved link.
	var j8_wrist:=id=="j8" and key=="jf120"
	if j8_wrist:wrist_delta=Vector3(.032,-.026,.009)
	if compact or j8_wrist:
		var glove:=gun.get_node_or_null(^"finger_hand") as Node3D
		if is_instance_valid(glove) and glove.is_visible_in_tree():
			var pose:=glove.global_transform
			pose.origin+=root.basis*wrist_delta
			_pose_link(glove,pose)

func models(host,stage)->void:
	restore_links()
	for ref in host.editors:
		var ed=ref.get_ref()
		if is_instance_valid(ed) and ed.is_visible_in_tree():brace(ed.mech)
	if is_instance_valid(stage) and stage.is_inside_tree() and stage.has_method("my_tsf"):
		brace(stage.get("player_model"))
		var remotes=stage.get("remotes")
		if remotes is Dictionary:
			for other in remotes.values():
				if not is_instance_valid(other):continue
				var model=other.get("model")
				if not is_instance_valid(model):model=other.get("mech")
				if is_instance_valid(model) and model!=stage.get("player_model"):brace(model)

# The native untextured gun loader copies the surfaces, but overrides all
# of them with material 0. Only restore this gun's two dedicated meshes.
const SUPPORT_SCN:="res://xinba/assets/mods/ndiv_amws120/amws120.scn"
var _support_src:Mesh
var _support_none:=false
func _support_finish(mi:MeshInstance3D)->void:
	if not is_instance_valid(mi) or not mi.mesh or mi.material_override==null:return
	var wm=load("res://scripts/weapon_meshes.gd")
	if not wm.known("amws120"):return
	if mi.mesh!=wm.mesh("amws120",false,false) and mi.mesh!=wm.mesh("amws120",false,true):return
	if not _support_src:
		if _support_none:return
		# (this copy has it as a .scn under xinba/: the mod's own .glb path failed again every frame, NDIV-AB)
		var scene=load(SUPPORT_SCN) if ResourceLoader.exists(SUPPORT_SCN) else null
		if not scene is PackedScene:
			_support_none=true
			return
		var root:Node=scene.instantiate()
		var parts:=root.find_children("*","MeshInstance3D",true,false)
		if not parts.is_empty():_support_src=parts[0].mesh
		root.free()
	if not _support_src or _support_src.get_surface_count()!=mi.mesh.get_surface_count():return
	if not mi.mesh.has_meta(&"xb_receiver"):
		for index in _support_src.get_surface_count():
			mi.mesh.surface_set_material(index,_support_src.surface_get_material(index))
		mi.mesh.set_meta(&"xb_receiver",true)
	mi.material_override=null

func _support_visuals(m)->void:
	for i in mini(2,m.rifles.size()):
		var key:String=m.livery.get("rifle_l" if i==0 else "rifle_r","")
		if key=="":key=m.livery.get("rifle","")
		if key=="amws120" and is_instance_valid(m.rifles[i]):
			_support_finish(_body(m.rifles[i]))
	if m.style_state.has("v3_t87"):
		for yoke in m.style_state.v3_t87:
			if is_instance_valid(yoke) and yoke.get_meta(&"mod","")=="amws120":
				_support_finish(yoke.get_node_or_null("gun/t87mi"))
	if m.style_state.has("aux"):
		for arm in m.style_state.aux:
			if arm.get("mod","")=="amws120" and is_instance_valid(arm.get("yoke")):
				_support_finish(arm.yoke.get_node_or_null("gun/t87mi"))

func _support_hand(gun:Node3D,glove:Node3D,side:float)->void:
	var mi:=_body(gun)
	if not mi or not gun.is_ancestor_of(glove):return
	var pb:=mi.global_basis.orthonormalized()
	var at:=mi.to_global(Vector3(0,.82,-.2))
	var gg:=glove.global_transform
	# Follow the actual grip rake and bring the wrist back to its cuff.
	var axis:=pb*Basis(Vector3.RIGHT,-.26).y
	var spin:=Basis(axis,deg_to_rad(-side*29.))*Basis(pb.x,deg_to_rad(-7.))
	_pose_link(glove,Transform3D(spin*gg.basis,at+spin*(gg.origin-at)))

# The cockpit has its own hands and blade axes. Match a point within the grip
# to the corresponding exterior palm, retaining each original basis.
const J20_HANDLE := Vector3(0.,.50,0.)
func _fit_j20_handles(sc,fp)->void:
	var m=sc.get("player_model")
	if not is_instance_valid(m) or m.style_id()!="j20" or not m.sword_held or not m.sword2_held:return
	var p=sc.get("player")
	if not is_instance_valid(p) or not p.noe or p.grounded or p.hover or p.haf or p.hd_phase==2:return
	if sc.sword.act!="" or sc.sword.act2!="" or fp._own_hand.size()!=2:return
	for side in 2:
		var view=fp._sw2_mi if side==0 else fp._sw_mi
		if not is_instance_valid(view) or not view.is_visible_in_tree():continue
		var hand=fp._own_hand[side]
		if not hand is Array or hand.is_empty():continue
		var palm=hand[0]
		if not is_instance_valid(palm) or not palm.is_visible_in_tree():continue
		var blade=m.sword2_node() if side==0 else m.sword_node()
		if not is_instance_valid(blade) or blade==view or not blade.is_inside_tree():continue
		var reference=blade.get_parent().get_node_or_null(^"finger_hand/fingers/hand")
		if not is_instance_valid(reference) or not reference.visible:continue
		var local:Vector3=reference.to_local(blade.to_global(J20_HANDLE))
		var offset:Vector3=palm.to_global(local)-view.to_global(J20_HANDLE)
		if not offset.is_finite() or offset.length_squared()>.25 or offset.length_squared()<.00000001:continue
		var pose:Transform3D=view.global_transform
		pose.origin+=offset
		_apply(view,pose)
