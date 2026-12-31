// Probe 22 (batch 3): write!/writeln!/format!/print!/println!/
// assert!/assert_eq!/assert_ne!/debug_assert!/panic!/todo!/
// unimplemented!/unreachable!/vec!/matches!/format_args!
use std::fmt::Write as _;

fn show(args: std::fmt::Arguments) {
    println!("{}", args);
}

pub fn main() {
    let mut s = String::new();
    write!(s, "x{}", 1).unwrap();
    writeln!(s, "y").unwrap();
    print!("p");
    println!("q{}", 2);
    eprintln!("e{}", 3);
    let axis = 4;
    println!("{}", format!("axis {axis}"));
    show(format_args!("args {axis}"));
    assert!(axis == 4, "axis is {}", axis);
    assert_eq!(axis, 4);
    assert_eq!(axis, 4, "axis {}", axis);
    assert_ne!(axis, 5);
    debug_assert!(axis > 0);
    debug_assert_eq!(axis, 4);
    debug_assert_ne!(axis, 5);
    let v = vec![1, 2, 3];
    let w = vec![7; 2];
    println!("{} {} {}", s, v.len(), w[1]);
    let opt = Some(9);
    println!("{}", matches!(opt, Some(_)));
    if axis == 999 {
        panic!("boom {}", axis);
    }
    if axis == 998 {
        todo!("later");
    }
    if axis == 997 {
        unimplemented!();
    }
    let picked = if axis == 4 { 10 } else { unreachable!("axis") };
    println!("{}", picked);
}
