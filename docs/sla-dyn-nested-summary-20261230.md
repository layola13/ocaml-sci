# dyn 寿命：嵌套表达式调用摘要修复（epoch112）

## 实测缺陷与修复

`consume(if b { out = f; 1 } else { 0 })` 在转发函数中改写最终返回的
dyn 闭包。原调用摘要不遍历参数内的副作用，错误地认为返回值与 `f`
无关；借用捕获由此跨函数返回。epoch111 实测 compile=0；epoch99
对调用参数、struct 字段、数组元素、方法参数四形也都 compile=0。

`ensure_ret_view.mutate_receiver` 现在递归扫描调用/方法/关联调用参数、
聚合初始化及表达式包装，合并 match/switch 分支，保留模式遮蔽边界。
不执行闭包体；生成环境的字段仍参与扫描。修复仅在 SLA frontend。

四个拒绝回归现在 compile=1，明确诊断 `borrowed capture`。配对的
owned 捕获仍 native exit42，并检查闭包析构后 Rc strong_count 回到1。

## 验证

- `dune build -j 1 bin/main.exe test/test_sla.exe`：exit0。
- 新8例＋邻接7例：15 passed / 0 failed。
- 新8例 `SLA_MOVE=0`：8 passed / 0 failed。
- 修改前后冻结门均：28 passed / 0 failed；本修复不改该门。
- unchanged bob 默认阈值 build0；`--help` exit0；GLB inspect exit0，
  faces12/verts8/tris12/watertight=true/volume1/surface_area6。
- GHA 全量与 moves-disabled 步骤都已收录新增回归；提交后状态待核。

## 未闭合（不得用本批替代整体验收）

- native `&mut` 返回继续冻结；compat self 唯一例外不扩大。
- dyn 完整寿命/所有权仍未证明：容器、别名、跨函数可变输出等仍需审计。
- 深释放仅有局部回归证据；bob fast render/STEP/SVG 仍 OOM，trace
  render 也未通过。不扩堆、不修改原 bob 或 SA 后端来掩盖。
- 274 crates 执行证据和1042 tests sweep 未闭合；现有 test_sla 全量
  及 cold99 编译门不能替代该语料的逐项执行证据。全量仅走 GHA。
