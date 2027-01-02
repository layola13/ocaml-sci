// pc-thin bottom layer: generic thin mapping rt/sla -> PlayCanvas.
// rt code mirrors the original example structure; every pc.*
// operation crosses as one extern call with handle + prop id.
// Handles are small ints; strings cross as ptr/len into SA memory
// is NOT available to host, so string-valued props use id tables
// (mesh kind, light type, ...) defined here, mirroring pc names.
export const MESH = ['box','sphere','plane','capsule','cylinder','cone','torus'];
export const LIGHT = ['directional','point','spot'];
// asset id table: rt passes id, host resolves URL (relative to site root)
export const ASSET = [
  'assets/models/statue.glb',        // 0
  'assets/textures/clouds.jpg', // 1
  'assets/models/ClearCoatTest.glb', // 2
  'assets/cubemaps/morning-env-atlas.png', // 3
  'assets/models/AnisotropyBarnLamp.glb', // 4
  'assets/models/AnisotropyDiscTest.glb', // 5
  'assets/models/AnisotropyRotationTest.glb', // 6
  'assets/models/AnisotropyStrengthTest.glb', // 7
  'assets/models/dispersion-test.glb', // 8
  'assets/cubemaps/helipad-env-atlas.png', // 9
  'assets/models/DiffuseTransmissionTest.glb', // 10
  'assets/cubemaps/table-mountain-env-atlas.png', // 11
  'assets/models/TransmissionRoughnessTest.glb', // 12
  'assets/models/playcanvas-cube.glb', // 13
  'assets/models/NormalTangentTest.glb', // 14
  'assets/models/geometry-camera-light.glb', // 15
  'assets/models/monkey.obj', // 16
  'assets/models/apartment.glb', // 17
  'assets/models/love.glb', // 18
  'assets/cube-luts/lut-blue.png', // 19
  'assets/models/terrain.glb', // 20
  'assets/models/bitmoji.glb', // 21
  'assets/animations/bitmoji/idle.glb', // 22
  'assets/animations/bitmoji/win-dance.glb', // 23
  'assets/models/car-concept.glb', // 24
  'assets/models/car-showroom.glb', // 25
  'assets/cubemaps/car-showroom-env-atlas.png', // 26
];
// prop ids for pc_set / pc_set3 (component property, f64 / vec3)
export const PROP = {
  // material
  diffuse: 1, emissive: 2, specular: 3, opacity: 4, metalness: 5,
  glossiness: 6, emissiveIntensity: 7, useMetalness: 8, blendType: 9,
  cull: 10, depthWrite: 11, depthTest: 12, alphaTest: 13,
  roughness: 14, clearcoat: 15, clearcoatGlossiness: 16,
  anisotropy: 17, transmission: 18, ior: 19,
  // light
  lightColor: 20, lightIntensity: 21, lightRange: 22,
  innerCone: 23, outerCone: 24, castShadows: 25, shadowDistance: 26,
  // camera
  fov: 30, nearClip: 31, farClip: 32, clearColor: 33,
  // scene / app
  fogDensity: 40, fogColor: 41, ambientLight: 42, exposure: 43,
  skyboxIntensity: 44, gamma: 45, toneMapping: 46,
  fogType: 47, fogStart: 48, fogEnd: 49,
  // entity
  enabled: 50,
};
const f64 = bits => { const b = new ArrayBuffer(8); new DataView(b).setBigUint64(0, BigInt.asUintN(64, bits), true); return new DataView(b).getFloat64(0, true); };
const i32 = v => Number(BigInt.asIntN(32, v));

