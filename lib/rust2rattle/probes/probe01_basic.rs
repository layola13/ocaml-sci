// Probe 01: struct/enum/impl/trait-impl/let mut/for/while/match/if.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Point {
    pub x: i32,
    pub y: i32,
}

#[derive(Clone, Debug)]
pub enum Shape {
    Circle(i32),
    Rect { w: i32, h: i32 },
    Unit,
}

impl Point {
    pub fn new(x: i32, y: i32) -> Self {
        Self { x, y }
    }
    pub fn len2(&self) -> i32 {
        self.x * self.x + self.y * self.y
    }
    pub fn scale(&mut self, s: i32) {
        self.x *= s;
        self.y *= s;
    }
}

impl std::ops::Add for Point {
    type Output = Self;
    fn add(self, other: Self) -> Self {
        Self { x: self.x + other.x, y: self.y + other.y }
    }
}

pub const MAX: i32 = 10;

fn area(shape: &Shape) -> i32 {
    match shape {
        Shape::Circle(r) => 3 * r * r,
        Shape::Rect { w, h } => w * h,
        Shape::Unit => 1,
    }
}

pub fn main() {
    let mut p = Point::new(3, 4);
    let q = Point { x: 1, y: 2 };
    let r = p + q;
    println!("{} {} {}", r.x, r.y, p.len2());
    p.scale(2);
    println!("{} {}", p.x, p.y);
    let mut total: i64 = 0;
    for i in 0..MAX {
        total += i as i64;
    }
    println!("{}", total);
    let mut n = 5;
    while n > 0 {
        n -= 1;
    }
    println!("{}", n);
    if total > 40 {
        println!("big");
    } else {
        println!("small");
    }
    println!("{}", area(&Shape::Circle(2)));
    println!("{}", area(&Shape::Rect { w: 3, h: 5 }));
    println!("{}", area(&Shape::Unit));
}
