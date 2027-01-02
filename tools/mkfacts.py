# Builds questdata/facts_people.txt, facts_items.txt and facts_objects.txt from the ACEmulator world data (AGPL-3.0): for
# every name a walkthrough uses, who takes and hands out what, where an item comes from, and where levers, chests, doors
# and the rest that's used stand. The script maker (maker.lua) reads them. Run after mkworld.py, with its ACE_WORLD/BB_CACHE.
import mkworld as M, re, collections, os
W,I,spots,QD=M.W,M.I,M.spots,M.QD
text=' '+' '.join(re.sub(r"[^a-z0-9' \-]",' ',M.norm(t)) for t in M.walk.values())+' '
text=re.sub(r'\s+',' ',text); toks=text.split()
# every run of up to 8 words
grams=set()
for n in range(1,9):
    for k in range(len(toks)-n+1): grams.add(' '.join(toks[k:k+n]))
def said(n):
    x=re.sub(r'\s+',' ',re.sub(r"[^a-z0-9' \-]",' ',M.norm(n))).strip()
    return len(x)>=4 and (x in grams or x+'s' in grams or x+'es' in grams or (x.endswith('y') and x[:-1]+'ies' in grams) or re.sub(r'^(\S+)( of .*)$',r'\1s\2',x) in grams)
def r1(v):
    s='%.1f'%v; return s[:-2] if s.endswith('.0') else s
def pt(p): return '%08X %s %s %s'%(p[0],r1(p[1]),r1(p[2]),r1(p[3]))
def thin(ps,each=6,most=20):
    by=collections.defaultdict(list)
    for p in sorted(ps): by[p[0]>>16].append(p)
    out=[]
    # (Not in a dungeon nobody can get into: the servers' own store rooms.)
    for b in [b for b in by if b not in M.open_to and b not in M.blocks and all(p[0]&0xffff>=0x100 for p in by[b])]:
        if b<0x100 or b in(0x0007,0x0008): del by[b]
    for b,l in sorted(by.items(),key=lambda x:(not(x[0] in M.open_to or x[0] in M.blocks or x[1][0][0]&0xffff<0x100),-len(x[1])))[:most]:
        keep=[]
        for p in l:
            if len(keep)<each and all((p[1]-q[1])**2+(p[2]-q[2])**2+(p[3]-q[3])**2>=9 for q in keep): keep.append(p)
        out+=keep
    return out
clean=lambda s:s.strip().rstrip(',').replace('\t',' ').replace(';',',').replace('|',' ').strip()
nm=lambda w:clean(W[w]['name'])
# people: what they take, and hand out
P=collections.defaultdict(lambda:[set(),set(),set(),set()])
for w in M.npc:
    d=W[w]
    if not said(d['name']): continue
    e0=P[nm(w)]; e0[0]|=spots[w]
    for e in M.sets_of(d,6)+M.sets_of(d,1):
        if e[1] and e[1] in W:
            ac=M.chain(d,e)
            if e[0]==6 or any(a[0]==74 and a[3] and a[3][0]==e[1] for a in ac): e0[1].add(nm(e[1]))
            for a in ac:
                if a[0]==3 and a[3] and a[3][0] in W and a[3][0]!=e[1]: e0[2].add(nm(a[3][0]))
    for e in M.sets_of(d,7):
        for a in M.chain(d,e):
            if a[0] in(74,76) and a[3] and a[3][0] in W: e0[1].add(nm(a[3][0]))
            if a[0]==3 and a[3] and a[3][0] in W: e0[2].add(nm(a[3][0]))
            # Kill tasks: the creatures the game counts for it.
            if a[0] in(21,30) and a[1]:
                q=a[1].split('@')[0].lower()
                if q in M.killers:
                    c=re.search(r'@(\d+)$',a[1]); n=int(c[1]) if c else (M.Q[q][2] if q in M.Q and M.Q[q][2]>1 else 0)
                    ks=sorted({nm(k) for k in M.killers[q] if spots.get(k)})
                    if ks and 0<n<=2000: e0[3].add('%d=%s'%(n,'/'.join(ks[:14])))
hands=collections.defaultdict(set)
for n,(ps,t,g,_) in P.items():
    for x in g: hands[x].add(n)
L=['%s\t%s\t%s\t%s\t%s\t%s'%(n.lower(),n,';'.join(pt(p) for p in thin(ps,3,4)),';'.join(sorted(t)[:60]),';'.join(sorted(g)[:60]),';'.join(sorted(k)[:14])) for n,(ps,t,g,k) in P.items()]
def save(f,L):
    open(QD+f,'w',encoding='utf8').write('# From the ACEmulator world data (AGPL-3.0), by tools/mkfacts.py.\n'+'\n'.join(sorted(L))+'\n'); print(f,len(L),os.path.getsize(QD+f))
