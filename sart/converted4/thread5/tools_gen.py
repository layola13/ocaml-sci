import re, pathlib
SRC = pathlib.Path.home()/"workspace/bear-ocaml/sart-wt/lib/emit_asm.ml"
OUT = pathlib.Path(__file__).parent/"src/emit_asm_to.rt"
lines = SRC.read_text().splitlines(True)
seg = ''.join(lines[145493:146801])
tmpls = [m.group(1) for m in re.finditer(r'\{\|(.*?)\|\}', seg, re.S)]
assert len(tmpls) == 9, len(tmpls)
# word-copy helper e-lines 145731..145795 (1-based approx): extract e "..."; in that span
wc = []
for ln in lines[145720:145791]:
    m = re.match(r'\s*e "((?:[^"\\]|\\.)*)";?\s*$', ln.rstrip('\n'))
    if m: wc.append(m.group(1))
assert wc and wc[0] == '.Lsa_word_copy_fwd:' and wc[-1] == '    ret', wc[:3]
def raw(name, body):
    assert '"#' not in body
    return f'pub const {name}: &str = r#"{body}"#;\n'
tpl = ''.join([
    raw('TAIL_DSO_HANDLE', tmpls[3]), raw('TAIL_DATA_HEAD', tmpls[4]),
    raw('TAIL_DATA_BODY', tmpls[5]), raw('TAIL_BSS_HEAD', tmpls[6]),
    raw('TAIL_BSS_BODY', tmpls[7]), raw('TAIL_BSS_TAIL', tmpls[8])])
