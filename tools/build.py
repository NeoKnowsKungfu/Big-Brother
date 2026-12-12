# Builds the Windows installer "Big Brother Setup N.exe" from this repository.
#
#   python3 tools/build.py N
#
# Needs Python 3 and Go 1.24 or newer. Writes dist/Big Brother Setup N/ (the setup folder)
# and dist/Big Brother Setup N.exe (the same folder in one file). The versions come from
# bigbrother/plugin.toml and tank/plugin.toml.
import hashlib, io, json, os, re, shutil, subprocess, sys, zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
STAMP = (2026, 1, 1, 0, 0, 0)  # fixed, so the same files give the same zip


def version_of(plugin):
    text = open(os.path.join(ROOT, plugin, 'plugin.toml'), encoding='utf-8').read()
    m = re.search(r'^version\s*=\s*"([^"]+)"', text, re.M)
    if not m:
        sys.exit(plugin + '/plugin.toml has no version')
    if not re.search(r'^id\s*=\s*"[^"]+"', text, re.M):
        sys.exit(plugin + '/plugin.toml has no id')
    return m.group(1)


def zip_folder(folder):
    src = os.path.join(ROOT, folder)
    names = []
    for r, dirs, fs in os.walk(src):
        dirs[:] = [d for d in dirs if d != '__pycache__']
        for f in fs:
            path = os.path.join(r, f)
            if os.path.getsize(path) == 0:
                sys.exit('empty file: ' + os.path.relpath(path, ROOT))
            names.append(os.path.relpath(path, src).replace(os.sep, '/'))
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, 'w', zipfile.ZIP_DEFLATED) as z:
        for rel in sorted(names):
            zi = zipfile.ZipInfo(rel, STAMP)
            zi.compress_type = zipfile.ZIP_DEFLATED
            z.writestr(zi, open(os.path.join(src, rel), 'rb').read())
    return buf.getvalue()


def main():
    if len(sys.argv) != 2 or not sys.argv[1].isdigit():
        sys.exit('usage: python3 tools/build.py <setup number>')
    num = sys.argv[1]
    bb, tank = version_of('bigbrother'), version_of('tank')
    dist = os.path.join(ROOT, 'dist')
    out = os.path.join(dist, 'Big Brother Setup ' + num)
    shutil.rmtree(out, ignore_errors=True)
    shutil.copytree(os.path.join(ROOT, 'installer'), out, ignore=shutil.ignore_patterns('exe'))
    files = os.path.join(out, 'files')

    for folder, zname, jname, ver in (('bigbrother', 'BigBrother.zip', 'BigBrother.json', bb),
                                      ('tank', 'Tank.zip', 'Tank.json', tank)):
        data = zip_folder(folder)
        open(os.path.join(files, zname), 'wb').write(data)
        jpath = os.path.join(files, jname)
        meta = json.load(open(jpath, encoding='utf-8'))
        meta['release'].update(version=ver, sha256=hashlib.sha256(data).hexdigest(), size=len(data))
        open(jpath, 'w', encoding='utf-8').write(json.dumps(meta))

    ps1 = os.path.join(files, 'Setup.ps1')
    text = open(ps1, encoding='utf-8').read()
    text, n = re.subn(r"It should list Tank \S+ and Big Brother \S+\.",
                      'It should list Tank %s and Big Brother %s.' % (tank, bb), text)
    if n != 1:
        sys.exit('Setup.ps1: the version line was not found')
    open(ps1, 'w', encoding='utf-8').write(text)

    # The .exe carries the setup folder as payload.zip.
    exe_src = os.path.join(ROOT, 'installer', 'exe')
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, 'w', zipfile.ZIP_DEFLATED) as z:
        rels = sorted(os.path.relpath(os.path.join(r, f), out).replace(os.sep, '/')
                      for r, _, fs in os.walk(out) for f in fs)
        for rel in rels:
            zi = zipfile.ZipInfo(rel, STAMP)
            zi.compress_type = zipfile.ZIP_DEFLATED
            z.writestr(zi, open(os.path.join(out, rel), 'rb').read())
    open(os.path.join(exe_src, 'payload.zip'), 'wb').write(buf.getvalue())
    exe = out + '.exe'
    env = dict(os.environ, GOOS='windows', GOARCH='amd64', CGO_ENABLED='0')
    try:
        subprocess.run(['go', 'build', '-trimpath', '-ldflags', '-s -w -X main.setupNumber=' + num,
                        '-o', exe, '.'], cwd=exe_src, env=env, check=True)
    finally:
        os.remove(os.path.join(exe_src, 'payload.zip'))
    print('Big Brother %s, Tank %s' % (bb, tank))
    print(exe, os.path.getsize(exe))


if __name__ == '__main__':
    main()
