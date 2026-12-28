"""NDIV ground spins. Blender 5.2. Run with -b -P author_spin.py -- PROJECT_ROOT OUTPUT_FOLDER.
Uses the existing project's UAL2 armature, bakes 3 actions and runs its stock ground key exporter.
All editable pose tables use zero-based frames. Blender markers are one-based.
"""
import bpy, sys, math, json, runpy
from pathlib import Path
from mathutils import Vector, Matrix
from math import sin,cos,radians as rad
args = sys.argv[sys.argv.index('--')+1:]
project, out = [Path(p).resolve() for p in args[:2]]
assert project not in out.parents and out != project, "Use a separate output folder."
out.mkdir(parents=True,exist_ok=True)
dest=out/'ground'
dest.mkdir(exist_ok=True)
source=project/'assets/anim/ground/src/ground_sword_moves.blend'
blend=out/'Ground_360.blend'
fps=30
end=36
styles=['2h','dual','1h']
def val(t, rows):
    # Shape-preserving cubic with zero tangent at each reversal or hold.
    if t<=rows[0][0]: return rows[0][1:]
    if t>=rows[-1][0]: return rows[-1][1:]
    i=next(j for j in range(len(rows)-1) if rows[j+1][0]>=t)
    x0=rows[i][0]; h=rows[i+1][0]-x0; u=(t-x0)/h
    def slope(k,c):
        if k==0 or k==len(rows)-1:return 0
        a,b,d=rows[k-1:k+2]
        m=(b[c]-a[c])/(b[0]-a[0]); n=(d[c]-b[c])/(d[0]-b[0])
        return 2*m*n/(m+n) if m*n>0 else 0
    return tuple(rows[i][c]+(rows[i+1][c]-rows[i][c])*u*u*(3-2*u)
                 +h*u*(1-u)*((1-u)*slope(i,c)-u*slope(i+1,c)) for c in range(1,len(rows[0])))
# Frame, pelvis travel right/forward, vertical change from rest, yaw, chest twist, lean, gaze lead.
body=[
 (0,0,0,-.083,0,-10,6,7),(3,.029,-.025,-.119,-9,-19,10,19),
 (7,.092,-.064,-.205,-29,-40,23,38),(9,.085,-.048,-.215,-27,-43,25,40),
 (11,.018,.053,-.168,-3,-34,21,32),(13,-.042,.144,-.115,39,-18,16,28),
 (15,-.084,.218,-.071,94,-7,11,19),(17,-.123,.276,-.062,158,1,9,17),
 (19,-.172,.326,-.098,222,9,13,23),(21,-.231,.399,-.14,277,19,19,25),
 (23,-.298,.482,-.201,321,32,24,14),(25,-.382,.542,-.277,353,44,28,-14),
 (27,-.436,.587,-.308,369,47,25,-34),(29,-.455,.599,-.301,367,39,21,-32),
 (32,-.455,.597,-.288,361,33,18,-27),(36,-.453,.595,-.278,360,31,17,-26)]
# Ankle travel. Locked positions alternate across the turn. The airborne foot arcs around the planted leg.
left=[
 (0,-.145,.175,0,7,0),(4,-.145,.175,0,7,0),(7,-.136,.204,.076,2,-8),
 (10,-.127,.193,0,15,0),(12,-.127,.193,0,34,0),(14,-.127,.193,0,75,0),
 (16,-.127,.193,0,121,0),(17,-.106,.193,.039,149,-13),
 (18,-.048,.186,.098,175,-23),(19,-.007,.221,.148,207,-28),
 (20,-.004,.317,.192,249,-25),(21,-.044,.484,.204,289,-19),
 (22,-.174,.673,.170,323,-7),(23,-.396,.811,.106,344,6),
 (24,-.638,.873,.044,362,7),(25,-.755,.905,0,374,0),(36,-.755,.905,0,374,0)]
