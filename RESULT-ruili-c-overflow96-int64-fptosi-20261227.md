# RESULT ruili-c 段96 手写 C int64/fptosi 溢出探针（2026-12-27）

依据 muse relay 99881「段95入账fde48358，段96继续，47类型差
待BEAR」与序链 99621（metadata 后手写 C int64/fptosi 溢出
探针再 block-list 链）。本段只做手写 C int64/fptosi 溢出
探针 + 实证两守卫；47 类型差待 BEAR 不做，块清单链不做。
基线 fde48358ec8f84d6f39b28572102ccfc000345de（段95头，
开工现读复核），分支 ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。不推送、
不发 relay、不改水位/memory（完工后 watch 核推回读汇报
muse）；不碰 held（resweep99、inventory166/169、
residual11/21/24/25、ococ hello、SAB）。

**结论：生成路径 Op_fptosi 裸 `(int64_t)double` cast 是真
UB 点（超范围/NaN 时 UBSan float-cast-overflow，-O2 NaN
得 0，与解释器 Int64.of_float / ASM cvttsd2si 的 INT64_MIN
分叉），已内联范围守卫复刻 INT64_MIN；手写
sa_cx_fs_floor_d 同形裸 cast 已同守卫（超范围 floor 恒等）。
其余手写面逐点分类 4347 行：bare-int64 类 819 行多为有界量
（模式分类、非逐点语义证明，登记残差），impl-defined 面
262 行登记不改，fptosi-unguarded 余 18 行登记待裁。字节面
差异仅 fs_floor_d 守卫 +217B/份，十一形 44 份与段95逐份同。**

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | fde4835 | 段95头 |
| checkpoint | 35325e4 | PROBE 口径/预期（标 unproven 先落盘） |
| 清单 | 3416cd7 | tools/overflow96_probe.py + overflow96-points-20261227.jsonl |
| 守卫 | 12d9ae2 | fptosi cast + fs_floor_d 守卫，pin 3 项 |
| 登记+证据 | fd0fc55 | change_log135、harness 锚同步、证据 12 行 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 已钉语义（不重开）与探针口径

emit_c 溢出靠 uint64 slot 模 2^64 显式 wrap、不靠 -fwrapv
（全仓 grep fwrapv = 0 现读复核），移位 &63，INT64_MIN/-1
守卫，除零 panic100；BEAR 已确认 SA 语义模 wrap 与解释器
一致。fptosi 不是 wrap 语义：超范围/NaN 的语义源是解释器
Int64.of_float 与 ASM cvttsd2si 的 INT64_MIN，守卫复刻之，
与钉语义不冲突。

口径（PROBE-ruili-c-overflow96-int64-fptosi-20261227.md）：
分母 = lib/emit_c.ml 引号串手写 core C（1556 块、41488 C
行）候选 4347 行 + 生成模板 10 行；排除 OCaml 代码、名单、
注释、串字面量、非命名 emit 一行串、test 源；变量类型按
chunk 内声明/参数追踪。模式分类非语义证明：同函数前置
有界检查不识别（fptosi 回看 8 行找范围检查除外），误报/
漏报边界如实披露。脚本 tools/overflow96_probe.py 入仓
可复跑，清单 overflow96-points-20261227.jsonl 4347 行
md5 536ba74126df692a1882f9ab1b24dcd9，逐点行号/分类/摘录。

分类读数：bare-int64-arith 562（bounded-hint 270）/
bare-int64-compound 68 / bare-int64-incdec 189 /
bare-lshift64 1 / guarded-int64-arith 10 / fptosi-guarded 3 /
fptosi-unguarded 19 / impl-defined-cast-u64-to-i64 239 /
impl-defined-rshift64 23 / uint64-slot-arith 1376 /
decl-or-mention-int64 1847 / 生成模板 10（gen-fptosi 2 等）。

人工分诊（抽样核原文）：bare 类多为日期/长度/计数/循环
下标等有界量（如 days_from_civil + (d-1)、i += 3、
for (int64_t i = 0; i <= n; i++)），未见逐点可达溢出
实证，但模式分类不冒认全量有界证明，登记残差；
impl-defined 面为 (int64_t)uint64 超范围 cast 与负数 >>
（gcc/clang 二补 wrap/算术右移，cast 在 C23 已定义），
登记不全量改（字节 churn 不可控）；
fptosi-unguarded 19 行中 1 行即 fs_floor_d（已修），余
18 行：timeval timeout/wait 秒数 double→long cast 11 行
（用户传超大/NaN 秒数理论 UB）、fs_floor_d 结果 cast
7 行（守卫后超大 stat time 理论 UB、实际有界），
登记待裁是否同形守卫，本段不扩修。

## 实证（UBSan / -O2 / 生成样例）

- 最小复现（.tmp/overflow96/min.c、repro.c）：
  cc -std=c99 -O1 -fsanitize=undefined,float-cast-overflow
  触发 `1e+30 is outside the range of representable values
  of type 'long int'`、`nan is outside the range...`、
  `signed integer overflow: 9223372036854775807 + 1`；
  -O2 下 (int64_t)1e30 与 imax+1 得 INT64_MIN、
  (int64_t)NaN 得 0（与解释器/ASM INT64_MIN 分叉，
  这是修前真分叉点）；旧 fs_floor_d(1e30) = -9.22337e18、
  floor_d(NaN) = 0；neg>>2 = -4、(int64_t)umax = -1
  （impl-defined 实测值）。
