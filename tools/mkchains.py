# Works every quest out from its reward back to its start, over what the ACEmulator world data (AGPL-3.0) says each person
# does: what they ask of you (an item, a quest stamp, a count of kills), take, hand you and stamp. The wiki's walkthrough says
# which people, things and places the quest is about, and in what order. A step that's missing is a plan that fails, never a
# script that stops short. mkchains.plan_all() answers { title: (steps, grade, notes) }; run by itself it prints the audit.
import re, collections, glob, os, sys
if os.environ.get('PYTHONHASHSEED')!='0':
    # (The same file each time it's run.)
    os.environ['PYTHONHASHSEED']='0'; os.execv(sys.executable,[sys.executable]+sys.argv)
import mkworld as M
W,I,Q,spots,QD=M.W,M.I,M.Q,M.spots,M.QD
norm,has,coords,pick,at,dung=M.norm,M.has,M.coords,M.pick,M.at,M.dung
sys.setrecursionlimit(5000)
REW={2,62,49,113,34,27,28,29,47,50,56}
NAME=lambda w:W[w]["name"].strip()
NM=lambda w:M.norm(W[w]["name"]).strip()
qn=lambda s:s.split('@')[0].split('#')[0].strip().lower()

# What the weenies' files say that mkworld doesn't keep: an item made by use.
def created():
    out={}
    for r in M.WROOTS:
        for p in glob.glob(r+'/**/*.sql',recursive=True):
            t=open(p,encoding='utf-8',errors='replace').read()
            m=re.search(r"INSERT INTO `weenie_properties_d_i_d` .*?;",t,re.S)
            m=m and re.search(r"\((\d+),\s*38,\s*(\d+)\)",m[0])
            if m: out[int(m[1])]=int(m[2])
            else:
                k=re.match(r'(\d+)\s',os.path.basename(p))
                if k: out.pop(int(k[1]),None)
    return out
import pickle
# Creatures of the open land: which square of which landblock (the height isn't told).
def roam():
    E=collections.defaultdict(set); f={}
    for r in ('/base/Database/3-Core/1 RegionDescExtendedData/SQL','/patches/Database/Patches/1 RegionDescExtendedData'):
        for p in glob.glob(M.ACE+r+'/*.sql'): f[os.path.basename(p)[:4].upper()]=p
    for b,p in f.items():
        for w,x,y in re.findall(r"\(0x[0-9A-Fa-f]+, (\d+), (\d+), (\d+),",open(p,encoding='utf-8',errors='replace').read()):
            E[int(w)].add((int(b,16)<<16|int(x)*8+int(y)+1,int(x)*24+12.0,int(y)*24+12.0,-9999.0))
    return dict(E)
_c=os.environ.get('BB_CACHE','/tmp/mkworld.pkl')+'.chains'
if os.path.exists(_c): CREATE,RECIPE,ROAM=pickle.load(open(_c,'rb'))
else:
    CREATE=created(); RECIPE=collections.defaultdict(set)
    _f={}
    for g in ('/base/Database/3-Core/4 CraftTable/SQL/**/*.sql','/patches/Database/Patches/4 CraftTable/**/*.sql'):
        for p in glob.glob(M.ACE+g,recursive=True): _f[os.path.basename(p).split()[0]]=p
    for f in _f.values():
        t=open(f,encoding='utf-8',errors='replace').read()
        m=re.search(r"INSERT INTO `recipe` \(.*?VALUES \(\d+, \d+, (\d+), (\d+), \d+, (\d+)",t,re.S)
        if not m or int(m[3])==0: continue
        for a,b in re.findall(r"\(\d+, (\d+) /\*.*?\*/, (\d+) /\*",t[t.find('INSERT INTO `cook_book`'):]): RECIPE[int(m[3])].add((int(a),int(b),int(m[1])))
    RECIPE=dict(RECIPE); ROAM=roam(); pickle.dump((CREATE,RECIPE,ROAM),open(_c,'wb'))
# Where those with no place of their own roam. (Of one with a place, that's the surer.)
_n=collections.defaultdict(set)
for g,ps in ROAM.items():
    for k in M.kids(g): _n[k]|=ps
_placed={W[w]['name'] for w in spots if w in W}
for w,ps in _n.items():
    if w in W and W[w]['type']==M.CREA and M.foe(w) and W[w]['name'] not in _placed:
        spots[w]=ps
        for a,b,c,sh in W[w]['make']:
            if b and a in(1,8,9,2,10): M.dropper[b][w]=1.0 if a in(1,2) and sh in(0,1) else (sh or 1.0)
        for k in(45,46,47):
            q=W[w]['strs'].get(k)
            if q: M.killers[q.lower().split('@')[0]].add(w)
TOWN=[]
for l in open(QD+'../places.txt',encoding='utf8'):
    f=l.rstrip('\n').split('\t')
    if len(f)>5 and f[2]=='Town' and len(f[0])>4:
        m=re.match(r'(\S+) (\S+)$',f[5])
        if m: TOWN.append((f[0],(float(m[1]),float(m[2]))))

# What comes of doing something to someone: every way it can go, as (asked, given, taken, stamped, paid).
OK={21:(12,13),30:(12,13),20:(12,13),58:(12,13),60:(12,13),59:(33,34),51:(27,28),80:(12,13),79:(12,13)}
TEST={35,36,37,38,39,40,41,42,43,44,45,46,71,75,76}
BITS={102,103}
def bitof(a): return a[5] or 0
_memo={}
def ways_of(d,e,depth=0,seen=()):
    "the outcomes of an emote: a list of (conds, effects)"
    got=_memo.get(id(e))
    if got is None:
        _memo[id(e)]=[((),())]          # (Asked for again from inside itself: nothing more comes of it.)
        got=_memo[id(e)]=_ways(d,e,depth,seen)
    return got
