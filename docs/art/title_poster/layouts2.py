import cv2, numpy as np
exec(open('layouts.py').read().split('L={}')[0])
def B2():
    # GPT's hierarchy: Kurenai lead, Tsukikage/Kagari ~92%, Yashiro ~85%, Ace ~78% low between Tsukikage and Kurenai
    img=base.copy(); smoke(img,430,1400,560)
    K=470
    for n,cx,h,b in [('tsukikage',650,K*.92,H-10),('kagari',1045,K*.92,H-10),('kurenai',840,K,H+45),('yashiro',1200,K*.85,H+125),('ace',675,K*.78,H+75)]:
        put(img,prep(n,h),cx,b)
    return img
def B3():
    # tighter and a touch smaller, so more of the battlefield and the mech's rifle show
    img=base.copy(); smoke(img,470,1360,620); smoke(img,560,1110,800,0.9)
    K=420
    for n,cx,h,b in [('tsukikage',670,K*.92,H-5),('kagari',1015,K*.92,H-5),('kurenai',840,K*1.05,H+28),('yashiro',1160,K*.85,H+110),('ace',690,K*.78,H+65)]:
        put(img,prep(n,h),cx,b)
    return img
def mark(img):
    m=img.copy(); k=941/720
    x0=int(min(1672*0.665,1672-(380+36)*k)); y0=int(941*0.40)
    cv2.rectangle(m,(x0,y0),(x0+int(380*k),y0+int(4*58*k)),(255,255,255),2)
    for i,t in enumerate(['SINGLE PLAYER','MULTIPLAYER','SETTINGS','QUIT']):
        cv2.putText(m,t,(x0+16,y0+44+i*int(58*k)),cv2.FONT_HERSHEY_SIMPLEX,1.0,(255,255,255),2,cv2.LINE_AA)
    return m
for k,f in [('B2',B2),('B3',B3)]:
    im=f().clip(0,255).astype(np.uint8); cv2.imwrite(f'layout_{k}.png',im); cv2.imwrite(f'layout_{k}_menu.png',mark(im))
b=cv2.imread('layout_B.png')
sheet=np.vstack([np.hstack([cv2.resize(mark(b),(836,470)),cv2.resize(cv2.imread('layout_B2_menu.png'),(836,470))]),np.hstack([cv2.resize(cv2.imread('layout_B3_menu.png'),(836,470)),cv2.resize(cv2.imread('layout_A.png'),(836,470))])])
for (k,(x,y)) in zip(['B','B2','B3','A'],[(0,0),(836,0),(0,470),(836,470)]):
    cv2.putText(sheet,k,(x+14,y+44),cv2.FONT_HERSHEY_SIMPLEX,1.4,(255,255,255),3,cv2.LINE_AA)
cv2.imwrite('layouts2_sheet.png',sheet)
