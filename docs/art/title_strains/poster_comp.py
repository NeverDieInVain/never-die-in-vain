import cv2, numpy as np
v=cv2.imread('v7.png').astype(np.float32); H,W=v.shape[:2]
p=cv2.imread('poster2.png').astype(np.float32)
crop=p[0:640,460:1320]
th=480; tw=int(crop.shape[1]*th/crop.shape[0]); crop=cv2.resize(crop,(tw,th),interpolation=cv2.INTER_AREA)
x0=585; y0=0
# match the montage's overall tone to our sky where it lands
dst=v[y0:y0+th,x0:x0+tw]
for c in range(3):
    crop[...,c]=(crop[...,c]-crop[...,c].mean())*(dst[...,c].std()/crop[...,c].std())**0.35+dst[...,c].mean()*0.35+crop[...,c].mean()*0.65
a=np.ones((th,tw),np.float32)
fx=np.minimum(np.arange(tw)/70,(tw-1-np.arange(tw))/70).clip(0,1)
fy=((th-1-np.arange(th))/150).clip(0,1)
a=a*fx[None,:]*fy[:,None]; a=a**1.3
a=cv2.GaussianBlur(a,(0,0),6)[...,None]
out=v.copy(); out[y0:y0+th,x0:x0+tw]=dst*(1-a)+crop*a
# put the original title back on top (with its shadow)
o=v; box=(slice(170,255),slice(470,1200))
t=o[box]; lum=t.mean(axis=2); hsv=cv2.cvtColor(t.clip(0,255).astype(np.uint8),cv2.COLOR_BGR2HSV); red=((hsv[...,0]<8)|(hsv[...,0]>170))&(hsv[...,1]>120)&(hsv[...,2]>70)&(t[...,2]>t[...,1]*2.2); xs=np.arange(t.shape[1])+470; red&=((xs>=745)&(xs<=880))[None,:]
m=(((lum>140)&(hsv[...,1]<70))|red).astype(np.float32)
m=cv2.morphologyEx(m,cv2.MORPH_CLOSE,np.ones((5,5),np.uint8)); m=cv2.dilate(m,np.ones((3,3),np.uint8)); m=cv2.GaussianBlur(m,(0,0),0.8)
sh=cv2.GaussianBlur(m,(0,0),5)*0.75
reg=out[box]; reg=reg*(1-sh[...,None]); reg=reg*(1-m[...,None])+t*m[...,None]; out[box]=reg
cv2.imwrite('v8_poster.png',out.clip(0,255).astype(np.uint8))

cv2.imwrite('title_zoom.png',out[160:265,460:1210].clip(0,255).astype(np.uint8))
