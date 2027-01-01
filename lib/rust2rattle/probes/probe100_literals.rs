// Probe 100: raw byte string br#".."#, char unicode escapes,
// numeric underscores / exponent / hex (also binary/octal),
// byte literals b'x'; C string c".." on the main path (see note
// at its use site: converter may reject it).
pub fn main() {
    // Raw byte string: the quote and backslash are literal bytes.
    let raw: &[u8] = br#"x"y\z"#;
    println!("{} {} {}", raw.len(), raw[1], raw[3]);

    println!("{}", '\u{41}');
    println!("{}", '\u{4e2d}' as u32);
    println!("{}", '\u{1F600}' as u32);

    println!("{}", 1_000_000);
    println!("{} {} {}", 0xFF, 0b1010_1010, 0o17);
    println!("{}", 0xDEAD_BEEF_u32);
    println!("{}", 1.5e3);
    println!("{}", 2.5e-2);
    println!("{}", 1_000.5);
    println!("{}", 1_0e2);

    println!("{} {} {}", b'x', b'\n', b'\x41');

    // NOTE: c".." C-string literal -- the converter may reject
    // this. It is deliberately on the main path: if rejected,
    // the whole probe turns into a negative probe (the main
    // agent decides), rather than hiding it off-path.
    let cs = c"hello";
    println!("{} {}", cs.to_bytes().len(), cs.to_bytes()[0]);
}
