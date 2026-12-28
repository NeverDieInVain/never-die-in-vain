import cv2, numpy as np
exec(open('layouts2.py').read().split('def B2')[0])
exec('def mark'+open('layouts2.py').read().split('def mark')[1].split('for k,f')[0])
# B3's sizes (K=420, Kurenai +5%), B2's spread and heights so every face shows
img=base.copy(); smoke(img,470,1400,620); smoke(img,560,1110,800,0.9)
K=420
for n,cx,h,b in [('tsukikage',650,K*.92,H-10),('kagari',1045,K*.92,H-10),('kurenai',840,K*1.05,H+45),('yashiro',1200,K*.85,H+125),('ace',675,K*.78,H+75)]:
    put(img,prep(n,h),cx,b)
img=img.clip(0,255).astype(np.uint8)
cv2.imwrite('layout_B4.png',img); cv2.imwrite('layout_B4_menu.png',mark(img))
