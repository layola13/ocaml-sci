// Probe 82 (command-face line A): fn-local use hoisting +
// real unix MetadataExt dev/ino.  Zeroing dev/ino made
// every existing file compare as the same file, so
// re-rendering into an existing output directory was
// refused as "outputs ... are the same file".
use std::fs;
use std::path::Path;

fn identity(path: &Path) -> std::io::Result<(u64, u64)> {
    use std::os::unix::fs::MetadataExt;
    fs::metadata(path).map(|found| (found.dev(), found.ino()))
}

pub fn main() {
    fs::write("probe82_a.txt", "a").unwrap();
    fs::write("probe82_b.txt", "b").unwrap();
    let a = identity(Path::new("probe82_a.txt")).unwrap();
    let a2 = identity(Path::new("probe82_a.txt")).unwrap();
    let b = identity(Path::new("probe82_b.txt")).unwrap();
    println!("{} {} {}", a == a2, a != b, a.1 != 0);
}
