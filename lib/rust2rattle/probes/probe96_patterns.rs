// Probe 96: let-chains (edition 2024), slice patterns [first, .., last],
// inclusive ranges 1..=9, or-patterns, match guards with @ bindings.

fn classify(n: i32) -> &'static str {
    match n {
        1..=9 => "single",
        10..=99 => "double",
        _ => "other",
    }
}

fn digit_word(n: i32) -> &'static str {
    match n {
        0 | 1 => "low",
        2 | 3 | 4 => "mid",
        5..=9 => "high",
        _ => "out",
    }
}

// Guard + @ binding: the whole value is bound while a subpattern matches.
fn describe_opt(v: Option<i32>) -> String {
    match v {
        Some(n @ 1..=9) if n % 2 == 0 => format!("even digit {}", n),
        Some(n @ 1..=9) => format!("odd digit {}", n),
        Some(n @ 10..=99) if n % 10 == 0 => format!("round {}", n),
        Some(n) => format!("some {}", n),
        None => String::from("none"),
    }
}

fn slice_sum_kind(s: &[i32]) -> String {
    match s {
        [] => String::from("empty"),
        [only] => format!("one {}", only),
        [first, .., last] => format!("ends {}+{}={}", first, last, first + last),
    }
}

pub fn main() {
    // Let-chains: let + boolean + let in one condition.
    let a = Some(3);
    let b = Some(4);
    if let Some(x) = a && x > 2 && let Some(y) = b {
        println!("chain {} {}", x, y);
    } else {
        println!("no chain");
    }
    let c: Option<i32> = None;
    if let Some(x) = a && let Some(y) = c {
        println!("bad {} {}", x, y);
    } else {
        println!("chain miss");
    }
    // Let-chain in while: stop at the first non-positive value.
    let mut it = vec![5, 3, 0, 7].into_iter();
    let mut total = 0;
    while let Some(v) = it.next() && v > 0 {
        total += v;
    }
    println!("{}", total);

    // Slice patterns.
    println!("{}", slice_sum_kind(&[]));
    println!("{}", slice_sum_kind(&[8]));
    println!("{}", slice_sum_kind(&[1, 2, 3, 4]));
    println!("{}", slice_sum_kind(&[10, 20]));
    let arr = [1, 2, 3, 4, 5];
    if let [first, second, ..] = arr {
        println!("head {} {}", first, second);
    }
    if let [.., last] = arr {
        println!("tail {}", last);
    }
    match &arr[..] {
        [1, rest @ ..] => println!("rest {}", rest.len()),
        _ => println!("no rest"),
    }

    // Inclusive ranges, incl. char range and both endpoints.
    for n in [0, 1, 9, 10, 99, 100] {
        println!("{} {}", n, classify(n));
    }
    for ch in ['a', 'z', 'A', '0'] {
        let kind = match ch {
            'a'..='z' => "lower",
            'A'..='Z' => "upper",
            '0'..='9' => "digit",
            _ => "other",
        };
        println!("{} {}", ch, kind);
    }

    // Or-patterns: literals, inside Some, and enum variants.
    for n in [0, 1, 3, 7, 42] {
        println!("{} {}", n, digit_word(n));
    }
    for v in [Some(1), Some(2), Some(3), None] {
        let kind = match v {
            Some(1 | 2) => "one-two",
            Some(_) => "some",
            None => "none",
        };
        println!("{}", kind);
    }

    // Guard + @ binding (guard failure falls through to the next arm).
    for v in [Some(4), Some(5), Some(30), Some(33), Some(100), None] {
        println!("{}", describe_opt(v));
    }
    // @ binding a subpattern of a tuple.
    let pair = (Some(6), 1);
    match pair {
        (Some(n @ 1..=9), m) if n > m => println!("pair {} {}", n, m),
        _ => println!("pair other"),
    }
}
