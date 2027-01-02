#!/usr/bin/env python3
# host/pc.rt is source of truth; host/pc.sai derived for sla linking
import re, pathlib
src = pathlib.Path('host/pc.rt').read_text()
fns = re.findall(r'fn (pc_[a-zA-Z0-9_]+\([^)]*\) -> i32);', src)
pathlib.Path('host/pc.sai').write_text(
    '// AUTO-GENERATED from host/pc.rt - do not edit\n'
    + ''.join(f'extern fn {f};\n' for f in fns))
print(f'pc.sai: {len(fns)} externs')
