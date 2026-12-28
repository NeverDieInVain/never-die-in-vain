import cv2, numpy as np
v=cv2.imread('v7_notitle.png').astype(np.float32); H,W=v.shape[:2]
p=cv2.imread('poster2.png').astype(np.float32); crop0=p[0:640,460:1320]
title=np.load('title_rgba.npy')
k=941/720; MX=int(min(W*0.665,W-(380+36)*k)); MY=int(H*0.40)
def heads(img,cx,th,fade):
    tw=int(crop0.shape[1]*th/crop0.shape[0]); c=cv2.resize(crop0,(tw,th),interpolation=cv2.INTER_AREA)
    x0=int(cx-tw/2); dst=img[0:th,x0:x0+tw]
    for ch in range(3):
        c[...,ch]=(c[...,ch]-c[...,ch].mean())*(dst[...,ch].std()/c[...,ch].std())**0.15+dst[...,ch].mean()*0.15+c[...,ch].mean()*0.85
    fx=np.minimum(np.arange(tw)/70,(tw-1-np.arange(tw))/70).clip(0,1)
    fy=((th-1-np.arange(th))/fade).clip(0,1)
    a=(fx[None,:]*fy[:,None])**1.3; a=cv2.GaussianBlur(a,(0,0),6)[...,None]
    img[0:th,x0:x0+tw]=dst*(1-a)+c*a
def put_title(img,cx,cy,s):
    t=cv2.resize(title,None,fx=s,fy=s,interpolation=cv2.INTER_AREA); h,w=t.shape[:2]
    x0,y0=int(cx-w/2),int(cy-h/2); m=t[...,3:]/255
    sh=cv2.GaussianBlur(m[...,0],(0,0),5*s)[...,None]*0.8
    r=img[y0:y0+h,x0:x0+w]; r=r*(1-sh); r=r*(1-m)+t[...,:3]*m; img[y0:y0+h,x0:x0+w]=r
    return (x0,y0,x0+w,y0+h)
def mark(img):
    m=img.copy()
    cv2.rectangle(m,(MX,MY),(MX+int(380*k),MY+int(4*58*k)),(255,255,255),2)
    for i,tx in enumerate(['SINGLE PLAYER','MULTIPLAYER','SETTINGS','QUIT']):
        cv2.putText(m,tx,(MX+16,MY+44+i*int(58*k)),cv2.FONT_HERSHEY_SIMPLEX,1.0,(255,255,255),2,cv2.LINE_AA)
    return m
V={
 # T1: smaller heads high in the sky, title under their chins
 'T1':dict(cx=905,th=330,fade=110,tcx=905,tcy=318,ts=0.86),
 # T2: medium heads, title just below
 'T2':dict(cx=905,th=380,fade=125,tcx=905,tcy=338,ts=0.82),
 # T3: big heads reaching down to the horizon, title lowest (ends above the menu's first button)
 'T3':dict(cx=910,th=430,fade=140,tcx=900,tcy=350,ts=0.78),
}
out={}
for n,c in V.items():
    img=v.copy(); heads(img,c['cx'],c['th'],c['fade']); box=put_title(img,c['tcx'],c['tcy'],c['ts'])
    img=img.clip(0,255).astype(np.uint8); cv2.imwrite(f'sky_{n}.png',img); cv2.imwrite(f'sky_{n}_menu.png',mark(img)); print(n,'title box',box,'menu top-left',(MX,MY))
sheet=np.vstack([cv2.resize(cv2.imread(f'sky_{n}_menu.png'),(1000,563)) for n in V])
for i,n in enumerate(V): cv2.putText(sheet,n,(14,44+i*563),cv2.FONT_HERSHEY_SIMPLEX,1.4,(255,255,255),3,cv2.LINE_AA)
cv2.imwrite('sky_sheet.png',sheet)
