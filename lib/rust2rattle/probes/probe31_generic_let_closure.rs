// Probe 31 (batch 6): generic/assoc call shapes
// (fmt::Formatter<'_> + path-trait Display demangle,
// Fn(args) -> ret bounds in impl/fn generics, impl where
// clause, closure return type, const turbofish
// go::<4>()/walk::<true>(), assoc turbofish
// Vec::<i32>::new()/S::make::<i32>(), qualified
// <[i32]>::len/<i32>::default()), let patterns (let-else
// panic else, let Ok(())/Some(v) without else, let
// &Struct, or-pattern), closure parameter patterns
// (|&&s|, |&[a, b]|, |&&(k, _)|) and assignment as a
// closure body / match arm expression (*v /=, f *= f).
use std::fmt;

pub struct E;

impl fmt::Display for E {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(f, "e")
    }
}

pub struct R<F> {
    pub f: F,
}

impl<F> R<F>
where
    F: Fn(i32) -> i32,
{
    pub fn get(&self, v: i32) -> i32 {
        (self.f)(v)
    }
}

pub fn apply<G: Fn(i32) -> i32 + Copy>(g: G, v: i32) -> i32 {
    g(v)
}

pub struct S;

impl S {
    pub fn go<const N: usize>(&self) -> usize {
        N
    }
    pub fn make<T: Copy>(x: T) -> T {
        x
    }
}

pub fn walk<const B: bool>() -> bool {
    B
}

pub enum Ev {
    A(i32),
    B(i32),
}

pub struct P {
    pub x: i32,
    pub y: i32,
}

pub fn point_sum(p: &P) -> i32 {
    let &P { x, y } = p;
    x + y
}

pub fn need(o: Option<i32>) -> i32 {
    let Some(v) = o else { panic!("none") };
    v
}

pub fn main() {
    let r = R { f: |v: i32| v + 1 };
    let fallible = || -> Result<i32, i32> { Ok(3) };
    let s = S;
    let v = Vec::<i32>::new();
    let a: [&[i32]; 2] = [&[1, 2], &[3]];
    let flags = vec![true, false, true];
    let n = flags.iter().filter(|&&flag| flag).count();
    let arrs = vec![[1, 2], [3, 4]];
    let arr_sum: i32 = arrs.iter().map(|&[x, y]| x + y).sum();
    let pairs = vec![(1, true), (2, false)];
    let taken = pairs.iter().take_while(|&&(k, _)| k < 2).count();
    let mut xs = vec![8.0f32, 9.0];
    xs.iter_mut().for_each(|value| *value /= 2.0);
    let mut f = 3.0f32;
    match Some(false) {
        Some(false) => f *= f,
        _ => f = 0.0,
    }
    let ok_unit: Result<(), i32> = Ok(());
    let Ok(()) = ok_unit;
    let Some(w) = Some(4);
    let e = Ev::B(5);
    let (Ev::A(ev) | Ev::B(ev)) = e;
    println!(
        "{} {} {} {} {} {} {} {} {} {} {} {} {} {:?} {} {} {} {}",
        E,
        r.get(1),
        apply(|v: i32| v * 2, 21),
        fallible().unwrap(),
        s.go::<4>(),
        walk::<true>(),
        v.len(),
        S::make::<i32>(3),
        a.map(<[i32]>::len).iter().sum::<usize>(),
        <i32>::default(),
        n,
        arr_sum,
        taken,
        xs,
        f,
        need(Some(7)),
        w,
        ev + point_sum(&P { x: 1, y: 2 })
    );
}
