# sart 第七轮 线程1/8 整链接全部 builtins batch1-7+gap+dtls（2026-12-31）

帮助对象：我自己后端。结论：**全部 builtins 整链接完成，默认口径
16 样本整 .s 差分 14/16 delta=0 逐字节全等；余 2 样本 delta
427B/48B 全是默认 inline 段（关 inline 口径 16/16 delta=0，
builtins 本体 0 差异字节）。第六轮 thread5 的三处 insert 差额
全闭：b6_netx_http2 312,675B→0、gate_v2 312,836B→0、
modify_allocst 312B→0。** 未 push，bob/sci 未碰，sart-wt 只读
未改（git status 空，头 7cd763b）。默认不可变+let mut（沿用各件）。

## 组装（build.py 机械拼装，断言守卫）

基座 round6 thread5 整链（batch1-6）原样拷贝 parts/samples/
obj_parse/obj_encode；新增件按源序插入 builtins 模块同一
`@@BATCH123@@` 标记处，glue 依次
`emit_batch1..5 → emit_mega_gap → emit_batch6 → emit_batch7`：

| 件 | 来源 | 说明 |
|---|---|---|
| 18f gap+dtls | round6 thread1 `src/batch_gap.rt` 10,428 行 | 源 97616..105327 + dtls helper 6968..9640 |
| 18g2 batch7 helpers | round6 thread2 prelude 逐字抽取 | word_in + tui_needed..ts_gen_* |
| 18g external | round4 thread8 `generated.rt` 10,576 行 | Dyn_loader/Dlcodec/Tui/Quic_h3 + dispatch + BUILTIN_EXTERNS_RAW |
| 18h batch7 | round6 thread2 `src/batch7.rt` 19,401 行 | 源 125549..145492，返回 tui_needed |

机械变换（全断言）：external 模板名 T0001..T0201 与 batch1/2
重名改 TX 前缀（201 定义+201 使用，模板文本内 0 命中）；
batch7 ENCLOSING_UNDEF_1/2 与 batch6 字面逐字节相同去重；
Sig 加 kind/fid 字段（batch7 stub loop/fn_label 用），glue 按
round6 thread2 kind 码映射 FuncKind（0 normal 1 extern
2 export_decl 3 test 4 exported 5 ffi 6 gpu）；helpers 适配
owned-String Sig（&Sig/&name）；TAIL_ASM 在 sa_mp_pcount 锚点
切分，glue 按 emit_batch7 返回的 tui_needed 拼
sa_tui_slots/sa_tui_next 两行（源 146577..146580）。
batch6 的 mega guard 按 round6 thread1 结论冗余无害，保留未动。
`src/app.rt` 167,094 行 4,407,787B，rattle 编译 rc=0 约 2.4s
（--unproved，std .rti 复用），`bin/sa` 5,675,640B。
干净重建（删 bin/diff/app.rt）复现全绿。

## 差分（diff_check.py → logs/diff.log，fails=0）

**默认口径**（清掉全部 SA_* 环境，不关 inline/constprop/DCE），
oracle 复用 /tmp/sart-r4t6-ocaml，跑前验其 lib/+bin/ 与
sart-wt `diff -rq` 空。样本自写（新增 dtls_gap/tls_client_gap/
tui_stub/pg_mysql_bcrypt/uncalled_extern/export_decl）。

| 样本 | sart .s | OCaml .s | delta | 裁定 |
|---|---:|---:|---:|---|
| hello | 57,380 | 57,380 | **0** | 全等 |
| fib | 58,265 | 58,265 | **0** | 全等 |
| args8 | 58,359 | 58,786 | 427 | inline 段，见下 |
| alloc | 60,047 | 60,047 | **0** | 全等 |
| b4_net_toml_b64 | 201,597 | 201,597 | **0** | 全等 |
| b5_unix_mlkem | 115,797 | 115,797 | **0** | 全等 |
| b6_netx_http2 | 930,381 | 930,381 | **0** | 全等（原差 312,675 闭） |
| gate_v2 | 996,368 | 996,368 | **0** | 全等（原差 312,836 闭） |
| defined_suppress | 61,774 | 61,822 | 48 | inline 段，见下 |
| modify_allocst | 61,764 | 61,764 | **0** | 全等（原差 312 闭，尾部 stub） |
| dtls_gap | 1,085,424 | 1,085,424 | **0** | 全等（dtls helper 本体） |
| tls_client_gap | 912,016 | 912,016 | **0** | 全等（gap 内门+ecdsa pfx） |
| tui_stub | 83,297 | 83,297 | **0** | 全等（tui dispatch+slots+extern stub） |
| pg_mysql_bcrypt | 455,604 | 455,604 | **0** | 全等（batch7 顶层门） |
| uncalled_extern | 1,186,039 | 1,186,039 | **0** | 全等（未调用声明仍开门，默认 DCE 不剪） |
| export_decl | 57,607 | 57,607 | **0** | 全等（stub loop export_decl 臂） |

args8/defined_suppress 的 delta 分解全部落在用户 main 函数段
（sum8/sa_toml_parse 被默认 inline 展开：帧扩大+物化），
builtins 段无 opcode；副口径 `SA_NO_INLINE=1 SA_NO_CONSTPROP=1
SA_DCE=no` 下 16/16 delta=0 逐字节全等，证明 builtins 整链接
本身 0 差异，默认 delta 纯 inline 未接线（其他线）。
sart 两口径输出逐字节相同（本链未接 inline/constprop/DCE，
env 不影响输出，脚本断言）。

附带门禁：16 样本×2 口径两侧 .s `as` 汇编全 rc=0；
hello/fib/args8/alloc 默认口径三路运行 stdout+rc 一致；
普查 sa_tui_slots/extern stub/export stub/dtls 标签/b64 表
两侧各恰 1 处；负控 1 字节变异被检出。

## 剩余 / 下一步

1. 默认口径全等面差 inline（args8 427B、defined 48B 样本级）：
   inline/constprop/DCE 接线后默认口径应 16/16 delta=0。
2. dynamic/object/runtime 姿态仍未接（glue 恒 static/whole）：
   batch7 dynamic dispatch、runtime defined 恒假、object 模式
   emit_builtins 跳过均未在整链验证。
3. obj_encode 覆盖缺口沿用 round6（fchs/1f 本地标签两侧同拒），
   本轮未测 --emit-obj。

复现：`python3 build.py && python3 diff_check.py`
（oracle 复用 /tmp/sart-r4t6-ocaml）。
