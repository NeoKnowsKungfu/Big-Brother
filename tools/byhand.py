# Quest steps written from each wiki walkthrough where mkchains can't work them out (byhand.txt: a step a line, no places), with
# the places filled in from the ACE world data and every name checked against it. byhand.read() answers { title: steps };
# run by itself it prints what doesn't fit. "#0136" after a name: the landblock meant.
import re, sys, collections, os
K=sys.modules['__main__']
if not hasattr(K,'solve'): import mkchains as K
QD=K.QD
M,W,spots,NAME,NM=K.M,K.W,K.spots,K.NAME,K.NM
IDX={f[1]:f for f in M.idx}
def cands(name):
    n=M.norm(name).strip(); ws=[w for w in K.names.get(n,()) if w in spots]
    if not ws:
        ws=[w for w in spots if w in W and n in NM(w)]
        if len({NM(w) for w in ws})>1:
            s=[w for w in ws if NM(w).startswith(n)]; ws=s or ws
    return ws
PL=lambda p:'?' if p is None else K.placed('0x%08X %.2f %.2f %.2f'%p)
SKIP={'5652','5756','5766'}
blk=lambda p:'%04X'%(p[0]>>16)
INCHEST={}
for l in open(QD+'facts_items.txt',encoding='utf8'):
    f=l.rstrip('\n').split('\t')
    if len(f)>4 and f[4] and not f[3]:
        INCHEST[f[0]]=[(x.rsplit('=',1)[0],x.rsplit('=',1)[1]) for x in f[4].split(';') if '=' in x]
def thing(n):
    n=M.norm(n).strip(); return n in K.names or any(n in x for x in K.names)
def place(name,hint,near,q,kind,warn):
    "where: the landblock asked for, else one the other steps are in, else nearest the write-up's coordinates"
    ws=cands(name)
    if kind=='foe': ws=[w for w in ws if M.foe(w)] or ws
    if kind=='npc': ws=[w for w in ws if not M.foe(w) or K.BYW.get(w)] or ws
    ps=sorted({p for w in ws for p in spots[w]})
    if not ps: warn('no place for '+name); return None
    if hint:
        h=[p for p in ps if blk(p)==hint]
        if not h: warn('%s is not in %s: %s'%(name,hint,sorted({blk(p) for p in ps})[:8])); return None
        return h[0]
    bs={blk(p) for p in ps}
    if len(bs)==1: return ps[0]
    got=[p for p in ps if blk(p) in near]
    if got and len({blk(p) for p in got})==1: return got[0]
    best=[]
    for p in (got or ps):
        c=M.co(p) if p[0]&0xffff<0x100 or True else None
        if c and q.cs: best.append((min((c[0]-a)**2+(c[1]-b)**2 for a,b in q.cs),p))
    if best:
        best.sort(key=lambda x:(x[0],str(x[1])))
        if best[0][0]<2.5: return best[0][1]
    if len(bs)>8: return None
    warn('which %s? %s'%(name,sorted(bs)[:12])); return ps[0]
