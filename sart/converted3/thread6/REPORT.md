# sart 第三轮 线程6/8 — obj_encode relax + 入口 + bucket/余项

帮助对象：自己后端（SA→ASM 直出 .o 的 ELF 写出层）。
源（只读未改）：`sart-wt/lib/obj_encode.ml` 2811 行
sha256 `8c2150bd53bbf505…`，`obj_parse.ml` sha256 `95e7ad20…`。
基座：第二轮 thread7 `obj_encode_core.rt`（1084 源行）+
thread6 `obj_parse.rt` 全量（原样复制）。未 push，未碰 bob/sci。
复现：`python3 build.py`（多 crate + .rti 生成/复用 + 差分）。

## 本轮转完：源 662 行 → `obj_encode.rt` 2433 行（累计约 1746/2811）

| 源行 | 内容 |
|---|---|
| 23–67 | reg_index/is_xmm/is_high_byte/reg_needs_rex、fits_i8、pack1/2/3/append_packed |
| 309–402 | scale_bits、scratch_put_packed/imm、modrm/sib_byte、check_addr_reg、RM_HEAD |
| 588–628 | width_packed/width_w、check_mem_width、operand_width、cc_code_at 全别名表 |
| 1646–1671 | encode_item 分派（Label/Directive 真转，Inst 走桩见下） |
| 1704–2017 | **relax_text 314 行全转**：align_lb/zero_align_at/align_between、候选扫描（jmp .L / jcc 同段）、blocked、cand_lo/hi/disp 预解、4 轮单调收缩、events 压实（align pad 重算 0x90）、map_offset（label_seq 零 pad 归属）、labels/relocs/fixups 重映射、SA_NO_REL8 环境开关；build_elf 已恢复调用 + memo clear（源 2066–2070） |
| 2629–2661 | bucket_of_parse_why（bounded token、unknown mnemonic/directive/operand、空格→下划线） |
| 2703–2811 | **入口 109 行**：encode_classified/encode/encode_string_classified/encode_string/encode_feed，含首错优先、parse/encode/internal stage、feed 的 with_label 归因（context 优先于 last_label） |

默认不可变 + `let mut`/`&mut` 穿线；容器口径沿第二轮
（Hashtbl→HashMap、Bytes→Vec<u8>+slen、cons list→Vec 逻辑序、
exception→Result 且 fail 文案逐字）。

## 入口 delta（明说，不冒认）

- `encode_inst` 本体未转（见剩余）：桩对每条指令返回
  `unsupported instruction <mnem>`，encode_item 按源包装
  （`reject_bucket=encode/<shape>`、why=`line N: … (<mnem> <shape>)`），
  入口 reject 契约真实、指令字节不声称。
- OCaml string ELF 字节 → `Vec<u8>`。
- encode_feed 的存储闭包 → `FeedSink` 包装（sink+state）：
  feed 闭包收 `&mut FeedSink`，add_string/add_substring/add_char/
  add_chunk/set_context/stats；每次 add 先 drain obj_parse 队列
  并立即 encode（序与首错同源），失败粘性（后续 add 返回同一
  Reject，源是异常展开）。调用方须传播 `?`。
- encode_string_classified：parse_fold 不能因 encode 错中止，
  首个 encode 错锁存并胜过后续 parse 错（源序优先），尾部仍
  解析但不喂 item（仅性能 delta）。
- 意外 panic 不捕获（pilot std 表面无 catch_unwind 在用）；
  `internal:` why 仍归 internal bucket。源 catch exn→internal。
- 附带修第二轮一处 why 序差：alias sanity 源迭代 cons 序
  （逆定义序，最后定义的坏 alias 先报），core 原正序；
  差分 cyclic a/b 报 "a" vs 源 "b" 发现，已改逆序并注明。

## 探针亲测：141 + 7 检查全过，exit 42

`main.rt` 511 行：relax 集成场景 A（call PLT32、jmp .L→eb fe、
je→74 fa、jmp 前向→eb 01、符号值/rela 偏移重映射）、
B align pad 阻断、C 零 pad align 端点阻断、D 二阶轮次
（B 收缩使能 A，rel8 126/120）、E 命名 jmp 保 PLT32 而
命名 jcc 收缩、SA_NO_REL8 独立进程分支（7 检查）、
encode_string/encode_classified/encode、首错优先两向、
指令桩 shape bucket、bucket 直测、feed 分片（中行切分+
add_char+chunk）字节等同 encode_string 且 stats
（lines=22 fast=10 generic=12 last_label=buf context=ctxfn）、
feed parse/encode/finish 三类归因 + 粘性失败、reg/pack/
scratch/cc 小件。多 crate build rc=0 约 0.17s，probe 618,088B。

## .rti 真生成 + 复用

obj_parse.rti 20,676B / obj_encode.rti 31,889B（.rtc/.rtg/.rts
齐，obj_encode 依赖 obj_parse.rti 生成）；app 对预编译 .rti
构建约 0.06s、运行 exit 42（probe_rti 649,456B）。

## 差分：与 OCaml 原版 6/6 逐字节 + 11/11 字符串一致 ✅

`diff_check.py`：临时目录 ocamlopt 编原版（worktree 未动）。
probe.o（场景 A，1448B）/ entry.o（指令源，1088B）/
probe_b/c/d/e.o（608/600/720/752B）与原版 encode_string
等价 asm 输出 sha256 全同、byte_identical=True；
11 例 encode_string_classified 的 stage|bucket|why（含
unknown mnemonic/directive、unterminated mem、duplicate、
type-only、alias undefined、cyclic、unsupported section/type、
超长 mnemonic→other、OK 720）逐字一致。口径：6 场景字节
等价 + 11 例 reject 等价，不等于全表面等价（指令面未转）。

## 剩余：1066 行未转

- r/m 计划 + emit：403–587（185 行，mem_plan_into/rm_plan_into/
  emit_rm/emit_packed；State 的 rm_scratch/rm_reloc_* 字段随它回来）。
- encode_alu/mov/branch + encode_inst 全表：629–1509（881 行）。
  转完后删桩，encode_string/feed 即全表面。
- 文件头注释/open/exception（1–22）以 Result 口径标注代替。

## 产出（本目录，未 push）

`obj_encode.rt`、`obj_parse.rt`（第二轮原样）、`main.rt`、
`main_crate.rt`（build 生成）、`build.py`、`diff_check.py`、
`obj_{parse,encode}.{rti,rtc,rtg,rts}`、`bin/{probe,probe_rti,
probe.o,entry.o,probe_b/c/d/e.o}`、`logs/`。
