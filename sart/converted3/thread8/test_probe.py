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
    err_has='stub in sart round3')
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
run('deferred-sla', ['sla', 'lint'], 1, err_has='not translated yet')

# ---- round3: cache hit/store, do_test, emit-runtime ----
run('cache-warm-hits',
    ['--timing', 'build-asm', '--cache-dir', 'cache', '--out-dir', 'out',
     'a.sa', 'b.sa'], 0, err_has='cache_hits=2 misses=0')
cache_files = sorted((WORK/'cache').glob('*.s'))
assert len(cache_files) == 2, cache_files
assert all(len(f.stem) == 32 for f in cache_files), cache_files
(WORK/'a.sa').write_text('@fn main() -> i32\n  ret 43\n')
run('cache-content-rekey',
    ['--timing', 'build-asm', '--cache-dir', 'cache', '--out-dir', 'out',
     'a.sa', 'b.sa'], 0, err_has='cache_hits=1 misses=1')
run('cache-env-rekey',
    ['--timing', 'build-asm', '--cache-dir', 'cache', '--out-dir', 'out',
     'a.sa', 'b.sa'], 0, err_has='cache_hits=0 misses=2',
    env={'SA_PEEP': '1'})
run('cache-path-spelling-hit',
    ['--timing', 'build-asm', '--cache-dir', 'cache', '--out-dir', 'out',
     './a.sa', 'b.sa'], 0, err_has='cache_hits=2 misses=0')
(WORK/'imp.sa').write_text('@import "dep.sa"\n@fn main() -> i32\n  ret 1\n')
(WORK/'dep.sa').write_text('@fn dep() -> i32\n  ret 2\n')
run('cache-import-miss',
    ['--timing', 'build-asm', '--cache-dir', 'cache2', '--out-dir', 'out',
     'imp.sa'], 0, err_has='cache_hits=0 misses=1')
run('cache-import-hit',
    ['--timing', 'build-asm', '--cache-dir', 'cache2', '--out-dir', 'out',
     'imp.sa'], 0, err_has='cache_hits=1 misses=0')
(WORK/'dep.sa').write_text('@fn dep() -> i32\n  ret 3\n')
run('cache-import-dep-rekey',
    ['--timing', 'build-asm', '--cache-dir', 'cache2', '--out-dir', 'out',
     'imp.sa'], 0, err_has='cache_hits=0 misses=1')
(WORK/'env.sa').write_text('EXPAND ENV! out, "MY_KEY"\n@fn main() -> i32\n  ret 1\n')
run('cache-envkey-miss',
    ['--timing', 'build-asm', '--cache-dir', 'cache3', '--out-dir', 'out',
     'env.sa'], 0, err_has='misses=1', env={'MY_KEY': 'v1'})
run('cache-envkey-hit',
    ['--timing', 'build-asm', '--cache-dir', 'cache3', '--out-dir', 'out',
     'env.sa'], 0, err_has='cache_hits=1', env={'MY_KEY': 'v1'})
run('cache-envkey-rekey',
    ['--timing', 'build-asm', '--cache-dir', 'cache3', '--out-dir', 'out',
     'env.sa'], 0, err_has='cache_hits=0 misses=1', env={'MY_KEY': 'v2'})
(WORK/'badenv.sa').write_text('ENV! r, %param\n@fn main() -> i32\n  ret 1\n')
run('cache-bypass-nonliteral-env',
    ['--timing', 'build-asm', '--cache-dir', 'cache4', '--out-dir', 'out',
     'badenv.sa'], 0, err_has='cache_hits=0 misses=1')
run('cache-bypass-again',
    ['--timing', 'build-asm', '--cache-dir', 'cache4', '--out-dir', 'out',
     'badenv.sa'], 0, err_has='cache_hits=0 misses=1')
# polluted emit-obj cache entry must miss, not deliver
run('cache-obj-miss',
    ['--timing', 'build-asm', '--emit-obj', '--cache-dir', 'cache5',
     '--out-dir', 'out', 'b.sa'], 0, err_has='misses=1')
obj_entries = list((WORK/'cache5').glob('*.o'))
assert len(obj_entries) == 1
obj_entries[0].write_bytes(b'not elf at all')
run('cache-obj-polluted-miss',
    ['--timing', 'build-asm', '--emit-obj', '--cache-dir', 'cache5',
     '--out-dir', 'out', 'b.sa'], 0, err_has='cache_hits=0 misses=1')
run('cache-obj-hit',
    ['--timing', 'build-asm', '--emit-obj', '--cache-dir', 'cache5',
     '--out-dir', 'out', 'b.sa'], 0, err_has='cache_hits=1 misses=0')

