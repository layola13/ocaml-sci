// Probe 50 (batch 9A): path-form impl Trait parameter
// (impl fmt::Display, main:213/proof:935), std::arch
// feature detection through a check!-style macro_rules
// (machine:197; runtime /proc/cpuinfo shim, sse2 is in
// the x86_64 baseline), break-with-value as a match arm
// (output:109), if-let tuple pattern with trailing ..
// (mesh:377; the let-pattern rewrite must not eat the
// if-let), &mut [_] inferred slice element (render:1409)
// and tuple patterns with a middle .. in for/let
// (bvh:808; arity is not in the text, the pattern is
// re-emitted verbatim for Rattle).
use std::fmt;

fn context(what: impl fmt::Display) -> String {
    format!("ctx: {what}")
}

macro_rules! check {
    ($detected:ident: $($name:tt)*) => {
        vec![$(std::arch::$detected!($name)),*]
    };
}

fn main() {
    println!("{}", context(42));
    println!("{}", context("word"));

    let found = check!(is_x86_feature_detected: "sse2");
    println!("sse2 {}", found[0]);
    println!("{}", std::arch::is_x86_feature_detected!("sse2"));

    // Scalar break value: a tuple break value converts
    // but the parser's loop-value desugar initializes
    // the slot to 0, so Rattle rejects the tuple
    // assignment (assembly-stage gap, see README).
    let file = loop {
        match Ok::<i32, i32>(7) {
            Ok(file) => break file,
            Err(e) => break e,
        }
    };
    println!("1 {file}");

    let hit: Option<(i32, i32, i32)> = Some((3, 4, 5));
    let mut lift = 0;
    if let Some((t, ..)) = hit {
        lift = t;
    }
    let none: Option<(i32, i32, i32)> = None;
    if let Some((t, ..)) = none {
        lift = t;
    }
    println!("{lift}");

    let mut rows = vec![1, 2, 3];
    let finished: &mut [_] = &mut rows;
    finished[0] = 9;
    println!("{}", rows[0] + rows.len() as i32);

    let jobs = vec![((1, 2), 3, 4, 5, 6, 7), ((8, 9), 10, 11, 12, 13, 14)];
    let mut total = 0;
    for ((at, lane), .., branch) in jobs {
        total += at + lane + branch;
    }
    let (first, .., last) = (20, 21, 22, 23);
    println!("{} {}", total, first + last);
}