def _ways(d,e,depth,seen):
    outs=[((),())]
    for a in e[3]:
        k,msg,it,nums=a[0],a[1],a[3],a[4]
        more=None
        if k in OK and msg:
            q=qn(msg)
            good,bad=OK[k]
            g=M.sets_of(d,good,msg); b=M.sets_of(d,bad,msg)
            if k==30:
                lo=nums and nums[0]; lo=int(lo) if lo and lo.lstrip('-').isdigit() else 1
                yes=('solves',q,max(1,lo))
            elif k in(51,59): yes=None
            else: yes=('has',q)
            more=[]
            for n in g:
                for c,f in ways_of(d,n,depth+1,seen): more.append((((yes,) if yes else ())+c,f))
            for n in b:
                for c,f in ways_of(d,n,depth+1,seen): more.append((((('not',q) if k!=30 else ('fail',30)),)+c,f+((('stamp',q),) if k in(20,60) else ())))
            if not g and not b: more=None
            if k in(20,60) and more is None: more=[((),(('stamp',q),))]
        elif k in BITS and msg:
            good,bad=(12,13)
            q=qn(msg)+'#'+str(bitof(a)); g=M.sets_of(d,good,msg); b=M.sets_of(d,bad,msg)
            if k==103: g,b=b,g
            more=[((('has',q),)+c,f) for n in g for c,f in ways_of(d,n,depth+1,seen)]+[((('not',q),)+c,f) for n in b for c,f in ways_of(d,n,depth+1,seen)]
            if not g and not b: more=None
        elif k in TEST and msg:
            g=M.sets_of(d,22,msg); b=M.sets_of(d,23,msg)
            more=[]
            for n in g:
                for c,f in ways_of(d,n,depth+1,seen): more.append((((('own',it[0],max(1,it[1])),) if k==76 and it else ())+c,f))
            for n in b:
                for c,f in ways_of(d,n,depth+1,seen): more.append(((('fail',k),)+c,f))
            if not g and not b: more=None
        elif k==67 and msg:
            g=M.sets_of(d,32,msg); more=[x for n in g for x in ways_of(d,n,depth+1,seen)] or None
        if more is not None: 
            outs=[(c+c2,f+f2) for c,f in outs for c2,f2 in more]
            outs=sorted(dict.fromkeys(outs),key=lambda o:sum(1 for x in o[0] if x[0] in('has','solves','own')))[:220]
            continue
        eff=None
        if k==3 and it: eff=('give',it[0],max(1,it[1]))
        elif k==74 and it: eff=('take',it[0],abs(it[1]) or 1)
        elif k in(22,61,81,70) and msg: eff=('stamp',qn(msg))
        elif k==106 and msg: eff=('stamp',qn(msg)+'#'+str(bitof(a)))
        elif k==33 and msg: eff=('stamp',qn(msg))
        elif k in(31,) and msg: eff=('erase',qn(msg))
        elif k in REW: eff=('pay',k)
        elif k in(14,19,99,100): eff=('spell',k)
        if eff: outs=[(c,f+(eff,)) for c,f in outs]
    return outs

class Ev: 
    __slots__=('w','how','item','conds','gives','takes','stamps','erases','pays','n','nots','moves')
EV=[]; DUMB=[]     # (DUMB: takes a thing and gives nothing for it, as a guard who opens a door.)
def add(w,how,item,c,f):
    e=Ev(); e.w,e.how,e.item=w,how,item
    nots={x[1] for x in c if x[0]=='not'}; e.nots=nots; e.moves=any(x[0]=='spell' for x in f)
    # (Asked both ways on one path: can't be.)
    if any(x[0] in('has','solves') and x[1] in nots for x in c): return
    e.conds=tuple(dict.fromkeys(x for x in c if x[0] in('has','solves','own'))); e.n=len(nots)+3*sum(1 for x in c if x[0]=='fail')
    # (Several bits asked for at once: each its own.)
    cs=[]
    for x in e.conds:
        m=x[0]=='has' and re.match(r'(.*)#(\d+)$',x[1])
        if m and int(m[2])&(int(m[2])-1): cs+=[('has','%s#%d'%(m[1],1<<k)) for k in range(32) if int(m[2])>>k&1]
        else: cs.append(x)
    e.conds=tuple(dict.fromkeys(cs))
    e.gives=[x[1:] for x in f if x[0]=='give' and x[1] in W]; e.takes=[x[1:] for x in f if x[0]=='take' and x[1] in W]
    e.stamps={x[1] for x in f if x[0]=='stamp'}; e.erases={x[1] for x in f if x[0]=='erase'}; e.pays=any(x[0]=='pay' for x in f)
    if how=='give' and not any(x[0]==item for x in e.takes) : e.takes.append((item,1))
    if how=='show' and not any(x[0]==item for x in e.takes) and not(e.gives or e.stamps or e.pays): return
    if e.gives or e.stamps or e.pays: EV.append(e)
    elif how=='give': DUMB.append(e)
SKIPT={7}
for w,d in W.items():
    if w not in spots or not d['emotes'] or d['type'] in SKIPT: continue
    if d['type']==M.CREA and M.foe(w): continue
    for e in M.sets_of(d,7):
        for c,f in ways_of(d,e): add(w,'talk' if d['type'] in(10,12) else 'use',None,c,f)
    for e in M.sets_of(d,6):
        if e[1] in W:
            for c,f in ways_of(d,e): add(w,'give',e[1],c,f)
    for e in M.sets_of(d,1):
        if e[1] in W:
            for c,f in ways_of(d,e): add(w,'show',e[1],c,f)
for w,d in W.items():
    if w in spots and d['type']==M.CREA and M.foe(w):
        for e in M.sets_of(d,3):
            for c,f in ways_of(d,e): add(w,'kill',None,c,f)
# A portal that stamps you as you take it.
for w,d in W.items():
    if w in spots and d['type']==7 and d['strs'].get(33):
        e=Ev(); e.w,e.how,e.item,e.conds,e.gives,e.takes,e.erases,e.pays,e.n=w,'portal',None,(),[],[],set(),False,0; e.nots,e.moves=set(),True; e.stamps={qn(d['strs'][33])}
        if d['strs'].get(37): e.conds=(('has',qn(d['strs'][37])),)
        EV.append(e)
for w,i in CREATE.items():
    if w in spots and i in W and W[w]['type']!=M.CREA and W[w]['bools'].get(1):
        e=Ev(); e.w,e.how,e.item,e.conds,e.gives,e.takes,e.stamps,e.erases,e.pays,e.n=w,'use',None,(),[(i,1)],[],set(),set(),False,0; e.nots,e.moves=set(),False; EV.append(e)
GIVES=collections.defaultdict(list); STAMPS=collections.defaultdict(list); BYW=collections.defaultdict(list)
for e in EV:
    for i,_ in e.gives: GIVES[i].append(e)
    for q in e.stamps: STAMPS[q].append(e)
    BYW[e.w].append(e)
# Counted for a kill task, whether the data places them or not.
COUNTED=collections.defaultdict(set)
for w,d in W.items():
    for k in(45,46,47):
        if d['strs'].get(k): COUNTED[qn(d['strs'][k])].add(w)
# Stamped as it's picked up.
PICK=collections.defaultdict(set)
for w,d in W.items():
    q=d['strs'].get(33)
    if q and d['type'] not in(M.CREA,7,20): PICK[qn(q)].add(w)
_who=collections.defaultdict(set)
for e in EV+DUMB:
    if e.item: _who[NM(e.item)].add(NM(e.w))
for e in DUMB:
    if len(_who[NM(e.item)])==1: BYW[e.w].append(e)
DUMB=set(map(id,DUMB))
TAKEN=collections.defaultdict(set)
for e in EV:
    for i,_ in e.takes: TAKEN[i].add(e.w)
    if e.item: TAKEN[e.item].add(e.w)
