#!/usr/bin/env python3
"""Segment78 (98005) block-inventory probe.

Faithful Python replica of shrink_c in lib/emit_c.ml (segment76/77):
comment/literal stripping, ## paste-macro parsing, top-level chunk
split, classify (names/droppable/root), paste reference synthesis,
reachability closure.  Extra roots (@export / library form) are not
known from C text alone; the replica runs with extra_roots=[] and
the caller compares predicted shrink bytes against the real
shrink_only output to bound that gap.

Usage: blocklist78_probe.py escape.c [shrink_only.c]  -> JSON line
       blocklist78_probe.py --corpus DIR               -> aggregate
"""
import json, os, re, sys
from collections import Counter, defaultdict

TYPE_WORDS = set("""static const unsigned signed volatile SA_UNUSED SA_WEAK
SA_CORE_LINK SA_INLINE struct enum union void char short int long float
double _Thread_local __thread extern typedef inline size_t uint8_t
uint16_t uint32_t uint64_t int8_t int16_t int32_t int64_t uintptr_t
intptr_t bool _Bool""".split())
def blen(s):
    return len(s.encode('utf-8','surrogateescape'))

ID = re.compile(r'[A-Za-z_][A-Za-z0-9_]*')

def strip(text):
    b = bytearray(text.encode('utf-8', 'surrogateescape'))
    # work on str; blanking preserves length/newlines
    a = list(text); n = len(text); i = 0
    def blank(lo, hi):
        for k in range(lo, hi):
            if a[k] != '\n': a[k] = ' '
    while i < n:
        if text.startswith('/*', i):
            j = text.find('*/', i + 2)
            j = n if j < 0 else j + 2
            blank(i, j); i = j
        elif text.startswith('//', i):
            j = text.find('\n', i); j = n if j < 0 else j
            blank(i, j); i = j
        elif text[i] in '"\'':
            q = text[i]; j = i + 1
            while j < n:
                if text[j] == '\\': j += 2; continue
                if text[j] == q: j += 1; break
                j += 1
            j = min(j, n); blank(i, j); i = j
        else:
            i += 1
    return ''.join(a)

