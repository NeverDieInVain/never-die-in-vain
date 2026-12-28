"""The Reaver's own clips (2026-12-22), on Codex's rig: authored as Blender actions, added to our reaver.glb.
"stagger" and "death"; "coil" (the wind-up before its melee dash), "pounce" (the dash: the blade lands at POUNCE_HIT s) and
"gather" and "surge" (the chain: down on its haunches, both arms thrown back; then stretched out along its dashes) and
"run" (a loop, made with leg IK: its feet keep still on the ground at RUN_V m/s).

  blender --background "<NDIV - Unreal>/ReaverFlight/Reaver-Flight.blend" --python tools/reaver_clips.py -- <Fourth Project> [preview.png]

Poses are turns laid over the stalk's first frame (degrees, Blender axes: -Y is ahead; Rx + leans forward / swings a limb
back); the hips' height is solved each frame so its lowest point touches the ground. Then run tools/reaver_bake.gd.
"""
import bpy, sys, json, struct, math
import numpy as np
from mathutils import Quaternion as Q, Vector as V, Matrix as M
A = sys.argv[sys.argv.index('--') + 1:]
ROOT = A[0]
GLB = ROOT + '/assets/beta/reaver/reaver.glb'
sc = bpy.context.scene
rig = next(o for o in sc.objects if o.type == 'ARMATURE')
arm, pb = rig.data, rig.pose.bones
names = [b.name for b in arm.bones]
rest = {b.name: b.head_local.copy() for b in arm.bones}
par = {b.name: b.parent.name if b.parent else None for b in arm.bones}
basis = {b.name: b.matrix_local.to_quaternion() for b in arm.bones}
verts = {}
for o in rig.children:
    if o.type == 'MESH':
        k = o['pivot']
        a = np.array([v.co - rest[k] for v in o.data.vertices])
        verts[k] = np.vstack([verts[k], a]) if k in verts else a
stalk = next(a for a in bpy.data.actions if a.name.startswith('stalk'))
rig.animation_data.action = stalk
sc.frame_set(1)
base = {k: (basis[k] @ pb[k].rotation_quaternion.normalized() @ basis[k].inverted()).normalized() for k in names}
loc0 = {k: pb[k].location.copy() for k in names}
scl0 = {k: pb[k].scale.copy() for k in names}
hips0 = basis['hips'] @ pb['hips'].location

def R(x=0, y=0, z=0):
    return Q((0, 0, 1), math.radians(z)) @ Q((1, 0, 0), math.radians(x)) @ Q((0, 1, 0), math.radians(y))

