// Probe 97: labeled loop/for/while with break values and continue-to-label,
// while-let, for-loop destructuring, move closures.

pub fn main() {
    // Labeled loop: break with a value out of the outer loop.
    let found = 'search: loop {
        let mut i = 0;
        loop {
            i += 1;
            if i == 3 {
                break 'search i * 10;
            }
        }
    };
    println!("{}", found);

    // Labeled for: continue the outer loop, skipping the rest of the row.
    let mut hits = 0;
    'rows: for row in 0..3 {
        for col in 0..3 {
            if col == row {
                continue 'rows;
            }
            hits += 1;
        }
    }
    println!("{}", hits);

    // Labeled while: break the outer loop from an inner loop
    // (break values are loop-only, so this break carries no value).
    let mut n = 0;
    let mut steps = 0;
    'outer: while n < 10 {
        n += 1;
        loop {
            if n == 4 {
                break 'outer;
            }
            break;
        }
        steps += 1;
    }
    println!("{} {}", n, steps);

    // Plain loop break value (no label).
    let mut m = 1;
    let doubled = loop {
        m *= 2;
        if m > 50 {
            break m;
        }
    };
    println!("{}", doubled);

    // While-let: drain a stack, then walk an iterator of Options.
    let mut stack = vec![1, 2, 3];
    let mut popped = 0;
    while let Some(v) = stack.pop() {
        popped += v;
    }
    println!("{} {}", popped, stack.len());
    let mut it = vec![Some(5), Some(6), None, Some(7)].into_iter();
    let mut seen = 0;
    while let Some(Some(v)) = it.next() {
        seen += v;
    }
    println!("{}", seen);

    // For destructuring: tuples, nested tuples, references, enumerate.
    let points = [(1, 2), (3, 4), (5, 6)];
    let mut sum = 0;
    for (x, y) in points {
        sum += x * y;
    }
    println!("{}", sum);
    for (name, (score, bonus)) in [("a", (10, 1)), ("b", (20, 2))] {
        println!("{} {}", name, score + bonus);
    }
    let mut ref_sum = 0;
    for &v in &[7, 8, 9] {
        ref_sum += v;
    }
    println!("{}", ref_sum);
    for (i, v) in [100, 200].iter().enumerate() {
        println!("{} {}", i, v);
    }

    // Move closures: capture by value, outlive the defining scope's binding.
    let base = 10;
    let add_base = move |x: i32| x + base;
    println!("{} {}", add_base(1), add_base(2));
    let greeting = String::from("hi");
    let greet = move |name: &str| format!("{} {}", greeting, name);
    println!("{}", greet("bob"));
    // Move closure with mutable captured state (FnMut).
    let mut counter = 0;
    let mut next = move || {
        counter += 1;
        counter
    };
    println!("{} {} {}", next(), next(), next());
    // Move closure returning another move closure.
    let make_adder = move |n: i32| move |x: i32| x + n;
    let add_three = make_adder(3);
    println!("{} {}", add_three(5), make_adder(10)(1));
}