class Shrink:
    def __init__(self, text):
        self.text = text; self.n = len(text)
        self.clean = strip(text)
        self.paste = []  # (name, params, templates, droppable_def)
        self.parse_paste()
        self.raw = self.split()
        self.chunks = [self.classify(r) for r in self.raw]
        self.apply_paste()
        self.closure()

    def idents(self, lo, hi):
        return ID.findall(self.clean[lo:hi])

    def skip_ws(self, i, hi):
        while i < hi and self.clean[i] in ' \t\r\n': i += 1
        return i

    def read_ident(self, i, hi):
        m = ID.match(self.clean, i, hi)
        return (m.group(), m.end()) if m else None

    def trim(self, lo, hi):
        a = self.skip_ws(lo, hi); b = hi
        while b > a and self.clean[b-1] in ' \t\r\n\\': b -= 1
        return a, b

    def split_top(self, lo, hi):
        parts, depth, start = [], 0, lo
        for k in range(lo, hi):
            c = self.clean[k]
            if c in '([{': depth += 1
            elif c in ')]}': depth -= 1
            elif c == ',' and depth == 0:
                parts.append((start, k)); start = k + 1
        parts.append((start, hi)); return parts

    def single_ident(self, lo, hi):
        a, b = self.trim(lo, hi)
        r = self.read_ident(a, b)
        return r[0] if r and r[1] == b else None

    def parse_paste(self):
        clean, n = self.clean, self.n; i = 0
        while i < n:
            if (i == 0 or clean[i-1] == '\n') and clean.startswith('#define', i) \
               and (i + 7 == n or clean[i+7] in ' \t'):
                name_at = self.skip_ws(i + 7, n)
                r = self.read_ident(name_at, n)
                if r:
                    mname, after = r
                    params, body_at = [], after
                    if after < n and clean[after] == '(':
                        close = clean.find(')', after)
                        if close >= 0:
                            if close > after + 1:
                                params = [x for x in (self.single_ident(a, b)
                                          for a, b in self.split_top(after+1, close)) if x]
                            body_at = close + 1
                    body_end = body_at
                    while True:
                        e = clean.find('\n', body_end)
                        if e < 0: body_end = n; break
                        if e > body_at and clean[e-1] == '\\':
                            body_end = e + 1; continue
                        body_end = e; break
                    toks = []; k = body_at
                    while k < body_end:
                        if clean[k].isalpha() or clean[k] == '_':
                            rr = self.read_ident(k, body_end)
                            toks.append(('id', rr[0])); k = rr[1]
                        elif clean.startswith('##', k):
                            toks.append(('paste', None)); k += 2
                        else: k += 1
                    templates = []; idx = 0
                    while idx < len(toks):
                        if idx + 2 < len(toks) and toks[idx][0] == 'id' \
                           and toks[idx+1][0] == 'paste' and toks[idx+2][0] == 'id':
                            parts = [toks[idx][1], toks[idx+2][1]]; j = idx + 3
                            while j + 1 < len(toks) and toks[j][0] == 'paste' and toks[j+1][0] == 'id':
                                parts.append(toks[j+1][1]); j += 2
                            templates.append(parts); idx = j
                        else: idx += 1
                    has_brace = '{' in clean[body_at:body_end]
                    body_ids = [v for t, v in toks if t == 'id']
                    droppable = has_brace and bool(templates) and 'static' in body_ids \
                        and 'SA_WEAK' not in body_ids and 'SA_CORE_LINK' not in body_ids \
                        and 'constructor' not in body_ids
                    if templates or has_brace:
                        self.paste.append((mname, params, templates, droppable))
                i += 7
            else: i += 1

    def split(self):
        clean, text, n = self.clean, self.text, self.n
        raw = []; i = 0
        paste_names = {m for m, _, _, _ in self.paste}
        while i < n:
            j = self.skip_ws(i, n)
            if j >= n:
                if i < n: raw.append((i, n, False, False))
                i = n
            elif text[j] == '#' and (j == 0 or text[j-1] == '\n'):
                k = j
                while True:
                    e = clean.find('\n', k)
                    if e < 0: k = n; break
                    if e > j and text[e-1] == '\\': k = e + 1; continue
                    k = e + 1; break
                raw.append((i, k, True, True)); i = k
            elif (lambda r: r and r[0] in paste_names and
                  self.skip_ws(r[1], n) < n and clean[self.skip_ws(r[1], n)] == '('
                  )(self.read_ident(j, n)):
                _, after = self.read_ident(j, n)
                paren = self.skip_ws(after, n)
                depth, k, close = 0, paren, n
                while k < n and close == n:
                    if clean[k] == '(': depth += 1
                    elif clean[k] == ')':
                        depth -= 1
                        if depth == 0: close = k + 1
                    k += 1
                raw.append((i, close, False, True)); i = close
            else:
                depth = 0; seen_brace = eq = paren_b = False
                k = j; terminated = False; stop = False
                while not stop and k < n:
                    c = clean[k]
                    if c == '#' and depth == 0 and (k == 0 or clean[k-1] == '\n'):
                        stop = True
                    else:
                        if c == '=' and depth == 0 and not seen_brace: eq = True
                        if c == '(' and depth == 0 and not seen_brace: paren_b = True
                        if c == '{':
                            if depth == 0: seen_brace = True
                            depth += 1; k += 1
                        elif c == '}':
                            depth -= 1; k += 1
                            if depth == 0:
                                ids = self.idents(j, k)
                                first = ids[0] if ids else ''
                                if not eq and first not in ('struct','union','enum','typedef') and paren_b:
                                    terminated = True; stop = True
                            elif depth < 0:
                                terminated = True; stop = True
                        elif c == ';' and depth == 0:
                            k += 1; terminated = True; stop = True
                        else: k += 1
                raw.append((i, k, False, terminated)); i = k
        return raw

    def declarator_name(self, lo, hi):
        clean = self.clean; i = lo
        while i + 1 < hi:
            if clean[i] == '(' and clean[i+1] == '*':
                close = clean.find(')', i, hi)
                if close >= 0:
                    cand = [x for x in self.idents(i, close) if x not in TYPE_WORDS]
                    if cand: return cand[-1]
                    return None
                return None
            i += 1
        eq, depth = hi, 0
        for k in range(lo, hi):
            c = clean[k]
            if c in '([{': depth += 1
            elif c in ')]}': depth -= 1
            elif c == '=' and depth == 0: eq = k; break
        p = clean.find('(', lo, eq)
        cand = [x for x in self.idents(lo, p if p >= 0 else eq) if x not in TYPE_WORDS]
        return cand[-1] if cand else None

    def classify(self, raw):
        start, stop, is_pp, terminated = raw
        clean = self.clean
        ids = self.idents(start, stop)
        c = dict(start=start, stop=stop, names=[], droppable=False,
                 root=True, refs=ids, cat='ambig_other', is_pp=is_pp)
        if is_pp:
            t = start
            while t < stop and clean[t] in ' \t\n\r#': t += 1
            head = self.idents(t, stop)
            if len(head) >= 2 and head[0] == 'define':
                c['cat'] = 'pp_define'
                c['refs'] = [x for x in ids if x != head[1]]
                c['macro'] = head[1]
            else:
                c['cat'] = 'pp_other'; c['refs'] = []
            return c
        if not terminated:
            c['cat'] = 'ambig_unterminated'; return c
        if not ids:
            c['cat'] = 'ambig_noid'; c['refs'] = []; return c
        first = ids[0]
        brace = clean.find('{', start, stop)
        head_hi = brace if brace >= 0 else stop
        head_ids = self.idents(start, head_hi)
        is_func = brace >= 0 and '=' not in clean[start:head_hi] \
            and '(' in clean[start:head_hi] \
            and first not in ('struct','union','enum','typedef')
        if is_func:
            paren = clean.find('(', start, head_hi)
            cand = [x for x in self.idents(start, paren) if x not in TYPE_WORDS]
            if not cand:
                c['cat'] = 'ambig_func_noname'; return c
            name = cand[-1]
            root = 'constructor' in head_ids or 'SA_WEAK' in head_ids \
                or 'SA_CORE_LINK' in head_ids or 'static' not in head_ids
            c.update(names=[name], droppable=not root, root=root,
                     cat='func_root' if root else 'func_static')
            if root:
                c['root_why'] = ('constructor' if 'constructor' in head_ids else
                                 'SA_WEAK' if 'SA_WEAK' in head_ids else
                                 'SA_CORE_LINK' if 'SA_CORE_LINK' in head_ids else 'nonstatic')
            return c
        if first in ('typedef','struct','union','enum','extern'):
            c['cat'] = 'type_extern_root'; return c
        # static within first three identifiers (OCaml first3 k=1)
        def first3(k, xs):
            if not xs: return False
            return xs[0] == 'static' or (k < 3 and first3(k+1, xs[1:]))
        if first3(1, ids):
            parts = self.split_top(start, stop)
            names = [x for x in (self.declarator_name(a, b) for a, b in parts) if x]
            if not names:
                c['cat'] = 'ambig_static_noname'; return c
            c.update(names=names, droppable=True, root=False, cat='static_decl')
            return c
        c['cat'] = 'ambig_nonstatic_decl'
        return c

    def apply_paste(self):
        if not self.paste: self.fallback = False; return
        all_names = [nm for c in self.chunks for nm in c['names']]
        any_fb = False; results = []
        for c in self.chunks:
            first = self.skip_ws(c['start'], c['stop'])
            if first < c['stop'] and self.clean[first] == '#':
                results.append((c, [], [])); continue
            extra, inv_names = [], []
            r0 = self.read_ident(first, c['stop'])
            first_name = r0[0] if r0 else None
            for mname, params, templates, droppable_def in self.paste:
                k = c['start']
                while k < c['stop']:
                    if self.clean[k].isalpha() or self.clean[k] == '_':
                        name, j = self.read_ident(k, c['stop']); k = j
                        if name != mname: continue
                        paren = self.skip_ws(j, c['stop'])
                        if paren >= c['stop'] or self.clean[paren] != '(': continue
                        depth, close, t = 0, -1, paren
                        while close < 0 and t < c['stop']:
                            if self.clean[t] == '(': depth += 1
                            elif self.clean[t] == ')':
                                depth -= 1
                                if depth == 0: close = t
                            t += 1
                        if close < 0: continue
                        args = [] if close == paren + 1 else self.split_top(paren+1, close)
                        if len(args) != len(params):
                            any_fb = True; extra += all_names; continue
                        arg_ids = [self.single_ident(a, b) for a, b in args]
                        syn, syn_ok = [], True
                        for parts in templates:
                            buf, ok = '', True
                            for part in parts:
                                if part in params:
                                    v = arg_ids[params.index(part)]
                                    if v is None: ok = False
                                    else: buf += v
                                else: buf += part
                            if ok: syn.append(buf)
                            else:
                                syn_ok = False; any_fb = True; extra += all_names
                        extra += syn
                        if droppable_def and syn_ok and first_name == mname \
                           and self.skip_ws(close+1, c['stop']) >= c['stop']:
                            inv_names = syn
                    else: k += 1
            results.append((c, extra, inv_names))
        self.fallback = any_fb
        for c, extra, inv in results:
            if extra: c['refs'] = extra + c['refs']
            c['paste_refs'] = len(extra)
            if inv and not any_fb:
                c.update(names=inv, droppable=True, root=False, cat='macro_invocation')

    def closure(self):
        by_name = defaultdict(list)
        for idx, c in enumerate(self.chunks):
            for nm in c['names']: by_name[nm].append(idx)
        self.by_name = by_name
        reach = [False] * len(self.chunks); work = []
        for idx, c in enumerate(self.chunks):
            if c['root']: reach[idx] = True; work.append(idx)
        edges = 0; dangling = 0
        while work:
            idx = work.pop()
            for ref in self.chunks[idx]['refs']:
                if ref in by_name:
                    edges += 1
                    for t in by_name[ref]:
                        if not reach[t]: reach[t] = True; work.append(t)
        # all-chunk edge count (not just reachable walk)
        all_edges = sum(1 for c in self.chunks for r in c['refs'] if r in by_name)
        uniq_edges = len({(i, r) for i, c in enumerate(self.chunks)
                          for r in c['refs'] if r in by_name})
        self.reach, self.edges, self.uniq_edges = reach, all_edges, uniq_edges

    def report(self, name):
        cats = Counter(); cat_bytes = Counter()
        for c in self.chunks:
            cats[c['cat']] += 1; cat_bytes[c['cat']] += blen(self.text[c['start']:c['stop']])
        dropped = [c for i, c in enumerate(self.chunks)
                   if c['droppable'] and not self.reach[i]]
        kept_drop = [c for i, c in enumerate(self.chunks)
                     if c['droppable'] and self.reach[i]]
        ambig = [c for c in self.chunks if c['cat'].startswith('ambig')]
        named = [c for c in self.chunks if c['names']]
        dup_names = {k: len(v) for k, v in self.by_name.items() if len(v) > 1}
        return dict(
            shape=name, bytes=blen(self.text), chunks=len(self.chunks),
            cats=dict(cats), cat_bytes=dict(cat_bytes),
            named_chunks=len(named), defined_names=len(self.by_name),
            dup_defined_names=len(dup_names),
            droppable_chunks=sum(1 for c in self.chunks if c['droppable']),
            droppable_bytes=sum(blen(self.text[c['start']:c['stop']]) for c in self.chunks if c['droppable']),
            dropped_chunks=len(dropped),
            dropped_bytes=sum(blen(self.text[c['start']:c['stop']]) for c in dropped),
            kept_droppable_chunks=len(kept_drop),
            kept_droppable_bytes=sum(blen(self.text[c['start']:c['stop']]) for c in kept_drop),
            ambig_chunks=len(ambig),
            ambig_bytes=sum(blen(self.text[c['start']:c['stop']]) for c in ambig),
            root_chunks=sum(1 for c in self.chunks if c['root']),
            root_bytes=sum(blen(self.text[c['start']:c['stop']]) for c in self.chunks if c['root']),
            refs_total=sum(len(c['refs']) for c in self.chunks),
            edges=self.edges, uniq_edges=self.uniq_edges,
            paste_macros=len(self.paste),
            paste_droppable_macros=sum(1 for p in self.paste if p[3]),
            paste_fallback=getattr(self, 'fallback', False),
            predicted_shrink_bytes=blen(self.text) - sum(blen(self.text[c['start']:c['stop']]) for c in dropped),
        )