right=[
 (0,.16,-.184,0,-19,0),(8,.16,-.184,0,-31,0),(10,.16,-.184,0,-29,0),
 (11,.16,-.184,.027,-21,-10),(12,.203,-.132,.076,-1,-21),
 (13,.247,.031,.137,20,-27),(14,.238,.237,.185,45,-25),
 (15,.143,.421,.217,73,-20),(16,-.035,.519,.193,110,-13),
 (17,-.207,.499,.133,145,-4),(18,-.266,.412,.054,176,5),
 (19,-.246,.317,0,205,0),(20,-.246,.317,0,238,0),
 (22,-.246,.317,0,287,0),(24,-.246,.317,0,313,0),
 (26,-.246,.317,0,337,0),(36,-.246,.317,0,337,0)]
# Match each existing guard's planted feet before transferring to the left pivot.
def tracks(st):
    if st=='1h':
        l=[(0,-.15,-.21,0,32,0),(3,-.15,-.21,0,32,0),(5,-.199,-.142,.055,9,-13),
           (7,-.216,.028,.109,-10,-8),(9,-.153,.164,.053,3,8)]
        r=[(0,.13,.21,0,-4,0),(5,.13,.21,0,-18,0),(9,.13,.21,0,-31,0),
           (10,.13,.21,0,-29,0),(11,.147,.18,.046,-20,-11),(12,.192,.114,.118,0,-21),
           (13,.251,.128,.164,22,-23)]
    elif st=='dual':
        l=[(0,-.17,-.09,0,14,0),(4,-.17,-.09,0,14,0),(7,-.212,.051,.075,-5,-10),
           (9,-.15,.166,.035,4,4)]
        r=[(0,.17,.09,0,-12,0),(5,.17,.09,0,-17,0),(8,.17,.09,0,-29,0),
           (10,.17,.09,0,-24,0),(11,.19,.055,.037,-17,-10),(12,.221,.019,.087,0,-17),
           (13,.256,.091,.151,23,-22)]
    else:
        l=[(0,-.12,.22,0,4,0),(4,-.12,.22,0,4,0),(7,-.165,.24,.07,1,-7)]
        r=[(0,.15,-.2,0,-30,0),(8,.15,-.2,0,-31,0),(10,.15,-.2,0,-29,0)]+right[3:6]
    return l+left[3:],r+right[6:]
def root_pose(st,f):
    row=list(val(f,body))
    adj={'1h':[(0,0,.013),(3,.057,.005),(8,.116,0),(11,.048,0),(14,0,0)],
         'dual':[(0,0,.003),(7,.054,0),(11,.017,0),(14,0,0)],
         '2h':[(0,0,.003),(5,0,0)]}
    df,dz=val(f,adj[st])
    row[1]+=df; row[2]+=dz
    return row
# Each hand table gives frame, wrist (right, forward, up from shoulders), azimuth in the
# chest frame, elevation in the horizon frame and roll of the orientation reference.
main={
'2h':[(0,.04,.342,-.047,-107,80,-73),(4,.135,.31,.021,-108,53,-48),
 (8,.214,.254,.042,-117,23,-30),(10,.214,.262,.028,-115,18,-26),
 (13,.199,.356,-.018,-91,6,-15),(16,.143,.429,-.063,-64,-7,-9),
 (19,.077,.486,-.109,-46,-13,-3),(21,.032,.506,-.112,-32,-10,5),
 (23,-.036,.478,-.061,-12,-3,15),(25,-.115,.411,.028,26,10,24),
 (27,-.171,.334,.081,63,26,34),(29,-.166,.324,.064,71,33,33),
 (32,-.149,.341,.048,67,30,26),(36,-.147,.347,.036,64,28,25)],
'dual':[(0,.349,.122,-.335,-43,-12,-60),(4,.414,.074,-.264,-78,8,-41),
 (8,.444,-.037,-.091,-131,27,-28),(10,.463,-.033,-.067,-132,25,-26),
 (13,.602,.105,-.065,-115,17,-19),(16,.615,.27,-.088,-87,2,-12),
 (18,.505,.389,-.183,-66,-9,-6),(21,.323,.494,-.152,-41,-14,-1),
 (23,.188,.506,-.068,-23,-5,10),(25,.026,.452,.015,5,14,26),
 (27,-.12,.374,.082,37,34,34),(29,-.121,.36,.093,47,38,34),
 (32,-.091,.376,.053,41,34,29),(36,-.072,.389,.039,38,31,28)],
'1h':[(0,.255,.355,-.222,-18,26,-63),(4,.406,.266,-.25,-54,8,-28),
 (8,.493,-.013,-.25,-117,-15,12),(10,.508,-.04,-.246,-127,-18,16),
 (13,.618,.168,-.198,-114,-14,19),(16,.61,.307,-.099,-91,-4,15),
 (19,.513,.422,-.019,-69,6,6),(21,.371,.495,.032,-49,11,-2),
 (23,.194,.526,.049,-26,10,-15),(25,-.015,.466,-.017,7,1,-23),
 (27,-.155,.367,-.144,48,-9,-28),(29,-.167,.345,-.165,58,-13,-35),
 (32,-.155,.351,-.148,56,-11,-38),(36,-.133,.366,-.129,52,-9,-41)]}
