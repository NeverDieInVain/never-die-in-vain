# THE MEN'S RUN (the Developer 2026-11-02: "the male run is too mincing, its ok for females but not males, they need a
# manlier run"). The pack's Jog_Fwd (assets/quaternius/ual/UAL1_Standard.glb) swings the arms mostly BEHIND the body,
# nearly straight, forearms flared out and the open hands flapping: light and dainty on the chibi. Run_M keeps the
# jog's legs, hips, chest and head and re-keys both arms, every frame: a runner's pump, timed by the OPPOSITE leg's
# swing, the upper arm close to the side driving from FWD deg forward to BACK deg back, the elbow held bent (FLEX deg,
# a little tighter as the arm comes through), the forearm in line with the run, the hand coming up to the chest.
#   blender -b --python tools/blender/run_m.py -- assets/quaternius/ual/UAL1_Standard.glb assets/chibi_anim/run_m.glb
# Also saves the working file assets/chibi_anim/src/run_m.blend. ChibiRig plays it for male bodies ("m/Run_M").
import bpy, sys, math, os
from mathutils import Vector

src, out = sys.argv[sys.argv.index('--') + 1:][:2]
FWD = 42.0     # deg: the upper arm's forward drive
BACK = 30.0    # deg: and back (ChibiRig caps the swing behind anyway: the hair sprite)
FLEX = 80.0    # deg: the elbow at the back of the swing ...
FLEX_FWD = 88.0  # ... and at the front (the fist up at the chest)
OUT = 0.16     # the upper arm's lean out from the side (a man's broader carriage, clear of the ribs)
IN = 0.12      # the forearm's lean in towards the centre line (the fists cross in front a touch)

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
arm = [o for o in bpy.data.objects if o.type == 'ARMATURE'][0]
jog = bpy.data.actions['Jog_Fwd_Loop']
act = jog.copy()
act.name = 'Run_M_Loop'
arm.animation_data.action = act
pb = arm.pose.bones
f0, f1 = int(jog.frame_range[0]), int(round(jog.frame_range[1]))
sc = bpy.context.scene
F, U = Vector((0, -1, 0)), Vector((0, 0, 1))  # the pack's forward (glTF +Z) and up in Blender
W = arm.matrix_world


def head(n):
    return W @ pb[n].head


def swing(thigh, calf):
    """the leg's swing in the side view, deg (+ forward)"""
    d = (head(calf) - head(thigh)).normalized()
    return math.degrees(math.atan2(d.dot(F), -d.dot(U)))


def sag(a, lat, lean):
    """a direction a deg from straight down, forward-positive, leaned lat*lean sideways"""
    r = math.radians(a)
    return (-U * math.cos(r) + F * math.sin(r) + lat * lean).normalized()


def aim(name, child, target):
    """turn pose bone name (in world space, about its head) so its head->child joint points along target"""
    b = pb[name]
    cur = (head(child) - head(name)).normalized()
    q = cur.rotation_difference(target)
    m = W @ b.matrix
    loc = m.to_translation()
    rot = q.to_matrix().to_4x4() @ m.to_3x3().to_4x4()
    rot.translation = loc
    b.matrix = W.inverted() @ rot
    bpy.context.view_layer.update()


# the opposite leg's swing over the cycle (sampled first, from the jog: the arms don't move the legs)
legs = {}
for f in range(f0, f1 + 1):
    sc.frame_set(f)
    legs[f] = {'l': swing('thigh_r', 'calf_r'), 'r': swing('thigh_l', 'calf_l')}
for s in 'lr':
    vals = [legs[f][s] for f in legs]
    lo, hi = min(vals), max(vals)
    for f in legs:
        legs[f][s] = (legs[f][s] - lo) / (hi - lo) * 2.0 - 1.0  # -1 back .. +1 forward

for f in range(f0, f1 + 1):
    sc.frame_set(f)
    for s in 'lr':
        lat = Vector((1, 0, 0)) if s == 'l' else Vector((-1, 0, 0))  # (her left is +X, the pack facing -Y)
        k = legs[f][s]
        a = BACK * k if k < 0 else FWD * k
        flex = FLEX + (FLEX_FWD - FLEX) * max(0.0, k)
        aim('upperarm_' + s, 'lowerarm_' + s, sag(a, lat, OUT))
        aim('lowerarm_' + s, 'hand_' + s, sag(a + flex, -lat, IN))
        for n in ('upperarm_' + s, 'lowerarm_' + s, 'hand_' + s):
            pb[n].keyframe_insert('rotation_quaternion', frame=f)

# only this action, only the skeleton, out
for a in list(bpy.data.actions):
    if a != act:
        bpy.data.actions.remove(a)
for o in list(bpy.data.objects):
    if o.type == 'MESH':
        bpy.data.objects.remove(o)
os.makedirs(os.path.join(os.path.dirname(out), 'src'), exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(os.path.join(os.path.dirname(out), 'src', 'run_m.blend')))
bpy.ops.export_scene.gltf(filepath=os.path.abspath(out), export_format='GLB', export_animation_mode='ACTIONS',
                          export_force_sampling=True, export_skins=False)
# the check: elbow and swing over the cycle
for f in range(f0, f1 + 1, 4):
    sc.frame_set(f)
    ua = (head('lowerarm_l') - head('upperarm_l')).normalized()
    fa = (head('hand_l') - head('lowerarm_l')).normalized()
    print('CHECK', f, 'swing', round(math.degrees(math.atan2(ua.dot(F), -ua.dot(U)))), 'elbow', round(math.degrees(ua.angle(fa))),
          'fore', tuple(round(x, 2) for x in fa))
print('WROTE', out)