TAKES_OF=collections.defaultdict(set)
for i,ws in TAKEN.items():
    for w in ws: TAKES_OF[w].add(NM(i))
MAYBE=re.compile(r"\b(if|optional|optionally|either|instead|exchange|trade|undesired|unwanted|can also|alternatively|may)\b|you can ")
def told(q,e):
    "whether its write-up says outright to hand it to them"
    # (By the first name alone, too, and the thing by its last words: "Give the Last Testament to Devana back in Zaikhal". A
    # Trade Note paid for it is no "trade".)
    a,b=NM(e.w),NM(e.item); short=a.split(',')[0]; first=a.split()[0]; last=' '.join(b.split()[1:])
    if first in TITLES or len(first)<5: first=None
    for l in q.lines:
        l=re.sub(r'trade notes?','',l)
        if MAYBE.search(l): continue
        if (has(l,a)>=0 or len(short)>5 and has(l,short)>=0) and has(l,b)>=0: return True
        # (The short names only where it's plainly handed over: the thing, then whom to.)
        i=has(l,b) if has(l,b)>=0 else has(l,last) if b.split()[0].endswith("'s") and ' ' in last else -1
        if first and i>=0 and has(l,first)>i and re.search(r'\b(give|hand|take|bring|deliver|return|present)\b',l[:i]): return True
    return False
TITLES={'olthoi','academy','agent','captain','master','guard','royal','ancient','lady','lord','queen','king','scout','collector','town','society','nuhmudira','elder','archmage','brother','sister','the','sergeant','commander','general','professor','aetherium','ivory','arcanum'}
def spoils(q,e):
    "its own reward handed on, for something else you may rather have: yours to choose"
    if not e.item: return False
    a,b=NM(e.w),NM(e.item)
    if any(has(l,b)>=0 and re.search(r"(don't|do not) want|rather have|undesired|unwanted",l) and has(l,a)>=0 for l in q.lines): return True
    return len(b)>5 and has(q.rew,b)>=0 and any(g.pays for g in GIVES.get(e.item,())) and not told(q,e)
def bare_title(q): return re.sub(r'\s+',' ',re.sub(r'\b(quest|the)\b|\(.*?\)',' ',q.title.lower())).strip()
names=collections.defaultdict(list)
for w,d in W.items():
    if len(d['name'])>=4: names[norm(d['name'])].append(w)
STOP={'portal','door','chest','corpse','gate','lever','key','note','book','letter','stone','crystal','surface','guard','sword','dagger','head','tooth','statue','town crier','lifestone'}

class Quest:
    def __init__(s,f):
        s.id,s.title=int(f[0]),f[1]; raw=M.walk.get(s.id,'')
        s.text=norm(raw+' '+f[6]+' '+f[7]+' '+f[9]+' '+f[1]); s.cs=coords(s.text); s.cs=s.cs or [c for n,c in TOWN if has(s.text,n)>=0]; s.flags={x.lower() for x in f[12].split(',') if x}
        s.start=norm(re.sub(r'\(.*?\)','',f[6])); s.giver=None; s.pos={}; s.home={}; s.place=f[8]; s.rew=norm(f[10])
        s.lines=[norm(l) for l in raw.split('\n') if l.strip()]
        toks=re.findall(r"[^\s.,:;()\[\]\"•]+",s.text); grams=set()
        for n in range(1,9):
            for k in range(len(toks)-n+1):
                g=' '.join(toks[k:k+n]); grams.add(g)
                if g.endswith("'s"): grams.add(g[:-2])
                if g.endswith('s'): grams.add(g[:-1])
                if g.endswith('men'): grams.add(g[:-3]+'man')
                if g.endswith('ies'): grams.add(g[:-3]+'y')
                if g.endswith('ves'): grams.add(g[:-3]+'f')
                if g.endswith('es'): grams.add(g[:-2])
        s.names={g for g in grams if g in names}
        s.said={w for g in s.names for w in names[g]}
        # (A name is written as one: "The Master" isn't "the master", nor Death a cause of it.)
        caps=set(re.findall(r"[A-Z][\w'\-]*",(raw+' '+f[6]+' '+f[7]+' '+f[10]+' '+f[1]).replace('\u2019',"'")))
        caps|={c[:-2] for c in caps if c.endswith("'s")}|{c[:-1] for c in caps if c.endswith('s')}|{c[:-3]+'man' for c in caps if c.endswith('men')}|{c[:-3]+'y' for c in caps if c.endswith('ies')}|{c[:-2] for c in caps if c.endswith('es')}|{c[:-3]+'f' for c in caps if c.endswith('ves')}
        rawn=' '+re.sub(r'\s+',' ',(raw+' '+f[6]+' '+f[10]+' '+f[1]).replace('\u2019',"'"))+' '
        def written(w):
            n=NAME(w); ws=[x for x in re.findall(r"[\w'\-]+",n) if x[0].isupper()]
            if not ws: return True
            if len(ws)==1 or n.lower().startswith('the '): return re.search(r'(?<![\w])'+re.escape(n)+r"(?:s|es|'s)?(?![\w])",rawn) is not None and not (len(ws)==1 and re.search(r'(?:^|[.•:!?] )'+re.escape(n)+' ',rawn) and len(re.findall(re.escape(n),rawn))==1)
            return all(x in caps or x.rstrip('s') in caps for x in ws)
        s.said={w for w in s.said if written(w)}
        s.society='(CH)' in f[6] and '(RB)' in f[6]
        for g in list(names) if False else (): pass
        # (With a comma or the like inside the name.)
        for w in PEOPLE:
            if w not in s.said and re.search(r'[,:.()]',NAME(w)) and has(s.text,NM(w))>=0: s.said.add(w)
        for w in s.said:
            if w in spots and NM(w) and (NM(w) in s.start or s.start and s.start in NM(w)) and any(True for _ in BYW.get(w,())): s.giver=s.giver or w
    def where(s,w):
        p=s.pos.get(w)
        if p is None: p=s.pos[w]=has(s.text,NM(w))
        return p if p>=0 else 10**6
def settle(q):
    m=re.match(r'(\d+) (\S+) (\S+) (\S+)$',q.place or '')
    if not m or q.giver is None: return
    c,x,y=int(m[1]),float(m[2]),float(m[3])
    for w in names[NM(q.giver)]:
        for p in spots.get(w,()):
            if p[0]>>16==c>>16 and abs(p[1]-x)<3 and abs(p[2]-y)<3: q.home[NM(w)]=p; return
PEOPLE=[w for w in BYW if len(NAME(w))>=4]

class Fail(Exception): pass
class Step(tuple):
    "a step that knows what it needs, and what comes of it: things by name, stamps by 'q:' and theirs"
    def __new__(c,t,needs=(),makes=(),nots=(),takes=(),moves=False):
        x=super().__new__(c,t); x.needs,x.makes,x.nots,x.takes,x.moves=set(needs),set(makes),set(nots),set(takes),moves; return x
