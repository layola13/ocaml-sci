// demo page: left canvas, right source panel (main.rt / main.sla)
export async function showSources() {
  if (new URLSearchParams(location.search).has('embed')) { const st=document.createElement('style'); st.textContent='canvas{width:100%!important}'; document.head.appendChild(st); return; }
  const panel = document.createElement('div');
  panel.style.cssText = 'position:fixed;top:0;right:0;width:42%;height:100%;background:#1a1a1e;color:#ddd;font:12px/1.5 monospace;display:flex;flex-direction:column;z-index:10';
  const bar = document.createElement('div');
  bar.style.cssText = 'display:flex;gap:4px;padding:6px;background:#24242a';
  const pre = document.createElement('pre');
  pre.style.cssText = 'margin:0;padding:10px;overflow:auto;flex:1;white-space:pre';
  const style = document.createElement('style');
  style.textContent = '.ln{display:inline-block;width:3em;margin-right:1em;text-align:right;color:#555;user-select:none}.kw{color:#c792ea}.ty{color:#4ec9b0}.num{color:#b5cea8}.str{color:#ce9178}.com{color:#6a9955;font-style:italic}.fn{color:#dcdcaa}';
  document.head.appendChild(style);
  const grip = document.createElement('div');
  grip.style.cssText = 'position:absolute;left:-3px;top:0;width:6px;height:100%;cursor:col-resize';
  grip.onmousedown = e => { e.preventDefault();
    const move = ev => { panel.style.width = Math.min(Math.max(innerWidth - ev.clientX, 220), innerWidth - 200) + 'px'; };
    const up = () => { removeEventListener('mousemove', move); removeEventListener('mouseup', up); };
    addEventListener('mousemove', move); addEventListener('mouseup', up); };
  panel.append(grip, bar, pre);
  document.body.appendChild(panel);
  const files = ['main.rt', 'main.sla', 'logic.mjs', '../../../../../host/pc.rt'];
  const texts = {};
  for (const f of files) {
    try { texts[f] = await (await fetch('./' + f)).text(); }
    catch { texts[f] = '(missing ' + f + ')'; }
    const b = document.createElement('button');
    b.textContent = f.split('/').at(-1);
    b.style.cssText = 'background:#333;color:#eee;border:0;padding:4px 12px;cursor:pointer;font:12px monospace';
    b.onclick = () => { pre.innerHTML = highlight(texts[f]); };
    bar.appendChild(b);
  }
  pre.innerHTML = highlight(texts['main.rt']);
}

function highlight(src){
  const esc = src.replace(/&/g,'&amp;').replace(/</g,'&lt;');
  return esc.split('\n').map((line,i)=>'<span class="ln">'+(i+1)+'</span>'+line.replace(/(\/\/[^\n]*)|("(?:[^"\\]|\\.)*")|\b(pub|fn|let|mut|if|else|while|for|return|unsafe|extern|static|struct|impl|match|in|as|const|use|true|false)\b|\b(i8|i16|i32|i64|u8|u16|u32|u64|f32|f64|bool|void|Mutex|AtomicI64|AtomicBool)\b|\b(\d[\d_]*(?:\.\d+)?)\b|([A-Za-z_]\w*)(?=\s*\()/g,
    (m, com, str, kw, ty, num, fn) =>
      com ? '<span class="com">'+com+'</span>' :
      str ? '<span class="str">'+str+'</span>' :
      kw ? '<span class="kw">'+kw+'</span>' :
      ty ? '<span class="ty">'+ty+'</span>' :
      num ? '<span class="num">'+num+'</span>' :
      '<span class="fn">'+fn+'</span>')).join('\n');
}
