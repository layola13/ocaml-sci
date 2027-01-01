// Probe 94: derive Eq/Hash/Ord/PartialOrd (with Clone/Debug/PartialEq),
// enum derive (variant order, then fields), generic struct derive.
use std::cmp::Ordering;
use std::collections::HashSet;

#[derive(Clone, Debug, PartialEq, Eq, PartialOrd, Ord, Hash)]
pub struct UserKey {
    pub group: i32,
    pub id: i32,
}

#[derive(Clone, Debug, PartialEq, Eq, PartialOrd, Ord, Hash)]
pub enum Priority {
    Low,
    Medium(i32),
    High { level: i32 },
}

#[derive(Clone, Debug, PartialEq, Eq, PartialOrd, Ord, Hash)]
pub struct Pair<T, U> {
    pub first: T,
    pub second: U,
}

pub fn main() {
    // Struct Eq / PartialOrd / Ord: lexicographic by field declaration order.
    let a = UserKey { group: 1, id: 9 };
    let b = UserKey { group: 2, id: 1 };
    let c = UserKey { group: 1, id: 9 };
    println!("{} {} {}", a == c, a != b, a < b);
    println!("{:?} {:?}", a.cmp(&b), b.partial_cmp(&a));
    let mut keys = vec![b.clone(), a.clone(), UserKey { group: 1, id: 3 }];
    keys.sort();
    for k in &keys {
        println!("{}:{}", k.group, k.id);
    }
    // Struct Hash: duplicate insert does not grow the set.
    let mut set = HashSet::new();
    set.insert(a.clone());
    set.insert(c);
    set.insert(b);
    println!("{} {}", set.len(), set.contains(&a));

    // Enum derive: Low < Medium(_) < High{..}, fields break ties within a variant.
    let mut prios = vec![
        Priority::High { level: 1 },
        Priority::Medium(9),
        Priority::Low,
        Priority::Medium(2),
        Priority::High { level: 0 },
    ];
    prios.sort();
    for p in &prios {
        println!("{:?}", p);
    }
    println!(
        "{} {}",
        Priority::Low < Priority::Medium(-100),
        Priority::Medium(100) < Priority::High { level: -100 }
    );
    let mut pset = HashSet::new();
    pset.insert(Priority::Medium(2));
    pset.insert(Priority::Medium(2));
    pset.insert(Priority::Low);
    println!("{} {}", pset.len(), pset.contains(&Priority::Low));

    // Generic struct derive at two instantiations.
    let p1 = Pair { first: 1, second: String::from("b") };
    let p2 = Pair { first: 1, second: String::from("a") };
    let p3 = p1.clone();
    println!("{} {} {:?}", p1 == p3, p2 < p1, p1.cmp(&p2));
    let q1 = Pair { first: 2, second: 1 };
    let q2 = Pair { first: 1, second: 99 };
    println!("{} {:?}", q2 < q1, q1.partial_cmp(&q1));
    let mut pairs = HashSet::new();
    pairs.insert(q1);
    pairs.insert(Pair { first: 2, second: 1 });
    pairs.insert(q2);
    println!("{}", pairs.len());
    println!("{}", Ordering::Less < Ordering::Equal);
}
