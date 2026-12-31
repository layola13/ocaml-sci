// Probe 32 (batch 7): self-reference use
// (use symplect3d::inner::.. mapped to crate::, path
// symplect3d::inner::value()), array length const
// expressions / cross-module const ([0; 3 * BLOCK],
// [i32; BLOCK + 1] field, &[[u32; N]] const-generic
// length, [points; N] repeat), Box<dyn multi-bound>
// (Box<dyn T + Send>, Box<dyn T + 'a>) and const generic
// type arguments (Batch<4> field, Table<3, 65536>).
pub mod inner {
    pub const BLOCK: usize = 4;
    pub fn value() -> i32 {
        42
    }
}

use symplect3d::inner::{value, BLOCK};

pub trait T {
    fn get(&self) -> i32;
}

pub struct S;

impl T for S {
    fn get(&self) -> i32 {
        3
    }
}

pub fn take_send(b: Box<dyn T + Send>) -> i32 {
    b.get()
}

pub fn take_lifetime<'a>(b: Box<dyn T + 'a>) -> i32 {
    b.get()
}

pub struct Batch<const N: usize> {
    pub data: [i32; N],
}

impl<const N: usize> Batch<N> {
    pub fn len(&self) -> usize {
        N
    }
}

pub struct Table<const A: usize, const B: usize> {
    pub data: [i32; A],
}

pub struct Memo {
    pub body: Batch<4>,
    pub detail: Batch<2>,
    pub table: Table<3, 65536>,
    pub rgb: [i32; BLOCK + 1],
}

pub fn rows<const N: usize>(a: &[[u32; N]]) -> usize {
    let points = [7; N];
    a.len() + points.len()
}

pub fn main() {
    let rgb = [0; 3 * BLOCK];
    let terms = [0.0f64; 2 + 1];
    let memo = Memo {
        body: Batch { data: [1, 2, 3, 4] },
        detail: Batch { data: [5, 6] },
        table: Table { data: [7, 8, 9] },
        rgb: [0; BLOCK + 1],
    };
    println!(
        "{} {} {} {} {} {} {} {} {} {}",
        value(),
        symplect3d::inner::value(),
        rgb.len(),
        terms.len(),
        memo.body.len() + memo.detail.len() + memo.table.data.len() + memo.rgb.len(),
        rows(&[[1, 2], [3, 4]]),
        take_send(Box::new(S)),
        take_lifetime(Box::new(S)),
        BLOCK,
        memo.body.data[3]
    );
}
