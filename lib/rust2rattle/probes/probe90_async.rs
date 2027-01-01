// Probe 90: async fn, .await (nested async fn call, async block),
// async closure (simplest form: async |x| -> T { .. }, called then
// .awaited), async trait method (static dispatch only, no dyn),
// minimal std-only block_on executor (Future poll + Wake waker)
// so main stays a plain pub fn main with deterministic output.
use std::future::Future;
use std::sync::Arc;
use std::task::{Context, Poll, Wake};

fn block_on<F: Future>(fut: F) -> F::Output {
    struct Noop;
    impl Wake for Noop {
        fn wake(self: Arc<Self>) {}
    }
    let waker = std::task::Waker::from(Arc::new(Noop));
    let mut cx = Context::from_waker(&waker);
    let mut fut = Box::pin(fut);
    loop {
        match fut.as_mut().poll(&mut cx) {
            Poll::Ready(v) => return v,
            Poll::Pending => std::thread::yield_now(),
        }
    }
}

pub async fn add(a: i32, b: i32) -> i32 {
    a + b
}

pub trait Fetcher {
    async fn fetch(&self) -> i32;
}

pub struct Source {
    pub base: i32,
}

impl Fetcher for Source {
    async fn fetch(&self) -> i32 {
        add(self.base, 1).await
    }
}

async fn compute_all() -> (i32, i32, i32, i32) {
    // .await on an async fn call.
    let sum = add(20, 22).await;
    // Async closure: bind, call to get a future, then .await it.
    let inc = async |x: i32| -> i32 { x + 1 };
    let bumped = inc(42).await;
    // .await on a bare async block.
    let block_value = async { 7 }.await;
    // .await on an async trait method (static dispatch).
    let source = Source { base: 99 };
    let fetched = source.fetch().await;
    (sum, bumped, block_value, fetched)
}

pub fn main() {
    let (sum, bumped, block_value, fetched) = block_on(compute_all());
    println!("{}", sum);
    println!("{}", bumped);
    println!("{}", block_value);
    println!("{}", fetched);
}