# bone: (x, y, z) at each key; "move": the hips' shift (right, back) m. A bone left out of a key: 0. "both:x" is each side's, y / z mirrored.
CLIPS = {
 'stagger': [
  (1, {}),
  (4, {'move': (0, 1.5), 'torso': (-27, 0, 26), 'head': (-24, 0, -18), 'armr': (-62, 46, 0), 'forer': (-22, 0, 0), 'arml': (38, 22, 0), 'both:pylon_base': (-24, 18, 0),
       'both:pylon_palm': (-30, 0, 0), 'thighl': (-20, 0, 0), 'shinl': (34, 0, 0), 'thighr': (12, 0, 0), 'jaw1.r': (0, 24, 0), 'jaw2.r': (0, 22, 0)}),
  (9, {'move': (.3, 2.3), 'torso': (-15, 0, 32), 'head': (-8, 0, -30), 'armr': (-40, 58, 0), 'forer': (-34, 0, 0), 'arml': (46, 30, 0), 'both:pylon_base': (16, 22, 0),
       'both:pylon_palm': (20, 0, 0), 'thighl': (-30, 0, 0), 'shinl': (44, 0, 0), 'thighr': (18, 0, 0), 'shinr': (10, 0, 0)}),
  (15, {'move': (.1, 1.0), 'torso': (17, 0, 8), 'head': (14, 0, 10), 'armr': (-8, 20, 0), 'forer': (-14, 0, 0), 'arml': (10, 12, 0), 'both:pylon_base': (10, 6, 0),
        'both:thigh': (-14, 0, 0), 'both:shin': (24, 0, 0)}),
  (22, {})],
 'death': [
  (1, {}),
  (5, {'move': (0, .9), 'torso': (-34, 0, 14), 'head': (-38, 0, 12), 'armr': (-48, 50, 0), 'arml': (-30, 48, 0), 'both:pylon_base': (-28, 24, 0), 'both:pylon_palm': (-40, 0, 0),
       'both:thigh': (-8, 0, 0), 'both:shin': (14, 0, 0)}),
  (12, {'move': (-.3, 1.0), 'torso': (-14, 0, -18), 'head': (-30, 0, -26), 'armr': (-20, 34, 0), 'arml': (-44, 40, 0), 'forel': (-40, 0, 0), 'both:pylon_base': (12, 30, 0),
        'both:thigh': (-34, 6, 0), 'both:shin': (62, 0, 0)}),
  (20, {'move': (0, .4), 'torso': (24, 0, -6), 'head': (26, 0, -10), 'armr': (-8, 16, 0), 'arml': (-20, 40, 0), 'both:pylon_base': (24, 6, 0), 'both:pylon_palm': (34, 0, 0),
        'both:thigh': (-22, 8, 0), 'both:shin': (106, 0, 0), 'both:foot': (30, 0, 0)}),
  (28, {'move': (0, .3), 'torso': (10, 0, 4), 'head': (-10, 0, 14), 'armr': (-12, 18, 0), 'arml': (-12, 42, 0), 'both:pylon_base': (4, 16, 0), 'both:pylon_palm': (-16, 0, 0),
        'both:thigh': (-14, 8, 0), 'both:shin': (102, 0, 0), 'both:foot': (34, 0, 0)}),
  (38, {'move': (0, .2), 'torso': (26, 0, 2), 'head': (34, 0, 6), 'armr': (-14, 14, 0), 'arml': (-16, 40, 0), 'both:pylon_base': (26, 4, 0), 'both:pylon_palm': (30, 0, 0),
        'both:thigh': (-12, 8, 0), 'both:shin': (102, 0, 0), 'both:foot': (34, 0, 0)}),
  (50, {'move': (.5, -2.6), 'hips': (62, 8, 8), 'torso': (10, 0, 6), 'head': (-14, 0, 20), 'armr': (-62, 40, 0), 'arml': (-104, 40, 0), 'both:pylon_base': (10, 16, 0),
        'both:thigh': (8, 8, 0), 'both:shin': (40, 0, 0), 'both:foot': (30, 0, 0), 'both:uarm': (0, 10, 0)}),
  (55, {'move': (.6, -3.2), 'hips': (78, 10, 10), 'torso': (2, 0, 8), 'head': (-22, 0, 34), 'armr': (-84, 44, 0), 'arml': (-128, 52, 0), 'both:pylon_base': (22, 26, 0), 'both:pylon_palm': (30, 0, 0),
        'both:thigh': (6, 9, 0), 'both:shin': (14, 0, 0), 'both:foot': (34, 0, 0), 'both:uarm': (0, 20, 0)}),
  (60, {'move': (.6, -3.2), 'hips': (75, 10, 10), 'torso': (5, 0, 8), 'head': (-16, 0, 36), 'armr': (-80, 44, 0), 'arml': (-125, 52, 0), 'both:pylon_base': (12, 30, 0), 'both:pylon_palm': (10, 0, 0),
        'both:thigh': (8, 9, 0), 'both:shin': (18, 0, 0), 'both:foot': (34, 0, 0), 'both:uarm': (0, 18, 0)}),
  (68, {'move': (.6, -3.2), 'hips': (78, 10, 10), 'torso': (2, 0, 8), 'head': (-20, 0, 38), 'armr': (-84, 46, 0), 'arml': (-128, 54, 0), 'both:pylon_base': (30, 34, 0), 'both:pylon_palm': (44, 0, 0),
        'both:thigh': (6, 9, 0), 'both:shin': (14, 0, 0), 'both:foot': (34, 0, 0), 'both:uarm': (0, 22, 0)})]}

