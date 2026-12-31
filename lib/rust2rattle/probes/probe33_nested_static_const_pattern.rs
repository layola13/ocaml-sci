// Probe 33 (batch 8): nested fn hoisting (generic +
// #[inline(always)] + sibling call), fn-local static
// hoisting (duplicate names in two fns, array-of-OnceLock
// const-repeat initializer), module static, const block
// expressions (value position, array repeat, const decl),
// match pattern residuals (bare struct pattern with a
// literal field guard falling through, rename binder,
// enum field subpattern, Some(&v) with guard, ref binder)
// and if-let struct / ref patterns.
use std::cell::Cell;
use std::sync::OnceLock;

static MODULE_TABLE: OnceLock<i32> = OnceLock::new();

const LIMIT: i32 = const { 40 + 2 };

struct Pair {
    x: i32,
    y: i32,
}

struct Wrap {
    v: Option<i32>,
    w: i32,
}

fn load_sum(v: &[f32]) -> f32 {
    fn load<const N: usize>(v: &[f32], at: usize) -> [f32; N] {
        let v = &v[at..at + N];
        std::array::from_fn(|l| v[l])
    }
    let a = load::<2>(v, 0);
    a[0] + a[1]
}

fn second_sum(v: &[i32]) -> i32 {
    #[inline(always)]
    fn second(v: &[i32], k: usize) -> i32 {
        v[k - 1] + v[k + 1]
    }
    fn twice(v: &[i32]) -> i32 {
        second(v, 1) + second(v, 1)
    }
    twice(v)
}

fn table_a() -> i32 {
    static TABLE: OnceLock<i32> = OnceLock::new();
    *TABLE.get_or_init(|| 20)
}

fn table_b() -> i32 {
    static TABLE: OnceLock<i32> = OnceLock::new();
    *TABLE.get_or_init(|| 22)
}

fn slices() -> i32 {
    static SLICES: [OnceLock<i32>; 2] = [const { OnceLock::new() }; 2];
    *SLICES[1].get_or_init(|| 7)
}

fn classify(p: Pair) -> i32 {
    match p {
        Pair { x: 42, y } => y,
        Pair { x: gx, .. } => gx,
    }
}

fn unwrap_wrap(s: Wrap) -> i32 {
    match s {
        Wrap { v: Some(x), w } => x + w,
        Wrap { w, .. } => w,
    }
}

fn ref_match(o: &Option<i32>) -> i32 {
    match o {
        Some(&v) if v > 40 => v,
        Some(&v) => v + 1,
        None => 0,
    }
}

fn ref_binder(o: Option<i32>) -> i32 {
    match o {
        Some(ref v) => *v,
        None => 0,
    }
}

fn if_let_shapes(p: &Pair, o: &Option<i32>) -> i32 {
    let a = if let Pair { x, .. } = p { *x } else { 0 };
    let b = if let Some(&v) = o { v } else { 0 };
    a + b
}

fn main() {
    println!("{}", load_sum(&[20.0, 22.0]) as i32);
    println!("{}", second_sum(&[20, 0, 22]) / 2);
    println!("{}", table_a() + table_b());
    println!("{}", slices());
    println!("{}", *MODULE_TABLE.get_or_init(|| 9));
    println!("{}", LIMIT + const { 0 });
    let cells = [const { Cell::new(0) }; 3];
    cells[1].set(42);
    println!("{} {}", cells[0].get(), cells[1].get());
    println!("{} {}", classify(Pair { x: 42, y: 1 }), classify(Pair { x: 2, y: 9 }));
    println!("{} {}", unwrap_wrap(Wrap { v: Some(20), w: 22 }), unwrap_wrap(Wrap { v: None, w: 3 }));
    println!("{} {} {}", ref_match(&Some(42)), ref_match(&Some(1)), ref_match(&None));
    println!("{}", ref_binder(Some(42)));
    println!("{}", if_let_shapes(&Pair { x: 20, y: 0 }, &Some(22)));
}
