#!/usr/bin/env python3
"""Pack 24-sample sa-js harness into one browser HTML file.
Samples: build-js default output at sunny-js-clear=1fbccdde.
判定 same as harness_js.py: rc==0 and stdout byte-exact vs
stock-OCaml expected (run_diff.SAMPLES), argv one/two,
JS_SA_MARKER=hello42, cwd basename js-sa-cwd, fresh fs per sample.
"""
import base64, gzip, hashlib, json, os, sys
sys.path.insert(0, "/home/hatch/workspace/ococ/samples/js-sa")
from run_diff import SAMPLES
HERE = os.path.dirname(os.path.abspath(__file__))
samples = []
for name in sorted(SAMPLES):
    code = open(os.path.join(HERE, "samples", name + ".mjs"), "rb").read()
    samples.append({
        "name": name,
        "code_gz_b64": base64.b64encode(gzip.compress(code, 9, mtime=0)).decode(),
        "code_bytes": len(code),
        "code_sha256": hashlib.sha256(code).hexdigest(),
        "expected_b64": base64.b64encode(SAMPLES[name]).decode(),
        "expected_bytes": len(SAMPLES[name]),
    })
assert len(samples) == 24
data = json.dumps(samples)
html = """<!DOCTYPE html>
<html lang="zh"><head><meta charset="utf-8">
<title>sa-js browser harness (24 samples)</title>
<style>body{font-family:ui-monospace,monospace;margin:2em}td,th{padding:2px 10px;text-align:left}.pass{color:#0a7d00}.fail{color:#c00;font-weight:bold}</style>
</head><body>
<h1>sa-js browser harness</h1>
<p>sunny-js-clear=1fbccdde (js132) default build-js output, 24 samples.
判定与 node harness 相同：exit code 0 且 stdout 与 stock-OCaml expected
逐字节一致；argv=one two，JS_SA_MARKER=hello42，cwd basename=js-sa-cwd，
每样本全新内存 fs。浏览器 shim 仅 process/Buffer/node:fs(内存)/node:tty/node:crypto，
样本 JS 本身未改。</p>
<p id="ua"></p><p id="summary">running…</p>
<table><thead><tr><th>sample</th><th>verdict</th><th>rc</th><th>stdout</th><th>expected</th><th>mjs</th><th>ms</th><th>note</th></tr></thead>
<tbody id="rows"></tbody></table>
<script>
"use strict";
const SAMPLES = __DATA__;
document.getElementById("ua").textContent = navigator.userAgent;
const enc = new TextEncoder(), dec = new TextDecoder();
const __origBuffer = globalThis.Buffer;
function b64bytes(b){const s=atob(b),r=new Uint8Array(s.length);for(let i=0;i<s.length;i++)r[i]=s.charCodeAt(i);return r;}
class ExitSentinel{constructor(code){this.code=code;}}
function makeFs(capture){
  const files=new Map(); const dirs=new Set(["/","/tmp","/tmp/sa-browser","/tmp/sa-browser/js-sa-cwd"]);
  let nextFd=10; const fds=new Map(); let nextIno=100;
  const dec2=new TextDecoder();
  const norm=p=>{let s=typeof p==="string"?p:dec2.decode(p);
    if(!s.startsWith("/"))s="/tmp/sa-browser/js-sa-cwd/"+s;
    const parts=[];for(const seg of s.split("/")){
      if(seg===""||seg===".")continue;
      if(seg==="..")parts.pop();else parts.push(seg);}
    return "/"+parts.join("/");};
  const err=(code,errno)=>{const e=new Error(code);e.code=code;e.errno=errno;return e;};
  const C={O_RDONLY:0,O_WRONLY:1,O_RDWR:2,O_CREAT:64,O_EXCL:128,O_TRUNC:512,O_APPEND:1024,O_NONBLOCK:2048,O_DSYNC:4096,O_SYNC:1052672,F_OK:0};
  function statOf(f,big,isDir){
    const t=1700000000000000000n;
    const st={dev:1n,ino:BigInt(f.ino),nlink:isDir?2n:1n,
      mode:isDir?0o40755:0o100644,uid:0,gid:0,rdev:0n,
      size:BigInt(isDir?4096:f.data.length),blksize:4096n,
      blocks:BigInt(isDir?8:Math.ceil(f.data.length/512)),
      atimeNs:t,mtimeNs:t,ctimeNs:t,
      isDirectory:()=>!!isDir,isFile:()=>!isDir,isSymbolicLink:()=>false,
      isFIFO:()=>false,isSocket:()=>false};
    if(!big){for(const k of["dev","ino","nlink","rdev","size","blksize","blocks"])st[k]=Number(st[k]);}
    return st;
  }
  function statPath(path,opts){path=norm(path);
    if(dirs.has(path))return statOf({data:new Uint8Array(0),ino:2},opts&&opts.bigint,true);
    const f=files.get(path);if(!f)throw err("ENOENT",2);
    return statOf(f,opts&&opts.bigint,false);}
  return {constants:C,
    openSync(path,flags,mode){path=norm(path);
      if(dirs.has(path)){const fd=nextFd++;
        fds.set(fd,{f:{data:new Uint8Array(0),ino:2},pos:0,append:false,dir:true});return fd;}
      let f=files.get(path);
      if(!f){if(!(flags&C.O_CREAT))throw err("ENOENT",2);
        const parent=path.slice(0,path.lastIndexOf("/"))||"/";
        if(!dirs.has(parent))throw err("ENOENT",2);
        f={data:new Uint8Array(0),ino:nextIno++};files.set(path,f);}
      else if((flags&C.O_CREAT)&&(flags&C.O_EXCL))throw err("EEXIST",17);
      if(flags&C.O_TRUNC)f.data=new Uint8Array(0);
      const fd=nextFd++;fds.set(fd,{f,pos:(flags&C.O_APPEND)?f.data.length:0,append:!!(flags&C.O_APPEND)});return fd;},
    readSync(fd,buf,off,len,pos){if(fd===0)return 0;
      const e=fds.get(fd);if(!e)throw err("EBADF",9);
      const p=(pos===null||pos===undefined)?e.pos:pos;
      const n=Math.max(0,Math.min(len,e.f.data.length-p));
      buf.set(e.f.data.subarray(p,p+n),off);
      if(pos===null||pos===undefined)e.pos+=n;return n;},
    writeSync(fd,buf,off,len,pos){let data;
      if(off===undefined){data=buf;}else{data=buf.subarray(off,off+len);}
      if(fd===1||fd===2){(fd===1?capture.out:capture.err).push(new Uint8Array(data));return data.length;}
      const e=fds.get(fd);if(!e)throw err("EBADF",9);
      const p=e.append?e.f.data.length:((pos===null||pos===undefined)?e.pos:pos);
      const end=p+data.length;
      if(end>e.f.data.length){const nd=new Uint8Array(end);nd.set(e.f.data);e.f.data=nd;}
      e.f.data.set(data,p);
      if(pos===null||pos===undefined)e.pos=p+data.length;return data.length;},
    closeSync(fd){if(fd>=0&&fd<=2)return;if(!fds.delete(fd))throw err("EBADF",9);},
    fstatSync(fd,opts){if(fd>=0&&fd<=2)return statOf({data:new Uint8Array(0),ino:fd},opts&&opts.bigint,false);
      const e=fds.get(fd);if(!e)throw err("EBADF",9);
      return statOf(e.f,opts&&opts.bigint,!!e.dir);},
    statSync:statPath,
    lstatSync:statPath,
    unlinkSync(path){path=norm(path);
      if(dirs.has(path))throw err("EISDIR",21);
      if(!files.delete(path))throw err("ENOENT",2);},
    accessSync(path){path=norm(path);
      if(!files.has(path)&&!dirs.has(path))throw err("ENOENT",2);},
    mkdirSync(path,opts){path=norm(path);
      if(dirs.has(path)||files.has(path)){
        if(opts&&opts.recursive&&dirs.has(path))return undefined;
        throw err("EEXIST",17);}
      const parent=path.slice(0,path.lastIndexOf("/"))||"/";
      if(!dirs.has(parent)){
        if(!(opts&&opts.recursive))throw err("ENOENT",2);
        this.mkdirSync(parent,opts);}
      dirs.add(path);return undefined;},
    renameSync(a,b){a=norm(a);b=norm(b);
      if(files.has(a)){files.set(b,files.get(a));files.delete(a);return;}
      if(dirs.has(a)){const pre=a+"/";
        for(const d of[...dirs])if(d===a||d.startsWith(pre)){dirs.delete(d);dirs.add(b+d.slice(a.length));}
        for(const[k,v]of[...files])if(k.startsWith(pre)){files.delete(k);files.set(b+k.slice(a.length),v);}
        return;}
      throw err("ENOENT",2);},
    realpathSync(path){path=norm(path);
      if(!files.has(path)&&!dirs.has(path))throw err("ENOENT",2);
      return path;},
    readlinkSync(path){path=norm(path);
      if(!files.has(path)&&!dirs.has(path))throw err("ENOENT",2);
      throw err("EINVAL",22);},
    chmodSync(path){path=norm(path);
      if(!files.has(path)&&!dirs.has(path))throw err("ENOENT",2);},
    readFileSync(path){path=norm(path);const f=files.get(path);
      if(!f)throw err(dirs.has(path)?"EISDIR":"ENOENT",dirs.has(path)?21:2);
      return new Uint8Array(f.data);},
    opendirSync(path){path=norm(path);
      if(!dirs.has(path))throw err(files.has(path)?"ENOTDIR":"ENOENT",files.has(path)?20:2);
      const pre=path==="/"?"/":path+"/";const names=[];
      for(const d of dirs)if(d!==path&&d.startsWith(pre)&&!d.slice(pre.length).includes("/"))
        names.push({name:d.slice(pre.length),isDirectory:()=>true,isFile:()=>false,isSymbolicLink:()=>false});
      for(const k of files.keys())if(k.startsWith(pre)&&!k.slice(pre.length).includes("/"))
        names.push({name:k.slice(pre.length),isDirectory:()=>false,isFile:()=>true,isSymbolicLink:()=>false});
      let i=0;return{readSync:()=>i<names.length?names[i++]:null,closeSync:()=>{}};}
  };
}
function installShim(name,capture){
  const fs=makeFs(capture);
  globalThis.Buffer={from:x=>x instanceof Uint8Array?new Uint8Array(x):enc.encode(String(x))};
  globalThis.process={
    argv:["browser",name+".mjs","one","two"],
    env:{JS_SA_MARKER:"hello42"},
    pid:4242,ppid:1,execPath:"/browser",platform:"linux",arch:"x64",
    getuid:()=>1000,getgid:()=>1000,kill:()=>true,umask:()=>0o022,
    cwd:()=>"/tmp/sa-browser/js-sa-cwd",
    exit:code=>{throw new ExitSentinel(code|0);},
    stdout:{write:b=>{capture.out.push(new Uint8Array(b));return true;}},
    stderr:{write:b=>{capture.err.push(new Uint8Array(b));return true;}},
    hrtime:{bigint:()=>BigInt(Math.round(performance.now()*1e6))},
    cpuUsage:()=>({user:0,system:0}),
    on:()=>{},removeAllListeners:()=>{},
    getBuiltinModule:m=>{
      if(m==="node:fs")return fs;
      if(m==="node:tty")return{isatty:()=>false};
      if(m==="node:crypto")return{
        randomBytes:n=>{const r=new Uint8Array(n);crypto.getRandomValues(r);return r;},
        randomFillSync:b=>{crypto.getRandomValues(b);return b;}};
      throw new Error("no builtin "+m);}
  };
}
function concat(parts){let n=0;for(const p of parts)n+=p.length;
  const r=new Uint8Array(n);let o=0;for(const p of parts){r.set(p,o);o+=p.length;}return r;}
function exitCodeOf(v){if(Array.isArray(v))return v[0]!==0?v[0]:exitCodeOf(v[1]);
  return typeof v==="bigint"?Number(v):typeof v==="number"?v:0;}
async function runOne(s){
  globalThis.Buffer=__origBuffer;
  const gz=b64bytes(s.code_gz_b64);
  const stream=new Blob([gz]).stream().pipeThrough(new DecompressionStream("gzip"));
  const code=await new Response(stream).text();
  const capture={out:[],err:[]}; installShim(s.name,capture);
  const url=URL.createObjectURL(new Blob([code],{type:"text/javascript"}));
  const t0=performance.now(); let rc=null,note="";
  try{
    const mod=await import(url);
    rc=exitCodeOf(mod.main());
  }catch(e){
    if(e instanceof ExitSentinel)rc=e.code;
    else if(e&&e.__sa_panic_code!==undefined){
      capture.err.push(enc.encode("PANIC: code="+e.__sa_panic_code+" "+e.__sa_panic_msg+"\\n"));
      rc=128+(e.__sa_panic_code&0x7f); note="panic "+e.__sa_panic_code;
    }else{rc=-1;note=String(e&&e.stack||e).slice(0,300);}
  }finally{URL.revokeObjectURL(url);}
  const ms=Math.round(performance.now()-t0);
  const out=concat(capture.out),exp=b64bytes(s.expected_b64);
  let same=out.length===exp.length;
  if(same)for(let i=0;i<out.length;i++)if(out[i]!==exp[i]){same=false;
    note=(note?note+" ":"")+"first-diff@"+i;break;}
  const pass=rc===0&&same;
  return{name:s.name,pass,rc,stdout:out.length,expected:exp.length,
    mjs:s.code_bytes,ms,note,
    stderr:dec.decode(concat(capture.err)).slice(0,300)};
}
(async()=>{
  const rows=document.getElementById("rows");const results=[];
  for(const s of SAMPLES){
    const r=await runOne(s);results.push(r);
    const tr=document.createElement("tr");
    tr.innerHTML="<td>"+r.name+"</td><td class=\\""+(r.pass?"pass":"fail")+"\\">"+
      (r.pass?"PASS":"FAIL")+"</td><td>"+r.rc+"</td><td>"+r.stdout+"</td><td>"+
      r.expected+"</td><td>"+r.mjs+"</td><td>"+r.ms+"</td><td></td>";
    tr.lastChild.textContent=r.note+(r.stderr?" stderr:"+r.stderr:"");
    rows.appendChild(tr);
    console.log(r.name+": "+(r.pass?"PASS":"FAIL")+" rc="+r.rc+" stdout="+r.stdout+" expected="+r.expected);
    await new Promise(res=>setTimeout(res,0));
  }
  const passed=results.filter(r=>r.pass).length;
  const summary=passed+"/"+results.length+" JS byte-exact [browser]";
  document.getElementById("summary").textContent=summary+" — "+navigator.userAgent;
  document.title=summary;
  window.__SA_BROWSER_RESULT__={passed,total:results.length,ua:navigator.userAgent,results};
  console.log(summary);
})();
</script></body></html>
"""
html = html.replace("__DATA__", data)
out = os.path.join(HERE, "sa-js-browser-harness.html")
open(out, "w").write(html)
print(out, len(html), hashlib.sha256(html.encode()).hexdigest())
for s in samples:
    print(s["name"], s["code_bytes"], s["expected_bytes"], s["code_sha256"][:12])
