#!/usr/bin/python3 -I
"""look-drawn.py [RuleTests/Runs]: looks through the kept texts of engraved sheets (InWords.swift) for heads and accidentals that lie on one another, stand outside their line, or columns out of order; prints each kind with its first places and how many, {} where there is nothing."""
import re,os,sys,collections
R=sys.argv[1] if sys.argv[1:] else os.path.dirname(os.path.dirname(os.path.abspath(__file__)))+"/RuleTests/Runs"; kinds=collections.Counter(); shown=collections.Counter()
heads={'e0a2','e0a3','e0a4'}; acc={'e260','e261','e262','e263','e264'}
def tell(kind,text):
    kinds[kind]+=1
    if shown[kind]<9: shown[kind]+=1; print(kind,'|',text[:200])
for f in sorted(os.listdir(R)):
    if f.startswith(('pdf','scan')): continue
    title='';line='';H=[];A=[];edge=None
    def close():
        for i,(n,x,y,g) in enumerate(H):
            for m,a,b,h in H[i+1:]:
                if abs(x-a)<1.0 and abs(y-b)==0.5: tell('second on one another',f'{f} {title} {line}: notes {n},{m} at {x},{y} and {a},{b}')
                if abs(x-a)<0.9 and y==b and g!=h: tell('two lengths in one place',f'{f} {title} {line}: notes {n},{m} at {x},{y} {g} {h}')
                if abs(x-a)<0.9 and 0<abs(x-a) and y==b: tell('nearly the same place',f'{f} {title} {line}: notes {n},{m} at {x},{a} y {y}')
        for i,(n,x,y,g) in enumerate(A):
            for m,a,b,h in A[i+1:]:
                if abs(x-a)<0.7 and abs(y-b)<2: tell('accidentals on one another',f'{f} {title} {line}: {n},{m} {g}@{x},{y} {h}@{a},{b}')
            for m,a,b,h in H:
                if -0.2<x-a<1.1 and abs(y-b)<1 or -0.6<x-a<0 and abs(y-b)<0.9: tell('accidental on a head',f'{f} {title} {line}: {n},{m} {g}@{x},{y} head {a},{b}')
        if edge:
            for n,x,y,g in H+A:
                if x<edge[0]-0.1 or x>edge[1]+0.1: tell('outside the line',f'{f} {title} {line}: {n} {g}@{x},{y} edges {edge}')
    for l in open(os.path.join(R,f)):
        l=l.rstrip('\n')
        if re.match(r'\d+\.\d\d ',l): close(); H=[];A=[];edge=None; title=l[5:60]; continue
        if re.match(r'line \d+$',l): close(); H=[];A=[];edge=None; line=l; continue
        m=re.match(r'from .*edges ([\d. -]+)',l)
        if m:
            e=[float(v) for v in m[1].split()]; edge=(0,e[-1]) if e else None; continue
        if l.startswith('columns'):
            v=[tuple(map(float,p.split(':'))) for p in l.split()[1:]]
            for (t,x),(u,z) in zip(v,v[1:]):
                if z<=x: tell('columns not in order',f'{f} {title} {line}: {t}:{x} {u}:{z}')
            continue
        m=re.match(r'(-?\d+): (.*)',l)
        if m and '@' in l:
            n=int(m[1])
            for g,x,y in re.findall(r'\b([0-9a-f]{4})@(-?[\d.]+),(-?[\d.]+)',m[2]):
                if g in heads and n>=0: H.append((n,float(x),float(y),g))
                if g in acc and n>=0: A.append((n,float(x),float(y),g))
    close()
print(dict(kinds))