def read(show=None,say=None):
    out=collections.OrderedDict(); t=None
    for l in open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'byhand.txt'),encoding='utf8'):
        l=l.rstrip()
        if l.startswith('@@'): t=l[2:].strip() if l[2]==' ' else l[2]+l[3:].strip(); out[t]=[]
        elif t and l.strip() and l[0]!='#': out[t].append(l)
    res=collections.OrderedDict()
    for t,ls in out.items():
        if show and not any(s.lower() in t.lower() for s in show): continue
        base=t.lstrip('<>').split(' / ')[0]
        def warn(m,t=t):
            if say: say(t,m)
        if base not in IDX: warn('NO SUCH QUEST'); continue
        q=K.Quest(IDX[base]); done=[]; near=set(re.findall(r'#([0-9A-F]{4})\b',' '.join(ls)))
        for l in ls:
            hm=re.search(r'\s#([0-9A-F]{4})\b',l); hint=hm and hm[1]; body=l.replace(hm[0],'') if hm else l
            m=re.match(r'^((?:try |unless (?:\[[^\]]+\]|\S+) )*)(\w+)(?: (.*))?$',body); pre,op,rest=m[1],m[2],m[3] or ''
            hintw=''
            if ' ~~ ' in rest: rest,hintw=rest.split(' ~~ ',1); hintw=' ~~ '+hintw
            lk=re.match(r'(.+) @ LOCK (\w{4}) (\S+)(?: ([\d.]+))?$',rest)
            if lk:
                # the door or chest with that lock (and the x, where there are two)
                g=[p for w in spots if w in W and (W[w]['strs'].get(12) or '').lower()==lk[3] for p in spots[w] if blk(p)==lk[2] and (not lk[4] or abs(p[1]-float(lk[4]))<.3)]
                if len(g)!=1: warn('lock %s: %d of them'%(lk[3],len(g)))
                near.add(lk[2]); last='@ '+PL(sorted(g)[0]) if g else ''; done.append(pre+op+' '+lk[1]+' '+last); continue
            if op=='loot' and rest.endswith(' from Chest') and done and ' > Chest @' in done[-1]: done.append(pre+op+' '+rest+' '+last); continue
            if op=='GIVEALL':
                w0,n0=[x.strip() for x in rest.split('>')]; p=place(n0,hint,near,q,'npc',warn)
                done+=['try give %s > %s @ %s'%(re.sub(r'^.*?pickup | @.*','',x),n0,PL(p)) for x in done if 'pickup '+w0 in x]; continue
            ic=re.match(r'(.+) @ IN (.+)$',rest)
            if ic:
                g=[x for x in INCHEST.get(M.norm(ic[2]).strip(),()) if not hint or x[1].startswith(hint)]
                if not g: warn('in no chest: '+ic[2]); continue
                c_,x,y,z=g[0][1].split(); near.add(c_[:4]); done.append(pre+op+' '+ic[1]+' @ 0x%s %s %s %s'%(c_,x,y,z)); continue
            gb=re.match(r'@ BY (.+)$',rest)
            if op=='go' and gb:
                p=place(gb[1],hint,near,q,'any',warn)
                if p: near.add(blk(p)); done.append('go '+PL(p))
                continue
            by=re.match(r'(.+) @ BY (.+)$',rest)
            if by:
                p=place(by[2],hint,near,q,'any',warn); near.add(blk(p)) if p else None
                done.append(pre+op+' '+by[1]+(' @ '+PL(p) if p else '')+hintw); continue
            if ' @ ' in rest or '@giver' in rest or op in('you','recall','wait','have','timer','portal','combine','useitem','tasks','sweep','go','guide'):
                done.append(pre+op+(' '+rest if rest else '')+hintw); 
                for b in re.findall(r'@ 0x([0-9A-F]{4})',rest): near.add(b)
                continue
            if op=='DROPLAST': done.append(l); continue
            if op=='each':
                # each talk Exploration Marker: every one there is, the nearest next
                o2,nm=rest.split(' ',1); mx=re.search(r' \*(\d+)$',nm); nm=nm[:mx.start()] if mx else nm; no=set(re.findall(r' -([0-9A-F]{4})\b',nm)); nm=re.sub(r' -[0-9A-F]{4}\b','',nm); ps=sorted({p for w in cands(nm.split('>')[-1].strip()) for p in spots[w] if blk(p) not in ((SKIP|no) if not hint else no) and (not hint or blk(p)==hint)}); got=[]
                seen=set(); ps=[p for p in ps if not ((blk(p),round(p[1]),round(p[2])) in seen or seen.add((blk(p),round(p[1]),round(p[2]))))]
                if o2=='useitem':
                    # (A ring is many pieces: the middle one of each.)
                    g=collections.OrderedDict(); [g.setdefault(blk(p),[]).append(p) for p in ps]
                    ps=[min(v,key=lambda p:sum((p[1]-x[1])**2+(p[2]-x[2])**2 for x in v)) for v in g.values()]
                cur=ps and ps[0]
                while ps:
                    cur=min(ps,key=lambda p:((M.co(p)[0]-M.co(cur)[0])**2+(M.co(p)[1]-M.co(cur)[1])**2,str(p))); ps.remove(cur); got.append(cur)
                if not got: warn('none of '+nm)
                if o2=='useitem': nm=nm.split(' >')[0]
                done+=['try %s %s%s @ %s'%(o2,nm,' x%d'%(k+1) if o2=='pickup' and k else '',PL(p)) for k,p in enumerate(got[:int(mx[1]) if mx else None])]; continue
            if op=='pickup' and INCHEST.get(M.norm(rest).strip()):
                # (Lying in a chest: out of that.)
                g=[x for x in INCHEST[M.norm(rest).strip()] if not hint or x[1].startswith(hint)]
                if len({x[1][:4] for x in g})!=1: warn('%s is in which chest? %s'%(rest,[x[1][:4] for x in INCHEST[M.norm(rest).strip()]]))
                if g:
                    c,x,y,z=g[0][1].split(); near.add(c[:4]); done.append('%sloot %s from %s @ 0x%s %s %s %s%s'%(pre,rest,g[0][0],c,x,y,z,hintw)); continue
            tgt=rest; kind='npc'
            if op in('give','useon'):
                a,tgt=[x.strip() for x in rest.split('>')]; a=re.sub(r' x\d+$','',a)
                if not thing(a): warn('no such thing: '+a)
                if op=='give':
                    ws=set(cands(tgt)); take={NM(i) for w in ws for i in [e.item for e in K.BYW.get(w,()) if e.item]+[x for e in K.BYW.get(w,()) for x,_ in e.takes]}
                    if ws and M.norm(a).strip() not in take: warn('%s is not known to take %s'%(tgt,a))
            elif op in('collect','loot','grab'):
                mm=re.match(r'(.+?) x(\d+) from (.+)$',rest) or re.match(r'(.+?)()? from (.+)$',rest)
                if mm:
                    it,tgt=mm[1],mm[3]; kind='foe'
                    if op=='collect' and not mm[2]: rest='%s x1 from %s'%(it,tgt)
                    ii=K.names.get(M.norm(it).strip(),())
                    if not ii:
                        if not thing(it): warn('no such thing: '+it)
                    elif op=='collect':
                        n=M.norm(tgt).strip(); dr={NM(x) for i in ii for x in M.dropper.get(i,{})}
                        if not any(n in d for d in dr): warn('%s is not dropped by %s but %s'%(it,tgt,sorted(dr)[:6]))
                        ok=[w for i in ii for w in M.dropper.get(i,{}) if n in NM(w) and w in spots]
                        if ok:
                            ps=sorted({p for w in ok for p in spots[w]}); h=[p for p in ps if blk(p)==hint] if hint else None
                            g=h or [p for p in ps if blk(p) in near] or None
                            if not g:
                                by=sorted((min([(M.co(p)[0]-a)**2+(M.co(p)[1]-b)**2 for a,b in q.cs] or [9e9]),p) for p in ps)
                                g=[by[0][1]]
                                if by[0][0]>9 and len({blk(p) for p in ps})>8: done.append(pre+op+' '+rest+hintw); continue
                                if by[0][0]>9 and len({blk(p) for p in ps})>1: warn('%s: which place? %s'%(tgt,sorted({blk(p) for p in ps})[:10]))
                            near.add(blk(g[0])); done.append(pre+op+' '+rest+' @ '+PL(g[0])+hintw); continue
            elif op in('kill','task'):
                tgt=re.sub(r' x\d+$','',rest); kind='foe'
            elif op=='talk': tgt=rest.split(' ! ')[0]
            p=place(tgt,hint,near,q,kind,warn)
            if p: near.add(blk(p))
            done.append(pre+op+' '+rest+(' @ '+PL(p) if p else '')+hintw)
        # (What you have to bring is asked for before setting out, not at the far end.)
        res[t]=[l for l in done if l.startswith('have ')]+[l for l in done if not l.startswith('have ')]
    return res
if __name__=='__main__':
    bad=collections.OrderedDict(); a=sys.argv[1:]; n=int(a.pop(0)[1:]) if a and re.match(r'-\d+$',a[0]) else None
    r=read(a or None,lambda t,m:bad.setdefault(t,[]).append(m))
    for t,ms in (list(bad.items())[-n:] if n else bad.items()): print(t); print('\n'.join('   '+m for m in dict.fromkeys(ms)))
    print(len(r),'quests,',len(bad),'with something to look at')
