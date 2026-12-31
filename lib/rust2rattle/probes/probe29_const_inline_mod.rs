// Probe 29 (batch 5): const declarations the parser cannot
// const-evaluate (assoc-call initializers, captured verbatim
// and re-emitted; glam constructors are const fn in the
// shim) and inline `mod name { ... }` extraction with
// recursive conversion.
pub mod glam;

use glam::{Vec3, Vec4};

pub const BLEND: f32 = 0.18;
pub const APART: Vec4 = Vec4::splat(BLEND);
pub const ROCK: Vec3 = Vec3::new(-1.8, 0.12, 5.2);
pub const STEPS: usize = 14;

pub(crate) mod micro {
    use super::*;

    pub(crate) fn scaled(x: f32) -> f32 {
        x * BLEND + APART.x
    }
}

pub mod simd {
    pub fn twice(x: i32) -> i32 {
        x * 2
    }
}

pub fn main() {
    println!(
        "{} {} {} {}",
        (micro::scaled(1.0) * 100.0) as i32,
        (ROCK.y * 100.0) as i32,
        STEPS,
        simd::twice(21)
    );
}
