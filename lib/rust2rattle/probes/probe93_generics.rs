// Probe 93: GAT (generic associated type type Iter<'a> where Self: 'a
// returning a slice iterator), const generic parameter with default
// (struct Buffer<const N: usize = 4>) plus a const-generic fn,
// blanket impl (impl<T> Double for T where ..), and
// dyn Trait + Send + Sync trait objects (Box<dyn ..> and &dyn ..).
pub trait Container {
    type Iter<'a>
    where
        Self: 'a;
    fn iter<'a>(&'a self) -> Self::Iter<'a>;
}

pub struct Triple {
    pub data: [i32; 3],
}

impl Container for Triple {
    type Iter<'a> = std::slice::Iter<'a, i32>;
    fn iter<'a>(&'a self) -> Self::Iter<'a> {
        self.data.iter()
    }
}

pub struct Buffer<const N: usize = 4> {
    pub data: [i32; N],
}

impl<const N: usize> Buffer<N> {
    pub fn len(&self) -> usize {
        N
    }
    pub fn sum(&self) -> i32 {
        let mut total = 0;
        let mut i = 0;
        while i < N {
            total += self.data[i];
            i += 1;
        }
        total
    }
}

pub fn sum_array<const N: usize>(data: [i32; N]) -> i32 {
    let mut total = 0;
    let mut i = 0;
    while i < N {
        total += data[i];
        i += 1;
    }
    total
}

pub trait Double {
    fn double(&self) -> i32;
}

// Blanket impl: every Copy type convertible into i32 gets Double.
impl<T> Double for T
where
    T: Copy,
    i32: From<T>,
{
    fn double(&self) -> i32 {
        i32::from(*self) * 2
    }
}

pub trait Job: Send + Sync {
    fn run(&self) -> i32;
}

pub struct AddJob {
    pub amount: i32,
}

impl Job for AddJob {
    fn run(&self) -> i32 {
        self.amount + 1
    }
}

fn run_dyn(job: &dyn Job) -> i32 {
    job.run()
}

pub fn main() {
    let triple = Triple { data: [1, 2, 3] };
    let mut gat_total = 0;
    for v in triple.iter() {
        gat_total += *v;
    }
    println!("{}", gat_total);
    // Const generic default: Buffer means Buffer<4>.
    let default_buf: Buffer = Buffer { data: [1, 2, 3, 4] };
    println!("{} {}", default_buf.len(), default_buf.sum());
    let small_buf: Buffer<2> = Buffer { data: [10, 20] };
    println!("{} {}", small_buf.len(), small_buf.sum());
    println!("{}", sum_array([5, 6, 7]));
    // Blanket impl reached from two different concrete types.
    println!("{}", 21i32.double());
    println!("{}", 10i16.double());
    // dyn Trait + Send + Sync behind Box, and plain &dyn Trait.
    let boxed: Box<dyn Job + Send + Sync> = Box::new(AddJob { amount: 41 });
    println!("{}", boxed.run());
    let direct = AddJob { amount: 8 };
    println!("{}", run_dyn(&direct));
}