(WORK/'t.sa').write_text(
    '@test "alpha passes"() -> void:\n  ret\n'
    '@test "beta int"() -> i32:\n  ret 0\n'
    '@test ignored "gamma skipped"() -> void:\n  ret\n'
    '@fn helper() -> i32\n  ret 1\n')
run('test-list', ['test', '--list', 't.sa'], 0, 'alpha passes')
run('test-run', ['test', 't.sa'], 0, '2 passed; 0 failed; 1 skipped')
run('test-filter', ['test', '--filter', 'beta', 't.sa'], 0,
    '1 passed; 0 failed; 0 skipped')
run('test-filter-none', ['test', '--filter', 'zzz', 't.sa'], 0,
    '0 passed; 0 failed; 0 skipped')
(WORK/'t2.sa').write_text('@test should_panic "boom"() -> void:\n  ret\n')
# interp stub returns 0 (no panic), so should_panic must FAIL loudly
run('test-should-panic-stub-fails', ['test', 't2.sa'], 1,
    'test boom ... FAILED')
run('test-missing-arg', ['test'], 2, err_has='requires a file')

# emit-runtime on a self-written C object (own sample)
(WORK/'u.c').write_text(
    'extern long sa_print_bytes(long); extern long mmap();'
    'extern long sa_heap_alloc(long); extern long unknown_ext(long);'
    'long sa_f_main(long x){return x;}'
    'long use(long x){return sa_print_bytes(x)+mmap()+sa_heap_alloc(x)'
    '+unknown_ext(x);}\n')
subprocess.run(['cc', '-c', 'u.c', '-o', 'u.o'], cwd=WORK, check=True)
run('emit-runtime-none', ['emit-runtime'], 2,
    err_has='needs at least one unit')
run('emit-runtime', ['emit-runtime', 'u.o'], 0, 'mode=runtime',
    err_has='builtins=3 unresolved_nonbuiltin=1')
run('emit-runtime-unresolved', ['emit-runtime', 'u.o'], 0,
    err_has='unresolved (not a builtin, left for ld): unknown_ext')
run('emit-runtime-out', ['emit-runtime', '-o', 'rt.s', 'u.o'], 0,
    err_has='units=1')
assert 'mode=runtime' in (WORK/'rt.s').read_text()
run('emit-runtime-dynamic', ['emit-runtime', '--link=dynamic', 'u.o'], 0,
    'link=dynamic')
run('emit-runtime-bad-link', ['emit-runtime', '--link=weird', 'u.o'], 2,
    err_has="unknown --link 'weird'")
(WORK/'notelf.o').write_bytes(b'hello world, not an object file at all......')
run('emit-runtime-notelf', ['emit-runtime', 'notelf.o'], 2,
    err_has='not an ELF file')
run('emit-runtime-missing', ['emit-runtime', 'nope.o'], 1,
    err_has='cannot open')

(WORK/'sc.sa').write_text('@fn main() -> i32\n  ret 1\n')
run('cache-sidecar-miss',
    ['--timing', 'build-asm', '--cache-dir', 'cache6', '--out-dir', 'out',
     'sc.sa'], 0, err_has='misses=1')
(WORK/'sc.sai').write_text('@fn side() -> i32\n  ret 9\n')
run('cache-sidecar-appears-rekey',
    ['--timing', 'build-asm', '--cache-dir', 'cache6', '--out-dir', 'out',
     'sc.sa'], 0, err_has='cache_hits=0 misses=1')
run('cache-sidecar-hit',
    ['--timing', 'build-asm', '--cache-dir', 'cache6', '--out-dir', 'out',
     'sc.sa'], 0, err_has='cache_hits=1 misses=0')
(WORK/'withinc.sa').write_text('INCLUDE! "inc.sa"\n@fn main() -> i32\n  ret 1\n')
(WORK/'inc.sa').write_text('@fn inc() -> i32\n  ret 5\n')
run('cache-include-miss',
    ['--timing', 'build-asm', '--cache-dir', 'cache7', '--out-dir', 'out',
     'withinc.sa'], 0, err_has='misses=1')
run('cache-include-hit',
    ['--timing', 'build-asm', '--cache-dir', 'cache7', '--out-dir', 'out',
     'withinc.sa'], 0, err_has='cache_hits=1 misses=0')
(WORK/'inc.sa').write_text('@fn inc() -> i32\n  ret 6\n')
run('cache-include-dep-rekey',
    ['--timing', 'build-asm', '--cache-dir', 'cache7', '--out-dir', 'out',
     'withinc.sa'], 0, err_has='cache_hits=0 misses=1')

print(f'{n-len(fails)}/{n} passed; fails={fails}')
sys.exit(1 if fails else 0)
