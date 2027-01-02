#!/usr/bin/env python3
"""Generate asset manifest + JS table + rt constants from one source.
Usage: gen_manifest.py <manifest.json> <out.mjs> <out.rt>
Manifest: {scene, version:1, assets:[{name,kind,path}]} id = index,
append-only, null = retired slot. Loud fail on dup name / bad kind /
unknown version / extension mismatch."""
import json, re, sys
KINDS = {'glb': {'.glb', '.gltf'}, 'texture': {'.png', '.jpg', '.jpeg', '.webp'},
         'env': {'.png'}, 'obj': {'.obj'}}
m = json.load(open(sys.argv[1]))
if m.get('version') != 1: sys.exit('manifest: unknown version')
names = set()
for i, a in enumerate(m['assets']):
    if a is None: continue
    if not re.fullmatch(r'[a-z0-9_]+', a['name']): sys.exit(f"manifest: bad name {a['name']}")
    if a['name'] in names: sys.exit(f"manifest: dup name {a['name']}")
    names.add(a['name'])
    if a['kind'] not in KINDS: sys.exit(f"manifest: bad kind {a['kind']}")
    ext = '.' + a['path'].rsplit('.', 1)[-1].lower()
    if ext not in KINDS[a['kind']]: sys.exit(f"manifest: kind/ext mismatch {a}")
paths = [None if a is None else a['path'] for a in m['assets']]
open(sys.argv[2], 'w').write(
    '// AUTO-GENERATED from manifest - do not edit\nexport const ASSETS = '
    + json.dumps(paths) + ';\n')
open(sys.argv[3], 'w').write(
    '// AUTO-GENERATED from manifest - do not edit\n' + ''.join(
        f"pub const ASSET_{a['name'].upper()}: i32 = {i};\n"
        for i, a in enumerate(m['assets']) if a))
print(f"manifest ok: {len(paths)} assets")
