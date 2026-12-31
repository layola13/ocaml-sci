// Probe 04 (negative): unknown crate use must fail loudly
// with file:line, never silently drop.
use rayon::prelude::*;

pub fn main() {
    println!("never");
}
