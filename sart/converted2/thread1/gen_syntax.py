#!/usr/bin/env python3
"""Generate syntax.rt (rattle) from sart-wt syntax.rt (OCaml spelling).
Enum variant order + name tables are extracted mechanically from the
source so tags cannot drift; everything else is the hand template below.
Source is read-only; output goes next to this script."""
import pathlib, re, sys

SRC = pathlib.Path.home() / "workspace/bear-ocaml/sart-wt/sart/thread1/syntax.rt"
OUT = pathlib.Path(__file__).parent / "syntax.rt"
s = SRC.read_text(encoding="utf-8")

def block(start, end):
    i = s.index(start)
    return s[i:s.index(end, i)]

def list_items(lst, end):
    b = block(lst, end).split("=", 1)[1]
    return re.findall(r"[A-Z]\w*", b)

def name_pairs(fn, end):
    return re.findall(r'\| (\w+) -> "([^"]+)"', block(fn, end))

inst_list = list_items("let inst_kind_list", "let inst_kind_tag")
op_list = list_items("let op_kind_list", "let op_kind_tag")
inst_names = name_pairs("let inst_kind_name", "type op_kind")
op_names = name_pairs("let op_kind_name", "let op_kind_tbl")
body_vars = re.findall(r"^\s*\| (\w+)", block("type body", "let kind_tag"), re.M)
assert len(inst_list) == 45 and len(inst_names) == 45, (len(inst_list), len(inst_names))
assert len(op_list) == 58 and len(op_names) == 58, (len(op_list), len(op_names))
assert [n for n, _ in inst_names] == inst_list, "inst name order != list order"
assert [n for n, _ in op_names] == op_list, "op name order != list order"
assert len(body_vars) == 42, body_vars

def variants(items):
    return "\n".join(f"    {v}," for v in items)

def const_array(name, ty, items):
    body = ", ".join(f"{ty}::{v}" for v in items)
    return f"pub const {name}: [{ty}; {len(items)}] = [{body}];"

def name_match(ty, pairs):
    return "\n".join(f'        {ty}::{n} => "{t}",' for n, t in pairs)

