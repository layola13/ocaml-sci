#!/usr/bin/env python3
"""gen_host_js: main.rt + host/pc.rt -> <example>/host.mjs (AUTO-GENERATED).

Full-RT rule (2027-01-02): no shared pc_thin. Each example's JS is
generated from the pc_* externs its main.rt actually uses; every entry
is a direct PlayCanvas passthrough (extern name = pc API). Logic stays
in RT. Loud-fail on used-but-undeclared or declared-but-no-template.
Usage: gen_host_js.py <dir-with-main.rt>
"""
import re, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

# --- direct passthrough templates, one per extern name ---
T = {}
def t(name, body): T[name] = body

t('pc_new_Entity', "() => put({ e: new pc.Entity() })")
t('pc_app_root', "() => put({ e: app.root })")
t('pc_addChild', "([p, c]) => { get(p).e.addChild(get(c).e); return 0n; }")
t('pc_lookAt', "([h, x, y, z]) => { get(h).e.lookAt(f64(x), f64(y), f64(z)); return 0n; }")
for m in ('setLocalPosition', 'setLocalEulerAngles', 'setLocalScale'):
    t(f'pc_{m}', f"([h, x, y, z]) => {{ get(h).e.{m}(f64(x), f64(y), f64(z)); return 0n; }}")
for shape in ('box', 'sphere', 'plane', 'capsule', 'cylinder', 'cone', 'torus'):
    t(f'pc_addComponent_render_{shape}',
      f"([h]) => {{ const o = get(h); o.mat = new pc.StandardMaterial(); "
      f"o.e.addComponent('render', {{ type: '{shape}', material: o.mat }}); return 0n; }}")
t('pc_addComponent_camera', "([h]) => { get(h).e.addComponent('camera'); return 0n; }")
t('pc_addComponent_light', """([h, kind]) => {
      if (i32(kind) === 3) {
        fetch('/assets/json/area-light-luts.json').then(r => r.json()).then(luts => {
          app.setAreaLightLuts(luts.LTC_MAT_1, luts.LTC_MAT_2);
          app.scene.lighting.areaLightsEnabled = true;
          app.scene.lighting.areaLightDiskEnabled = false;
          app.scene.lighting.areaLightSphereEnabled = false;
          app.scene.lighting.shadowsEnabled = false;
        });
        get(h).e.addComponent('light', { type: 'omni', shape: pc.LIGHTSHAPE_RECT, falloffMode: pc.LIGHTFALLOFF_INVERSESQUARED });
      } else if (i32(kind) === 2) get(h).e.addComponent('light', { type: 'spot', falloffMode: pc.LIGHTFALLOFF_INVERSESQUARED });
      else get(h).e.addComponent('light', { type: ['directional', 'point', 'spot'][i32(kind)] });
      return 0n;
    }""")
# material scalar fields: pc_material_<field> = mat.<field> = v; mat.update()
for f in ('opacity', 'metalness', 'glossiness', 'emissiveIntensity', 'blendType',
          'cull', 'alphaTest', 'clearCoat', 'clearCoatGlossiness', 'anisotropy',
          'refraction', 'refractionIndex'):
    t(f'pc_material_{f}', f"([h, v]) => {{ const o = get(h); o.mat.{f} = f64(v); o.mat.update(); return 0n; }}")
for f in ('useMetalness', 'depthWrite', 'depthTest', 'useLighting'):
    t(f'pc_material_{f}', f"([h, v]) => {{ const o = get(h); o.mat.{f} = !!f64(v); o.mat.update(); return 0n; }}")
for f in ('diffuse', 'emissive', 'specular'):
    t(f'pc_material_{f}', f"([h, x, y, z]) => {{ const o = get(h); o.mat.{f}.set(f64(x), f64(y), f64(z)); o.mat.update(); return 0n; }}")
t('pc_material_roughness', "([h, v]) => { const o = get(h); o.mat.glossiness = 1 - f64(v); o.mat.update(); return 0n; }")
t('pc_material_emissiveIntensityMul', "([h, v]) => { const o = get(h); o.mat.emissiveIntensity *= f64(v); o.mat.update(); return 0n; }")
t('pc_material_ambientBlack', "([h, v]) => { const o = get(h); o.mat.ambient.set(0, 0, 0); o.mat.update(); return 0n; }")
# light / camera / scene fields
for f in ('intensity', 'range', 'innerConeAngle', 'outerConeAngle', 'volumetricScattering'):
    t(f'pc_light_{f}', f"([h, v]) => {{ get(h).e.light.{f} = f64(v); return 0n; }}")
