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

host = ROOT / 'host/pc_thin.mjs'
h = host.read_text()
def asset_id(url):
    global h
    if f"'{url}'" in h:
        return h[:h.index(f"'{url}'")].count("'assets/") - 0
    # append before closing ]; of ASSET
    ids = re.findall(r"'assets/[^']+', // (\d+)", h)
    nid = max(map(int, ids)) + 1
    h = h.replace("\n];", f"\n  '{url}', // {nid}\n];", 1)
    return nid
mid = asset_id(model[0])
eid = asset_id(env[0]) if env else None
host.write_text(h)

rt = f'''// {path} thin port (glb + envAtlas template; drag orbit). Original: playcanvas/engine
// examples/src/examples/{path}/example.mjs
unsafe extern "C" {{
    fn pc_entity() -> i32;
    fn pc_root() -> i32;
    fn pc_add_child(p: i32, c: i32) -> i32;
    fn pc_add_camera(h: i32) -> i32;
    fn pc_add_light(h: i32, kind: i32) -> i32;
    fn pc_set_position(h: i32, x: f64, y: f64, z: f64) -> i32;
    fn pc_set_euler(h: i32, x: f64, y: f64, z: f64) -> i32;
    fn pc_set_scale(h: i32, x: f64, y: f64, z: f64) -> i32;
    fn pc_set3(h: i32, prop: i32, x: f64, y: f64, z: f64) -> i32;
    fn pc_load_model(h: i32, asset: i32) -> i32;
    fn pc_set_env(asset: i32, intensity: f64) -> i32;
    fn pc_look_at(h: i32, x: f64, y: f64, z: f64) -> i32;
    fn pc_enable_orbit(h: i32, x: f64, y: f64, z: f64) -> i32;
}}
pub fn init() -> i32 {{
    let root: i32 = unsafe {{ pc_root() }};
'''
if eid is not None:
    rt += f'    unsafe {{ pc_set_env({eid}, {inten if "." in inten else inten + ".0"}); }}\n'
rt += f'''    let model: i32 = unsafe {{ pc_entity() }};
    unsafe {{ pc_load_model(model, {mid}); }}
    unsafe {{ pc_set_euler(model, {fnum(euler)}); }}
    unsafe {{ pc_set_position(model, {fnum(pos)}); }}
    unsafe {{ pc_set_scale(model, {fnum(scale)}); }}
    unsafe {{ pc_add_child(root, model); }}
    let camera: i32 = unsafe {{ pc_entity() }};
    unsafe {{ pc_add_camera(camera); }}
    unsafe {{ pc_set_position(camera, {fnum(cam)}); }}
    unsafe {{ pc_add_child(root, camera); }}
    unsafe {{ pc_enable_orbit(camera, {fnum(focus)}); }}
    let light: i32 = unsafe {{ pc_entity() }};
    unsafe {{ pc_add_light(light, 0); }}
    unsafe {{ pc_set_euler(light, 45.0, 180.0, 0.0); }}
    unsafe {{ pc_add_child(root, light); }}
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
