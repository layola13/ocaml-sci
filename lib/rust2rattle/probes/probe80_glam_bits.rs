// Probe 80: glam shim bit audit (8 registered items in
// shims/GLAM-CENSUS.md).  Expected values are the glam 0.30
// formula results recomputed in python (f32/f64 rounding per
// operation, platform libm for sin_cos); outputs are raw bits
// so 1-ulp differences fail.  Several vectors were chosen
// where the pre-audit shim formula differed in the last ulp.
pub mod glam;

use glam::{DMat3, DQuat, DVec3, DVec4, Mat3, Quat, Vec2, Vec3, Vec4};

pub fn main() {
    // 1. normalize: reciprocal multiply, rcp guard
    let n = Vec3::new(-3.523, -6.983, 3.019).normalize();
    println!("{} {} {}", n.x.to_bits(), n.y.to_bits(), n.z.to_bits());
    let dn = DVec3::new(-3.717, 1.711, -0.936).normalize();
    println!("{} {} {}", dn.x.to_bits(), dn.y.to_bits(), dn.z.to_bits());
    let z = Vec3::INFINITY.normalize_or_zero();
    println!("{} {} {}", z.x.to_bits(), z.y.to_bits(), z.z.to_bits());
    println!("{}", Vec3::ZERO.try_normalize().is_none());
    println!("{}", Vec3::new(3.0, 4.0, 0.0).normalize_or(Vec3::X).x.to_bits());
    // 2. dot summation order: Vec4/Quat (x+z)+(y+w), others left
    println!("{}", Vec4::new(-81.857, -15.096, 65.37, -75.24)
        .dot(Vec4::new(-55.352, 25.487, 89.542, 15.421)).to_bits());
    println!("{}", Vec3::new(1.5, -2.25, 3.125).dot(Vec3::new(-0.75, 4.5, 2.0)).to_bits());
    println!("{}", DVec4::new(1.5, -2.25, 3.125, -0.5)
        .dot(DVec4::new(-0.75, 4.5, 2.0, 8.25)).to_bits());
    // 3. sin_cos pairing
    let a = Vec2::from_angle(0.7);
    println!("{} {}", a.x.to_bits(), a.y.to_bits());
    let q = Quat::from_rotation_z(1.1);
    println!("{} {}", q.z.to_bits(), q.w.to_bits());
    let q2 = Quat::from_axis_angle(Vec3::new(0.36, 0.48, 0.8), 0.7);
    println!("{} {} {} {}", q2.x.to_bits(), q2.y.to_bits(), q2.z.to_bits(), q2.w.to_bits());
    let dq = DQuat::from_rotation_x(0.7);
    println!("{} {}", dq.x.to_bits(), dq.w.to_bits());
    // 4. any_orthonormal_vector: Pixar form
    let o = Vec3::new(0.36, 0.48, 0.8).any_orthonormal_vector();
    println!("{} {} {}", o.x.to_bits(), o.y.to_bits(), o.z.to_bits());
    let od = DVec3::new(0.36, 0.48, -0.8).any_orthonormal_vector();
    println!("{} {} {}", od.x.to_bits(), od.y.to_bits(), od.z.to_bits());
    // 5. Mat3 determinant / inverse order
    let m = Mat3::from_cols(
        Vec3::new(-0.62, 2.858, -2.721),
        Vec3::new(2.151, -1.262, -2.134),
        Vec3::new(-2.293, -1.149, 1.897),
    );
    println!("{}", m.determinant().to_bits());
    let inv = m.inverse();
    println!("{} {} {}", inv.x_axis.x.to_bits(), inv.x_axis.y.to_bits(), inv.x_axis.z.to_bits());
    println!("{} {} {}", inv.y_axis.x.to_bits(), inv.y_axis.y.to_bits(), inv.y_axis.z.to_bits());
    println!("{} {} {}", inv.z_axis.x.to_bits(), inv.z_axis.y.to_bits(), inv.z_axis.z.to_bits());
    let dm = DMat3::from_cols(
        DVec3::new(-0.62, 2.858, -2.721),
        DVec3::new(2.151, -1.262, -2.134),
        DVec3::new(-2.293, -1.149, 1.897),
    );
    println!("{}", dm.determinant().to_bits());
    // 6. Quat mul_vec3 / from_quat / inverse / normalize
    let r = Quat::from_xyzw(-0.639, 0.163, 0.278, -0.255)
        .mul_vec3(Vec3::new(0.477, -4.372, -4.404));
    println!("{} {} {}", r.x.to_bits(), r.y.to_bits(), r.z.to_bits());
    let fm = Mat3::from_quat(Quat::from_xyzw(0.123, -0.456, 0.789, 0.321));
    println!("{} {} {}", fm.x_axis.x.to_bits(), fm.x_axis.y.to_bits(), fm.x_axis.z.to_bits());
    println!("{} {} {}", fm.y_axis.x.to_bits(), fm.y_axis.y.to_bits(), fm.y_axis.z.to_bits());
    println!("{} {} {}", fm.z_axis.x.to_bits(), fm.z_axis.y.to_bits(), fm.z_axis.z.to_bits());
    let qi = Quat::from_xyzw(0.5, -0.25, 0.125, 2.0).inverse();
    println!("{} {} {} {}", qi.x.to_bits(), qi.y.to_bits(), qi.z.to_bits(), qi.w.to_bits());
    let qn = Quat::from_xyzw(-3.523, -6.983, 3.019, 1.5).normalize();
    println!("{} {} {} {}", qn.x.to_bits(), qn.y.to_bits(), qn.z.to_bits(), qn.w.to_bits());
    // 7. min/max/clamp NaN + signed zero (glam if-form)
    let mn = Vec3::new(f32::NAN, 1.0, -0.0).min(Vec3::new(2.0, f32::NAN, 0.0));
    println!("{} {} {}", mn.x.to_bits(), mn.y.is_nan(), mn.z.to_bits());
    let mx = Vec3::new(f32::NAN, 1.0, -0.0).max(Vec3::new(2.0, f32::NAN, 0.0));
    println!("{} {} {}", mx.x.to_bits(), mx.y.is_nan(), mx.z.to_bits());
    let cl = Vec3::new(f32::NAN, 5.0, -5.0).clamp(Vec3::ZERO, Vec3::ONE);
    println!("{} {} {}", cl.x.is_nan(), cl.y.to_bits(), cl.z.to_bits());
    println!("{} {}", Vec3::new(f32::NAN, 1.0, 2.0).min_element().to_bits(),
        Vec3::new(1.0, 2.0, f32::NAN).max_element().is_nan());
    // 8. is_normalized threshold 2e-4 on length_squared
    println!("{} {}", Vec3::new(1.000075, 0.0, 0.0).is_normalized(),
        Vec3::new(1.0002, 0.0, 0.0).is_normalized());
    println!("{} {}", DVec3::new(1.000075, 0.0, 0.0).is_normalized(),
        Quat::from_xyzw(1.000075, 0.0, 0.0, 0.0).is_normalized());
}
