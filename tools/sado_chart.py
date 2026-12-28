"""Plot the playable terrain, roads and spawns from the Sado bake inputs."""
from pathlib import Path
import json
import sys
import numpy as np
from scipy.ndimage import gaussian_filter
from scipy.interpolate import CubicHermiteSpline
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib import patheffects as pe
from matplotlib.colors import LightSource, LinearSegmentedColormap
from matplotlib.collections import LineCollection

folder = Path(sys.argv[1])
doc = json.loads(Path("data/zones/sado.json").read_text(encoding="utf8"))
h,shore = np.fromfile(folder/"sado.raw",dtype="<f4").reshape(2,1025,1025)
navy = "#0c2634"
ink = "#0a212b"
paper = "#edf2e7"
amber = "#ffaf49"
cyan = "#62e6ee"
fig = plt.figure(figsize=(12,12),facecolor=navy)
ax = fig.add_axes([0,0,1,1])
ax.axis("off")
ax.set(xlim=(-16000,16000),ylim=(16000,-16000))
relief = LightSource(azdeg=310,altdeg=45).shade(gaussian_filter(h,.8),
    cmap=LinearSegmentedColormap.from_list("land",["#c5cd9e","#769274","#416c5c","#264e45","#66715e","#c3be9b"]),
    vmin=0, vmax=920,dx=31.25,dy=31.25,vert_exag=1.8,blend_mode="soft")
water = LinearSegmentedColormap.from_list("sea",["#0c2634","#103441","#16505c","#217c83"])(np.exp(np.minimum(shore,0)/800))
ax.imshow(np.where((h>0)[:,:,None],relief,water),extent=(-16015.625,16015.625,16015.625,-16015.625))
grid=np.linspace(-16000,16000,1025)
ax.contour(grid,grid,h,[0],colors=["#b0ded1"],linewidths=.7)
ax.contour(grid,grid,h,[120,240,360,480,600,720,840],colors=["#d3e9d3"],alpha=.22,linewidths=.35)
for t in range(-12000,16000,4000):
    ax.axhline(t,color="white",lw=.35,alpha=.11)
    ax.axvline(t,color="white",lw=.35,alpha=.11)
def line(pts,clr,lw,order=3):
    ax.plot(*np.asarray(pts).T,color=clr,linewidth=lw,zorder=order,solid_capstyle="round",solid_joinstyle="round")
def name(x,z,s,size,color=paper,bold=False,ha="left",back=False):
    t=ax.text(x,z,s,ha=ha,va='center',fontsize=size,color=color,weight="bold" if bold else "normal",zorder=9)
    if back:
        t.set_path_effects([pe.withStroke(linewidth=3,foreground=ink)])
for f in doc['features']:
    if f["type"]=="city":
        d=json.loads(Path(f["plan"].replace("res://","")).read_text(encoding="utf8"))
        ax.fill(*np.array(f['outline']).T,color="#404f51",zorder=2)
        streets=[[d["nodes"][a],d["nodes"][b]] for a,b,k in d["edges"]]
        ax.add_collection(LineCollection(streets,colors="#dad7bb",linewidths=.45,zorder=3))
    if f["type"]=="town":
        ax.add_patch(plt.Circle(f['c'],f['r'],color="#4d5c5e",ec=paper,lw=.7))
    if f["type"]=="wall":
        line(f['pts'],ink,5)
        line(f['pts'],amber,2.9,4)
    if f["type"]=="road":
        pts=np.array(f["pts"],dtype=float)
        # Match Terrain.road_curve's uniform Catmull-Rom interpolation.
        tangents=np.gradient(pts,axis=0)
        tangents[[0,-1]]*=.5
        curve=CubicHermiteSpline(np.arange(len(pts)),pts,tangents)
        road=curve(np.linspace(0,len(pts)-1,16*(len(pts)-1)+1))
        line(road,ink,3)
        line(road,cyan if f["class"]=="expressway" else paper,1.45,4)
    if f["type"]=="sado_terminal":
        line([[3620,-4670],[5580,-4670]],paper,5)
        for x in f["piers"]:
            line([[x,-4660],[x,-4960]],paper,2)
name(-14600,-13930,"SADO ISLAND",31,paper,True)
name(-14530,-12850,"NDIV    /    FREE FLIGHT     +     32 KM  ×  32 KM",10,cyan,True)
name(-14530,-11960,"PLAYTESTING    /    MAPS    /    SADO ISLAND",9,paper)
for i,(key,label,x,y) in enumerate([("walls","MANO BAY",-14450,7560),("city","MANO AVENUES",-14500,-4260),
                                  ("retreat","KINPOKU SHELTER",-12300,-7230),("port","RYOTSU PORT",7640,-6910)]):
    pt=doc["waypoints"]["fly_"+key]
    p=(pt["x"],pt["z"])
    end = (x-220,y) if x>0 else (x+4980,y)
    line([p,end],ink,2.4,5)
    line([p,end],paper,1.0,6)
    ax.scatter(*p,s=115,color=amber,edgecolors=ink,lw=1.8,zorder=7)
    name(x,y,"%02d  %s"%(i+1,label),12,paper,True,back=True)
name(-3300,-5010,"OSADO",12,paper,True,back=True)
name(3650,6650,"KOSADO",12,paper,True,back=True)
name(6850,-1510,"LAKE KAMO",10,paper,True,back=True)
line([[4540,-2830],[6630,-1510]],ink,1,6)
name(9300,11200,"N",13,paper,True,"center")
ax.annotate("",xy=(9300,11450),xytext=(9300,12900),arrowprops=dict(arrowstyle="-|>",color=paper,lw=2))
line([[10300,12800],[14300,12800]],paper,2.4)
for v in (10300,12300,14300):
    line([[v,12660],[v,12940]],paper,1.5)
name(12300,12260,"4 KM  IN GAME",10,paper,False,"center")
for col,label,y in [(amber,"Double seawall",8800),(cyan,"Expressway",9650),(paper,"Local roads",10500)]:
    line([[-14400,y],[-13450,y]],col,2.5)
    name(-13100,y,label,11)
name(-14500,14950,"Adapted terrain  /  Mapzen Terrain Tiles on AWS     •     SRTM & GMTED2010  /  USGS     •     ETOPO1  /  NOAA",9,"#afc7cc")
fig.savefig(folder/"sado_chart.png",dpi=148)
