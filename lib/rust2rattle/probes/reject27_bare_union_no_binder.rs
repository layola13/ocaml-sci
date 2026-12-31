// Negative probe (batch 8B): a bare `union` call with no
// local binder in the file (free fn named union) must fail
// loudly instead of being renamed to an undefined name.
fn main() {
    println!("{}", union(20, 22));
}
