#!/usr/bin/env python3
"""Assemble obj_encode.rt = round2 thread7 core (parts/
obj_encode_core.rt, verbatim except the edits below) + this
round's encode_inst/r-m fragment (parts/obj_encode_inst.rtfrag).

Edits to the core, each asserted:
 1. header replaced; `use obj_parse::{Reg,Mem,Operand,Directive,
    Item}` -- the ADT is obj_parse's, no mirror types.
 2. State gains the rm_scratch/rm_* fields (src 240-255) that
    round2 dropped with encode_inst; new_state initialises them.
 3. local mirror Directive enum deleted; encode_directive now
    matches obj_parse::Directive variants (D_globl etc).
 4. inst fragment inserted after define_label, before the ELF
    writer (function order is not significant in rattle).
"""
import pathlib, re, sys

B = pathlib.Path(__file__).parent
core = (B / 'parts/obj_encode_core.rt').read_text()
inst = (B / 'parts/obj_encode_inst.rtfrag').read_text()

HEADER = """// sart round3 thread5/8 -- obj_encode with encode_inst + r/m
// plan, wired to obj_parse ADT (round2 thread6, true .rti).
// Source (read-only): sart-wt/lib/obj_encode.ml, 2811 lines,
// sha256 8c2150bd53bbf5050b3c94b497572261a1be2434338c7937076ba
// 97e9ff74657 (worktree bytes).
// This round converts src 309-1509 (1201 lines: r/m plan,
// emit_rm/emit_packed, cc table, encode_alu/mov/branch,
// encode_inst full mnemonic table) plus prerequisites src
// 23-67 (reg/pack helpers), encode_item glue (1646-1671),
// bucket_of_parse_why (2629-2661) and entry points
// encode_classified/encode/encode_string* (2703-2785, minus
// streaming parse_fold fusion; see encode_item comment).
// Base: round2 thread7 obj_encode_core.rt (1084 src lines:
// sections/directives/build_elf/reject), assembled by
// assemble.py with only the edits listed there -- notably the
// mirror Directive enum is gone, encode_directive matches
// obj_parse::Directive, and State regains rm_scratch/rm_*.
// Still NOT converted: relax_text (1704-2017, 314 lines;
// build_elf takes fixups as-is, fshort honoured but never set;
// differential runs OCaml with SA_NO_REL8=1 for parity),
// encode_feed sink route (2786-2811, 26 lines).
//
// Container semantics: as round2 thread6/7 (Hashtbl->HashMap,
// Bytes+len->Vec<u8>+slen, list->Vec logical order, exception->
// Result<_,String> with identical fail text). rm_scratch
// Bytes.t(32) -> Vec<u8> fixed 32 in State; emit paths copy the
// assembled instruction out of scratch via a small local Vec
// (scratch and sections are both State fields). Default
// immutable everywhere; mutation only via let mut / &mut.

use std::collections::HashMap;
use obj_parse::{Reg, Mem, Operand, Directive, Item};
"""

def sub1(pat, repl, s, name, flags=0):
    s2, n = re.subn(pat, repl, s, count=1, flags=flags)
    assert n == 1, f'{name}: {n} replacements'
    return s2

# 1. header: everything through the HashMap use line
core = sub1(r'\A.*?use std::collections::HashMap;\n',
            HEADER.replace('\\', '\\\\'), core, 'header', re.S)

# 2. State rm fields
core = sub1(r'(    pub reject_bucket: Option<String>,\n)\}',
            r'''\1    // whole-instruction scratch (src 240-255): rm_plan_into
    // writes modrm/sib/disp at RM_HEAD, emit_rm back-fills
    // legacy/REX/opcode into the head room and appends the
    // immediate. Not reentrant: emit_rm/emit_packed are the
    // only consumers, each consumes immediately.
    pub rm_scratch: Vec<u8>, // fixed 32 bytes
    pub rm_len: i64,
    pub rm_rex_b: bool,
    pub rm_rex_x: bool,
    pub rm_force_rex: bool,
    // pending r/m relocation, flattened scalars: off < 0 = none
    pub rm_reloc_off: i64,
    pub rm_reloc_ty: i64,
    pub rm_reloc_label: String,
    pub rm_reloc_add: i64,
}''', core, 'state rm fields')
core = core.replace('// ---------- state (src 204-255, encode_inst fields dropped) ----------',
                    '// ---------- state (src 204-255) ----------')
core = sub1(r'(        reject_bucket: None,\n)    \}',
            r'''\1        rm_scratch: vec![0u8; 32],
        rm_len: 0,
        rm_rex_b: false,
        rm_rex_x: false,
        rm_force_rex: false,
        rm_reloc_off: -1,
        rm_reloc_ty: 0,
        rm_reloc_label: String::new(),
        rm_reloc_add: 0,
    }''', core, 'new_state rm init')

# 3. drop mirror Directive enum, rename variants
core = sub1(r'// ---------- directives / items \(src 1510-1672\) ----------\n'
            r'// Directive mirrors.*?\n\n#\[derive\(Clone, Drop\)\]\n'
            r'pub enum Directive \{.*?\n\}\n',
            '// ---------- directives / items (src 1510-1672) ----------\n'
            '// Directive is obj_parse::Directive (no mirror enum).\n',
            core, 'directive enum', re.S)
for old, new in [('DIntelSyntax', 'D_intel_syntax'), ('DText', 'D_text'),
                 ('DSection', 'D_section'),
                 ('DPushsection', 'D_pushsection'),
                 ('DPopsection', 'D_popsection'),
                 ('DHidden', 'D_hidden'), ('DGlobl', 'D_globl'),
                 ('DWeak', 'D_weak'), ('DType', 'D_type'),
                 ('DSet', 'D_set'), ('DP2align', 'D_p2align'),
                 ('DAscii', 'D_ascii'), ('DByte', 'D_byte'),
                 ('DQuadImm', 'D_quad_imm'),
                 ('DQuadLabel', 'D_quad_label'),
                 ('DData', 'D_data'), ('DZero', 'D_zero'),
                 ('DAlign', 'D_align'), ('DFill', 'D_fill')]:
    core, n = re.subn(r'Directive::' + old + r'\b',
                      'Directive::' + new, core)
    assert n >= 1, f'variant {old}: {n}'
core = core.replace(
    '// encode_item Label_def arm (src 1647-1663); Inst/Directive\n'
    '// dispatch needs Obj_parse items + encode_inst, not in subset.',
    '// encode_item Label_def arm (src 1647-1663); full\n'
    '// encode_item dispatch is in the inst fragment below.')

# 4. insert inst fragment before ELF writer symbols section
marker = '// ---------- ELF64 writer: symbols (src 1674-1702) ----------'
assert core.count(marker) == 1
core = core.replace(marker, inst.rstrip() + '\n\n' + marker)

out = B / 'obj_encode.rt'
out.write_text(core)
print('obj_encode.rt lines', core.count('\n'), 'bytes', len(core))
