// Batch 9B walls: open range for, inclusive slice range,
// ?? / ?[ try chains, @ patterns (let + match or-literals),
// closure &&T parameter types and &[..]: &[T; N] parameters,
// nested fn in an impl method with an array-pattern
// parameter, nested struct, &'static [(f32, f32); N] return,
// lifetime-generic method beside a comparison assert,
// const-generic brace argument, const-block assert statement,
// fn-local float const with shift/cast/division, module const
// block with a while loop and float arithmetic, and a
// turbofish call to an imported (undeclared) generic fn.
use std::array::from_fn;
use std::sync::atomic::{AtomicUsize, Ordering};

struct Springs;

impl Springs {
    fn springs<const N: usize>(&self, [a, b]: [usize; 2]) -> usize {
        fn load<const N: usize>(v: usize) -> usize {
            v + N
        }
        load::<N>(a) + b
    }
}

struct Film {
    columns: usize,
    rows: usize,
}

impl Film {
    fn index(&self, column: usize, row: usize) -> usize {
        assert!(column < self.columns && row < self.rows, "no such cell");
        row * self.columns + column
    }

    fn row<'b>(&self, table: &'b [f32], row: isize) -> &'b [f32] {
        let _ = row;
        table
    }
}

fn quadrant() -> &'static [(f32, f32); 2] {
    static STEPS: std::sync::OnceLock<[(f32, f32); 2]> =
        std::sync::OnceLock::new();
    STEPS.get_or_init(|| {
        std::array::from_fn(|step| {
            if step == 0 {
                (0.0, 1.0)
            } else {
                (0.5, 0.25)
            }
        })
    })
}

struct Batch<const N: usize> {
    v: [f32; N],
}

struct Frame;

impl Frame {
    const OCT: usize = 3;
}

type Noise = Batch<{ Frame::OCT }>;

const STATIONS: [[f64; 2]; 16] = {
    const RULE: [[f64; 2]; 4] = [
        [-0.8611363115940526, 0.3478548451374538],
        [-0.3399810435848563, 0.6521451548625461],
        [0.3399810435848563, 0.6521451548625461],
        [0.8611363115940526, 0.3478548451374538],
    ];
    let mut stations = [[0.0; 2]; 16];
    let mut i = 0;
    while i < 16 {
        let [place, weight] = RULE[i % 4];
        stations[i] = [((i / 4) as f64 + 0.5 + 0.5 * place) / 4.0, weight / 8.0];
        i += 1;
    }
    stations
};

fn nested_struct() -> usize {
    struct Wave {
        tile: usize,
        at: usize,
    }
    let waves = vec![Wave { tile: 3, at: 4 }];
    waves[0].tile + waves[0].at
}

fn nested_impl_drop() -> usize {
    let current = AtomicUsize::new(0);
    {
        struct Leave<'a>(&'a AtomicUsize);
        impl Drop for Leave<'_> {
            fn drop(&mut self) {
                self.0.store(usize::MAX, Ordering::Release);
            }
        }
        let _leave = Leave(&current);
    }
    if current.load(Ordering::Acquire) == usize::MAX {
        1
    } else {
        0
    }
}

fn try_chains() -> Result<u8, &'static str> {
    fn inner() -> Result<Result<[u8; 1], &'static str>, &'static str> {
        Ok(Ok([7]))
    }
    Ok(inner()??[0] + 1)
}

struct Ray {
    d: f32,
}

fn main() {
    const { assert!(4usize.is_power_of_two()) };
    let first = 2usize;
    let mut sum = 0usize;
    for i in first.. {
        if i > 5 {
            break;
        }
        sum += i;
    }
    println!("{}", sum);
    let v = [1.0f32, 2.0, 3.0, 4.0];
    let part = &v[1..=2];
    println!("{}", part[0] + part[1]);
    println!("{}", try_chains().unwrap());
    let edge @ [a, b] = [3u32, 4];
    println!("{}", edge[0] + a + b);
    let c = 2;
    let hit = match c {
        c @ (1 | 2 | 3) => {
            let _ = c;
            1
        }
        _ => 0,
    };
    println!("{}", hit);
    let vals = vec![1.0f32, 2.0, 3.0];
    let big = |&&p: &&f32| p > 1.5;
    println!("{}", vals.iter().filter(big).count());
    let rays = vec![Ray { d: 2.5 }, Ray { d: 0.5 }];
    let touches = |ray: &&Ray| ray.d > 1.0;
    println!("{}", rays.iter().filter(touches).count());
    let pair = |_, &[x, y]: &[f32; 2]| x + y;
    println!("{}", pair(0usize, &[1.0, 2.0]));
    println!("{}", Springs.springs::<2>([10, 20]));
    println!("{}", nested_struct());
    println!("{}", quadrant()[1].0);
    let film = Film { columns: 3, rows: 2 };
    println!("{}", film.index(1, 1));
    println!("{}", film.row(&[9.0, 8.0], 0)[0]);
    let noise = Noise { v: [1.0, 2.0, 3.0] };
    println!("{}", noise.v[2]);
    const FAINT: f32 = 1.0 / (1 << 27) as f32;
    println!("{}", (FAINT * (1 << 27) as f32) as i64);
    println!("{}", (STATIONS[3][0] * 1000.0) as i64);
    let made = from_fn::<f32, 3, _>(|c| c as f32);
    println!("{}", made[2]);
    println!("{}", nested_impl_drop());
    let mut memo = 10;
    let add_memo = |p, memo: &mut _| p + *memo;
    println!("{}", add_memo(5, &mut memo));
}