t('pc_light_castShadows', "([h, v]) => { get(h).e.light.castShadows = !!f64(v); return 0n; }")
t('pc_light_color', "([h, x, y, z]) => { get(h).e.light.color.set(f64(x), f64(y), f64(z)); return 0n; }")
for f in ('fov', 'nearClip', 'farClip'):
    t(f'pc_camera_{f}', f"([h, v]) => {{ get(h).e.camera.{f} = f64(v); return 0n; }}")
t('pc_scene_skyboxIntensity', "([h, v]) => { app.scene.skyboxIntensity = f64(v); return 0n; }")
t('pc_scene_fogType', "([h, v]) => { app.scene.fog.type = ['none', 'linear', 'exp', 'exp2'][f64(v)] || 'none'; return 0n; }")
t('pc_scene_fogDensity', "([h, v]) => { app.scene.fog.density = f64(v); return 0n; }")
t('pc_scene_fogColor', "([h, x, y, z]) => { app.scene.fog.color.set(f64(x), f64(y), f64(z)); return 0n; }")
# named assets: url literal is the RT-chosen asset, JS only loads it
t('pc_scene_envAtlas_studio', "([intensity]) => envAtlas('assets/cubemaps/studio-env-atlas.png', intensity)")
t('pc_scene_envAtlas_car_showroom', "([intensity]) => envAtlas('assets/cubemaps/car-showroom-env-atlas.png', intensity)")
t('pc_load_model_car_concept', "([h]) => loadModel(h, 'assets/models/car-concept.glb')")
t('pc_load_model_car_showroom', "([h]) => loadModel(h, 'assets/models/car-showroom.glb')")
t('pc_model_material', """([h, nameId]) => {
      const names = ['Glass', 'Floor', 'PlatformTop', 'Wall', 'Ceiling', 'Panel', 'LightStrip', 'Headlight', 'Brakelight', 'Dashboard'];
      const a = get(h).asset; if (!a) return -3n;
      const found = a.resource.materials.find(x => x.resource.name === names[i32(nameId)]);
      const m = found && found.resource;
      if (!m) return -3n;
      return put({ mat: m });
    }""")
t('pc_frame_set', """([h, path, v]) => {
      const e = get(h).e;
      if (!e._frame) e._frame = new pc.CameraFrame(app, e.camera);
      const P = ['rendering.samples', 'bloom.intensity', 'bloom.blurLevel', 'bloom.threshold',
        'vignette.inner', 'vignette.outer', 'vignette.curvature', 'vignette.intensity',
        'colorLUT.intensity', 'rendering.toneMapping', 'bloom.enabled', 'enabled',
        'taa.enabled', 'ssao.enabled', 'ssao.intensity', 'dof.enabled', 'dof.focusDistance', 'dof.focusRange',
        'volumetricFog.enabled', 'volumetricFog.density', 'volumetricFog.heightBase', 'volumetricFog.heightFalloff',
        'volumetricFog.anisotropy', 'volumetricFog.intensity', 'volumetricFog.ambientIntensity',
        'volumetricFog.maxDistance', 'volumetricFog.steps', 'volumetricFog.scale',
        'volumetricFog.localSpotLights', 'volumetricFog.localSteps', 'volumetricFog.localIntensity'];
      const key = P[i32(path)]; if (!key) throw new Error('host: bad frame path ' + path);
      const parts = key.split('.'); let o = e._frame;
      for (let i = 0; i < parts.length - 1; i++) o = o[parts[i]];
      if (!o) throw new Error('host: frame path missing ' + key);
      o[parts.at(-1)] = f64(v);
      e._frame.update();
      return 0n;
    }""")
t('pc_geo_vertex', """([h, x, y, z, nx, ny, nz, r, g, b]) => {
      const o = get(h); o.geo = o.geo || { p: [], n: [], c: [], i: [] };
      o.geo.p.push(f64(x), f64(y), f64(z));
      o.geo.n.push(f64(nx), f64(ny), f64(nz));
      o.geo.c.push(f64(r) * 255, f64(g) * 255, f64(b) * 255, 255);
      return 0n;
    }""")
