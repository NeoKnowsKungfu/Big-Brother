# Whether every quest's steps add up: what a step hands over, uses or combines must have come from a step before it (got, handed
# to you by someone talked or given to, made, or said as yours to bring). python3 flow.py [quest words]
import re, sys, collections
import doors as D
K=D.K; M,W,NAME,NM=K.M,K.W,K.NAME,K.NM
low=lambda s: M.norm(s).strip()
made=collections.defaultdict(set)
for a in dir(M):
    pass
HANDS=collections.defaultdict(set)
for w,es in K.BYW.items():
    for e in es:
        for x in e.gives: HANDS[low(NAME(w))].add(low(NAME(x[0] if isinstance(x,tuple) else x)))
RES=collections.defaultdict(set)
for i,l in K.RECIPE.items():
    if i in W:
        for a,b,_ in l:
            if a in W and b in W: RES[frozenset((low(NAME(a)),low(NAME(b))))].add(low(NAME(i)))
if __name__=='__main__':
    words=[a.lower() for a in sys.argv[1:]]; n=0
    for t,ls in D.quests():
        if words and not any(x in t.lower() for x in words): continue
        got=set(); said=''; bad=[]
        for l in ls:
            s=re.sub(r'^((try|unless \[[^\]]*\]|unless \S+) )+','',l); s=re.sub(r' (@|~~) .*','',s); op,_,r=s.partition(' ')
            need=[]
            if op in('give','useon','combine'):
                a,b=[x.strip() for x in r.split(' > ')] if ' > ' in r else (r,''); a=re.sub(r' x\d+$','',a); need=[a]+([b] if op=='combine' else [])
            elif op=='useitem': need=[r]
            for x in need:
                if low(x) not in got and low(x) not in low(said): bad.append(l if len(l)<90 else l[:90])
            if op=='collect': got.add(low(re.sub(r' x\d+ from .*','',r)))
            elif op in('pickup',): got.add(low(r))
            elif op in('loot','grab'): got.add(low(r.split(' from ')[0]))
            elif op in('you','have'): said+=' '+r
            if op in('talk','give','use','useon'):
                who=r.split(' > ')[-1].split(' ! ')[0]
                if who=='@giver': got|=set().union(*HANDS.values()) if False else set()
                got|=HANDS.get(low(who),set())
            if op=='combine':
                k=frozenset(low(x) for x in need); got|=RES.get(k,set())
        if bad: n+=1; print(t,'|',' ; '.join(dict.fromkeys(re.sub(r' @ .*','',b) for b in bad)))
    print(n,'quests')
