#!/usr/bin/env python3
# extern95 (99770): extern set-difference with signatures.
# Sets (see PROBE-ruili-c-extern95-hello-wallclock-20261227.md):
#  U   = @extern names declared in corpus363 SA + eleven shapes SA
#  A   = per-name provision in the same TUs' escape-mode generated C
#        (core_weak / weak_stub / builtin_static / no_def) + C signature
#  B   = A names with a definition; source lists in lib/emit_c.ml
#        (core/libc/builtin/math_direct) as the claimed surface
#  C   = diffs: referenced-undefined, defined-unreferenced,
#        signature variants (C-side, SA-side, vs pin)
#  D   = BEAR pin 3f4637f docs/SAI_SIGNATURES.tsv reconciliation
# Inputs (regenerate first, commands in RESULT):
#  .tmp/corpus478/corpus.json, .tmp/extern95/corpus-final.jsonl,
#  .tmp/extern95/corpus478/<hash>/escape.c,
#  .tmp/extern95/final-escape/<shape>.c, lib/emit_c.ml,
#  git show origin/bear-ocaml-asm:docs/SAI_SIGNATURES.tsv
# Output: extern95-diff-20261227.jsonl (one row per name in
#  U | source | pin) + summary JSON on stdout.
import collections
import json
import re
import subprocess
import sys

EXT = re.compile(r'^\s*@extern\s+([A-Za-z_][\w]*)\s*\(.*$', re.M)
DEF = re.compile(
    r'^(SA_CORE_LINK|SA_WEAK|static(?:\s+SA_UNUSED)?(?:\s+SA_INLINE)?)'
    r'\s+(.+?)\b([A-Za-z_]\w*)\s*\(([^;{]*)\)\s*\{', re.M)
PROTO = re.compile(r'^extern\s+(.+?)\b([A-Za-z_]\w*)\s*\(([^;{]*)\);', re.M)
SHAPES = {'hello': 'examples/hello.sa', 'fib': 'examples/fib.sa',
          'vtable': 'examples/vtable.sa', 'pure': '.tmp/shrink76/pure.sa',
          'std': '.tmp/shrink76/std.sa', 'empty': '.tmp/shrink76/empty.sa',
          'exportonly': '.tmp/shrink76/exportonly.sa',
          'th1': '.tmp/shrink77/th1.sa', 'ta1': '.tmp/shrink77/ta1.sa',
          'detach': '.tmp/shrink77/detach.sa',
          'poolshape': '.tmp/shrink77/poolshape.sa'}
CLASS = {'SA_CORE_LINK': 'core_weak', 'SA_WEAK': 'weak_stub'}


def norm_sig(s):
    return re.sub(r'\s+', ' ', s).strip()


def canon_sig(s):
    # type-only form: drop param names and cap markers (&, *, ^)
    m = re.match(r'@extern\s+\w+\s*\((.*)\)\s*->\s*(.+)$', s)
    if not m:
        return s
    params, ret = m.groups()
    types = []
    for p in params.split(','):
        p = p.strip()
        if p:
            types.append(p.split(':')[-1].strip() if ':' in p else p)
    return '(%s)->%s' % (','.join(types), ret.strip())


def parse_emit_lists():
    src = open('lib/emit_c.ml', encoding='utf-8').read()

    def parse_list(name):
        i = src.index('let %s' % name)
        j = src.index('[', i)
        depth = k = 0
        k = j
        instr = False
        comment = 0
        while k < len(src):
            if comment:
                if src[k:k + 2] == '*)':
                    comment -= 1
                    k += 2
                    continue
                if src[k:k + 2] == '(*':
                    comment += 1
                    k += 2
                    continue
                k += 1
                continue
            if instr:
                if src[k] == '\\':
                    k += 2
                    continue
                if src[k] == '"':
                    instr = False
                k += 1
                continue
            if src[k:k + 2] == '(*':
                comment = 1
                k += 2
                continue
            if src[k] == '"':
                instr = True
            elif src[k] == '[':
                depth += 1
            elif src[k] == ']':
                depth -= 1
                if depth == 0:
                    break
            k += 1
        body = re.sub(r'\(\*.*?\*\)', '', src[j:k + 1], flags=re.S)
        return re.findall(r'"([A-Za-z_][\w]*)"', body)

    md = parse_list('math_direct_externs')
    return {'core': set(parse_list('core_externs')),
            'libc': set(parse_list('libc_externs')),
            'builtin': set(parse_list('builtin_externs')),
            'math_direct': {md[i] for i in range(0, len(md), 2)},
            'math_libm': {md[i + 1] for i in range(0, len(md), 2)}}


