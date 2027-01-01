// Probe 92: explicit lifetime parameters on fns (shared 'a return,
// outlives bound 'a: 'b in where clause), struct lifetime parameter
// with impl<'a> block, HRTB bound for<'a> Fn(&'a T) -> T,
// associated type with lifetime bound (type Item<'a> where Self: 'a).
pub fn longest<'a>(a: &'a str, b: &'a str) -> &'a str {
    if a.len() >= b.len() {
        a
    } else {
        b
    }
}

pub fn echo_first<'a, 'b>(a: &'a str, _b: &'b str) -> &'a str
where
    'a: 'b,
{
    a
}

pub struct Borrowed<'a> {
    pub text: &'a str,
    pub n: i32,
}

impl<'a> Borrowed<'a> {
    pub fn text(&self) -> &'a str {
        self.text
    }
    pub fn n(&self) -> i32 {
        self.n
    }
}

// Higher-ranked trait bound: f must work for any lifetime 'a.
pub fn apply_hrtb<F>(f: F) -> i32
where
    F: for<'a> Fn(&'a i32) -> i32,
{
    let local = 40;
    f(&local)
}

pub trait Lending {
    type Item<'a>
    where
        Self: 'a;
    fn lend<'a>(&'a self) -> Self::Item<'a>;
}

pub struct Holder {
    pub value: i32,
}

impl Lending for Holder {
    type Item<'a> = &'a i32;
    fn lend<'a>(&'a self) -> Self::Item<'a> {
        &self.value
    }
}

pub fn main() {
    println!("{}", longest("hi", "longer"));
    println!("{}", echo_first("first", "second"));
    let borrowed = Borrowed { text: "borrowed", n: 10 };
    println!("{} {}", borrowed.text(), borrowed.n());
    println!("{}", apply_hrtb(|v: &i32| *v + 2));
    let holder = Holder { value: 99 };
    println!("{}", holder.lend());
}
