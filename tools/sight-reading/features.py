# Features of a piano score by window of 4 bars, from MusicXML (.musicxml or .mxl)
import xml.etree.ElementTree as ET, zipfile, math, collections, statistics as st
STEP=dict(C=0,D=2,E=4,F=5,G=7,A=9,B=11)
def load(p):
    if p.endswith('.mxl'):
        z=zipfile.ZipFile(p); n=[x for x in z.namelist() if x.endswith(('.xml','.musicxml')) and 'META' not in x][0]
        return ET.fromstring(z.read(n))
    return ET.parse(p).getroot()
def bars(root):
    """list of (notes, beats, fifths, tempo, has chords, metre); note=(onset q, dur q, midi, staff, alter shown, grace, tie stop)"""
    parts=root.findall('part'); out=None; info={}
    for pi,part in enumerate(parts):
        div=1;fif=0;beats=4.0;met='4/4'; tempo=None
        for i,m in enumerate(part.findall('measure')):
            t=0.0;last=0.0;ns=[];ch=0;end=0.0
            for e in m:
                if e.tag=='attributes':
                    if e.find('divisions') is not None: div=float(e.findtext('divisions'))
                    if e.find('key/fifths') is not None: fif=int(float(e.findtext('key/fifths')))
                    if e.find('time/beats') is not None:
                        try: b=sum(int(x) for x in e.findtext('time/beats').split('+'));bt=int(e.findtext('time/beat-type'));beats=b*4/bt;met=f'{b}/{bt}'
                        except Exception: pass
                elif e.tag=='backup': t-=float(e.findtext('duration') or 0)/div
                elif e.tag=='forward': t+=float(e.findtext('duration') or 0)/div
                elif e.tag=='harmony': ch+=1
                elif e.tag=='note':
                    g=e.find('grace') is not None; d=0 if g else float(e.findtext('duration') or 0)/div
                    if e.find('chord') is not None: on=last
                    else: on=t; last=t; t+=d
                    end=max(end,t)
                    p=e.find('pitch')
                    # Small notes beside the piece are not to be played.
                    if p is not None and e.find('cue') is None:
                        mid=12*(int(p.findtext('octave'))+1)+STEP[p.findtext('step')]+int(float(p.findtext('alter') or 0))
                        tie=any(x.get('type')=='stop' for x in e.findall('tie'))
                        ns.append((on,d,mid,(pi*2)+int(e.findtext('staff') or 1),e.find('accidental') is not None,g,tie))
            if out is None: out=[]
            if i>=len(out): out.append([[],end or beats,fif,ch,met])
            out[i][0]+=ns; out[i][3]+=ch
    return out or []
def feats(w):
    ns=[]; T=0.0; fif=0; met=set(); acc=0
    for b in w:
        for n in b[0]:
            if not n[6]: ns.append((T+n[0],)+n[1:])
        T+=b[1] or 4; fif=max(fif,abs(b[2])); met.add(b[4])
    if len(ns)<4 or T<=0: return None
    staves=sorted({n[3] for n in ns}); on=collections.defaultdict(lambda: collections.defaultdict(list))
    for n in ns: on[n[3]][round(n[0],3)].append(n[2])
    allon=sorted({o for s in on for o in on[s]})
    f=[len(ns)/T, len(allon)/T, fif, sum(n[4] for n in ns)/T]
    lead=[]; ch=[]; spans=[]
    for s in on:
        k=sorted(on[s]); 
        for a,b in zip(k,k[1:]): lead.append(abs(sum(on[s][a])/len(on[s][a])-sum(on[s][b])/len(on[s][b])))
        for x in k: ch.append(len(on[s][x])); spans.append(max(on[s][x])-min(on[s][x]))
    f+=[sum(lead)/T, st.mean(lead) if lead else 0, st.mean(ch), max(ch), max(spans)]
    f+=[max(n[2] for n in ns)-min(n[2] for n in ns), len({n[2] for n in ns}), sum(1 for n in ns if n[2]>84 or n[2]<40)/T]
    gaps=[round(b-a,3) for a,b in zip(allon,allon[1:])]
    f+=[len(set(gaps)), min(gaps) if gaps else 4, sum(1 for g in set(gaps) if abs(g*3-round(g*3))<.02 and abs(g*4-round(g*4))>.02), sum(1 for o in allon if abs(o*2-round(o*2))>.01)/T]
    both=0
    if len(on)>1:
        k=list(on); both=len(set(on[k[0]])^set(on[k[1]]))/T if set(on[k[0]]) else 0
        both2=min(len(on[k[0]]),len(on[k[1]]))/T
    else: both2=0
    f+=[both,both2,sum(n[5] for n in ns)/T,len(staves)]
    return [float(x) for x in f]
NAMES='notes/beat onsets/beat keysigs accidentals/beat move/beat leap chord maxchord maxspan range pitches ledger/beat rhythms shortest triplets offbeat/beat independence lefthand grace staves'.split()
