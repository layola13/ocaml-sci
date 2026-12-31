// Probe 26 (batch 5): numeric underscore-suffix literals
// (1.0_f32 / 1_u32 / 0x3f33_0000_u64), integer suffix
// printing (1i32 must not print as 1i32i32), and the
// parser-reserved `select` associated function.
pub mod glam;

use glam::Vec4;

pub fn main() {
    let a = 1i32;
    let b = 28_u32;
    let c = 1.0_f32;
    let d = 0.5_f64;
    let e = 0x3f33_0000_u64;
    let f = 1_000usize;
    let g = -2isize;
    let t = Vec4::select(
        Vec4::new(1.0, -1.0, 2.0, -2.0).cmpgt(Vec4::ZERO),
        Vec4::ONE,
        Vec4::ZERO,
    );
    println!(
        "{} {} {} {} {} {} {} {}",
        a,
        b,
        c as i32,
        (d * 2.0) as i32,
        (e >> 16) as i32,
        f,
        g,
        (t.x + t.y + t.z + t.w) as i32
    );
}
