# Builds Big Brother's retail quest and augmentation data from the wiki export (asheron.fandom.com,
# CC BY-SA) and the ACE world data (who gives each quest, where they stand, the /myquests names).
import os as _os
ROOT=_os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))
ACE=_os.environ.get("ACE_WORLD", _os.path.join(ROOT,"..","ace-world"))  # the ACEmulator world data: patches/Database/Patches and base/Database/3-Core
WIKIJSON=_os.environ.get("BB_WIKI", _os.path.join(ROOT,"..","wiki.json"))  # the Quest Summary export from asheron.fandom.com
import json,re,glob,collections,os,sys
WIKI=WIKIJSON; P=ACE+'/patches/Database/Patches/'
OUT=ROOT+'/bigbrother/questdata'
os.makedirs(OUT,exist_ok=True)
d=json.load(open(WIKI))
# ---- ACE
quests={}
for f in glob.glob(P+'8 QuestDefDB/*.sql'):
    t=open(f,encoding='utf8',errors='replace').read()
    m=re.search(r"VALUES \('((?:[^']|'')*)', (-?\d+), (-?\d+), '((?:[^']|'')*)'",t)
    if m: quests[m[1].lower()]=(m[1],int(m[2]),int(m[3]))
names={}; stamps=collections.defaultdict(set)
for f in glob.glob(P+'9 WeenieDefaults/**/*.sql',recursive=True):
    t=open(f,encoding='utf8',errors='replace').read()
    m=re.search(r"INSERT INTO `weenie` .*?VALUES \((\d+), '(.*?)', (\d+)",t,re.S)
    if not m: continue
    w=int(m[1]); nm=re.search(r"\(%d,\s*1, '((?:[^']|'')*)'\)"%w,t)
    names[w]=(nm[1].replace("''","'") if nm else m[2])
    for a,q in re.findall(r"/\* (StampQuest|SetQuestCompletions|IncrementQuest|UpdateQuest|InqQuest|InqQuestSolves) \*/[^']*?'((?:[^']|'')*)'",t):
        qq=q.split('@')[0].lower()
        if qq in quests: stamps[w].add((a,qq))
inst=collections.defaultdict(list)
for f in glob.glob(P+'6 LandBlockExtendedData/*.sql'):
    for m in re.finditer(r'VALUES \(0x[0-9A-Fa-f]+,\s*(\d+), 0x([0-9A-Fa-f]+), ([-\d.eE]+), ([-\d.eE]+), ([-\d.eE]+),',open(f,encoding='utf8',errors='replace').read()):
        inst[int(m[1])].append((int(m[2],16),float(m[3]),float(m[4]),float(m[5])))
byname=collections.defaultdict(list)
for w,n in names.items():
    if inst.get(w): byname[n.lower()].append(w)
print('ace quests',len(quests),'placed named weenies',len(byname),file=sys.stderr)
def coords(c,x,y):
    if c&0xffff>=0x100: return None
    return ((c>>16&255)*192+y)/240-101.95,((c>>24)*192+x)/240-101.95
# ---- helpers
CO=re.compile(r'(\d{1,3}(?:\.\d+)?)\s*([NnSs])\s*[, ]\s*(\d{1,3}(?:\.\d+)?)\s*([EeWw])')
def wcoords(s):
    out=[]
    for m in CO.finditer(s or ''):
        ns=float(m[1])*(1 if m[2] in 'Nn' else -1); ew=float(m[3])*(1 if m[4] in 'Ee' else -1)
        if abs(ns)<=102 and abs(ew)<=102: out.append((round(ns,1),round(ew,1)))
    return out
def hours(s):
    s=(s or '').lower()
    m=re.search(r'(\d+(?:\.\d+)?)\s*(minute|hour|day|week|month)',s)
    if not m: return -1 if ('none' in s or 'no timer' in s or 'once' in s or 'non' in s) else 0
    n=float(m[1]); return n*{'minute':1/60,'hour':1,'day':24,'week':168,'month':720}[m[2]]
def num(s):
    m=re.search(r'(\d+)',s or ''); return int(m[1]) if m else 0
