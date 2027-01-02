// demo page: left canvas, right source panel (main.rt / main.sla)
export async function showSources() {
  if (new URLSearchParams(location.search).has('embed')) { const st=document.createElement('style'); st.textContent='canvas{width:100%!important}'; document.head.appendChild(st); return; }
  const panel = document.createElement('div');
  panel.style.cssText = 'position:fixed;top:0;right:0;width:42%;height:100%;background:#1a1a1e;color:#ddd;font:12px/1.5 monospace;display:flex;flex-direction:column;z-index:10';
  const bar = document.createElement('div');
  bar.style.cssText = 'display:flex;gap:4px;padding:6px;background:#24242a';
  const pre = document.createElement('pre');
  pre.style.cssText = 'margin:0;padding:10px;overflow:auto;flex:1;white-space:pre';
  panel.append(bar, pre);
  document.body.appendChild(panel);
  const files = ['main.rt', 'main.sla'];
  const texts = {};
  for (const f of files) {
    try { texts[f] = await (await fetch('./' + f)).text(); }
    catch { texts[f] = '(missing ' + f + ')'; }
    const b = document.createElement('button');
    b.textContent = f;
    b.style.cssText = 'background:#333;color:#eee;border:0;padding:4px 12px;cursor:pointer;font:12px monospace';
    b.onclick = () => { pre.textContent = texts[f]; };
    bar.appendChild(b);
  }
  pre.textContent = texts['main.rt'];
}
