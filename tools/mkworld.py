# Builds questdata/world*.txt (where every creature and quest item is; tools/mkchains.py works the quests out) from the ACEmulator world data (AGPL-3.0). ACE_WORLD: the folder with patches/ and base/.
import os,re,glob,collections,pickle,sys
ROOT=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ACE=os.environ.get("ACE_WORLD",os.path.join(ROOT,"..","ace-world"))
CACHE=os.environ.get("BB_CACHE","/tmp/mkworld.pkl")
WROOTS=[ACE+'/base/Database/3-Core/9 WeenieDefaults',ACE+'/patches/Database/Patches/9 WeenieDefaults']
LROOTS=[ACE+'/base/Database/3-Core/6 LandBlockExtendedData/SQL',ACE+'/patches/Database/Patches/6 LandBlockExtendedData']
def un(s): return s.replace("''","'")
def rows(text,table):
    for m in re.finditer(r"INSERT INTO `%s` .*?\nVALUES (.*?);\s*(?:\n|$)"%table,text,re.S): yield m.group(1)
def bits(rest):
    f=[x.strip() for x in rest.split(',')]
    return int(f[9]) if len(f)>9 and re.fullmatch(r'-?\d+',f[9]) else None
def load():
    if os.path.exists(CACHE): return pickle.load(open(CACHE,'rb'))
    path={}
    for r in WROOTS:
        for p in glob.glob(r+'/**/*.sql',recursive=True):
            m=re.match(r'(\d+)\s',os.path.basename(p))
            if m: path[int(m[1])]=p
    W={}
    for w,p in path.items():
        t=open(p,encoding='utf-8',errors='replace').read()
        m=re.search(r"INSERT INTO `weenie` .*?VALUES \(\d+, '((?:[^']|'')*)', (\d+)",t,re.S)
        if not m: continue
        d=dict(id=w,dest=None,type=int(m[2]),name=None,strs={},gen=[],make=[],emotes=[],bools={},ints={})
        for r in rows(t,'weenie_properties_string'):
            for k,v in re.findall(r"\(\d+,\s*(\d+), '((?:[^']|'')*)'\)",r): d['strs'][int(k)]=un(v)
        for r in rows(t,'weenie_properties_bool'):
            for k,v in re.findall(r"\(\d+,\s*(\d+), (True|False)\s*\)",r): d['bools'][int(k)]=v=='True'
        for r in rows(t,'weenie_properties_int'):
            for k,v in re.findall(r"\(\d+,\s*(\d+),\s*(-?\d+)\)",r): d['ints'][int(k)]=int(v)
        d['name']=d['strs'].get(1) or m[1]
        for r in rows(t,'weenie_properties_position'):
            q=re.search(r"\(\d+,\s*2,\s*(0x[0-9A-Fa-f]+),\s*([-\d.eE]+),\s*([-\d.eE]+),\s*([-\d.eE]+)",r)
            if q: d['dest']=(int(q[1],16),float(q[2]),float(q[3]),float(q[4]))
        for r in rows(t,'weenie_properties_generator'): d['gen']+=[int(x) for x in re.findall(r"\(\d+,\s*[-\d.]+,\s*(\d+),",r)]
        for r in rows(t,'weenie_properties_create_list'):
            for a,b,c,s in re.findall(r"\(\d+,\s*(\d+),\s*(\d+),\s*(-?\d+),\s*-?\d+,\s*([-\d.]+),",r): d['make'].append((int(a),int(b),int(c),float(s)))
        # emotes: each set with its actions
        for m in re.finditer(r"INSERT INTO `weenie_properties_emote` .*?\nVALUES \(\d+,\s*(\d+) /\*.*?\*/,\s*[-\d.]+,\s*(NULL|\d+)(?: /\*.*?\*/)?,\s*(?:NULL|0x[0-9A-Fa-f]+)(?: /\*.*?\*/)?,\s*(?:NULL|0x[0-9A-Fa-f]+)(?: /\*.*?\*/)?,\s*(NULL|'(?:[^']|'')*').*?;(.*?)(?=INSERT INTO `weenie_properties_emote` |\Z)",t,re.S):
            acts=[]
            for a in re.finditer(r"\(@parent_id,\s*\d+,\s*(\d+) /\* \w+ \*/,\s*[-\d.]+,\s*[-\d.]+,\s*(?:NULL|0x[0-9A-Fa-f]+(?: /\*.*?\*/)?),\s*(NULL|'(?:[^']|'')*'),\s*(NULL|'(?:[^']|'')*')([^\n]*)",m[4]):
                rest=a[4]; it=re.search(r"\b(\d+) /\* ([^*]+) \*/, (-?\d+),",rest)
                nums=re.match(r",\s*(NULL|-?\d+),\s*(NULL|-?\d+)",rest)
                acts.append((int(a[1]),un(a[2][1:-1]) if a[2]!='NULL' else None,un(a[3][1:-1]) if a[3]!='NULL' else None,(int(it[1]),int(it[3])) if it else None,(nums[1],nums[2]) if nums else None,bits(rest) if a[1] in('102','103','104','105','106','107','108','109') else None))
            d['emotes'].append((int(m[1]),int(m[2]) if m[2]!='NULL' else None,un(m[3][1:-1]) if m[3]!='NULL' else None,acts))
        W[w]=d
    lb={}
    for r in LROOTS:
        for p in glob.glob(r+'/*.sql'): lb[os.path.basename(p)[:4].upper()]=p
    I=collections.defaultdict(list)
    for b,p in lb.items():
        for m in re.finditer(r"\((0x[0-9A-Fa-f]+),\s*(\d+),\s*(0x[0-9A-Fa-f]+),\s*([-\d.eE]+),\s*([-\d.eE]+),\s*([-\d.eE]+),",open(p,encoding='utf-8',errors='replace').read()):
            I[int(m[2])].append((int(m[3],16),float(m[4]),float(m[5]),float(m[6])))
    Q={}
    for f in glob.glob(ACE+'/base/Database/3-Core/8 QuestDefDB/SQL/*.sql')+glob.glob(ACE+'/patches/Database/Patches/8 QuestDefDB/*.sql'):
        m=re.search(r"VALUES \('((?:[^']|'')*)', (-?\d+), (-?\d+), '((?:[^']|'')*)'",open(f,encoding='utf-8',errors='replace').read())
        if m: Q[un(m[1]).lower()]=(un(m[1]),int(m[2]),int(m[3]),un(m[4]))
    pickle.dump((W,dict(I),Q),open(CACHE,'wb')); return W,dict(I),Q
