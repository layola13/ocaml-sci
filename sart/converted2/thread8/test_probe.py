import subprocess, pathlib, os, sys, shutil
BASE = pathlib.Path(__file__).parent
BIN = str(BASE/'probe/cli_asm')
WORK = BASE/'probe/work'
if WORK.exists(): shutil.rmtree(WORK)
WORK.mkdir(parents=True)
(WORK/'a.sa').write_text('@fn main() -> i32\n  ret 42\n')
(WORK/'b.sa').write_text('@fn helper() -> i32\n  ret 1\n  ret 2\n')
fails = []
n = 0
def run(name, args, rc, out_has=None, err_has=None, env=None):
    global n; n += 1
    e = dict(os.environ); e.update(env or {})
    p = subprocess.run([BIN]+args, capture_output=True, text=True,
                       cwd=WORK, env=e)
    ok = p.returncode == rc
    if out_has and out_has not in p.stdout: ok = False
    if err_has and err_has not in p.stderr: ok = False
    print(('PASS' if ok else 'FAIL'), name, 'rc', p.returncode,
          '|', (p.stdout+p.stderr).strip().split('\n')[0][:110])
    if not ok:
        fails.append(name)
        print('  stdout:', p.stdout[:400]); print('  stderr:', p.stderr[:400])

run('version', ['version'], 0, 'sa ocaml-sci 0.1.0')
run('help', ['--help'], 0, 'build-asm <file.sa>...')
run('noarg', [], 2, err_has='usage: sa')
run('unknown', ['frobnicate'], 2, err_has="unknown command 'frobnicate'")
run('check', ['check', 'a.sa'], 0, 'a.sa: OK (2 instructions, gas 2)')
run('check-json', ['--json', 'check', 'a.sa'], 0, '"ok":true')
run('check-dump-ir', ['check', '--dump-ir', 'a.sa'], 0, '0: @fn main')
run('check-timing', ['--timing', 'check', 'a.sa'], 0, err_has='[timing] check')
run('check-missing-arg', ['check'], 2, err_has='requires a file')
run('check-missing-file', ['check', 'nope.sa'], 1, err_has='cannot open')
run('dump-cap', ['dump-cap', 'a.sa'], 0, 'STUB dump-cap')
run('dump-cap-json', ['dump-cap', '--format', 'json', 'a.sa'], 0, '"stub":true')
run('dump-cap-badfmt', ['dump-cap', '--format', 'yaml', 'a.sa'], 2,
    err_has='expects text|json')
run('run-stub', ['run', 'a.sa', '--gas', '100'], 0, err_has='[stub] interp')
run('run-bad-gas', ['run', 'a.sa', '--gas', 'x'], 2, err_has='--gas expects')
run('build-asm', ['build-asm', 'a.sa', '-o', 'a.s'], 0)
print('  a.s:', (WORK/'a.s').read_text().strip())
run('build-asm-default-ext', ['build-asm', 'b.sa'], 0)
assert (WORK/'b.s').exists()
run('build-asm-dynamic', ['build-asm', '--link=dynamic', 'a.sa', '-o', 'd.s'], 0)
assert 'link=dynamic' in (WORK/'d.s').read_text()
run('build-asm-bad-link', ['build-asm', '--link=weird', 'a.sa'], 2,
    err_has="unknown --link 'weird'")
run('build-asm-object-crate',
    ['build-asm', '--object', '--crate', 'mycrate', 'a.sa', '-o', 'o.s'], 0)
assert 'crate=mycrate' in (WORK/'o.s').read_text()
run('build-asm-bad-crate',
    ['build-asm', '--object', '--crate', '9bad', 'a.sa'], 2,
    err_has='invalid --crate')
run('build-asm-crate-no-object', ['build-asm', '--crate', 'x', 'a.sa'], 2,
    err_has='--crate requires --object')
run('build-asm-obj-runtime-excl',
    ['build-asm', '--object', '--runtime', 'a.sa'], 2, err_has='exclusive')
run('build-asm-dce', ['build-asm', '--dce=std', 'a.sa', '-o', 'dce.s'], 0)
assert 'dce=std' in (WORK/'dce.s').read_text()
run('build-asm-dce-bad', ['build-asm', '--dce=banana', 'a.sa'], 2,
    err_has='--dce expects')
