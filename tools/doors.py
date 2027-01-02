# The doors and chests in every dungeon the quests' steps go into (made.txt, scripts.txt): which are locked, what opens each
# (a key that is dropped, lies or is in a chest there; a lever; one the steps get first; a key from elsewhere the steps leave
# out; lockpicks only), and what doesn't add up. python3 doors.py [quest words]: prints that.
import re, sys, collections, os
import mkchains as K
M,W,spots,NAME,NM,QD=K.M,K.W,K.spots,K.NAME,K.NM,K.QD
KEYS=K.KEYS
block=lambda p: p[0]>>16
LEV=collections.defaultdict(list)
for l in open(QD+'levers.txt',encoding='utf8'):
    m=re.match(r'([0-9A-F]{4})([0-9A-F]{4}) (\S+) (\S+) (\S+)\|',l)
    if m: LEV[int(m[1],16)].append((float(m[3]),float(m[4]),float(m[5])))
INCH=collections.defaultdict(set); CH=collections.defaultdict(list)
for w in W:
    for a,b,c,sh in W[w]['make']:
        if b in W and w in spots and W[w]['type']==20:
            for p in spots[w]: INCH[b].add(block(p)); CH[b].append((w,p))
LOCKED=collections.defaultdict(list)
for w in spots:
    if w in W and W[w]['type'] in (19,20) and W[w]['bools'].get(3):
        for p in spots[w]: LOCKED[block(p)].append((w,p))
def how(w,p):
    "what opens it: (kind, key names)"
    b=block(p); code=(W[w]['strs'].get(12) or '').lower()
    if any(abs(x-p[1])<3 and abs(y-p[2])<3 and abs(z-p[3])<4 for x,y,z in LEV[b]): return 'lever',[]
    ks=KEYS.get(code,[])
    if not ks: return 'picks',[]
    here=[k for k in ks if any(block(q)==b for d in M.dropper.get(k,{}) for q in spots.get(d,())) or any(block(q)==b for q in spots.get(k,())) or b in INCH.get(k,())]
    return ('here' if here else 'away'), [NAME(k) for k in (here or ks)]
def quests():
    for f in ('scripts.txt','made.txt'):
        t=None; seen=set()
        for l in open(QD+f,encoding='utf8'):
            l=l.rstrip('\n')
            if l.startswith('@@ '):
                if t: yield t,ls
                t=l[3:]; ls=[]
            elif t and l and l[0]!='#': ls.append(l)
        if t: yield t,ls
def src(k,b):
    "where a key is, in that dungeon; else who has it elsewhere"
    pt=lambda p:'%08X %s %s %s'%(p[0],*('%g'%round(v,1) for v in p[1:]))
    # (What's in a chest doesn't lie there.)
    chests=sorted({(w,p) for w in M.chest.get(k,()) for p in spots.get(w,())})
    o=['L@'+pt(p) for p in sorted(set(spots.get(k,()))-{p for _,p in chests}) if block(p)==b][:2]
    o+=['C:%s@%s'%(NAME(w),pt(p)) for w,p in chests if block(p)==b][:2]
    for d in M.dropper.get(k,{}):
        ps=sorted(p for p in spots.get(d,()) if block(p)==b)
        if ps: o.append('M:%s@%s'%(NAME(d),pt(ps[0])))
    if not o:
        o=['A:'+n for n in sorted({NAME(d) for d in M.dropper.get(k,{}) if d in spots})[:2]]+['G:'+n for n in sorted({NAME(w) for w,es in K.BYW.items() for e in es if any((x[0] if isinstance(x,tuple) else x)==k for x in e.gives)})[:2]]
    return o[:5]
def write():
    "questdata/locks.txt: every locked door indoors: its place|what Lockpick it takes|its keys, and where they are"
    L=[]
    for b in sorted(LOCKED):
        for w,p in LOCKED[b]:
            if W[w]['type']!=19 or p[0]&0xffff<0x100: continue
            kind,_=how(w,p)
            if kind=='lever': continue
            code=(W[w]['strs'].get(12) or '').lower(); ks=KEYS.get(code,[])
            if code=='masterkey': ks=[k for k in ks if any(x[0]!='A' and x[0]!='G' for x in src(k,b))]
            r=W[w]['ints'].get(38) or 0
            if r>=9000: r=0
            if not r and not ks: continue
            by=collections.OrderedDict()
            for k in ks: by.setdefault(NAME(k),[]).extend(x for x in src(k,b) if x not in by.get(NAME(k),[]))
            L.append('%08X %g %g %g|%d|%s'%(p[0],round(p[1],1),round(p[2],1),round(p[3],1),r,';'.join('%s=%s'%(n,','.join(s[:4])) for n,s in list(by.items())[:4])))
    L=sorted(set(L)); open(QD+'locks.txt','w',encoding='utf8').write('# Locked doors: place|Lockpick it takes|keys and where (L lies, C chest, M monster, there; A monster, G person, elsewhere). From the ACEmulator world data (AGPL-3.0), by tools/doors.py.\n'+'\n'.join(L)+'\n'); print('locks.txt',len(L),os.path.getsize(QD+'locks.txt'))
if __name__=='__main__':
    if '--write' in sys.argv: write(); sys.exit()
    words=[a.lower() for a in sys.argv[1:]]; n=collections.Counter(); odd=[]; blocks=set()
    for t,ls in quests():
        if words and not any(x in t.lower() for x in words): continue
        got=' '.join(re.sub(r' @ .*','',l) for l in ls).lower(); seen=set()
        for l in ls:
            for c in re.findall(r'0x([0-9A-F]{4})([0-9A-F]{4})',l):
                if int(c[1],16)>=0x100: seen.add(int(c[0],16))
        for b in sorted(seen):
            blocks.add(b)
            for (w,p) in LOCKED[b]:
                k,names=how(w,p)
                if k=='away' and any(x.lower() in got for x in names): k='steps'
                n[k,W[w]['type']]+=1
                if k in('away',): odd.append((t,'%04X'%b,NAME(w),'%.0f %.0f %.0f'%p[1:],sorted(set(names))[:5]))
    print(len(blocks),'dungeons',dict(n))
    g=collections.OrderedDict()
    for t,b,nm,at,ks in odd: g.setdefault((b,nm,tuple(ks)),[set(),[]]); g[b,nm,tuple(ks)][0].add(t); g[b,nm,tuple(ks)][1].append(at)
    for (b,nm,ks),(ts,ats) in g.items(): print(b,nm,'x%d'%len(set(ats)),sorted(set(ats))[0],'|',', '.join(ks),'|',', '.join(sorted(ts))[:160])
