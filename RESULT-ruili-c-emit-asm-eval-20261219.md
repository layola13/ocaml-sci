# RESULT ruili-c emit_asm 分叉评估段 2026-12-19

基线：ruili-c 头 `d2c23888a1479c48a0d1012e72a8c7fa09d2a0ca`
（已推送远程，全量 771/0），本机 `~/workspace/ocaml-sci`，
工作树干净，OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace，
未连 25027，未碰 SAB/仓 AGENTS.md，未改 emit_asm/emit_c/解释器。
只读评估：17 形三路实测（解释器裁判 / build-c+cc -O2 /
build-asm+as/ld），脚本与读数
`~/workspace/ocaml-sci-tmp/emit-asm-eval/{probe.py,probe2.py,results.txt}`。

## 总表

| 项 | 解释器 | C | asm | 类别 |
|---|---|---|---|---|
| zext widen（u8 load 200, add 100, zext u64=300） | ok | ok | err（掩 8 位得 44） | 静默错值 |
| zext direct（i8 -1 zext=255，对照） | ok | ok | ok | — |
| atomic ordering 功能形（release/acquire/acq_rel/fence/cmpxchg） | ok | ok | ok | 单线程不可见 |
| atomic minmax 窄型（i32 -1 max 5） | ok | ok | err | 静默错值 |
| atomic rmw 窄型（i32 -1 add 1，旧值 -1） | ok | ok | err（旧值 4294967295） | 静默错值 |
| cmpxchg 窄型（i32 -1→5，对照） | ok | ok | ok | — |
| printf %f（printf_mix，链接真 printf） | 未知 extern exit 1 | `f=1.500000 x=ff u=42 c=A` | `f=0.000000 x=0 u=255 c=*` | 静默错值 |
| sdiv/udiv/srem 除零 | panic 100 exit 228 | panic 100 exit 228 | SIGFPE (-8) | 崩溃形分叉 |
| sdiv INT64_MIN/-1 | rc0（回绕） | rc0 | SIGFPE | 崩溃形分叉 |
| srem INT64_MIN/-1 | rc0（0） | rc0 | SIGFPE | 崩溃形分叉 |
| bool_into 四参规范形 | `trueX\|4` | `trueX\|4` | segfault (-11) | 崩溃 |
| bytes_into len=-1 cap=64 | `XXXXX\|0` | `XXXXX\|0` | `hello\|/`（out_len=-1） | over-read |
| bytes_into len=5 cap=-1 | `XXXXX\|5` | `XXXXX\|5` | `hello\|5`（忽略 cap） | over-write |
| bytes_into cap=2（对照） | `heXXX\|5` | 同左 | 同左 | — |
| i64_into cap=-1 | `XXXXX\|2` | `XXXXX\|2` | `42XXX\|2`（忽略 cap） | over-write |
| pty_src（语料原样） | ok | ok | ok，30/30 | 时序 flaky，非确定分叉 |

## 逐项根源与定价

### 1. zext widen（静默错值）

`lib/emit_asm.ml` reg_ty 扫描普通 op 结果类型 = lhs 类型原样；
解释器 frame_ty 与 emit_c 均 widen（无符号→u64，其余→i64）。
zext 按 tracked 源宽掩码，故 u8 add 后掩 8 位。
修复：扫描普通 op 分支镜像 widen 规则，约 3–5 行 + 探针；
reg_ty 兼供 div/rem/shr 符号性，widen 后与解释器 lhs_ty
口径一致。文本序扫描的 merge 分叉（emit_c 已流敏感）不在此价内。

### 2. atomic ordering / 原子性 / 窄型

功能形三路 ok；生成 asm 文本实证：atomic_load/store =
普通 mov（ordering 字段直接丢弃 `ordering = _`），
atomic_rmw = mov/add/mov 三指令无 lock 前缀，cmpxchg =
cmp/je/store 非原子序列，fence 一律 mfence。后果：
rmw/cmpxchg 多线程竞态丢更新；seq_cst store 无 mfence/xchg，
StoreLoad 重排不防（x86 TSO 下 acquire load/release store
普通 mov 本身够格）。窄型另有确定性错值：rmw 全程 qword
读写（cmpxchg 已宽度感知，对照 ok），i32 -1 被当
0x00000000ffffffff 比较/回旧值；min/max 同因。
定价：窄型宽度化 rmw（ty 扩展读、截断写）约 40–70 行；
原子性（lock xadd/and/or/xor、xchg、min/max 的
lock cmpxchg 循环、cmpxchg lock 前缀）+ seq_cst store
mfence/xchg 约再 40–80 行；ordering 逐词映射在 x86 上
只需 seq_cst 与 fence 两处落点。合计约 80–150 行 + 探针
（多线程差分需新 harness，单线程只能钉文本与窄型值）。