W,I,Q=load()
QD=os.path.join(ROOT,'bigbrother','questdata','')
# generators: what each spawns
def kids(w,d=0,seen=None):
    seen=seen if seen is not None else set()
    if w in seen or d>4 or w not in W: return seen
    seen.add(w)
    for x in W[w]['gen']: kids(x,d+1,seen)
    return seen
spots=collections.defaultdict(set)
for w,ps in I.items():
    if w not in W: continue
    for k in kids(w):
        for p in ps: spots[k].add(p)
CREA=10
def foe(w):
    d=W[w]; return d['type']==CREA and d['bools'].get(19,True)
dropper=collections.defaultdict(dict); chest=collections.defaultdict(set); shop=collections.defaultdict(set)
for w,d in W.items():
    if w not in spots: continue
    for a,b,c,s in d['make']:
        if not b: continue
        if d['type']==CREA and foe(w) and a in(1,8,9,2,10):  dropper[b][w]=1.0 if a in(1,2) and s in(0,1) else (s or 1.0)
        elif a==4: shop[b].add(w)
        elif d['type']==20: chest[b].add(w)
    if d['type']==20:
        for k in kids(w):
            if k!=w and W[k]['type'] not in(CREA,20): chest[k].add(w)
def lying(i):
    "where it lies about: not what's in a chest"
    return spots.get(i,set())-{p for x in chest.get(i,()) for p in spots[x]}
def sets_of(d,cat,key=None):
    return [e for e in d['emotes'] if e[0]==cat and (key is None or (e[2] or '').lower()==key.lower())]