TEMPLATE = r'''// sart round2 thread1/8: syntax (459-line OCaml-spelling transcription,
// lib/syntax.ml 453 lines) fully converted to rattle.
// Source (read-only): sart-wt/sart/thread1/syntax.rt at sart cd20751.
// Depends on converted sa_types.rt (round1) via `mod sa_types` sibling.
// Naming adaptation only: types CamelCase (Param/FuncSig/Value/CallArg/
// InstKindTag/OpKind/Body/UpstreamLoc/Instruction/ConstKind/ConstDecl/
// Module for OCaml param/func_sig/value/call_arg/inst_kind_tag/op_kind/
// body/upstream_loc/instruction/const_kind/const_decl/module_); variant
// and function names keep OCaml spelling; keyword fields renamed
// mut->mut_, move->move_, fn->fn_.
// Type mapping: string->String (owned) / &str input, int/int64->i64,
// float->f64, list/array->Vec, option->Option, Buffer->String push,
// Hashtbl->first-wins Vec index (see module_indexes/op_kind_tbl notes).
// Bindings immutable by default; every `let mut` below corresponds to an
// OCaml ref/Buffer/Hashtbl/while-counter site (write_header first flag,
// fails_mask builder, tag scans, index builders, func_range lo/hi).
// The one global mutable (OCaml sig_index_cache ref) is a Mutex, rattle
// having no static mut (round1定版).

use crate::sa_types::*;

#[derive(Clone, PartialEq, Eq, Drop)]
pub struct Param {
    pub pname: String,
    pub pty: PrimType,
    pub pcap: Cap,
    pub pnominal: Option<String>,
}

// fails effect kinds (cap-contract unit 3): closed set, bitmask like
// cap_fs/cap_net. Signature spelling [fails io,net], empty [fails none].
pub const fails_io_bit: i64 = 1;
pub const fails_net_bit: i64 = 2;
pub const fails_oom_bit: i64 = 4;
pub const fails_parse_bit: i64 = 8;
pub const fails_arith_bit: i64 = 16;
pub const fails_unknown_bit: i64 = 32;
pub const fails_all: i64 = fails_io_bit | fails_net_bit | fails_oom_bit
    | fails_parse_bit | fails_arith_bit | fails_unknown_bit;

pub const fails_kind_bits: [(&'static str, i64); 6] = [
    ("io", fails_io_bit),
    ("net", fails_net_bit),
    ("oom", fails_oom_bit),
    ("parse", fails_parse_bit),
    ("arith", fails_arith_bit),
    ("unknown", fails_unknown_bit),
];

// OCaml: List.filter_map over fails_kind_bits, String.concat sep,
// [] -> "none". Shared helper for the two spellings below.
fn fails_mask_join(mask: i64, sep: &str) -> String {
    let mut out = String::new();
    let mut first = true;
    let mut i: usize = 0;
    while i < fails_kind_bits.len() {
        let (n, b) = fails_kind_bits[i];
        if mask & b != 0 {
            if !first {
                out.push_str(sep);
            }
            first = false;
            out.push_str(n);
        }
        i += 1;
    }
    if first {
        String::from("none")
    } else {
        out
    }
}

pub fn fails_mask_names(mask: i64) -> String {
    fails_mask_join(mask, "+")
}

pub fn fails_mask_csv(mask: i64) -> String {
    fails_mask_join(mask, ",")
}

#[derive(Clone, PartialEq, Eq, Drop)]
pub struct FuncSig {
    pub fid: i64,
    pub fname: String,
    pub params: Vec<Param>,
    pub fkind: FuncKind,
    pub return_cap: Option<Cap>,
    pub return_ty: PrimType,
    pub return_nominal: Option<String>,
    pub return_fallible: bool,
    // [fails io,net] clause; None = legacy
    pub fails_declared: Option<i64>,
    pub entry: i64,
    pub is_variadic: bool,
    pub ignored: bool,
    pub should_panic: bool,
}

pub fn is_ffi_wrapper(s: &FuncSig) -> bool {
    s.fkind == FuncKind::Ffi_wrapper
}
pub fn is_extern(s: &FuncSig) -> bool {
    s.fkind == FuncKind::External
}
pub fn is_export_decl(s: &FuncSig) -> bool {
    s.fkind == FuncKind::Exported_decl
}
pub fn is_test(s: &FuncSig) -> bool {
    s.fkind == FuncKind::Test_func
}
// Bodiless declarations: @extern (bare) and colon-less @export
// (cross-unit, sa_f_ references).
pub fn has_body(s: &FuncSig) -> bool {
    s.fkind != FuncKind::External && s.fkind != FuncKind::Exported_decl
}

pub fn write_header(s: &FuncSig) -> String {
    let mut b = String::new();
    b.push_str(func_kind_prefix(s.fkind));
    if s.fkind == FuncKind::Test_func {
        if s.ignored {
            b.push_str("ignored ");
        }
        if s.should_panic {
            b.push_str("should_panic ");
        }
    }
    b.push_str(&s.fname);
    b.push('(');
    let mut first = true;
    let mut i: usize = 0;
    while i < s.params.len() {
        let p = &s.params[i];
        if !first {
            b.push_str(", ");
        }
        first = false;
        b.push_str(cap_text(p.pcap));
        b.push_str(&p.pname);
        b.push_str(": ");
        match &p.pnominal {
            Some(nm) => {
                b.push_str(nm);
                b.push('(');
                b.push_str(prim_type_name(p.pty));
                b.push(')');
            }
            None => b.push_str(prim_type_name(p.pty)),
        }
        i += 1;
    }
    if s.is_variadic {
        if !s.params.is_empty() {
            b.push_str(", ");
        }
        b.push_str("...");
    }
    b.push(')');
    if s.return_ty != PrimType::Void || s.return_cap.is_some() {
        b.push_str(" -> ");
        match s.return_cap {
            Some(c) => b.push_str(cap_text(c)),
            None => {}
        }
        match &s.return_nominal {
            Some(nm) => {
                b.push_str(nm);
                b.push('(');
                b.push_str(prim_type_name(s.return_ty));
                b.push(')');
            }
            None => b.push_str(prim_type_name(s.return_ty)),
        }
        if s.return_fallible {
            b.push('!');
        }
    }
    match s.fails_declared {
        Some(mask) => {
            b.push_str(" fails ");
            b.push_str(&fails_mask_csv(mask));
        }
        None => {}
    }
    if has_body(s) {
        b.push(':');
    }
    b
}

#[derive(Clone, PartialEq, Drop)]
pub enum Value {
    Reg(String),
    Const_ref(String),
    Imm(i64),
    Imm_u(i64),
    Float_lit(f64),
    Text_lit(String),
}

#[derive(Clone, PartialEq, Drop)]
pub struct CallArg {
    pub acap: Cap,
    pub aval: Value,
}

#[derive(Clone, Copy, PartialEq, Eq)]
pub enum InstKindTag {
__INST_VARIANTS__
}

__INST_LIST__

pub fn inst_kind_tag(k: InstKindTag) -> i64 {
    let mut i: usize = 0;
    while i < inst_kind_list.len() {
        if inst_kind_list[i] == k {
            return i as i64;
        }
        i += 1;
    }
    panic!("inst_kind_tag")
}

pub fn inst_kind_of_tag(n: i64) -> Option<InstKindTag> {
    if n < 0 || n >= inst_kind_list.len() as i64 {
        None
    } else {
        Some(inst_kind_list[n as usize])
    }
}

pub fn inst_kind_name(k: InstKindTag) -> &'static str {
    match k {
__INST_NAMES__
    }
}

#[derive(Clone, Copy, PartialEq, Eq)]
pub enum OpKind {
__OP_VARIANTS__
}

__OP_LIST__

pub fn op_kind_tag(k: OpKind) -> i64 {
    let mut i: usize = 0;
    while i < op_kind_list.len() {
        if op_kind_list[i] == k {
            return i as i64;
        }
        i += 1;
    }
    panic!("op_kind_tag")
}

pub fn op_kind_of_tag(n: i64) -> Option<OpKind> {
    if n < 0 || n >= op_kind_list.len() as i64 {
        None
    } else {
        Some(op_kind_list[n as usize])
    }
}

pub fn op_kind_name(k: OpKind) -> &'static str {
    match k {
__OP_NAMES__
    }
}

// OCaml: (string, op_kind) Hashtbl built by Hashtbl.replace over
// op_kind_list. Names are unique, so replace == insert; the table is
// materialised as a Vec of pairs on demand instead of a global.
pub fn op_kind_tbl() -> Vec<(String, OpKind)> {
    let mut t: Vec<(String, OpKind)> = Vec::new();
    let mut i: usize = 0;
    while i < op_kind_list.len() {
        let k = op_kind_list[i];
        let name = op_kind_name(k);
        let mut j: usize = 0;
        let mut replaced = false;
        while j < t.len() {
            if t[j].0 == name {
                t[j].1 = k;
                replaced = true;
            }
            j += 1;
        }
        if !replaced {
            t.push((String::from(name), k));
        }
        i += 1;
    }
    t
}

// OCaml: Hashtbl.find_opt op_kind_tbl. Scans the list by name instead
// of rebuilding the table per call; same result (names unique).
pub fn parse_op_kind(s: &str) -> Option<OpKind> {
    let mut i: usize = 0;
    while i < op_kind_list.len() {
        let k = op_kind_list[i];
        if op_kind_name(k) == s {
            return Some(k);
        }
        i += 1;
    }
    None
}

pub fn op_is_unary(k: OpKind) -> bool {
    match k {
        OpKind::Op_neg | OpKind::Op_not | OpKind::Op_fneg | OpKind::Op_zext
        | OpKind::Op_sext | OpKind::Op_trunc | OpKind::Op_fptosi
        | OpKind::Op_sitofp | OpKind::Op_uitofp | OpKind::Op_fptrunc
        | OpKind::Op_fpext | OpKind::Op_bitcast => true,
        _ => false,
    }
}

pub fn op_is_ternary(k: OpKind) -> bool {
    match k {
        OpKind::Op_shuffle_v128 | OpKind::Op_insert_lane | OpKind::Op_ctsel
        | OpKind::Op_ctsel_mask => true,
        _ => false,
    }
}

pub fn op_is_binary(k: OpKind) -> bool {
    !(op_is_unary(k) || op_is_ternary(k))
}

pub fn op_is_float(k: OpKind) -> bool {
    match k {
        OpKind::Op_fadd | OpKind::Op_fsub | OpKind::Op_fmul | OpKind::Op_fdiv
        | OpKind::Op_fneg | OpKind::Op_fcmp_eq | OpKind::Op_fcmp_ne
        | OpKind::Op_fcmp_lt | OpKind::Op_fcmp_le | OpKind::Op_fcmp_gt
        | OpKind::Op_fcmp_ge | OpKind::Op_fptosi | OpKind::Op_sitofp
        | OpKind::Op_uitofp | OpKind::Op_fptrunc | OpKind::Op_fpext => true,
        _ => false,
    }
}

pub fn op_is_compare(k: OpKind) -> bool {
    match k {
        OpKind::Op_eq | OpKind::Op_ne | OpKind::Op_slt | OpKind::Op_sle
        | OpKind::Op_sgt | OpKind::Op_sge | OpKind::Op_ult | OpKind::Op_ule
        | OpKind::Op_ugt | OpKind::Op_uge | OpKind::Op_gt | OpKind::Op_lt
        | OpKind::Op_fcmp_eq | OpKind::Op_fcmp_ne | OpKind::Op_fcmp_lt
        | OpKind::Op_fcmp_le | OpKind::Op_fcmp_gt | OpKind::Op_fcmp_ge => true,
        _ => false,
    }
}

pub fn op_is_conversion(k: OpKind) -> bool {
    match k {
        OpKind::Op_trunc | OpKind::Op_zext | OpKind::Op_sext
        | OpKind::Op_fptosi | OpKind::Op_sitofp | OpKind::Op_uitofp
        | OpKind::Op_fptrunc | OpKind::Op_fpext | OpKind::Op_bitcast => true,
        _ => false,
    }
}

#[derive(Clone, PartialEq, Drop)]
pub enum Body {
    Alloc { dst: String, size: Value, stack: bool, arena: bool, nozero: bool },
    Load { dst: String, base: String, offset: i64, ty: PrimType, is_take: bool },
    Store { base: String, offset: i64, value: Value, ty: Option<PrimType>, move_: bool },
    Atomic_load { dst: String, base: String, offset: i64, ty: PrimType, ordering: AtomicOrdering },
    Atomic_store { base: String, offset: i64, value: Value, ordering: AtomicOrdering, ty: Option<PrimType>, move_: bool },
    Cmpxchg { dst: String, ok: Option<String>, base: String, offset: i64,
              expected: Value, new_value: Value, ty: Option<PrimType>,
              succ_ordering: Option<AtomicOrdering>, fail_ordering: Option<AtomicOrdering> },
    Atomic_rmw { dst: String, base: String, offset: i64, value: Value,
                 rmw_op: AtomicRmwOp, ordering: AtomicOrdering, ty: Option<PrimType> },
    Fence(Option<AtomicOrdering>),
    Borrow { dst: String, src: String, mut_: bool },
    Move_inst(String),
    Release(String),
    Assign { dst: String, src: Value },
    Op { dst: String, op: OpKind, a: Value, b: Option<Value>,
         c: Option<Value>, target_ty: Option<PrimType> },
    Ptr_add { dst: String, base: String, off: Value },
    Jmp(String),
    Br { cond: String, then_label: String, else_label: String },
    Br_null { reg: String, null_label: String, notnull_label: String },
    Call { dst: Option<String>, func: String, args: Vec<CallArg> },
    Call_indirect { dst: Option<String>, fn_: Value, args: Vec<CallArg>, carried_sig: Option<String> },
    Try_op { dst: String, src: String },
    Try_bare(String),
    Early_return,
    Panic(Value),
    Panic_msg { code: Value, msg: Option<Value>, len: Option<Value> },
    Return(Option<Value>),
    Raw_cast { dst: String, src: String },
    Assume_safe { dst: String, src: String },
    Assume_borrow { dst: String, src: String, mut_: bool },
    Assume_cap { cap: String, source: String },
    Assert_cap { cap: String },
    Register_contract { id: String, kind: String, line: i64 },
    Assume_pred { reg: String, op: String, bound: Value, source: String },
    Assert_pred { reg: String, op: String, bound: Value },
    Handle_fails { mask: i64, source: String },
    Transfer { container: String, value_reg: String },
    Memcpy { dst: Value, src: Value, n: Value },
    Memset { dst: Value, val_byte: Value, n: Value },
    Memmove { dst: Value, src: Value, n: Value },
    Va_op { what: String, operands: Vec<String> },
    Rdtsc(String),
    Label(String),
    Native(String),
}

pub fn kind_tag(b: &Body) -> InstKindTag {
    match b {
        Body::Alloc { arena: true, .. } => InstKindTag::Arena_alloc,
        Body::Alloc { stack: false, .. } => InstKindTag::Alloc,
        Body::Alloc { stack: true, .. } => InstKindTag::Stack_alloc,
        Body::Load { is_take: false, .. } => InstKindTag::Load,
        Body::Load { is_take: true, .. } => InstKindTag::Take,
        Body::Store { .. } => InstKindTag::Store,
        Body::Atomic_load { .. } => InstKindTag::Atomic_load,
        Body::Atomic_store { .. } => InstKindTag::Atomic_store,
        Body::Cmpxchg { .. } => InstKindTag::Cmpxchg,
        Body::Atomic_rmw { .. } => InstKindTag::Atomic_rmw,
        Body::Fence(_) => InstKindTag::Fence,
        Body::Borrow { .. } => InstKindTag::Borrow,
        Body::Move_inst(_) => InstKindTag::Move_,
        Body::Release(_) => InstKindTag::Release,
        Body::Assign { .. } => InstKindTag::Assign,
        Body::Op { .. } => InstKindTag::Op,
        Body::Ptr_add { .. } => InstKindTag::Ptr_add,
        Body::Jmp(_) => InstKindTag::Jmp,
        Body::Br { .. } => InstKindTag::Br,
        Body::Br_null { .. } => InstKindTag::Br_null,
        Body::Call { .. } => InstKindTag::Call,
        Body::Call_indirect { .. } => InstKindTag::Call_indirect,
        Body::Try_op { .. } => InstKindTag::Try_,
        Body::Try_bare(_) => InstKindTag::Try_,
        Body::Early_return => InstKindTag::Early_return,
        Body::Panic(_) => InstKindTag::Panic,
        Body::Panic_msg { .. } => InstKindTag::Panic_msg,
        Body::Return(_) => InstKindTag::Return,
        Body::Raw_cast { .. } => InstKindTag::Raw_cast,
        Body::Assume_safe { .. } => InstKindTag::Assume_safe,
        Body::Assume_borrow { .. } => InstKindTag::Assume_borrow,
        Body::Assume_cap { .. } => InstKindTag::Assume_safe,
        Body::Assert_cap { .. } => InstKindTag::Assume_safe,
        Body::Register_contract { .. } => InstKindTag::Assume_safe,
        Body::Assume_pred { .. } => InstKindTag::Assume_safe,
        Body::Assert_pred { .. } => InstKindTag::Assume_safe,
        Body::Handle_fails { .. } => InstKindTag::Assume_safe,
        Body::Transfer { .. } => InstKindTag::Transfer,
        Body::Memcpy { .. } => InstKindTag::Memcpy,
        Body::Memset { .. } => InstKindTag::Memset,
        Body::Memmove { .. } => InstKindTag::Memmove,
        Body::Rdtsc(_) => InstKindTag::Native,
        Body::Va_op { what, .. } => {
            if what == "va_start" {
                InstKindTag::Va_start
            } else if what == "va_arg" {
                InstKindTag::Va_arg
            } else {
                InstKindTag::Va_end
            }
        }
        Body::Label(_) => InstKindTag::Label,
        Body::Native(_) => InstKindTag::Native,
    }
}

#[derive(Clone, PartialEq, Eq, Drop)]
pub struct UpstreamLoc {
    pub ufile: String,
    pub uline: i64,
    pub ucol: i64,
}

#[derive(Clone, PartialEq, Drop)]
pub struct Instruction {
    pub body: Body,
    pub source_line: i64,
    pub expanded_line: i64,
    pub upstream: Option<UpstreamLoc>,
    pub origin_file: String,
    pub raw_text: String,
    pub from_macro: bool,
}

#[derive(Clone, Copy, PartialEq, Eq)]
pub enum ConstKind {
    Utf8,
    Hex,
    Repeat,
    VTable,
    Struct_,
}

#[derive(Clone, PartialEq, Eq, Drop)]
pub struct ConstDecl {
    pub cname: String,
    pub literal_text: String,
    pub ckind: ConstKind,
    pub cbytes: String,
    pub crepeat_count: Option<i64>,
    pub crepeat_byte: Option<i64>,
    pub vtable_slots: Vec<(String, String)>,
    pub const_source_line: i64,
    pub const_expanded_line: i64,
}

#[derive(Clone, PartialEq, Drop)]
pub struct Module {
    pub sigs: Vec<FuncSig>,
    pub consts: Vec<ConstDecl>,
    pub insts: Vec<Instruction>,
}

// Name indexes for the most recent module (modules are immutable;
// referee/emit/interp all query the same module in sequence).
// First definition wins, matching the old linear scan.
// OCaml held (module, sig Hashtbl, const Hashtbl, entries array) in a
// ref and hit on physical identity (m' == m). Rattle has no identity
// for a borrowed Module, so the cache snapshots sigs/consts and hits
// on structural equality: equal sigs/consts derive identical indexes,
// so results are unchanged (only the hit test costs more). Index
// values are positions into m.sigs / m.consts; find_sig/find_const
// return owned clones where OCaml returned the shared record.
#[derive(Clone, PartialEq, Drop)]
pub struct ModuleIndexes {
    pub sigs: Vec<(String, i64)>,
    pub consts: Vec<(String, i64)>,
    pub entries: Vec<i64>,
    sigs_snapshot: Vec<FuncSig>,
    consts_snapshot: Vec<ConstDecl>,
}

pub static sig_index_cache: std::sync::Mutex<Option<ModuleIndexes>> =
    std::sync::Mutex::new(None);

fn index_lookup(index: &Vec<(String, i64)>, name: &str) -> Option<i64> {
    let mut i: usize = 0;
    while i < index.len() {
        if index[i].0 == name {
            return Some(index[i].1);
        }
        i += 1;
    }
    None
}

pub fn module_indexes(m: &Module) -> ModuleIndexes {
    {
        let cache = sig_index_cache.lock();
        match &*cache {
            Some(idx) => {
                if idx.sigs_snapshot == m.sigs && idx.consts_snapshot == m.consts {
                    return idx.clone();
                }
            }
            None => {}
        }
    }
    let mut sigs: Vec<(String, i64)> = Vec::new();
    let mut i: usize = 0;
    while i < m.sigs.len() {
        if index_lookup(&sigs, &m.sigs[i].fname).is_none() {
            sigs.push((m.sigs[i].fname.clone(), i as i64));
        }
        i += 1;
    }
    let mut consts: Vec<(String, i64)> = Vec::new();
    let mut j: usize = 0;
    while j < m.consts.len() {
        if index_lookup(&consts, &m.consts[j].cname).is_none() {
            consts.push((m.consts[j].cname.clone(), j as i64));
        }
        j += 1;
    }
    // Sorted entry points for func_range binary search: the old
    // per-call linear fold over all sigs was O(sigs) and is hit per
    // function in verify/emit and twice per inline site, so chunks
    // with a large prelude signature table paid O(functions * sigs).
    let mut entries: Vec<i64> = Vec::new();
    let mut k: usize = 0;
    while k < m.sigs.len() {
        entries.push(m.sigs[k].entry);
        k += 1;
    }
    entries.sort();
    let idx = ModuleIndexes {
        sigs,
        consts,
        entries,
        sigs_snapshot: m.sigs.clone(),
        consts_snapshot: m.consts.clone(),
    };
    {
        let mut cache = sig_index_cache.lock();
        *cache = Some(idx.clone());
    }
    idx
}

pub fn find_sig(m: &Module, name: &str) -> Option<FuncSig> {
    let idx = module_indexes(m);
    match index_lookup(&idx.sigs, name) {
        Some(i) => Some(m.sigs[i as usize].clone()),
        None => None,
    }
}

pub fn find_const(m: &Module, name: &str) -> Option<ConstDecl> {
    let idx = module_indexes(m);
    match index_lookup(&idx.consts, name) {
        Some(i) => Some(m.consts[i as usize].clone()),
        None => None,
    }
}

pub fn func_range(m: &Module, s: &FuncSig) -> (i64, i64) {
    if !has_body(s) {
        return (s.entry, s.entry);
    }
    let idx = module_indexes(m);
    let entries = &idx.entries;
    // First entry strictly greater than s.entry (upper bound).
    let mut lo: i64 = 0;
    let mut hi: i64 = entries.len() as i64;
    while lo < hi {
        let mid = (lo + hi) / 2;
        if entries[mid as usize] <= s.entry {
            lo = mid + 1;
        } else {
            hi = mid;
        }
    }
    let next = if lo < entries.len() as i64 {
        let e = entries[lo as usize];
        let n = m.insts.len() as i64;
        if e < n { e } else { n }
    } else {
        m.insts.len() as i64
    };
    (s.entry, next)
}

// OCaml string_of_float: "1." for 1.0, "inf"/"-inf"/"nan", exponent
// spelled e+NN. Rust Display gives "1"/"inf"/"NaN"/eNN; adjust.
fn string_of_float(f: f64) -> String {
    let s = format!("{}", f);
    if s == "NaN" {
        return String::from("nan");
    }
    if s == "inf" || s == "-inf" {
        return s;
    }
    let bs = s.as_bytes();
    let mut i: usize = 0;
    let mut has_dot_or_exp = false;
    let mut exp_at: i64 = -1;
    while i < bs.len() {
        if bs[i] == b'.' {
            has_dot_or_exp = true;
        }
        if bs[i] == b'e' {
            has_dot_or_exp = true;
            exp_at = i as i64;
        }
        i += 1;
    }
    if exp_at >= 0 {
        let e = exp_at as usize;
        if e + 1 < bs.len() && bs[e + 1] != b'-' && bs[e + 1] != b'+' {
            let mut out = String::from(&s[..e + 1]);
            out.push('+');
            out.push_str(&s[e + 1..]);
            return out;
        }
        return s;
    }
    if has_dot_or_exp {
        s
    } else {
        let mut out = s;
        out.push('.');
        out
    }
}

pub fn value_text(v: &Value) -> String {
    match v {
        Value::Reg(r) => r.clone(),
        Value::Const_ref(r) => {
            let mut out = String::from("&");
            out.push_str(r);
            out
        }
        Value::Imm(n) => format!("{}", n),
        Value::Imm_u(n) => format!("{}", n),
        Value::Float_lit(f) => string_of_float(*f),
        Value::Text_lit(t) => t.clone(),
    }
}

pub fn is_terminator(b: &Body) -> bool {
    match b {
        Body::Jmp(_) | Body::Br { .. } | Body::Br_null { .. }
        | Body::Return(_) | Body::Panic(_) | Body::Panic_msg { .. }
        | Body::Early_return => true,
        _ => false,
    }
}
'''

out = (TEMPLATE
       .replace("__INST_VARIANTS__", variants(inst_list))
       .replace("__INST_LIST__", const_array("inst_kind_list", "InstKindTag", inst_list))
       .replace("__INST_NAMES__", name_match("InstKindTag", inst_names))
       .replace("__OP_VARIANTS__", variants(op_list))
       .replace("__OP_LIST__", const_array("op_kind_list", "OpKind", op_list))
       .replace("__OP_NAMES__", name_match("OpKind", op_names)))
assert "__" not in out
# body variant completeness vs template
for v in body_vars:
    assert f"Body::{v}" in out and re.search(rf"^\s+{v}[\s({{,]", out, re.M), v
OUT.write_text(out, encoding="utf-8")
print(f"wrote {OUT} {len(out.splitlines())} lines; inst={len(inst_list)} op={len(op_list)} body={len(body_vars)}")
