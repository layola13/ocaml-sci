# sart 第六轮 线程1/8 emit_builtins 空档 mega 门（2026-12-31）

帮助对象：我自己后端。结论：**源区间 97616..105327 共 7,712 行
全转（第五轮 RESULT 写空档 8,712 系算术笔误，区间本身无误），
行账 accounted 7,712/7,712，人工队列空；dtls 子门调用的
emit_dtls_server_asm（6968..9640，2,673 行，此前各批未转）一并
全转，行账 2,673/2,673；16 个 scenario 与 OCaml oracle 段输出
逐字节一致，模板 sha 207/207（gap 52 + dtls 155）且 207/207
至少在一个 scenario 实际发出，rattle 探针 exit 42。**
未 push，bob/sci 未碰，sart-wt 只读未改（git status 空）。
默认不可变+let mut（仅 for 循环计数）。

## 区间与结构

batch4 56199..79496、batch5 79497..97615、batch6
105328..125548，本空档补齐后 **9641..125548 连续无空档**，
剩余 125549..145492 共 19,944 行（batch7 收尾）。

结构：外门 97616..97735 `exists_undef {|261 名|} ||
!gate_http_server_v2 || exists_undef {|3 名|} ||
!gate_http_server_v2 then begin`（`!` 是 OCaml 解引用），其块
越过 105327 续入 batch6 及以后；内门 98115..105327
`exists_undef {|340 名|} || !gate_http_server_v2`，105327 的
`end;` 只关内门。emit_mega_gap 在段尾本地关外门，段输出不受
影响。内容：probe/JSON buffer 家族、dtls ctx+子门（97992，
undef 发 emit_dtls_server_asm、否则发桩）、TLS 1.3 client
整段、ChaCha20-Poly1305 生成器、shaped-cert declared 子门
×2、HelloRetryRequest 重试、P-256 keygen/ECDH。

**两处结构更正（差分/标记实测）**：

1. 本区间**不在** gate_http_mega 块内（该块 28786..30988）：
   oracle START 标记（97616 前）空 sig 也发出。batch6 的
   enclosing mega 说法不成立，其 mega guard 冗余但无害——
   外门触发名全带 mega 前缀，外门开必 mega 开。本批已去
   guard，组装时 batch6 的 guard 可一并去掉。
2. 内门名单（340 名）是外门名单（264 名）的超集（另含换行
   碎片名 sa_http_server/_v2/sa_http_server_websocket），且
   两门共用 `!gate_http_server_v2` 析取项，故**外门开必内门
   开**，不存在 outer-only 姿态。

## 变换（tools/transform.py → src/batch_gap.rt 10,428 行）

行账 gap：模板 span 7,185（52 个 TG_ const）、条件行 297、
代码变换 153、生成器 40、注释 36、blank 1。helper：模板
span 1,799（155 个 TD_ const）、代码变换 770、注释 102、
生成器 1（函数头）、blank 1。模板合计 188,749B。

模式：e/l `{|..|}` 模板、e/l `".."`、f `"..%d.." arg` 与
e (Printf.sprintf ..) → format!、if exists_undef 原始名单/
!gate 解引用/not dynamic/declared、for..done → while、
dtls if-then-helper-else-桩、helper let 偏移常量
（`let a = N and b = M in`）。本地生成器 let 抽为顶层 fn
（带 buf 参数）：cc_qr 99254（含嵌套 fn st）、cc_segment
99612、cc_affine 100993（y_out: Option<&str>，match
None/Some 照转）；coef 数组 99406 → `[[i64;5];5]`，
coef.(i).(j) → coef[i as usize][j as usize]。rattle 均接受
（嵌套 fn/Option/数组下标）。

## 门禁（tools/gate.py，logs/gate.log）

Oracle 段差分：round3 逐字 oracle 副本（oracle/src +
manifest）仅插入两行标记（oracle/build.sh）：START 在
97616 前（锚点 97735 唯一行回退 119 行，整段 7,712 行与源
逐行校验相等；helper 2,673 行亦校验），END 在 105328 前
（105327 `end;` 后、外门内）。START 无条件发出，END 缺失
即外门关、段定义为空。Scenario 名单由
tools/make_scenarios.py 从区间非模板代码提取 205 个名字
生成（四张 exists_undef 名单 + declared 名）。

1. 模板 sha：207/207 OK（源 raw 复算 + 生成 const 比对），
   发射覆盖 207/207。
2. rattle 探针：build.py 编译 rc=0（0.19s，--unproved，
   std .rti 复用），bin/app 562,488B，运行 exit 42。
3. 字节 diff 16/16 OK（负控 1 字节变异被检出）：

| scenario | gap B | oracle 段 B |
|---|---:|---:|
| 01_empty | 0 | 0 |
| 02_mega_only_static | 0 | 0 |
| 03_mega_only_dynamic | 0 | 0 |
| 04_all_extern_static | 220,363 | 220,363 |
| 05_all_extern_dynamic | 218,408 | 218,408 |
| 06_all_defined_static | 167,901 | 167,901 |
| 07_all_normal_runtime | 220,363 | 220,363 |
| 08_subset_mixed | 220,363 | 220,363 |
| 09_called_only | 0 | 0 |
| 10_one_name_static | 163,241 | 163,241 |
| 11_dtls_only_static | 215,703 | 215,703 |
| 12_inner_only_static | 163,241 | 163,241 |
| 13_shaped_declared_defined | 167,901 | 167,901 |
| 14_gate_http_server_v2_defined | 163,241 | 163,241 |
| 15_outer_defined_mega | 0 | 0 |
| 16_one_name_dynamic | 161,286 | 161,286 |

注：06 all-defined 仍发 167,901B——v2 any-gate 析取项与
defined 状态无关，外/内门照开、dtls 走桩、shaped declared
照发，两侧一致。13 与 06 同字节（shaped declared 决定
cert 段，dtls 桩同）。10/12/14 同字节（单名触发外+内、
dtls 桩、shaped 关）。04/07/08 同字节（runtime defined
恒假；subset 已含全部子门触发名）。dynamic 差 1,955B
（not-dynamic 臂）。未覆盖：带证明档（--unproved）；
xmm15/thr 本区间未用；差分只覆盖 16 个门组合，非全组合
证明。

## 错误与修复（实测）

变换首跑人工队列非空三类，均已修并重跑全绿：cond 正则
`\|` 双反斜杠致 exists_undef 未替换、sprintf 参数
`(16 + 4 * i)` 形状未覆盖、探针 `\\n` 多一层转义致
@@END 标记不匹配；另 helper `let l s = e s in` 被 let 常量
模式抢先误转，编译报错后调序。scenario 首版误设
outer-only（内门名单超集，见上），改选名并加断言钉死。

复现：`python3 tools/make_scenarios.py && sh oracle/build.sh
&& python3 build.py && python3 tools/gate.py`。
下一批：125549..145492 收尾（19,944 行）；组装时注意外门
97616 块跨 gap+batch6+尾部，emit_mega_gap/batch6 的本地
关门与 batch6 mega guard 需对账去掉。