off={
'dual':[(0,-.374,.094,-.347,54,-17,120),(5,-.35,.322,-.196,25,-4,130),
 (9,-.18,.432,-.108,6,25,138),(11,-.219,.481,-.07,21,33,146),
 (14,-.46,.404,-.062,46,16,166),(16,-.616,.235,-.092,75,5,173),
 (19,-.646,.074,-.156,99,-6,181),(21,-.567,-.079,-.217,119,-12,193),
 (24,-.499,-.182,-.249,146,-20,203),(27,-.416,-.327,-.219,175,-23,214),
 (30,-.408,-.351,-.236,185,-25,217),(36,-.407,-.326,-.249,183,-27,220)],
'1h':[(0,-.316,.342,-.195,9,-13,0),(5,-.324,.318,-.166,19,-19,0),
 (9,-.34,.355,-.174,24,-22,0),(13,-.359,.261,-.201,36,-33,0),
 (16,-.342,.152,-.259,48,-40,0),(20,-.315,.126,-.292,55,-43,0),
 (23,-.362,.09,-.246,68,-37,0),(26,-.446,-.163,-.184,123,-45,0),
 (29,-.46,-.191,-.201,138,-48,0),(32,-.45,-.168,-.218,132,-48,0),
 (36,-.441,-.15,-.231,127,-47,0)]}
# Rig
bpy.ops.wm.open_mainfile(filepath=str(source),load_ui=False,use_scripts=False)
sc=bpy.context.scene
sc.render.fps=fps; sc.render.fps_base=1
sc.frame_start=1; sc.frame_end=end+1
sc.timeline_markers.clear()
for f,label in [(0,'Guard'),(8,'Coil'),(11,'Release'),(16,'Pivot'),(19,'Catch'),(25,'Brace'),(29,'Hold')]:
    sc.timeline_markers.new(label,frame=f+1)
arm=next(o for o in sc.objects if o.type=='ARMATURE')
arm.animation_data_clear()
for a in list(bpy.data.actions): bpy.data.actions.remove(a)
bpy.ops.object.select_all(action='DESELECT')
arm.select_set(True); bpy.context.view_layer.objects.active=arm
arm.animation_data_create()
PB=arm.pose.bones; MW=arm.matrix_world.copy(); inv=MW.inverted()
R={b.name:MW@b.matrix_local for b in arm.data.bones}
up=Vector((0,0,1))
def w(r,f,z): return Vector((-r,-f,z))
def rot(a,axis='Z'): return Matrix.Rotation(rad(a),4,axis)
def unit(v):return v.normalized()
def mat(x,y):return Matrix((x,y,x.cross(y))).transposed()
def basis(s):
    kn=unit(R['index_01_'+s].translation-R['pinky_01_'+s].translation)
    fg=R['middle_01_'+s].translation-R['hand_'+s].translation
    fg=unit(fg-kn*kn.dot(fg))
    return mat(kn,fg).inverted()@R['hand_'+s].to_3x3().normalized()
hand={s:basis(s) for s in 'rl'}
def p(n):return MW@PB[n].head
def update():bpy.context.view_layer.update()
def turn(n,rotation,off=Vector()):
    m=MW@PB[n].matrix
    o=m.translation.copy()
    PB[n].matrix=inv@Matrix.Translation(o+off)@rotation@Matrix.Translation(-o)@m
    update()
