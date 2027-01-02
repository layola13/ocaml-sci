# SA3 默认不可变（2027-01-02，自己后端）

用户令：新增 sa3，在 sa2 基础上实现 SA 默认不可变 + let mut
（呼应 2026-12-31 sart 令「默认不可变+let mut」；SA 语义本身仍默认可变，
本层是展开期检查，展开产物仍是普通 SA，零新语义）。

分支：远端 `sa3` 已建，头 d078475，与 sa2/sart 同头起步（ls-remote 回读一致）。
展开器代码仍是本地独立工具，未合入 sa3 分支、未进 canonical、未接 CLI（同 sa2 状态）。

产物：
- sa3_expand.py 925 行（≤1000）：SA2 展开器（865 行，含 enum/match/Result）复制后加不可变层。
- probe.py：旧 34 项 + SA3 新增 16 项 = 50 PASS，FAILS: none。

SA3 规则：
- `let x = ...` 默认不可变；`let mut x = ...` 可重赋。
- 响亮拒绝（ImmutableAssign，带行号）：不可变绑定的普通重赋、复合赋值（+=/-=/*=）、
  透过不可变绑定的字段写（p.x= / r.val=）、下标写、vec set；
  const/enum 变体重赋；buf 绑定重赋（buf 内容 data[i]= 可写，绑定本身不可换）。
- `mut x = ...` 无 let → MutWithoutLet。
- 遮蔽允许（Rust 规则）：新 let 遮蔽旧绑定，`let x = x + 1` 读旧 x；
  内层作用域遮蔽不泄漏，退出后外层 mut/immut 恢复。
- 不管辖：裸原生 SA 赋值（无 let 声明的名字）、函数参数、@sa: 逐字块（逃生舱）。
  这三处是 SA2 既有面，本轮按「let 默认不可重赋」口径未扩；要扩到参数/裸赋值需另定。

验证（merged-canonical sa-cold check/run 对拍）：
- 运行新增 6：let mut 重赋+复合=5、遮蔽=42、内层遮蔽恢复=5、let mut 循环计数=3、
  let mut match 臂赋值=7、let mut 字段写=10。
- 错误新增 10：let 重赋/复合/字段写/Result 字段写/const/enum/buf 绑定/MutWithoutLet/
  遮蔽转不可变/外层不可变在 if 内赋值，全部 ImmutableAssign（MutWithoutLet 除外）。
- 旧 34 项无回归（裸赋值、buf 内容写、match 臂裸赋值等 SA2 面不变）。
