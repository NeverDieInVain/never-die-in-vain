import cv2, numpy as np
exec(open('layouts2.py').read().split('def B2')[0])
exec('def mark'+open('layouts2.py').read().split('def mark')[1].split('for k,f')[0])
s=cv2.imread('group1.png').astype(np.float32); B_,G_,R_=s[...,0],s[...,1],s[...,2]
k_=np.minimum(R_,B_)-G_; a=1-np.clip((k_-40)/90,0,1)
a=cv2.morphologyEx((a*255).astype(np.uint8),cv2.MORPH_OPEN,np.ones((3,3),np.uint8)).astype(np.float32)/255
sp=np.clip(k_,0,None)*(1-a*0.5); s[...,0]-=sp*0.9; s[...,2]-=sp*0.9; s=s.clip(0,255)
ys,xs=np.nonzero(a>0.05); g=np.dstack([s,a*255])[ys.min():ys.max()+1,xs.min():xs.max()+1]
cv2.imwrite('head_group.png',g.astype(np.uint8)); print('group',g.shape)
heads['group']=g
for name,h,cx,bot in [('G1',430,815,H-45),('G2',400,815,H-35)]:
    img=base.copy(); smoke(img,470,1400,620); smoke(img,560,1110,800,0.9)
    put(img,prep('group',h,fade=0.20),cx,bot)
    img=img.clip(0,255).astype(np.uint8); cv2.imwrite(f'layout_{name}.png',img); cv2.imwrite(f'layout_{name}_menu.png',mark(img))
