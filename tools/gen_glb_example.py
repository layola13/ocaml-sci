#!/usr/bin/env python3
"""Generate thin main.rt for glb+envAtlas template examples.
Usage: gen_glb_example.py <cat/name> ; reads original example.mjs
from pc-engine-sparse, appends assets to host ASSET table."""
import re, sys, pathlib
ROOT = pathlib.Path.home() / 'workspace/pc-thin'
SRC = pathlib.Path.home() / 'workspace/pc-engine-sparse/examples/src/examples'
path = sys.argv[1]
src = (SRC / path / 'example.mjs').read_text()

def find(pat, default=None):
    m = re.search(pat, src)
    return m.groups() if m else default

model = find(r"url: '\./(assets/models/[^']+)'")
env = find(r"url: '\./(assets/cubemaps/[^']+)'")
if not model:
    sys.exit('no model asset, not glb template')
cam = find(r'camera\.setLocalPosition\(([^)]+)\)', ('0, 0, 5',))[0]
focus = find(r'focusPoint: new Vec3\(([^)]+)\)', ('0, 0, 0',))[0]
euler = find(r'leftEntity\.setLocalEulerAngles\(([^)]+)\)', ('0, 0, 0',))[0]
pos = find(r'leftEntity\.setPosition\(([^)]+)\)', ('0, 0, 0',))[0]
scale = find(r'leftEntity\.setLocalScale\(([^)]+)\)', ('1, 1, 1',))[0]
inten = find(r'skyboxIntensity = ([\d.]+)', ('1',))[0]

def fnum(s):
    out = []
    for x in s.split(','):
        x = x.strip()
        v = float(x)
        out.append(f'0.0 - {abs(v)}' if v < 0 else (x if '.' in x else x + '.0'))
    return ', '.join(out)

# ASSET id table lives in the RT host generator helper (tools/gen_host_js.rt);
# there is no shared thin host. New assets must be added there first.
h = (ROOT / 'tools/gen_host_js.rt').read_text()
_assets = re.search(r"const ASSET = \[(.*?)\];", h).group(1)
ASSETS = [x.strip().strip("'") if x.strip() != 'null' else None
          for x in _assets.split(',')]
def asset_id(url):
    if url in ASSETS:
        return ASSETS.index(url)
    raise SystemExit(f'gen_glb_example: asset not in gen_host_js.rt ASSET table: {url}')
mid = asset_id(model[0])
eid = asset_id(env[0]) if env else None
host.write_text(h)

rt = f'''// {path} thin port (glb + envAtlas template; drag orbit). Original: playcanvas/engine
// examples/src/examples/{path}/example.mjs
use pc;
pub fn init() -> i32 {{
    let root: i32 = unsafe {{ pc_app_root() }};
'''
if eid is not None:
    rt += f'    unsafe {{ pc_scene_envAtlas({eid}, {inten if "." in inten else inten + ".0"}); }}\n'
rt += f'''    let model: i32 = unsafe {{ pc_new_Entity() }};
    unsafe {{ pc_load_model(model, {mid}); }}
    unsafe {{ pc_setLocalEulerAngles(model, {fnum(euler)}); }}
    unsafe {{ pc_setLocalPosition(model, {fnum(pos)}); }}
    unsafe {{ pc_setLocalScale(model, {fnum(scale)}); }}
    unsafe {{ pc_addChild(root, model); }}
    let camera: i32 = unsafe {{ pc_new_Entity() }};
    unsafe {{ pc_addComponent_camera(camera); }}
    unsafe {{ pc_setLocalPosition(camera, {fnum(cam)}); }}
    unsafe {{ pc_addChild(root, camera); }}
    unsafe {{ pc_enable_orbit(camera, {fnum(focus)}); }}
    let light: i32 = unsafe {{ pc_new_Entity() }};
    unsafe {{ pc_addComponent_light(light, 0); }}
    unsafe {{ pc_setLocalEulerAngles(light, 45.0, 180.0, 0.0); }}
    unsafe {{ pc_addChild(root, light); }}
    return 0;
}}
pub fn tick(dt_micros: i32) -> i32 {{ return 1; }}
pub fn main() -> i32 {{ return 0; }}
'''
out = ROOT / 'examples/src/examples' / path
out.mkdir(parents=True, exist_ok=True)
(out / 'main.rt').write_text(rt)
tpl = (ROOT / 'examples/src/examples/misc/hello-world/index.html').read_text()
(out / 'index.html').write_text(tpl.replace('hello-world', path.split('/')[-1]))
print(path, 'model', model[0], mid, 'env', env[0] if env else None, eid)