def asks(i):
    "what an item asks of you before you may take it"
    q=W[i]['strs'].get(37); return ['q:'+qn(q)] if q else []
def one_trip(steps):
    "handed in to the same one again and again with errands between: all of it on one trip, where nothing between needs what came of it"
    st=list(steps)
    def door(x):
        m=re.search(r'0x([0-9A-F]{4})',str(x[-1])); ws=M.ways.get(int(m[1],16),()) if m else ()
        return {'q:'+qn(y[5]) for y in ws if y[5]}
    for i in range(len(st)-1,-1,-1):
        g=st[i]
        if g[0]!='give' or not isinstance(g,Step) or g.moves: continue
        for j in range(i+1,len(st)):
            x=st[j]
            if x[0]=='give' and x[2]==g[2] and x[-1]==g[-1]:
                if j>i+1: st.insert(j-1,st.pop(i))
                break
            if not isinstance(x,Step) or x.moves or x[0] in('task','kill','portal','use') and g.makes: break
            if g.makes&(x.needs|door(x)) or g.nots&x.makes or g.takes&(x.needs|x.makes): break
    return st
class St:
    __slots__=('items','stamps','steps','cost','done','did','won')
    def copy(s):
        n=St(); n.items,n.stamps,n.steps,n.cost,n.done,n.did,n.won=dict(s.items),set(s.stamps),list(s.steps),s.cost,set(s.done),set(s.did),set(s.won); return n
def fresh():
    n=St(); n.items,n.stamps,n.steps,n.cost,n.done,n.did,n.won={},set(),[],0,set(),set(),set(); return n
LIMIT=900
# What's locked, and what opens it.
KEYS=collections.defaultdict(list)
for w,d in W.items():
    if d['strs'].get(13): KEYS[d['strs'][13].lower()].append(w)
def lock(w):
    d=W[w]; c=d['strs'].get(12)
    return c.lower() if c and d['bools'].get(3) and c.lower() in KEYS else None
DOORS=collections.defaultdict(lambda:collections.defaultdict(list))
for w,ps in I.items():
    if w in W and W[w]['type']==19 and lock(w):
        for p in ps: DOORS[p[0]>>16][lock(w)].append((w,p))
