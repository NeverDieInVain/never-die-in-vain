"""NDIV Blender builder. Run with blender -b --factory-startup -P field_fleet.py -- <output-directory>.
Coordinates in draw routines are Blender metres (forward +Y). GLB and key data are Godot metres (-Z).
The tiny embedded glyph strips make this generator independent of local fonts and PIL.
"""
import sys,os,math,json,csv,struct
from collections import defaultdict
from pathlib import Path
from math import sin,cos,tau,pi
import bpy as b
from mathutils import Vector as V,Matrix as M
out=Path(sys.argv[sys.argv.index('--')+1]) if '--' in sys.argv else Path('assets/allies')
out.mkdir(exist_ok=True,parents=True)
paint=dict(olive='545c38',edge='737758',deep='343a30',black='171b19',tyre='242321',steel='464a46',silver='9c9c8c',ivory='e2e1cf',glass='243642',amber='dd8124',ochre='bc821d',yellow='f2be31',red='af3022',wine='852b20',lamp='fff4c9',skin='bf8259',suit='c05a28',blue='334550')
cells={'fire':(192,64,256,96),'ammo':(128,96,192,112),'vent':(0,176,64,208),'cab':(192,192,256,224),'wind':(64,176,128,208),'wheel':(64,64,128,128),'lamp':(192,0,224,32),'hazard':(128,64,192,96),'plate':(0,48,64,64),'unit':(64,0,96,32)}
clear=(.0625,.0625)
data=defaultdict(list); anim={}; far=False
def use(name):
 global active
 active=name
def xyz(p):return (round(p[0],6),round(p[2],6),round(-p[1],6))
def face(c,pts,uv=None):
 v=list(map(V,pts));normal=(v[1]-v[0]).cross(v[2]-v[0]).normalized()
 if normal.length<.9:return
 factor=.91+.15*normal.z+.036*normal.y
 rgb=[(int(paint[c][i:i+2],16)/255)**2.2*factor for i in [0,2,4]]
 vs=[xyz(p)+xyz(normal)+tuple(t)+(0.,float(c=='olive'))+tuple(round(min(1,k),5) for k in rgb)+(1.,) for p,t in zip(v,uv or [clear]*len(v))]
 data[active].extend((vs[0],vs[j],vs[j+1]) for j in range(1,len(v)-1))
def decal(c,cell,p,u,v):
 x,y,X,Y=cells[cell];p=V(p);u=V(u)*.5;v=V(v)*.5
 face(c,[p-u-v,p+u-v,p+u+v,p-u+v],[(a/256,d/256) for a,d in [(x+.6,Y-.6),(X-.6,Y-.6),(X-.6,y+.6),(x+.6,y+.6)]])
def solid(c,a,d,ends=3):
 if ends&1:face(c,a[::-1])
 if ends&2:face(c,d)
 for i in range(len(a)):face(c,[a[i-1],a[i],d[i],d[i-1]])
def rot(a,ax='X'):return M.Rotation(a,3,ax)
def box(c,x,y,z,w,l,h,bev=0,rot=None):
 t=V((x,y,z));R=rot or M.Identity(3)
 def cap(s):return [t+R@V((a*w/2,d*l/2,s*h/2)) for a,d in [(-1,-1),(1,-1),(1,1),(-1,1)]]
 solid(c,cap(-1),cap(1),2 if z<1.01 or far else 3)
def tube(c,a,d,r,n=8,r2=None,ends=3):
 a,d=V(a),V(d);R=(d-a).to_track_quat('Z','Y').to_matrix()
 if not far:n=min(n,16 if r>.6 else 10 if r>.25 else 8 if r>.074 else 5)
 def ring(p,r):return [p+R@V((r*cos(t*tau/n),r*sin(t*tau/n),0)) for t in range(n)]
 solid(c,ring(a,r),ring(d,r if r2==None else r2),ends)
def beam(c,a,d,w,h=None):
 a,d=V(a),V(d);box(c,*((a+d)/2),w,h or w,(a-d).length,0,(d-a).to_track_quat('Z','Y').to_matrix())
def line(c,pts,r,n=6):
 for a,d in zip(pts,pts[1:]):tube(c,a,d,r,n,ends=0)
