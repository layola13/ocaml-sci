// thin_js: BOTTOM-LEVEL ENGINE LINK ONLY. No demo logic here.
export const LIGHT = ['directional','point','spot'];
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
  null, // 24 moved to RT named extern
  null, // 25 moved to RT named extern
  null, // 26 moved to RT named extern
  'assets/textures/spark.png', // 27
  null, // 28 moved to RT named extern
];
const f64 = bits => { const b = new ArrayBuffer(8); new DataView(b).setBigUint64(0, BigInt.asUintN(64, bits), true); return new DataView(b).getFloat64(0, true); };
const i32 = v => Number(BigInt.asIntN(32, v));
export function createThinHost(pc, app) {
  const objs = [null];
  const input = { dx: 0, dy: 0, wheel: 0 };
  let drag = null;
  addEventListener('mousedown', e => drag = [e.clientX, e.clientY]);
  addEventListener('mouseup', () => drag = null);
  addEventListener('mousemove', e => { if (drag) { input.dx += e.clientX - drag[0]; input.dy += e.clientY - drag[1]; drag = [e.clientX, e.clientY]; } });
  addEventListener('wheel', e => input.wheel += Math.sign(e.deltaY)); // handle -> {e, mat}
  const put = o => { objs.push(o); return BigInt(objs.length - 1); };
  const get = h => objs[i32(h)];
  const envAtlas = (url, intensity) => { const asset = new pc.Asset(url, 'texture', { url: '/' + url }, { type: pc.TEXTURETYPE_RGBP, mipmaps: false }); app.assets.add(asset); asset.ready(a => { app.scene.envAtlas = a.resource; app.scene.skybox = null; app.scene.skyboxIntensity = f64(intensity); }); app.assets.load(asset); return 0n; };
  const loadModel = (h, url) => { const asset = new pc.Asset(url, 'container', { url: '/' + url }); app.assets.add(asset); asset.on('error', e => console.error('pc-thin asset error', url, e)); asset.ready(a => { get(h).asset = a; get(h).e.addChild(a.resource.instantiateRenderEntity()); }); app.assets.load(asset); return 0n; };
  const tracked = [];
  const host = {
    pc_new_Entity: () => put({ e: new pc.Entity() }),
    pc_app_root: () => put({ e: app.root }),
    pc_addChild: ([p, c]) => { get(p).e.addChild(get(c).e); return 0n; },
    pc_destroy: ([h]) => { get(h).e.destroy(); objs[i32(h)] = null; return 0n; },
    pc_setLocalPosition: ([h, x, y, z]) => { get(h).e.setLocalPosition(f64(x), f64(y), f64(z)); return 0n; },
    pc_setLocalEulerAngles: ([h, x, y, z]) => { get(h).e.setLocalEulerAngles(f64(x), f64(y), f64(z)); return 0n; },
    pc_setLocalScale: ([h, x, y, z]) => { get(h).e.setLocalScale(f64(x), f64(y), f64(z)); return 0n; },
    pc_rotate: ([h, x, y, z]) => { get(h).e.rotate(f64(x), f64(y), f64(z)); return 0n; },
    pc_addComponent_render_box: ([h]) => { const o = get(h); o.mat = new pc.StandardMaterial(); o.e.addComponent('render', { type: 'box', material: o.mat }); return 0n; },
    pc_addComponent_render_sphere: ([h]) => { const o = get(h); o.mat = new pc.StandardMaterial(); o.e.addComponent('render', { type: 'sphere', material: o.mat }); return 0n; },
    pc_addComponent_render_plane: ([h]) => { const o = get(h); o.mat = new pc.StandardMaterial(); o.e.addComponent('render', { type: 'plane', material: o.mat }); return 0n; },
    pc_addComponent_render_capsule: ([h]) => { const o = get(h); o.mat = new pc.StandardMaterial(); o.e.addComponent('render', { type: 'capsule', material: o.mat }); return 0n; },
    pc_addComponent_render_cylinder: ([h]) => { const o = get(h); o.mat = new pc.StandardMaterial(); o.e.addComponent('render', { type: 'cylinder', material: o.mat }); return 0n; },
    pc_addComponent_render_cone: ([h]) => { const o = get(h); o.mat = new pc.StandardMaterial(); o.e.addComponent('render', { type: 'cone', material: o.mat }); return 0n; },
    pc_addComponent_render_torus: ([h]) => { const o = get(h); o.mat = new pc.StandardMaterial(); o.e.addComponent('render', { type: 'torus', material: o.mat }); return 0n; },
    pc_addComponent_light: ([h, kind]) => {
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
      else get(h).e.addComponent('light', { type: LIGHT[i32(kind)] });
      return 0n;
    },
    pc_addComponent_camera: ([h]) => { get(h).e.addComponent('camera'); return 0n; },
        pc_material_opacity: ([h,v]) => { const o=get(h); o.mat.opacity=f64(v); o.mat.update(); return 0n; },
        pc_material_metalness: ([h,v]) => { const o=get(h); o.mat.metalness=f64(v); o.mat.update(); return 0n; },
        pc_material_glossiness: ([h,v]) => { const o=get(h); o.mat.glossiness=f64(v); o.mat.update(); return 0n; },
        pc_material_emissiveIntensity: ([h,v]) => { const o=get(h); o.mat.emissiveIntensity=f64(v); o.mat.update(); return 0n; },
        pc_material_useMetalness: ([h,v]) => { const o=get(h); o.mat.useMetalness=!!f64(v); o.mat.update(); return 0n; },
        pc_material_blendType: ([h,v]) => { const o=get(h); o.mat.blendType=f64(v); o.mat.update(); return 0n; },
        pc_material_cull: ([h,v]) => { const o=get(h); o.mat.cull=f64(v); o.mat.update(); return 0n; },
        pc_material_depthWrite: ([h,v]) => { const o=get(h); o.mat.depthWrite=!!f64(v); o.mat.update(); return 0n; },
        pc_material_depthTest: ([h,v]) => { const o=get(h); o.mat.depthTest=!!f64(v); o.mat.update(); return 0n; },
        pc_material_alphaTest: ([h,v]) => { const o=get(h); o.mat.alphaTest=f64(v); o.mat.update(); return 0n; },
        pc_material_roughness: ([h,v]) => { const o=get(h); o.mat.glossiness=1-f64(v); o.mat.update(); return 0n; },
        pc_material_clearCoat: ([h,v]) => { const o=get(h); o.mat.clearCoat=f64(v); o.mat.update(); return 0n; },
        pc_material_clearCoatGlossiness: ([h,v]) => { const o=get(h); o.mat.clearCoatGlossiness=f64(v); o.mat.update(); return 0n; },
        pc_material_anisotropy: ([h,v]) => { const o=get(h); o.mat.anisotropy=f64(v); o.mat.update(); return 0n; },
        pc_material_refraction: ([h,v]) => { const o=get(h); o.mat.refraction=f64(v); o.mat.update(); return 0n; },
        pc_material_refractionIndex: ([h,v]) => { const o=get(h); o.mat.refractionIndex=f64(v); o.mat.update(); return 0n; },
        pc_material_useLighting: ([h,v]) => { const o=get(h); o.mat.useLighting=!!f64(v); o.mat.update(); return 0n; },
        pc_material_emissiveIntensityMul: ([h,v]) => { const o=get(h); o.mat.emissiveIntensity*=f64(v); o.mat.update(); return 0n; },
        pc_material_ambientBlack: ([h,v]) => { const o=get(h); o.mat.ambient.set(0,0,0); o.mat.update(); return 0n; },
        pc_material_diffuse: ([h,x,y,z]) => { const o=get(h); o.mat.diffuse.set(f64(x),f64(y),f64(z)); o.mat.update(); return 0n; },
        pc_material_emissive: ([h,x,y,z]) => { const o=get(h); o.mat.emissive.set(f64(x),f64(y),f64(z)); o.mat.update(); return 0n; },
        pc_material_specular: ([h,x,y,z]) => { const o=get(h); o.mat.specular.set(f64(x),f64(y),f64(z)); o.mat.update(); return 0n; },
        pc_scene_skyboxIntensity: ([h,v]) => { app.scene.skyboxIntensity=f64(v); return 0n; },
        pc_scene_fogType: ([h,v]) => { app.scene.fog.type=['none','linear','exp','exp2'][f64(v)]||'none'; return 0n; },
        pc_scene_fogDensity: ([h,v]) => { app.scene.fog.density=f64(v); return 0n; },
        pc_scene_fogColor: ([h,x,y,z]) => { app.scene.fog.color.set(f64(x),f64(y),f64(z)); return 0n; },
        pc_camera_fov: ([h,v]) => { get(h).e.camera.fov=f64(v); return 0n; },
        pc_camera_nearClip: ([h,v]) => { get(h).e.camera.nearClip=f64(v); return 0n; },
        pc_camera_farClip: ([h,v]) => { get(h).e.camera.farClip=f64(v); return 0n; },
        pc_light_intensity: ([h,v]) => { get(h).e.light.intensity=f64(v); return 0n; },
        pc_light_range: ([h,v]) => { get(h).e.light.range=f64(v); return 0n; },
        pc_light_innerConeAngle: ([h,v]) => { get(h).e.light.innerConeAngle=f64(v); return 0n; },
        pc_light_outerConeAngle: ([h,v]) => { get(h).e.light.outerConeAngle=f64(v); return 0n; },
        pc_light_castShadows: ([h,v]) => { get(h).e.light.castShadows=!!f64(v); return 0n; },
        pc_light_volumetricScattering: ([h,v]) => { get(h).e.light.volumetricScattering=f64(v); return 0n; },
        pc_light_color: ([h,x,y,z]) => { get(h).e.light.color.set(f64(x),f64(y),f64(z)); return 0n; },
    pc_set: ([h, prop, v]) => { setProp(pc, app, get(h), i32(prop), f64(v)); return 0n; },
    pc_set3: ([h, prop, x, y, z]) => { setProp3(pc, app, get(h), i32(prop), f64(x), f64(y), f64(z)); return 0n; },
    pc_scene_envAtlas: ([id, intensity]) => { const url = ASSET[i32(id)]; if (!url) throw new Error('pc-thin: bad asset ' + id); return envAtlas(url, intensity); },
    pc_scene_envAtlas_studio: ([intensity]) => envAtlas('assets/cubemaps/studio-env-atlas.png', intensity),
    pc_scene_envAtlas_car_showroom: ([intensity]) => envAtlas('assets/cubemaps/car-showroom-env-atlas.png', intensity),
    pc_lookAt: ([h, x, y, z]) => { get(h).e.lookAt(f64(x), f64(y), f64(z)); return 0n; },
    pc_load_scene: ([h, id]) => {
      const url = ASSET[i32(id)]; if (!url) throw new Error('pc-thin: bad asset ' + id);
      const asset = new pc.Asset(url, 'container', { url: '/' + url });
      app.assets.add(asset);
      asset.ready(a => {
        const e = a.resource.instantiateRenderEntity();
        get(h).e.addChild(e);
        get(h).cameras = e.findComponents('camera');
        get(h).lights = e.findComponents('light');
      });
      app.assets.load(asset);
      return 0n;
    },
    pc_scene_camera_set: ([h, idx, prop, v]) => {
      const c = (get(h).cameras || [])[i32(idx)]; if (!c) return -5n;
      c[['aspectRatioMode','aperture','shutter','sensitivity','enabled'][i32(prop)]] = f64(v);
      return 0n;
    },
    pc_scene_light_count: ([h]) => BigInt((get(h).lights || []).length),
    pc_scene_light_set: ([h, idx, v]) => {
      const l = (get(h).lights || [])[i32(idx)]; if (!l) return -5n;
      l.enabled = !!f64(v); return 0n;
    },
    pc_camera_count: ([h]) => BigInt((get(h).cameras || []).length),
    pc_load_obj: ([h, id, r, g, b]) => {
      const url = ASSET[i32(id)]; if (!url) throw new Error('pc-thin: bad asset ' + id);
      if (pc.ObjModelParser) app.loader.getHandler('model').addParser(new pc.ObjModelParser(app.graphicsDevice));
      app.assets.loadFromUrl('/' + url, 'model', (err, asset) => {
        if (err) { console.error(err); return; }
        const e = get(h).e;
        e.addComponent('model'); e.model.model = asset.resource;
        for (const mi of e.model.meshInstances) {
          const m = new pc.StandardMaterial();
          m.diffuse.set(f64(r), f64(g), f64(b)); m.update();
          mi.material = m;
        }
      });
      return 0n;
    },
    pc_frame_set: ([h, path, v]) => {
      const e = get(h).e;
      if (!e._frame) { e._frame = new pc.CameraFrame(app, e.camera); }
      const P = ['rendering.samples','bloom.intensity','bloom.blurLevel','bloom.threshold',
        'vignette.inner','vignette.outer','vignette.curvature','vignette.intensity',
        'colorLUT.intensity','rendering.toneMapping','bloom.enabled','enabled',
        'taa.enabled','ssao.enabled','ssao.intensity','dof.enabled','dof.focusDistance','dof.focusRange',
        'volumetricFog.enabled','volumetricFog.density','volumetricFog.heightBase','volumetricFog.heightFalloff',
        'volumetricFog.anisotropy','volumetricFog.intensity','volumetricFog.ambientIntensity',
        'volumetricFog.maxDistance','volumetricFog.steps','volumetricFog.scale','volumetricFog.localSpotLights','volumetricFog.localSteps','volumetricFog.localIntensity'];
      const key = P[i32(path)]; if (!key) throw new Error('pc-thin: bad frame path ' + path);
      const parts = key.split('.'); let o = e._frame;
      for (let i = 0; i < parts.length - 1; i++) o = o[parts[i]];
      if (!o) throw new Error('pc-thin: frame path missing ' + key);
      o[parts.at(-1)] = f64(v);
      e._frame.update();
      return 0n;
    },
    pc_colorLUT_texture: ([h, id]) => {
      const e = get(h).e;
      if (!e._frame) e._frame = new pc.CameraFrame(app, e.camera);
      const url = ASSET[i32(id)];
      const asset = new pc.Asset(url, 'texture', { url: '/' + url });
      app.assets.add(asset);
      asset.ready(a => { e._frame.colorLUT.texture = a.resource; e._frame.update(); });
      app.assets.load(asset);
      return 0n;
    },
    pc_volumetricFog_light: ([h, lh]) => {
      const e = get(h).e;
      if (!e._frame) e._frame = new pc.CameraFrame(app, e.camera);
      e._frame.volumetricFog.light = get(lh).e.light;
      e._frame.update();
      return 0n;
    },
    pc_volumetricFog_tint: ([h, r, g, b]) => {
      const e = get(h).e;
      if (!e._frame) e._frame = new pc.CameraFrame(app, e.camera);
      e._frame.volumetricFog.tint.set(f64(r), f64(g), f64(b));
      e._frame.update();
      return 0n;
    },
    pc_anim_model: ([h, id]) => {
      const url = ASSET[i32(id)]; if (!url) return -3n;
      const asset = new pc.Asset(url, 'container', { url: '/' + url });
      app.assets.add(asset);
      asset.ready(a => {
        const e = a.resource.instantiateRenderEntity();
        get(h).e.addChild(e); get(h).animEntity = e;
        e.addComponent('anim', { activate: true });
        e.anim.loadStateGraph({ layers: [{ name: 'L', states: [
          { name: 'START' },
          { name: 'Movement', speed: 1, loop: true, blendTree: { type: '1D', parameter: 'blend',
            children: get(h).animChildren } }],
          transitions: [{ from: 'START', to: 'Movement' }] }],
          parameters: { blend: { name: 'blend', type: 'FLOAT', value: 0 } } });
        for (const [slot, clip] of Object.entries(get(h).clips || {}))
          e.anim.baseLayer.assignAnimation('Movement.' + slot, clip);
      });
      app.assets.load(asset);
      return 0n;
    },
    pc_anim_child: ([h, slot, point, speed]) => {
      const o = get(h); o.animChildren = o.animChildren || [];
      o.animChildren[i32(slot)] = { name: ['A','B'][i32(slot)], point: f64(point), speed: f64(speed) };
      return 0n;
    },
    pc_anim_clip: ([h, slot, id]) => {
      const url = ASSET[i32(id)]; if (!url) return -3n;
      const asset = new pc.Asset(url, 'container', { url: '/' + url });
      app.assets.add(asset);
      asset.ready(a => {
        const o = get(h); o.clips = o.clips || {};
        o.clips[['A','B'][i32(slot)]] = a.resource.animations[0].resource;
        if (o.animEntity) o.animEntity.anim.baseLayer.assignAnimation(
          'Movement.' + ['A','B'][i32(slot)], o.clips[['A','B'][i32(slot)]]);
      });
      app.assets.load(asset);
      return 0n;
    },
    pc_anim_setFloat: ([h, v]) => {
      const e = get(h).animEntity;
      if (e && e.anim) e.anim.setFloat('blend', f64(v));
      return 0n;
    },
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
    pc_aspect_milli: () => BigInt(Math.round(innerWidth / innerHeight * 1000)),
    pc_mouse_dx: () => { const v = input.dx; input.dx = 0; return BigInt(v); },
    pc_mouse_dy: () => { const v = input.dy; input.dy = 0; return BigInt(v); },
    pc_wheel: () => { const v = input.wheel; input.wheel = 0; return BigInt(v); },
    pc_add_particles: ([h, id]) => {
      const url = ASSET[i32(id)]; if (!url) return -3n;
      const asset = new pc.Asset(url, 'texture', { url: '/' + url });
      app.assets.add(asset);
      asset.ready(a => { get(h).particleTex = a.resource; });
      app.assets.load(asset);
      get(h).curves = {};
      return 0n;
    },
    pc_particle_curve: ([h, graph, channel, t, v]) => {
      const o = get(h);
      o.curves[graph] = o.curves[graph] || {};
      o.curves[graph][channel] = o.curves[graph][channel] || [];
      o.curves[graph][channel].push(f64(t), f64(v));
      return 0n;
    },
    pc_particle_start: ([h, num, lifetime, rate]) => {
      const o = get(h), G = ['scaleGraph','rotationSpeedGraph','colorGraph','velocityGraph','localVelocityGraph','localVelocityGraph2'];
      const opts = { numParticles: i32(num), lifetime: f64(lifetime), rate: f64(rate), colorMap: o.particleTex };
      for (const [gi, chans] of Object.entries(o.curves)) {
        const rows = Object.keys(chans).sort().map(c => chans[c]);
        opts[G[gi]] = rows.length === 1 ? new pc.Curve(rows[0]) : new pc.CurveSet(rows);
      }
      o.e.addComponent('particlesystem', opts);
      return 0n;
    },
    pc_instance_begin: ([h, count]) => { get(h).inst = new Float32Array(i32(count) * 16); return 0n; },
    pc_instance_set: ([h, i, x, y, z, ex, ey, ez, sx, sy, sz]) => {
      const m = new pc.Mat4();
      m.setTRS(new pc.Vec3(f64(x), f64(y), f64(z)),
               new pc.Quat().setFromEulerAngles(f64(ex), f64(ey), f64(ez)),
               new pc.Vec3(f64(sx), f64(sy), f64(sz)));
      get(h).inst.set(m.data, i32(i) * 16);
      return 0n;
    },
    pc_instance_end: ([h]) => {
      const o = get(h), n = o.inst.length / 16;
      const vb = new pc.VertexBuffer(app.graphicsDevice,
        pc.VertexFormat.getDefaultInstancingFormat(app.graphicsDevice), n, { data: o.inst });
      o.e.render.meshInstances[0].setInstancing(vb);
      return 0n;
    },
    pc_geo_vertex: ([h, x, y, z, nx, ny, nz, r, g, b]) => {
      const o = get(h); o.geo = o.geo || { p: [], n: [], c: [], i: [] };
      o.geo.p.push(f64(x), f64(y), f64(z));
      o.geo.n.push(f64(nx), f64(ny), f64(nz));
      o.geo.c.push(f64(r) * 255, f64(g) * 255, f64(b) * 255, 255);
      return 0n;
    },
    pc_geo_index: ([h, a, b, c]) => {
      get(h).geo.i.push(i32(a), i32(b), i32(c)); return 0n;
    },
    pc_geo_mesh: ([h]) => {
      const o = get(h), geo = new pc.Geometry();
      geo.positions = o.geo.p; geo.normals = o.geo.n;
      geo.colors = o.geo.c; geo.indices = o.geo.i;
      o.e.addComponent('render', { type: 'asset' });
      o.mat.diffuseVertexColor = true; o.mat.vertexColorGamma = true; o.mat.update();
      o.e.render.meshInstances = [new pc.MeshInstance(pc.Mesh.fromGeometry(app.graphicsDevice, geo), o.mat, o.e)];
      return 0n;
    },
    pc_logo_point: ([h, idx, x, y]) => { const o=get(h); o.logoPts=o.logoPts||[]; o.logoPts[i32(idx)]=[f64(x),f64(y)]; return 0n; },
    pc_logo_mesh: ([h, size, depth]) => {
      const pts=get(h).logoPts; if(!pts) return -3n;
      const P=[],N=[],I=[];
      for(const sign of [1,-1]){
        const pp=pts.map(([x,y])=>[sign*x*f64(size)/512,sign*y*f64(size)/512]);
        const front=P.length/3;
        pp.forEach(([x,y])=>{P.push(x,y,f64(depth));N.push(0,0,1);});
        [0,4,1,0,5,4,1,3,2,1,4,3].forEach(i=>I.push(front+i));
        pp.forEach(([x0,y0],i)=>{ const [x1,y1]=pp[(i+1)%pp.length];
          const len=Math.hypot(x1-x0,y1-y0), w=P.length/3;
          P.push(x0,y0,0,x1,y1,0,x1,y1,f64(depth),x0,y0,f64(depth));
          for(let j=0;j<4;j++) N.push((y0-y1)/len,(x1-x0)/len,0);
          I.push(w,w+2,w+1,w,w+3,w+2); });
      }
      const geo=new pc.Geometry(); geo.positions=P; geo.normals=N; geo.indices=I;
      get(h).logoMesh=pc.Mesh.fromGeometry(app.graphicsDevice,geo); return 0n;
    },
    pc_logo_place: ([h,x,y,z,ex,ey,ez]) => {
      const src=get(h), e=new pc.Entity();
      e.addComponent('render',{type:'asset'});
      const lm=new pc.StandardMaterial();
      lm.diffuse.set(1,0.98,0.96); lm.emissive.set(1,0.949,0.902);
      lm.emissiveIntensity=8; lm.glossiness=0.7; lm.update();
      e.render.meshInstances=[new pc.MeshInstance(src.logoMesh,lm,e)];
      e.setLocalPosition(f64(x),f64(y),f64(z));
      e.setLocalEulerAngles(f64(ex),f64(ey),f64(ez));
      src.e.addChild(e); return 0n;
    },
    pc_log: ([v]) => { console.log('[rt]', i32(v)); return 0n; },
    pc_load_model: ([h, id]) => { const url = ASSET[i32(id)]; if (!url) throw new Error('pc-thin: bad asset ' + id); return loadModel(h, url); },
    pc_load_model_car_concept: ([h]) => loadModel(h, 'assets/models/car-concept.glb'),
    pc_load_model_car_showroom: ([h]) => loadModel(h, 'assets/models/car-showroom.glb'),
    pc_model_material: ([h, nameId]) => {
      const names = ['Glass','Floor','PlatformTop','Wall','Ceiling','Panel','LightStrip','Headlight','Brakelight','Dashboard'];
      const a = get(h).asset; if (!a) return -3n;
      const found = a.resource.materials.find(x => x.resource.name === names[i32(nameId)]); const m = found && found.resource;
      if (!m) return -3n;
      return put({ mat: m });
    },
    pc_planar_reflection: ([cam, room]) => {
      import('../vendor/planar-renderer.mjs').then(({ PlanarRenderer }) => {
        const world = app.scene.layers.getLayerById(pc.LAYERID_WORLD);
        const floor = new pc.Layer({ name: 'Floor' });
        app.scene.layers.insert(floor, 1);
        const roomE = get(room).e;
        ['Floor','PlatformTop'].forEach(n => { const e = roomE.findByName(n); if (e && e.render) e.render.layers = [floor.id]; });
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
          ['Floor','PlatformTop'].forEach(n => { const x = a.resource.materials.find(y => y.resource.name === n); if (x) { x.resource.planarReflectionMap = tex; x.resource.planarReflectionMatrix = pr.viewProjectionMatrix; x.resource.update(); } });
        });
      });
      return 0n;
    },
    pc_material_diffuseMap: ([h, id]) => {
      const url = ASSET[i32(id)]; if (!url) throw new Error('pc-thin: bad asset ' + id);
      const asset = new pc.Asset(url, 'texture', { url: '/' + url });
      app.assets.add(asset);
      asset.ready(a => { const o = get(h); o.mat.diffuseMap = a.resource; o.mat.update(); });
      app.assets.load(asset);
      return 0n;
    },
    pc_new_StandardMaterial: () => { const m = new pc.StandardMaterial(); objs.push({ mat: m }); return BigInt(objs.length - 1); },
    pc_bind_material: ([h, mh]) => {
      const o = get(h), m = get(mh).mat; o.mat = m;
      if (o.e.render) for (const mi of o.e.render.meshInstances) mi.material = m;
      return 0n;
    },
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
    pc_scene_skybox: ([id]) => {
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
const MAT = {4:'opacity',5:'metalness',6:'glossiness',7:'emissiveIntensity',8:'useMetalness',9:'blendType',10:'cull',11:'depthWrite',12:'depthTest',13:'alphaTest',15:'clearCoat',16:'clearCoatGlossiness',17:'anisotropy',18:'refraction',19:'refractionIndex',51:'useLighting'};
const MAT3 = {1:'diffuse',2:'emissive',3:'specular'};
function setProp(pc, app, o, prop, v) {
  if (!o) throw new Error('pc-thin: bad handle prop ' + prop);
  const m = o.mat, e = o.e;
  if (MAT[prop]) { m[MAT[prop]] = [8,11,12,51].includes(prop) ? !!v : v; m.update(); return; }
  if (prop === 14) { m.glossiness = 1 - v; m.update(); return; }
  if (prop === 52) { m.emissiveIntensity *= v; m.update(); return; }
  if (prop === 53) { m.ambient.set(0,0,0); m.update(); return; }
  const L = {21:'intensity',22:'range',23:'innerConeAngle',24:'outerConeAngle',25:'castShadows',26:'shadowDistance',27:'volumetricScattering'};
  if (L[prop]) { e.light[L[prop]] = prop === 25 ? !!v : v; return; }
  const C = {30:'fov',31:'nearClip',32:'farClip'};
  if (C[prop]) { e.camera[C[prop]] = v; return; }
  if (prop === 40) app.scene.fog.density = v;
  else if (prop === 47) app.scene.fog.type = ['none','linear','exp','exp2'][v] || 'none';
  else if (prop === 48) app.scene.fog.start = v;
  else if (prop === 49) app.scene.fog.end = v;
  else if (prop === 43) app.scene.exposure = v;
  else if (prop === 44) app.scene.skyboxIntensity = v;
  else if (prop === 45) app.scene.gammaCorrection = v;
  else if (prop === 46) app.scene.toneMapping = v;
  else if (prop === 50) e.enabled = !!v;
  else throw new Error('pc-thin: unknown prop ' + prop);
}
function setProp3(pc, app, o, prop, x, y, z) {
  if (MAT3[prop]) { o.mat[MAT3[prop]].set(x, y, z); o.mat.update(); return; }
  if (prop === 20) o.e.light.color.set(x, y, z);
  else if (prop === 33) o.e.camera.clearColor.set(x, y, z);
  else if (prop === 41) app.scene.fog.color.set(x, y, z);
  else if (prop === 42) app.scene.ambientLight.set(x, y, z);
  else throw new Error('pc-thin: unknown prop3 ' + prop);
}
export function runThin(pc, logic, opts = {}) {
  const canvas = opts.canvas || document.createElement('canvas');
  if (!opts.canvas) document.body.append(canvas);
  pc.WasmModule.setConfig('DracoDecoderModule', { glueUrl: '../../../../../assets/wasm/draco/draco.wasm.js', wasmUrl: '../../../../../assets/wasm/draco/draco.wasm.wasm', fallbackUrl: '../../../../../assets/wasm/draco/draco.js' });
  const app = new pc.Application(canvas, opts.appOptions || {});
  app.scene.clusteredLightingEnabled = true;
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