class Planner:
    def __init__(s,q): s.q=q; s.calls=0; s.lack=collections.Counter()
    def spot(s,w,ps=None,easy=True):
        if ps is not None:
            # (Not where a quest of its own has to let you in, when they're anywhere else.)
            free={p for p in ps if not dung(p) or (p[0]>>16 in M.open_to or p[0]>>16 in M.blocks) and any(not y[5] for y in M.ways.get(p[0]>>16,[(0,)*6]))}
            return pick(free or ps,s.q.text,s.q.cs,easy)
        # (Of several of one name, the same one all through; the quest's own giver where the quest list has them.)
        k=NM(w); h=s.q.home.get(k)
        if h and (h in spots[w] or any(h in spots[x] for x in names[k])): return (9,h,'',dung(h))
        b=pick(spots[w],s.q.text,s.q.cs)
        if b: s.q.home[k]=b[1]
        return b
    def pen(s,w,n=14): return 0 if w in s.q.said else n
    def sources(s,i):
        out=[]; q=s.q
        for e in GIVES.get(i,()):
            if e.item==i: continue
            out.append((2+s.pen(e.w,16)+(s.pen(e.item,3) if e.item else 0)+2*len(e.conds)+.5*e.n,'ev',e))
        dr={w:c for w,c in M.dropper.get(i,{}).items() if c>=.01}
        if dr:
            said=[w for w in dr if w in q.said]
            out.append((3+(0 if said else 3)+(0 if i in q.said else 5),'drop',said or list(dr)))
        ly=M.lying(i)
        if ly and len(ly)<=40 and W[i]['type']!=20: out.append((2+(0 if i in q.said else 6)+(4 if len(ly)>12 else 0),'lie',ly))
        if M.chest.get(i): 
            cs=[w for w in M.chest[i]]; said=[w for w in cs if w in q.said]
            out.append((3.5+(0 if said else 1)+(0 if i in q.said else 6)+(4 if len(cs)>6 else 0),'chest',said or cs))
        for a,b,sk in RECIPE.get(i,()):
            if a in W and b in W and a!=i and b!=i: out.append((6+s.pen(a,6)+s.pen(b,6)+(4 if sk else 0),'mix',(a,b,sk)))
        if M.shop.get(i):
            v=[w for w in M.shop[i]]; said=[w for w in v if w in q.said]
            out.append((8 if said else 16,'buy',said or v))
        return sorted(out,key=lambda x:x[0])[:7]
    def key(s,t,code,stack):
        "the key of a lock, where the write-up speaks of it: (the plan with it, which)"
        for k in KEYS[code]:
            if k in s.q.said and ('i',k) not in stack:
                try: return s.item(t,k,1,stack),k
                except Fail as x: s.lack['its key: '+NAME(k)]+=1
        return t,None
    def enter(s,st,p,stack):
        "what a place asks before it lets you in, and the keys of its doors"
        t=s.admit(st,p,stack); b=p[0]>>16
        if b not in DOORS or ('b',b) in stack: return t
        # (In the order its write-up comes to the keys. One that a monster in there carries: got, and its door opened, when
        # the door is come to (needs.lua).)
        for code,l in sorted(DOORS[b].items(),key=lambda x:min(s.q.where(k) for k in KEYS[x[0]])):
            if ('door',b,code) in t.done or any(p2[0]>>16==b for k in KEYS[code] for w in M.dropper.get(k,()) for p2 in spots[w]): continue
            t2,k=s.key(t,code,stack|{('b',b)})
            if k is None: continue
            t=t2.copy(); t.done.add(('door',b,code)); t.cost-=(t.cost-st.cost)*.7
            if len(l)==1: t.steps.append(Step(('unlock',NAME(k),NAME(l[0][0]),at(l[0][1])),[NM(k)]))
        return t
    def admit(s,st,p,stack):
        b=p[0]>>16
        if not dung(p) or b in M.blocks and not M.ways.get(b): return st
        ws=M.ways.get(b,[])
        if ws and all(y[5] for y in ws):
            qs=sorted({qn(y[5]) for y in ws})
            last=None
            for x in qs:
                try: return s.stamp(st,x,1,stack)
                except Fail as e: last=e
            st=st.copy(); st.cost+=9; s.lack['way in asks for '+qs[0]]+=1
        return st
    def item(s,st,i,n,stack):
        if st.items.get(i,0)>=n: return st
        s.calls+=1
        if s.calls>LIMIT: raise Fail('too deep')
        if len(stack)>11 or ('i',i) in stack: raise Fail('round and round for '+NAME(i))
        stack=stack|{('i',i)}; best=None; why=None
        for c,k,x in s.sources(i):
            if best and best.cost<=st.cost+c: break
            try:
                if k=='ev': t=s.event(st,x,stack); 
                else:
                    t=st
                    if k=='drop':
                        ps={p for w in x for p in spots[w]}; b=s.spot(None,ps)
                        if not b: raise Fail('nowhere for '+NAME(i))
                        t=s.enter(t,b[1],stack).copy(); blk=b[1][0]>>16
                        here=[w for w in x if any(p[0]>>16==blk for p in spots[w])]
                        c2=M.common({NAME(w) for w in here})
                        if not c2 or len(c2)<4: c2=NAME(max(here,key=lambda w:sum(1 for p in spots[w] if p[0]>>16==blk)))
                        t.steps.append(Step(('collect',NAME(i),n,c2,at(b[1])),asks(i),[NM(i)])); t.cost+=(4 if b[0]<=-1 else 0)
                    elif k=='lie':
                        b=s.spot(None,x); t=s.enter(t,b[1],stack).copy(); near=sorted((p for p in x if p[0]>>16==b[1][0]>>16),key=lambda p:(p[1]-b[1][1])**2+(p[2]-b[1][2])**2+9*(p[3]-b[1][3])**2)
                        if n>len(near): raise Fail('too few of '+NAME(i)+' lie about')
                        for p in near[:n]: t.steps.append(Step(('pickup',NAME(i),at(p)),asks(i),[NM(i)]))
                        t.cost+=(6 if b[0]<=-1 else 0)
                        if n>1: t.cost+=2
                    elif k=='chest':
                        b=s.spot(None,{p for w in x for p in spots[w]}); w=next(w for w in x if b[1] in spots[w])
                        t=s.enter(t,b[1],stack); ky=None
                        if lock(w): t,ky=s.key(t,lock(w),stack)
                        t=t.copy()
                        if ky: t.steps.append(Step(('open',NAME(ky),NAME(w),at(b[1])),[NM(ky)]))
                        t.steps.append(Step(('loot',NAME(i),NAME(w),at(b[1])),asks(i),[NM(i)])); t.cost+=(6 if b[0]<=-1 else 0)
                    elif k=='mix':
                        a,bb,sk=x; t=s.item(s.item(t,a,1,stack),bb,1,stack).copy(); t.items[a]=t.items.get(a,1)-1; t.items[bb]=t.items.get(bb,1)-1
                        t.steps.append(Step(('combine',NAME(a),NAME(bb)),[NM(a),NM(bb)],[NM(i)]))
                    elif k=='buy':
                        b=s.spot(None,{p for w in x for p in spots[w]}); w=next(w for w in x if b[1] in spots[w]); t=t.copy(); t.steps.append(('buy',NAME(i),n,NAME(w),at(b[1])))
                    for q2 in [W[i]['strs'].get(33)] if k in('lie','drop','chest') else []:
                        if q2: t.stamps.add(qn(q2))
                    t.items[i]=t.items.get(i,0)+n
                t.cost=t.cost+c
                if t.items.get(i,0)<1: raise Fail('not got: '+NAME(i))
                if best is None or t.cost<best.cost: best=t
            except Fail as e: why=why or e
        if best is None: raise why or Fail('no source for '+NAME(i))
        if best.items.get(i,0)<n: best.cost+=3
        return best
    def stamp(s,st,q,n,stack):
        if q in COUNTED:
            if ('k',q) in st.done: return st
        elif q in st.stamps and n<=1: return st
        s.calls+=1
        if s.calls>LIMIT: raise Fail('too deep')
        if len(stack)>11 or ('q',q) in stack: raise Fail('round and round for the stamp '+q)
        stack=stack|{('q',q)}; opts=[]
        if q in M.killers:
            ks=M.killers[q]; said=[k for k in ks if k in s.q.said]
            opts.append((3+(0 if said else 24),'kill',(ks,said)))
        elif q in COUNTED and s.q.cs and any(k in s.q.said or set(NM(k).split())&set(s.q.title.lower().split()) for k in COUNTED[q]): opts.append((6,'there',COUNTED[q]))
        for e in STAMPS.get(q,()) if q not in COUNTED else (): opts.append((1+s.pen(e.w)+2*len(e.conds)+.5*e.n,'ev',e))
        for i in PICK.get(q,()): opts.append((2+s.pen(i,6),'pick',i))
        best,why=None,None
        for c,k,x in sorted(opts,key=lambda o:o[0])[:7]:
            if best and best.cost<=st.cost+c: break
            try:
                if k=='ev': t=s.event(st,x,stack)
                elif k=='there':
                    # (Placed by nothing in the data: where the write-up says.)
                    n_,e_=s.q.cs[0]; t=st.copy(); nm=sorted({NAME(w) for w in x})
                    t.steps.append(('task' if n>1 or len(nm)>1 else 'kill',', '.join(nm) if n>1 else nm[0],(n_,e_)))
                elif k=='pick': t=s.item(st,x,1,stack).copy()
                else:
                    ks,said=x; b=s.spot(None,{p for w in ks for p in spots[w]},n<=1 and not(q in M.Q and M.Q[q][2]>1))   # (Many to kill: where most of them are.)
                    if not b: raise Fail('nowhere for the kills of '+q)
                    t=s.enter(st,b[1],stack).copy(); blk=b[1][0]>>16
                    nm=sorted({NAME(w) for w in ks if any(p[0]>>16==blk for p in spots[w])})
                    if n>1 or len(said)>1: nm=(nm+sorted({NAME(w) for w in (said or ks)}-set(nm)))[:12]
                    t.steps.append(('task',', '.join(nm),at(b[1])) if n>1 or q in M.Q and M.Q[q][2]>1 else ('kill',nm[0] if len(nm)==1 else (M.common(nm) or nm[0]),at(b[1])))
                t.stamps.add(q); t.cost+=c
                if q in COUNTED: t.done=t.done|{('k',q)}
                if best is None or t.cost<best.cost: best=t
            except Fail as e: why=why or e
        if best is None: raise why or Fail('nobody stamps '+q)
        return best
    def event(s,st,e,stack):
        key=('e',id(e))
        if spoils(s.q,e): raise Fail('your own reward')
        if key in stack: raise Fail('round')
        if key in st.done: 
            raise Fail('done already')
        stack=stack|{key}; t=st
        b=s.spot(e.w)
        if b is None: raise Fail('nobody knows where '+NAME(e.w)+' is')
        for c in e.conds:
            if c[0]=='has':
                if c[1] in COUNTED and any(x[0]=='solves' and x[1]==c[1] for x in e.conds): continue
                t=s.stamp(t,c[1],1,stack)
            elif c[0]=='solves':
                t=s.stamp(t,c[1],c[2] if c[2]>1 else (M.Q[c[1]][2] if c[1] in M.Q and M.Q[c[1]][2]>1 and c[1] in COUNTED else c[2]),stack)
            else: t=s.item(t,c[1],c[2],stack)
        need=dict(e.takes)
        if e.item and e.how=='show': need.setdefault(e.item,1)
        for i,n in need.items(): t=s.item(t,i,n,stack)
        t=s.enter(t,b[1],stack).copy()
        kind={'give':'give','show':'give','portal':'portal','kill':'kill','use':'use'}.get(e.how,'talk')
        name=(kind,NAME(e.item),NAME(e.w),at(b[1])) if kind=='give' else (kind,NAME(e.w),at(b[1]))
        t.steps.append(Step(name,[NM(x) for x in need]+[('q:'+c[1]) if c[0]!='own' else NM(c[1]) for c in e.conds],[NM(x) for x,_ in e.gives]+['q:'+x for x in e.stamps|e.erases],['q:'+x for x in e.nots],[NM(x) for x in need],e.moves))
        for i,n in e.takes: t.items[i]=t.items.get(i,0)-n
        for i,n in e.gives: t.items[i]=t.items.get(i,0)+n
        t.stamps|=e.stamps; t.stamps-=(e.erases-e.stamps); t.cost+=1; t.done.add(key); t.did.add(namekey(e))
        if e.pays: t.won|={NM(i) for i,_ in e.gives}
        return t