GLYPHS={'FUEL 07': (65, 12, [[1, 0, 8, 2], [11, 0, 3, 10], [18, 0, 2, 9], [23, 0, 9, 2], [34, 0, 3, 10], [49, 0, 4, 1], [57, 0, 7, 2], [48, 1, 6, 1], [1, 2, 3, 3], [23, 2, 3, 3], [48, 2, 3, 1], [52, 2, 3, 1], [61, 2, 3, 1], [48, 3, 2, 6], [53, 3, 2, 6], [61, 3, 2, 1], [60, 4, 3, 1], [1, 5, 7, 2], [23, 5, 8, 2], [60, 5, 2, 1], [59, 6, 3, 1], [1, 7, 3, 5], [23, 7, 3, 3], [59, 7, 2, 2], [17, 9, 3, 1], [48, 9, 3, 1], [52, 9, 3, 1], [58, 9, 3, 3], [12, 10, 8, 1], [23, 10, 9, 2], [34, 10, 8, 2], [48, 10, 6, 1], [13, 11, 6, 1], [49, 11, 4, 1]]), 'AMMO': (50, 12, [[4, 0, 3, 1], [13, 0, 4, 3], [20, 0, 4, 4], [26, 0, 4, 3], [33, 0, 4, 4], [41, 0, 6, 1], [4, 1, 4, 1], [40, 1, 8, 1], [3, 2, 5, 1], [39, 2, 4, 1], [46, 2, 3, 1], [3, 3, 2, 2], [6, 3, 2, 1], [13, 3, 5, 2], [26, 3, 5, 2], [39, 3, 3, 1], [47, 3, 3, 6], [6, 4, 3, 1], [19, 4, 5, 1], [32, 4, 5, 1], [39, 4, 2, 4], [2, 5, 3, 1], [7, 5, 2, 1], [13, 5, 2, 7], [16, 5, 2, 2], [19, 5, 2, 2], [22, 5, 2, 7], [26, 5, 2, 7], [29, 5, 2, 2], [32, 5, 2, 2], [35, 5, 2, 7], [2, 6, 2, 1], [7, 6, 3, 1], [2, 7, 8, 1], [16, 7, 5, 1], [29, 7, 5, 1], [1, 8, 9, 1], [17, 8, 4, 2], [30, 8, 4, 2], [39, 8, 3, 1], [1, 9, 2, 1], [8, 9, 3, 2], [39, 9, 4, 1], [46, 9, 3, 1], [0, 10, 3, 2], [17, 10, 3, 2], [30, 10, 3, 2], [40, 10, 8, 1], [9, 11, 2, 1], [41, 11, 6, 1]]), 'G-05': (35, 12, [[4, 0, 5, 1], [19, 0, 4, 1], [28, 0, 6, 2], [2, 1, 9, 1], [18, 1, 6, 1], [2, 2, 3, 1], [8, 2, 3, 1], [18, 2, 3, 1], [22, 2, 3, 1], [28, 2, 2, 1], [1, 3, 3, 1], [9, 3, 2, 1], [18, 3, 2, 4], [23, 3, 2, 6], [27, 3, 3, 1], [1, 4, 2, 3], [27, 4, 6, 1], [27, 5, 7, 1], [6, 6, 6, 2], [27, 6, 3, 1], [31, 6, 3, 1], [1, 7, 3, 2], [13, 7, 7, 1], [32, 7, 3, 1], [9, 8, 3, 1], [13, 8, 4, 1], [18, 8, 2, 1], [27, 8, 2, 1], [32, 8, 2, 1], [2, 9, 3, 1], [8, 9, 4, 1], [18, 9, 3, 1], [22, 9, 3, 1], [27, 9, 3, 1], [31, 9, 3, 1], [2, 10, 9, 1], [18, 10, 6, 1], [27, 10, 7, 1], [4, 11, 6, 1], [19, 11, 4, 1], [28, 11, 5, 1]]), '整備': (40, 20, [[5, 0, 1, 2], [12, 0, 1, 2], [24, 0, 1, 3], [31, 0, 1, 2], [34, 0, 1, 2], [1, 2, 9, 1], [11, 2, 7, 1], [27, 2, 12, 1], [5, 3, 1, 1], [11, 3, 1, 1], [15, 3, 1, 2], [23, 3, 1, 3], [31, 3, 1, 2], [34, 3, 1, 2], [2, 4, 7, 1], [10, 4, 1, 1], [12, 4, 1, 2], [2, 5, 1, 1], [5, 5, 1, 1], [8, 5, 1, 1], [14, 5, 1, 1], [27, 5, 12, 1], [2, 6, 7, 1], [13, 6, 1, 1], [22, 6, 2, 2], [27, 6, 1, 6], [4, 7, 3, 1], [12, 7, 1, 1], [14, 7, 1, 1], [3, 8, 1, 1], [5, 8, 1, 2], [7, 8, 1, 1], [11, 8, 1, 1], [15, 8, 1, 1], [21, 8, 1, 1], [23, 8, 1, 10], [29, 8, 9, 1], [1, 9, 2, 1], [9, 9, 2, 1], [16, 9, 2, 1], [29, 9, 1, 2], [33, 9, 1, 2], [37, 9, 1, 2], [2, 11, 15, 1], [29, 11, 9, 1], [9, 12, 1, 2], [26, 12, 1, 3], [29, 12, 1, 2], [33, 12, 1, 2], [37, 12, 1, 2], [5, 13, 1, 4], [9, 14, 7, 1], [29, 14, 9, 1], [9, 15, 1, 2], [25, 15, 1, 2], [29, 15, 1, 3], [33, 15, 1, 3], [37, 15, 1, 2], [1, 17, 17, 1], [35, 17, 3, 1]]), 'F-07': (33, 12, [[1, 0, 8, 2], [17, 0, 4, 1], [25, 0, 7, 2], [16, 1, 6, 1], [1, 2, 3, 3], [16, 2, 3, 1], [20, 2, 3, 1], [29, 2, 3, 1], [16, 3, 2, 4], [21, 3, 2, 6], [29, 3, 2, 1], [28, 4, 3, 1], [1, 5, 7, 2], [28, 5, 2, 1], [27, 6, 3, 1], [1, 7, 3, 5], [11, 7, 7, 1], [27, 7, 2, 2], [11, 8, 4, 1], [16, 8, 2, 1], [16, 9, 3, 1], [20, 9, 3, 1], [26, 9, 3, 3], [16, 10, 6, 1], [17, 11, 4, 1]]), 'A-12': (35, 12, [[4, 0, 3, 1], [21, 0, 2, 1], [28, 0, 5, 1], [4, 1, 4, 1], [20, 1, 3, 1], [27, 1, 7, 1], [3, 2, 5, 1], [19, 2, 4, 1], [27, 2, 3, 1], [31, 2, 3, 1], [3, 3, 2, 2], [6, 3, 2, 1], [18, 3, 5, 1], [27, 3, 2, 1], [32, 3, 2, 2], [6, 4, 3, 1], [18, 4, 2, 1], [21, 4, 2, 8], [2, 5, 3, 1], [7, 5, 2, 1], [31, 5, 3, 1], [2, 6, 2, 1], [7, 6, 3, 1], [30, 6, 3, 1], [2, 7, 8, 1], [13, 7, 4, 2], [29, 7, 3, 1], [1, 8, 9, 1], [28, 8, 3, 1], [1, 9, 2, 1], [8, 9, 3, 2], [27, 9, 3, 1], [0, 10, 3, 2], [27, 10, 7, 1], [9, 11, 2, 1], [26, 11, 8, 1]])}
def label(s,x,y,z,size,side=1,c='ivory'):
 s=s.replace('   ',' ')
 if s not in GLYPHS:return
 W,H,rects=GLYPHS[s];p=V((x,y,z));r=V((0,side,0)) if abs(side)==1 else V((1,0,0));h=V((0,0,1))
 for u,v,w,d in rects:
  a=p+r*((u-W/2)*size/H)+h*((H/2-v)*size/H);du=r*(w*size/H);dv=h*(d*size/H)
  face(c,[a-dv,a+du-dv,a+du,a])
