// Probe 30 (batch 5): serial rayon shim surface
// (shims/rayon.rt + converter par_* method mapping):
// range into_par_iter().map().collect(), slice
// par_iter().map().collect(), par_iter_mut().enumerate()
// .find_map_first(), ThreadPoolBuilder/install (closure,
// &closure), current/max_num_threads.
pub mod rayon;

use rayon::prelude::*;
use rayon::ThreadPoolBuilder;

pub fn run(pool: &rayon::ThreadPool) -> i32 {
    pool.install(|| 40)
}

pub fn main() {
    let rows: Vec<i32> = (0..4).into_par_iter().map(|y| y * 3 + 1).collect();
    let doubled: Vec<i32> = rows.par_iter().map(|v| v * 2).collect();
    let mut items = vec![0, 0, 0, 0];
    let first_bad = items
        .par_iter_mut()
        .enumerate()
        .find_map_first(|(i, item)| {
            *item = 1;
            if i >= 2 { Some(i) } else { None }
        });
    let pool = ThreadPoolBuilder::new()
        .num_threads(4)
        .build()
        .unwrap();
    let f = || 2;
    println!(
        "{} {} {:?} {} {} {}",
        rows.iter().sum::<i32>(),
        doubled.iter().sum::<i32>(),
        first_bad,
        run(&pool) + pool.install(&f),
        rayon::current_num_threads(),
        rayon::max_num_threads()
    );
}
