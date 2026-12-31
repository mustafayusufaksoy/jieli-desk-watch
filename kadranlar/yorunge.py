import math, numpy as np, random
from PIL import Image, ImageDraw, ImageFont, ImageFilter
import derle
W=466; C=233; S=4; FN='/System/Library/Fonts/SFCompactRounded.ttf'
OR=(232,132,92); WH=(245,242,236); GR=(150,156,172); random.seed(7)
def font(sz,wt=700):
    f=ImageFont.truetype(FN,sz)
    try: f.set_variation_by_axes([wt])
    except Exception: pass
    return f
def glyph(t,w,h,sz,col,wt=700,bg=(0,0,0)):
    im=Image.new('RGB',(w*S,h*S),bg); d=ImageDraw.Draw(im); d.text((w*S/2,h*S/2),t,font=font(sz*S,wt),fill=col,anchor='mm'); return np.array(im.resize((w,h),Image.LANCZOS))
def digits(w,h,sz,col,wt=700): return [glyph(c,w,h,sz,col,wt) for c in '0123456789']
def planet(w,h,r,base,ring=None,tail=0):
    """yukarı bakan ibre: tepede gezegen, ışık alttan (merkezdeki güneşten) gelir"""
    K=4; Y,X=np.mgrid[0:h*K,0:w*K]/K; cx=w/2; cy=max(r+6,14); a=np.zeros((h*K,w*K)); rgb=np.zeros((h*K,w*K,3)); b=np.array(base,float)
    nx=(X-cx)/r; ny=(Y-cy)/r; rr=np.sqrt(nx**2+ny**2); nz=np.sqrt(np.clip(1-rr**2,0,1))
    lit=np.clip(ny*.75+nz*.55,0,1); band=1+.10*np.sin(ny*9+nx*1.5)
    col=b*(.13+.95*lit[...,None])*band[...,None]+60*(lit[...,None]**6)
    glow=np.clip(1-(rr-1)/.45,0,1)**2*.35; ins=rr<=1
    rgb[:]=b; a=np.where(ins,1,glow); rgb[ins]=col[ins]
    if ring:
        e=np.sqrt(((X-cx)/(r*1.75))**2+((Y-cy)/(r*.42))**2); m=(abs(e-.88)<.10)&~(ins&(Y<cy)); rgb[m]=ring; a[m]=.9
    im=Image.fromarray(np.dstack([np.clip(rgb,0,255),a*255]).astype(np.uint8),'RGBA'); return np.array(im.resize((w,h),Image.BOX))
def comet(w,h,R):
    K=3; Y,X=np.mgrid[0:h*K,0:w*K]/K; px,py=w/2,h-1-2; dx,dy=X-px,Y-py; rad=np.hypot(dx,dy); ang=np.degrees(np.arctan2(dx,-dy)) # 0=yukarı, - = geride
    head=np.exp(-((X-px)**2+(Y-(py-R))**2)/9.0); t=np.clip(1+ang/14,0,1)*(ang<=0); wid=.6+2.0*t
    a=np.clip(head*1.3+t**1.6*.8*np.exp(-((rad-R)/wid)**2),0,1); m=np.clip(head,0,1)[...,None]
    rgb=np.array([120,200,255])*(1-m)+255*m; im=Image.fromarray(np.dstack([rgb,a*255]).astype(np.uint8),'RGBA'); return np.array(im.resize((w,h),Image.BOX))
# arka plan
bg=Image.new('RGB',(W*S,W*S)); d=ImageDraw.Draw(bg)
for _ in range(150):
    an,ra=random.uniform(0,6.283),232*math.sqrt(random.random())
    if ra<118: continue
    x,y=(C+ra*math.cos(an))*S,(C+ra*math.sin(an))*S; q=random.choice([1.6,2,2.6,3.4]); v=random.randint(60,190); d.ellipse([x-q,y-q,x+q,y+q],fill=(v,v,min(255,v+25)))
def circ(r,c,w): d.ellipse([(C-r)*S,(C-r)*S,(C+r)*S,(C+r)*S],outline=c,width=w)
circ(150,(66,58,60),5); circ(192,(48,56,76),5)
for i in range(60):
    an=math.radians(i*6); big=i%5==0; r0=(222 if big else 226); p=[((C+r*math.sin(an))*S,(C-r*math.cos(an))*S) for r in (r0,231)]; d.line(p,fill=OR if i%15==0 else ((120,126,142) if big else (58,62,74)),width=10 if big else 6)