def wheel(s,y):
 def rim(x):return [(s*x,y+s*.52*cos(tau*i/16),.52+.52*sin(tau*i/16)) for i in range(16)]
 a=rim(.81);d=rim(1.19)
 solid('tyre',a,d,0)
 face('deep',d,[(.375+.121*cos(tau*i/16),.375-.121*sin(tau*i/16)) for i in range(16)])
def cab(code,accent,long=False):
 for y in ([2.4,-.85,-2.45,-4.05] if long else [2.4,-1,-2.45]):
  for s in [-1,1]:wheel(s,y)
 box('deep',0,-.66 if long else 0,.83,1.55,8.1 if long else 6.95,.37)
 for s in [-1,1]:
  box('olive',s*.95,.635,.73,.51,1.47,.68,.052)
  for y in [.135,1.14]:box('steel',s*.95,y,.73,.54,.072,.715)
  for z in [.38,.68]:box('steel',s*1.18,3.21,z,.31,.44,.075)
  for y in [1.74,-4.7 if long else -3.12]:box('tyre',s, y,.66,.49,.054,.84)
  box('deep',s, -2.45 if long else -1.72,1.109,.56,4.56 if long else 2.91,.092)
  box('steel',s*.9,-4.94 if long else -3.38,.88,.61,.19,.18)
  for i in range(3):box(['red','ivory','amber'][i],s*(.74+.16*i),-5.05 if long else -3.49,.88,.122,.03,.11)
 part='Forward control cab'
 box('olive',0,2.585,1.535,2.42,1.96,.88,.088)
 box('deep',0,2.54,2.32,2.34,1.78,.82,.05)
 box('olive',0,2.51,2.815,2.43,1.94,.18,.06)
 box('edge',0,2.55,2.909,2.21,1.66,.039)
 for i in range(-4,5):box('olive',i*.21,2.57,2.94,.066,1.2,.028)
 box('steel',0,3.585,.923,2.55,.267,.33,.054)
 box('black',0,3.563,1.47,1.39,.05,.56)
 for i in range(6):box('deep',0,3.61,1.24+.092*i,1.34,.077,.046)
 box('edge',0,3.63,1.52,.28,.065,.14)
 decal('steel','plate',(0,3.726,.932),(-.566,0,0),(0,0,.154))
 for s in [-1,1]:
  box('glass',s*.565,3.463,2.34,1.066,.054,.717,.012,rot(.115))
  beam('olive',(s*1.15,3.53,1.91),(s*1.13,3.425,2.74),.112)
  decal('glass','wind',(s*.565,3.496,2.34),(-1.061,0,0),(0,-.081,.706))

  box('olive',s*1.18,2.55,2.326,.077,1.73,.79)
  box('glass',s*1.224,2.746,2.34,.02,1.101,.65)
  box('glass',s*1.224,1.963,2.34,.02,.29,.65)
  box('deep',s*1.211,2.65,1.577,.024,1.48,.71)
  box('olive',s*1.225,2.65,1.577,.025,1.437,.672)
  box('black',s*1.247,2.127,1.81,.05,.24,.048)
  label(code,s*1.247,2.69,1.594,.192,s)
  decal('glass','cab',(s*1.239,2.746,2.34),(0,s*1.104,0),(0,0,.652))
  box(accent,s*1.246,2.695,1.361,.015,.79,.048)
  box('deep',s*1.115,2.4,1.15,.4,1.31,.138)
  box('black',s*.955,3.574,1.429,.48,.062,.406)
  for i in [0,1]:decal('lamp','lamp',(s*(.845+.21*i),3.612,1.438),(-.182,0,0),(0,0,.182))
  box('amber',s*.975,3.607,1.74,.31,.039,.082)
  box('black',s*.903,3.727,.92,.299,.02,.11)
  line('steel',[(s*1.18,3.2,2.63),(s*1.405,3.24,2.69),(s*1.405,3.24,2.22),(s*1.18,3.2,2.13)],.022)
  box('deep',s*1.42,3.235,2.46,.168,.097,.344,.036)
  box('amber',s*.94,3.46,2.856,.15,.092,.072)
  for y in [1.49]:
   tube('steel',(s*.991,y,1.09),(s*.991,y,2.75),.087)
   tube('deep',(s*.991,y,2.75),(s*.991,y,3.146),.064)
   for z in [1.78,2.56]:tube('edge',(s*.991,y,z),(s*.991,y,z+.08),.098)
 tube('black',(0,1.995,2.94),(0,1.995,3.01),.12)
 tube('amber',(0,1.995,3.01),(0,1.995,3.15),.101)