- 修后生成样例（fptosi.sa 7 例：±1e30/-nan/2^63/-2^63/
  42.9/-42.9 全等 INT64_MIN/INT64_MIN/42/-42；slot.sa：
  sdiv INT64_MIN/-1、srem、add/mul wrap、shl 64、ashr 65、
  lshr 符号）：UBSan（undefined+float-cast-overflow）与
  -O2 均 rc0 无报告；div0.sa 除零 PANIC code=100 rc228
  两模式同。
- pin 3 项入 test/test_sci.ml：overflow96
  fptosi_guard_emit / fptosi_run_int64min / slot_wrap_run，
  suite A4 段内 ok。

## 修复（克制两点，12d9ae2）

1. Op_fptosi 内联范围守卫：`x >= -9223372036854775808.0
   && x < 9223372036854775808.0 ? (int64_t)x :
   (-9223372036854775807LL - 1)`，fa 为纯 sa_f64(reg)
   三次求值无副作用，不加 preamble helper（避免全 TU
   字节 churn）。
2. sa_cx_fs_floor_d 同形守卫：超 int64 范围/NaN/inf 时
   floor 为恒等直接返 x（调用方传 stat times），范围内
   原逻辑不变。

## 等价与门禁读数

- 十一形四模式 44 份 md5 与段95 final 逐份同（默认总量
  427630，双跑 report 逐项等；形状无 fptosi/fs_floor
  保留点）。语料 363 例四模式 1452 份对段95差异仅
  fs_floor_d 守卫 +217B/份：escape/pool_only 各 32 例、
  default/shrink_only 各 6 例（open/link/mkdir/mkfifo/
  chown/fchown），逐份 diff 核只有守卫文本，语料无
  fptosi 站点；总量逃生 32390255 / shrink_only
  17620004 / pool_only 32385693 / 默认 17616826。
  双跑汇总 blocks 4083 / units 97677 / chunks 97681 /
  fam_aligned 64134 / fam_uncovered 30472 /
  span_covered 64134 / fine_anchored 82160 /
  name_mismatch 1 例 29755ec96b 全不变。
- suite：**分段定版** 2427/0/0，非 full，如实披露
  （A=1988=450×3+638 含 pin 3，B=426，尾=13；段95
  2424 + pin 3；a1/a2/b/tail 日志 md5 与段95同
  9d453a81/1ffaca1d/c6cf2b7d/e8e34230，a3 日志
  234c347d、a4 日志 35f94b7e）。过程披露：a3 首跑被
  中断（日志 8 行、test_sci.ml 变体残留），还原后
  SEG_ONLY=a3of4 补跑 450/0/0 定版。判红看失败名：
  无 FAIL。
- 478 全扫（默认双开，单例 5s，3 并发）：首扫
  match344/mismatch0/emit_reject115/match_stub5/
  stub_surface3/timeout11 静默0；抖动例 29755ec96b
  interp 超时（C rc0）串行复跑 interp/build-c/cc/C
  三轮 rc0 输出等，定版 match345/mismatch0/timeout10
  静默0 未解释0，与段95定版合。
- 登记表：entries/candidates/tombstones 23/0/18 不变
  （守卫面无条目退役），change_log 134→135（末条
  overflow96-int64-fptosi-probe，99881，type 改，
  entry_id -），layers A24/B12/C5 不变，registry_sha256
  a22a57c2bf9a73ad2b5a9fec3ccb3133cf58a5eefa0152f3690f
  ddd950ad6cd2。validate（--probes
  known-fork-registry-negative-probes.json）violations
  []、generate 后 check-view diffs []、gate --expect
  23,0,18 --untested 0 ok；harness S6/T6/U6 全 PASS
  （证据行 73/104/138，锚同步 change_log135/末条
  99881，segment1/2/3 证据文件已还原未入仓）。
- 证据：known-fork-registry-overflow96-evidence-
  20261227.jsonl 12 行（十一形双跑 + 语料汇总含 sweep
  定版、字节差异口径与 overflow96 分类/pin/suite）
  md5 47299a4a834a5d6102fb3f3ab5c84725。原始生成 C/
  语料双跑/suite/sweep/UBSan 样例在 .tmp/overflow96/
  （scratch 保留未清）。

## 残差挂账/下一刀建议

- 47 类型差待 BEAR（99881 明示），本段未做；块清单链
  待 muse 派，不自派。
- bare-int64 类 819 行逐点有界证明/跨行类型追踪未做
  （模式分类边界如上），是否逐点审计待裁。
- fptosi-unguarded 余 18 行（timeval 秒数 cast 11、
  fs_floor_d 结果 cast 7）是否同形守卫待裁。
- impl-defined 面 262 行登记（gcc/clang 行为、C23
  cast 已定义），换编译器/严格 C99 时须复核。
- 刀五（删文本解析）仍未做，fam_uncovered 30472 条
  仍派生，障碍未消失。constpool 净省 0.018% 量级
  不宣称收益；生成 C 字节与二进制体积口径分开。
  held 项与 SAB 维持登记，未动。suite full 未跑
  （分段定版如上披露）。