CLIPS['coil'] = [
  (1, {}),
  (6, {'move': (0, 1.3), 'hips': (6, 0, -10), 'torso': (20, 0, -30), 'head': (-22, 0, 36), 'armr': (-32, 50, 0), 'forer': (-24, 0, 0), 'arml': (-34, 20, 0), 'forel': (-26, 0, 0),
       'both:pylon_base': (10, 14, 0), 'both:pylon_palm': (24, 0, 0), 'thighl': (-46, 6, 0), 'shinl': (62, 0, 0), 'footl': (-16, 0, 0), 'thighr': (-4, -6, 0), 'shinr': (48, 0, 0), 'footr': (-24, 0, 0)}),
  (13, {'move': (0, 2.2), 'hips': (10, 0, -14), 'torso': (27, 0, -40), 'head': (-32, 0, 48), 'armr': (-56, 76, 0), 'forer': (-6, 0, 0), 'arml': (-52, 26, 0), 'forel': (-34, 0, 0),
       'both:pylon_base': (-18, 26, 0), 'both:pylon_palm': (-30, 0, 0), 'thighl': (-62, 7, 0), 'shinl': (84, 0, 0), 'footl': (-22, 0, 0), 'thighr': (-8, -7, 0), 'shinr': (70, 0, 0), 'footr': (-34, 0, 0)}),
  (20, {'move': (0, 2.7), 'hips': (12, 0, -16), 'torso': (30, 0, -46), 'head': (-37, 0, 54), 'armr': (-62, 82, 0), 'forer': (0, 0, 0), 'arml': (-60, 28, 0), 'forel': (-36, 0, 0),
       'both:pylon_base': (-28, 32, 0), 'both:pylon_palm': (-44, 0, 0), 'thighl': (-68, 7, 0), 'shinl': (92, 0, 0), 'footl': (-24, 0, 0), 'thighr': (-10, -7, 0), 'shinr': (78, 0, 0), 'footr': (-36, 0, 0)})]
_c = CLIPS['coil'][-1][1]
for f, k in ((22, 1.4), (24, -1.2), (26, 1.4), (28, 0)):  # (held there, shaking)
    CLIPS['coil'].append((f, {**_c, 'torso': (30 + k, 0, -46 - k), 'armr': (-62 + 2 * k, 82, 0), 'both:pylon_palm': (-44 + 5 * k, 0, 0)}))
POUNCE_HIT = 0.21
CLIPS['pounce'] = [
  (1, _c),
  (3, {'move': (0, .4), 'hips': (34, 0, -10), 'torso': (22, 0, -40), 'head': (-52, 0, 46), 'armr': (-60, 78, 0), 'forer': (-6, 0, 0), 'arml': (30, 34, 0), 'both:pylon_base': (30, 20, 0),
       'both:pylon_palm': (30, 0, 0), 'thighl': (-30, 6, 0), 'shinl': (40, 0, 0), 'footl': (20, 0, 0), 'thighr': (16, -6, 0), 'shinr': (22, 0, 0), 'footr': (34, 0, 0)}),
  (6, {'move': (0, -1.6), 'hips': (20, 0, 14), 'torso': (18, 0, 34), 'head': (-34, 0, -40), 'armr': (-74, 26, 0), 'forer': (-8, 0, 0), 'arml': (48, 40, 0), 'both:pylon_base': (24, 26, 0),
       'both:pylon_palm': (10, 0, 0), 'thighl': (-14, 7, 0), 'shinl': (44, 0, 0), 'footl': (6, 0, 0), 'thighr': (-66, -6, 0), 'shinr': (50, 0, 0), 'footr': (-4, 0, 0)}),
  (9, {'move': (0, -2.2), 'hips': (22, 0, 22), 'torso': (30, 0, 52), 'head': (-34, 0, -58), 'armr': (-52, -34, 0), 'forer': (-34, 0, 0), 'arml': (56, 44, 0), 'both:pylon_base': (-10, 30, 0),
       'both:pylon_palm': (-24, 0, 0), 'thighl': (0, 7, 0), 'shinl': (58, 0, 0), 'footl': (-14, 0, 0), 'thighr': (-74, -7, 0), 'shinr': (84, 0, 0), 'footr': (-32, 0, 0)}),
  (15, {'move': (0, -1.8), 'hips': (18, 0, 18), 'torso': (28, 0, 44), 'head': (-26, 0, -48), 'armr': (-40, -26, 0), 'forer': (-40, 0, 0), 'arml': (34, 30, 0), 'both:pylon_base': (6, 20, 0),
       'both:pylon_palm': (10, 0, 0), 'thighl': (-6, 7, 0), 'shinl': (60, 0, 0), 'footl': (-16, 0, 0), 'thighr': (-66, -7, 0), 'shinr': (82, 0, 0), 'footr': (-34, 0, 0)}),
  (27, {})]