def main():
    if sys.argv[1] == '--corpus':
        root = sys.argv[2]; agg = Counter(); catb = Counter(); cats = Counter()
        files = exact = 0; delta_hist = Counter(); ambig_ex = {}
        rootwhy=Counter(); ppk=Counter(); tek=Counter(); sdk=Counter(); amb_ex=Counter(); dup_ex=Counter(); sens=Counter()
        for d in sorted(os.listdir(root)):
            esc = os.path.join(root, d, 'prog.escape.c')
            shr = os.path.join(root, d, 'prog.shrink_only.c')
            if not os.path.exists(esc): continue
            text = open(esc, encoding='utf-8', errors='surrogateescape').read()
            s = Shrink(text); r = s.report(d); files += 1
            for k in ('bytes','chunks','named_chunks','defined_names','dup_defined_names',
                      'droppable_chunks','droppable_bytes','dropped_chunks','dropped_bytes',
                      'kept_droppable_chunks','kept_droppable_bytes','ambig_chunks',
                      'ambig_bytes','root_chunks','root_bytes','refs_total','edges',
                      'uniq_edges','predicted_shrink_bytes'):
                agg[k] += r[k]
            cats.update(r['cats']); catb.update(r['cat_bytes'])
            agg['paste_fallback_files'] += 1 if r['paste_fallback'] else 0
            agg['paste_macro_defs'] += r['paste_macros']
            if os.path.exists(shr):
                actual = os.path.getsize(shr)
                agg['actual_shrink_bytes'] += actual
                delta = r['predicted_shrink_bytes'] - actual
                delta_hist[delta] += 1
                if delta == 0: exact += 1
            for c in s.chunks:
                txt=text[c['start']:c['stop']]
                if c['cat']=='func_root': rootwhy[c.get('root_why')]+=1
                if c['cat']=='pp_other':
                    w=txt.strip().lstrip('#').strip()
                    ppk[w.split('(')[0].split()[0] if w else '(empty)']+=1
                if c['cat']=='type_extern_root': tek[s.idents(c['start'],c['stop'])[0]]+=1
                if c['cat']=='static_decl':
                    cl=s.clean[c['start']:c['stop']]
                    sdk['fnptr' if '(*' in cl else 'array' if '[' in cl.split('=')[0] else 'proto' if '(' in cl and '{' not in cl else 'global']+=1
                if c['cat']=='ambig_nonstatic_decl': amb_ex[' '.join(txt.split())[:80]]+=1
                if c['cat'].startswith('ambig') and c['cat'] not in ambig_ex:
                    ambig_ex[c['cat']] = ' '.join(
                        text[c['start']:c['stop']].split())[:160]
            for k2,v2 in s.by_name.items():
                if len(v2)>1: dup_ex['+'.join(sorted(s.chunks[i]['cat'] for i in v2))]+=1
            def closure(excl):
                reach=[c['root'] for c in s.chunks]; work=[i for i,c in enumerate(s.chunks) if c['root']]
                while work:
                    i=work.pop()
                    if s.chunks[i]['cat'] in excl: continue
                    for r in s.chunks[i]['refs']:
                        for tg in s.by_name.get(r,[]):
                            if not reach[tg]: reach[tg]=True; work.append(tg)
                return sum(blen(text[c['start']:c['stop']]) for i,c in enumerate(s.chunks) if c['droppable'] and not reach[i])
            base=sum(blen(text[c['start']:c['stop']]) for i,c in enumerate(s.chunks) if c['droppable'] and not s.reach[i])
            sens['no_pp_define_refs']+=closure({'pp_define'})-base
            sens['no_type_ambig_refs']+=closure({'type_extern_root','ambig_nonstatic_decl','ambig_unterminated'})-base
        print(json.dumps(dict(files=files, exact_predicted=exact, root_why=dict(rootwhy),
                               pp_other_kinds=dict(ppk), type_extern_kinds=dict(tek),
                               static_decl_kinds=dict(sdk), ambig_nonstatic_forms=dict(amb_ex),
                               dup_name_combos=dict(dup_ex), sensitivity=dict(sens),
                               delta_hist=dict(delta_hist), cats=dict(cats),
                               cat_bytes=dict(catb), ambig_examples=ambig_ex,
                               **agg), ensure_ascii=False, sort_keys=True))
    else:
        text = open(sys.argv[1], encoding='utf-8', errors='surrogateescape').read()
        s = Shrink(text); r = s.report(os.path.basename(sys.argv[1]))
        if len(sys.argv) > 2:
            r['actual_shrink_bytes'] = os.path.getsize(sys.argv[2])
            r['delta'] = r['predicted_shrink_bytes'] - r['actual_shrink_bytes']
        r['ambig_examples'] = {}
        for c in s.chunks:
            if c['cat'].startswith('ambig') and c['cat'] not in r['ambig_examples']:
                r['ambig_examples'][c['cat']] = ' '.join(
                    text[c['start']:c['stop']].split())[:160]
        print(json.dumps(r, ensure_ascii=False, sort_keys=True))

if __name__ == '__main__':
    main()
