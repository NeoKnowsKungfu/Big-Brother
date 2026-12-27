# Makes a plugin source for Pyreal's Plugins screen: plugins.json and the two zips it lists.
# Usage: python3 source.py <setup folder's files/> <out folder> <name> <notes>
import hashlib, json, os, re, shutil, sys, zipfile, datetime
files, out, name, notes = sys.argv[1:5]
os.makedirs(out, exist_ok=True)
plugins = []
for n in ('BigBrother', 'Tank'):
    data = open(os.path.join(files, n + '.zip'), 'rb').read()
    toml = zipfile.ZipFile(os.path.join(files, n + '.zip')).read('plugin.toml').decode()
    one = lambda k: re.search(r'(?m)^%s\s*=\s*"([^"]+)"' % k, toml).group(1)
    j = json.load(open(os.path.join(files, n + '.json')))
    rel = j['release']
    perms = sorted(re.findall(r'(?m)^"([a-z]+\.[a-z]+|messages)"\s*=', toml.split('[permissions]')[1].split('\n[')[0]))
    m = re.search(r'(?m)^domains\s*=\s*\[([^\]]*)\]', toml)
    doms = re.findall(r'"([^"]+)"', m.group(1)) if m else []
    # What the list says must be what the package says, or Pyreal refuses it.
    assert one('id') == j['id'] and one('version') == rel['version'] and one('api') == rel['api'], (n, one('id'), one('version'), one('api'), j['id'], rel['version'], rel['api'])
    assert perms == sorted(rel['permissions']) and doms == rel['domains'], (n, perms, rel['permissions'], doms)
    assert hashlib.sha256(data).hexdigest() == rel['sha256'], n
    z = '%s-%s.zip' % (j['id'], rel['version'])
    shutil.copyfile(os.path.join(files, n + '.zip'), os.path.join(out, z))
    plugins.append(dict(id=j['id'], name=rel['name'], version=rel['version'], api=rel['api'], description=rel['description'], authors=rel['authors'],
        homepage='https://github.com/NeoKnowsKungfu/Big-Brother', permissions=perms, domains=doms, zip=z, sha256=rel['sha256'],
        # (No size: Pyreal 0.6.0 takes it as its download limit, and refuses a file of exactly that many bytes. The SHA-256 checks it.)
        notes=notes, released=datetime.date.today().isoformat()))
with open(os.path.join(out, 'plugins.json'), 'w') as f:
    json.dump(dict(format=1, name=name, plugins=plugins), f, indent=2); f.write('\n')
print([(p['id'], p['version'], p['sha256'][:12]) for p in plugins])
