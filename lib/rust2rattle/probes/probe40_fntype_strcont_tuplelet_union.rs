// Probe 40 (batch 8B): fn pointer types (struct field,
// fn parameter, closure parameter with &Self, let
// annotation, type alias, generic argument, nested,
// no-return, fn-type return), string line continuations
// (plain, format!, byte string; raw string untouched),
// uninitialized tuple let (plain, typed, nested, mut
// binder, split_at_mut assignment shape) and bare
// `union` identifier (let binder + call, method decl +
// call, field named union, shorthand init).
use std::fmt::Write as _;

struct Slow<const N: usize> {
    at: fn(f64) -> [f64; N],
    ends: [[f64; N]; 2],
}

impl<const N: usize> Slow<N> {
    fn new(at: fn(f64) -> [f64; N]) -> Self {
        Self {
            at,
            ends: [[0.0; N]; 2],
        }
    }

    fn get(&self, x: f64) -> f64 {
        (self.at)(x)[0]
    }
}

fn twice(x: f64) -> [f64; 2] {
    [x * 2.0, x]
}

type F = fn(i32) -> i32;

fn inc(v: i32) -> i32 {
    v + 1
}

fn apply(f: F, v: i32) -> i32 {
    f(v)
}

fn apply_nested(f: fn(fn(i32) -> i32, i32) -> i32, v: i32) -> i32 {
    f(inc, v)
}

fn maker() -> fn(i32) -> i32 {
    inc
}

struct Holder {
    base: i32,
}

impl Holder {
    fn scaled(&self, w: i32) -> i32 {
        self.base + w
    }

    fn via(&self, w: i32) -> i32 {
        let passes = |w: i32, share: fn(&Self, i32) -> i32| share(self, w) + 1;
        passes(w, Self::scaled)
    }
}

struct Rect {
    union: i32,
    h: i32,
}

impl Rect {
    fn union(&self, other: &Self) -> Self {
        let union = |a: i32, b: i32| a + b;
        Self {
            union: union(self.union, other.union),
            h: self.h + other.h,
        }
    }
}

fn main() {
    let slow = Slow::<2>::new(twice);
    let g: fn(i32) -> i32 = inc;
    let mut table: Vec<fn(i32) -> i32> = Vec::new();
    table.push(g);
    table.push(g);
    let opt: Option<fn(i32) -> i32> = Some(g);
    let sink: fn(i32) = |v: i32| {
        let _ = v;
    };
    sink(0);
    println!(
        "{} {} {} {} {} {}",
        slow.get(21.0) as i32,
        apply(inc, 41),
        apply_nested(apply, 40),
        maker()(41),
        table[0](41) + table[1](0) + opt.unwrap()(0) - 1,
        Holder { base: 20 }.via(21)
    );

    let joined = "ab\
                  cd";
    let mut buf = String::new();
    let _ = write!(
        buf,
        "x{}y \
         z",
        42
    );
    let bytes = b"ab\
                  cd";
    let raw = r#"a\
b"#;
    println!("{} {} {} {}", joined, buf, bytes.len(), raw.len());

    let (a, b);
    (a, b) = (20, 22);
    let (mut c, d): (i32, i32);
    (c, d) = (a, b);
    c += d;
    let ((e, f), g2);
    ((e, f), g2) = ((1, 2), 39);
    let mut v = vec![1, 2, 3, 4];
    let (items, scratch);
    let mut rest = &mut v[..];
    (items, rest) = rest.split_at_mut(1);
    let items_len = items.len();
    // Rattle's borrow model keeps the split borrows live
    // for the whole scope, so lengths are taken before
    // the next split (the tail length is rest.len() - 2).
    let rest_len = rest.len() - 2;
    (_, scratch) = rest.split_at_mut(2);
    println!(
        "{} {} {} {} {} {}",
        a + b,
        c,
        e + f + g2,
        items_len,
        rest_len,
        scratch.len()
    );

    let union = 20;
    let r = Rect { union, h: 1 };
    let r2 = r.union(&Rect { union: 22, h: 2 });
    println!("{} {}", r2.union, r2.h);
}