def chain(d,e,seen=None):
    "every action an emote leads to, with the quests asked on the way"
    seen=seen if seen is not None else set(); out=[]
    if id(e) in seen: return out
    seen.add(id(e))
    for a in e[3]:
        out.append(a)
        k,msg=a[0],a[1]
        if k in(21,30,59,60,43,107) and msg:
            for c in(12,13,30): 
                for n in sets_of(d,c,msg): out+=chain(d,n,seen)
        elif k in(76,75,36,37,38,39,40,41,42,46,52,53,54,58,35) and msg:
            for c in(22,23,24,25,26,27,28):
                for n in sets_of(d,c,msg): out+=chain(d,n,seen)
        elif k==67 and msg:
            for n in sets_of(d,32,msg): out+=chain(d,n,seen)
    return out
REW={2,62,49,113,34,27,28,55,121,85}
gives=collections.defaultdict(set)
npc=[w for w,d in W.items() if d['type'] in(CREA,12,) and w in spots and not foe(w)]
cand=[]
killers=collections.defaultdict(set)
for w,d in W.items():
    for s in(45,46,47):
        q=d['strs'].get(s)
        if q and w in spots: killers[q.lower().split('@')[0]].add(w)
for w in npc:
    d=W[w]
    for e in sets_of(d,7):
        for a in chain(d,e):
            if a[0]==3 and a[3]: gives[a[3][0]].add((w,None))
    for e in sets_of(d,6)+[x for x in sets_of(d,1) if any(a[0]==74 for a in chain(d,x))]:
        if e[1]:
            for a in chain(d,e):
                if a[0]==3 and a[3] and a[3][0]!=e[1]: gives[a[3][0]].add((w,e[1]))

# Every portal into a dungeon: what it's called, where it stands, where it leaves you, and whom it takes.
ways=collections.defaultdict(list)
for w,d in W.items():
    if d['type']==7 and d['dest'] and d['dest'][0]&0xffff>=0x100 and w in I:
        for p in I[w]:
            if p[0]>>16!=d['dest'][0]>>16: ways[d['dest'][0]>>16].append((d['name'],p,d['dest'],d['ints'].get(86,0),d['ints'].get(87,0),d['strs'].get(37,'')))
# Those reached from the land, straight or through other dungeons.
open_to={b for b,l in ways.items() if any(p[1][0]&0xffff<0x100 for p in l)}
while True:
    more={b for b,l in ways.items() if b not in open_to and any(p[1][0]>>16 in open_to for p in l)}
    if not more: break
    open_to|=more
# wiki: titles and walkthroughs
walk={}
for f in sorted(glob.glob(QD+'walk*.txt')):
    cur=None
    for l in open(f,encoding='utf8'):
        m=re.match(r'@@(\d+)\s*$',l)
        if m: cur=int(m[1]); walk[cur]=''
        elif cur: walk[cur]+=l
idx=[]
for l in open(QD+'index.txt',encoding='utf8'):
    f=l.rstrip('\n').split('\t')
    if len(f)>=15 and f[0].isdigit(): idx.append(f)
blocks={}
for l in open(QD+'../dungeonblocks.txt',encoding='utf8'):
    if '\t' in l and l[0]!='#': a,b=l.rstrip('\n').split('\t',1); blocks[int(a,16)]=b
def norm(s): return re.sub(r'\s+',' ',s.replace('’',"'").replace('‘',"'")).lower()
def dung(p): return p[0]&0xffff>=0x100
def co(p):
    b=p[0]>>16; return ((b&255)*192+p[2])/240-101.95,((b>>8)*192+p[1])/240-101.95
CO=re.compile(r'(\d{1,3}(?:\.\d+)?)\s*([ns])\s*[, ]\s*(\d{1,3}(?:\.\d+)?)\s*([ew])')
def coords(t): return [(float(a)*(1 if b=='n' else -1),float(c)*(1 if d=='e' else -1)) for a,b,c,d in CO.findall(t)]
NET=[(float(m[1]),float(m[2])) for m in re.finditer(r'", (-?[\d.]+), (-?[\d.]+) \}',open(QD+'../towns.lua',encoding='utf8').read())]
_far={}
def far(p,d=0):
    "kilometres from the nearest place the Town Network puts you; a dungeon's by its way in, each portal on the way two more"
    if not dung(p):
        n,e=co(p); return min(((n-a)**2+(e-c)**2)**.5 for a,c in NET)*.24
    b=p[0]>>16
    if d>3 or b not in ways: return 12
    if b not in _far:
        _far[b]=12; _far[b]=min([2+far(y[1],d+1)+(4 if y[5] else 0) for y in ways[b]] or [12])
    return _far[b]
