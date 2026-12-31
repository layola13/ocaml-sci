// Probe 28 (batch 5): type `_` inference positions
// (Vec<_> annotation, collect::<Vec<_>>(), Ok::<_, E>),
// closure ref-tuple parameters (|&(a, b)|), duplicate `_`
// closure parameters, struct/enum pattern `..` rest
// expansion, and tuple-pattern trailing `..`.
pub struct S {
    pub a: i32,
    pub b: i32,
    pub c: i32,
}

pub enum E {
    V { x: i32, y: i32 },
    W,
}

pub fn fallible() -> Result<i32, std::convert::Infallible> {
    Ok::<_, std::convert::Infallible>(7)
}

pub fn main() {
    let xs: Vec<_> = (0..4).map(|i| i * 3).collect();
    let ys = (0..3).collect::<Vec<_>>();
    let pairs = vec![(1, 2), (3, 4)];
    let pair_sum: i32 = pairs.iter().map(|&(a, b)| a + b).sum();
    let ignore_second = |_, _| 5;
    let s = S { a: 1, b: 2, c: 3 };
    let S { a, .. } = s;
    let e = E::V { x: 10, y: 20 };
    let from_enum = match e {
        E::V { x, .. } => x,
        E::W => 0,
    };
    let t = (40, 2, 99);
    let (head, ..) = t;
    println!(
        "{} {} {} {} {} {} {} {:?}",
        xs.len(),
        ys.len(),
        pair_sum,
        ignore_second(1, 2),
        a,
        from_enum,
        head,
        fallible().unwrap()
    );
}
