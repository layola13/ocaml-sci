// Probe 08: usize/isize cast sites (the part already recovered
// by the converter pre-scan) + usize::MAX.  Type positions
// (param/field/return/let) still print u64/i64 and fail rattle
// indexing/len -- see wall_usize_positions.rs and
// shims/USIZE-ISIZE.md for the converter-side list.
pub fn main() {
    let mut xs = Vec::new();
    xs.push(10);
    xs.push(20);
    xs.push(30);
    let i: i32 = 1;
    println!("{} {}", xs[i as usize], xs.len());
    let d = (0 - 2) as isize;
    println!("{} {}", (d + 5) as i32, usize::MAX > 0);
}
