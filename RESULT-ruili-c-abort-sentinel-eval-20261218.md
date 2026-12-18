# RESULT ruili-c abort-vs-sentinel 评估 (2026-12-18)

基线：`ruili-c` 头 `fae13984e38664e1cf82f7cf84a2b7c0247c36e3`
（已推送远程，全量 738 passed; 1 failed tls flaky），本机
`~/workspace/ocaml-sci`，工作树干净，未连 25027，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace。已读仓
AGENTS.md（C deferred 与派工冲突，按派工走，未改）。
本段只读评估，无代码改动，不擅自改语义；探针在
staging `~/workspace/ocaml-sci-tmp/abort-sentinel-eval/`
（gen.py/run.py/results.json/classification.json/suite.log）。

## 登记面与计数更正

登记源：extern 段 RESULT（weak stub 哨兵是链接面非
sa_std 语义，忽略哨兵的程序诊断后继续算错）、stub
inventory 段 RESULT（abort-vs-sentinel 开放裁定：保
sentinel 可恢复 vs stub 诊断后 abort 对齐解释器 trap
exit 1 与 emit_asm stub exit 99，破哨兵检查恢复形；
pin 钉现状）。此后各段残差行沿用，未变。

当前分类复核（interp.ml `call_builtin` 主 match 臂名，
含括号臂与跨行续名；emit_c 名单集差）：

| 类 | 名数 |
|---|---|
| interp dispatch 全集 | **1375**（旧登记 1364 少计 11：括号臂 ts 名漏抽） |
| core（core_externs） | 1119 |
| builtin inline | 8 |
| sa_math libm 直连 | 20 |
| libc 直连（dispatch 内） | 15 |
| **剩余 weak stub（interp 已实现）** | **213** |

