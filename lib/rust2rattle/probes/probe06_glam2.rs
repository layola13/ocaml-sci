// Probe 06: glam shim expansion (Vec4/DVec4/UVec4/IVec2/BVec
// masks + select, Mat3/Mat4/DMat3, Quat/DQuat, swizzles,
// conversions).  Expected values hand-computed / python float
// recomputation (no rustc in the acceptance chain).
pub mod glam;

use glam::{DMat3, DQuat, DVec3, DVec4, Mat3, Mat4, Quat, UVec4, Vec2, Vec3, Vec4, Vec4Swizzles};

pub fn main() {
    let a = Vec4::new(1.0, 2.0, 3.0, 4.0);
    let b = Vec4::from_array([10.0, 20.0, 30.0, 40.0]);
    let c = a + b * 0.5;
    println!("{} {} {} {}", c.x as i32, c.y as i32, c.z as i32, c.w as i32);
    // Vec4::select: converter parser wall (select reserved), shim provides it; see GLAM-CENSUS.md
    println!("{} {}", a.cmple(b).all() as i32, a.cmpgt(b).any() as i32);
    let mut mask = a.cmplt(Vec4::splat(3.0));
    mask &= a.cmpge(Vec4::splat(2.0));
    println!("{} {}", mask.any() as i32, mask.all() as i32);
    let s = a.wwww() + a.zwzw();
    println!("{} {} {} {}", s.x as i32, s.y as i32, s.z as i32, s.w as i32);
    let t = a.xyz();
    let u = a.xy();
    println!("{} {} {}", t.z as i32, u.y as i32, a.length_squared() as i32);
    println!("{} {}", a.min_element() as i32, a.max_element() as i32);
    let fl = Vec4::new(1.5, -1.5, 2.25, -0.25).floor();
    println!("{} {} {} {}", fl.x as i32, fl.y as i32, fl.z as i32, fl.w as i32);
    let sl = [5.0, 6.0, 7.0, 8.0];
    println!("{}", Vec4::from_slice(&sl).dot(Vec4::ONE) as i32);
    let dv = DVec4::new(1.0, 2.0, 3.0, 4.0) * 2.0 - DVec4::ONE;
    println!("{} {}", dv.w as i32, dv.as_vec4().x as i32);
    let bits = UVec4::splat(0x8000_0000).wrapping_add(UVec4::ONE);
    println!("{} {}", (bits.x >> 31) as i32, (bits & UVec4::splat(1)).x as i32);
    let hash = UVec4::from_array([3, 5, 7, 9]).wrapping_mul(UVec4::splat(2));
    println!("{} {}", hash.z as i32, hash.as_ivec4().w);
    let cell = Vec2::new(2.7, -1.2).floor().as_ivec2();
    let lo = cell - 1;
    let hi = cell + 1;
    println!("{} {} {} {}", lo.x, lo.y, hi.x, hi.y);
    println!("{} {}", Vec2::from_angle(0.0).x as i32, Vec2::from_angle(0.0).y as i32);
    let n = Vec3::ZERO.normalize_or(Vec3::Y);
    println!("{} {}", n.y as i32, Vec3::ZERO.try_normalize().is_none() as i32);
    let r = Vec3::new(1.0, -1.0, 0.0).reflect(Vec3::Y);
    println!("{} {}", r.x as i32, r.y as i32);
    let o = Vec3::X.any_orthonormal_vector();
    println!("{} {}", o.dot(Vec3::X) as i32, o.length() as i32);
    println!("{} {}", Vec3::AXES[2].z as i32, Vec3::NEG_Y.y as i32);
    let from_arr: Vec3 = [1.0, 2.0, 3.0].into();
    println!("{} {}", from_arr[1] as i32, from_arr.as_dvec3().z as i32);
    let q = Quat::IDENTITY.mul_vec3(Vec3::X);
    println!("{} {}", q.x as i32, q.y as i32);
    let half = Quat::from_axis_angle(Vec3::Z, std::f32::consts::PI);
    let turned = half.mul_vec3(Vec3::X);
    println!("{} {}", (turned.x * 1000.0) as i32, (turned.y * 1000.0).abs() as i32);
    let dq = DQuat::from_xyzw(0.0, 0.0, 0.0, 2.0).normalize();
    println!("{}", dq.w as i32);
    let m = Mat3::from_diagonal(Vec3::new(2.0, 3.0, 4.0));
    let mv = m * Vec3::new(1.0, 1.0, 1.0);
    println!("{} {} {}", mv.x as i32, mv.y as i32, mv.z as i32);
    println!("{}", m.determinant() as i32);
    let inv = DMat3::from_diagonal(DVec3::splat(2.0)).inverse();
    println!("{}", (inv.mul_vec3(DVec3::new(4.0, 0.0, 0.0)).x) as i32);
    let rot = DMat3::from_quat(DQuat::IDENTITY);
    println!("{}", rot.mul_vec3(DVec3::new(5.0, 6.0, 7.0)).y as i32);
    let m4 = Mat4::from_cols(Vec4::X, Vec4::Y, Vec4::Z, Vec4::W).transpose();
    println!("{}", m4.mul_vec4(Vec4::new(1.0, 2.0, 3.0, 4.0)).w as i32);
    println!("{}", DVec3::new(3.0, 4.0, 0.0).distance(DVec3::ZERO) as i32);
}