def relevant(q,e):
    "how surely this is the quest's own, 0 for not at all"
    if e.w not in q.said: return 0
    s=0
    if e.item:
        if e.item in q.said: s+=4 if NM(e.item) not in STOP else 1
        else: return 0
    own=[c[1] for c in e.conds if c[0]=='own']
    if own: s+=3*sum(1 for i in own if i in q.said)
    st={c[1] for c in e.conds if c[0]!='own'}|e.stamps
    if st&q.flags: s+=2
    for c in e.conds:
        if c[0]=='solves' and any(k in q.said for k in M.killers.get(c[1],())): s+=4
        elif c[0]=='has':
            if any(x.w in q.said for x in STAMPS.get(c[1],())) or any(i in q.said for i in PICK.get(c[1],())): s+=1.5
            if any(k in q.said for k in M.killers.get(c[1],())): s+=3
    giver=e.w==q.giver or q.start and NM(e.w) in q.start
    if giver: s+=1
    if giver and any(c[0]=='solves' for c in e.conds) and re.search(r'kill|hunt|destroy|slay',q.title.lower()):
        # (The kills by another word of theirs: "odd, glowing Moarsmen".)
        for c in e.conds:
            if c[0]=='solves' and any(has(q.text,x)>=0 for k in COUNTED.get(c[1],()) for x in NM(k).split() if len(x)>4): s+=3; break
    if s>=1 and q.rew and any(len(NAME(i))>5 and has(q.rew,NM(i))>=0 for i,_ in e.gives): s+=2.5 if giver or e.item else 1.5
    return s
def namekey(e):
    own=tuple(sorted(norm(NAME(c[1])) for c in e.conds if c[0]=='own' and c[1] in W))
    kl=tuple(sorted({c[1] for c in e.conds if c[0]=='solves' and c[1] in COUNTED}))
    if kl and not e.item: return (NM(e.w),'kills',kl)
    if e.item and len(e.takes)>1: return (NM(e.w),True,'&'.join(sorted({NM(i) for i,_ in e.takes})))
    return (NM(e.w),e.how in('give','show'),NM(e.item) if e.item else own or tuple(sorted(str(c) for c in e.conds)))
TOWNS={n for n,_ in TOWN}
# (Given by many a quest: no telling which by it.)
COMMON=collections.Counter(x for f in M.idx for x in {re.sub(r'\(.*?\)','',norm(y)).strip() for y in re.split('[\u2022;]',f[10])})
def begin(q,st):
    "spoken to first, whoever starts it, where that counts for something"
    w=q.giver
    if w is None or not W[w]['emotes'] or st.steps[0][0]=='talk' and st.steps[0][1]==NAME(w): return
    if st.steps[0][0]=='give' and st.steps[0][2]==NAME(w): return
    if any(s[0]=='task' for s in st.steps) or any(e.how=='talk' and e.stamps for e in BYW.get(w,())):
        b=Planner(q).spot(w)
        if b: st.steps.insert(0,('talk',NAME(w),at(b[1])))
def things(q):
    "nobody to hand it to: what the quest is named for, or its rewards, got where they are"
    ttl=norm(re.sub(r'\b(quest|the)\b|\(.*?\)',' ',q.title.lower())); ttl=re.sub(r'\s+',' ',ttl).strip(); want=[]
    words=[x for x in re.split(r'[•;,|/]',q.rew)]+[ttl]
    for x in words:
        x=re.sub(r'\(x?\d+\)|^\s*(a|an|the)\s|\bitem:?\b','',x).strip()
        for c in (x,x.rstrip('s')):
            for w in names.get(c,()):
                if W[w]['type'] not in(10,7,20,19) and not W[w]['bools'].get(1) and NM(w) not in TOWNS and w not in want: want.append(w)
    want=[w for w in want if NM(w) in ttl or COMMON[NM(w)]<=3]
    st=fresh(); got=set(); miss=[]
    for w in want[:40]:
        if NM(w) in got or len(got)>=6: continue
        p=Planner(q)
        try: t=p.item(st,w,1,frozenset())
        except Fail as x: miss.append(str(x)); continue
        new=t.steps[len(st.steps):]
        # (Only got in a way the write-up speaks of.)
        if t.cost-st.cost>7+3*len(new) or any(s[0]=='buy' for s in new): miss.append('far-fetched (%d)'%(t.cost-st.cost)); continue
        if new: st=t
        got.add(NM(w))
    if not st.steps: return q,None,'nothing in the data is its hand-in' if not miss else 'a thing: '+miss[0],None
    return q,st,['ends at a thing'],None
