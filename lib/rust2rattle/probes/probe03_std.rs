// Probe 03: String/format!/Vec/Option/Result/? mapping.
fn checked_div(a: i32, b: i32) -> Result<i32, String> {
    if b == 0 {
        Err(String::from("div by zero"))
    } else {
        Ok(a / b)
    }
}

fn run() -> Result<i32, String> {
    let q = checked_div(20, 4)?;
    Ok(q + 1)
}

pub fn main() {
    let mut v: Vec<i32> = Vec::new();
    v.push(10);
    v.push(20);
    v.push(30);
    let mut sum = 0;
    for i in 0..3 {
        sum += v[i as usize];
    }
    println!("{} {}", sum, v.len());
    let s = format!("sum={}", sum);
    println!("{}", s);
    let opt: Option<i32> = Some(7);
    match opt {
        Some(x) => println!("{}", x),
        None => println!("none"),
    }
    let none: Option<i32> = None;
    match none {
        Some(x) => println!("{}", x),
        None => println!("none"),
    }
    match run() {
        Ok(x) => println!("{}", x),
        Err(e) => println!("{}", e),
    }
    match checked_div(1, 0) {
        Ok(x) => println!("{}", x),
        Err(e) => println!("{}", e),
    }
}