def clean(s): return re.sub(r'\s+',' ',(s or '').replace('\t',' ')).strip()
def tags(cats,s):
    t=[]
    C=' '.join(cats).lower()
    if 'kill task' in C or (s.get('Kill Task') or '').strip(): t.append('kill')
    if 'fellowship' in C or 'fellow' in (s.get('Quest Type') or '').lower(): t.append('group')
    if 'solo' in C: t.append('solo')
    if 'society' in C: t.append('society')
    if 'retired' in C: t.append('retired')
    if 'flag' in C or 'flagging' in C: t.append('flag')
    if 'jumping' in C: t.append('jump')
    if 'luminance' in C: t.append('lum')
    if 'augmentation' in C or 'aug' in clean(' '.join(cats)).lower().split(): t.append('aug')
    return ','.join(t)
STOP={'quest','task','kill','with','from','the','and','defeat','collection','tier','part','mission','retrieval','delivery','killing','hunt','hunting','search','rescue','lost'}
# ---- build
rows=[]; chunks=collections.defaultdict(list); linked=0; placed=0
for i,q in enumerate(sorted(d['quests'],key=lambda x:x['title'].lower()),1):
    s,r=q['s'],q['r']
    who=clean(s.get('Starts With') or s.get('Starts with'))
    at=clean(s.get('Starts At') or s.get('Start Location'))
    timer=hours(s.get('Repeat Timer') or s.get('Timer'))
    # Who gives it, in the ACE data: names in "Starts With", split.
    flags=[]; place=''
    for nm in re.split(r'\s*(?:,| or | and |/)\s*',who):
        ws=byname.get(nm.strip().lower(),[])
        for w in ws:
            for a,qq in sorted(stamps.get(w,())):
                if a in('StampQuest','SetQuestCompletions','IncrementQuest','UpdateQuest'):
                    qn,delta,mx=quests[qq]
                    if qn not in flags: flags.append(qn)
            if not place and inst[w]:
                c,x,y,z=inst[w][0]; place='%d %.2f %.2f %.2f'%(c,x,y,z)
    # Quest names of the ACE data that carry the title's own words ("Hoshino", "Kei") and a wait: the
    # completion's timer is often stamped by someone else than the giver.
    words=[w.lower() for w in re.findall(r"[A-Za-z]{4,}",q['title']) if w.lower() not in STOP]
    if words:
        for qq,(qn,delta,mx) in quests.items():
            if delta>0 and all(w in qq for w in words[:2]) and qn not in flags:
                flags.append(qn)
    # A timer flag first: the one whose wait matches the wiki's timer, else any with a wait.
    def key(f):
        delta=quests[f.lower()][1]
        return (0 if timer>0 and abs(delta/3600-timer)<1 else 1 if delta>0 else 2)
    flags.sort(key=key)
    if flags: linked+=1
    wc=wcoords(at)
    if place: placed+=1
    start = place or ('%.1f %.1f'%wc[0] if wc else '')
    xp=clean(r.get('Max XP Reward')); lum=clean(r.get('Luminance Reward')); items=clean(r.get('Item Reward'))
    other=clean(r.get('Other Reward')); title=clean(r.get('Title Reward'))
    reward='; '.join(x for x in [ (xp and xp not in('0','None') and ('XP '+xp)) or '', (lum and lum not in('0','None','??','?') and ('Luminance '+lum)) or '', items, other, title and title!='None' and ('Title: '+title) or ''] if x)
    secs=[x for x in q['secs'] if x['t'].strip()]
    chunk=(i-1)//40+1
    rows.append('\t'.join([str(i),clean(q['title']),str(num(s.get('Level'))),str(num(s.get('Recommended Level'))),clean(s.get('Quest Type')),
        ('%g'%timer),who,at,start,clean(s.get('Route')),reward[:600],tags(q['cats'],s),','.join(flags[:6]),str(chunk),
        '|'.join(clean(x['h']) for x in secs)[:400]]))
    body=['@@%d'%i]
    for x in secs:
        body.append('## '+clean(x['h']))
        body.append(x['t'].replace('\r','').strip())
    chunks[chunk].append('\n'.join(body))
