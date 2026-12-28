"""Survey the final packed floors, overlaid with the actual BETA graph."""
from pathlib import Path
import json,struct,sys
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
import matplotlib.colors as colors
from matplotlib.collections import LineCollection
from matplotlib.patches import Circle
import numpy as np
from scipy import ndimage
from spire_routes import unpack

ROOT=Path(__file__).resolve().parents[1]
ZONE=Path(sys.argv[1]) if len(sys.argv)>1 else ROOT/'data/zones'
OUT=Path(sys.argv[2]) if len(sys.argv)>2 else ROOT/'deliverables/hive_spire'
OUT.mkdir(exist_ok=True,parents=True)
data=json.loads((ZONE/'hive_spire_layout.json').read_bytes())
wp=json.loads((ZONE/'hive_spire_points.json').read_bytes())['waypoints']
rim=wp['spire_rim']['y']
graph=data['graph']
raw=unpack(ZONE/'hive_spire_floors.bin')
x0,z0,step,nx,nz,n=struct.unpack_from('<3f3I',raw)
ix=np.frombuffer(raw,'<i4',nx*nz+1,24)
fy=np.frombuffer(raw,'<f4',n,24+ix.nbytes)
ids=np.repeat(np.arange(nx*nz),np.diff(ix))[fy<4.]
depth=rim-fy[fy<4.]
x,z=ids//nz,ids%nz
background='#09131c'
panel='#101f2c'
white='#edf5f8'
fog='#a3bbc9'
gate='#ff647b'
palette=['#fbc178','#c4e88b','#4ce4c1','#62c8ff','#a699ff','#f1a2df']
cuts=[0,280,560,1000,1260,1600,2050]
levels=['Perimeter cuts','Processing basin','Narrows','Nursery','Return gallery','Core approaches']
def band(d):
    return np.clip(np.searchsorted(cuts[1:],d),0,5)


routes=[]
for e in graph['edges']:
    points=np.array(e['pts'])
    points[:,1]=rim-points[:,1]
    for p,q in zip(points,points[1:]):
        routes.append((p,q,band((p[1]+q[1])*.5)))