_g = {'move': (0, 2.6), 'hips': (26, 0, 0), 'torso': (34, 0, 0), 'head': (-54, 0, 0), 'armr': (64, 40, 0), 'forer': (-10, 0, 0), 'arml': (64, -40, 0), 'forel': (-10, 0, 0),
      'both:pylon_base': (-34, 44, 0), 'both:pylon_palm': (-50, 0, 0), 'thighl': (-88, 9, 0), 'shinl': (104, 0, 0), 'footl': (-42, 0, 0), 'thighr': (-50, -9, 0), 'shinr': (104, 0, 0), 'footr': (-62, 0, 0)}
CLIPS['gather'] = [
  (1, {}),
  (5, {'move': (0, 1.6), 'hips': (-10, 0, 0), 'torso': (-16, 0, 0), 'head': (10, 0, 0), 'armr': (-30, 50, 0), 'arml': (-30, -50, 0), 'both:pylon_base': (10, 40, 0),
       'both:thigh': (-24, 8, 0), 'both:shin': (40, 0, 0), 'both:foot': (-6, 0, 0)}),
  (14, _g), (17, {**_g, 'torso': (36, 0, 2), 'both:pylon_palm': (-40, 0, 0)}), (20, {**_g, 'torso': (33, 0, -2)}), (23, {**_g, 'torso': (36, 0, 2), 'both:pylon_palm': (-40, 0, 0)}), (26, _g)]
_s = {'move': (0, -.6), 'hips': (46, 0, -8), 'torso': (14, 0, -30), 'head': (-52, 0, 34), 'armr': (-40, 70, 0), 'forer': (-14, 0, 0), 'arml': (44, -24, 0), 'both:pylon_base': (34, 14, 0),
      'both:pylon_palm': (34, 0, 0), 'thighl': (-46, 6, 0), 'shinl': (62, 0, 0), 'footl': (14, 0, 0), 'thighr': (12, -6, 0), 'shinr': (30, 0, 0), 'footr': (38, 0, 0)}
CLIPS['surge'] = [(1, _g), (4, _s), (13, {**_s, 'torso': (18, 0, -36), 'armr': (-52, 76, 0)}), (20, {**_s, 'torso': (20, 0, -42), 'armr': (-58, 80, 0)}), (24, _c), (28, _c)]

# THE RUN: a hunched, loping run. Each foot: DUTY of the cycle on the ground, swept straight back at RUN_V; the rest in the air.
RUN_N, DUTY, REACH, PUSH, RUN_UP = 18, 0.4, 5.0, 4.4, 10.1
RUN_V = (REACH + PUSH) / (DUTY * RUN_N / 24)

