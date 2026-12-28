import cv2, numpy as np
s=cv2.imread('heads2.png').astype(np.float32); B,G,R=s[...,0],s[...,1],s[...,2]
k=np.minimum(R,B)-G   # magenta-ness
a=1-np.clip((k-40)/90,0,1)
a=cv2.morphologyEx((a*255).astype(np.uint8),cv2.MORPH_OPEN,np.ones((3,3),np.uint8)).astype(np.float32)/255
# despill: pull R and B down toward G where pixels are magenta-tinted
sp=np.clip(k,0,None)*(1-a*0.5)
s2=s.copy(); s2[...,0]-=sp*0.9; s2[...,2]-=sp*0.9; s2=s2.clip(0,255)
names=['kurenai','tsukikage','kagari','ace','yashiro']; bounds=[0,331,624,920,1220,1536]
for i,n in enumerate(names):
    al=a[:,bounds[i]:bounds[i+1]].copy(); im=s2[:,bounds[i]:bounds[i+1]]
    nl,lab,st,_=cv2.connectedComponentsWithStats((al>0.5).astype(np.uint8))
    big=1+np.argmax(st[1:,cv2.CC_STAT_AREA]); keep=cv2.dilate((lab==big).astype(np.uint8),np.ones((5,5),np.uint8))
    al*=keep; ys,xs=np.nonzero(al>0.05)
    y0,y1,x0,x1=ys.min(),ys.max()+1,xs.min(),xs.max()+1
    out=np.dstack([im[y0:y1,x0:x1],al[y0:y1,x0:x1]*255]).astype(np.uint8)
    cv2.imwrite(f'head_{n}.png',out); print(n,out.shape)
