import sys,os
from PIL import Image,ImageDraw,ImageFont
src,out,order=sys.argv[1],sys.argv[2],sys.argv[3]
names=[l.strip() for l in open(order) if l.strip()]
files={f.split('__')[0]:f for f in os.listdir(src)}
tw,th,cols=320,240,6
rows=(len(names)+cols-1)//cols
sheet=Image.new('RGB',(cols*tw,rows*th),(20,20,20))
try: font=ImageFont.truetype('arialbd.ttf',15)
except: font=ImageFont.load_default()
for i,n in enumerate(names):
  if n not in files: continue
  f=files[n]; _,tris,dims=f[:-4].split('__')
  im=Image.open(os.path.join(src,f)).convert('RGB').resize((tw,th),Image.LANCZOS)
  d=ImageDraw.Draw(im); d.rectangle((0,0,tw,22),fill=(0,0,0)); d.text((5,3),f"{n}  {tris} tris  {dims} m",fill=(255,255,255),font=font)
  sheet.paste(im,((i%cols)*tw,(i//cols)*th))
sheet.save(out)
