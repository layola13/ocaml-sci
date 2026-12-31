// Probe 27 (batch 5): usize/isize in type positions
// (field/parameter/return/let).  Formerly
// wall_usize_positions.rs; the converter now recovers type
// positions with placeholder types the printer restores
// (see shims/USIZE-ISIZE.md).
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
