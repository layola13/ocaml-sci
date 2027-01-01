// Probe 95: macro_rules fragment specifiers $e:expr / $t:ty / $i:ident /
// $p:pat / $tt:tt, TT-muncher recursion, macro-defining macro and nested
// macro invocation, #[macro_export].

// $e:expr -- bound once, not re-evaluated per use.
macro_rules! twice {
    ($e:expr) => {{
        let v = $e;
        v + v
    }};
}

// $t:ty
macro_rules! default_of {
    ($t:ty) => {
        <$t>::default()
    };
}
macro_rules! vec_of {
    ($t:ty, $e:expr) => {{
        let v: Vec<$t> = vec![$e];
        v
    }};
}

// $i:ident -- defines a binding and a function under the given names.
macro_rules! bind_and_fn {
    ($i:ident, $f:ident, $e:expr) => {
        let $i = $e;
        fn $f() -> i32 {
            7
        }
    };
}

// $p:pat -- pattern supplied by the caller, incl. its binding.
macro_rules! describe {
    ($e:expr, $p:pat) => {
        match $e {
            $p => "hit",
            _ => "miss",
        }
    };
}
// The hit body is a caller-side $e:expr, so it can use the $p:pat binding
// (a macro-body identifier could not: hygiene keeps them apart).
macro_rules! with_pattern {
    ($e:expr, $p:pat, $hit:expr, $miss:expr) => {
        match $e {
            $p => $hit,
            _ => $miss,
        }
    };
}

// $tt:tt -- one token tree at a time; TT muncher recursing on the rest.
macro_rules! count_tt {
    () => {
        0
    };
    ($head:tt $($rest:tt)*) => {
        1 + count_tt!($($rest)*)
    };
}
macro_rules! sum_tt {
    () => {
        0
    };
    ($head:tt) => {
        $head
    };
    ($head:tt + $($rest:tt)*) => {
        $head + sum_tt!($($rest)*)
    };
}
macro_rules! first_tt {
    ($head:tt $($rest:tt)*) => {
        stringify!($head)
    };
}

// Macro within macro: an outer macro that defines an inner macro,
// plus nested invocation of one macro inside another's argument.
macro_rules! make_adder {
    ($name:ident, $n:expr) => {
        macro_rules! $name {
            ($$e:expr) => {
                $$e + $n
            };
        }
    };
}
macro_rules! inc {
    ($e:expr) => {
        $e + 1
    };
}
macro_rules! double {
    ($e:expr) => {
        2 * ($e)
    };
}

#[macro_export]
macro_rules! exported_answer {
    () => {
        42
    };
    ($e:expr) => {
        $e + 42
    };
}

pub fn main() {
    println!("{}", twice!(3 + 4));
    let n: i32 = default_of!(i32);
    let s: String = default_of!(String);
    let flag: bool = default_of!(bool);
    println!("{} {} {}", n, s.len(), flag);
    let v = vec_of!(i64, 5);
    println!("{} {}", v.len(), v[0]);

    bind_and_fn!(seven_val, seven_fn, 70);
    println!("{} {}", seven_val, seven_fn());

    println!("{}", describe!(Some(3), Some(_)));
    println!("{}", describe!(None::<i32>, Some(_)));
    println!("{}", with_pattern!(Some(9), Some(v), v, 0));
    println!("{}", with_pattern!(None::<i32>, Some(v), v, 0));

    println!("{}", count_tt!());
    println!("{}", count_tt!(a b c d));
    println!("{}", count_tt!((1 + 2) [3] x));
    println!("{}", sum_tt!(1 + 2 + 3 + 4));
    println!("{}", sum_tt!(10));
    println!("{}", first_tt!(hello world));

    make_adder!(add_five, 5);
    println!("{}", add_five!(10));
    println!("{}", double!(inc!(3)));

    println!("{}", crate::exported_answer!());
    println!("{}", crate::exported_answer!(8));
}
