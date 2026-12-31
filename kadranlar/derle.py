"""Watch face compiler and parser for JieLi/SMA watches (AM05/AM13). Format notes: docs/PROTOCOL.md"""
import struct, numpy as np
T=dict(PREV=1,BG=2,ARMH=3,ARMM=4,ARMS=5,MONTH=7,DAY=8,HOUR=9,MIN=10,WEEKD=13,STEPS=14,PULS=15,ANIM=0x17,BATTS=0x18,BATTP=0x26)
def _px(a):
    a=a.astype(np.uint16); v=((a[...,0]>>3)<<11)|((a[...,1]>>2)<<5)|(a[...,2]>>3)
    if a.shape[2]==4: return np.stack([a[...,3],v>>8,v&255],-1).astype(np.uint8)
    return np.stack([v>>8,v&255],-1).astype(np.uint8)
def _row(r):
    p=[bytes(x) for x in r]; n=len(p); o=bytearray(); i=0; lit=[]
    def flush():
        while lit: k=lit[:127]; o.append(len(k)); o.extend(b''.join(k)); del lit[:127]
    while i<n:
        j=i+1
        while j<n and p[j]==p[i] and j-i<127: j+=1
        if j-i>=3: flush(); o.append(0x80|(j-i)); o.extend(p[i]); i=j
        else: lit.append(p[i]); i+=1
    flush(); return bytes(o)
def frame(a,comp):
    q=_px(a); h,w,b=q.shape
    if not comp:
        pad=(-w*b)%4; return b''.join(r.tobytes()+b'\0'*pad for r in q)
    rows=[_row(r) for r in q]; cum=4*h; t=bytearray(struct.pack('<H',cum))
    for r in rows: ov=cum>>16; cum+=len(r); t+=struct.pack('<HH',(len(r)*32+ov)&0xFFFF,cum&0xFFFF)
    d=bytes(t[:4*h])+b''.join(rows); return d+b'\0'*(-len(d)%4)
def build(els):
    """els: (tür, [kareler], x, y, hiza, comp, ctx, cty)"""
    assert len(els)<=24; fr=[[frame(f,c) for f in fs] for _,fs,_,_,_,c,_,_ in els]
    sizes=[len(f) for l in fr for f in l]; assert len(sizes)<=256
    pos=4+20*len(els)+4*len(sizes); out=bytearray(struct.pack('<HBB',len(sizes),len(els),2)); idx=0
    for (t,fs,x,y,al,c,cx,cy),l in zip(els,fr):
        h,w,b=fs[0].shape; out+=struct.pack('<IBBHHHHBBBBbb',pos,idx,0,w,h,x,y,len(fs),T[t]|(0x80 if b==4 else 0),al,4 if c else 0,cx,cy)
        idx+=len(fs); pos+=sum(map(len,l))
    out+=b''.join(struct.pack('<I',s) for s in sizes)+b''.join(f for l in fr for f in l)
    assert len(out)==pos<=0xF0000; return bytes(out)
def parse(d):
    n,nb,v=struct.unpack_from('<HBB',d); assert v==2; sz=struct.unpack_from(f'<{n}I',d,4+20*nb); R=[]
    for i in range(nb):
        o,pi,_,w,h,x,y,p,t,al,c,cx,cy=struct.unpack_from('<IBBHHHHBBBBbb',d,4+20*i); b=3 if t&128 else 2; fs=[]
        for k in range(p):
            s=d[o:o+sz[pi+k]]; o+=sz[pi+k]; a=np.zeros((h,w,b),np.uint8)
            if c:
                st=struct.unpack_from('<H',s)[0]; assert st==4*h,(st,h)
                for r in range(h):
                    q=st; px=bytearray()
                    while len(px)<w*b:
                        m=s[q]; q+=1
                        if m&128: px+=s[q:q+b]*(m&127); q+=b
                        else: m=m or 1; px+=s[q:q+m*b]; q+=m*b
                    a[r]=np.frombuffer(bytes(px[:w*b]),np.uint8).reshape(w,b)
                    low,high=struct.unpack_from('<HH',s,2+4*r) if r<h-1 else (struct.unpack_from('<H',s,2+4*r)[0],None)
                    ln=low>>5; assert low&31==st>>16; st+=ln; assert high is None or high==st&0xFFFF; assert q==st or c and len(px)>w*b,(i,k,r,q,st)
            else:
                rb=(w*b+3)&~3
                for r in range(h): a[r]=np.frombuffer(s[r*rb:r*rb+w*b],np.uint8).reshape(w,b)
            fs.append(a)
        R.append(dict(t=t,x=x,y=y,w=w,h=h,al=al,c=c,cx=cx,cy=cy,fs=fs))
    return R
def rgba(a):
    a=a.astype(np.uint16); al=a[...,0] if a.shape[2]==3 else np.full(a.shape[:2],255); v=(a[...,-2]<<8)|a[...,-1]
    return np.stack([(v>>11)<<3,((v>>5)&63)<<2,(v&31)<<3,al],-1).astype(np.uint8)