t('pc_geo_index', "([h, a, b, c]) => { get(h).geo.i.push(i32(a), i32(b), i32(c)); return 0n; }")
t('pc_geo_mesh', """([h]) => {
      const o = get(h), geo = new pc.Geometry();
      geo.positions = o.geo.p; geo.normals = o.geo.n;
      geo.colors = o.geo.c; geo.indices = o.geo.i;
      o.e.addComponent('render', { type: 'asset' });
      o.mat.diffuseVertexColor = true; o.mat.vertexColorGamma = true; o.mat.update();
      o.e.render.meshInstances = [new pc.MeshInstance(pc.Mesh.fromGeometry(app.graphicsDevice, geo), o.mat, o.e)];
      return 0n;
    }""")
t('pc_logo_point', "([h, idx, x, y]) => { const o = get(h); o.logoPts = o.logoPts || []; o.logoPts[i32(idx)] = [f64(x), f64(y)]; return 0n; }")
t('pc_logo_mesh', """([h, size, depth]) => {
      const pts = get(h).logoPts; if (!pts) return -3n;
      const P = [], N = [], I = [];
      for (const sign of [1, -1]) {
        const pp = pts.map(([x, y]) => [sign * x * f64(size) / 512, sign * y * f64(size) / 512]);
        const front = P.length / 3;
        pp.forEach(([x, y]) => { P.push(x, y, f64(depth)); N.push(0, 0, 1); });
        [0, 4, 1, 0, 5, 4, 1, 3, 2, 1, 4, 3].forEach(i => I.push(front + i));
        pp.forEach(([x0, y0], i) => { const [x1, y1] = pp[(i + 1) % pp.length];
          const len = Math.hypot(x1 - x0, y1 - y0), w = P.length / 3;
          P.push(x0, y0, 0, x1, y1, 0, x1, y1, f64(depth), x0, y0, f64(depth));
          for (let j = 0; j < 4; j++) N.push((y0 - y1) / len, (x1 - x0) / len, 0);
          I.push(w, w + 2, w + 1, w, w + 3, w + 2); });
      }
      const geo = new pc.Geometry(); geo.positions = P; geo.normals = N; geo.indices = I;
      get(h).logoMesh = pc.Mesh.fromGeometry(app.graphicsDevice, geo); return 0n;
    }""")
t('pc_logo_place', """([h, x, y, z, ex, ey, ez]) => {
      const src = get(h), e = new pc.Entity();
      e.addComponent('render', { type: 'asset' });
      const lm = new pc.StandardMaterial();
      lm.diffuse.set(1, 0.98, 0.96); lm.emissive.set(1, 0.949, 0.902);
      lm.emissiveIntensity = 8; lm.glossiness = 0.7; lm.update();
      e.render.meshInstances = [new pc.MeshInstance(src.logoMesh, lm, e)];
      e.setLocalPosition(f64(x), f64(y), f64(z));
      e.setLocalEulerAngles(f64(ex), f64(ey), f64(ez));
      src.e.addChild(e); return 0n;
    }""")
t('pc_planar_reflection', """([cam, room]) => {
      import('../../../../../vendor/planar-renderer.mjs').then(({ PlanarRenderer }) => {
        const world = app.scene.layers.getLayerById(pc.LAYERID_WORLD);
        const floor = new pc.Layer({ name: 'Floor' });
        app.scene.layers.insert(floor, 1);
        const roomE = get(room).e;
        ['Floor', 'PlatformTop'].forEach(n => { const e = roomE.findByName(n); if (e && e.render) e.render.layers = [floor.id]; });
        const mainCam = get(cam).e;
        if (mainCam.camera) mainCam.camera.layers = [world.id, floor.id, pc.LAYERID_UI];
        const refl = new pc.Entity('ReflectionCamera');
        refl.addComponent('camera', { layers: [world.id], priority: -1 });
        refl.addComponent('script');
        const pr = refl.script.create(PlanarRenderer, { properties: { sceneCameraEntity: mainCam, mipmaps: true, hdr: true, scale: 1, planePoint: new pc.Vec3(0, 0.12, 0), planeNormal: new pc.Vec3(0, 1, 0) } });
        app.root.addChild(refl);
        app.on('update', () => {
          const tex = pr.frameUpdate();
          const a = get(room).asset; if (!a) return;
          ['Floor', 'PlatformTop'].forEach(n => { const x = a.resource.materials.find(y => y.resource.name === n); if (x) { x.resource.planarReflectionMap = tex; x.resource.planarReflectionMatrix = pr.viewProjectionMatrix; x.resource.update(); } });
        });
      });
      return 0n;
    }""")
