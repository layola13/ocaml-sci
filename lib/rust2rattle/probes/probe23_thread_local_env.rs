// Probe 23 (batch 3): thread_local! extraction/hoist,
// env!/option_env! folding, cross-file any! injection.
use std::cell::RefCell;

thread_local! {
    static COUNT: RefCell<i32> = const { RefCell::new(0) };
}

#[derive(Clone, Copy)]
struct Mask {
    a: bool,
    b: bool,
}

impl Mask {
    fn any(self) -> bool {
        self.a || self.b
    }
}

fn bump() -> i32 {
    thread_local! {
        static LOCAL: RefCell<i32> = const { RefCell::new(10) };
    }
    LOCAL.with(|c| {
        let v = *c.borrow() + 1;
        c.replace(v);
        v
    })
}

pub fn main() {
    COUNT.with(|c| c.replace(1));
    println!("{}", COUNT.with(|c| *c.borrow()));
    println!("{}", bump());
    println!("{} {}", env!("CARGO_PKG_NAME"), env!("CARGO_PKG_VERSION"));
    println!("{:?}", option_env!("SYMPLECT3D_GIT_COMMIT"));
    let m = Mask { a: false, b: true };
    println!("{}", any!(m));
}
