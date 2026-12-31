// Probe 20 (batch 2): cfg evaluation (default features:
// wgpu/adult-motion off, unix/x86_64, release), cfg! folding,
// repr/non_exhaustive/inline/cold/track_caller/allow/default
// attribute re-emit, pub(crate) visibility, const fn.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
#[repr(u8)]
pub enum Visibility {
    Unknown = 0,
    Outside = 64,
    Visible = 255,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Default)]
pub enum Mode {
    #[default]
    Fast,
    Slow,
}

#[derive(Debug, Clone, Copy)]
#[non_exhaustive]
pub struct Field {
    pub width: u32,
    pub(crate) secret: u32,
}

#[derive(Debug, Clone, Copy)]
#[repr(C, align(64))]
struct Node {
    links: [u32; 4],
}

#[cfg(feature = "wgpu")]
fn gpu_only() -> i32 {
    999
}

#[cfg(not(feature = "wgpu"))]
fn cpu_path() -> i32 {
    10
}

#[cfg(unix)]
fn unix_path() -> i32 {
    20
}

#[cfg(not(unix))]
fn unix_path() -> i32 {
    999
}

#[cfg(all(unix, target_arch = "x86_64", not(feature = "adult-motion")))]
fn target_path() -> i32 {
    30
}

#[cfg(any(windows, feature = "wgpu"))]
fn never_path() -> i32 {
    999
}

#[cfg_attr(unix, inline)]
fn attr_path(x: i32) -> i32 {
    x + 1
}

#[inline(always)]
pub(crate) const fn doubled(x: i32) -> i32 {
    x * 2
}

#[cold]
fn cold_path() -> i32 {
    3
}

#[track_caller]
fn tracked() -> i32 {
    4
}

#[allow(clippy::too_many_arguments)]
fn allowed(a: i32) -> i32 {
    a
}

pub fn main() {
    let v = Visibility::Visible;
    println!("{}", v as u8);
    println!("{}", Visibility::Outside as u8);
    println!("{:?}", Mode::default());
    let f = Field { width: 7, secret: 8 };
    println!("{} {}", f.width, f.secret);
    let node = Node { links: [1, 2, 3, 4] };
    println!("{}", node.links[2]);
    println!("{} {} {}", cpu_path(), unix_path(), target_path());
    println!("{}", attr_path(1));
    println!("{} {} {} {}", doubled(21), cold_path(), tracked(), allowed(5));
    println!("{} {} {}", cfg!(unix), cfg!(windows), cfg!(feature = "wgpu"));
    #[cfg(feature = "wgpu")]
    println!("gpu");
    #[cfg(not(feature = "wgpu"))]
    println!("cpu");
}