export function createThinHost(pc, app) {
  const objs = [null]; // handle -> {e, mat}
  const put = o => { objs.push(o); return BigInt(objs.length - 1); };
  const get = h => objs[i32(h)];
  const tracked = [];
  const host = {
    pc_entity: () => put({ e: new pc.Entity() }),
    pc_root: () => put({ e: app.root }),
    pc_add_child: ([p, c]) => { get(p).e.addChild(get(c).e); return 0n; },
    pc_destroy: ([h]) => { get(h).e.destroy(); objs[i32(h)] = null; return 0n; },
    pc_set_position: ([h, x, y, z]) => { get(h).e.setPosition(f64(x), f64(y), f64(z)); return 0n; },
    pc_set_euler: ([h, x, y, z]) => { get(h).e.setEulerAngles(f64(x), f64(y), f64(z)); return 0n; },
    pc_set_scale: ([h, x, y, z]) => { get(h).e.setLocalScale(f64(x), f64(y), f64(z)); return 0n; },
    pc_rotate: ([h, x, y, z]) => { get(h).e.rotate(f64(x), f64(y), f64(z)); return 0n; },
    pc_add_render: ([h, kind]) => {
      const o = get(h); o.mat = new pc.StandardMaterial();
      o.e.addComponent('render', { type: MESH[i32(kind)], material: o.mat });
      return 0n;
    },
    pc_add_light: ([h, kind]) => { get(h).e.addComponent('light', { type: LIGHT[i32(kind)] }); return 0n; },
    pc_add_camera: ([h]) => { get(h).e.addComponent('camera'); return 0n; },
    pc_set: ([h, prop, v]) => { setProp(pc, app, get(h), i32(prop), f64(v)); return 0n; },
    pc_set3: ([h, prop, x, y, z]) => { setProp3(pc, app, get(h), i32(prop), f64(x), f64(y), f64(z)); return 0n; },
    pc_orbit: ([h, angle, r]) => { const a = f64(angle), rr = f64(r); get(h).e.setLocalPosition(rr * Math.sin(a), 0, rr * Math.cos(a)); return 0n; },
    pc_set_env: ([id, intensity]) => {
      const url = ASSET[i32(id)]; if (!url) throw new Error('pc-thin: bad asset ' + id);
      const asset = new pc.Asset(url, 'texture', { url: '/' + url });
      app.assets.add(asset);
      asset.ready(a => { app.scene.envAtlas = a.resource; app.scene.skyboxIntensity = f64(intensity); });
      app.assets.load(asset);
      return 0n;
    },
    pc_look_at: ([h, x, y, z]) => { get(h).e.lookAt(f64(x), f64(y), f64(z)); return 0n; },
    pc_track: ([h]) => { tracked.push(get(h)); return 0n; },
    pc_set_euler_all: ([x, y, z]) => { for (const o of tracked) o.e.setLocalEulerAngles(f64(x), f64(y), f64(z)); return 0n; },
    pc_random_color: ([h]) => { const o = get(h); o.mat.diffuse.set(Math.random(), Math.random(), Math.random()); o.mat.update(); return 0n; },
    pc_rand_kind: () => BigInt(Math.random() < 0.5 ? 0 : 1),
    // load glb scene, enable its lights, cycle its cameras from rt tick
    pc_load_scene: ([h, id]) => {
      const url = ASSET[i32(id)]; if (!url) throw new Error('pc-thin: bad asset ' + id);
      const asset = new pc.Asset(url, 'container', { url: '/' + url });
      app.assets.add(asset);
      asset.ready(a => {
        const e = a.resource.instantiateRenderEntity();
        get(h).e.addChild(e);
        get(h).cameras = e.findComponents('camera');
        for (const c of get(h).cameras) { c.aspectRatioMode = pc.ASPECT_AUTO; c.aperture = 4; c.shutter = 0.01; c.sensitivity = 500; c.enabled = false; }
        for (const l of e.findComponents('light')) l.enabled = true;
        if (get(h).cameras[0]) get(h).cameras[0].enabled = true;
      });
      app.assets.load(asset);
      return 0n;
    },
    pc_cycle_camera: ([h, idx]) => {
      const cams = get(h).cameras || [];
      cams.forEach((c, i) => c.enabled = i === i32(idx) % Math.max(cams.length, 1));
      return BigInt(cams.length);
    },
    pc_camera_count: ([h]) => BigInt((get(h).cameras || []).length),
    pc_load_obj: ([h, id]) => {
      const url = ASSET[i32(id)]; if (!url) throw new Error('pc-thin: bad asset ' + id);
      if (pc.ObjModelParser) app.loader.getHandler('model').addParser(new pc.ObjModelParser(app.graphicsDevice));
      app.assets.loadFromUrl('/' + url, 'model', (err, asset) => {
        if (err) { console.error(err); return; }
        const e = get(h).e;
        e.addComponent('model'); e.model.model = asset.resource;
        for (const mi of e.model.meshInstances) {
          const m = new pc.StandardMaterial();
          m.diffuse.set(Math.random(), Math.random(), Math.random()); m.update();
          mi.material = m;
        }
      });
      return 0n;
    },
    // drag orbit + wheel zoom around focus point (CameraControls thin form)
    pc_enable_orbit: ([h, fx, fy, fz]) => {
      const e = get(h).e, focus = new pc.Vec3(f64(fx), f64(fy), f64(fz));
      let yaw = 0, pitch = 0, dist = e.getPosition().distance(focus);
      const apply = () => {
        const y = yaw * Math.PI / 180, p = pitch * Math.PI / 180;
        e.setPosition(focus.x + dist * Math.sin(y) * Math.cos(p),
                      focus.y + dist * Math.sin(p),
                      focus.z + dist * Math.cos(y) * Math.cos(p));
        e.lookAt(focus);
      };
      const pos = e.getPosition().clone().sub(focus);
      yaw = Math.atan2(pos.x, pos.z) * 180 / Math.PI;
      pitch = Math.asin(pos.y / dist) * 180 / Math.PI;
      let drag = null;
      addEventListener('mousedown', ev => drag = [ev.clientX, ev.clientY]);
      addEventListener('mouseup', () => drag = null);
      addEventListener('mousemove', ev => {
        if (!drag) return;
        yaw -= (ev.clientX - drag[0]) * 0.3;
        pitch = Math.max(-89, Math.min(89, pitch + (ev.clientY - drag[1]) * 0.3));
        drag = [ev.clientX, ev.clientY]; apply();
      });
      addEventListener('wheel', ev => { dist = Math.max(0.1, dist * (1 + Math.sign(ev.deltaY) * 0.1)); apply(); });
      apply();
      return 0n;
    },
    // CameraFrame post chain: path-id table, rt drives numbers
    pc_frame_set: ([h, path, v]) => {
      const e = get(h).e;
      if (!e._frame) { e._frame = new pc.CameraFrame(app, e.camera); }
      const P = ['rendering.samples','bloom.intensity','bloom.blurLevel','bloom.threshold',
        'vignette.inner','vignette.outer','vignette.curvature','vignette.intensity',
        'colorLUT.intensity','rendering.toneMapping','bloom.enabled','enabled',
        'taa.enabled','ssao.enabled','ssao.intensity','dof.enabled','dof.focusDistance','dof.focusRange',
        'volumetricFog.enabled','volumetricFog.density','volumetricFog.heightBase','volumetricFog.heightFalloff',
        'volumetricFog.anisotropy','volumetricFog.intensity','volumetricFog.ambientIntensity',
        'volumetricFog.maxDistance','volumetricFog.steps','volumetricFog.scale'];
      const key = P[i32(path)]; if (!key) throw new Error('pc-thin: bad frame path ' + path);
      const parts = key.split('.'); let o = e._frame;
      for (let i = 0; i < parts.length - 1; i++) o = o[parts[i]];
      o[parts.at(-1)] = f64(v);
      e._frame.update();
      return 0n;
    },
    pc_frame_lut: ([h, id]) => {
      const e = get(h).e;
      if (!e._frame) e._frame = new pc.CameraFrame(app, e.camera);
      const url = ASSET[i32(id)];
      const asset = new pc.Asset(url, 'texture', { url: '/' + url });
      app.assets.add(asset);
      asset.ready(a => { e._frame.colorLUT.texture = a.resource; e._frame.update(); });
      app.assets.load(asset);
      return 0n;
    },
    pc_frame_light: ([h, lh]) => {
      const e = get(h).e;
      if (!e._frame) e._frame = new pc.CameraFrame(app, e.camera);
      e._frame.volumetricFog.light = get(lh).e.light;
      e._frame.update();
      return 0n;
    },
    pc_frame_tint: ([h, r, g, b]) => {
      const e = get(h).e;
      if (!e._frame) e._frame = new pc.CameraFrame(app, e.camera);
      e._frame.volumetricFog.tint.set(f64(r), f64(g), f64(b));
      e._frame.update();
      return 0n;
    },
    // 1D blend tree: model + two anim clips, rt drives blend 0..1
    pc_load_blend_anim: ([h, model, a, b]) => {
      const load = id => new Promise(res => {
        const url = ASSET[i32(id)];
        const asset = new pc.Asset(url, 'container', { url: '/' + url });
        app.assets.add(asset); asset.ready(x => res(x)); app.assets.load(asset);
      });
      Promise.all([load(model), load(a), load(b)]).then(([m, ia, ib]) => {
        const e = m.resource.instantiateRenderEntity();
        get(h).e.addChild(e); get(h).animEntity = e;
        e.addComponent('anim', { activate: true });
        e.anim.loadStateGraph({ layers: [{ name: 'L', states: [
          { name: 'START' },
          { name: 'Movement', speed: 1, loop: true, blendTree: { type: '1D', parameter: 'blend',
            children: [{ name: 'A', point: 0 }, { name: 'B', point: 1, speed: 0.85 }] } }],
          transitions: [{ from: 'START', to: 'Movement' }] }],
          parameters: { blend: { name: 'blend', type: 'FLOAT', value: 0 } } });
        e.anim.baseLayer.assignAnimation('Movement.A', ia.resource.animations[0].resource);
        e.anim.baseLayer.assignAnimation('Movement.B', ib.resource.animations[0].resource);
      });
      return 0n;
    },
    pc_anim_blend: ([h, v]) => {
      const e = get(h).animEntity;
      if (e && e.anim) e.anim.setFloat('blend', f64(v));
      return 0n;
    },
    pc_instancing: ([h, count, radius]) => {
      const e = get(h).e, n = i32(count), r = f64(radius);
      const matrices = new Float32Array(n * 16);
      const pos = new pc.Vec3(), rot = new pc.Quat(), scl = new pc.Vec3(), m = new pc.Mat4();
      for (let i = 0; i < n; i++) {
        pos.set(Math.random() * r - r / 2, Math.random() * r - r / 2, Math.random() * r - r / 2);
        scl.set(0.1 + Math.random() * 0.1, 0.1 + Math.random() * 0.3, 0.1 + Math.random() * 0.1);
        rot.setFromEulerAngles(i * 30, i * 50, i * 70);
        m.setTRS(pos, rot, scl);
        matrices.set(m.data, i * 16);
      }
      const vb = new pc.VertexBuffer(app.graphicsDevice,
        pc.VertexFormat.getDefaultInstancingFormat(app.graphicsDevice), n, { data: matrices });
      e.render.meshInstances[0].setInstancing(vb);
      return 0n;
    },
    // bind mesh asset to entity (auto-create render), then material
    pc_bind_mesh_asset: ([h, id]) => {
      const url = ASSET[i32(id)]; if (!url) return -3n;
      const o = get(h); if (!o || !o.e) return -5n;
      const asset = new pc.Asset(url, 'container', { url: '/' + url });
      app.assets.add(asset);
      asset.ready(a => {
        const e = a.resource.instantiateRenderEntity();
        o.e.addChild(e);
        if (o.mat) for (const mi of e.findComponents('render').flatMap(r => r.meshInstances)) mi.material = o.mat;
      });
      app.assets.load(asset);
      return 0n;
    },
    pc_log: ([v]) => { console.log('[rt]', i32(v)); return 0n; },
    // load glb container asset, instantiate under entity h
    pc_load_model: ([h, id]) => {
      const url = ASSET[i32(id)]; if (!url) throw new Error('pc-thin: bad asset ' + id);
      const asset = new pc.Asset(url, 'container', { url: '/' + url });
      app.assets.add(asset);
      asset.ready(a => get(h).e.addChild(a.resource.instantiateRenderEntity()));
      app.assets.load(asset);
      return 0n;
    },
    // load texture asset, set as material diffuseMap
    pc_set_diffuse_map: ([h, id]) => {
      const url = ASSET[i32(id)]; if (!url) throw new Error('pc-thin: bad asset ' + id);
      const asset = new pc.Asset(url, 'texture', { url: '/' + url });
      app.assets.add(asset);
      asset.ready(a => { const o = get(h); o.mat.diffuseMap = a.resource; o.mat.update(); });
      app.assets.load(asset);
      return 0n;
    },
    pc_material: () => { const m = new pc.StandardMaterial(); objs.push({ mat: m }); return BigInt(objs.length - 1); },
    pc_bind_material: ([h, mh]) => {
      const o = get(h), m = get(mh).mat; o.mat = m;
      if (o.e.render) for (const mi of o.e.render.meshInstances) mi.material = m;
      return 0n;
    },
    // slot: 0 diffuse 1 normal 2 metalness 3 gloss 4 emissive 5 ao 6 opacity
    pc_set_map: ([h, slot, id]) => {
      const url = ASSET[i32(id)]; if (!url) throw new Error('pc-thin: bad asset ' + id);
      const key = ['diffuseMap','normalMap','metalnessMap','glossMap','emissiveMap','aoMap','opacityMap'][i32(slot)];
      if (!key) throw new Error('pc-thin: bad map slot ' + slot);
      const asset = new pc.Asset(url, 'texture', { url: '/' + url });
      app.assets.add(asset);
      asset.ready(a => { const o = get(h); o.mat[key] = a.resource; o.mat.update(); });
      app.assets.load(asset);
      return 0n;
    },
    pc_set_skybox: ([id]) => {
      const url = ASSET[i32(id)]; if (!url) throw new Error('pc-thin: bad asset ' + id);
      const asset = new pc.Asset(url, 'cubemap', { url: '/' + url });
      app.assets.add(asset);
      asset.ready(a => { app.scene.skybox = a.resource; });
      app.assets.load(asset);
      return 0n;
    },
  };
  return host;
}
function setProp(pc, app, o, prop, v) {
  const m = o && o.mat, e = o && o.e;
  switch (prop) {
    case PROP.opacity: m.opacity = v; m.update(); break;
    case PROP.metalness: m.metalness = v; m.update(); break;
    case PROP.glossiness: m.glossiness = v; m.update(); break;
    case PROP.emissiveIntensity: m.emissiveIntensity = v; m.update(); break;
    case PROP.useMetalness: m.useMetalness = !!v; m.update(); break;
    case PROP.blendType: m.blendType = v; m.update(); break;
    case PROP.cull: m.cull = v; m.update(); break;
    case PROP.depthWrite: m.depthWrite = !!v; m.update(); break;
    case PROP.depthTest: m.depthTest = !!v; m.update(); break;
    case PROP.alphaTest: m.alphaTest = v; m.update(); break;
    case PROP.roughness: m.glossiness = 1 - v; m.update(); break;
    case PROP.clearcoat: m.clearCoat = v; m.update(); break;
    case PROP.clearcoatGlossiness: m.clearCoatGlossiness = v; m.update(); break;
    case PROP.anisotropy: m.anisotropy = v; m.update(); break;
    case PROP.transmission: m.refraction = v; m.update(); break;
    case PROP.ior: m.refractionIndex = v; m.update(); break;
    case PROP.lightIntensity: e.light.intensity = v; break;
    case PROP.lightRange: e.light.range = v; break;
    case PROP.innerCone: e.light.innerConeAngle = v; break;
    case PROP.outerCone: e.light.outerConeAngle = v; break;
    case PROP.castShadows: e.light.castShadows = !!v; break;
    case PROP.shadowDistance: e.light.shadowDistance = v; break;
    case PROP.fov: e.camera.fov = v; break;
    case PROP.nearClip: e.camera.nearClip = v; break;
    case PROP.farClip: e.camera.farClip = v; break;
    case PROP.fogDensity: app.scene.fog.density = v; break;
    case PROP.fogType: app.scene.fog.type = ['none','linear','exp','exp2'][v] || 'none'; break;
    case PROP.fogStart: app.scene.fog.start = v; break;
    case PROP.fogEnd: app.scene.fog.end = v; break;
    case PROP.exposure: app.scene.exposure = v; break;
    case PROP.skyboxIntensity: app.scene.skyboxIntensity = v; break;
    case PROP.gamma: app.scene.gammaCorrection = v; break;
    case PROP.toneMapping: app.scene.toneMapping = v; break;
    case PROP.enabled: e.enabled = !!v; break;
    default: throw new Error('pc-thin: unknown prop ' + prop);
  }
}
function setProp3(pc, app, o, prop, x, y, z) {
  const m = o && o.mat, e = o && o.e;
  switch (prop) {
    case PROP.diffuse: m.diffuse.set(x, y, z); m.update(); break;
    case PROP.emissive: m.emissive.set(x, y, z); m.update(); break;
    case PROP.specular: m.specular.set(x, y, z); m.update(); break;
    case PROP.lightColor: e.light.color.set(x, y, z); break;
    case PROP.clearColor: e.camera.clearColor.set(x, y, z); break;
    case PROP.fogColor: app.scene.fog.color.set(x, y, z); break;
    case PROP.ambientLight: app.scene.ambientLight.set(x, y, z); break;
    default: throw new Error('pc-thin: unknown prop3 ' + prop);
  }
}
// Register all host fns on a logic module, create app, drive tick.
export function runThin(pc, logic, opts = {}) {
  const canvas = opts.canvas || document.createElement('canvas');
  if (!opts.canvas) document.body.append(canvas);
  const app = new pc.Application(canvas, opts.appOptions || {});
  app.setCanvasFillMode(pc.FILLMODE_FILL_WINDOW);
  app.setCanvasResolution(pc.RESOLUTION_AUTO);
  const host = createThinHost(pc, app);
  for (const [name, fn] of Object.entries(host)) { logic.sa_set_host(name, fn); logic.sa_set_host(name + '__rt2sa_bits', fn); }
  if (opts.configure) opts.configure(app, host);
  logic.init();
  app.on('update', dt => logic.tick(Math.round(dt * 1000000)));
  app.start();
  return app;
}