def fuel():
 use('supply_fuel_hull');cab('F-07','red')
 def barrel(c,y,Y,r,R=None):tube(c,(0,y,2.18),(0,Y,2.18),r,40,R)
 barrel('olive',-3.11,.88,1.015)
 for s,y in [(1,.88),(-1,-3.11)]:
  barrel('olive',y,y+.164*s,1.015,.92);barrel('edge',y+.164*s,y+.24*s,.92,.67)
 for y in [-3.07,-2.54,-.02,.768]:
  barrel('steel',y,y+.093,1.041)
  for s in [-1,1]:box('steel',s*.753,y,1.423,.11,.138,.485)
 barrel('wine',-2.4,-2.02,1.021)
 for y in [-2.42,-2.035]:barrel('ivory',y,y+.037,1.029)
 for s in [-1,1]:
  box('deep',s*.976,-1.005,2.19,.133,1.72,.536)
  label('FUEL 07',s*1.05,-1.005,2.19,.231,s)
  box('wine',s*1.02,.489,2.182,.038,.898,.492)
  decal('red','fire',(s*1.045,.489,2.182),(0,s*.887,0),(0,0,.465))
  tube('steel',(s*1.055,-3.07,1.385),(s*1.055,1.04,1.385),.104,16)
  for y in [-3,-2.2,-.51,.92]:tube('edge',(s*1.055,y,1.385),(s*1.055,y+.094,1.385),.12)
  for z in [1.605,1.758]:tube('tyre',(s*.996,-2.98,z),(s*.996,.91,z),.068)
  line('edge',[(s*.593,-2.94,3),(s*.593,-2.94,3.47),(s*.593,.72,3.47),(s*.593,.72,3)],.028)
  for y in [-1.89,-.59]:tube('edge',(s*.593,y,3),(s*.593,y,3.47),.026)
  box('steel',s*.474,-1.115,3.126,.234,3.91,.083)
 for y in [-2.42,-1.19,.121]:
  tube('deep',(0,y,3.165),(0,y,3.317),.35,20);tube('edge',(0,y,3.31),(0,y,3.36),.375,20);box('steel',0,y,3.4,.546,.1,.084)
 part='Pump and hose reel'
 box('deep',0,-3.389,1.273,2.12,.43,.635,.045)
 for x in [-.86,-.654,.654,.86]:
  for z in [1.19,1.36]:tube('silver',(x,-3.598,z),(x,-3.655,z),.074)
 tube('steel',(0,-3.581,1.25),(0,-3.672,1.25),.19,16)
 tube('red',(0,-3.664,1.25),(0,-3.70,1.25),.127)
 tube('tyre',(-.211,-3.39,2.24),(-.211,-3.68,2.24),.44,12,ends=0)
 tube('red',(-.211,-3.72,2.24),(-.211,-3.746,2.24),.255,10)
 for y in [-3.38,-3.68]:tube('steel',(-.211,y,2.24),(-.211,y-.035,2.24),.53,24)
 for x in [.464,.89]:tube('edge',(x,-3.52,1.534),(x,-3.52,3.31),.032)
 for i in range(7):tube('silver',(.464,-3.52,1.64+i*.261),(.89,-3.52,1.64+i*.261),.026)
