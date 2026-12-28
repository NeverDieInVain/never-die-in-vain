import cv2, numpy as np
base=cv2.imread('v7.png').astype(np.float32); H,W=base.shape[:2]
heads={n:cv2.imread(f'head_{n}.png',-1).astype(np.float32) for n in ['kurenai','tsukikage','kagari','ace','yashiro']}
def prep(n,h,flip=False,fade=0.38):
    im=heads[n]
    if flip: im=im[:,::-1]
    s=h/im.shape[0]; im=cv2.resize(im,(int(im.shape[1]*s),int(h)),interpolation=cv2.INTER_AREA)
    hh,ww=im.shape[:2]
    yy=np.linspace(0,1,hh)[:,None]; xx=np.linspace(-1,1,ww)[None,:]
    v=np.clip((1-yy)/fade,0,1)                    # melt the bottom away
    side=np.clip((1-np.abs(xx))/0.18,0,1)        # soften the straight shoulder edges
    v=v*np.maximum(side,np.clip((0.55-yy)/0.25,0,1))  # but keep hair silhouettes at the top crisp
    im[...,3]*=v
    return im
def put(img,im,cx,bottom,op=1.0):
    hh,ww=im.shape[:2]; x0=int(cx-ww/2); y0=int(bottom-hh)
    sx0,sy0=max(0,-x0),max(0,-y0); x0c,y0c=max(x0,0),max(y0,0)
    x1c,y1c=min(x0+ww,W),min(y0+hh,H)
    src=im[sy0:sy0+(y1c-y0c),sx0:sx0+(x1c-x0c)]
    al=src[...,3:]/255*op
    img[y0c:y1c,x0c:x1c]=img[y0c:y1c,x0c:x1c]*(1-al)+src[...,:3]*al
def smoke(img,x0,x1,top,strength=0.75):
    # a dark smoky gradient under the heads so they sink into the battle haze
    g=np.zeros((H,W),np.float32)
    yy=np.clip((np.arange(H)-top)/(H-top),0,1)[:,None]
    xx=np.arange(W)[None,:]; c=(x0+x1)/2; hw=(x1-x0)/2
    g=yy**1.4*np.clip(1-np.abs(xx-c)/hw,0,1)**0.6*strength
    img*=1-g[...,None]*0.85
    img+=g[...,None]*np.array([10,12,30],np.float32)
L={}
# A: one row across the bottom middle, Kurenai centred and tallest
def A():
    img=base.copy(); smoke(img,450,1500,600)
    for n,cx,h,f in [('tsukikage',760,330,False),('yashiro',1310,330,False),('kagari',1150,350,False),('ace',915,320,False),('kurenai',1030,390,False)]:
        put(img,prep(n,h,f),cx,H+40)
    return img
# B: pyramid - Kurenai big in the middle, two behind her shoulders, Ace and Yashiro in front at the outsides
def B():
    img=base.copy(); smoke(img,420,1560,560)
    for n,cx,h,b in [('tsukikage',830,380,H-20),('kagari',1240,380,H-20),('kurenai',1035,470,H+40),('ace',700,300,H+30),('yashiro',1380,310,H+30)]:
        put(img,prep(n,h),cx,b)
    return img
# C: a small tight cluster low in the middle, leaving most of the battle visible
def C():
    img=base.copy(); smoke(img,620,1340,700,0.6)
    for n,cx,h in [('tsukikage',850,250),('kagari',1130,255),('kurenai',985,290),('ace',880,220),('yashiro',1090,225)]:
        put(img,prep(n,h,fade=0.45),cx,H+25)
    return img
# D: two tiers - the wing (Tsukikage, Kagari) large at the back, Ace / Kurenai / Yashiro in front
def D():
    img=base.copy(); smoke(img,440,1540,580)
    for n,cx,h,b,op in [('tsukikage',870,430,H-60,0.85),('kagari',1210,430,H-60,0.85),('ace',780,290,H+30,1),('yashiro',1300,300,H+30,1),('kurenai',1040,360,H+40,1)]:
        put(img,prep(n,h),cx,b,op)
    return img
# E: big and ghostly - large heads half-transparent over the battle, like an old war-film poster
def E():
    img=base.copy(); smoke(img,400,1600,620,0.5)
    for n,cx,h in [('tsukikage',760,480),('yashiro',1360,470),('kagari',1190,500),('ace',890,420),('kurenai',1040,560)]:
        put(img,prep(n,h,fade=0.5),cx,H+80,0.72)
    return img
for k,f in zip('ABCDE',[A,B,C,D,E]):
    img=f(); cv2.imwrite(f'layout_{k}.png',img.clip(0,255).astype(np.uint8))
sheet=np.vstack([np.hstack([cv2.resize(cv2.imread(f'layout_{a}.png'),(836,470)),cv2.resize(cv2.imread(f'layout_{b}.png'),(836,470))]) for a,b in [('A','B'),('C','D')]]+[np.hstack([cv2.resize(cv2.imread('layout_E.png'),(836,470)),np.zeros((470,836,3),np.uint8)])])
for (k,(x,y)) in zip('ABCDE',[(0,0),(836,0),(0,470),(836,470),(0,940)]):
    cv2.putText(sheet,k,(x+14,y+44),cv2.FONT_HERSHEY_SIMPLEX,1.4,(255,255,255),3,cv2.LINE_AA)
cv2.imwrite('layouts_sheet.png',sheet)
