import os as _os
ROOT=_os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))
ACE=_os.environ.get("ACE_WORLD", _os.path.join(ROOT,"..","ace-world"))  # the ACEmulator world data: patches/Database/Patches and base/Database/3-Core
WIKIJSON=_os.environ.get("BB_WIKI", _os.path.join(ROOT,"..","wiki.json"))  # the Quest Summary export from asheron.fandom.com
import re,os,glob,subprocess,math
exec(open('mkhints.py').read().split("E=[];why={}")[0])
G=ACE+'/'
kind={}
for repo in('base','patches'):
    for l in subprocess.run(['git','-C',G+repo,'ls-tree','-r','--name-only','HEAD'],capture_output=True,text=True).stdout.split('\n'):
        l=l.strip('"'); m=re.search(r'9 WeenieDefaults/(?:SQL/)?(.*)/(\d+) [^/]*\.sql$',l)
        if not m: continue
        p,w=m[1],int(m[2])
        if p.startswith('Vendor/'): kind[w]='Shop'
        elif p in('Creature/Human','Creature/Empyrean','Creature/Statue','Creature/Doll'): kind[w]='NPC'
        elif p.startswith('LifeStone') or p.startswith('Lifestone'): kind[w]='Lifestone'
inst=[];out=set()
for f in LB.values():
    t=open(f,encoding='utf8',errors='replace').read()
    for m in re.finditer(r'VALUES \(0x([0-9A-Fa-f]+),\s*(\d+), 0x([0-9A-Fa-f]+), ([-\d.eE]+), ([-\d.eE]+), ([-\d.eE]+),[^)]*?(True|False)[^)]*\);? */\* (.*?) \*/',t):
        c=int(m[3],16); inst.append((int(m[2]),c,float(m[4]),float(m[5]),float(m[6]),m[8]))
        if c&0xffff<0x100: out.add(c>>16)
def ll(c,x,y): return ((c>>16&255)*192+y)/240-101.95,((c>>24)*192+x)/240-101.95
def land(c,x,y): return (c&0xffff)<0x100 or ((c>>16) in out and -5<=x<=197 and -5<=y<=197)
clean=lambda n:re.sub(r'^(Portal to |Gateway to )(the )?','',re.sub(r' Portal$','',n)).strip()
inside={}
for w,c,x,y,z,n in inst:
    if w in W and W[w]['dest'] and land(c,x,y) and not land(W[w]['dest'][0],*W[w]['dest'][1:3]):
        inside.setdefault(W[w]['dest'][0]>>16,clean(W[w]['strs'].get(1,n)))
inside[7]='Town Network'
P=[]
def fmt(a,b): return '%.1f%s %.1f%s'%(abs(a),'N' if a>=0 else 'S',abs(b),'E' if b>=0 else 'W')
def add(name,k,c,x,y,z):
    name=name.strip()
    if name.startswith('Destroyed') or len(name)<3 or '\t' in name or len(name)>90: return
    if land(c,x,y):
        a,b=ll(c,x,y); where=fmt(a,b); g='%.4f %.4f'%(a,b)
    else:
        if c>>16 not in inside: return
        where='in '+inside[c>>16]; g='-'
    P.append((name,k,where,'%d %.2f %.2f %.2f'%(c,x,y,z),g))
for w,c,x,y,z,n in inst:
    if w in W:
        d=W[w]['dest']; nm=W[w]['strs'].get(1,n)
        if d and land(c,x,y):
            add(clean(nm) if not land(*d[:3]) else nm,'Dungeon' if not land(*d[:3]) else 'Portal',c,x,y,z)
        elif d and c>>16==7 and not land(*d[:3]): add(clean(nm),'Dungeon',c,x,y,z)
        if d and c>>16==7 and (d[0]&0xffff)<0x100: add(clean(nm),'Town',*d)
    elif w in kind and not re.search(r'\bGen\b|Generator|Linkable',n): add(n,kind[w],c,x,y,z)
seen=set();Q=[]
for p in P:
    key=(p[0].lower(),p[1],p[2] if p[1] not in('Dungeon','NPC','Shop') else re.sub(r'\.\d','',p[2]))
    if key in seen: continue
    seen.add(key);Q.append(p)
Q.sort(key=lambda p:p[0].lower())
t='\n'+'\n'.join('\t'.join((p[0].lower(),)+p) for p in Q)+'\n'
open('bigbrother/places.txt','w',newline='\n',encoding='utf8').write(t)
from collections import Counter
print(len(Q),len(t),Counter(p[1] for p in Q)); 
for s in('shoushi','glenden','aerlinthe','matron','town network','facility','lugian','vovran'): print(s,[ (p[0],p[1],p[2]) for p in Q if s in p[0].lower()][:6])