save('facts_people.txt',L)
# what opens with what: a lock's key code
SW,CH,DO,PO=26,20,19,7
keys=collections.defaultdict(set)
for w,d in W.items():
    if d['type']==22 and d['strs'].get(13): keys[d['strs'][13].lower()].add(nm(w))
T=collections.defaultdict(lambda:[set(),set(),set(),set()]); 
for w,d in W.items():
    if d['type'] in(M.CREA,CH,PO,DO,SW) or not said(d['name']): continue
    dr={x:c for x,c in M.dropper.get(w,{}).items() if c>=.01}
    g=spots.get(w,()) ; c=M.chest.get(w,())
    if not(dr or g or c or nm(w) in hands): continue
    e=T[nm(w)]
    # (What's in a chest doesn't lie there.)
    g=set(g)-{p for x in c for p in spots[x]}
    e[0]|={nm(x) for x in dr}; e[1]|=g; e[2]|=set(c); e[3]|=hands.get(nm(w),set())
L=[]
for n,(dr,g,c,h) in T.items():
    ch=[]
    for x in c: ch+=['%s=%s'%(nm(x),pt(p)) for p in thin(spots[x],2,3)]
    # a thing lying in hundreds of places is no quest's
    gr=thin(g,3,8)
    if not(dr or gr or ch or h): continue
    L.append('%s\t%s\t%s\t%s\t%s\t%s'%(n.lower(),n,';'.join(sorted(dr)[:12]),';'.join(pt(p) for p in gr),';'.join(sorted(ch)[:12]),';'.join(sorted(h)[:6])))
save('facts_items.txt',L)
O=collections.defaultdict(lambda:[set(),set(),set()])
for w,d in W.items():
    if w not in spots: continue
    t=d['type']; lock=(d['strs'].get(12) or '').lower()
    kind={SW:'switch',CH:'chest',DO:'door'}.get(t)
    if kind is None:
        if t in(M.CREA,PO,22,6,2,35,3) or d['ints'].get(1) in(1,2,4,8,256,32768): continue
        # Stuck in place, and something to use: a book on its stand, an altar, a crystal.
        if not d['bools'].get(1): continue
        kind='thing'
    if kind=='door' and not lock: continue
    if kind in('switch','thing','chest') and not (said(d['name']) or lock): continue
    e=O[(nm(w),kind,lock if kind!='switch' else '')]; e[0]|=spots[w]; e[1]|=keys.get(lock,set()) if lock else set()
L=[]
for (n,k,_l),(g,ky,_) in O.items():
    if len(n)<3: continue
    L.append('%s\t%s\t%s\t%s\t%s'%(n.lower(),n,k,';'.join(sorted(ky)[:4]),';'.join(pt(p) for p in thin(g,8,45))))
save('facts_objects.txt',L)
# Doors no hand or key of yours opens, but a lever or a button somewhere: "door's place|lever=its place;...".
import glob
f={}
for root in M.LROOTS:
    for p in glob.glob(root+'/*.sql'): f[os.path.basename(p)[:4].upper()]=p
L=[]
for b,p in sorted(f.items()):
    t=open(p,encoding='utf-8',errors='replace').read(); g={}; by={}
    for m in re.finditer(r"\((0x[0-9A-Fa-f]+),\s*(\d+),\s*(0x[0-9A-Fa-f]+),\s*([-\d.eE]+),\s*([-\d.eE]+),\s*([-\d.eE]+),",t):
        g[m[1].lower()]=(int(m[2]),(int(m[3],16),float(m[4]),float(m[5]),float(m[6])))
    for a,c in re.findall(r"\((0x[0-9A-Fa-f]+), (0x[0-9A-Fa-f]+), '",t):
        a,c=g.get(a.lower()),g.get(c.lower())
        if not a or not c or a[0] not in W or c[0] not in W or W[c[0]]['type'] not in(10,24,26): continue
        d=W[a[0]]
        if d['type']==19 and (d['ints'].get(16)==1 or d['bools'].get(3)) and (W[c[0]]['type']!=10 and not re.search(r'trap',nm(c[0]),re.I) or nm(c[0]) in('Lock','Lever Box','Security Station')): by.setdefault(a[1],[]).append('%s=%s'%(nm(c[0]),pt(c[1])))
    for a,l in by.items(): L.append('%s|%s'%(pt(a),';'.join(sorted(set(l))[:6])))
save('levers.txt',L)
print(len(L),'doors worked by levers'); print(collections.Counter(k for _,k,_l in O))