t('pc_aspect_milli', "() => BigInt(Math.round(innerWidth / innerHeight * 1000))")
t('pc_mouse_dx', "() => { const v = input.dx; input.dx = 0; return BigInt(v); }")
t('pc_mouse_dy', "() => { const v = input.dy; input.dy = 0; return BigInt(v); }")
t('pc_wheel', "() => { const v = input.wheel; input.wheel = 0; return BigInt(v); }")

HEADER = """// AUTO-GENERATED by tools/gen_host_js.py from main.rt + host/pc.rt - do not edit.
// Full-RT: no shared thin host. Only the pc_* externs this example's RT uses,
// each a direct PlayCanvas passthrough. All logic is in main.rt.
const f64 = bits => { const b = new ArrayBuffer(8); new DataView(b).setBigUint64(0, BigInt.asUintN(64, bits), true); return new DataView(b).getFloat64(0, true); };
const i32 = v => Number(BigInt.asIntN(32, v));
export function run(pc, logic) {
  const canvas = document.createElement('canvas');
  document.body.append(canvas);
  pc.WasmModule.setConfig('DracoDecoderModule', { glueUrl: '../../../../../assets/wasm/draco/draco.wasm.js', wasmUrl: '../../../../../assets/wasm/draco/draco.wasm.wasm', fallbackUrl: '../../../../../assets/wasm/draco/draco.js' });
  const app = new pc.Application(canvas, {});
  app.scene.clusteredLightingEnabled = true;
  app.setCanvasFillMode(pc.FILLMODE_FILL_WINDOW);
  app.setCanvasResolution(pc.RESOLUTION_AUTO);
  const objs = [null];
  const input = { dx: 0, dy: 0, wheel: 0 };
  let drag = null;
  addEventListener('mousedown', e => drag = [e.clientX, e.clientY]);
  addEventListener('mouseup', () => drag = null);
  addEventListener('mousemove', e => { if (drag) { input.dx += e.clientX - drag[0]; input.dy += e.clientY - drag[1]; drag = [e.clientX, e.clientY]; } });
  addEventListener('wheel', e => input.wheel += Math.sign(e.deltaY));
  const put = o => { objs.push(o); return BigInt(objs.length - 1); };
  const get = h => objs[i32(h)];
  const envAtlas = (url, intensity) => { const asset = new pc.Asset(url, 'texture', { url: '/' + url }, { type: pc.TEXTURETYPE_RGBP, mipmaps: false }); app.assets.add(asset); asset.ready(a => { app.scene.envAtlas = a.resource; app.scene.skybox = null; app.scene.skyboxIntensity = f64(intensity); }); app.assets.load(asset); return 0n; };
  const loadModel = (h, url) => { const asset = new pc.Asset(url, 'container', { url: '/' + url }); app.assets.add(asset); asset.on('error', e => console.error('host asset error', url, e)); asset.ready(a => { get(h).asset = a; get(h).e.addChild(a.resource.instantiateRenderEntity()); }); app.assets.load(asset); return 0n; };
  const host = {
"""
FOOTER = """  };
  for (const [name, fn] of Object.entries(host)) { logic.sa_set_host(name, fn); logic.sa_set_host(name + '__rt2sa_bits', fn); }
  logic.init();
  app.on('update', dt => logic.tick(Math.round(dt * 1000000)));
  app.start();
  return app;
}
"""

def main():
    d = Path(sys.argv[1]).resolve()
    declared = set(re.findall(r'fn\s+(pc_\w+)\s*\(', (ROOT / 'host/pc.rt').read_text()))
    used = sorted(set(re.findall(r'\b(pc_\w+)\b', (d / 'main.rt').read_text())))
    undeclared = [u for u in used if u not in declared]
    if undeclared:
        sys.exit(f'gen_host_js: REJECT used but not declared in host/pc.rt: {undeclared}')
    missing = [u for u in used if u not in T]
    if missing:
        sys.exit(f'gen_host_js: REJECT no passthrough template for: {missing}')
    body = ''.join(f'    {u}: {T[u]},\n' for u in used)
    (d / 'host.mjs').write_text(HEADER + body + FOOTER)
    print(f'gen_host_js: {d.name}/host.mjs {len(used)} externs')

if __name__ == '__main__':
    main()
