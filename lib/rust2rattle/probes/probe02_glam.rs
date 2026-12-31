// Probe 02: glam shim subset (Vec3/Vec2/DVec3, operators,
// dot/cross/normalize).  `pub mod glam;` resolves to the
// hand-written shims/glam.rt in the output crate.
pub mod glam;

use glam::{DVec3, Vec2, Vec3};

pub fn main() {
    let a = Vec3::new(1.0, 2.0, 3.0);
    let b = Vec3::new(4.0, 5.0, 6.0);
    println!("{}", a.dot(b) as i32);
    let c = Vec3::X.cross(Vec3::Y);
    println!("{} {} {}", c.x as i32, c.y as i32, c.z as i32);
    let n = Vec3::new(3.0, 0.0, 4.0).normalize();
    println!("{} {}", (n.x * 5.0) as i32, (n.z * 5.0) as i32);
    println!("{}", Vec3::new(3.0, 4.0, 0.0).length() as i32);
    let mut s = a + b;
    s += Vec3::ONE;
    s = s * 2.0;
    s = 0.5 * s;
    println!("{} {} {}", s.x as i32, s.y as i32, s.z as i32);
    let d = -a;
    println!("{} {} {}", d.x as i32, d.y as i32, d.z as i32);
    let v2 = Vec2::new(3.0, 4.0);
    println!("{} {}", v2.length() as i32, v2.dot(Vec2::new(1.0, 1.0)) as i32);
    let v3 = v2.extend(12.0);
    println!("{}", v3.length() as i32);
    let dv = DVec3::new(1.0, 2.0, 2.0);
    println!("{} {}", dv.length() as i32, dv.dot(dv) as i32);
    let dn = DVec3::new(0.0, 3.0, 4.0).normalize();
    println!("{} {}", (dn.y * 5.0) as i32, (dn.z * 5.0) as i32);
    println!("{}", Vec3::ZERO.length_squared() as i32);
    println!("{}", Vec3::splat(2.0).dot(Vec3::ONE) as i32);
}
