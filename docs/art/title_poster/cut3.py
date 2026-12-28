import cv2, numpy as np
def cut(sheet, idx, name):
    s=cv2.imread(sheet).astype(np.float32); B,G,R=s[...,0],s[...,1],s[...,2]
    k=np.minimum(R,B)-G; a=1-np.clip((k-40)/90,0,1)
    a=cv2.morphologyEx((a*255).astype(np.uint8),cv2.MORPH_OPEN,np.ones((3,3),np.uint8)).astype(np.float32)/255
    sp=np.clip(k,0,None)*(1-a*0.5); s[...,0]-=sp*0.9; s[...,2]-=sp*0.9; s=s.clip(0,255)
    prof=(a>0.5).sum(axis=0).astype(np.float32); W=s.shape[1]
    splits=[0]+[int(np.argmin(prof[int(W*i/5)-60:int(W*i/5)+60])+int(W*i/5)-60) for i in range(1,5)]+[W]
    x0,x1=splits[idx],splits[idx+1]
    al=a[:,x0:x1].copy(); im=s[:,x0:x1]
    nl,lab,st,_=cv2.connectedComponentsWithStats((al>0.5).astype(np.uint8))
    big=1+np.argmax(st[1:,cv2.CC_STAT_AREA]); al*=cv2.dilate((lab==big).astype(np.uint8),np.ones((5,5),np.uint8))
    ys,xs=np.nonzero(al>0.05)
    out=np.dstack([im[ys.min():ys.max()+1,xs.min():xs.max()+1],al[ys.min():ys.max()+1,xs.min():xs.max()+1]*255]).astype(np.uint8)
    cv2.imwrite(f'head_{name}.png',out); print(name,splits,out.shape)
for i,n in enumerate(['kurenai','tsukikage','kagari','ace','yashiro']):
    cut('heads3_2.png' if n=='ace' else 'heads3_1.png', i, n)
