import cv2, numpy as np
o=cv2.imread('v6.png').astype(np.float32); H,W=o.shape[:2]
r=cv2.imread('rm_b_aligned.png').astype(np.float32)
m=np.zeros((H,W),np.float32); cv2.rectangle(m,(650,255),(1400,505),1,-1); cv2.rectangle(m,(460,160),(1210,255),0,-1)
m=cv2.GaussianBlur(m,(0,0),10)[...,None]
img=o*(1-m)+r*m
def tsf(x,y,h,az,flip,lean):
    a=cv2.imread(f'alpha/k89full_sil_{az:03d}.png',-1)[...,3]
    ys,xs=np.nonzero(a>8); a=a[ys.min():ys.max()+1,xs.min():xs.max()+1]
    if flip: a=a[:,::-1]
    pad=a.shape[0]; a=cv2.copyMakeBorder(a,pad//4,pad//4,pad//2,pad//2,cv2.BORDER_CONSTANT,0)
    c=(a.shape[1]/2,a.shape[0]/2); R=cv2.getRotationMatrix2D(c,lean,1); a=cv2.warpAffine(a,R,(a.shape[1],a.shape[0]))
    s=h/(pad); a=cv2.resize(a,(max(2,int(a.shape[1]*s)),max(2,int(a.shape[0]*s))),interpolation=cv2.INTER_AREA).astype(np.float32)/255
    hh,ww=a.shape; x0,y0=int(x-ww/2),int(y-hh/2)
    reg=img[y0:y0+hh,x0:x0+ww]; bg=reg.mean(axis=(0,1))
    col=np.array([30,22,26],np.float32)*0.7+bg*0.3
    al=a[...,None]*0.92
    img[y0:y0+hh,x0:x0+ww]=reg*(1-al)+col*al
    # jump-pack exhaust behind the back, low and trailing
    gx=int(x+(h*0.28 if not flip else -h*0.28)); gy=int(y+h*0.18)
    g=np.zeros((H,W),np.float32); cv2.circle(g,(gx,gy),max(2,int(h*0.11)),1,-1)
    tx=gx+(int(h*0.5) if not flip else -int(h*0.5)); cv2.line(g,(gx,gy),(tx,gy+int(h*0.2)),0.7,max(1,int(h*0.07)),cv2.LINE_AA)
    g=cv2.GaussianBlur(g,(0,0),max(0.8,h*0.04))[...,None]
    img[:]=img*(1-g)+np.array([90,190,255],np.float32)*g
# a loose four-ship flight, far off, heading left (toward the defenders) - flip=True faces left
for x,y,h,az,f,lean in [(1215,318,30,30,True,-32),(1258,334,26,30,True,-30),(1182,344,23,30,True,-34),(1296,354,20,30,True,-28),
                        (878,374,16,330,False,30),(904,386,14,330,False,28)]:
    tsf(x,y,h,az,f,lean)
cv2.imwrite('v7.png',img.clip(0,255).astype(np.uint8))
cv2.imwrite('v7_zoom.png',cv2.resize(img[280:420,820:1340].clip(0,255).astype(np.uint8),None,fx=2,fy=2))