def ctrl(name):
    ob=bpy.data.objects.new(name,None)
    sc.collection.objects.link(ob); ob.rotation_mode='QUATERNION'
    return ob
ct={s+n:ctrl(s+n) for s in 'lr' for n in ['foot','hand','knee','elbow']}
def rig():
    for s in 'lr':
        for part,chain,pole in [('foot','calf','knee'),('hand','lowerarm','elbow')]:
            c=PB[chain+'_'+s].constraints.new('IK')
            c.target,c.pole_target,c.chain_count,c.pole_angle=ct[s+part],ct[s+pole],2,rad(-90)
            PB[part+'_'+s].constraints.new('COPY_ROTATION').target=ct[s+part]
def grip(s,pt,d,e):
    ctl=ct[s+'hand'];ctl.location=pt
    ctl.rotation_quaternion=(mat(d if s=='r' else -d,e)@hand[s]).to_quaternion()
# Body accents specific to each loadout. Shared contacts and unwrapped root heading.
accent={'dual':[(0,2,0),(8,6,-4),(16,8,-1),(22,4,-2),(28,-7,-4),(36,-6,-2)],
'1h':[(0,16,0),(8,-5,2),(16,-7,3),(21,-4,4),(26,2,4),(36,5,3)],
'2h':[(0,0,0),(36,0,0)]}
def pose(st,f):
    r,fw,z,y,tw,ln,look=root_pose(st,f)
    at,al=val(f,accent[st]);tw+=at; ln+=al
    a=rot(y);ch=rot(y+tw)
    # Lean about the shoulders' lateral axis. Distribute the turn on all three spine links.
    turn('pelvis',a,w(r,fw,z))
    for j,n in enumerate(('spine_01','spine_02','spine_03')):
        b=rot(y+tw*(j+1)/3)
        turn(n,b@rot(ln/3,'X')@b.inverted()@rot(tw/3))
    turn('neck_01',rot(look*.6)@ch@rot(-ln*.55,'X')@ch.inverted())
    turn('Head',rot(look*.4))
    for s,track in zip('lr',tracks(st)):
        x,h,lift,yaw,pitch=val(f,track)
        foot=ct[s+'foot']
        foot.location=w(x,h,R['foot_'+s].translation.z+lift)
        foot.rotation_quaternion=(rot(yaw)@rot(-pitch,'X')@R['foot_'+s]).to_quaternion()
        ct[s+'knee'].location=foot.location+rot(.67*y+.33*yaw)@w(.158 if s=='r' else -.158,.80,.36)
    o=(p('upperarm_r')+p('upperarm_l'))*.5
    rc=unit(p('upperarm_r')-p('upperarm_l')); uc=p('neck_01')-p('spine_01')
    uc=unit(uc-rc*uc.dot(rc));fc=uc.cross(rc)
    def chest(x,fwd,z):return rc*x+fc*fwd+uc*z
    def wrist(s,table):
        x,v,h,yaw,pitch,bank=val(f,table)
        pt=o+chest(x,v,h)
        q=rot(y+tw+yaw)@rot(-pitch,'X')
        d=q@w(0,1,0)
        e=Matrix.Rotation(rad(bank),3,d)@(q@w(-1,0,0))
        if s=='l' and st=='1h': e=unit(up-d*d.z)
        grip(s,pt,d,e)
        return pt,d,e
    pt,d,e=wrist('r',main[st])
    if st=='2h':grip('l',pt-d*.108,d,e)
    else:wrist('l',off[st])
    for s in 'lr':
        ct[s+'elbow'].location=o+chest(.69 if s=='r' else -.69,-.21,-.48)
    update()
def set_action(act):
    arm.animation_data.action=act
    if act and act.slots:arm.animation_data.action_slot=act.slots[0]
def prev_key(ob,f,prev):
    q=ob.rotation_quaternion.copy()
    if ob.name in prev and q.dot(prev[ob.name])<0: q.negate();ob.rotation_quaternion=q
    prev[ob.name]=q
    for prop in ('location','rotation_quaternion'):ob.keyframe_insert(prop,frame=f+1)