bg=bg.resize((W,W),Image.LANCZOS); g=np.array(bg).astype(float)
Y,X=np.mgrid[0:W,0:W]; r=np.hypot(X-C,Y-C); g+=(np.exp(-((r-122)/5)**2)*.0)[...,None]
bgd=np.clip(g,0,255).astype(np.uint8)
DW,DH,TY=50,74,200; HX,MX=C-10-2*DW,C+10
def put(a,im,x,y): a[y:y+im.shape[0],x:x+im.shape[1]]=im
put(bgd,glyph(':',18,DH-10,62,GR),C-9,TY)
GUN=['PAZAR','PAZARTESİ','SALI','ÇARŞAMBA','PERŞEMBE','CUMA','CUMARTESİ']; AY=['OCAK','ŞUBAT','MART','NİSAN','MAYIS','HAZİRAN','TEMMUZ','AĞUSTOS','EYLÜL','EKİM','KASIM','ARALIK']
hd,mn=digits(DW,DH,80,WH),digits(DW,DH,80,OR); sm=digits(14,24,23,WH,600); st=digits(13,22,21,GR,600)
wk=[glyph(t,150,28,24,OR,700) for t in GUN]
def left(t,w,h,sz,col):
    im=Image.new('RGB',(w*S,h*S)); ImageDraw.Draw(im).text((0,h*S/2),t,font=font(sz*S,600),fill=col,anchor='lm'); return np.array(im.resize((w,h),Image.LANCZOS))
mo=[left(t,100,24,21,GR) for t in AY]
bp=[glyph(c,13,22,20,GR,600) for c in '0123456789%']
ad=Image.new('RGB',(40*S,14*S)); ImageDraw.Draw(ad).text((20*S,7*S),'ADIM',font=font(12*S,700),fill=(110,116,132),anchor='mm'); put(bgd,np.array(ad.resize((40,14),Image.LANCZOS)),C-20,330)
hh,hr=24+150+3,20; H=planet(64,hh,18,(236,150,96),ring=(255,214,170)); M=planet(44,192+20+3,12,(96,158,240)); 
E_=planet; CM=comet(110,216+12+3,216)
# gezegen merkezleri tam yarıçapta olsun
H=planet(64,150+max(18+6,14)+3,18,(236,150,96),ring=(255,214,170)); M=planet(44,192+max(12+6,14)+3,12,(96,158,240))
DX,DY=C-62,284
def scene(hour,mi,se,day,mon,wd,steps,bat):
    a=bgd.copy(); put(a,wk[wd],C-75,160)
    for i,c in enumerate(f'{hour:02}'): put(a,hd[int(c)],HX+i*DW,TY-4)
    for i,c in enumerate(f'{mi:02}'): put(a,mn[int(c)],MX+i*DW,TY-4)
    for i,c in enumerate(f'{day:02}'): put(a,sm[int(c)],DX+i*14,DY)
    put(a,mo[mon-1],DX+34,DY); s=str(steps)
    for i,c in enumerate(s): put(a,st[int(c)],C-len(s)*13//2+i*13,310)
    s=f'{bat}%'
    for i,c in enumerate(s): put(a,bp['0123456789%'.index(c)],C-len(s)*13//2+i*13,134)
    im=Image.fromarray(a).convert('RGBA')
    for sp,an in((H,(hour%12)*30+mi*.5),(M,mi*6+se*.1),(CM,se*6)):
        L=Image.new('RGBA',(W,W)); h,w=sp.shape[:2]; L.paste(Image.fromarray(sp),(C-w//2,C-(h-1-2))); im.alpha_composite(L.rotate(-an,Image.BICUBIC,center=(C,C)))
    return im.convert('RGB')
pv=scene(10,9,36,30,12,3,4217,86); mask=Image.new('L',(W*2,W*2)); ImageDraw.Draw(mask).ellipse([0,0,W*2-1,W*2-1],fill=255); mask=mask.resize((W,W)); 
z=Image.new('RGB',(W,W)); z.paste(pv,mask=mask); prev=np.array(z.resize((280,280),Image.LANCZOS))
els=[('PREV',[prev],0,0,0,1,0,0),('BG',[bgd],0,0,9,1,0,0),('BATTP',bp,C,134,10,1,0,0),('WEEKD',wk,C-75,160,9,1,0,0),('HOUR',hd,HX,TY-4,9,1,0,0),('MIN',mn,MX,TY-4,9,1,0,0),('DAY',sm,DX,DY,9,1,0,0),('MONTH',mo,DX+34,DY,9,1,0,0),('STEPS',st,C,310,10,1,0,0),
 ('ARMH',[H],C,C,0,0,2,32),('ARMM',[M],C,C,0,0,2,22),('ARMS',[CM],C,C,0,0,2,55)]
if __name__=='__main__':
    b=derle.build(els); derle.parse(b); open('yorunge.bin','wb').write(b); print('boy',len(b),'sınır',0xF0000)
    o=Image.new('RGB',(W*2+20,W+0),(40,40,44))
    for i,sc in enumerate([scene(10,9,36,30,12,3,4217,86),scene(19,45,8,5,2,1,12850,100)]): o.paste(sc,(i*(W+20),0),mask)
    o.save('onizleme.png')
