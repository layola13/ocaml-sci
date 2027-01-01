// Probe 98: static mut / enum explicit discriminant +
// #[repr(i32)] / struct update syntax (..base) / tuple-struct
// destructuring assignment / associated const (inherent + trait).
pub static mut COUNTER: i32 = 10;

#[repr(i32)]
#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Code {
    Alpha = 10,
    Beta,
    Gamma = 100,
    Delta,
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Config {
    pub a: i32,
    pub b: i32,
    pub c: i32,
}

impl Config {
    pub const DEFAULT_A: i32 = 1;
    pub const DEFAULT_B: i32 = 2;
}

pub trait Limits {
    const LIMIT: i32;
}

impl Limits for Config {
    const LIMIT: i32 = 99;
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Pair(pub i32, pub i32);

pub fn main() {
    // static mut: read, write, read back (copies, no reference taken).
    let before = unsafe { COUNTER };
    unsafe {
        COUNTER += 5;
    }
    let after = unsafe { COUNTER };
    println!("{} {}", before, after);

    // Explicit discriminants; Beta/Delta take the previous value + 1.
    println!(
        "{} {} {} {}",
        Code::Alpha as i32,
        Code::Beta as i32,
        Code::Gamma as i32,
        Code::Delta as i32
    );

    let base = Config {
        a: Config::DEFAULT_A,
        b: Config::DEFAULT_B,
        c: 3,
    };
    let updated = Config { b: 20, ..base };
    println!("{} {} {}", updated.a, updated.b, updated.c);
    // Config is Copy, so base is still usable after ..base.
    println!("{} {} {}", base.a, base.b, base.c);
    println!("{}", Config::LIMIT);

    let pair = Pair(7, 8);
    let Pair(x, y) = pair;
    println!("{} {}", x, y);
    // Destructuring assignment into existing bindings.
    let mut m = 0;
    let mut n = 0;
    Pair(m, n) = Pair(9, 10);
    println!("{} {}", m, n);
    (m, n) = (n, m);
    println!("{} {}", m, n);
}
