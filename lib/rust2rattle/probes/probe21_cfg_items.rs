// Probe 21 (batch 2): cfg on struct field, struct-init field,
// let statement, block statement and tail expression.
#[derive(Clone, Copy)]
pub struct Job {
    pub width: u32,
    #[cfg(feature = "wgpu")]
    pub gpu: Option<bool>,
}

fn tail() -> i32 {
    #[cfg(feature = "wgpu")]
    {
        999
    }
    #[cfg(not(feature = "wgpu"))]
    42
}

pub fn main() {
    let job = Job {
        width: 3,
        #[cfg(feature = "wgpu")]
        gpu: None,
    };
    #[cfg(feature = "wgpu")]
    let extra = 999;
    #[cfg(unix)]
    let kept = 1;
    println!("{} {} {}", job.width, tail(), kept);
}
