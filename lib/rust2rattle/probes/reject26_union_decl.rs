// Negative probe (batch 8B): union type declarations are
// not supported; conversion must fail loudly, never rename
// the declaration into a struct.
union U {
    a: i32,
    b: u32,
}

fn main() {
    println!("no");
}