def run_pose(f):
    t = (f - 1) / RUN_N
    w = 2 * math.pi * t
    sn, cs = math.sin(w), math.cos(w)
    up = RUN_UP - 0.55 * math.cos(2 * w - 1.6)
    rel = {k: base[k] for k in names}
    hx = 10 + 3 * math.cos(2 * w)
    rel['hips'] = R(hx, 0, 7 * cs) @ base['hips']
    for s, off, sg in (('l', 0.0, 1), ('r', 0.5, -1)):
        q = (t + off) % 1.0
        if q < DUTY:
            k = q / DUTY
            y, z, pitch = -REACH + (REACH + PUSH) * k, 0.0, 34 * max(0, (k - .6) / .4) ** 2
        else:
            k = (q - DUTY) / (1 - DUTY)
            e = k * k * (3 - 2 * k)
            y, z = PUSH - (REACH + PUSH) * e + 1.3 * math.sin(2 * math.pi * k) , 4.3 * math.sin(math.pi * k ** .8)
            pitch = 34 + 26 * math.sin(math.pi * min(1, k * 1.5)) - 34 * e - 8 * math.sin(math.pi * k) ** 2
        z += 1.05 + 1.6 * math.sin(math.radians(max(pitch, 0)))
        a, b = (rest['shin' + s] - rest['thigh' + s]).length, (rest['foot' + s] - rest['shin' + s]).length
        dy, dz = y - .3, up - z
        d = min(math.hypot(dy, dz), (a + b) * .995)
        aim = math.atan2(dy, dz)
        th = aim - math.acos((a * a + d * d - b * b) / (2 * a * d))
        sh = aim + math.acos((b * b + d * d - a * a) / (2 * b * d))
        th, sh = math.degrees(th), math.degrees(sh)
        rel['thigh' + s] = R(th - hx, -6 * sg, -7 * cs)
        rel['shin' + s] = R(sh - th)
        rel['foot' + s] = R(pitch - sh, 5 * sg)
    def add(k, *a):
        rel[k] = R(*a) @ base[k]
    add('torso', 26 + 4 * math.cos(2 * w + .8), 0, -15 * cs)
    add('head', -34 - 4 * math.cos(2 * w + .4), 0, 9 * cs)
    add('armr', 34 + 13 * cs, 26, 0)
    add('forer', -30 - 9 * cs)
    add('arml', -12 - 26 * cs, -20, 0)
    add('forel', -34 + 12 * cs)
    for s, sg in (('l', 1), ('r', -1)):
        add('pylon_base.' + s, 14 + 9 * math.cos(2 * w - .6), -16 * sg, 0)
        add('pylon_palm.' + s, 18 * math.cos(2 * w - 1.5))
    return rel, V((rest['hips'].x + .35 * sn, rest['hips'].y + .3, up))

CLIPS['run'] = [(1, {}), (RUN_N + 1, {})]

def spread(key):
    out = {}
    for k, v in key.items():
        if not k.startswith('both:'):
            out[k] = v
            continue
        n = k[5:]
        for s, sg in (('l', 1), ('r', -1)):
            b = n + '.' + s if n + '.' + s in rest else n + s
            assert b in rest, b
            out[b] = (v[0], -sg * v[1], sg * v[2])
    return out

def ground(rel, at, skip=()):
    """The hips' height that puts the lowest vertex on z = 0."""
    head, rot, low = {}, {}, 1e9
    for k in names:
        p = par[k]
        rot[k] = rot[p] @ rel[k] if p else rel[k]
        head[k] = head[p] + rot[p] @ (rest[k] - rest[p] + basis[k] @ loc0[k]) if p else at
        if k in verts and not k.startswith(('whip', 'hook') + tuple(skip)):
            r = np.array(rot[k].to_matrix())
            low = min(low, float((verts[k] @ r[2]).min() + head[k].z))
    return at.z - low

C = M(((-1, 0, 0), (0, 0, 1), (0, 1, 0)))
def gq(q):
    q = (C @ q.to_matrix() @ C.transposed()).to_quaternion().normalized()
    return [q.x, q.y, q.z, q.w]

