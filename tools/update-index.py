#!/usr/bin/env python3
import pathlib, re
root = pathlib.Path(__file__).parent.parent
done = sorted(str(p.parent.relative_to(root/'examples/src/examples'))
              for p in (root/'examples/src/examples').rglob('main.rt'))
s = (root/'index.html').read_text()
s = re.sub(r"const done = new Set\(\[.*?\]\);",
           "const done = new Set([" + ",".join(f"'{d}'" for d in done) + "]);", s, flags=re.S)
(root/'index.html').write_text(s)
print(len(done), 'ported')
