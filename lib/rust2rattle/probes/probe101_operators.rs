// Probe 101: Index/IndexMut, Deref (+ deref coercion),
// hand-written Drop (scope-exit and explicit drop order),
// From/Into, iterator chain map/filter/fold/collect.
use std::ops::{Deref, Index, IndexMut};

pub struct Table {
    data: [i32; 4],
}

impl Index<usize> for Table {
    type Output = i32;

    fn index(&self, i: usize) -> &i32 {
        &self.data[i]
    }
}

impl IndexMut<usize> for Table {
    fn index_mut(&mut self, i: usize) -> &mut i32 {
        &mut self.data[i]
    }
}

pub struct IntBox(i32);

impl Deref for IntBox {
    type Target = i32;

    fn deref(&self) -> &i32 {
        &self.0
    }
}

fn show(x: &i32) -> i32 {
    *x + 1
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Celsius(pub i32);

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Fahrenheit(pub i32);

impl From<Celsius> for Fahrenheit {
    fn from(c: Celsius) -> Self {
        Self(c.0 * 9 / 5 + 32)
    }
}

impl From<i32> for Celsius {
    fn from(v: i32) -> Self {
        Self(v)
    }
}

pub struct Guard {
    pub id: i32,
}

impl Drop for Guard {
    fn drop(&mut self) {
        println!("drop {}", self.id);
    }
}

pub fn main() {
    let mut table = Table {
        data: [10, 20, 30, 40],
    };
    println!("{} {}", table[0], table[3]);
    table[1] = 99;
    table[2] += 5;
    println!("{} {}", table[1], table[2]);

    let boxed = IntBox(41);
    println!("{}", *boxed);
    // Deref coercion: &IntBox where &i32 is expected.
    println!("{}", show(&boxed));

    let f = Fahrenheit::from(Celsius(100));
    println!("{}", f.0);
    let c: Celsius = 25.into();
    let f2: Fahrenheit = c.into();
    println!("{} {}", c.0, f2.0);

    let squares: Vec<i32> = (1..=10)
        .filter(|x| x % 2 == 0)
        .map(|x| x * x)
        .collect();
    println!("{:?}", squares);
    println!("{}", squares.len());
    let total = squares.iter().fold(0, |acc, x| acc + *x);
    println!("{}", total);
    let chained: i32 = (1..=5)
        .map(|x| x * 2)
        .filter(|x| *x > 4)
        .fold(0, |acc, x| acc + x);
    println!("{}", chained);

    {
        let _g1 = Guard { id: 1 };
        let _g2 = Guard { id: 2 };
        println!("inside");
    }
    let g3 = Guard { id: 3 };
    drop(g3);
    println!("after");
}