raw = open(GLB, 'rb').read()
n = struct.unpack('<I', raw[12:16])[0]
doc = json.loads(raw[20:20 + n])
blob = bytearray(raw[28 + n:])
doc['animations'] = [a for a in doc['animations'] if a['name'] not in CLIPS]
# What the clips taken out left behind goes too.
used = {a for m in doc['meshes'] for q in m['primitives'] for a in list(q['attributes'].values()) + [q['indices']] if a is not None}
used |= {x for a in doc['animations'] for q in a['samplers'] for x in (q['input'], q['output'])}
used |= {x['inverseBindMatrices'] for x in doc.get('skins', [])}
keep = sorted(used)
views = sorted({doc['accessors'][a]['bufferView'] for a in keep} | {i['bufferView'] for i in doc.get('images', []) if 'bufferView' in i})
packed = bytearray()
for i in views:
    b = doc['bufferViews'][i]
    o = b.get('byteOffset', 0)
    packed += b'\0' * (-len(packed) % 4)
    b['byteOffset'], o = len(packed), o
    packed += blob[o:o + b['byteLength']]
blob = packed + b'\0' * (-len(packed) % 4)
doc['bufferViews'] = [doc['bufferViews'][i] for i in views]
doc['accessors'] = [doc['accessors'][a] for a in keep]
for a in doc['accessors']:
    a['bufferView'] = views.index(a['bufferView'])
for i in doc.get('images', []):
    if 'bufferView' in i:
        i['bufferView'] = views.index(i['bufferView'])
at_ = {a: i for i, a in enumerate(keep)}
for m in doc['meshes']:
    for q in m['primitives']:
        q['attributes'] = {k: at_[a] for k, a in q['attributes'].items()}
        q['indices'] = at_[q['indices']]
for a in doc['animations']:
    for q in a['samplers']:
        q['input'], q['output'] = at_[q['input']], at_[q['output']]
for x in doc.get('skins', []):
    x['inverseBindMatrices'] = at_[x['inverseBindMatrices']]
node = {x['name']: i for i, x in enumerate(doc['nodes'])}
def access(a, kind):
    ar = np.array(a, dtype='<f4')
    doc['bufferViews'].append({'buffer': 0, 'byteOffset': len(blob), 'byteLength': ar.nbytes})
    blob.extend(ar.tobytes())
    f = ar.reshape(len(ar), -1)
    doc['accessors'].append({'bufferView': len(doc['bufferViews']) - 1, 'componentType': 5126, 'count': len(ar), 'type': kind, 'min': f.min(0).tolist(), 'max': f.max(0).tolist()})
    return len(doc['accessors']) - 1

for clip, keys in CLIPS.items():
    keys = [(f, spread(k)) for f, k in keys]
    for a in [a for a in bpy.data.actions if a.name == clip]:
        bpy.data.actions.remove(a)
    act = bpy.data.actions.new(clip)
    act.use_fake_user = True
    rig.animation_data.action = act
    num = keys[-1][0]
    rots, hips, prev = {k: [] for k in names}, [], {}
    for f in range(1, num + 1):
        i = max(j for j in range(len(keys)) if keys[j][0] <= f)
        j = min(i + 1, len(keys) - 1)
        u = 0 if i == j else (f - keys[i][0]) / (keys[j][0] - keys[i][0])
        u = u * u * (3 - 2 * u) if not (clip == 'death' and keys[j][0] in (50,)) else u ** 2.2  # (the topple: it gathers speed)
        val = lambda k, d: [x + (y - x) * u for x, y in zip(keys[i][1].get(k, d), keys[j][1].get(k, d))]
        rel = {k: R(*val(k, (0, 0, 0))) @ base[k] for k in names}
        mv = val('move', (0, 0))
        at = V((rest['hips'].x + hips0.x + mv[0], rest['hips'].y + hips0.y + mv[1], 20))
        at.z = ground(rel, at, ('hand', 'fore', 'talon', 'unit', 'uarm', 'pylon') if clip in ('coil', 'pounce', 'gather', 'surge') else ())
        if clip == 'run':
            rel, at = run_pose(f)
        hips.append(tuple(C @ at))
        for k in names:
            q = (basis[k].inverted() @ rel[k] @ basis[k]).normalized()
            if k in prev and q.dot(prev[k]) < 0:
                q.negate()
            prev[k] = q
            pb[k].rotation_mode = 'QUATERNION'
            pb[k].rotation_quaternion = q
            pb[k].keyframe_insert('rotation_quaternion', frame=f, group=k)
            pb[k].location = basis['hips'].inverted() @ (at - rest['hips']) if k == 'hips' else loc0[k]
            pb[k].scale = scl0[k]
            if k == 'hips' or k.startswith(('whip', 'hook')):
                pb[k].keyframe_insert('location', frame=f, group=k)
                pb[k].keyframe_insert('scale', frame=f, group=k)
            g = gq(rel[k])
            if rots[k] and sum(a * b for a, b in zip(g, rots[k][-1])) < 0:
                g = [-x for x in g]
            rots[k].append(g)
    anim = {'name': clip, 'samplers': [], 'channels': []}
    t = access(np.arange(num) / 24, 'SCALAR')
    def chan(nd, path, vals, kind):
        anim['channels'].append({'target': {'node': nd, 'path': path}, 'sampler': len(anim['samplers'])})
        anim['samplers'].append({'input': t, 'output': access(vals, kind), 'interpolation': 'LINEAR'})
    for k in names:
        chan(node[k], 'rotation', rots[k], 'VEC4')
    chan(node['hips'], 'translation', hips, 'VEC3')
    for k in names:
        if k.startswith('whip') and k != 'whip00':
            chan(node[k], 'translation', [tuple(C @ (rest[k] - rest[par[k]] + basis[k] @ loc0[k]))] * num, 'VEC3')
        if k.startswith('hook'):
            chan(node[k], 'scale', [tuple(scl0[k])] * num, 'VEC3')
    doc['animations'].append(anim)
    print('CLIP', clip, num, 'frames, hips', [round(h[1], 1) for h in hips[::6]])
