# How often a hand goes how far in the app's music, by how many notes it strikes at both ends: per cent of all moves, for the weights of the leaps (PianoTraining/Leaps.swift).
#   python3 count-leaps.py ../PianoTraining [N]     N: only every Nth extract
# Each hand by itself, from the middle of one stroke to the middle of the next, in half steps, within a half note; later ones count as found from off the keys.
import struct,lzma,json,glob,collections,sys,xml.etree.ElementTree as ET
D=sys.argv[1]; N=int(sys.argv[2]) if len(sys.argv)>2 else 1
move=collections.Counter(); find=collections.Counter(); minor_n=collections.Counter(); tot=0
for f in sorted(glob.glob(D+"/*.scores")):
    b=open(f,"rb").read(); n,off,ln=struct.unpack("<III",b[4:16]); names=json.loads(lzma.decompress(b[off:off+ln])); lines={}; got=0
    order=sorted(range(n),key=lambda i:struct.unpack("<H",b[16+28*i:18+28*i])[0])
    last_piece=None
    for i in order[::N]:
        piece,bar,diff,place,bars,minor,q,beats,unit=struct.unpack("<HHHHBBBBB",b[16+28*i:16+28*i+13])
        if piece!=last_piece:
            p=names[piece]; text=lzma.decompress(b[p["offset"]:p["offset"]+p["length"]]).decode().split("\n"); last_piece=piece
        r=ET.fromstring(text[place]); start=0; on=collections.defaultdict(set)
        for m in r.find("part").findall("measure"):
            now=last=lo=0
            for e in m:
                if e.tag=="note":
                    if e.find("grace") is not None: continue
                    d=int(e.findtext("duration") or 0); at=last if e.find("chord") is not None else now
                    if e.find("chord") is None: last,now=now,now+d
                    if e.find("pitch") is not None and not any(t.get("type")=="stop" for t in e.findall("tie")): on[(int(e.findtext("staff") or 1),start+at)].add(int(e.get("key")))
                elif e.tag=="backup": now-=int(e.findtext("duration"))
                elif e.tag=="forward": now+=int(e.findtext("duration"))
                lo=max(lo,now)
            start+=lo
        tot+=1; got+=1
        for s in (1,2):
            ks=sorted(t for (st,t) in on if st==s)
            for a,z in zip(ks,ks[1:]):
                ka,kz=on[(s,a)],on[(s,z)]
                if z-a>960: find[min(4,len(kz))]+=1; continue
                w=abs((min(ka)+max(ka))/2-(min(kz)+max(kz))/2)
                if w>0:
                    x,y=sorted((min(4,len(ka)),min(4,len(kz)))); r2=next((q for q in (2,4,7,12,16,24,36,48) if w<=q),99)
                    move[(f"{x}-{y}",r2)]+=1; minor_n[bool(minor)]+=1
    print(f.split("/")[-1],n,got,flush=True)
s=sum(move.values()); print("extracts",tot,"moves",s,"after a rest",sum(find.values()),dict(find),"minor",round(minor_n[True]/s,3))
R=(2,4,7,12,16,24,36,48,99); print("ends  "+"".join(f"{x:>9}" for x in R))
for k in sorted({k for k,_ in move}): print(k,"  "+"".join(f"{100*move[(k,x)]/s:9.3f}" for x in R))