def pick(ps,text,cs,easy=True):
    "the best spot of many: in a dungeon or by coordinates the walkthrough names, else where most of them are"
    by=collections.defaultdict(list)
    for p in ps: by[p[0]>>16].append(p)
    best=None
    for b,l in by.items():
        inside=[p for p in l if dung(p)]; out=[p for p in l if not dung(p)]
        for g,ins in((inside,1),(out,0)):
            if not g: continue
            s=min(len(g),30)/30.0; why=''
            if ins:
                nms=[x for x in [blocks.get(b)]+[y[0] for y in ways.get(b,[])] if x]
                if b not in blocks and b not in open_to: s-=3
                elif any(len(x)>5 and norm(x).replace(' portal','') in text for x in nms): s+=5; why='named'
            else:
                d=min([max(abs(co(p)[0]-n),abs(co(p)[1]-e)) for p in g[:40] for n,e in cs] or [99])
                if d<1.5: s+=4; why='coords'
                elif d<5: s+=2; why='coords'
            # Nothing said of where: the one that's easiest got to, of those with enough of them. (Hamud's Demise, 2 Jan: a
            # gromnie in the deepest corner of an island, when they stand outside Eastwatch too.)
            if easy and not why and len(by)>1: s-=min(far(g[0]),12)*.25
            # its middle: the placing with most others near
            c=max(g[:60],key=lambda p:sum(1 for q in g[:60] if (p[1]-q[1])**2+(p[2]-q[2])**2<900))
            if best is None or s>best[0]: best=(s,c,why,ins)
    return best
def at(p): return '0x%08X %.2f %.2f %.2f'%p
byname=collections.defaultdict(list)
for w in npc: byname[norm(W[w]['name'])].append(w)
def has(text,n):
    i=text.find(n)
    while i>=0:
        if (i==0 or not text[i-1].isalnum()) and (i+len(n)==len(text) or not text[i+len(n)].isalnum() or text[i+len(n):i+len(n)+1]=='s'): return i
        i=text.find(n,i+1)
    return -1
def common(ns):
    ns=list(ns)
    if len(ns)==1: return ns[0]
    t=[n.split() for n in ns]
    for k in range(min(map(len,t)),0,-1):
        if all(x[:k]==t[0][:k] for x in t): return ' '.join(t[0][:k])
        if all(x[-k:]==t[0][-k:] for x in t): return ' '.join(t[0][-k:])
    return None
stat=collections.Counter()
class No(Exception): pass
def obtain(i,n,text,cs,N,depth,used):
    if i not in W: raise No('unknown item')
    nm=W[i]['name']
    if depth>5 or i in used: raise No('round')
    used=used|{i}
    if i in dropper:
        dr=dropper[i]; good=[w for w in dr if dr[w]>=.02]
        if good:
            men=[w for w in good if has(text,norm(W[w]['name']))>=0] or good
            ps={p for w in men for p in spots[w]}
            b=pick(ps,text,cs)
            if b and b[0]>-1:
                blk=b[1][0]>>16
                here=[w for w in men if any(p[0]>>16==blk for p in spots[w])]
                c=common({W[w]['name'] for w in here})
                if not c or len(c)<4: c=max(here,key=lambda w:len([p for p in spots[w] if p[0]>>16==blk])); c=W[c]['name']
                return ['collect %s x%d from %s @ %s'%(nm,n,c,at(b[1]))]
    if lying(i) and n<=3 and W[i]['type']!=20:
        b=pick(lying(i),text,cs)
        if b and b[0]>-1: return ['pickup %s @ %s'%(nm,at(b[1]))]*1
    if i in gives:
        opts=sorted(gives[i],key=lambda g:(has(text,norm(W[g[0]]['name']))<0,g[1] is not None))
        for w,j in opts:
            p=has(text,norm(W[w]['name']))
            if p<0: continue
            try:
                pre=obtain(j,1,text,cs,N,depth+1,used) if j else []
            except No: continue
            who='%s @ %s'%(W[w]['name'],at(sorted(spots[w])[0]))
            return pre+([('give %s > %s'%(W[j]['name'],who))] if j else ['talk '+who])
    if i in chest:
        for w in chest[i]:
            b=pick(spots[w],text,cs)
            if b and b[0]>-1: return ['loot %s from %s @ %s'%(nm,W[w]['name'],at(b[1]))]
    raise No('no source for '+nm)