doc['buffers'] = [{'byteLength': len(blob)}]
j = json.dumps(doc, separators=(',', ':')).encode()
j += b' ' * (-len(j) % 4)
open(GLB + '.tmp', 'wb').write(struct.pack('<4sIII4s', b'glTF', 2, len(j) + len(blob) + 28, len(j), b'JSON') + j + struct.pack('<I4s', len(blob), b'BIN\0') + blob)
import os
os.replace(GLB + '.tmp', GLB)
os.makedirs(ROOT + '/assets/beta/reaver/src', exist_ok=True)
open(ROOT + '/assets/beta/reaver/src/.gdignore', 'w').close()
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=ROOT + '/assets/beta/reaver/src/reaver.blend', compress=True, copy=True)
if len(A) > 1:  # a contact sheet, workbench
    sc.render.engine = 'BLENDER_WORKBENCH'
    sc.display.shading.color_type = 'MATERIAL'
    sc.render.resolution_x, sc.render.resolution_y = 480, 400
    sc.render.film_transparent = False
    cam = bpy.data.objects.new('pv', bpy.data.cameras.new('pv'))
    sc.collection.objects.link(cam)
    cam.data.type = 'ORTHO'; cam.data.ortho_scale = 34; cam.data.clip_end = 500
    cam.location = (60, -50, 26)
    cam.rotation_euler = (V((0, 0, 8)) - cam.location).to_track_quat('-Z', 'Y').to_euler()
    sc.camera = cam
    for o in sc.objects:
        if o.type == 'MESH' and o.parent != rig: o.hide_render = True
    for clip, fs in (('stagger', (1, 4, 9, 15)), ('death', (5, 12, 20, 28, 38, 46, 55, 68)), ('coil', (1, 6, 13, 20)), ('pounce', (1, 3, 5, 6, 7, 9, 15, 21)), ('gather', (1, 5, 10, 14)), ('surge', (1, 4, 13, 24)), ('run', (1, 3, 5, 7, 10, 12, 14, 16))):
        if len(A) > 2 and clip not in A[2:]: continue
        rig.animation_data.action = bpy.data.actions[clip]
        for f in fs:
            sc.frame_set(f)
            sc.render.filepath = '%s_%s_%02d.png' % (A[1], clip, f)
            bpy.ops.render.render(write_still=True)