def cargo():
 use('supply_ammo_hull');cab('A-12','yellow')
 box('deep',0,-1.23,2.15,2.39,4.52,1.96,.046)
 box('olive',0,-1.22,3.154,2.51,4.624,.133,.04)
 for i in range(13):box('edge',0,-3.22+i*.332,3.237,2.21,.063,.041)
 for s in [-1,1]:
  for i in range(3):
   y=.242-i*1.478
   box('olive',1.202*s,y,2.16,.087,1.409,1.787,.033)
   box('deep',1.25*s,y,2.203,.017,1.28,1.553)
   box('olive',1.263*s,y,2.206,.018,1.234,1.486)
   box('ochre',1.278*s,y,2.611,.02,1.389,.369)
   if i==0:label('AMMO',s*1.295,y,2.615,.211,s,'black')
   if i==1:decal('yellow','ammo',(s*1.297,y,2.61),(0,s*1.38,0),(0,0,.355))
   if i==2:decal('yellow','hazard',(s*1.297,y,2.61),(0,s*1.38,0),(0,0,.355))
   for k in [-1,1]:
    box('steel',1.286*s,y+k*.427,1.467,.081,.126,.244)
    box('silver',1.334*s,y+k*.427,1.464,.023,.072,.093)
    box('edge',1.286*s,y+k*.417,3.027,.083,.211,.087)
   decal('deep','vent',(s*1.291,y,1.954),(0,s*.924,0),(0,0,.401))
  for y in [1.034,-.495,-1.98,-3.48]:box('steel',s*1.237,y,2.152,.092,.075,2)
  box('olive',s*.591,-3.515,2.15,1.136,.094,1.788)
  box('yellow',s*.59,-3.571,2.55,1.139,.027,.226)
  for x in [.193,.914]:
   tube('silver',(s*x,-3.61,1.346),(s*x,-3.61,2.972),.029)
   for z in [1.456,2.211,2.863]:box('steel',s*x,-3.615,z,.124,.097,.067)
  for i in range(5):box('yellow',s*(.15+.214*i),-3.575,1.094,.102,.034,.19,0,rot(s*.51,'Y'))
 part='Stowed deck crane'
 tube('steel',(.676,.427,3.24),(.676,.427,3.53),.341,20)
 for x in [.49,.862]:
  beam('ochre',(x,.524,3.743),(x,-2.856,3.493),.193,.21)
  beam('yellow',(x,-2.856,3.493),(x,-.687,3.416),.144,.134)
  for y,z in [(.49,3.735),(-2.835,3.495)]:tube('steel',(x-.119,y,z),(x+.119,y,z),.147)
 for i in range(3):line('tyre',[(.571+.1*i,.616,3.46),(.571+.1*i,.81,3.86),(.571+.1*i,.548,3.914),(.571+.1*i,-2.3,3.716)],.026)
 box('deep',-.523,-1.19,3.281,.966,2.463,.085)


base='g05_chassis'
def simple(name,parent='',pos=(0,0,0)):
 use(name)
 anim[name]=dict(parent=parent,keys=[[i,list(xyz(pos)),[0.,0.,0.,1.]] for i in range(1,146)])
 return name
def pivot(name,parent,loc=(0,0,0)):
 if name.startswith(('Hydraulic','Locker')) or name.endswith(' rail'):
  use(base);return base
 return simple('g05_'+name.lower().replace('-1','minus').replace(' ','_'),parent,loc)
def motion(node,a,d,i,j,attr='location'):
 for f,p,q in anim[node]['keys']:
  t=max(0,min(1,(f-i)/(j-i)));t=t*t*(3-2*t)
  v=V(a).lerp(V(d),t)
  if attr=='location':p[:]=xyz(v)
  else:q[:]=[round(sin(v.x/2),7),0,0,round(cos(v.x/2),7)]
def stroke(name,parent,a,d,i,j):
 if name.endswith('lift 0'):
  use(parent);return parent
 node=pivot(name,parent,a);motion(node,a,d,i,j);return node
fuel();cargo()
simple(base);cab('G-05','ochre',True)
pivot('Hydraulic pack',base)
box('deep',0,-1.83,1.29,2.65,6.32,.258,.04)
for s in [-1,1]:
 pivot("Locker bank "+str(s),base)
 for j in range(4):
  y=.492-j*1.106
  box('olive',s*.779,y,1.78,1.05,1.046,.724,.05)
  box('steel',s*1.311,y,1.772,.035,.966,.619)
  box('olive',s*1.336,y,1.774,.029,.911,.569)
  for k in [-1,1]:
   box('black',s*1.356,y+.338*k,1.59,.035,.085,.146)
   box('silver',s*1.373,y+.338*k,1.591,.022,.051,.082)
  if j%2:
   for m in range(4):box('deep',s*1.364,y,1.697+m*.085,.036,.621,.036)
  else:label('整備' if j==0 else 'G-05',s*1.357,y,1.816,.225,s)
 for i in range(15):box('ochre',s*1.333,.69-i*.282,1.283,.021,.104,.174,0,rot(.55))
 for y in [-2.91,.72]:box('tyre',s*.694,y,2.164,.808,.198,.101)
 box('olive',s*.964,1.14,1.738,.594,.468,.551)
 for yy in [-1.71,-1.153]:
  tube('steel',(s*1.447,yy,.38),(s*1.447,yy,2.134),.029)
  for h in [1.32,1.98]:tube('steel',(s*1.305,yy,h),(s*1.447,yy,h),.03)
 for ii in range(6):tube('edge',(s*1.447,-1.71,.451+ii*.292),(s*1.447,-1.153,.451+ii*.292),.021)
 arm=stroke('Stabiliser '+str(s),base,(s*1.163,1.133,1.411),(s*2.524,1.133,1.411),1,14)
 box('steel',-s*.784,0,0,1.72,.366,.348)
 tube('deep',(0,0,-.491),(0,0,.621),.192)
 for z in [-.39,.455]:tube('ochre',(0,0,z),(0,0,z+.097),.201)
 stroke('Front jack '+str(s),arm,(0,0,-.688),(0,0,-1.342),14,23)
 tube('silver',(0,0,0),(0,0,.918),.125)
 box('black',0,0,0,.632,.58,.138)
