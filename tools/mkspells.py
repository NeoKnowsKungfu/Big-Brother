import os as _os
ROOT=_os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))
ACE=_os.environ.get("ACE_WORLD", _os.path.join(ROOT,"..","ace-world"))  # the ACEmulator world data: patches/Database/Patches and base/Database/3-Core
WIKIJSON=_os.environ.get("BB_WIKI", _os.path.join(ROOT,"..","wiki.json"))  # the Quest Summary export from asheron.fandom.com
import re,glob,collections
S={}
for d in(ACE+'/base/Database/3-Core/9 WeenieDefaults/SQL/Scroll/**/*.sql',ACE+'/patches/Database/Patches/9 WeenieDefaults/Scroll/**/*.sql'):
    for f in glob.glob(d,recursive=True):
        t=open(f,encoding='utf8',errors='replace').read()
        w=int(re.search(r'INSERT INTO `weenie` .*?VALUES \((\d+)',t,re.S)[1])
        m=re.search(r'\(%d,\s*28,\s*(\d+)\) /\* Spell(?: - (.*?))? \*/'%w,t)
        if m: S[w]=(int(m[1]),m[2])
ids=sorted({a for a,_ in S.values()})
print(len(S),len(ids),list(S.values())[:5],ids[:5],ids[-5:])
open(ROOT+'/bigbrother/scrolls.lua','w').write('-- The spells there are scrolls of, by id (a run of ids as { first, last }). Made from the ACEmulator project\'s world data.\nreturn {\n')
runs=[]
for i in ids:
    if runs and i==runs[-1][1]+1: runs[-1][1]=i
    else: runs.append([i,i])
open(ROOT+'/bigbrother/scrolls.lua','a').write(''.join('\t{ %d, %d },\n'%tuple(r) for r in runs)+'}\n'); print(len(runs))
