// Probe 25 (batch 4): unit/tuple structs, generic struct
// bound, From impl, mut parameter, associated const.
#[derive(Debug, Clone, Copy, Default)]
pub struct Marker;

#[derive(Debug, Clone, Copy)]
pub struct Wrap(pub i32);

#[derive(Debug, Clone, Copy)]
struct Holder<T: Clone> {
    value: T,
}

impl<T: Clone> Holder<T> {
    fn get(&self) -> T {
        self.value.clone()
    }
}

#[derive(Debug, Clone, PartialEq)]
struct Json(String);

impl From<bool> for Json {
    fn from(value: bool) -> Self {
        Self(value.to_string())
    }
}

trait Limits {
    const MAX: i32;
    fn capped(&self, x: i32) -> i32 {
        if x > Self::MAX {
            Self::MAX
        } else {
            x
        }
    }
}

#[derive(Clone, Copy)]
struct Cap;

impl Limits for Cap {
    const MAX: i32 = 10;
}

fn bump(mut x: i32) -> i32 {
    x += 1;
    x
}

pub fn main() {
    let _m = Marker;
    let w = Wrap(7);
    println!("{}", w.0);
    let h = Holder { value: 9 };
    println!("{}", h.get());
    let j: Json = true.into();
    println!("{}", j.0);
    println!("{}", Cap.capped(99));
    println!("{}", bump(1));
}
