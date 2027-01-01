// Probe 99: glob import / use-as rename / pub use re-export /
// super::, self::, crate:: paths / raw identifiers r#type,
// r#match, r#fn (inline mods; crate:: assumes this file is the
// crate root, as the probe runner treats it).
pub mod inner {
    pub const BASE: i32 = 40;

    pub fn double(x: i32) -> i32 {
        x * 2
    }

    #[derive(Clone, Copy, Debug, PartialEq)]
    pub struct Widget {
        pub value: i32,
    }

    impl Widget {
        pub fn new(value: i32) -> Self {
            Self { value }
        }
    }

    pub fn via_self() -> i32 {
        self::BASE + 1
    }

    pub mod deep {
        pub fn via_super() -> i32 {
            super::BASE + 2
        }

        pub fn via_crate() -> i32 {
            crate::inner::BASE + 3
        }

        pub fn via_super_super() -> i32 {
            super::super::ROOT_MARK + 4
        }
    }
}

pub const ROOT_MARK: i32 = 100;

pub mod keywords {
    #[derive(Clone, Copy, Debug, PartialEq)]
    pub struct r#type {
        pub r#match: i32,
    }

    impl r#type {
        pub fn new(value: i32) -> Self {
            Self { r#match: value }
        }

        pub fn r#fn(&self) -> i32 {
            self.r#match
        }
    }
}

mod consumer {
    // Glob import: BASE, double, Widget, deep all come in here.
    use super::inner::*;

    pub fn run() -> i32 {
        let w = Widget::new(BASE);
        double(w.value) + deep::via_super()
    }
}

// use-as rename.
use inner::double as twice;
// pub use re-export: Widget is now also a crate-root name.
pub use inner::Widget;
// self:: path in a use, renamed.
use self::inner::BASE as root_base;

pub fn main() {
    println!("{}", consumer::run());
    println!("{}", twice(21));
    let w = Widget::new(5);
    println!("{}", w.value);
    println!("{}", root_base);
    println!("{}", inner::via_self());
    println!("{}", inner::deep::via_super());
    println!("{}", inner::deep::via_crate());
    println!("{}", inner::deep::via_super_super());
    let t = keywords::r#type::new(7);
    println!("{} {}", t.r#match, t.r#fn());
    let r#type = 9;
    println!("{}", r#type);
}
