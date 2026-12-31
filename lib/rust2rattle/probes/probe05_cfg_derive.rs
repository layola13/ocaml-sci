// Probe 05: cfg(test) stripping, derive registration,
// type alias, const.
pub type Meters = f64;

#[derive(Clone, Copy, Debug, PartialEq, Default)]
pub struct Vec1 {
    pub x: Meters,
}

pub const ORIGIN: Vec1 = Vec1 { x: 0.0 };

pub fn main() {
    let a = Vec1 { x: 2.5 };
    let b = ORIGIN;
    println!("{}", ((a.x + b.x) * 2.0) as i32);
}

#[cfg(test)]
mod tests {
    #[test]
    fn it_works() {
        assert_eq!(2 + 2, 4);
    }
}