driven=['pelvis','spine_01','spine_02','spine_03','neck_01','Head']
for st in styles:
    set_action(None)
    for e in ct.values(): e.animation_data_clear()
    for b in PB:b.rotation_mode='QUATERNION';b.matrix_basis=Matrix.Identity(4)
    update();rig();prev={}
    for f in range(end+1):
        for n in driven:PB[n].matrix_basis=Matrix.Identity(4)
        update();pose(st,f)
        for ob in [PB[n] for n in driven]+list(ct.values()):prev_key(ob,f,prev)
    bpy.ops.object.mode_set(mode='POSE')
    bpy.ops.nla.bake(frame_start=1,frame_end=end+1,only_selected=False,visual_keying=True,clear_constraints=True,use_current_action=False,bake_types={'POSE'})
    bpy.ops.object.mode_set(mode='OBJECT')
    a=arm.animation_data.action;a.name='GS_'+st+'_spin';a.use_fake_user=True
    a['loadout']={'dual':'Dual swords','2h':'Two hands / one sword','1h':'Sword + gun'}[st]
    print('BAKED',a.name,a.frame_range)
for e in ct.values():bpy.data.objects.remove(e,do_unlink=True)
for a in list(bpy.data.actions):
    if not a.name.startswith('GS_'):bpy.data.actions.remove(a)
arm.show_in_front=False;arm.data.display_type='STICK'
set_action(bpy.data.actions['GS_2h_spin']);sc.frame_set(1)
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(blend),compress=True)
# The stock exporter captures the principal hand, torso, feet and root. Sample the other
# wrist from the same baked action into an additional normal clip in actual chest coordinates.
for st in styles:
    nm=st+'_spin';act='GS_'+nm
    path=dest/(nm+'.json')
    sys.argv=['blender','--',str(blend),str(path),act,'30']
    runpy.run_path(str(project/'tools/blender/mocap_sword_keys.py'),run_name='__main__')
    sc=bpy.context.scene;arm=next(o for o in sc.objects if o.type=='ARMATURE')
    PB=arm.pose.bones; MW=arm.matrix_world.copy()
    keys=json.loads(path.read_text())['keys']
    expect=int(st=='2h')
    assert len(keys)==37 and all(k['left']==expect for k in keys)
    assert abs(keys[-1]['hy']-360)<.1
    live=[.333,.722] if st=='dual' else [.361,.722]
    clip=dict(src=act,fps=fps,slow=1.,chain=.806,live=live,keys=keys)
    path.write_text(json.dumps(clip,separators=(',',':')))
    other=[]
    for i,k in enumerate(keys):
        sc.frame_set(i+1)
        r=p('upperarm_r');l=p('upperarm_l');o=(r+l)*.5
        rc=unit(r-l);uc=p('neck_01')-p('spine_01');uc=unit(uc-rc*uc.dot(rc));fc=uc.cross(rc)
        def to(v):return [round(v.dot(b),4) for b in (rc,uc,-fc)]
        al=(r-p('lowerarm_r')).length+(p('lowerarm_r')-p('hand_r')).length
        hl=p('hand_l')
        if st=='2h':
            err=abs((p('hand_r')-hl).length-.108)
            if err>.0008: print('GRIP CHECK',st,i,err)
        else:
            d=unit(p('pinky_01_l')-p('index_01_l'))
            e=p('middle_01_l')-hl;e=unit(e-d*e.dot(d))
            other.append(dict(k,o=to((hl-o)/al),d=to(d),e=to(e)))
        for s,tr in zip('lr',tracks(st)):
            x,h,lift,*_=val(i,tr)
            err=(p('foot_'+s)-w(x,h,R['foot_'+s].translation.z+lift)).length
            if err>.002:print('ANKLE CHECK',st,s,i,round(err,4))
    if other:
        (dest/(nm+'_left.json')).write_text(json.dumps(dict(clip,keys=other,live=([0.,0.] if st=='1h' else [.306,.667])),separators=(',',':')))
    print('EXPORTED',nm,'turn',keys[-1]['hy'],'travel',keys[-1]['rt'])