# sliding tracks sit behind the rear axle
for s in [-1,1]:
 side='Right' if s>0 else 'Left'
 y=-4.337+.259*s
 pivot(side+' rail',base)
 box('deep',0,y,1.87,2.7,.501,.856)
 for k in [-1,1]:box('ochre',k*1.283,y,1.875,.115,.528,.886)
 for i in range(4):
  p=stroke(side+' outrigger '+str(i+1),base,(s*.043*i,y,1.875),(s*(1.852*i+1.04),y,1.875),22,53)
  box(['steel','edge','steel','silver'][i],0,0,0,2.44-i*.031,.47-i*.064,.781-i*.112)
  box('deep',s*(1.178-i*.016),0,0,.106,.483-i*.064,.809-i*.112)
  for h in [-1,1]:box('ochre',s*(1.064-i*.016),0,h*(.28-i*.05),.097,.49-i*.064,.094)
 carriage=stroke(side+' pedestal',base,(s*.705,-4.337,0),(s*7.73,-4.337,0),22,53)
 box('deep',0,0,2.316,1.164,1.161,.201)
 for k in [-1,1]:
  box('olive',k*.48,0,2.555,.172,.825,.576,.045)
  tube('steel',(k*.46,0,2.68),(k*.61,0,2.68),.248,20)
  tube('ochre',(k*.61,0,2.68),(k*.631,0,2.68),.154,16)
 # outboard pad folds down after spreading
 box('steel',s*.51,0,2.184,.345,1.22,.198)
 for k in [-1,1]:
  # Staggered jack sockets, ride out at deck height
  use(carriage)
  box('steel',s*.451,k*.625,1.94,.22,.231,.72)
  box('deep',s*.451,k*.625,1.625,.274,.271,.113)
  jack=stroke(side+' jack socket '+str(k),carriage,(s*.451,k*.625,2.352),(s*.451,k*.625,1.245),54,68)
  box('silver',0,0,.311,.164,.163,.811)
  tube('deep',(0,0,-.405),(0,0,.5),.152)
  tube('ochre',(0,0,-.39),(0,0,-.29),.168)
  pad=stroke(side+' pad '+str(k),jack,(0,0,-.535),(0,0,-1.155),68,78)
  tube('silver',(0,0,.03),(0,0,.844),.099)
  box('steel',0,0,0,.521,.622,.18,.042)
 mast=pivot(side+' trunnion',carriage,(0,0,2.683))
 motion(mast,(-pi/2,0,0),(0,0,0),78,105,'rotation_euler')
 for i in range(4):
  r=.405-.07*i
  h=3.951-.095*i
  seg=stroke(side+' lift '+str(i),mast,(0,0,i*.196),(0,0,i*2.284),107,138)
  box(['olive','steel','deep','steel'][i],0,0,h/2,r*2,r*2,h,.048)
  box('ochre',0,0,h-.127,2*r+.057,2*r+.057,.182)
  box('black',0,0,h-.251,2*r+.026,2*r+.026,.064)
  for k in [-1,1]:
   box('edge',k*(r-.053),-r,h*.49,.052,.034,h-.416)
   box('deep',k*r,0,h*.49,.036,.107,h-.426)
  if i==0:
   for j in range(7):box('ochre',0,-r-.022,.411+j*.432,.471,.035,.132,0,rot(.391*(-1)**j,'Y'))
   label('05',0,-r-.024,h-.622,.365,0)
 head=pivot(side+' basket hinge',seg,(0,0,h+.015))
 motion(head,(pi/2,0,0),(0,0,0),78,105,'rotation_euler')
 tube('steel',(-.39,0,0),(.39,0,0),.222,16)
 for k in [-1,1]:
  beam('steel',(k*.334,0,0),(k*.334,-.756,.622),.134)
  box('steel',k*.336,-1.149,.531,.152,1.411,.131)
 for j in [1,2,3]:
  reach=stroke(side+' reach '+str(j),head,(0,0,0),(0,-.875*j,0),113,138)
  for k in [-1,1]:
   box('edge' if j%2 else 'steel',k*.33,-1.227,.536,.156-.026*j,1.446,.164-.027*j)
   box('ochre',k*.33,-1.932,.536,.173-.026*j,.061,.177-.027*j)
 box('steel',0,-1.41,.581,1.32,.348,.125)
 basket=stroke(side+' work basket',reach,(0,0,0),(-s*.72,0,0),138,145)
 for yy in [-1.71,-1.153]:
  tube('steel',(s*.681,yy,-.448),(s*.681,yy,1.84),.028)
 for ii in range(5):tube('silver',(s*.681,-1.71,-.45+ii*.28),(s*.681,-1.153,-.45+ii*.28),.026)
 box('deep',0,-1.472,.675,1.337,1.776,.167)
 for j in range(14):box('edge',0,-.666-j*.124,.764,1.28,.04,.028)
 for k in [-1,1]:
  for yy in [-.61,-2.33]:
   box('ochre',k*.628,yy,1.289,.065,.064,1.12)
  for zz in [1.286,1.834]:
   box('yellow',k*.626,-1.465,zz,.049,1.78,.052)
   box('ochre',0,-1.47+k*.856,zz,1.301,.056,.055)
  box('ochre',k*.632,-1.471,.859,.064,1.786,.18)
  tube('steel',(k*.528,-.66,1.17),(k*.528,-.66,1.966),.038)
  box('steel',k*.528,-.671,1.977,.223,.18,.159)
  box('lamp',k*.528,-.779,1.977,.188,.03,.12)
 box('olive',0,-.843,1.116,1.082,.39,.674,.05)
 box('black',0,-1.048,1.187,.961,.031,.371)
 for j in range(6):box('edge',-.381+j*.15,-1.071,1.203,.063,.04,.16)
 box('deep',0,-2.352,1.052,1.241,.05,.404)
 label('G-05',-.243,-2.382,1.063,.178,0)
 label('整備',.296,-2.382,1.063,.195,0)
 for j in range(6):box('yellow',-.485+j*.193,-2.369,.713,.083,.025,.147,0,rot(.45,'Y'))
 # Inboard service roller and cable reel on the back wall.
 tube('steel',(-.35,-.75,1.61),(.35,-.75,1.61),.143)
 for k in [-1,1]:tube('ochre',(k*.315,-.75,1.61),(k*.353,-.75,1.61),.189)
 box('steel',-s*.578,-1.225,1.952,.22,.196,.205)
 tube('black',(-s*.603,-1.225,1.942),(-s*.812,-1.225,1.942),.081)
 box('ochre',-s*.587,-1.967,1.91,.197,.245,.174)
 tube('steel',(-s*.631,-1.967,1.914),(-s*.787,-1.967,1.914),.081)