wc_rs = '\n'.join(f'    e(out, "{s}");' for s in wc)
code = r'''// sart round4 thread5/8: emit_asm_to entry / analysis passes / tail.
// Source (read-only): sart-wt/lib/emit_asm.ml emit_asm_to 145494-146743
// + wrappers emit_asm 146744-146794 / emit_asm_structured 146795-146801,
// plus entry helpers sanitize 72-89, heap_bytes_of_env 97-111,
// is_crate_mangled/fn_label_in/fn_label/valid_crate_namespace 136-168,
// escape_ascii 214-225, alloc_st_mode type 1748-1752, and Dce mode
// spelling lib/dce.ml 34-42. Real syntax ADT reused (round3 thread3
// syntax.rt/sa_types.rt copied verbatim into src/).
// Env (SA_*) reads become EnvOpts fields passed by caller (round3
// EmitOpts precedent); error strings and option semantics verbatim.
// Immutable by default; let mut only where OCaml had ref/Hashtbl/
// while counters. NOT converted here (see RESULT.md): emit_builtins
// call + alloc/clear-outline + runtime alias helper bodies
// 145796-146087, emit_function loop body + regalloc post-pass
// 146262-146311, Dce.analyze / Inline_asm.prepare /
// Constprop_asm.enabled / Sa_regalloc.enabled / compute_out_cov
// (external modules), structured sink flush (Obj_parse).
use std::collections::HashMap;
use crate::sa_types::*;
use crate::syntax::*;

#[derive(Clone, Copy, PartialEq, Eq)]
pub enum LinkMode { Static, Dynamic }
#[derive(Clone, Copy, PartialEq, Eq)]
pub enum EmitMode { Whole, Object, Runtime }
#[derive(Clone, Copy, PartialEq, Eq)]
pub enum DceMode { Off, Std, Full }
#[derive(Clone, Copy, PartialEq, Eq)]
pub enum AllocStMode { Off, Loop, Hot, All }

pub fn dce_mode_name(m: DceMode) -> &'static str {
    match m { DceMode::Off => "off", DceMode::Std => "std", DceMode::Full => "full" }
}
pub fn dce_mode_of_string(s: &str) -> Option<DceMode> {
    match s {
        "off" | "no" | "0" | "none" => Some(DceMode::Off),
        "std" => Some(DceMode::Std),
        "full" | "1" | "all" => Some(DceMode::Full),
        _ => None,
    }
}
pub fn emit_mode_name(m: EmitMode) -> &'static str {
    match m { EmitMode::Whole => "whole", EmitMode::Object => "object", EmitMode::Runtime => "runtime" }
}

// sanitize (72-89)
pub fn sanitize(s: &str) -> String {
    let b = s.as_bytes();
    let mut clean = true;
    let mut i: usize = 0;
    while i < b.len() {
        let c = b[i];
        if !((c >= 65 && c <= 90) || (c >= 97 && c <= 122)
             || (c >= 48 && c <= 57) || c == 95 || c == 46) { clean = false; }
        i += 1;
    }
    if clean { return String::from(s); }
    let mut out = String::new();
    let mut j: usize = 0;
    while j < b.len() {
        let c = b[j];
        if (c >= 65 && c <= 90) || (c >= 97 && c <= 122)
            || (c >= 48 && c <= 57) || c == 95 || c == 46 {
            out.push(c as char);
        } else { out.push('_'); }
        j += 1;
    }
    out
}
// heap_bytes_of_env (97-111): SA_HEAP_MB value passed in.
pub fn heap_bytes(sa_heap_mb: &Option<String>) -> Result<i64, String> {
    match sa_heap_mb {
        None => Ok(268435456),
        Some(v) => {
            if v == "" { return Ok(268435456); }
            match parse_i64(v) {
                Some(mb) if mb >= 4 && mb <= 8192 => Ok(mb * 1048576),
                _ => Err(format!("SA_HEAP_MB must be an integer in 4..8192, got {}", v)),
            }
        }
    }
}
pub fn parse_i64(s: &str) -> Option<i64> {
    // OCaml int_of_string_opt: optional sign, digits (also 0x/0o/0b and
    // underscores in OCaml; only decimal/sign modelled here).
    let b = s.as_bytes();
    if b.len() == 0 { return None; }
    let mut i: usize = 0;
    let mut neg = false;
    if b[0] == 45 { neg = true; i = 1; } else if b[0] == 43 { i = 1; }
    if i >= b.len() { return None; }
    let mut acc: i64 = 0;
    while i < b.len() {
        if b[i] < 48 || b[i] > 57 { return None; }
        acc = acc * 10 + (b[i] - 48) as i64;
        i += 1;
    }
    if neg { Some(-acc) } else { Some(acc) }
}
// is_crate_mangled / fn_label_in / fn_label (136-150)
pub fn is_crate_mangled(ns: &Option<String>, fsig: &FuncSig) -> bool {
    match ns {
        Some(_) => fsig.fkind == FuncKind::Normal && fsig.fname != "main",
        None => false,
    }
}
pub fn fn_label_in(ns: &Option<String>, fsig: &FuncSig) -> String {
    if fsig.fkind == FuncKind::Test_func {
        format!("_sa_test_{}", fsig.fid)
    } else {
        match ns {
            Some(n) if is_crate_mangled(ns, fsig) =>
                format!("sa_f_{}{}_{}", n.len(), n, sanitize(&fsig.fname)),
            _ => format!("sa_f_{}", sanitize(&fsig.fname)),
        }
    }
}
pub fn fn_label(fsig: &FuncSig) -> String { fn_label_in(&None, fsig) }
// valid_crate_namespace (152-160)
pub fn valid_crate_namespace(ns: &str) -> bool {
    let b = ns.as_bytes();
    if b.len() == 0 { return false; }
    let c = b[0];
    if !((c >= 65 && c <= 90) || (c >= 97 && c <= 122) || c == 95) { return false; }
    let mut i: usize = 0;
    while i < b.len() {
        let c = b[i];
        if !((c >= 65 && c <= 90) || (c >= 97 && c <= 122)
             || (c >= 48 && c <= 57) || c == 95) { return false; }
        i += 1;
    }
    true
}
// escape_ascii (214-225): octal escapes spelled manually.
pub fn escape_ascii(s: &str) -> String {
    let b = s.as_bytes();
    let mut out = String::new();
    let mut i: usize = 0;
    while i < b.len() {
        let c = b[i];
        if c == 34 { out.push_str("\\\""); }
        else if c == 92 { out.push_str("\\\\"); }
        else if c >= 32 && c <= 126 { out.push(c as char); }
        else {
            out.push('\\');
            out.push((48 + c / 64) as char);
            out.push((48 + (c / 8) % 8) as char);
            out.push((48 + c % 8) as char);
        }
        i += 1;
    }
    out
}

// ---- entry: env snapshot + option resolution (145494-145687) ----
#[derive(Clone, Drop)]
pub struct EnvOpts {
    pub sa_dce: Option<String>, pub sa_dce_stats: Option<String>,
    pub sa_no_inline: Option<String>, pub sa_profile: Option<String>,
    pub sa_no_alloc_inline: Option<String>,
    pub sa_alloc_outline: Option<String>, pub sa_clear_outline: Option<String>,
    pub sa_no_flush_elide: Option<String>, pub sa_no_modify_inline: Option<String>,
    pub sa_tick_dec_mem: Option<String>, pub sa_word_copy: Option<String>,
    pub sa_exn_check: Option<String>, pub sa_bool_tag: Option<String>,
    pub sa_no_alloc_st_inline: Option<String>, pub sa_alloc_st_inline: Option<String>,
    pub sa_alloc_st_census: Option<String>, pub sa_heap_mb: Option<String>,
    pub sa_const_comdat: Option<String>, pub sa_regalloc: Option<String>,
    pub sa_comdat_helpers: Option<String>, pub sa_no_comdat_helpers: Option<String>,
    pub sa_comdat_all_sla: Option<String>, pub sa_function_sections: Option<String>,
    pub sa_ret_void: Option<String>,
    // Constprop_asm.enabled () / Sa_regalloc.enabled () results.
    pub constprop_enabled: bool, pub regalloc_enabled: bool,
}
pub fn env_default() -> EnvOpts {
    EnvOpts { sa_dce: None, sa_dce_stats: None, sa_no_inline: None,
        sa_profile: None, sa_no_alloc_inline: None, sa_alloc_outline: None,
        sa_clear_outline: None, sa_no_flush_elide: None,
        sa_no_modify_inline: None, sa_tick_dec_mem: None, sa_word_copy: None,
        sa_exn_check: None, sa_bool_tag: None, sa_no_alloc_st_inline: None,
        sa_alloc_st_inline: None, sa_alloc_st_census: None, sa_heap_mb: None,
        sa_const_comdat: None, sa_regalloc: None, sa_comdat_helpers: None,
        sa_no_comdat_helpers: None, sa_comdat_all_sla: None,
        sa_function_sections: None, sa_ret_void: None,
        constprop_enabled: false, regalloc_enabled: false }
}
#[derive(Clone, Copy, PartialEq, Eq)]
pub struct ResolvedOpts {
    pub dce_mode: DceMode, pub inline_on: bool, pub prof: bool,
    pub constprop: bool, pub regalloc: bool, pub alloc_inline: bool,
    pub alloc_outline: i64, pub clear_outline: i64, pub flush_elide: bool,
    pub modify_inline: bool, pub tick_dec_mem: bool, pub word_copy: bool,
    pub exn_check: bool, pub bool_tag: bool, pub alloc_st_mode: AllocStMode,
    pub alloc_st_census_on: bool, pub dynamic: bool,
}
fn opt_eq(v: &Option<String>, s: &str) -> bool {
    match v { Some(x) => x == s, None => false }
}
fn opt_none_or(v: &Option<String>, s: &str) -> bool {
    match v { None => true, Some(x) => x == s }
}
fn outline_tier(v: &Option<String>) -> i64 {
    match v {
        Some(x) if x == "1" || x == "all" => 1,
        Some(x) if x == "hot" => 2,
        Some(x) if x == "loop" => 3,
        _ => 0,
    }
}
// Error order matches source: SA_DCE, structured-runtime, object+dynamic,
// crate namespace. Dce.analyze/Inline_asm.prepare stay external; the
// caller runs them when mode==Whole / inline_on (145516-145535).
pub fn resolve_opts(link: LinkMode, mode: EmitMode,
                    crate_namespace: &Option<String>,
                    dce: &Option<DceMode>, structured: bool,
                    env: &EnvOpts) -> Result<ResolvedOpts, String> {
    let dce_mode = match dce {
        Some(d) => *d,
        None => match &env.sa_dce {
            Some(v) => match dce_mode_of_string(v) {
                Some(d) => d,
                None => return Err(format!(
                    "SA_DCE expects std|full|no|off (got '{}')", v)),
            },
            None => if mode == EmitMode::Whole { DceMode::Full } else { DceMode::Off },
        },
    };
    if structured && mode == EmitMode::Runtime {
        return Err(String::from("runtime mode .globl rewrite"));
    }
    if mode == EmitMode::Object && link == LinkMode::Dynamic {
        return Err(String::from(
            "--object is static-only (link unit objects with one runtime object)"));
    }
    match crate_namespace {
        Some(ns) => {
            if mode != EmitMode::Object {
                return Err(String::from(
                    "--crate mangling is --object-only (whole/runtime symbols are the program ABI)"));
            }
            if !valid_crate_namespace(ns) {
                return Err(format!(
                    "invalid crate namespace '{}' (expected [A-Za-z_][A-Za-z0-9_]*)", ns));
            }
        }
        None => {}
    }
    let alloc_st_mode = match &env.sa_no_alloc_st_inline {
        Some(v) if v != "0" => AllocStMode::Off,
        _ => match &env.sa_alloc_st_inline {
            Some(x) if x == "all" || x == "1" => AllocStMode::All,
            Some(x) if x == "loop" => AllocStMode::Loop,
            Some(x) if x == "off" || x == "0" => AllocStMode::Off,
            _ => AllocStMode::Hot,
        },
    };
    Ok(ResolvedOpts {
        dce_mode: dce_mode,
        inline_on: opt_none_or(&env.sa_no_inline, "0"),
        prof: match &env.sa_profile { None => false, Some(x) => x != "" },
        constprop: env.constprop_enabled, regalloc: env.regalloc_enabled,
        alloc_inline: opt_none_or(&env.sa_no_alloc_inline, "0"),
        alloc_outline: outline_tier(&env.sa_alloc_outline),
        clear_outline: outline_tier(&env.sa_clear_outline),
        flush_elide: opt_none_or(&env.sa_no_flush_elide, "0"),
        modify_inline: opt_none_or(&env.sa_no_modify_inline, "0"),
        tick_dec_mem: !opt_eq(&env.sa_tick_dec_mem, "0"),
        word_copy: !opt_eq(&env.sa_word_copy, "0"),
        exn_check: !opt_eq(&env.sa_exn_check, "0"),
        bool_tag: !opt_eq(&env.sa_bool_tag, "0"),
        alloc_st_mode: alloc_st_mode,
        alloc_st_census_on: match &env.sa_alloc_st_census {
            Some(x) => x != "" && x != "0", None => false },
        dynamic: link == LinkMode::Dynamic,
    })
}
// SA_DCE_STATS line (145518-145527); None when not requested.
pub fn dce_stats_line(env: &EnvOpts, dce_mode: DceMode, mode: EmitMode,
                      live: i64, dead: i64, dead_insts: i64,
                      dead_consts: i64) -> Option<String> {
    match &env.sa_dce_stats {
        Some(v) if v != "" && v != "0" => Some(format!(
            "[dce] mode={} emit_mode={} live_funcs={} dead_funcs={} dead_insts={} dead_consts={}\n",
            dce_mode_name(dce_mode), emit_mode_name(mode),
            live, dead, dead_insts, dead_consts)),
        _ => None,
    }
}

fn e(out: &mut String, s: &str) { out.push_str(s); out.push('\n'); }

// ---- header (145688-145695) ----
pub fn emit_header(out: &mut String, mode: EmitMode,
                   env: &EnvOpts) -> Result<(), String> {
    e(out, "# generated by ocaml-sci (sa build-asm) -- do not edit");
    e(out, "    .intel_syntax noprefix");
    if mode != EmitMode::Object {
        let hb = heap_bytes(&env.sa_heap_mb)?;
        e(out, &format!("    .equ SA_HEAP_BYTES, {}", hb));
    }
    e(out, "    .text");
    Ok(())
}

// ---- word-copy prescan + helpers (145696-145795) ----
// run/any dataflow verbatim: >=12 interleaved Load/Store word pairs.
fn wc_run(m: &Module, j: i64, n: i64, src: &str, dst: &str,
          step: i64, delta: i64) -> i64 {
    let na = m.insts.len() as i64;
    if j + 1 >= na { return n; }
    match (&m.insts[j as usize].body, &m.insts[(j + 1) as usize].body) {
        (Body::Load { dst: t, base: s2, offset: o, ty: PrimType::I64,
                      is_take: false },
         Body::Store { base: d2, offset: o2, value: Value::Reg(t2),
                       ty: Some(PrimType::I64), .. })
            if t == t2 && (n == 0 || (s2 == src && d2 == dst
                               && o2 - o == delta)) => {
            if n == 0 {
                wc_run(m, j + 2, 1, s2, d2, 0, o2 - o)
            } else if n == 1 {
                let po = match &m.insts[(j - 2) as usize].body {
                    Body::Load { offset: po, .. } => *po, _ => *o };
                let st = o - po;
                if st == 8 || st == -8 { wc_run(m, j + 2, 2, src, dst, st, delta) }
                else { n }
            } else {
                let po = match &m.insts[(j - 2) as usize].body {
                    Body::Load { offset: po, .. } => *po, _ => *o };
                if o - po == step { wc_run(m, j + 2, n + 1, src, dst, step, delta) }
                else { n }
            }
        }
        _ => n,
    }
}
pub fn word_copy_needed(m: &Module) -> bool {
    let na = m.insts.len() as i64;
    let mut j: i64 = 0;
    while j < na {
        if wc_run(m, j, 0, "", "", 0, 0) >= 12 { return true; }
        j += 1;
    }
    false
}
pub fn emit_word_copy_helpers(out: &mut String) {
__WC__
}

// ---- object duplicate-symbol check (146088-146111) ----
pub fn check_object_symbols(m: &Module,
                            ns: &Option<String>) -> Result<(), String> {
    let mut seen: HashMap<String, bool> = HashMap::new();
    let mut i: usize = 0;
    while i < m.sigs.len() {
        let fsig = &m.sigs[i];
        if has_body(fsig) && fsig.fkind != FuncKind::Test_func {
            let mut labels: Vec<String> = vec![fn_label_in(ns, fsig)];
            if !is_crate_mangled(ns, fsig) { labels.push(sanitize(&fsig.fname)); }
            let mut k: usize = 0;
            while k < labels.len() {
                if seen.contains_key(&labels[k]) {
                    return Err(format!(
                        "--object: symbol {} defined twice (symbol/alias collision)",
                        labels[k]));
                }
                seen.insert(labels[k].clone(), true);
                k += 1;
            }
        }
        i += 1;
    }
    Ok(())
}

// ---- pure_callees dataflow (146112-146201) ----
// Reverse fixpoint: impure seeds = non-candidate sigs, candidates with
// call_indirect/native, or calls resolving to non-candidate sigs;
// impurity propagates to callers. Runtime mode: empty set.
pub fn pure_callees(m: &Module, mode: EmitMode) -> HashMap<String, bool> {
    let mut pure: HashMap<String, bool> = HashMap::new();
    if mode == EmitMode::Runtime { return pure; }
    let mut impure: HashMap<String, bool> = HashMap::new();
    let mut callers: HashMap<String, Vec<String>> = HashMap::new();
    let mut i: usize = 0;
    while i < m.sigs.len() {
        let fsig = &m.sigs[i];
        let candidate = has_body(fsig)
            && (fsig.fkind == FuncKind::Normal || fsig.fkind == FuncKind::Exported);
        if !candidate {
            impure.insert(fsig.fname.clone(), true);
        } else {
            let (lo, hi) = func_range(m, fsig);
            let mut j = lo;
            while j < hi {
                match &m.insts[j as usize].body {
                    Body::Call_indirect { .. } | Body::Native(_) => {
                        impure.insert(fsig.fname.clone(), true);
                    }
                    Body::Call { func, .. } => {
                        match find_sig(m, func) {
                            Some(cs) if has_body(&cs)
                                && (cs.fkind == FuncKind::Normal
                                    || cs.fkind == FuncKind::Exported) => {
                                match callers.get_mut(func) {
                                    Some(prev) => { prev.push(fsig.fname.clone()); }
                                    None => {
                                        callers.insert(func.clone(),
                                                       vec![fsig.fname.clone()]);
                                    }
                                }
                            }
                            _ => { impure.insert(fsig.fname.clone(), true); }
                        }
                    }
                    _ => {}
                }
                j += 1;
            }
        }
        i += 1;
    }
    let mut queue: Vec<String> = Vec::new();
    for (n, _) in impure.iter() { queue.push(n.clone()); }
    while queue.len() > 0 {
        let n = queue.pop().unwrap();
        match callers.get(&n) {
            None => {}
            Some(cs) => {
                let mut k: usize = 0;
                while k < cs.len() {
                    if !impure.contains_key(&cs[k]) {
                        impure.insert(cs[k].clone(), true);
                        queue.push(cs[k].clone());
                    }
                    k += 1;
                }
            }
        }
    }
    let mut i2: usize = 0;
    while i2 < m.sigs.len() {
        let fsig = &m.sigs[i2];
        let candidate = has_body(fsig)
            && (fsig.fkind == FuncKind::Normal || fsig.fkind == FuncKind::Exported);
        if candidate && !impure.contains_key(&fsig.fname) {
            pure.insert(fsig.fname.clone(), true);
        }
        i2 += 1;
    }
    pure
}

// ---- const_alias gate + build (146129-146147); Digest = MD5 ----
pub fn const_alias_gate(mode: EmitMode, env: &EnvOpts) -> bool {
    mode == EmitMode::Object && !opt_eq(&env.sa_const_comdat, "0")
        && (opt_eq(&env.sa_regalloc, "1") || opt_eq(&env.sa_const_comdat, "1"))
}
pub fn build_const_alias(m: &Module, gate: bool) -> HashMap<String, String> {
    let mut alias: HashMap<String, String> = HashMap::new();
    if !gate { return alias; }
    let mut i: usize = 0;
    while i < m.consts.len() {
        let c = &m.consts[i];
        if c.ckind != ConstKind::VTable {
            let mut key: Vec<u8> = Vec::new();
            let cb = c.cbytes.as_bytes();
            let mut k: usize = 0;
            while k < cb.len() { key.push(cb[k]); k += 1; }
            key.push(0);
            let suffix = match c.crepeat_count {
                Some(n) => format!("r{}:{}", n,
                    match c.crepeat_byte { Some(b) => b, None => 0 }),
                None => String::from("-"),
            };
            let sb = suffix.as_bytes();
            let mut k2: usize = 0;
            while k2 < sb.len() { key.push(sb[k2]); k2 += 1; }
            alias.insert(c.cname.clone(),
                         format!("sa_k_{}", md5_hex_bytes(&key)));
        }
        i += 1;
    }
    alias
}
// MD5 (OCaml Digest) over bytes, u64-masked arithmetic.
pub fn md5_hex(s: &str) -> String {
    let b = s.as_bytes();
    let mut v: Vec<u8> = Vec::new();
    let mut i: usize = 0;
    while i < b.len() { v.push(b[i]); i += 1; }
    md5_hex_bytes(&v)
}
fn md5_k(i: usize) -> u64 {
    let t: [u64; 64] = [
        0xd76aa478,0xe8c7b756,0x242070db,0xc1bdceee,0xf57c0faf,0x4787c62a,0xa8304613,0xfd469501,
        0x698098d8,0x8b44f7af,0xffff5bb1,0x895cd7be,0x6b901122,0xfd987193,0xa679438e,0x49b40821,
        0xf61e2562,0xc040b340,0x265e5a51,0xe9b6c7aa,0xd62f105d,0x02441453,0xd8a1e681,0xe7d3fbc8,
        0x21e1cde6,0xc33707d6,0xf4d50d87,0x455a14ed,0xa9e3e905,0xfcefa3f8,0x676f02d9,0x8d2a4c8a,
        0xfffa3942,0x8771f681,0x6d9d6122,0xfde5380c,0xa4beea44,0x4bdecfa9,0xf6bb4b60,0xbebfbc70,
        0x289b7ec6,0xeaa127fa,0xd4ef3085,0x04881d05,0xd9d4d039,0xe6db99e5,0x1fa27cf8,0xc4ac5665,
        0xf4292244,0x432aff97,0xab9423a7,0xfc93a039,0x655b59c3,0x8f0ccc92,0xffeff47d,0x85845dd1,
        0x6fa87e4f,0xfe2ce6e0,0xa3014314,0x4e0811a1,0xf7537e82,0xbd3af235,0x2ad7d2bb,0xeb86d391];
    t[i]
}
fn md5_s(i: usize) -> u64 {
    let t: [u64; 64] = [
        7,12,17,22,7,12,17,22,7,12,17,22,7,12,17,22,
        5,9,14,20,5,9,14,20,5,9,14,20,5,9,14,20,
        4,11,16,23,4,11,16,23,4,11,16,23,4,11,16,23,
        6,10,15,21,6,10,15,21,6,10,15,21,6,10,15,21];
    t[i]
}
pub fn md5_hex_bytes(input: &Vec<u8>) -> String {
    let mask: u64 = 4294967295;
    let mut msg: Vec<u8> = Vec::new();
    let mut i: usize = 0;
    while i < input.len() { msg.push(input[i]); i += 1; }
    let bitlen = (input.len() as u64) * 8;
    msg.push(128);
    while msg.len() % 64 != 56 { msg.push(0); }
    let mut k: usize = 0;
    while k < 8 { msg.push(((bitlen >> (8 * k)) & 255) as u8); k += 1; }
    let mut a0: u64 = 0x67452301;
    let mut b0: u64 = 0xefcdab89;
    let mut c0: u64 = 0x98badcfe;
    let mut d0: u64 = 0x10325476;
    let mut chunk: usize = 0;
    while chunk < msg.len() {
        let mut w: Vec<u64> = Vec::new();
        let mut t: usize = 0;
        while t < 16 {
            let o = chunk + t * 4;
            w.push((msg[o] as u64) | ((msg[o + 1] as u64) << 8)
                   | ((msg[o + 2] as u64) << 16) | ((msg[o + 3] as u64) << 24));
            t += 1;
        }
        let mut a = a0; let mut b = b0; let mut c = c0; let mut d = d0;
        let mut i2: usize = 0;
        while i2 < 64 {
            let mut f: u64 = 0;
            let mut g: usize = 0;
            if i2 < 16 { f = (b & c) | (((!b) & mask) & d); g = i2; }
            else if i2 < 32 { f = (d & b) | (((!d) & mask) & c); g = (5 * i2 + 1) % 16; }
            else if i2 < 48 { f = b ^ c ^ d; g = (3 * i2 + 5) % 16; }
            else { f = c ^ (b | (((!d) & mask))); g = (7 * i2) % 16; }
            let sum = (a + f + md5_k(i2) + w[g]) & mask;
            let s = md5_s(i2);
            let rot = ((sum << s) | (sum >> (32 - s))) & mask;
            let nb = (b + rot) & mask;
            a = d; d = c; c = b; b = nb;
            i2 += 1;
        }
        a0 = (a0 + a) & mask; b0 = (b0 + b) & mask;
        c0 = (c0 + c) & mask; d0 = (d0 + d) & mask;
        chunk += 64;
    }
    let hexd = "0123456789abcdef".as_bytes();
    let mut out = String::new();
    let words: [u64; 4] = [a0, b0, c0, d0];
    let mut wi: usize = 0;
    while wi < 4 {
        let mut bi: usize = 0;
        while bi < 4 {
            let byte = (words[wi] >> (8 * bi)) & 255;
            out.push(hexd[(byte / 16) as usize] as char);
            out.push(hexd[(byte % 16) as usize] as char);
            bi += 1;
        }
        wi += 1;
    }
    out
}

// ---- per-function loop decisions (146202-146311 subset) ----
pub fn dce_comment(dce_mode: DceMode, dead_funcs: i64,
                   dead_consts: i64) -> Option<String> {
    if dead_funcs > 0 || dead_consts > 0 {
        Some(format!("# dce mode={} dead_funcs={} dead_consts={}",
                     dce_mode_name(dce_mode), dead_funcs, dead_consts))
    } else { None }
}
pub fn fn_emitted(mode: EmitMode, fsig: &FuncSig,
                  dead_fids: &HashMap<i64, bool>) -> bool {
    mode != EmitMode::Runtime && has_body(fsig)
        && !dead_fids.contains_key(&fsig.fid)
        && !(mode == EmitMode::Object && fsig.fkind == FuncKind::Test_func)
}
fn has_prefix(n: &str, p: &str) -> bool {
    let a = n.as_bytes(); let b = p.as_bytes();
    if a.len() <= b.len() { return false; }
    let mut i: usize = 0;
    while i < b.len() { if a[i] != b[i] { return false; } i += 1; }
    true
}
pub fn comdat_decision(mode: EmitMode, fsig: &FuncSig, env: &EnvOpts) -> bool {
    if !(mode == EmitMode::Object && fsig.fkind != FuncKind::Test_func
         && opt_eq(&env.sa_comdat_helpers, "1")
         && env.sa_no_comdat_helpers.is_none()) { return false; }
    let n = &fsig.fname;
    has_prefix(n, "__sla_deepcopy_") || has_prefix(n, "__sla_vcopy_")
        || has_prefix(n, "__sla_release_") || has_prefix(n, "__sla_reldup_")
        || has_prefix(n, "__sla_move_") || has_prefix(n, "__sla_relelems_")
        || (has_prefix(n, "__sla_") && !opt_eq(&env.sa_comdat_all_sla, "0"))
}
pub fn fsec_decision(comdat: bool, mode: EmitMode, fsig: &FuncSig,
                     env: &EnvOpts) -> bool {
    !comdat && mode == EmitMode::Object && fsig.fkind != FuncKind::Test_func
        && opt_eq(&env.sa_function_sections, "1")
}
pub fn bare_alias_decision(mode: EmitMode, fsig: &FuncSig,
                           ns: &Option<String>) -> bool {
    mode == EmitMode::Object
        && (fsig.fkind == FuncKind::Exported
            || fsig.fkind == FuncKind::Ffi_wrapper)
        && !is_crate_mangled(ns, fsig)
}
pub fn emit_bare_alias(out: &mut String, fsig: &FuncSig,
                       ns: &Option<String>) {
    let bare = sanitize(&fsig.fname);
    e(out, &format!("    .weak {}", bare));
    e(out, &format!("    .type {}, @function", bare));
    e(out, &format!("    .set {}, {}", bare, fn_label_in(ns, fsig)));
}
pub fn ret_void_decision(fsig: &FuncSig, env: &EnvOpts) -> bool {
    !opt_eq(&env.sa_ret_void, "0") && fsig.fkind == FuncKind::Normal
        && fsig.return_ty == PrimType::Void && !fsig.return_fallible
        && fsig.fname != "main"
}
pub fn bare_aliases_line(n: i64) -> String {
    format!("# bare-name aliases: {} (only @export/@ffi_wrapper definitions keep one)", n)
}
pub fn alloc_census_line(c: [i64; 4]) -> String {
    format!("ALLOCSTCENSUS\teligible={}\tselected={}\tloop={}\tsmall={}\n",
            c[0], c[1], c[2], c[3])
}

// ---- tail: panic / pro / epi stubs (146308-146356) ----
fn stub_head(out: &mut String, mode: EmitMode, l: &str) {
    if mode == EmitMode::Object {
        e(out, &format!(
            "    .pushsection .text.{},\"axG\",@progbits,{},comdat", l, l));
        e(out, &format!("    .globl {}", l));
        e(out, &format!("    .hidden {}", l));
    }
}
pub fn emit_panic_stubs(out: &mut String, mode: EmitMode,
                        sts_in: &Vec<i64>) {
    let mut sts: Vec<i64> = Vec::new();
    let mut i: usize = 0;
    while i < sts_in.len() {
        if !sts.contains(&sts_in[i]) { sts.push(sts_in[i]); }
        i += 1;
    }
    sts.sort();
    let mut k: usize = 0;
    while k < sts.len() {
        let l = format!("sa_pk_{}", sts[k]);
        stub_head(out, mode, &l);
        e(out, &format!("{}:", l));
        e(out, &format!("    mov edi, {}", sts[k]));
        e(out, "    mov eax, 231");
        e(out, "    syscall");
        e(out, "    ud2");
        if mode == EmitMode::Object { e(out, "    .popsection"); }
        k += 1;
    }
}
pub fn emit_pro_epi_stubs(out: &mut String, mode: EmitMode,
                          pro_in: &Vec<(String, Vec<String>)>,
                          epi_in: &Vec<(String, Vec<String>)>) {
    let mut pro = pro_in.clone();
    pro.sort_by(|x, y| x.0.cmp(&y.0));
    let mut i: usize = 0;
    while i < pro.len() {
        let l = format!("sa_pr_{}", pro[i].0);
        stub_head(out, mode, &l);
        e(out, &format!("{}:", l));
        let cs = &pro[i].1;
        let mut j: usize = 0;
        while j < cs.len() { e(out, &format!("    push {}", cs[j])); j += 1; }
        e(out, "    push rbp");
        e(out, "    mov rbp, rsp");
        e(out, &format!("    push qword ptr [rsp+{}]", 8 * (cs.len() as i64 + 1)));
        e(out, "    ret");
        if mode == EmitMode::Object { e(out, "    .popsection"); }
        i += 1;
    }
    let mut epi = epi_in.clone();
    epi.sort_by(|x, y| x.0.cmp(&y.0));
    let mut i2: usize = 0;
    while i2 < epi.len() {
        let l = format!("sa_ep_{}", epi[i2].0);
        stub_head(out, mode, &l);
        e(out, &format!("{}:", l));
        let seq = &epi[i2].1;
        let mut j: usize = 0;
        while j < seq.len() {
            if seq[j] == "L" { e(out, "    leave"); }
            else if seq[j] == "bp" { e(out, "    pop rbp"); }
            else { e(out, &format!("    pop {}", seq[j])); }
            j += 1;
        }
        e(out, "    ret");
        if mode == EmitMode::Object { e(out, "    .popsection"); }
        i2 += 1;
    }
}

// ---- tail: rodata / consts / data / bss (146357-146720) ----
__TPL__
pub fn emit_rodata_tail(out: &mut String, mode: EmitMode, dynamic: bool,
                        tui_needed: bool, m: &Module,
                        texts: &Vec<(String, String)>,
                        const_alias: &HashMap<String, String>,
                        dead_consts: &HashMap<String, bool>,
                        ns: &Option<String>) {
    if mode != EmitMode::Object { e(out, "sa_text_end:"); }
    e(out, "    .section .rodata");
    e(out, "    .p2align 3");
    if mode != EmitMode::Object {
        e(out, "sa_f64_pow63:");
        // Int64.bits_of_float 9223372036854775808.0
        e(out, "    .quad 4890909195324358656");
        e(out, "sa_f64_absmask:");
        e(out, "    .quad 0x7fffffffffffffff");
        e(out, "sa_f64_ten:");
        // Int64.bits_of_float 10.0
        e(out, "    .quad 4621819117588971520");
    }
    if mode != EmitMode::Runtime {
        // OCaml iterates the texts Hashtbl (order unspecified); caller
        // passes (text, label) pairs in emission order.
        let mut i: usize = 0;
        while i < texts.len() {
            e(out, &format!("{}:", texts[i].1));
            e(out, &format!("    .ascii \"{}\"", escape_ascii(&texts[i].0)));
            e(out, "    .byte 0");
            i += 1;
        }
        let mut emitted_sa_k: HashMap<String, bool> = HashMap::new();
        let mut ci: usize = 0;
        while ci < m.consts.len() {
            let c = &m.consts[ci];
            let mut dup_sa_k = false;
            match const_alias.get(&c.cname) {
                Some(k) => {
                    if emitted_sa_k.contains_key(k) { dup_sa_k = true; }
                    else { emitted_sa_k.insert(k.clone(), true); }
                }
                None => {}
            }
            if !dup_sa_k && !dead_consts.contains_key(&c.cname) {
                if (dynamic || mode == EmitMode::Object)
                    && c.ckind == ConstKind::VTable {
                    e(out, "    .section .data.rel.ro");
                }
                match const_alias.get(&c.cname) {
                    Some(k) => {
                        e(out, &format!(
                            "    .section .rodata.{},\"aG\",@progbits,{},comdat", k, k));
                        e(out, &format!("    .globl {}", k));
                        e(out, &format!("    .hidden {}", k));
                        e(out, &format!("{}:", k));
                    }
                    None => {
                        e(out, &format!("sa_const_{}:", sanitize(&c.cname)));
                    }
                }
                if c.ckind == ConstKind::VTable {
                    let mut si: usize = 0;
                    while si < c.vtable_slots.len() {
                        let fname = &c.vtable_slots[si].1;
                        let lbl = match find_sig(m, fname) {
                            Some(fs) if has_body(&fs) || is_export_decl(&fs) =>
                                fn_label_in(ns, &fs),
                            _ => sanitize(fname),
                        };
                        e(out, &format!("    .quad {}", lbl));
                        si += 1;
                    }
                } else {
                    match c.crepeat_count {
                        Some(n) => {
                            e(out, &format!("    .ascii \"{}\"",
                                            escape_ascii(&c.cbytes)));
                            e(out, &format!("    .fill {}, 1, {}", n,
                                match c.crepeat_byte { Some(b) => b, None => 0 }));
                        }
                        None => {
                            e(out, &format!("    .ascii \"{}\"",
                                            escape_ascii(&c.cbytes)));
                        }
                    }
                }
            }
            ci += 1;
        }
    }
    if mode == EmitMode::Object {
        e(out, "    .section .note.GNU-stack,\"\",@progbits");
    }
    if mode != EmitMode::Object {
        if dynamic { e(out, TAIL_DSO_HANDLE); }
        e(out, "    .section .note.GNU-stack,\"\",@progbits");
        e(out, TAIL_DATA_HEAD);
        if dynamic { e(out, "sa_heap_mt: .quad 1"); }
        else { e(out, "sa_heap_mt: .quad 0"); }
        e(out, TAIL_DATA_BODY);
        // Int64.bits_of_float (1.0 /. 9007199254740992.0)
        e(out, "    .quad 4368491638549381120");
        e(out, TAIL_BSS_HEAD);
        if dynamic {
            e(out, "sa_kr_state: .skip 64");
            e(out, "sa_quic_state: .skip 1736");
            e(out, "sa_quic_syms: .skip 488");
            e(out, "sa_ts_state: .skip 384");
            e(out, "sa_dlcodec_state: .skip 128");
        }
        e(out, TAIL_BSS_BODY);
        if tui_needed {
            e(out, "sa_tui_slots: .skip 131072");
            e(out, "sa_tui_next: .skip 8");
        }
        e(out, TAIL_BSS_TAIL);
    }
}
// profile line (146721-146742 subset; inline profile_line external)
pub fn profile_line(t_builtins: f64, t_funcs: f64, t_rest: f64,
                    out_bytes: i64) -> String {
    format!("[profile] emit_builtins {:.3}s emit_functions {:.3}s emit_rest {:.3}s out_bytes={}\n",
            t_builtins, t_funcs, t_rest, out_bytes)
}

// ---- wrappers (146744-146801 subset) ----
pub fn presize(mode: &Option<EmitMode>, n_insts: i64) -> i64 {
    let est = match mode {
        Some(EmitMode::Runtime) => 1048576,
        _ => 16384 + n_insts * 48,
    };
    let capped = if est < 268435456 { est } else { 268435456 };
    if capped > 16384 { capped } else { 16384 }
}
// Runtime .globl rewrite (146760-146794): sa_* / builtin labels global.
pub fn runtime_globl_rewrite(src: &str,
                             builtin_names: &HashMap<String, bool>) -> String {
    let mut out = String::new();
    let b = src.as_bytes();
    let mut start: usize = 0;
    // split_on_char '\n' semantics incl. trailing empty piece
    loop {
        let mut end = start;
        while end < b.len() && b[end] != 10 { end += 1; }
        let line = &src[start..end];
        let lb = line.as_bytes();
        let n = lb.len();
        let mut is_label = false;
        if n > 4 {
            let mut i: usize = 0;
            let mut colon: i64 = -1;
            let mut scan_ok = false;
            while i < n {
                let c = lb[i];
                if c == 58 { colon = i as i64; scan_ok = i > 3; break; }
                else if (c >= 65 && c <= 90) || (c >= 97 && c <= 122)
                    || (c >= 48 && c <= 57) || c == 95 || c == 46 { i += 1; }
                else { break; }
            }
            if scan_ok && colon > 0 {
                let name = &line[0..(colon as usize)];
                let nb = name.as_bytes();
                is_label = (nb.len() >= 3 && nb[0] == 115 && nb[1] == 97
                            && nb[2] == 95)
                    || builtin_names.contains_key(name);
                if is_label {
                    out.push_str(&format!("    .globl {}\n", name));
                }
            }
        }
        out.push_str(line);
        out.push('\n');
        if end >= b.len() { break; }
        start = end + 1;
        if start > b.len() { break; }
        if start == b.len() {
            // trailing empty piece after final newline
            out.push('\n');
            break;
        }
    }
    out
}

// ---- composed entry plan (header+wordcopy prefix, analyses) ----
// Order delta vs source: object-dup/pure/const_alias analyses run here
// before emit_builtins (source: after builtins); results identical,
// only error-vs-builtin-output interleaving differs. Caller then emits
// builtins + functions (other threads) and calls emit_tail.
#[derive(Clone, Drop)]
pub struct EmitPlan {
    pub opts: ResolvedOpts,
    pub pure_callees: HashMap<String, bool>,
    pub const_alias: HashMap<String, String>,
    pub prefix: String,
}
pub fn prepare(link: LinkMode, mode: EmitMode,
               crate_namespace: &Option<String>,
               dce: &Option<DceMode>, structured: bool,
               env: &EnvOpts, m: &Module) -> Result<EmitPlan, String> {
    let opts = resolve_opts(link, mode, crate_namespace, dce, structured, env)?;
    let mut prefix = String::new();
    emit_header(&mut prefix, mode, env)?;
    if opts.word_copy && word_copy_needed(m) {
        emit_word_copy_helpers(&mut prefix);
    }
    if mode == EmitMode::Object { check_object_symbols(m, crate_namespace)?; }
    let pure = pure_callees(m, mode);
    let alias = build_const_alias(m, const_alias_gate(mode, env));
    Ok(EmitPlan { opts: opts, pure_callees: pure,
                  const_alias: alias, prefix: prefix })
}
pub fn emit_tail(out: &mut String, mode: EmitMode, dynamic: bool,
                 tui_needed: bool, m: &Module,
                 texts: &Vec<(String, String)>,
                 const_alias: &HashMap<String, String>,
                 dead_consts: &HashMap<String, bool>,
                 ns: &Option<String>, panic_sts: &Vec<i64>,
                 pro: &Vec<(String, Vec<String>)>,
                 epi: &Vec<(String, Vec<String>)>) {
    emit_panic_stubs(out, mode, panic_sts);
    emit_pro_epi_stubs(out, mode, pro, epi);
    emit_rodata_tail(out, mode, dynamic, tui_needed, m, texts,
                     const_alias, dead_consts, ns);
}
'''
code = code.replace('__WC__', wc_rs).replace('__TPL__', tpl)
OUT.write_text(code)
print('wrote', OUT, len(code.splitlines()), 'lines; wc helper lines', len(wc))
