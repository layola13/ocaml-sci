#!/usr/bin/env python3
"""Build src/dataflow2.rt header + already-translated dependencies.

New this round (sart round6 thread4): lib/emit_asm.ml 2068-2112
compute_out_cov (45), 2155-2474 move_elide (320), 2893-3039
tmp_color (147), 3040-3198 cse_copy (159), 3199-3450 mirror_copy
(252), 3451-3564 index_disp (114) = 1037 lines, appended after the
dependencies by hand. Dependencies reproduced verbatim (not
re-counted): inst_reads_writes+mem2reg_on from round5 thread5
dataflow.rt, cov_* from round5 thread4 emit_function.rt.
Run once; appends after this point are the new translation.
"""
import pathlib

B = pathlib.Path(__file__).resolve().parent.parent
R5T5 = B.parent.parent / "sart-round5-20261231/thread5/src/dataflow.rt"
R5T4 = B.parent.parent / "sart-round5-20261231/thread4/src/emit_function.rt"

HEADER = '''// sart round6 thread4/8: dataflow remainder, all of it.
// Source (read-only): sart-wt/lib/emit_asm.ml at sart 7d89e3b
// (line numbers unchanged from baf3c71). Newly translated this
// round, 1037 source lines: compute_out_cov 2068-2112 (45),
// move_elide_on/me_dbg/me_stats/me_why/move_elide 2155-2474 (320),
// tmp_color 2893-3039 (147), cse_copy 3040-3198 (159),
// mirror_copy 3199-3450 (252), index_disp 3451-3564 (114).
// With round5 thread5 mem2reg/coalesce and round4
// collect/reads_writes/cov/scan_reload, 1837-3564 is now fully
// translated. Head-pass pipeline order (emit_function 3568-3610):
// mem2reg, cse_copy, mirror_copy, index_disp, coalesce,
// tmp_color, move_elide.
// Dependencies reproduced verbatim, not re-counted:
// inst_reads_writes (1891-1954, OCaml cons-reversed order) +
// mem2reg_on (2475) from round5 thread5; cov_store_width/
// cov_labels/cov_analysis (1961-2067) from round5 thread4, whose
// cov_analysis takes the out_cov table as a parameter (OCaml reads
// the global; here compute_out_cov passes a snapshot per candidate,
// equivalent since nothing mutates it during one analysis).
// Globals zero_elide_on/out_cov (1955/1958) live here: LazyLock
// env gate + Mutex table (rattle has no static mut).
// Type mapping: instruction array -> &Vec<Instruction> range
// [lo,hi), Hashtbl -> HashMap, Bytes.t -> Vec<u8> (0/1),
// option (array*int*int) -> Option<(Vec,i64,i64)>.
// Immutable by default; let mut only for OCaml ref/Hashtbl/counters.
use std::collections::HashMap;
use std::sync::{LazyLock, Mutex};
use crate::sa_types::*;
use crate::syntax::*;

fn imm_of(v: &Value) -> Option<i64> {
    match v { Value::Imm(n) => Some(*n), Value::Imm_u(n) => Some(*n), _ => None }
}

'''

def lines(p, lo, hi):  # 1-based inclusive
    ls = p.read_text().splitlines(keepends=True)
    return "".join(ls[lo - 1:hi])

out = [HEADER]
# inst_reads_writes .. str_mem (round5 thread5 dataflow.rt 27-110)
out.append(lines(R5T5, 27, 110))
out.append("\n// ---- mem2reg_on (2475), dependency, already round5 ----\n")
out.append(lines(R5T5, 117, 125))
out.append("\n")
# cov_* (round5 thread4 emit_function.rt 2983-3216)
out.append(lines(R5T4, 2983, 3216))
dst = B / "src/dataflow2.rt"
dst.write_text("".join(out))
print(dst, len(dst.read_text().splitlines()), "lines")
