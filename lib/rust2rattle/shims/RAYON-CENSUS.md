# rayon 串行垫片：用面普查与映射（2026-12-31，批5）

symplect3d `src/` 70 文件实测用面（含 `#[cfg(test)]` 代码，
转换时 test 项剥离；非 test 面是其子集）：

| 形 | 处数 | 串行映射 |
|---|---|---|
| `use rayon::prelude::*;` | 5 | 剥离登记（方法名已改串行形） |
| `(range).into_par_iter().map(..).collect()` / `.for_each(..)` / `.reduce(..)` | 6 | `.into_iter()` |
| `slice.par_iter().map(..).collect()` | 7（`.par_iter()` 字面） | `.iter()` |
| `slice.par_iter_mut().enumerate().find_map_first(..)` | 1 | `.iter_mut()` + `.find_map(..)`（串行首命中 = find_map_first 契约） |
| `rayon::ThreadPoolBuilder::new().num_threads(n).build()` | 11 | `shims/rayon.rt` 骨架，线程数接受并忽略 |
| `pool.install(closure)` / `install(&f)` / `install(fn)` | 12 | 内联调用 `f()` |
| `rayon::ThreadPool` 类型位（参数/返回/闭包参数） | 14（含 Builder） | 垫片类型 |
| `rayon::current_num_threads()` | 5 | `1`（串行如实） |
| `rayon::max_num_threads()` | 1 | `32768`（rayon 支持上限，非实际并行度；语料以 min(max,4096) 校验 --threads，返 1 会拒掉文档面 1..=4096 与 RAYON_NUM_THREADS>1；执行仍串行、current 如实 1） |
| `rayon::ThreadPoolBuildError` | 1（main.rs 错误形参） | 垫片类型 + Display |
| `par_chunks`/`par_sort`/`par_windows`/`par_extend`/`par_bridge`/`par_drain` | 0 | 转换器响亮拒（不在串行面） |

注：语料自有方法 `backend.par_rows(..)` 不是 rayon 面，
转换器不碰。

语义口径：全部在调用线程按序执行。`collect` 保序、
`find_map_first` 首命中、`install` 内联——与 rayon 契约的
串行读法一致；按 `current_num_threads()` 分片的代码看到 1。
性能当然是单线程；正确性口径不变。

骨架验证：probe30_rayon（转换 + rattle --unproved 编译运行，
含 install(&f)、par_iter_mut+find_map_first、range
into_par_iter+collect、current/max_num_threads）。
