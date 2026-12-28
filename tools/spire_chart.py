"""Draw the pilot's route card straight from the baked BETA routes."""
from pathlib import Path
import json, math

ROOT = Path(__file__).resolve().parents[1]
data = json.loads((ROOT/'data/zones/hive_spire_layout.json').read_bytes())
graph = data['graph']
svg=['<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1440 896" width="1440" height="896">',
     '<rect width="1440" height="896" fill="#091319"/>',
     '<g font-family="Consolas, monospace" fill="#dcebea">']
emit=svg.append
amber,ice,white,grey='#ffb360','#5ee7ef','#e9f5f2','#90adb5'


def label(x,y,s,size=17,colour=white,align='start'):
    emit(f'<text x="{x}" y="{y}" font-size="{size}" text-anchor="{align}" fill="{colour}">{s}</text>')


def ring(x,y,r,ink,fill='none'):
    emit(f'<circle cx="{x}" cy="{y}" r="{r}" fill="{fill}" stroke="{ink}" stroke-width="2"/>')


label(46,60,"BLACK MARROW   /   CODEX HIVE SPIRE",32)
label(1392,55,"ROUTE CARD   /   NORTH UP    ↑",17,grey,"end")
for i,(title,desc) in enumerate([
        ("01   PERIMETER","Four cuts, 1.9 km from the centre."),
        ("02   NARROWS","The outer loop bypasses the basin."),
        ("03   NURSERY","Both final arms enter the core.")]):
    x=40+460*i
    emit(f'<rect x="{x}" y="94" width="440" height="684" rx="6" fill="#101f27" stroke="#314954"/>')
    label(x+18,134,title,22,[amber,white,ice][i])
    label(x+18,164,desc,15,grey)
    for j in range(1,11):
        emit(f'<path d="M{x+22+j*36} 190v552" stroke="#19313b"/>')
    for j in range(15):
        emit(f'<path d="M{x+22} {202+j*38}h396" stroke="#19313b"/>')


def project(i,p):
    x,y,z = p
    return [(260+x*.098,460+z*.098),(720+(x+140)*.132,472+(z+1970)*.157),
            (1180+(x-95)*.14,467+(z+1270)*.135)][i]


for radius in (800,1300,1850):
    ring(260,460,radius*.098,'#34464d')
ring(260,460,26,'#7779a0','#292e46')
label(260,465,'SOLID',12,'#c2c3ed','middle')
for edge in graph['edges']:
    mean = sum(p[1] for p in edge['pts'])/len(edge['pts'])
    i=0 if mean>-205 else 1 if mean>-904 else 2
    ink=[amber,white,ice][i]
    pts=' '.join('%.1f,%.1f'%project(i,p) for p in edge['pts'])
    emit(f'<polyline points="{pts}" stroke="{ink}" stroke-width="4.4" fill="none" stroke-linecap="round" stroke-linejoin="round"/>')
for cap in data['caps']:
    p=cap['p']
    i=0 if p[1]>-160 else 1 if p[1]>-906 else 2
    x,y=project(i,p)
    emit(f'<rect x="{x-4.5}" y="{y-4.5}" width="9" height="9" transform="rotate(45 {x} {y})" fill="#ff6957" stroke="#101f27"/>')


def mark(i,name,desc,dx,dy):
    p=graph['verts'][graph['names'][name]]['p']
    x,y=project(i,p)
    ring(x,y,6,white,'#0b2025')
    label(x+dx,y+dy,desc,16,white,'middle')


for side in ['west','east']:
    mark(0,side+'_lip',side.upper(),0,28)
    mark(0,side+'_cut_lip',side.upper()+' CUT',18 if side=='west' else -18,-17)
mark(0,'divide','TO 02',0,-22)
mark(1,'divide','FROM 01',0,30)
mark(1,'basin','BASIN',72,5)
mark(1,'confluence','TO 03',0,-20)
mark(2,'confluence','FROM 02',0,-21)
mark(2,'nursery','PODS',-58,6)
mark(2,'septum','FORK',46,2)
x,y=project(2,data["superior"]["p"])
ring(x,y,31,'#59b1cb','#163c4e')
label(x,y+5,'CORE',15,white,'middle')
label(46,839,"◇",26,'#ff6957')
label(78,838,"SHOOT THE SEALERS",18)
wp=json.loads((ROOT/'data/zones/hive_spire_points.json').read_bytes())["waypoints"]
descent = (wp["spire_rim"]["y"]-wp["vox_core"]["y"])/1000.
label(1393,838,f"ELEVATION   /   RIM TO CORE     −{descent:.2f} km",17,grey,'end')
emit('</g></svg>')
(ROOT/'docs/maps/hive_spire_routes.svg').write_text('\n'.join(svg),encoding='utf8')