out=[];why=collections.Counter();detail={}
for f in idx:
    qid,title=int(f[0]),f[1]; text=norm(walk.get(qid,'')+' '+f[6]+' '+f[7]+' '+f[9]); cs=coords(text)
    men=[(has(text,n),w) for n,ws in byname.items() if len(n)>=4 for w in ws[:3] if has(text,n)>=0]
    start=norm(re.sub(r'\(.*?\)','',f[6]))
    men=[(p,w) for p,w in men if p>=0]
    if not men: why['nobody named in both']+=1; continue
    flags={x.lower() for x in f[12].split(',') if x}
    res=[]
    for p,w in men:
        d=W[w]; who='%s @ %s'%(d['name'],at(sorted(spots[w])[0]))
        use=[a for e in sets_of(d,7) for a in chain(d,e)]
        # kill tasks
        for a in use:
            if a[0] in(30,21) and a[1]:
                q=a[1].split('@')[0].lower()
                if q in killers:
                    cnt=re.search(r'@(\d+)$',a[1]); lim=a[4] and a[4][0] if a[0]==30 else None
                    # (Asked only whether it's done: the quest's own most is the count.)
                    n=int(cnt[1]) if cnt else (int(lim) if lim and lim.isdigit() else Q[q][2] if q in Q and Q[q][2]>1 else None)
                    if not n or n<1 or n>2000: continue
                    ks=killers[q]; b=pick({p for k in ks for p in spots[k]},text,cs)
                    named=[k for k in ks if has(text,norm(W[k]['name']))>=0]
                    if not named or not b or b[0]<=-1: continue
                    names=sorted({W[k]['name'] for k in ks if any(p[0]>>16==b[1][0]>>16 for p in spots[k])}) or sorted({W[k]['name'] for k in named})
                    res.append((p,'kill',q,n,names,b[1],who))
        # gives
        # (Most later quests' people "refuse" the item and take it all the same: a Refuse emote with a TakeItems of it.)
        for e in sets_of(d,6)+sets_of(d,1):
            i=e[1]
            if not i or i not in W or len(W[i]['name'])<4: continue
            pi=has(text,norm(W[i]['name']))
            if pi<0: continue
            ac=chain(d,e)
            tk=[a[3] for a in ac if a[0]==74 and a[3] and a[3][0]==i]
            if e[0]==1 and not tk: continue
            r=any(a[0] in REW for a in ac) ; g=[a[3][0] for a in ac if a[0]==3 and a[3] and a[3][0]!=i]
            if r or g: res.append((pi,'give',i,max([1]+[x[1] for x in tk]) if e[0]==1 else 1,g,r,who,e[0]==1))
        # has the items when spoken to
        for a in use:
            if a[0]==76 and a[3] and a[3][0] in W:
                i=a[3][0]; pi=has(text,norm(W[i]['name']))
                tk=any(b[0]==74 and b[3] and b[3][0]==i for b in use)
                if pi>=0 and tk and any(b[0] in REW or (b[0]==3 and b[3]) for b in use): res.append((pi,'own',i,max(1,a[3][1]),[],True,who))
    if not res: why['no hand-in or kill task both agree on']+=1; continue
    # The quest's own giver must be the one who takes it (or a kill task says so in its title): not a side errand of
    # someone its walkthrough happens to name.
    def own(r): 
        n=norm(r[6].split(' @ ')[0]); return n in start or (start and start in n)
    ko=[r for r in res if r[1]=='kill' and (own(r) or re.search(r'kill|hunt|slay|destroy|exterminat',title.lower()))]
    go=[r for r in res if r[1]!='kill' and own(r)]
    if not (ko or go): why['only a side errand matches']+=1; continue
    if 'group' in f[11] and not ko: why['a group quest, more to it than a hand-in']+=1; continue
    res=ko if ko else go
    seen=set();res2=[]
    for r in sorted(res,key=lambda r:r[0]):
        k=(r[1],r[2])
        if k not in seen: seen.add(k); res2.append(r)
    kills=[r for r in res2 if r[1]=='kill']; rest=[r for r in res2 if r[1]!='kill']
    steps=None
    if kills and (len(kills)==1):
        _,_,q,n,names,p,who=kills[0]
        steps=['talk '+who,'task %s @ %s'%(', '.join(names),at(p)),'talk '+who]; kind='kill task'
    elif kills:
        # Several under one title: those with the title's own words, when that leaves one.
        tw=set(re.findall(r'[a-z]{4,}',norm(title)))-{'kill','task','quest','hunt'}
        mine=[k for k in kills if any(tw&set(re.findall(r'[a-z]{4,}',norm(n))) for n in k[4])]
        if len(mine)!=1: why['several kill tasks']+=1; detail[title]=[k[2] for k in kills]; continue
        _,_,q,n,names,p,who=mine[0]
        steps=['talk '+who,'task %s @ %s'%(', '.join(names),at(p)),'talk '+who]; kind='kill task'
    else:
        # last hand-ins: whose reward isn't another's item
        need={r[2] for r in rest}
        fin=[r for r in rest if not any(g in need for g in (r[4] if r[1]=='give' else []))]
        fin=[r for r in fin if r[5]] or fin
        if len(fin)>4: why['many hand-ins, no telling which']+=1; detail[title]=[W[r[2]]['name'] for r in fin][:8]; continue
        steps=[];bad=None
        first='talk %s'%fin[0][6]
        for r in fin:
            try: s=obtain(r[2],r[3],text,cs,None,0,frozenset())
            except No as e:
                if len(fin)>1 and len(r)>7 and r[7]: continue
                bad=str(e); break
            s=s+[('give %s > %s'%(W[r[2]]['name'],r[6])) if r[1]=='give' else 'talk '+r[6]]
            for x in s:
                if x not in steps or x.startswith('talk'): steps.append(x)
        if not steps and not bad: bad='none of its items has a known source'
        if bad: why['item with no known source']+=1; detail[title]=bad; continue
        if steps[0]!=first: steps.insert(0,first)
        kind='collect' if len(steps)<=3 else '%d steps'%len(steps)
    # "Hive Warrior Pincer" isn't the Warrior Pincer too.
    mine={m[1] for s in steps for m in [re.match(r'(?:give (.+?) > |(?:collect|pickup|loot) (.+?)(?: x\d+)?(?: from | @ ))',s)] if m and m[1]}
    part={a for a in mine if any(a!=b and b.endswith(' '+a) for b in mine) and len(re.findall(r'(?<![a-z] )'+re.escape(norm(a)),text))==0}
    if part: steps=[s for s in steps if not any(s.startswith('give %s > '%a) or re.match(r'(?:collect|pickup|loot) %s(?: x\d+)?(?: from | @ )'%re.escape(a),s) for a in part)]
    # tidy: same talk twice running
    st=[s for k,s in enumerate(steps) if k==0 or s!=steps[k-1]]
    if len(st)>14: why['too long to trust']+=1; continue
    if all(s.startswith('talk') for s in st): why['only talking']+=1; continue
    stat[kind if kind in('kill task','collect') else 'longer']+=1
    out.append((title,kind,st))

