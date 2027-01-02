// pc-thin host: SLA logic module -> PlayCanvas entities.
// logic: { init, tick, entity_count, get_scalar } from build-js --lib
// (wasm glue must expose the same four functions).
const MESH = ['box','sphere','plane','capsule','cylinder','cone','torus'];
export function runExample(pc, logic, opts = {}) {
  const canvas = opts.canvas || document.createElement('canvas');
  if (!opts.canvas) document.body.append(canvas);
  const app = new pc.Application(canvas, {});
  app.setCanvasFillMode(pc.FILLMODE_FILL_WINDOW);
  app.setCanvasResolution(pc.RESOLUTION_AUTO);
  if (opts.configure) opts.configure(app);
  const rows = new Map(); // entity index -> {e, kind, mat}
  const g = (i, f) => logic.get_scalar(i, f);
  function make(i, kind) {
    const e = new pc.Entity('e' + i);
    let mat = null;
    if (kind >= 0 && kind <= 6) {
      mat = new pc.StandardMaterial();
      e.addComponent('render', { type: MESH[kind], material: mat });
    } else if (kind === 10) e.addComponent('light', { type: 'directional' });
    else if (kind === 11) e.addComponent('light', { type: 'point' });
    else if (kind === 12) e.addComponent('light', { type: 'spot' });
    else if (kind === 13) e.addComponent('camera', {});
    app.root.addChild(e);
    return { e, kind, mat };
  }
  function sync() {
    const n = logic.entity_count();
    for (let i = 0; i < n; i++) {
      const kind = Math.round(g(i, 9));
      let r = rows.get(i);
      if (!r || r.kind !== kind) {
        if (r) r.e.destroy();
        r = make(i, kind); rows.set(i, r);
      }
      const { e, mat } = r;
      e.setPosition(g(i,0), g(i,1), g(i,2));
      e.setEulerAngles(g(i,3), g(i,4), g(i,5));
      e.setLocalScale(g(i,6), g(i,7), g(i,8));
      e.enabled = g(i,19) !== 0;
      if (mat) {
        mat.diffuse.set(g(i,10), g(i,11), g(i,12));
        mat.emissive.set(g(i,14), g(i,15), g(i,16));
        mat.emissiveIntensity = g(i,13);
        mat.metalness = g(i,17); mat.glossiness = g(i,18);
        mat.update();
      } else if (kind >= 10 && kind <= 12) {
        e.light.color.set(g(i,10), g(i,11), g(i,12));
        e.light.intensity = g(i,13);
        if (kind >= 11) e.light.range = g(i,14);
        if (kind === 12) e.light.outerConeAngle = g(i,15);
      } else if (kind === 13) {
        e.camera.fov = g(i,10); e.camera.nearClip = g(i,11); e.camera.farClip = g(i,12);
        e.camera.clearColor.set(g(i,13), g(i,14), g(i,15));
      }
    }
    for (const [i, r] of rows) if (i >= n) { r.e.destroy(); rows.delete(i); }
  }
  logic.init(); sync();
  app.on('update', dt => { logic.tick(Math.round(dt * 1000000)); sync(); });
  app.start();
  return app;
}