gates=[]
for g in data['gates']:
    pts=graph['edges'][g['edge']]['pts']
    xx,yy,zz=pts[len(pts)//2]
    gates.append((xx,rim-yy,zz))


def fig(size,title,subtitle):
    f=plt.figure(figsize=size,facecolor=background)
    f.text(.055,.958,'BLACK MARROW     /     CODEX HIVE SPIRE     /     4 m VOXELS',color=palette[2],fontsize=11,weight='bold')
    f.text(.054,.914,title,color=white,fontsize=26,weight='bold')
    f.text(.055,.882,subtitle,color=fog,fontsize=12)
    return f


def frame(ax,section=False):
    ax.set_facecolor(panel)
    for s in ax.spines.values():
        s.set_color('#375363')
    ax.tick_params(colors=fog,length=0,pad=7,labelsize=9)
    ax.set_axisbelow(True)
    ax.grid(color='#203644',linewidth=.65)
    ax.set_aspect('equal')
    if not section:
        ax.set_xlim(-2050,2050)
        ax.set_ylim(1920,-3620)
        ax.set_xticks(np.arange(-1500,1600,500))
        ax.set_yticks(np.arange(-3500,1800,500))
        ax.text(.958,.957,'N ↑',transform=ax.transAxes,color=white,ha='right',fontsize=12,weight='bold')
        ax.plot([-1820,-1320],[1730,1730],lw=3,color=white)
        ax.text(-1570,1610,'500 m',color=white,ha='center',fontsize=10)


def top(ax,focus=None):
    frame(ax)
    ax.add_patch(Circle((0,0),244,edgecolor='#728d9e',linestyle='--',fill=False,lw=1.2,zorder=2))
    # Separate sheets keep stacked corridors visible. Lower floors are painted first.
    for i in reversed(range(6)):
        if focus is not None and i!=focus:
            continue
        keep=(depth>=cuts[i])&(depth<cuts[i+1])
        m=np.zeros((nz,nx),bool)
        m[z[keep],x[keep]]=True
        tint=np.array(colors.to_rgb(palette[i]))
        rgba=np.zeros((nz,nx,4),dtype='f')
        rgba[:,:,:3]=tint
        rimmed=ndimage.binary_dilation(m)^m
        rgba[:,:,3]=m*(.32 if focus is not None else .25)+rimmed*.7
        ax.imshow(rgba,origin='lower',extent=(x0,x0+nx*step,z0,z0+nz*step),interpolation='nearest',zorder=1)
    lines(ax,0,2,focus)
    if focus in (None,0):
        pt=wp['spire_solo']
        ax.scatter(pt['x'],pt['z'],marker='*',s=155,color=white,edgecolors=background,zorder=7)
        if focus is None:
            ax.annotate('Solo start',(pt['x'],pt['z']),xytext=(1420,935),size=10,
                        color=white,ha='center',weight='bold',arrowprops=dict(arrowstyle='-',color=white))


def lines(ax,h,v,focus=None):
    for i in range(5,-1,-1):
        seg=[[p[[h,v]],q[[h,v]]] for p,q,k in routes if k==i]
        if focus is not None and focus!=i:
            ax.add_collection(LineCollection(seg,colors='#3c5060',linewidths=.9,zorder=1))
            continue
        for c,w in [(background,4.2),(palette[i],2.2)]:
            ax.add_collection(LineCollection(seg,colors=c,linewidths=w,zorder=3,capstyle='round'))
    for p in gates:
        if focus is None or band(p[1])==focus:
            ax.scatter(p[h],p[v],marker='D',s=43,color=gate,edgecolors=background,zorder=5)


def label(ax,key,title,at,h=0,v=2,size=10):
    p=list(graph['verts'][graph['names'][key]]['p'])
    p[1]=rim-p[1]
    col=palette[band(p[1])]
    ax.scatter(p[h],p[v],color=background,edgecolors=col,s=39,lw=1.7,zorder=6)
    ax.annotate(title,(p[h],p[v]),xytext=at,color=white,size=size,weight='bold',
        ha='center',va='center',bbox=dict(boxstyle='round,pad=.29',fc=background,ec='none',alpha=.94),
        arrowprops=dict(arrowstyle='-',lw=1,color=col),zorder=7)


def save(f,file):
    f.savefig(OUT/(file+'.png'),dpi=150)
    plt.close(f)


f=fig((13.5,14),'Tunnel floor plan','North up   /   Grid in metres   /   Depth measured from the landing shelf')
a=f.add_axes([.075,.064,.61,.788])
top(a)
a.set_xlabel('WEST     ←     X    /    m     →     EAST',labelpad=9,color=fog)
a.set_ylabel('SOUTH     ←     Z    /    m     →     NORTH',labelpad=8,color=fog)
for item in [
    ('west_lip','SW entry',(-1620,1330)),('east_lip','SE entry',(1610,1340)),
    ('west_cut_lip','NW entry',(-1640,-1440)),('east_cut_lip','NE entry',(1640,-1430)),
    ('divide','First fork',(0,-1010)),('shelf','Bypass',(-1110,-1230)),
    ('basin','Basin',(-393,-2130)),('reach','Narrows',(-1520,-2580)),
    ('confluence','Long turn',(-122,-2810)),('split','Split',(587,-3480)),
    ('nursery','Nursery',(1585,-2175)),('septum','Last fork',(-1540,-628)),
    ('core','Core access',(0,950))]:
    label(a,*item)
a.text(0,-32,'SPIRE',ha='center',color=white,weight='bold',size=10,zorder=7)
a.scatter([0],[1510],marker='^',s=70,color=white)
a.text(0,1710,'Landing shelf',ha='center',color=white,size=10)
def note(y,s,size=11,c=fog,bold=False):
    f.text(.723,y,s,fontsize=size,color=c,weight='bold' if bold else 'normal',va='top',linespacing=1.45)
note(.84,'DEPTH BELOW RIM',12,white,True)
for i,title in enumerate(levels):
    note(.799-.071*i,title,12,palette[i],True)
    note(.777-.071*i,f'{cuts[i]:,} – {cuts[i+1]:,} m')
note(.356,'◆   13 living gates',12,gate,True)
note(.316,'The shaded areas trace the\nvoxel floors. Bright lines follow\nthe BETA travel routes.')
note(.227,'The dashed circle marks the\nsolid spire above the core.\nCrossings at different depths\ncan overlap in this view.')
note(.112,'15.2 – 15.8 km',19,white,True)
note(.078,'Shortest routes to the core')
save(f,'floor_plan')

f=fig((16,13),'Depth sections','Godot Y converted to metres below the landing shelf. Each view projects all branches onto one plane.')
for j,(h,title) in enumerate([(2,'NORTH  →  SOUTH     /     Z IN METRES'),(0,'WEST  →  EAST     /     X IN METRES')]):
    a=f.add_axes([.086,.497-.404*j,.859,.335])
    frame(a,True)
    a.set_aspect('auto')
    a.set_title(title,color=fog,loc='left',fontsize=11,pad=10)
    a.set_ylabel('DEPTH   /   m',color=fog,labelpad=11)
    a.set_xlim((-3670,2080) if h==2 else (-2110,2110))
    a.set_ylim(2140,-90)
    a.set_yticks(np.arange(0,2050,250))
    for i in range(6):
        good=(depth>=cuts[i])&(depth<cuts[i+1])
        axis=(z0+(z[good]+.5)*step) if h==2 else (x0+(x[good]+.5)*step)
        a.scatter(axis,depth[good],s=.45,alpha=.14,c=palette[i],linewidths=0,zorder=1)
    lines(a,h,1)
    marks=[('basin','Processing basin',(-2320,760)),('reach','Narrows',(-3000,370)),
           ('confluence','Long turn',(-3290,1210)),('nursery','Nursery',(-2300,1520)),
           ('septum','Last fork',(-650,1250)),('core','Core   ·   2,028 m',(1050,1780)),
           ('divide','First fork',(-440,676)),('east_lip','South entries',(1390,434)),('west_cut_lip','North entries',(-1770,86))] if h==2 else [
           ('west_cut_lip','NW',(-1860,444)),('east_cut_lip','NE',(1880,444)),
           ('west_lip','SW',(-1115,670)),('east_lip','SE',(1130,680)),
           ('basin','Basin',(330,665)),('nursery','Nursery',(1550,1380)),
           ('septum','Last fork',(-1630,1620)),('core','Core',(0,1770)),
           ('confluence','Long turn',(-312,1120))]
    for key,name,pos in marks:
        label(a,key,name,pos,h,1)
f.text(.087,.036,'◆  Sealer      •      Lines trace the travelled floor. A projected crossing does not imply a junction.',color=fog,fontsize=12)
save(f,'depth_sections')

f=fig((16,15),'Level plans','Each panel isolates a depth band. Muted routes sit above or below the selected floors. All panels use the same scale.')
for i in range(6):
    a=f.add_axes([.038+.322*(i%3),.469-.415*(i//3),.282,.356])
    top(a,i)
    a.set_xticks([])
    a.set_yticks([])
    a.set_title(f'{i+1:02d}   {levels[i]}\n{cuts[i]:,} – {cuts[i+1]:,} m',color=palette[i],fontsize=12,loc='left',pad=9,weight='bold')
f.text(.05,.025,'★   Solo start         /         ◆   Living gate         /         Dashed circle   ·   spire footprint         /         North up',color=fog,fontsize=12)
save(f,'level_plans')

# Topmost floor, retaining the buried drifts on the underground sheets only.
f=fig((13,13),'Surface approaches','Only the four cyan cuts connect to the core. The red mouths are shallow BETA emergence burrows.')
a=f.add_axes([.087,.103,.826,.743])
frame(a,True)
a.set_xlim(-1920,1920)
a.set_ylim(1920,-1920)
a.set_xticks(np.arange(-1500,1600,500))
a.set_yticks(np.arange(-1500,1600,500))
heights=np.full(nx*nz,-3000.,dtype='f')
np.maximum.at(heights,np.repeat(np.arange(nx*nz),np.diff(ix)),fy)
heights=heights.reshape(nx,nz).T
surface=ndimage.gaussian_filter(np.clip(heights,0,600),1.05)
dz,dx=np.gradient(surface,step)
light=(.73*dx+.56-.4*dz)/np.sqrt(1.+dx**2+dz**2)
ramp=colors.LinearSegmentedColormap.from_list('quarry',['#49372f','#886543','#c59e6e','#aa8681','#676986','#bac9fb'])
rgb=ramp(np.interp(surface,[0,35,59,111,146,530],[0,.22,.42,.6,.81,1]))[:,:,:3]
rgb*=np.clip(.64+.63*light,.33,1.24)[:,:,None]
rgb[heights<-500]=colors.to_rgb(panel)
a.imshow(np.clip(rgb,0,1),extent=(x0,x0+nx*step,z0,z0+nz*step),origin='lower',zorder=1)
a.grid(color=white,alpha=.13)
a.set_axisbelow(False)
a.text(0,80,'SOLID SPIRE',weight='bold',color=white,ha='center',bbox=dict(fc=background,ec='none',pad=5))
for g in data['surface_burrows']:
    a.scatter(g['p'][0],g['p'][2],marker='v',s=110,color=gate,edgecolors=background,zorder=5)
for key,title in [('west_mouth','SW'),('west_cut','NW'),('east_cut','NE'),('vox_start','SE')]:
    pt=wp[key]
    a.scatter(pt['x'],pt['z'],s=116,color=palette[2],edgecolors=background,zorder=5)
    a.text(pt['x']+(205 if title=='SE' else 0),pt['z']+126,title+'  ENTRY',weight='bold',color=white,ha='center',bbox=dict(fc=background,ec='none',pad=4))
a.scatter(0,1510,marker='^',s=126,color=white,edgecolors=background,zorder=5)
a.text(0,1640,'FULL START',weight='bold',color=white,ha='center',bbox=dict(fc=background,ec='none',pad=4))
a.text(-1790,-1720,'N ↑',weight='bold',color=white,size=15)
a.plot([-1770,-1270],[1830,1830],lw=3,color=white)
a.text(-1520,1780,'500 m',color=white,ha='center',fontsize=11)
f.text(.135,.041,'●  Tunnel entry',color=palette[2],fontsize=13,weight='bold')
f.text(.377,.041,'▼  BETA burrow',color=gate,fontsize=13,weight='bold')
f.text(.635,.041,'▲  Landing shelf',color=white,fontsize=13,weight='bold')
save(f,'surface_plan')
