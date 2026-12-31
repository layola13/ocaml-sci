// WALL (not run by run_probes.sh): usize/isize in type
// positions.  The converter currently prints u64/i64 for
// param/field/return/let positions (AST prim erasure), and
// rattle rejects u64 where usize is required (indexing) and
// usize where u64 is declared (Vec::len return).  Verified
// 2026-12-31 against rattle --unproved + prebuilt std .rti:
//   error: expected `usize`, found `u64`  (v[i])
//   error: expected `u64`, found `usize`  (v.len())
// When the converter recovers type positions (see
// shims/USIZE-ISIZE.md), rename this to probeNN_*.rs and add
// the .expected file; expected output is:
//   20 3 -2 3
pub struct Bag {
    pub n: usize,
    pub d: isize,
}

pub fn pick(v: &Vec<i32>, i: usize) -> i32 {
    v[i]
}

pub fn count(v: &Vec<i32>) -> usize {
    v.len()
}

pub fn main() {
    let b = Bag { n: 3, d: -2 };
    let mut xs = Vec::new();
    xs.push(10);
    xs.push(20);
    xs.push(30);
    let i: usize = 1;
    println!("{} {} {} {}", pick(&xs, i), b.n, b.d, count(&xs));
}