open(OUT+'/index.txt','w').write('# Retail quests: from the Asheron\'s Call Community Wiki (asheron.fandom.com, CC BY-SA 3.0), with quest\n# givers\' places and /myquests names from the ACE world data (AGPL-3.0). Read '+d['fetched'][:10]+'.\n# id\ttitle\tlevel\trecommended\ttype\ttimer hours (-1 none)\tstarts with\tstarts at\tplace\troute\trewards\ttags\tflags\tchunk\tsteps\n'+'\n'.join(rows)+'\n')
for c,b in chunks.items():
    open(OUT+'/walk%d.txt'%c,'w').write('\n'.join(b)+'\n')
print('quests',len(rows),'linked to /myquests',linked,'with an exact place',placed,'chunks',len(chunks),file=sys.stderr)
# ---- augmentations
aug=[]
for sec in d['aug']['XP Augmentation']:
    rs=sec['rows']
    if not rs or rs[0][:1]!=['Name']: continue
    group=re.sub(r'\[.*$','',sec['sec']).strip()
    last=None
    for r in rs[1:]:
        if len(r)<4: continue
        name,eff,cost,rep=r[0],r[1],r[2],r[3]
        npc=r[4] if len(r)>4 else ''; loc=r[5] if len(r)>5 else ''
        if not npc and last: npc,loc=last
        last=(npc,loc) if npc else last
        most=1 if rep.strip().lower().startswith('no') else num(rep) or 1
        shared='across all' in rep.lower()
        ws=byname.get(npc.lower(),[]); place=''
        if ws and inst[ws[0]]:
            c,x,y,z=inst[ws[0]][0]; place='%d %.2f %.2f %.2f'%(c,x,y,z)
        aug.append('\t'.join(['xp',group,clean(name),clean(eff)[:200],clean(cost),str(most),'shared' if shared else '',clean(npc),clean(loc),place]))
for sec in d['aug']['Luminance Augmentation']:
    rs=sec['rows']; group=re.sub(r'\[.*$','',sec['sec']).strip()
    items='Items' in group
    k=0
    while k<len(rs):
        r=rs[k]; k+=1
        if len(r)<4 or r[1] in('NPC','Effect') or r[0] in('Name','Cost'): continue
        if r[0]=='N/A':
            # (No icon cell: the item is the name.)
            name,npc,cost,eff=(r[3] if len(r)>3 else r[1]),r[1],r[2],''
            most=1
        else:
            name,npc=r[1],r[2]
            if re.match(r'^[\d,]+$',name) and aug:
                # The rest of the levels above, on a row of their own.
                prev=aug[-1].split('\t')
                more=[c for c in [r[1]]+[r[n] for n in range(3,len(r),2)] if re.match(r'^[\d,]+$',c)]
                prev[4]=prev[4].replace(' luminance','')+' / '+' / '.join(more)+' luminance'
                prev[5]=str(int(prev[5])+len(more))
                if not prev[3] and len(rs)>k and len(rs[k])==1: prev[3]=clean(rs[k][0])[:200]
                aug[-1]='\t'.join(prev)
                continue
            desc=rs[k][0] if k<len(rs) and len(rs[k])==1 and rs[k][0] else ''
            if items:
                cost=r[3]; most=1; eff=(r[4] if len(r)>4 else '')
            else:
                lv=r[3:]; costs=[lv[n] for n in range(0,len(lv),2) if re.match(r'^[\d,]+$',lv[n].strip())]
                most=len(costs); cost=' / '.join(costs); eff=desc
        ws=byname.get(npc.lower(),[]); place=''
        if ws and inst[ws[0]]:
            c,x,y,z=inst[ws[0]][0]; place='%d %.2f %.2f %.2f'%(c,x,y,z)
        aug.append('\t'.join(['lum',group,clean(name),clean(eff)[:200],clean(cost)+' luminance',str(most),'',clean(npc),'',place]))
open(OUT+'/augs.txt','w').write('# Augmentations: from the Asheron\'s Call Community Wiki (asheron.fandom.com, CC BY-SA 3.0): XP Augmentation and\n# Luminance Augmentation pages; NPC places from the ACE world data.\n# kind\tgroup\tname\teffect\tcost\tmost\tshared\tnpc\twhere\tplace\n'+'\n'.join(aug)+'\n')
print('augs',len(aug),'placed',sum(1 for a in aug if a.split('\t')[-1]),file=sys.stderr)