KILLS=re.compile(r'kill task|hunting|^kill|slayer|destroyer$')
def solve(f):
    q=Quest(f); settle(q); notes=[]
    goals=[]
    for w in q.said:
        for e in BYW.get(w,()):
            r=relevant(q,e)
            # (Never the quest's own reward handed on, nor what a trader of many things gives for it: that's yours to choose.)
            mine=e.w==q.giver or q.start and NM(e.w) in q.start
            if e.item and (not mine and (len(TAKES_OF[e.w])>12 or NM(e.item)==bare_title(q)) or len(NAME(e.item))>5 and has(q.rew,NM(e.item))>=0 and (not mine or any(g.pays for g in GIVES.get(e.item,())))) and not told(q,e): continue
            useful=id(e) in DUMB and e.item in q.said or e.pays or any(i in q.said or has(q.rew,NM(i))>=0 for i,_ in e.gives) or e.item and (e.gives or e.stamps)
            if r>=3 and useful and e.how!='kill': goals.append((e,r))
    if not goals: return things(q)
    # One way of each errand: the one that asks least.
    best={}
    for e,r in goals:
        k=namekey(e)
        v=(-int(e.pays),len(e.conds)+e.n*.1,-r)
        if k not in best or v<best[k][0]: best[k]=(v,e,r)
    def when(e):
        ps=[q.where(x) for x in [e.item]+[c[1] for c in e.conds if c[0]=='own'] if x] or [q.where(e.w)]
        # the first line that has both
        a=NM(e.w); it=[NM(x) for x in [e.item]+[c[1] for c in e.conds if c[0]=='own'] if x]
        for n,l in enumerate(q.lines):
            if has(l,a)>=0 and all(has(l,x)>=0 for x in it): return n*1000
        for n,l in enumerate(q.lines):
            if it and has(l,a)>=0 and all(len(x.split()[-1])>3 and has(l,x.split()[-1])>=0 for x in it): return n*1000
        return 500000+max(ps)
    order=sorted((x[1] for x in best.values()),key=when)
    # (The same errand from each society's own: one of them, whoever gives it in yours.)
    if q.society:
        mine=[e for e in order if q.giver is not None and NM(e.w)==NM(q.giver)] or order[:1]
        order=[e for e in order if NM(e.w)==NM(mine[0].w) or NM(e.w) not in q.start]; q.giver=mine[0].w
    # A kill task: the one it's named for, not every other its giver has.
    if KILLS.search(q.title.lower()):
        tw={x.rstrip('s') for x in re.findall(r"[a-z'\-]{4,}",q.title.lower())}-{'kill','task','quest','hunting','lost','city','neftet'}
        def mine(e):
            ks={k for c in e.conds if c[0]=='solves' for k in COUNTED.get(c[1],())}
            return max([len(tw&{x.rstrip('s') for x in NM(k).replace('moarsmen','moarsman').split()}) for k in ks] or [0])
        top=max([mine(e) for e in order] or [0])
        if top:
            order=[e for e in order if mine(e)==top]
            cnt=lambda e:len({c[1] for c in e.conds if c[0]=='solves' and c[1] in COUNTED})
            low=min(cnt(e) for e in order); order=[e for e in order if cnt(e)==low]
    # (A page of many people's or many trophies' rewards is no one errand: what it's named for, else not worked out here.)
    alone=[e for e in order if e.item and e.pays]
    if len(alone)>12:
        t=q.title.lower(); order=[e for e in order if e.item and NM(e.item) in t or not e.item and not any(NM(e.w)==NM(a.w) for a in alone)]
        if not order: return q,None,'a list of errands, not one',[]
    st=fresh(); got=[]; missed=[]
    # An item taken in two places (this side or that): handed to the giver's side, else the first named.
    for e in order:
        if namekey(e) in st.did: continue
        # (Its own reward handed back for a dye or a swap: no part of the quest.)
        if e.item and NM(e.item) in st.won and not e.pays: continue
        p=Planner(q)
        try: t=p.event(st,e,frozenset())
        except Fail as x: missed.append((e,str(x))); continue
        if e.w!=q.giver and any(x[0]=='buy' for x in t.steps[len(st.steps):]): missed.append((e,'something bought')); continue
        # Not when it costs strangers' errands.
        extra=[s for s in t.steps[len(st.steps):]]
        if t.cost-st.cost>26+4*len(extra): missed.append((e,'far-fetched (%d)'%(t.cost-st.cost))); continue
        st=t; got.append(e); notes+=list(p.lack)
    if got and len(st.steps)>40: return q,None,'a list of errands, not one',missed
    if got: begin(q,st); st.steps=one_trip(st.steps)
    if not got: return q,None,'; '.join(sorted({m for _,m in missed}))[:200],missed
    return q,st,notes,missed
