import re,subprocess,sys
# Names read as globals in a file that the same file declares as top-level locals: a use before the local exists.
for f in sys.argv[1:]:
    src=open(f).read()
    locs=set(re.findall(r'^local function ([A-Za-z_]\w*)',src,re.M))
    for m in re.finditer(r'^local ([A-Za-z_][\w, ]*?)\s*=',src,re.M):
        for n in m.group(1).split(','): locs.add(n.strip())
    for m in re.finditer(r'^local ([A-Za-z_]\w*)\s*$',src,re.M): locs.add(m.group(1))
    out=subprocess.run(['texluac','-p','-l','-l',f],capture_output=True,text=True).stdout+subprocess.run(['texluac','-p','-l',f],capture_output=True,text=True).stderr
    gl=set()
    for m in re.finditer(r'[GS]ETTABUP.*_ENV "([A-Za-z_]\w*)"',out):
        gl.add(m.group(1))
    bad=sorted(gl & locs)
    if bad: print(f, bad)