run('emit-obj', ['build-asm', '--emit-obj', 'a.sa', '-o', 'a.o'], 0)
assert (WORK/'a.o').read_bytes()[:4] == b'\x7fELF'
run('emit-obj-runtime', ['build-asm', '--emit-obj', '--runtime', 'a.sa'], 2,
    err_has='whole/object-only')
run('emit-obj-dynamic',
    ['build-asm', '--emit-obj', '--link=dynamic', 'a.sa'], 2,
    err_has='static-only')
run('emit-obj-reject-fallback',
    ['build-asm', '--emit-obj', 'a.sa', '-o', 'r.o'], 1,
    err_has='fallback to as', env={'SA_STUB_OBJ_REJECT': '1'})
assert (WORK/'r.o.fallback.s').exists()
run('float-mutual',
    ['build-asm', '--rattle-float=on', '--c-float=on', 'a.sa'], 2,
    err_has='mutually exclusive')
run('float-bad-value', ['build-asm', '--c-float=maybe', 'a.sa'], 2,
    err_has='--c-float expects off|on')
run('float-conflict-object',
    ['build-asm', '--c-float=on', '--object', 'a.sa'], 2,
    err_has='conflicts with --object')
run('float-stub-build', ['build-asm', '--c-float=on', 'a.sa'], 2,
    err_has='stub in sart round2')
run('float-batch', ['build-asm', '--rattle-float=on', 'a.sa', 'b.sa'], 2,
    err_has='single-file only')
(WORK/'out').mkdir(exist_ok=True)
run('batch', ['build-asm', '--out-dir', 'out', 'a.sa', 'b.sa'], 0)
assert (WORK/'out/a.s').exists() and (WORK/'out/b.s').exists()
run('batch-o-err', ['build-asm', '-o', 'x.s', 'a.sa', 'b.sa'], 2,
    err_has='-o is single-file only')
run('batch-bad-jobs', ['build-asm', '--jobs', '0', 'a.sa', 'b.sa'], 2,
    err_has='--jobs expects positive')
run('batch-cache-timing',
    ['--timing', 'build-asm', '--cache-dir', 'cache', '--out-dir', 'out',
     'a.sa', 'b.sa'], 0, err_has='cache_hits=0 misses=2')
run('batch-emit-obj',
    ['build-asm', '--emit-obj', '--out-dir', 'out', 'a.sa', 'b.sa'], 0)
assert (WORK/'out/a.o').read_bytes()[:4] == b'\x7fELF'
run('layout', ['layout', '--name', 'P', '--fields', 'a:u32,b:f64'], 0,
    '#def P_SIZE = 16')
run('layout-json',
    ['layout', '--name', 'P', '--fields', 'a:u32', '--format', 'json'], 0,
    '"size":4')
run('layout-bad-field', ['layout', '--name', 'P', '--fields', 'a:zzz'], 1,
    err_has='error[UnsupportedType]')
run('layout-missing-name', ['layout', '--fields', 'a:u32'], 2,
    err_has='requires --name')
run('explain-name', ['explain', 'GasExceeded'], 0, 'GasExceeded (SA-')
run('explain-unknown', ['explain', 'Nope'], 1, err_has='unknown trap')
run('explain-none', ['explain'], 2, err_has='usage: sa explain')
run('sab-disasm', ['sab-disasm', 'a.sa'], 1, err_has='SAB support is deferred')
run('fn-size-bad', ['--fn-size-warn', '0', 'check', 'a.sa'], 2,
    err_has='positive integer')
run('fn-size-inverted',
    ['--fn-size-warn=6000', 'check', 'a.sa'], 2, err_has='warn < error')
run('fn-size-ok', ['--fn-size-warn=100', 'check', 'a.sa'], 0, 'OK')
run('strip-warn', ['build-asm', '--strip', 'a.sa', '-o', 's.s'], 0,
    err_has='[stub] --strip')
run('deferred-build', ['build', 'a.sa'], 1, err_has='not translated yet')
run('deferred-test', ['test', 'a.sa'], 1, err_has='not translated yet')
run('deferred-sla', ['sla', 'lint'], 1, err_has='not translated yet')
print(f'{n-len(fails)}/{n} passed; fails={fails}')
sys.exit(1 if fails else 0)