def placed(a):
    if isinstance(a,tuple): return '%.1f%s %.1f%s'%(abs(a[0]),'N' if a[0]>=0 else 'S',abs(a[1]),'E' if a[1]>=0 else 'W')
    "an outdoor place by its own cell, not its landblock's"
    c,x,y,z=a.split(); v=int(c,16)
    if float(z)<-9000:
        n,e=M.co((v,float(x),float(y),0)); return '%.2f%s %.2f%s'%(abs(n),'N' if n>=0 else 'S',abs(e),'E' if e>=0 else 'W')
    if v&0xffff==0: v|=int(max(0,min(7,float(x)//24)))*8+int(max(0,min(7,float(y)//24)))+1
    return '0x%08X %s %s %s'%(v,x,y,z)
def grade(q,st,notes,missed):
    "A: from start to reward with nothing named left over; B: something its write-up names isn't in it; C: ends at a thing got; D: hardly anything"
    if not st: return 'F',[]
    text=' '.join(str(x) for s in st.steps for x in s[1:]).lower(); left=[]
    for w in q.said:
        n=NM(w); d=W[w]
        if len(n)<6 or n in STOP or n in TOWNS or n in text or len(n.split())<2: continue
        if w in spots and d['type'] in(10,12) and not M.foe(w) and any(e.pays or e.gives or e.stamps for e in BYW.get(w,())): left.append(NAME(w))
        elif d['type'] not in(10,7,12) and (any(t in q.said for t in TAKEN.get(w,())) ) : left.append(NAME(w))
    left=sorted(set(left)); ops=[s[0] for s in st.steps]
    if all(o in('talk','use') for o in ops) and len({tuple(x) for x in st.steps})<2 or len(ops)<3 and all(o in('talk','use') for o in ops): return 'D',left
    if notes and 'ends at a thing' in notes: return 'C',left
    return ('B' if left or [m for _,m in missed or [] if 'done already' not in m] else 'A'),left
def lines(q,st):
    out=[]
    for s in st.steps:
        l=line(s)
        if q.society and q.giver is not None:
            g=NAME(q.giver)
            if s[0]=='talk' and s[1]==g: l='talk @giver'
            elif s[0]=='give' and s[2]==g: l='give %s > @giver'%s[1]
        if out and out[-1]==l: continue
        # (The same errand again and again: once is a go of it.)
        if s[0]=='give' and out and bare(l) in {bare(x) for x in out} and out[-1].split(' ')[0] in('collect','pickup','loot') and bare(out[-1]) in {bare(x) for x in out[:-1]} and q.title.find('Seed')<0: out.pop(); continue
        out.append(l)
    return gathered(out)
def gathered(out):
    "things got in one place for one person, each its own errand: all got first, then all handed over"
    get=re.compile(r'(?:pickup|collect|loot) (.+?)(?: x\d+)?(?: from .+?)? @ 0x([0-9A-F]{4})'); res=[]; k=0
    while k<len(out):
        run=[]; j=k
        while j+1<len(out):
            g=get.match(out[j]); h=re.match(r'give (.+?) > (.+)$',out[j+1])
            if not g or not h or g[1]!=h[1] or run and (g[2]!=run[0][2] or h[2]!=run[0][3]): break
            run.append((out[j],out[j+1],g[2],h[2])); j+=2
        if len(run)>1: res+=[x[0] for x in run]+[x[1] for x in run]; k=j
        else: res.append(out[k]); k+=1
    return res
def line(s):
    if s[0] not in('combine',): s=s[:-1]+(placed(s[-1]),)
    k=s[0]
    if k=='collect': return 'collect %s x%d from %s @ %s'%s[1:]
    if k=='pickup': return 'pickup %s @ %s'%s[1:]
    if k=='loot': return 'loot %s from %s @ %s'%s[1:]
    if k=='combine': return 'combine %s > %s'%s[1:]
    if k=='buy': return 'you Buy %d %s from %s'%(s[2],s[1],s[3])
    if k=='give': return 'give %s > %s @ %s'%s[1:]
    if k=='unlock': return 'try useon %s > %s @ %s'%s[1:]
    if k=='open': return 'useon %s > %s @ %s'%s[1:]
    return '%s %s @ %s'%s
# The script for each quest: the plan from its reward back, or mkworld's own where that's the better one.
OLD={t:(k,st) for t,k,st in M.out}
bare=lambda l: re.sub(r' @ .*','',l)
FLAGS={}
def timers(f,q,st):
    "the game's own timers on what its steps do: what /myquests shows while it can't be done again"
    timed=sorted(M.Q[x][0] for x in st.stamps if x in M.Q and M.Q[x][1]>0)
    ws=[x for x in re.findall(r'[a-z]{4,}',q.title.lower().replace("'",'')) if x not in('quest','kill','task','high','test','with','from','the')]
    own=[x for x in f[12].split(',') if x and any(w in x.lower() for w in ws)]
    l=[]
    for x in timed+own:
        if x.lower() not in [y.lower() for y in l]: l.append(x)
    return l[:8] if timed else []
def choose(f):
    "steps, how they came by, grade, what's left over"
    q,st,notes,missed=solve(f); g,left=grade(q,st,notes,missed); FLAGS[q.title]=timers(f,q,st) if st and g in 'ABC' else []
    new=lines(q,st) if st else None
    k,old=OLD.get(q.title,(None,None))
    if old and any(re.match(r"give .*(Title Token|Reward Gem) >",l) for l in old): k=old=None
    if old and not any(l.startswith(('collect','pickup','loot','task','kill')) for l in old) and k!='kill task' and new and g in 'AB': old=None
    if old and k=='kill task':
        o={bare(l) for l in old if l.startswith('task')}
        if not (new and g=='A' and len(new)>len(old) and all(l.startswith(('talk','task')) for l in new) and o<={bare(l) for l in new} and len({bare(l) for l in new if l.startswith('talk')})==1): return q,old,'old','A',[],missed
    if g in 'AB':
        # (Less of it than its write-up has: not taken for the whole.)
        t=q.title.lower(); all_=' '.join(new).lower()
        part=any(w in spots and W[w]['type']==M.CREA and M.foe(w) and len(NAME(w).split())>1 and NM(w) in t and NM(w) not in all_ for w in q.said) or len(left)>=5 or len([m for _,m in missed or [] if 'done already' not in m])>max(3,len(new)/2)
        return q,new,'plan','P' if part else g,left,missed
    if old: return q,old,'old','B',left,missed
    if g=='C': return q,new,'thing','C',left,missed
    return q,None,str(notes)[:90],g,left,missed
if __name__=='__main__':
    import json
    show=[a for a in sys.argv[1:] if a[0]!='-']; write='--write' in sys.argv; res=collections.defaultdict(list); out=[]
    hand=set(re.findall(r'^@@ (.+?)(?: / .*)?$',open(QD+'scripts.txt',encoding='utf8').read(),re.M))
    # (Written from the walkthroughs where nothing could be worked out, or it came out wrong: byhand.txt.)
    import byhand
    HAND=collections.defaultdict(list); BEFORE={}; AFTER={}
    for t,ls in byhand.read().items():
        if t[0]=='<': BEFORE[t[1:].strip()]=ls
        elif t[0]=='>': AFTER[t[1:].strip()]=ls
        else: HAND[t.split(' / ')[0]].append((t,ls))
    for f in M.idx:
        if show and not any(x.lower() in f[1].lower() for x in show): continue
        if f[1] in hand and not show: res['by hand'].append(f[1]); continue
        if f[1] in HAND:
            for t,ls in HAND[f[1]]:
                out.append((t,'H',ls))
                if show: print('##',t,'| written'); print('\n'.join('   '+l for l in ls))
            res['written'].append(f[1])
            # (Its timer from what worked-out steps there were.)
            q,st,how,g,left,missed=choose(f); continue
        q,st,how,g,left,missed=choose(f)
        if st:
            # (Nobody starts at the way out of someone else's quest.)
            st=[l for l in st if not l.startswith("portal Emissary's Return Portal")]
        if st and f[1] in BEFORE: st=BEFORE[f[1]]+st
        if st and f[1] in AFTER:
            a=AFTER[f[1]]; d=[int(l.split()[1]) for l in a if l.startswith('DROPLAST')]
            st=(st[:-d[0]] if d else st)+[l for l in a if not l.startswith('DROPLAST')]
        if f[1] in BEFORE or f[1] in AFTER: g='A'
        res[g if st else 'none'].append((f[1],how,left,[(NAME(e.w),e.how,e.item and NAME(e.item),m) for e,m in missed or []],len(st or [])))
        if st: out.append((f[1],g,st))
        if show:
            print('##',f[1],'|',how,g,'| left',left); print('\n'.join('   '+l for l in st or ['none']))
            for e,m in missed or []: print('   missed',NAME(e.w),e.how,e.item and NAME(e.item),e.conds,'|',m)
    print({k:len(v) for k,v in sorted(res.items())}); json.dump(res,open('/tmp/chains.json','w'))
    if write:
        with open(QD+'made.txt','w',encoding='utf8') as o:
            o.write("# Quest scripts worked out by tools/mkchains.py from what each person in the ACE world data asks, takes, gives and pays, for the\n# people and things each wiki walkthrough names: from the reward back to the start. None tried by hand. One in scripts.txt,\n# or steps of your own, comes first. (part): its write-up names more than these steps cover.\n")
            for t,g,st in out: o.write('\n@@ %s\n%s%s\n'%(t,'# (part)\n' if g=='P' else '','\n'.join(st)))
        fl=[(t,l) for t,l in FLAGS.items() if l and t not in hand]
        with open(QD+'timers.txt','w',encoding='utf8') as o:
            o.write("# The timers each quest's steps run into, by /myquests' names (tools/mkchains.py, from the ACE world data, AGPL-3.0).\n"+''.join('%s\t%s\n'%(t,','.join(l)) for t,l in sorted(fl)))
        print('written',len(out),'timers',len(fl))
