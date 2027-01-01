// Probe 91: unsafe fn (called inside unsafe {}), unsafe {} blocks,
// unsafe impl Send / unsafe impl Sync for a raw-pointer wrapper,
// raw pointer reads/writes: *const T deref read, *mut T deref write.
// Pure Rust shapes only, no extern "C" / FFI.
pub unsafe fn double_raw(p: *const i32) -> i32 {
    unsafe { *p * 2 }
}

pub struct PtrWrapper {
    pub ptr: *const i32,
}

// SAFETY (probe intent): wrapper is only ever read while the pointee
// outlives it in main; these impls exist to exercise the syntax.
unsafe impl Send for PtrWrapper {}
unsafe impl Sync for PtrWrapper {}

fn assert_send_sync<T: Send + Sync>(_: &T) {}

pub fn main() {
    let x: i32 = 21;
    let p: *const i32 = &x;
    // *const read inside an unsafe block.
    let read_back = unsafe { *p };
    println!("{}", read_back);
    // unsafe fn call inside an unsafe block.
    let doubled = unsafe { double_raw(p) };
    println!("{}", doubled);
    // *mut write inside an unsafe block, observed via the variable.
    let mut y: i32 = 1;
    let q: *mut i32 = &mut y;
    unsafe {
        *q = 41;
    }
    println!("{}", y);
    // Raw-pointer wrapper carrying unsafe impl Send + Sync.
    let z: i32 = 7;
    let wrapper = PtrWrapper { ptr: &z };
    assert_send_sync(&wrapper);
    let wrapped = unsafe { *wrapper.ptr };
    println!("{}", wrapped);
    println!("send-sync-ok");
}