if __name__=='__main__':
    def r1(v): 
        s='%.1f'%v; return s[:-2] if s.endswith('.0') else s
    def pt(p): return '%08X %s %s %s'%(p[0],r1(p[1]),r1(p[2]),r1(p[3]))
    # where every creature is: thinned to one every 12 m, twelve a landblock, thirty landblocks a name
    bn=collections.defaultdict(set)
    for w in spots:
        if w in W and W[w]['type']==CREA and foe(w): bn[W[w]['name']]|=spots[w]
    def thin(ps,most_l=12,most_b=30):
        by=collections.defaultdict(list)
        for p in sorted(ps): by[p[0]>>16].append(p)
        out=[]
        for b,l in sorted(by.items(),key=lambda x:(not(x[0] in open_to or x[0] in blocks or x[1][0][0]&0xffff<0x100),-len(x[1])))[:most_b]:
            keep=[]
            for p in l:
                if len(keep)<most_l and all((p[1]-q[1])**2+(p[2]-q[2])**2+(p[3]-q[3])**2>=144 for q in keep): keep.append(p)
            out+=keep
        return out
    head='# From the ACEmulator world data (AGPL-3.0), by tools/mkworld.py.\n'
    L=[]
    for n in sorted(bn,key=str.lower):
        if '\t' in n or not n.strip(): continue
        L.append(n.lower()+'\t'+';'.join(pt(p) for p in thin(bn[n])))
    # in files of at most 230 KB, by name
    part,size,k=[],0,0
    for f in glob.glob(QD+'world*.txt'): os.remove(f)
    first=[]
    def flush():
        global part,size,k
        if part: k+=1; first.append(part[0].split('\t')[0]); open(QD+'world%d.txt'%k,'w',encoding='utf8').write('\n'+'\n'.join(part)+'\n'); part,size=[],0
    for l in L:
        if size+len(l)>230000: flush()
        part.append(l); size+=len(l)+1
    flush()
    # where every quest item comes from: monsters, or the ground
    qi=set()
    for w in npc:
        for e in W[w]['emotes']:
            if e[0]==6 and e[1]: qi.add(e[1])
            for a in e[3]:
                if a[0] in(74,76) and a[3]: qi.add(a[3][0])
    for w,d in W.items():
        if 33 in d['strs'] or d['type']==22: qi.add(w)
    for l in open(QD+'scripts.txt',encoding='utf8'):
        m=re.match(r'(?:collect|loot|pickup) (.+?)(?: x\d+)?(?: from .+?)?(?: @ .+)?$',l.strip())
        if m: qi|={w for w,d in W.items() if d['name'].lower()==m[1].lower()}
    D=[]
    for i in qi:
        if i not in W: continue
        nm=W[i]['name']; men=sorted({W[x]['name'] for x in dropper.get(i,{}) if dropper[i][x]>=.01},key=str.lower)[:12]
        gr=thin(spots.get(i,()),3,6) if W[i]['type'] not in(CREA,20) else []
        # Some of a name carry it and some don't (Tusker Lodge's male tuskers): where the ones that do stand.
        car=[x for x in dropper.get(i,{}) if dropper[i][x]>=.01]; cn={W[x]['name'] for x in car}
        others=any(w not in car and W[w]['name'] in cn and foe(w) for w in spots if w in W and W[w]['type']==CREA)
        cs=thin({p for x in car for p in spots[x]},8,8) if others else []
        if men or gr: D.append(nm.lower()+'\t'+';'.join(men)+'\t'+';'.join(pt(p) for p in gr)+'\t'+';'.join(pt(p) for p in cs))
    open(QD+'items.txt','w',encoding='utf8').write(head+'\n'.join(sorted(set(D)))+'\n')
    with open(QD+'ways.txt','w',encoding='utf8') as f:
        f.write(head+'# landblock|portal|where it stands|where it leaves you|lowest level|highest|quest asked for\n')
        for b in sorted(ways):
            for n,p,q,lo,hi,qr in sorted(set(ways[b]))[:8]: f.write('%04X|%s|%s|%s|%s|%s|%s\n'%(b,n,pt(p),pt(q),lo or '',hi if 0<hi<999 else '',qr))
    open(QD+'worldindex.txt','w',encoding='utf8').write('\n'.join(first)+'\n')
    print(k,'world files',len(L),'creatures;',len(D),'items;',sum(map(len,ways.values())),'ways into',len(ways),'dungeons,',len(open_to),'reached from the land'); print('made.txt: run mkchains.py --write')
