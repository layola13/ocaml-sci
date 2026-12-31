// Batch 9C walls: Err let-else (diverging else), map/set
// types the parser restricts (HashMap<_, _>,
// HashMap<Target, String>), env::var path segment, switch
// reserved binder, duplicate _ closure parameters after a
// named one, format named arguments, for struct pattern,
// raw string inside cfg(test), macro-generated From impls.
use std::collections::HashMap;
use std::env;

fn err_else(x: Result<i32, i32>) -> i32 {
    let Err(mut e) = x else {
        return 0;
    };
    e += 1;
    e
}

#[derive(Clone, Copy, PartialEq, Eq, Hash)]
enum Target {
    A,
    B,
}

fn map_count(m: &mut HashMap<Target, String>) -> usize {
    m.len()
}

struct Json(String);

macro_rules! json_from_display {
    ($($kind:ty),*) => {$(
        impl From<$kind> for Json {
            fn from(value: $kind) -> Self {
                Self(value.to_string())
            }
        }
    )*};
}
json_from_display!(bool, u32, usize);

struct Trial {
    threads: i32,
    times: i32,
}

fn apply<F: Fn(i32, i32, i32) -> i32>(f: F) -> i32 {
    f(10, 20, 30)
}

#[cfg(test)]
mod tests {
    #[test]
    fn raw_json() {
        let text = r#" {"a": [1, true], "b": {}} "#;
        assert!(text.contains("\"a\""));
    }
}

fn main() {
    println!("err {} {}", err_else(Err(4)), err_else(Ok(9)));
    let mut listed: HashMap<_, _> = HashMap::new();
    listed.insert("a".to_string(), 1);
    listed.insert("b".to_string(), 2);
    println!("listed {} {}", listed.len(), listed.remove("a").unwrap());
    let mut written: HashMap<Target, String> = HashMap::new();
    written.insert(Target::A, "x".to_string());
    println!("written {}", map_count(&mut written));
    let missing = env::var("R2R_PROBE_MISSING_XYZ_9C").ok();
    println!("env {}", missing.is_none());
    let switch = true;
    let picked = match "info" {
        "info" if switch && listed.len() == 1 => 1,
        _ => 0,
    };
    println!("switch {}", picked);
    println!("closure {}", apply(|qa, _, _| qa + 1));
    let from = format!("{w}x{h} {}", 7, w = 3, h = 4);
    println!("format {}", from);
    let trials = [Trial { threads: 2, times: 5 }, Trial { threads: 3, times: 7 }];
    let mut total = 0;
    for Trial { threads, times } in &trials {
        total += threads + times;
    }
    println!("forpat {}", total);
    let j1: Json = true.into();
    let j2: Json = 42u32.into();
    let j3: Json = 9usize.into();
    println!("json {} {} {}", j1.0, j2.0, j3.0);
}
