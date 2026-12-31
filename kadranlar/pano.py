"""Dashboard face drafts: the status text is baked into the picture, hours and minutes come from the watch.
python3 pano.py  ->  pano-taslak.png (three designs x three states, each compiled to .bin and parsed back before drawing)"""
import math, warnings; warnings.filterwarnings('ignore')
import numpy as np
from PIL import Image, ImageDraw, ImageFont
import derle
W,C,S=466,233,3
F='/System/Library/Fonts/'
def avc(sz,i=0): return ImageFont.truetype(F+'Avenir Next Condensed.ttc',sz,index=i)   # 0 kalın, 2 yarı kalın, 5 orta, 8 ağır
def degisken(dosya,eksen):
    def f(sz,wt=600):
        x=ImageFont.truetype(F+dosya,sz); x.set_variation_by_axes(eksen(wt)); return x
    return f
mono=degisken('SFNSMono.ttf',lambda w:[w,w]); kompakt=degisken('SFCompact.ttf',lambda w:[20,400,w])
SIYAH=(0,0,0); AK=(244,244,240); GRI=(132,138,150)
RENK=dict(hazir=(96,102,114),calisiyor=(61,123,255),bekliyor=(255,176,0),bitti=(46,196,107),dustu=(255,69,58),yayin=(155,107,255))
SOZ=dict(calisiyor='working',bekliyor='waiting',bitti='done')
def kar(a,b,t): return tuple(int(a[i]+(b[i]-a[i])*t) for i in range(3))
def q(a,n): return np.array(Image.fromarray(a).quantize(n,dither=Image.Dither.NONE).convert('RGB'))   # az renk = küçük dosya
def yari(y): return math.sqrt(max(0,C*C-(y-C)**2))   # o yükseklikte ekranın yarı genişliği
def tuval(): im=Image.new('RGB',(W*S,W*S)); return im,ImageDraw.Draw(im)
def bitir(im,n=64): return q(np.array(im.resize((W,W),Image.LANCZOS)),n)
def sig(d,t,fn,sz,enfazla,*a):
    """Metni verilen genişliğe sığana dek küçültür."""
    while sz>12 and d.textlength(t,font=fn(sz*S,*a))>enfazla*S: sz-=1
    return fn(sz*S,*a)
def rakamlar(fn,w,h,sz,col,*a):
    r=[]
    for c in '0123456789':
        im=Image.new('RGB',(w*S,h*S)); ImageDraw.Draw(im).text((w*S/2,h*S/2),c,font=fn(sz*S,*a),fill=col,anchor='mm')
        r.append(q(np.array(im.resize((w,h),Image.LANCZOS)),6))
    return r

# Her yön (arka plan, rakamlar, saat x, dakika x, y, rakam genişliği) döndürür.

def sinyal(s):
    """A: alt yarı tek renk bir alan; renk ne kadar acilse o kadar bağırır."""
    col=RENK[s['durum']]; bos=s['durum']=='hazir'; im,d=tuval()
    zemin=(26,28,33) if bos else col; yazi=(168,174,186) if bos else SIYAH; soluk=(104,110,122) if bos else kar(col,SIYAH,.74)
    d.rectangle([0,198*S,W*S,W*S],fill=zemin)
    d.text((C*S,258*S),s['baslik'],font=sig(d,s['baslik'],avc,76,2*yari(258)-76,8),fill=yazi,anchor='mm')
    d.text((C*S,328*S),s['proje'],font=sig(d,s['proje'],avc,46,2*yari(328)-76,2),fill=yazi,anchor='mm')
    d.text((C*S,384*S),s['ek'],font=sig(d,s['ek'],avc,30,2*yari(384)-70,5),fill=soluk,anchor='mm')
    DW,DH,TY=50,86,98
    d.text((C*S,(TY+DH/2-5)*S),':',font=avc(84*S,0),fill=GRI,anchor='mm')
    return bitir(im),rakamlar(avc,DW,DH,96,AK,0),C-10-2*DW,C+10,TY,DW

def terminal(s):
    """B: sola yaslı terminal satırları; soldaki şerit durumu taşır."""
    col=RENK[s['durum']]; im,d=tuval(); X=98; sag=lambda y: C+yari(y)-30
    d.rectangle([72*S,206*S,80*S,388*S],fill=col)
    f=sig(d,'> '+s['proje'],mono,36,sag(232)-X,600)
    d.text((X*S,232*S),'>',font=f,fill=col,anchor='lm'); d.text((X*S+d.textlength('> ',font=f),232*S),s['proje'],font=f,fill=AK,anchor='lm')
    t=s['baslik'].lower(); f=sig(d,t,mono,36,sag(284)-X-34,700); w=d.textlength(t,font=f)
    if s['durum'] in ('bekliyor','dustu'):   # seçili satır gibi ters renk
        d.rectangle([(X-8)*S,259*S,X*S+w+8*S,309*S],fill=col); d.text((X*S,284*S),t,font=f,fill=SIYAH,anchor='lm')
    else:
        d.text((X*S,284*S),t,font=f,fill=col,anchor='lm')
        if s['durum']=='calisiyor': d.rectangle([X*S+w+8*S,264*S,X*S+w+24*S,304*S],fill=col)
    d.text((X*S,334*S),s['ek'],font=sig(d,s['ek'],mono,26,sag(334)-X,500),fill=GRI,anchor='lm')
    if s['yayin']: t=' '.join(s['yayin']).lower(); d.text((X*S,374*S),t,font=sig(d,t,mono,24,sag(374)-X,500),fill=RENK['yayin'],anchor='lm')
    DW,DH,TY=44,70,112; hx=X-4
    d.text(((hx+2*DW+12)*S,(TY+DH/2-4)*S),':',font=mono(70*S,600),fill=GRI,anchor='mm')
    return bitir(im),rakamlar(mono,DW,DH,74,AK,600),hx,hx+2*DW+24,TY,DW