def main():
    corpus = json.load(open('.tmp/corpus478/corpus.json'))
    rows = [json.loads(l) for l in open('.tmp/extern95/corpus-final.jsonl')]
    ok = {r['hash'] for r in rows if r.get('escape_rc') == 0}
    assert len(ok) == 363, len(ok)
    tus = []  # (tag, sa_text, escape_c_path)
    for c in corpus:
        if c['hash'] in ok:
            tus.append((c['hash'], c['text'],
                        '.tmp/extern95/corpus478/%s/escape.c' % c['hash']))
    for name, path in SHAPES.items():
        tus.append((name, open(path, encoding='utf-8').read(),
                    '.tmp/extern95/final-escape/%s.c' % name))

    info = {}

    def rec(name):
        return info.setdefault(name, dict(
            name=name, tu_count=0, sa_sigs=set(), c_class=collections.Counter(),
            c_sigs=set(), slot_sigs=set(), proto_sigs=set()))

    for tag, sa_text, c_path in tus:
        declared = {}
        for m in EXT.finditer(sa_text):
            declared.setdefault(m.group(1), set()).add(norm_sig(m.group(0)))
        txt = open(c_path, encoding='utf-8', errors='replace').read()
        defs = {}
        for m in DEF.finditer(txt):
            kind, ret, name, params = m.groups()
            cls = CLASS.get(kind, 'builtin_static')
            sig = '%s %s(%s)' % (norm_sig(ret), name, norm_sig(params))
            defs.setdefault(name, []).append((cls, sig))
        slot = {}
        mb = re.search(r'declared core runtime signatures \(slot ABI\):(.*?)\*/',
                       txt, re.S)
        if mb:
            for line in mb.group(1).splitlines():
                mm = re.match(r'\s*(.+?)\b([A-Za-z_]\w*)\((.*)\);\s*$', line)
                if mm:
                    slot[mm.group(2)] = norm_sig(line)
        protos = {}
        for m in PROTO.finditer(txt):
            ret, name, params = m.groups()
            protos.setdefault(name, set()).add(
                'extern %s %s(%s);' % (norm_sig(ret), name, norm_sig(params)))
        for name, sigs in declared.items():
            r = rec(name)
            r['tu_count'] += 1
            r['sa_sigs'] |= sigs
            if name in defs:
                for cls, sig in defs[name]:
                    r['c_class'][cls] += 1
                    r['c_sigs'].add(sig)
            else:
                r['c_class']['no_def'] += 1
            if name in slot:
                r['slot_sigs'].add(slot[name])
            if name in protos:
                r['proto_sigs'] |= protos[name]

    lists = parse_emit_lists()
    src_class = {}
    for cls in ('core', 'libc', 'builtin', 'math_direct'):
        for n in lists[cls]:
            assert n not in src_class, (n, cls, src_class.get(n))
            src_class[n] = cls

    tsv = subprocess.check_output(
        ['git', 'show', 'origin/bear-ocaml-asm:docs/SAI_SIGNATURES.tsv'],
        text=True)
    pin_head = subprocess.check_output(
        ['git', 'rev-parse', 'origin/bear-ocaml-asm'], text=True).strip()
    pin = {}
    for line in tsv.splitlines():
        if line.startswith('#') or not line.strip():
            continue
        f = line.split('\t')
        pin[f[0]] = norm_sig(f[1])

    universe = set(info)
    out = []
    for name in sorted(universe | set(src_class) | set(pin)):
        r = info.get(name)
        c_classes = dict(r['c_class']) if r else {}
        diffs = []
        if r and set(c_classes) == {'no_def'}:
            diffs.append('referenced_undefined_libc'
                         if src_class.get(name) == 'libc'
                         else 'referenced_undefined_nonlibc')
        if name not in universe and name in src_class:
            diffs.append('defined_unreferenced_in_corpus')
        if r and len(r['c_sigs']) > 1:
            diffs.append('multi_c_sig')
        if r and len(r['sa_sigs']) > 1:
            diffs.append('multi_sa_sig')
        if r and name in pin and pin[name] == 'no-sai':
            diffs.append('pin_no_sai')
        elif r and name in pin and pin[name] not in r['sa_sigs']:
            if any(canon_sig(s) == canon_sig(pin[name]) for s in r['sa_sigs']):
                diffs.append('pin_sa_sig_text_only_mismatch')
            else:
                diffs.append('pin_sa_sig_type_mismatch')
        if name in pin and name not in src_class:
            diffs.append('pin_not_in_source_weak_stub_only')
        if name in src_class and name not in pin:
            diffs.append('source_not_in_pin')
        out.append(dict(
            name=name, in_corpus=name in universe,
            tu_count=r['tu_count'] if r else 0,
            sa_sigs=sorted(r['sa_sigs']) if r else [],
            c_class=c_classes,
            c_sigs=sorted(r['c_sigs']) if r else [],
            slot_sigs=sorted(r['slot_sigs']) if r else [],
            proto_sigs=sorted(r['proto_sigs']) if r else [],
            src_class=src_class.get(name),
            pin_sig=pin.get(name), diffs=diffs))

    with open('extern95-diff-20261227.jsonl', 'w', encoding='utf-8') as f:
        for d in out:
            f.write(json.dumps(d, ensure_ascii=False, sort_keys=True) + '\n')

    def cnt(pred):
        return sum(1 for d in out if pred(d))

    summary = dict(
        tus=len(tus), universe_U=len(universe),
        A_core_weak=cnt(lambda d: set(d['c_class']) == {'core_weak'}),
        A_weak_stub=cnt(lambda d: set(d['c_class']) == {'weak_stub'}),
        A_builtin_static=cnt(lambda d: set(d['c_class']) == {'builtin_static'}),
        A_no_def=cnt(lambda d: set(d['c_class']) == {'no_def'}),
        A_mixed_class=cnt(lambda d: len(d['c_class']) > 1),
        B_defined_in_corpus=cnt(lambda d: d['in_corpus'] and d['c_sigs']),
        src_core=len(lists['core']), src_libc=len(lists['libc']),
        src_builtin=len(lists['builtin']),
        src_math_direct=len(lists['math_direct']),
        src_union=len(src_class),
        C_ref_undef_libc=cnt(lambda d: 'referenced_undefined_libc' in d['diffs']),
        C_ref_undef_nonlibc=[d['name'] for d in out
                             if 'referenced_undefined_nonlibc' in d['diffs']],
        C_defined_unreferenced=cnt(
            lambda d: 'defined_unreferenced_in_corpus' in d['diffs']),
        C_multi_c_sig=[d['name'] for d in out if 'multi_c_sig' in d['diffs']],
        C_multi_sa_sig=[d['name'] for d in out if 'multi_sa_sig' in d['diffs']],
        C_pin_no_sai=[d['name'] for d in out if 'pin_no_sai' in d['diffs']],
        C_pin_text_only=[d['name'] for d in out
                         if 'pin_sa_sig_text_only_mismatch' in d['diffs']],
        C_pin_type_mismatch=[d['name'] for d in out
                             if 'pin_sa_sig_type_mismatch' in d['diffs']],
        U_by_src=dict(collections.Counter(
            str(d['src_class']) for d in out if d['in_corpus'])),
        weak_stub_names=[d['name'] for d in out
                         if set(d['c_class']) == {'weak_stub'}],
        unref_by_src=dict(collections.Counter(
            str(d['src_class']) for d in out
            if 'defined_unreferenced_in_corpus' in d['diffs'])),
        slot_eq_c_def=all(
            s.rstrip(';') in d['c_sigs'] for d in out for s in d['slot_sigs']),
        proto_names=cnt(lambda d: d['proto_sigs']),
        D_pin_rows=len(pin), D_pin_head=pin_head,
        D_pin_not_in_source=cnt(
            lambda d: 'pin_not_in_source_weak_stub_only' in d['diffs']),
        D_source_not_in_pin=cnt(lambda d: 'source_not_in_pin' in d['diffs']),
        D_U_in_pin=cnt(lambda d: d['in_corpus'] and d['pin_sig']),
        D_U_not_in_pin=[d['name'] for d in out
                        if d['in_corpus'] and not d['pin_sig']],
        rows=len(out))
    json.dump(summary, open('.tmp/extern95/summary.json', 'w'),
              ensure_ascii=False, indent=1)
    print(json.dumps(summary, ensure_ascii=False, indent=1))


if __name__ == '__main__':
    sys.exit(main())
