# sart 第二轮 线程7/8 — obj_encode 本体核心子集

帮助对象：自己后端（SA→ASM 直出 .o 的 ELF 写出层）。
源（只读未改）：`sart-wt/lib/obj_encode.ml` 2811 行，
sha256 `8c2150bd53bbf505…`。注：worktree HEAD 实测 `9b40d6e`，
与任务简报的远端 `cd20751` 不一致；本轮读的是 worktree 字节。
未 push，未碰 bob/sci（例子自写）。

## 转完：源 1084 行 → `obj_encode_core.rt` 1475 行

| 源行 | 内容 |
|---|---|
| 68–147 | section 存储 + sec_add_*/add_imm/fill 写 |
| 148–174 | check_imm_width/sext（+ fits_i32/u32） |
| 175–308 | reloc/fixup/align_rec/state 记录、section_props、get/cur_section、reference、is_local_label |
| 1510–1672 | switch_section、encode_directive 全表、Label_def |
| 1674–1702 | symbol 记录、type_code |
| 2018–2605 | build_elf 本体：alias 解析/校验、fixup→patch/reloc、content/group 选段、reloc 分类（section sym vs 命名 sym）+ 分桶合并、符号表（local/section/global、first_global）、strtab/shstrtab、布局、ehdr/payload/sym/rela/group/shdr 写、patch 回填、cursor 校验 |
| 2606–2628、2662–2701 | reject 记录、bucket_of_encode_why、new_state、finish_state |

唯一删改：build_elf 里的 `relax_text` 调用去掉（未转，见剩余）；
fixup 的 `fshort` 照常 honoured，只是没有放松遍去置它。
`Directive` 枚举镜像 Obj_parse 指令 ADT 形状（D_ascii 载
`Vec<u8>`，OCaml string 本就是字节）。

## 容器语义（与 thread6 口径对齐并标注，文件头有全表）

第一轮 thread5/6 已定：list→`Vec<T>`、ref/mutable→`let mut`+
`&mut` 穿线、owned 字段 struct/enum 须 `#[derive(Drop)]`、
String 需 std `.rti` 复用。本轮沿用，并补上第一轮悬置的
Hashtbl 定版（亲测 pilot std `.rti` 内有）：

- `Hashtbl.t` → `std::collections::HashMap`
  （`use std::collections::HashMap;`）；`(string,unit)` 集 →
  `HashMap<String, ()>`。迭代序两边都未指定：globals/weaks
  fold 尾巴进符号序、type-only 扫描继承这一未定序，已标注。
- `Bytes.t + slen` → `Vec<u8> + slen:i64`：Vec 管容量增长
  （sec_ensure 消失），slen 独立保留因 .bss NOBITS 只涨
  slen 不物化字节（slen 可超过 bytes.len()）。
- `Buffer.t`（strtab）→ `Vec<u8>`；ref cell（key_cells）→
  `HashMap<String,i64>` 回填（-1=未填）。
- cons list → `Vec<T>` 存逻辑序（创建/定义/发射序），
  各处 `List.rev` 消失；唯一可观察的扫描序
  （needed_section_syms：fixup 发射序 + direct 逆发射序扫描、
  cons 成逆 first-seen 进符号表）在 build_elf 里显式复刻。
- exception → `Result<T,String>`，fail 文案逐字保留，
  bucket_of_encode_why 不变。cur_sec 缓存与 rm_scratch
  状态随 encode_inst 一起不在子集内（前者纯性能）。

## 编译探针亲测：通过，93 项检查全过，exit 42

`python3 build.py`（rattle `--unproved` + pilot pre/*.rti
复用，app 依赖 core,std）：build rc=0，约 0.09–0.21s，
`bin/probe` 315,456B，运行 exit 42。
`main.rt`（370 行）构造完整场景：global/hidden/weak/type/
.set alias、call PLT32 fixup、.L rel8 patch、.quad 本地
label（→section sym+addend）与 .quad global、COMDAT
push/popsection group、rodata ascii+align、data quad/word、
bss zero、note.GNU-stack；产出 ELF 后逐字段解析校验
（ehdr、12 section、12 symbol、first_global=8、3 条 rela
升序与 addend、group payload/link/info、patch 字节），
外加 5 条错误路径（duplicate label / unsupported section /
cyclic .set / type-only / undefined local label 的 bucket）
与 imm 宽度、section_props 表。首跑 1 项失败系探针期望写错：
无 .globl 的 .set alias 按源语义是 LOCAL（info 0x02，继承
@function 类型）而非 global，已按源改正并注明。

## 差分：与 OCaml 原版字节一致 ✅

`python3 diff_check.py`：把 worktree 的
`lib/{obj_parse,obj_encode}.ml` 复制到临时目录 ocamlopt
编译（worktree 未动），用等价 asm 文本走原版
`encode_string`（含其 relax_text 把 jmp .L 放松到 rel8），
与 rattle 探针产出的 `bin/probe.o` 逐字节比：
**1448B，sha256 `0a63853c…28241` 两边相同，byte_identical=True**
（`logs/diff.log`）。`readelf -a bin/probe.o` rc=0，
COMDAT group / rela / symtab 解析正常（`logs/readelf.log`）。
口径：一个场景的字节等价，不等于全表面等价。

## 剩余：1727 行未转

- r/m 计划 + encode_inst 全表：309–1509，1201 行（最大块，
  需 Obj_parse reg/mem/operand ADT 先转；state 的
  rm_scratch/rm_reloc_* 字段随它回来）。
- relax_text：1704–2017，314 行（aligns/label_seq 已在
  state 里备好；转完后 build_elf 恢复调用 + memo clear）。
- 入口 encode/encode_string/encode_feed：2703–2811，109 行
  （需 Obj_parse item/parse_fold/sink）。
- reg/pack/scratch 小件：23–67，45 行；文件头/open/
  exception/fail 与段间空行 25 行。
- bucket_of_parse_why：2629–2661，33 行（属 parse 侧）。

## 产出（本目录，未 push）

`obj_encode_core.rt`、`main.rt`、`build.py`、`diff_check.py`、
`bin/{probe,probe.o}`、`logs/{build,run,build_run,diff,readelf}.log`。