213 族分布：tls 42（client 16/server 14/shaped 12）、
ssh 23、quic 13、http3 10、dtls 7、http2 4、ws 11、
db 61（mysql 30/pg 28/sqlite3 3）、ts **34**（旧登记
23，同上漏抽）、keyring 4——已裁强符号/不镜像小计
**209**；余 **4 名未入已裁族**：`fd_open/fd_read/
fd_close`（interp 恒返 3/3/0）与 `sa_parse_float`
（interp trim + float_of_string，失败 0.0），疑扩面
盘点漏名，登记待单独镜像段或明示处置（见建议）。
sweep 动态面 distinct 57 名只是语料触及子集，不是
stub 全集。capability probe 子集 12 名
（*_supported/*_available，散在已裁族内）。

weak stub 另覆盖两类无名集：未知 extern（任意名，
含 intended runtime 强符号名）与 core/math 名 arity
不符回落。哨兵表不变：void 继续（带内无信号）、
signed -1、unsigned/ptr/float 0、fallible status 1，
每次调用 stderr 诊断一行。

## 逐形实测（19 探针双端 + 强符号三形 + abort 四形）

解释器 `sa run` 对 `sa build-c` + cc
`-std=c99 -pedantic-errors -Wall -Wextra -O1 -lm -ldl`：

未知 extern（interp 全 exit 1 trap
`unknown extern ...`，无 stdout）：

| 形 | C 现状 |
|---|---|
| signed 忽略 / 查 -1 / 重复 3 次 | ok exit 0，诊断 1/1/3 行，继续算 |
| void / unsigned 查 0 / ptr 查 0 / float 查 0.0 / variadic 查 -1 | ok exit 0，诊断 1 行 |
| ptr 解引用哨兵 null | 诊断后 panic 101 exit 229（registry null load，非 segfault） |
| fallible `?` | exit 1（status 1 传播），与 interp 同 rc/stdout，stderr 文案异 |

已实现已裁名（interp ok exit 0，C 诊断后 err exit 1）：
http2/tls_client/quic supported（interp r=0、out 写
1/1/0；C r=-1、out 预置 77 不动）、ts_available /
keyring_available（interp r∈{0,1}；C r=-1）。未入族
4 名同形：parse_float("2.5") interp 2.5 / C 0.0 err；
fd_open interp 3 / C -1 err。

arity 回落（interp exit 1 `missing argument`）：
`sa_fmt_i64()` / `sa_math_sqrt()` 少参声明 C 弱 stub
哨兵 0/0.0，查哨兵 ok exit 0。

强符号三形（partial_override：ext_add 强符号 +
missing 哨兵检查）：无 runtime C err exit 1（两 stub
诊断）；runtime .c 直链 ok exit 0（ext_add 覆盖，
missing 哨兵恢复）；runtime .a 归档链接 err exit 1
（weak 定义满足引用，归档成员不拉取，ext_add 仍
stub——既有登记复现）；模拟非 GNU SA_WEAK 空
（剥 weak 属性副本）+ runtime 直链 duplicate symbol
链接失败 exit 1。interp 对 ext_add 本身 unknown
trap exit 1（C ABI 名非 interp 面）。

abort 四形（改生成 C stub 尾实测，cc 全干净）：
`exit(1)` rc 1；`abort()` rc 134 SIGABRT；
`_Exit(99)` rc 99（emit_asm stub 先例）；`sa_panic(101)`
rc 229 + `panic 101` 行。四形均诊断在先、无 stdout
续行。exit(1) 与 interp trap rc 对齐且 flush stdio；
abort/_Exit 不 flush、rc 与 interp 分叉。

语料面（resweep12 sweep.jsonl 188 例）：stub 调用的
30 例中 match_stub 18（67 次调用、23 distinct 名，
interp/C 同 rc/stdout，多为错误路径巧合一致）、
stub_surface 12（54 次调用、41 distinct，interp
ok 11 例 / C err/panic）。全 abort（exit 1 形）预计
match_stub 18 -> 1（仅 fallible unknown 同 rc），
17 例退化 mismatch；stub_surface 12 例仍 mismatch
（rc/stdout 变，类不变）。

## 选项定价

A. **保 sentinel（现状）**：零代码、零 pin 翻转、
语料类不变。独立链接、部分 runtime、capability
查询后 fallback、fallible 传播、错误路径恢复全保留。
代价：未知/arity 名诊断后静默算错（void 带内无
信号，unsigned/float/ptr 0 与合法值碰撞，out 槽
不动陈旧值级联，重复调用诊断刷屏）；已裁族名
interp 成功形在 C 仍是错误码分叉（强符号路线既定）。

B. **全 stub abort**：emit_c `emit_weak_stub` 加
终止行约 1 行 + 注释/头注约 5 行，代码最便宜。
未知/arity 与 interp trap 对齐（exit 1 形），缺
runtime 不再静默算错。代价：213 已裁名一并死，
capability probe 查询即死（可选功能 fallback 不
可能）、部分 runtime/归档未拉取从降级恢复变整程
死、match_stub 17 例退化、现有 suite 至少 10 例
已识别 sentinel pin 翻转（extern_weak_stub、
extern_variadic_stub、printf_variadic_stub_float、
stub_void/unsigned/ptr/float、stub_core_arity_
fallback、stub_capability_http2_supported、
stub_e_ts；fallible pin exit 1 形不翻），其余
emit_c 例翻转数须实装后全量实测，不预 claim。

C. **hybrid：未知/arity abort，已裁族保 sentinel**
（推荐，待裁）：未知非已裁前缀名与 core/math
arity 回落诊断后 `exit(1)`；已裁族前缀
（tls/ssh/quic/http3/dtls/http2/ws/mysql/pg/
sqlite3/ts/keyring）保 sentinel。未知/arity 对齐
interp trap，capability/fallback/部分 runtime 保
留，语料类预计不变（match_stub 18 全保：17 已裁
名 sentinel + fallible exit 1 同 rc）。定价：emit_c
前缀分类器 + arity 标志透传 `emit_weak_stub` +
条件终止行 + 注释，约 25–40 行；已识别 pin 翻转
8 例（B 表除 capability/ts 两例），新探针约 10
检查（未知各形 exit 1、已裁 supported/ts 仍
sentinel、arity exit 1、强符号直链仍覆盖）。
残差：已裁前缀的未知拼写名（如 sa_std_tls_foo）
仍 sentinel vs interp trap，前缀漂移登记；fd/
parse_float 4 名不在前缀内会 abort，须先单独
镜像（恒返三名 + parse_float，约 30–60 行 core
+ 探针一小段）或明示 exact-name 例外，二选一
请 muse 裁。custom runtime 名未链 runtime 时
由降级恢复变 exit 1，是本选项的严格性本意。

D. **env opt-in strict**：stub 查 getenv（如
SA_STUB_ABORT）条件 exit(1)，默认 sentinel。
约 15–25 行，默认零翻转，strict 形同 B 的语料
退化。代价：新 env 契约面、每 stub getenv 成本
（可 static 缓存）、默认静默算错不改。适合只作
调试/出货检查开关，不解决语义裁定本身。

## 建议（请 muse 裁）

不建议 B 全 abort：代码便宜但语义最贵，capability
查询与部分 runtime 恢复是 sentinel 的正当用途，
且已裁族本就走强符号路线，abort 不使 C 更接近
interp 成功形，只使失败更响。建议 C hybrid
exit(1) 形（非 abort()/_Exit(99)/panic 101：rc
对齐 interp trap 且 flush），先镜像 fd/parse_float
4 名或明示例外，再落 hybrid；若 muse 只求最小
变动，A 保 sentinel 亦可，登记维持。若选 D，
env 名与默认口径请明示。

## 读数与残差

- 手工探针 19 例双端如上表，build-c/cc 全 ok
  （unknown_fallible 一例预存 unused-function 警告，
  sa_print_bytes 未用，非本段引入）。
- 全量 **739 passed; 0 failed; 0 skipped**
  （基线 738/1，tls mtls flaky 本轮通过，无新
  失败名；suite 残留文件已删未提交）。
- 本段无代码改动，探针 staging 不入仓；提交链
  仅本 RESULT。
- 残差：abort-vs-sentinel 待 muse 裁（建议 C）；
  fd/parse_float 4 名漏镜像登记；dispatch 计数
  1375/ts 34 更正待 muse 认账；recv/read cap
  sentinel 待裁不变（63269）；未知指针洞、
  AGENTS.md deferred、emit_asm 分叉未变；剩余
  stub 213 名 = 已裁 209 + 未入族 4。

代推请求：请主会话推送分支 `ruili-c` 本头并回读
（本段未自行推送）。