def silhouette(kind,deployed=False):
 global far
 far=True;g=kind=='g05'
 use(('g05_far' if deployed else 'g05_road_far') if g else 'supply_'+kind+'_hull_far')
 box('deep',0,-.68 if g else 0,.97,2.25,8.35 if g else 6.96,.508)
 box('olive',0,2.58,1.51,2.43,2.04,1.02)
 box('glass',0,2.55,2.34,2.37,1.876,.7)
 box('olive',0,2.55,2.794,2.445,1.92,.226)
 for s in [-1,1]:
  for y in ([2.4,-.85,-2.45,-4.05] if g else [2.4,-1,-2.45]):
   tube('tyre',(s*.82,y,.52),(s*1.21,y,.52),.52,6,ends=2)
 if kind=='fuel':
  tube('olive',(0,-3.4,2.18),(0,1.08,2.18),1.02,10)
  tube('wine',(0,-2.4,2.18),(0,-2.03,2.18),1.036,10,ends=0)
  box('steel',0,-3.46,1.32,2,.49,.62)
  box('steel',0,-1,3.21,.67,3.67,.179)
 elif kind=='ammo':
  box('olive',0,-1.22,2.154,2.47,4.54,2.043)
  box('ochre',0,-1.22,2.61,2.49,4.56,.349)
  box('ochre',.664,-1.11,3.458,.58,3.531,.388)
  box('steel',0,-3.526,2.1,2.17,.084,1.69)
 elif not deployed:
  box('olive',0,-1.87,1.74,2.62,6.08,.927)
  box('steel',0,-2.21,2.673,2.32,4.902,.894)
  box('deep',0,-1.526,3.607,2.71,1.769,.699)
  box('ochre',0,-1.526,4.41,2.71,1.76,.115)
 else:
  box('olive',0,-1.87,1.74,2.62,6.08,.927)
  box('steel',0,-4.337,1.889,15.492,.793,.511)
  for s in [-1,1]:
   x=s*7.73
   box('steel',x,-4.337,1.36,1.219,1.226,2.72)
   box('olive',x,-4.337,4.506,.803,.803,4.142)
   box('steel',x,-4.337,9.917,.51,.51,6.811)
   for h in [6.47,8.722,10.96,13.186]:box('ochre',x,-4.337,h,.74,.74,.21)
   box('steel',x,-6.544,13.717,.828,4.471,.218)
   box('deep',s*7.01,-8.43,14.16,1.395,1.793,.622)
   box('ochre',s*7.01,-8.43,15.036,1.372,1.777,.1)
   for k in [-1,1]:box('ochre',s*7.01+k*.627,-9.21,14.723,.09,.088,.716)
   box('steel',s*2.52,1.133,.778,.412,.43,1.556)
   box('steel',s*1.825,1.133,1.41,1.438,.334,.334)
 far=False
