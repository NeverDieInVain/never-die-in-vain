import cv2, numpy as np, random
random.seed(7)
o=cv2.imread('orig.png').astype(np.float32); H,W=o.shape[:2]
plate=cv2.imread('clean_b_aligned.png').astype(np.float32)
e6=cv2.imread('edit6_comp.png').astype(np.float32)
m=cv2.imread('mask.png',0).astype(np.float32)[...,None]/255
img=o*(1-m)+plate*m
# 4th TSF from variant 6
pm=np.zeros((H,W),np.float32); cv2.ellipse(pm,(1281,382),(26,30),0,0,360,1,-1); pm=cv2.GaussianBlur(pm,(0,0),4)[...,None]
img=img*(1-pm)+e6*pm
HOR=425
def wall_y(x): return 530+(x-640)*(700-530)/(1672-640)
def ppm(y): return 0.034*(y-HOR+6)
HEIGHT={'tank_v3':4.3,'destroyer_v3':20.2,'grappler_v3':15.9,'laser_v3':9.5,'fort_v1':66.1}
cache={}
def sprite(n,az):
    k=(n,az)
    if k not in cache:
        a=cv2.imread(f'alpha/{n}_sil_{az:03d}.png',-1)[...,3]
        ys,xs=np.nonzero(a>8); cache[k]=a[ys.min():ys.max()+1,xs.min():xs.max()+1]
    return cache[k]
SUN=np.array([1105,425])
def place(n,az,x,yfoot,flip=False,hpx=None):
    a=sprite(n,az)
    if flip: a=a[:,::-1]
    h=hpx or HEIGHT[n]*ppm(yfoot)
    s=h/a.shape[0]; w=max(2,int(a.shape[1]*s)); h=max(2,int(h))
    a=cv2.resize(a,(w,h),interpolation=cv2.INTER_AREA).astype(np.float32)/255
    x0=int(x-w/2); y0=int(yfoot-h)
    x1,y1=x0+w,y0+h
    cx0,cy0,cx1,cy1=max(x0,0),max(y0,0),min(x1,W),min(y1,H)
    if cx1<=cx0 or cy1<=cy0: return
    al=a[cy0-y0:cy1-y0, cx0-x0:cx1-x0]
    reg=img[cy0:cy1,cx0:cx1]
    # depth haze: far = lighter, toward local haze colour
    t=np.clip((yfoot-HOR)/220,0,1)
    haze=plate[min(int(yfoot)+3,H-1)-6:min(int(yfoot)+3,H-1), cx0:cx1].mean(axis=(0,1))
    dark=np.array([22,16,20],np.float32)
    col=dark*(0.35+0.65*t)+haze*(1-t)*0.65
    # rim light from the sun side
    d=SUN-np.array([x,yfoot-h/2]); d=d/ (np.linalg.norm(d)+1e-6)
    sh=np.float32([[1,0,-d[0]*1.6],[0,1,-d[1]*1.6+1.2]])
    shifted=cv2.warpAffine(al,sh,(al.shape[1],al.shape[0]))
    rim=np.clip(al-shifted,0,1)[...,None]*(0.55*(1-0.5*t))
    al3=al[...,None]
    out=reg*(1-al3)+col*al3
    out=out*(1-rim)+np.array([70,140,255],np.float32)*rim
    img[cy0:cy1,cx0:cx1]=out
items=[]
# fort, head left, where the old one stood
items.append(('fort_v1',90,1490,440,False,380))
# laser-class groups far out (these fire on the TSFs)
lasers=[]
for gx,gy in [(905,478),(1050,470),(1200,474),(1335,480),(770,492)]:
    for i in range(5):
        x=gx+random.uniform(-22,22); y=gy+random.uniform(-4,5)
        items.append(('laser_v3',random.choice([0,30,330]),x,y,random.random()<.5,None)); lasers.append((x,y))
# destroyers mid-field
for x,y,az,f in [(1235,545,30,False),(1450,585,330,True),(1010,505,30,False),(1590,520,330,True)]:
    items.append(('destroyer_v3',az,x,y,f,None))
# grapplers
for x,y,az,f in [(860,500,30,False),(1340,500,60,True),(760,515,330,False)]:
    items.append(('grappler_v3',az,x,y,f,None))
# tank swarm
n=0
while n<260:
    x=random.uniform(660,1672); y=HOR+8+random.random()**1.5*(wall_y(x)-HOR-16)
    if y>wall_y(x)-8: continue
    items.append(('tank_v3',random.choice([0,30,330,0,60,300]),x,y,random.random()<.5,None)); n+=1
items.sort(key=lambda t:t[3])
# laser beams to the TSFs (behind the creatures' bodies is fine)
beams=[((910,462),(995,302)),((1195,458),(1104,394)),((1338,464),(1281,386)),((898,463),(938,390)),((1052,454),(1160,240)),((775,478),(700,330))]
for it in items: place(*it)
glow=np.zeros((H,W),np.float32); core=np.zeros((H,W),np.float32)
for (a,b) in beams:
    cv2.line(glow,a,b,1,5,cv2.LINE_AA); cv2.line(core,a,b,1,1,cv2.LINE_AA)
glow=cv2.GaussianBlur(glow,(0,0),3)[...,None]*0.7; core=core[...,None]
img=img*(1-glow)+np.array([40,90,255],np.float32)*glow
img=img*(1-core)+np.array([200,230,255],np.float32)*core
cv2.imwrite('blockout.png',img.clip(0,255).astype(np.uint8))
