import cv2, numpy as np
v=cv2.imread('v7.png'); H,W=v.shape[:2]
# --- lift the title (text + its shadow) off v7 as an RGBA sprite
bx0,by0,bx1,by1=470,170,1200,255
t=v[by0:by1,bx0:bx1].astype(np.float32); lum=t.mean(axis=2)
hsv=cv2.cvtColor(t.astype(np.uint8),cv2.COLOR_BGR2HSV)
xs=np.arange(t.shape[1])+bx0
red=((hsv[...,0]<8)|(hsv[...,0]>170))&(hsv[...,1]>120)&(hsv[...,2]>70)&(t[...,2]>t[...,1]*2.2)&((xs>=745)&(xs<=880))[None,:]
m=(((lum>140)&(hsv[...,1]<70))|red).astype(np.float32)
m=cv2.morphologyEx(m,cv2.MORPH_CLOSE,np.ones((5,5),np.uint8)); m=cv2.dilate(m,np.ones((3,3),np.uint8))
m=cv2.GaussianBlur(m,(0,0),0.8)
title=np.dstack([t,m*255]).astype(np.float32)
# --- clear it from the sky
hole=cv2.dilate((m>0.05).astype(np.uint8)*255,np.ones((9,9),np.uint8))
full=np.zeros((H,W),np.uint8); full[by0:by1,bx0:bx1]=hole
clean=cv2.inpaint(v,full,9,cv2.INPAINT_TELEA)
cv2.imwrite('v7_notitle.png',clean); np.save('title_rgba.npy',title)
cv2.imwrite('notitle_crop.png',clean[120:300,420:1250])
