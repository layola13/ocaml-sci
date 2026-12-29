#!/usr/bin/env python3
"""Derive node browser-sim from packed HTML: same shim/runOne code,
data URL instead of Blob module URL, DOM runner replaced by console."""
import re
html = open("sa-js-browser-harness.html").read()
script = html.split("<script>\n", 1)[1].rsplit("</script>", 1)[0]
script = script.replace('document.getElementById("ua").textContent = navigator.userAgent;\n', "")
script = script.replace(
    'const url=URL.createObjectURL(new Blob([code],{type:"text/javascript"}));',
    'const url="data:text/javascript;base64,"+NodeBuffer.from(code).toString("base64");')
script = script.replace("}finally{URL.revokeObjectURL(url);}", "}finally{}")
script = script.split("(async()=>{")[0]
assert "createObjectURL" not in script and "document." not in script
runner = '''
let passed=0;
for(const s of SAMPLES){const r=await runOne(s);
  console.log(r.name+": "+(r.pass?"PASS":"FAIL")+" rc="+r.rc+" stdout="+r.stdout+" expected="+r.expected+(r.note?" "+r.note.slice(0,160):""));
  if(r.pass)passed++;}
console.log(passed+"/"+SAMPLES.length+" JS byte-exact [browser-sim node]");
'''
open("sim.mjs", "w").write(
    'import {Buffer as NodeBuffer} from "node:buffer";\n' + script + runner)
print("sim.mjs written")