def liste(s):
    """C: en çok üç oturum satır satır; halka en acil olanın rengini alır."""
    col=RENK[s['durum']]; im,d=tuval(); sol,sagx=60,408
    d.ellipse([4*S,4*S,(W-4)*S,(W-4)*S],outline=col,width=6*S)
    if not s['oturumlar']: d.text((C*S,250*S),'No open sessions',font=kompakt(34*S,500),fill=GRI,anchor='mm')
    for i,(ad,du) in enumerate(s['oturumlar'][:3]):
        y=178+i*62; c=RENK[du]; fs=kompakt(26*S,600); sw=d.textlength(SOZ[du],font=fs)/S
        d.ellipse([sol*S,(y-10)*S,(sol+20)*S,(y+10)*S],fill=c); d.text((sagx*S,y*S),SOZ[du],font=fs,fill=c,anchor='rm')
        d.text(((sol+34)*S,y*S),ad,font=sig(d,ad,kompakt,36,sagx-sw-18-(sol+34),650),fill=AK,anchor='lm')
    if s['yayin']: t=' '.join(s['yayin']); d.text((C*S,378*S),t,font=sig(d,t,kompakt,26,2*yari(378)-90,600),fill=RENK['yayin'],anchor='mm')
    DW,DH,TY=38,60,60
    d.text((C*S,(TY+DH/2-4)*S),':',font=kompakt(58*S,650),fill=GRI,anchor='mm')
    return bitir(im),rakamlar(kompakt,DW,DH,66,AK,650),C-8-2*DW,C+8,TY,DW

BOS=dict(durum='hazir',baslik='',proje='',ek='',oturumlar=[],yayin=None)
def kur(yon,s):
    """Sahneyi kadran dosyasına çevirir. Önizleme metinsiz ve düz tutulur ki dosya küçük kalsın."""
    bg,rk,hx,mx,ty,dw=yon(s); pv=q(np.array(Image.fromarray(yon(BOS)[0]).resize((280,280),Image.LANCZOS)),6)
    b=derle.build([('PREV',[pv],0,0,0,1,0,0),('BG',[bg],0,0,9,1,0,0),('HOUR',rk,hx,ty,9,1,0,0),('MIN',rk,mx,ty,9,1,0,0)])
    return b,dict(PREV=len(derle.frame(pv,1)),BG=len(derle.frame(bg,1)),RAKAM=2*sum(len(derle.frame(x,1)) for x in rk))
maske=Image.new('L',(W*2,W*2)); ImageDraw.Draw(maske).ellipse([0,0,W*2-1,W*2-1],fill=255); maske=maske.resize((W,W))
def goster(b,saat='14:32'):
    """Dosyayı geri çözüp saatin çizeceği gibi (RGB565, yuvarlak ekran) resme döker."""
    a=np.zeros((W,W,3),np.uint8)
    for e in derle.parse(b):
        t=e['t']&127; fs=[derle.rgba(f)[...,:3] for f in e['fs']]
        if t==2: a[e['y']:e['y']+e['h'],e['x']:e['x']+e['w']]=fs[0]
        elif t in (9,10):
            for i,c in enumerate(saat[:2] if t==9 else saat[3:]): a[e['y']:e['y']+e['h'],e['x']+i*e['w']:e['x']+(i+1)*e['w']]=fs[int(c)]
    z=Image.new('RGB',(W,W),(22,22,26)); z.paste(Image.fromarray(a),mask=maske); return z

SAHNE=[dict(durum='calisiyor',baslik='Working',proje='desk-watch',ek='since 14:07',oturumlar=[('desk-watch','calisiyor')],yayin=None),
       dict(durum='bekliyor',baslik='Needs you',proje='my-website',ek='2 more sessions',oturumlar=[('my-website','bekliyor'),('desk-watch','calisiyor'),('my-api','bitti')],yayin=('my-api','deploying')),
       dict(durum='hazir',baslik='Ready',proje='Claude Code',ek='',oturumlar=[],yayin=None)]
if __name__=='__main__':
    YON=[('A  Sinyal',sinyal),('B  Terminal',terminal),('C  Liste',liste)]; B,E=24,58
    o=Image.new('RGB',(B+3*(W+B),len(YON)*(E+W+B)),(22,22,26)); d=ImageDraw.Draw(o)
    for r,(ad,yon) in enumerate(YON):
        boy=[]
        for k,s in enumerate(SAHNE):
            b,p=kur(yon,s); boy.append(len(b)); o.paste(goster(b),(B+k*(W+B),r*(E+W+B)+E)); print(ad,s['durum'],len(b),p)
        d.text((B,r*(E+W+B)+E/2+4),f'{ad}    {min(boy)//1000}-{max(boy)//1000} KB, about {max(boy)/10600:.0f} s per update',font=kompakt(30,600),fill=AK,anchor='lm')
    o.save('pano-taslak.png'); print('pano-taslak.png')
