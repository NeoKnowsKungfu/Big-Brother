import os as _os
ROOT=_os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))
ACE=_os.environ.get("ACE_WORLD", _os.path.join(ROOT,"..","ace-world"))  # the ACEmulator world data: patches/Database/Patches and base/Database/3-Core
WIKIJSON=_os.environ.get("BB_WIKI", _os.path.join(ROOT,"..","wiki.json"))  # the Quest Summary export from asheron.fandom.com
import re,os,glob,math
P=ACE+'/patches/Database/Patches/'; B=ACE+'/base/Database/3-Core/'
W={}
for f in glob.glob(B+'9 WeenieDefaults/SQL/Portal/**/*.sql',recursive=True)+glob.glob(P+'9 WeenieDefaults/Portal/**/*.sql',recursive=True):
    t=open(f,encoding='utf8',errors='replace').read()
    m=re.search(r"INSERT INTO `weenie` .*?VALUES \((\d+), '(.*?)', (\d+)",t,re.S)
    if not m or m[3]!='7': continue
    w=int(m[1]); d=dict(ints={},strs={},dest=None)
    for sec in re.findall(r'INSERT INTO `weenie_properties_int` .*?;',t,re.S):
        for a,b in re.findall(r'\(%d,\s*(\d+),\s*(-?\d+)\)'%w,sec): d['ints'][int(a)]=int(b)
    for sec in re.findall(r"INSERT INTO `weenie_properties_string` .*?;\s*(?:\n|$)",t,re.S):
        for a,b in re.findall(r"\(%d,\s*(\d+), '((?:[^']|'')*)'\)"%w,sec): d['strs'][int(a)]=b.replace("''","'")
    m=re.search(r'\(%d, 2, 0x([0-9A-Fa-f]+), ([-\d.eE]+), ([-\d.eE]+), ([-\d.eE]+),'%w,t)
    if m: d['dest']=(int(m[1],16),)+tuple(map(float,m.groups()[1:]))
    W[w]=d
LB={}
for d in (B+'6 LandBlockExtendedData/SQL',P+'6 LandBlockExtendedData'):
    for f in glob.glob(d+'/*.sql'): LB[os.path.basename(f).upper()]=f
E=[];why={}
for f in LB.values():
    t=open(f,encoding='utf8',errors='replace').read()
    for m in re.finditer(r'VALUES \(0x([0-9A-Fa-f]+),\s*(\d+), 0x([0-9A-Fa-f]+), ([-\d.eE]+), ([-\d.eE]+), ([-\d.eE]+),[^)]*?(True|False)',t):
        w=int(m[2])
        if w not in W: continue
        d=W[w]; r=None
        if not d['dest']: r='no destination'
        elif 37 in d['strs']: r='needs a quest'
        elif m[7]=='True': r='made by something'
        elif not d['strs'].get(1): r='no name'
        if r: why[r]=why.get(r,0)+1; continue
        E.append((w,d,(int(m[3],16),float(m[4]),float(m[5]),float(m[6]))))
E.sort(key=lambda e:(e[2],e[0]))
pos=lambda p:'0x%08X %.3f %.3f %.3f'%p
L=['dereth-navigation-store\t2','world\t','# Known portals of Dereth, made from the ACEmulator project\'s public world data for BigBrother.']
for w,d,at in E:
    i=d['ints']; n=d['strs'][1].replace('\\','\\\\').replace('\t',' ').replace('\n',' ').replace('\r','')
    L.append('\t'.join(['portal','hint',str(w),n,pos(at),pos(d['dest']),'0','0','0',str(i[86]) if i.get(86) else '-',str(i[87]) if i.get(87) else '-','-','-']))
open('navigation-hints.tsv','w',newline='\n',encoding='utf8').write('\n'.join(L)+'\n')
def ll(c,x,y): return ((c>>16&255)*192+y)/240-101.95,((c>>24)*192+x)/240-101.95
towns=[(d['strs'][1],)+ll(*d['dest'][:3]) for w,d,at in E if at[0]>>16==7 and (d['dest'][0]&0xffff)<0x100]
open('towns.lua','w').write('-- The towns the Town Network has portals to: { name, ns, ew }. Made from the ACEmulator project\'s world data.\nreturn {\n'+''.join('\t{ "%s", %.1f, %.1f },\n'%(n,a,b) for n,a,b in towns)+'}\n')
print(len(E),why,len(towns),[t for t in towns if 'Shoushi' in t[0]], 'block 7 in',len([1 for e in E if e[2][0]>>16==7]), 'to 7:',len([1 for e in E if e[1]['dest'][0]>>16==7]))
ds={e[2][0]>>16 for e in E if (e[2][0]&0xffff)>=0x100}; print('interior blocks with exits',len(ds))
