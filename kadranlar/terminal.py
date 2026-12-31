"""Terminal face: no clock digits, only the status lines. Smallest file = fastest update.
python3 terminal.py <state> <project> <title> <extra> <out.bin> [--tam]   one face (saat-masa calls this)
    state: hazir (ready) calisiyor (working) bekliyor (needs you) bitti (done) dustu (failed) yayin (deploy)
    --tam: full-screen background + preview picture (bigger file)
python3 terminal.py   draws the samples: terminal-taslak.png, terminal-ornek.bin"""
import sys
import numpy as np
from PIL import Image, ImageDraw
import derle
from pano import W, C, RENK, SIYAH, AK, GRI, mono, yari, goster

def ciz(s):
    """Kenar yumuşatma yok: piksel piksel terminal yazısı, dosya en küçük böyle çıkar."""
    im=Image.new('RGB',(W,W)); d=ImageDraw.Draw(im); d.fontmode='1'
    col=RENK[s['durum']]; X=92; sag=lambda y: C+yari(y)-26
    def yazi(t,sz,en,wt):
        while sz>12 and d.textlength(t,font=mono(sz,wt))>en: sz-=1
        return mono(sz,wt)
    def kutu(x0,y0,x1,y1,c): d.rectangle([round(x0),y0,round(x1)-1,y1-1],fill=c)
    kutu(64,132,72,334,col)
    f=yazi('> '+s['proje'],40,sag(158)-X,600)
    d.text((X,158),'>',font=f,fill=col,anchor='lm'); d.text((X+d.textlength('> ',font=f),158),s['proje'],font=f,fill=AK,anchor='lm')
    t=s['baslik']; f=yazi(t,44,sag(214)-X-36,700); w=d.textlength(t,font=f)
    if s['durum'] in ('bekliyor','dustu'):   # seçili satır gibi ters renk
        kutu(X-8,185,X+w+8,243,col); d.text((X,214),t,font=f,fill=SIYAH,anchor='lm')
    else:
        d.text((X,214),t,font=f,fill=col,anchor='lm')
        if s['durum']=='calisiyor': kutu(X+w+8,191,X+w+26,237,col)
    if s['ek']: d.text((X,268),s['ek'],font=yazi(s['ek'],28,sag(268)-X,500),fill=GRI,anchor='lm')
    return np.array(im)

ONIZLEME=np.zeros((280,280,3),np.uint8); ONIZLEME[80:200,38:43]=RENK['calisiyor']   # saatin kadran listesinde görünen küçük resim
def kur(s,tam=False):
    bg=ciz(s)
    if tam: return derle.build([('PREV',[ONIZLEME],0,0,0,1,0,0),('BG',[bg],0,0,9,1,0,0)])
    # Küçük biçim: önizleme yok, arka plan yalnız boyalı bölge kadar.
    ys,xs=np.nonzero(bg.any(2)); x0,y0=int(xs.min()),int(ys.min())
    return derle.build([('BG',[bg[y0:int(ys.max())+1,x0:int(xs.max())+1]],x0,y0,9,1,0,0)])

if __name__=='__main__':
    import unicodedata   # macOS argümanları harf + ayrı işaret olarak verir (c + çengel); birleştirilmezse kadranda ayrık çıkar
    a=[unicodedata.normalize('NFC',x) for x in sys.argv[1:] if x!='--tam']; tam='--tam' in sys.argv
    if len(a)==5:
        open(a[4],'wb').write(kur(dict(durum=a[0],proje=a[1],baslik=a[2],ek=a[3]),tam)); sys.exit()
    SAHNE=[dict(durum='calisiyor',proje='desk-watch',baslik='working',ek='started 14:07'),dict(durum='bekliyor',proje='my-website +2',baslik='needs you',ek=''),
           dict(durum='bitti',proje='desk-watch',baslik='done',ek=''),dict(durum='dustu',proje='my-api',baslik='deploy failed',ek='')]
    B=24; o=Image.new('RGB',(B+len(SAHNE)*(W+B),W+2*B),(22,22,26))
    for k,s in enumerate(SAHNE):
        b=kur(s); derle.parse(b); o.paste(goster(b),(B+k*(W+B),B)); print(s['durum'],'küçük',len(b),'tam',len(kur(s,True)))
    o.save('terminal-taslak.png'); open('terminal-ornek.bin','wb').write(kur(SAHNE[0])); print('terminal-taslak.png, terminal-ornek.bin')
