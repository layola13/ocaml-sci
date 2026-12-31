// Probe 24 (batch 4): trait declarations in symplect3d shapes:
// supertraits (Send/Sync/Scene), associated type with bound,
// generic methods with where Fn bounds, default methods,
// impl Trait parameter/return, ?Sized generic bound.
pub trait Backend: Send + Sync {
    fn name(&self) -> &'static str;
    fn par_map<T, F>(&self, height: u32, row_fn: F) -> Vec<T>
    where
        T: Send,
        F: Fn(u32) -> T + Sync + Send;
    fn try_each<T, E, F>(&self, items: &mut [T], kernel: F) -> Result<(), E>
    where
        T: Send,
        E: Send,
        F: Fn(usize, &mut T) -> Result<(), E> + Sync + Send,
    {
        let mut i = 0;
        while i < items.len() {
            kernel(i, &mut items[i])?;
            i += 1;
        }
        Ok(())
    }
}

#[derive(Clone, Copy)]
pub struct Serial;

impl Backend for Serial {
    fn name(&self) -> &'static str {
        "serial"
    }
    fn par_map<T, F>(&self, height: u32, row_fn: F) -> Vec<T>
    where
        T: Send,
        F: Fn(u32) -> T + Sync + Send,
    {
        let mut out = Vec::new();
        let mut y = 0;
        while y < height {
            out.push(row_fn(y));
            y += 1;
        }
        out
    }
}

pub(crate) trait Lanes {
    type Cache: Default;
    fn sample(&self, cache: &mut Self::Cache) -> f32;
}

#[derive(Clone, Copy)]
struct Field {
    base: f32,
}

impl Lanes for Field {
    type Cache = i32;
    fn sample(&self, cache: &mut Self::Cache) -> f32 {
        *cache += 1;
        self.base + *cache as f32
    }
}

pub trait Scene: Send + Sync {
    fn trace(&self, t: f32) -> f32;
    fn shade(&self, t: f32) -> f32 {
        self.trace(t) * 2.0
    }
}

#[derive(Clone, Copy)]
struct Ball {
    r: f32,
}

impl Scene for Ball {
    fn trace(&self, t: f32) -> f32 {
        self.r + t
    }
}

fn render<B: Backend + ?Sized>(backend: &B) -> usize {
    backend.par_map(3, |y| y * 2).len()
}

fn use_scene(scene: impl Scene) -> f32 {
    scene.shade(1.0)
}

fn boxed_scene() -> Box<dyn Scene> {
    Box::new(Ball { r: 5.0 })
}

fn numbers() -> impl Iterator<Item = u32> {
    0..3
}

fn apply(f: impl Fn(i32) -> i32, x: i32) -> i32 {
    f(x)
}

pub fn main() {
    let backend = Serial;
    println!("{} {}", backend.name(), render(&backend));
    let mut items = vec![1, 2, 3];
    let done: Result<(), String> =
        backend.try_each(&mut items, |_i, v| {
            *v += 10;
            Ok(())
        });
    println!("{} {}", items[1], done.is_ok());
    let field = Field { base: 10.0 };
    let mut cache = 0;
    println!("{}", field.sample(&mut cache) as i32);
    println!("{}", use_scene(Ball { r: 2.0 }) as i32);
    println!("{}", boxed_scene().shade(0.0) as i32);
    println!("{}", numbers().count());
    println!("{}", apply(|v| v + 1, 41));
}