### 3. printf %f（静默错值）

emit_call 全部参数走 GP 寄存器/栈槽，float 槽位不进 xmm、
al 不设向量计数。默认 asm 产物 printf 是 exit 99 stub
（链接面，与弱 stub 同类）；探针副本改 stub 标签后链接
libc printf 实测 `f=0.000000` 且后续 GP 参数整体错位
（x=0 u=255 c=*），与 emit_c 修复前同形。解释器 printf
未知 extern exit 1，裁判缺席，C 路为现行正确形。
修复：emit_call 识别 variadic 签名，tracked float extra
依次进 xmm0–7、al=向量数、超额上栈，GP 序号独立计数；
约 60–120 行 + 探针。声明形 f64 参数（非 variadic）
不在此价内，另行审计。

### 4. bool_into 五参 dummy（崩溃）

asm helper 期望 (v, dummy, out, cap, out_len)，
out 在 rdx、cap 在 rcx、out_len 在 r8；规范四参形
out 在 rsi、cap 在 rdx、out_len 在 rcx，helper 向
[rcx 的垃圾 r8] 写 out_len 并向 cap 小整数地址 rep movsb，
实测 segfault。解释器/C 四参一致。修复：helper 寄存器
改四参布局，约 10 行 + 探针；与第 7 项同段顺带。

### 5. sdiv SIGFPE（崩溃形分叉）

emit_op div/rem 直接 div/idiv，无零除与溢出检查：
除零三形、INT64_MIN/-1 的 sdiv/srem 均 SIGFPE；
解释器/C panic 100 exit 228（溢出形回绕 rc0）。
修复：div 前 cmp 除数 0、有符号溢出形（被除数
INT64_MIN 且除数 -1，srem 直接得 0、sdiv 回绕或
按解释器口径）跳共享 panic 100 出口（exit 228），
约 20–40 行 + 探针。stderr 文案三路本就不同
（PANIC/panic），只对齐退出码即可。

### 6. pty/atomic asm err（语料量化复核）

zigcc 评估语料 3/90 真分叉中 pty_src 本段复测
asm 30/30 ok、解释器/C 各 3/3 ok；ruili-c 自
f643644 以来 lib/emit_asm.ml 无提交，即当时 err
为 pty 时序 flaky（与 resweep 各轮 C 路 pty_src
波动同类，suite `asm e2e pty` 预存 flaky 名），
非确定性分叉，无修复项，登记销项建议。
atomic_minmax_src err 即第 2 项窄型 rmw，确定性复现。

### 7. bytes_into 负 len/cap（内存安全）

helper `cmp rcx, r11; cmovae rcx, r11` 无符号取小：
len=-1 时 out_len 写 -1、按 cap 拷贝（源 over-read）；
cap=-1 时无符号视为无穷、忽略 cap 全量写
（小 buf 即 over-write）。i64_into cap=-1 同形；
bool_into 规范形先 segfault（第 4 项）。解释器/C
负 cap 不写、负 len 文本为空、out_len 如实。
修复：_into 家族 helper 入口有符号钳制
len/cap 负→0，约 6–10 行/族 + 探针，与第 4 项同段。

## 建议（请 muse 裁归属与顺序）

emit_asm 非 ruili c 线所有面，未擅自改。建议按
崩溃/内存安全优先分四段，归属请 muse 指派
（bear/asm 线或授权 ruili 逐段做）：
1. _into 家族（第 4+7 项，约 20 行）：规范形 segfault
   与负 cap over-write 同段关。
2. sdiv panic（第 5 项，约 20–40 行）：语料确定性分叉。
3. zext widen（第 1 项，约 5 行）：一行级静默错值。
4. atomic 窄型+原子性（第 2 项，约 80–150 行）；
   printf variadic（第 3 项，约 60–120 行）随后。
pty 项建议销登记（时序 flaky，非分叉）。

## 全量与产物

- 全量：771 passed; 0 failed; 0 skipped，无失败名
  （只读评估，基线读数复现；suite 残留已删未提交）。
- RESULT 本文件；bundle 更新见报告。

## 残差

- 七项均待 muse 裁归属（pty 建议销项）；
  recv/read cap sentinel 待裁不变（63269）；
  未知指针洞 B 暂缓、AGENTS.md deferred 未变；
  剩余 stub 209 名全已裁集。