for k in ('fuel','ammo','g05'):silhouette(k)
silhouette('g05',True)
def crew():
 # Local +Y forward. The feet straddle the platform centre.
 use('crew_welder_near')
 for k in [-1,1]:
  x=k*.129;u=.123*k
  box('tyre',x,u+.043,.062,.135,.273,.122)
  tube('blue',(x,u,.122),(x,.139+.056*k,.484),.075,6,.092,0)
  tube('blue',(x,.139+.056*k,.484),(x*.76,-.025,.834),.092,6,.118,0)
  tube('suit',(k*.193,.146,1.297),(k*.228,.209,1.03),.083,6,.072,1)
  tube('suit',(k*.228,.209,1.03),(k*.065,.472,1.161),.072,6,.06,1)
  box('deep',.056*k,.506,1.161,.098,.099,.133)
 tube('blue',(0,-.023,.758),(0,0,.909),.169,7,.155)
 tube('suit',(0,0,.898),(0,.068,1.09),.155,8,.174,0)
 tube('ivory',(0,.068,1.09),(0,.082,1.14),.176,8,.18,0)
 tube('suit',(0,.082,1.14),(0,.155,1.333),.18,8,.201,2)
 tube('skin',(0,.177,1.327),(0,.226,1.554),.074,8,.112,0)
 tube('tyre',(0,.153,1.412),(0,.155,1.537),.073,7,.102,1)
 for k in [-1,1]:
  face('black',[(k*.019,.326,1.484),(k*.067,.304,1.481),(k*.069,.302,1.498),(k*.017,.324,1.496)])
  tube('skin',(k*.082,.191,1.441),(k*.109,.19,1.447),.025,4,.022,2)
 face('wine',[(-.025,.296,1.405),(.025,.296,1.405),(.02,.303,1.414),(-.02,.303,1.414)])
 face('skin',[(-.017,.306,1.437),(0,.34,1.437),(0,.317,1.49)])
 face('skin',[(0,.317,1.49),(0,.34,1.437),(.017,.306,1.437)])
 tube('yellow',(0,.23,1.526),(0,.243,1.572),.144,10,.149)
 tube('yellow',(0,.243,1.572),(0,.233,1.671),.139,10,.073,2)
 box('yellow',0,.331,1.529,.212,.132,.029,0,rot(-.17))
 box('black',0,.569,1.318,.228,.048,.256)
 tube('steel',(0,.479,1.173),(0,.864,1.22),.038,5,.017,2)
 line('black',[(0,.51,1.17),(.243,.38,.63),(.269,.181,.11),(.234,-.188,.044)],.019,4)
 use('crew_welder_far')
 for k in [-1,1]:face('blue',[(k*.191,0,0),(k*.034,0,0),(k*.11,0,.976)])
 face('suit',[(-.138,0,.791),(.138,0,.791),(.206,.15,1.36),(-.206,.15,1.36)])
 face('yellow',[(-.166,.16,1.391),(.166,.16,1.391),(0,.17,1.69)])
 face('suit',[(0,-.166,.762),(0,.321,1.422),(0,-.1,1.316)])
 face('blue',[(0,-.118,0),(0,.154,0),(0,0,.901)])
 face('yellow',[(0,.07,1.396),(0,.402,1.54),(0,.193,1.702)])
crew()

def rename(n):
 if n=='g05_chassis':return n
 words=n[4:].split('_')
 if words[0] in ('left','right'):side=words.pop(0)[0]
 else:side='l' if words.pop()=='minus' else 'r'
 k=''
 if words[-1].isdigit() or words[-1]=='minus':k='2' if words[-1]=='minus' else words[-1];words.pop()
 return 'g05_'+'_'.join(words).replace('work_basket','basket')+'_'+side+k
data={rename(k) if k in anim else k:v for k,v in data.items()}
for v in anim.values():
 if v['parent']:v['parent']=rename(v['parent'])
anim={rename(k):v for k,v in anim.items()}
assert set(anim).issubset(data)
g=dict(asset=dict(version='2.0',generator='NDIV Field Fleet'),scenes=[dict(nodes=[])],scene=0,nodes=[],meshes=[],accessors=[],bufferViews=[],buffers=[])
buf=bytearray()
def stream(rows,typ,ct=5126):
 ix=len(g['accessors']);offset=len(buf)
 for row in rows:buf.extend(struct.pack('<'+('H' if ct==5123 else 'f')*len(row),*row))
 g['bufferViews'].append(dict(buffer=0,byteOffset=offset,byteLength=len(buf)-offset,target=34963 if ct==5123 else 34962))
 buf.extend(bytes(-len(buf)%4))
 g['accessors'].append(dict(bufferView=ix,count=len(rows),type=typ,componentType=ct,min=list(map(min,zip(*rows))),max=list(map(max,zip(*rows)))))
 return ix
counts=[['part','triangles','vertices']]
for name,tris in data.items():
 tab={};ids=[(tab.setdefault(v,len(tab)),) for tri in tris for v in tri]
 counts.append([name,len(tris),len(tab)])
 attrs={}
 for key,first,n in [('POSITION',0,3),('NORMAL',3,3),('TEXCOORD_0',6,2),('TEXCOORD_1',8,2),('COLOR_0',10,4)]:
  attrs[key]=stream([v[first:first+n] for v in tab],'VEC'+str(n))
 ix=len(g['nodes']);g['scenes'][0]['nodes'].append(ix);g['nodes'].append(dict(name=name,mesh=ix))
 g['meshes'].append(dict(name=name,primitives=[dict(attributes=attrs,indices=stream(ids,'SCALAR',5123))]))
g['buffers']=[dict(byteLength=len(buf))]
js=json.dumps(g,separators=(',',':')).encode();js+=b' '*(-len(js)%4)
(out/'field_fleet.glb').write_bytes(struct.pack('<4sIII4s',b'glTF',2,28+len(js)+len(buf),len(js),b'JSON')+js+struct.pack('<I4s',len(buf),b'BIN\0')+buf)
(out/'field_fleet_g05.json').write_text(json.dumps(dict(fps=15,parts=anim),separators=(',',':')),encoding='utf-8')
with open(out/'counts.csv','w',newline='') as f:csv.writer(f).writerows(counts)
print('COUNTS',counts[:5],counts[-6:])

