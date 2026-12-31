# sart 编译修复 thread4/8 obj — 结果

源（只读，未改）：`~/workspace/bear-ocaml/sart-wt/sart/thread4/`
（obj_encode.rt 2829 行 / obj_parse.rt 2146 行 / obj_encode_test.rt 507 行，
均为 OCaml 逐字转写 + 18 行头；rattle 是 Rust-like 语法，原样必挂解析）。
rattle：`rattle-compare-20261227/pkg/rattle`，`--unproved`；
std 走 `rt-refactor-pilot-20261231/bench.py` 的 pre/*.rti 复用模式。
未碰 bob/sci。

## 编译到哪（最小子集探针，已通过）

| 探针 | 行数 | 模式 | build rc | run exit | 编译 | 体积 |
|---|---:|---|---:|---:|---:|---:|
| `probe_obj.rt` | 171 | nostd | 0 | **42** | ~0.01–0.03s | 63,424B |
| `probe_obj_std.rt` | 91 | std .rti 复用 | 0 | **42** | ~0.08s | 106,520B |

复跑：`python3 build_probe.py`（两探针 build+run+报数）。

抽取/转换内容（行号 = obj_encode.rt）：
- ELF 常量：ET_REL=1、EM_X86_64=62、EV_CURRENT=1、ehsize/shentsize=64、
  sym/rela entsize=24、GRP_COMDAT=1（2469–2490、2495–2563）；
  SHT_NULL/PROGBITS/SYMTAB/STRTAB/RELA/NOBITS/GROUP=0/1/2/3/4/8/17
  （section_props 275–289、type_of 2425–2432）；
  SHF_WRITE/ALLOC/EXECINSTR=1/2/4、INFO_LINK=0x40、GROUP=0x200；
  R_X86_64_64/PC32/PLT32/32/32S=1/2/4/10/11（436/445/780/789/1620/2116）；
  STT_NOTYPE/OBJECT/FUNC/SECTION=0/1/2/3、STB_LOCAL/GLOBAL/WEAK=0/1/2、
  STV_HIDDEN=2、RM_HEAD=8。
- 小编码函数：fits_i8/i32/u32（65–67）、check_imm_width/sext→谓词
  （166–188）、pack1/2/3+append_packed（71–78）、scale_bits/modrm_byte/
  sib_byte（328–332、409–413）、width_packed/width_w（606–607）、
  section_props→kind 码版、align_up（2433）、ehdr/shdr 布局求和校验。
  fail/异常路径在探针里降为 bool/-1（语义差异已在文件头注明）。
- std 探针：build_elf 的 put 游标（2451–2490）→ `&mut Vec<u8>` 的
  put8/16/32/64 + put_ehdr（64B）/put_sym（24B）/put_rela（24B）/
  put_shdr（64B），逐字节断言 magic/ET_REL/EM/shoff/entsize、
  sym info|other<<8|shndx<<16、rela addend=-4 的 LE 0xfc 0xff…、
  shdr flags/link/info/entsize。首跑 exit=1 系探针自身断言偏移写错
  （link 字段当 size），已修并复跑 42；非 rattle/编码问题。

即：ELF 常量层 + 纯整数编码层 + Vec<u8> 字节写层已在 rattle 上闭环；
state/Hashtbl/Bytes/String/ADT 层未动（见下）。

## 两大文件错误普查（原样 nostd 编译）

解析器恢复后只报有限个错误，**错误数 ≠ 转换工作量**：
obj_encode **21 errors**（expected a type×7、an item×5、`{`×4、
a name×2、a string/`[`/`;`×1；首错 1:1 OCaml 注释 `(*`，
其后 86/193/201/214/222/1692/2624 均为 `type x = {` 记录声明），
obj_parse **8 errors**（a type×4、`[`×3、an item×1；首错 1:1，
37/40/50/82 为 type 声明），obj_encode_test 2 errors（附带）。
日志：`logs/obj_encode.nostd.log`、`logs/obj_parse.nostd.log`、
`logs/obj_encode_test.nostd.log`。

文本构造普查（`census.py`→`census.json`，正则计数、含注释/字符串内
误报，仅作规模标尺）：

| 构造 | obj_encode 2829行 | obj_parse 2146行 |
|---|---:|---:|
| 顶层 let / let rec | 68 / 5 | 144 / 35 |
| type / exception / open | 7 / 1 / 1 | 9 / 2 / 0 |
| match / function / if-then | 122 / 18 / 280 | 76 / 6 / 256 |
| mutable 字段 / ref / `:=` / `<-` / incr·decr | 32 / 37 / 42 / 99 / 6 | 14 / 58 / 59 / 31 / 50 |
| raise / try | 1 / 5 | 46 / 2 |
| Hashtbl. / Buffer. / Bytes. | 100 / 9 / 92 | 83 / 25 / 13 |
| String. / List. / Array. | 39 / 66 / 24 | 157 / 26 / 9 |
| Int64. / Int32. / Char. | 36 / 7 / 53 | 50 / 0 / 50 |
| Some/None / Ok/Error | 129 / 34 | 150 / 11 |
| 字符串字面量 / char 字面量 / int64 `L` | 577 / 76 / 77 | 539 / 265 / 29 |
| lor/land/lsl/lsr / `::` / `->` | 176 / 37 / 602 | 72 / 17 / 305 |
| 含 OCaml 标记行 | 1020 / 2829 (36%) | 662 / 2146 (31%) |

## 剩余（未做，按依赖序）

1. 类型层：obj_parse 的 reg/mem/operand/directive/item ADT（37–82）
   + obj_encode 的 section/reloc/fixup/state/symbol/reject 记录
   → rattle struct/enum；`open Obj_parse` 跨 crate 依赖与
   obj_parse.rti/obj_encode.rti 草案对齐（源 NOTES 待决 2）。
2. 容器语义定版（源 NOTES 待决 1）：Hashtbl（183 处）/Bytes（105）/
   Buffer（34）/Array 在 rattle std 的对应物与 mut 绑定规则；
   这是两文件最大单点阻塞，定版前 state 层（encode 222–274、
   parse line_sink）无法落码。
3. 异常→Result：Enc_fallback/Fallback 共 47 处 raise + fail 的
   Printf.ksprintf 格式化；check_* 等 fail 路径需全量改签名。
4. 字符串层：String. 196 处 + 1116 个字符串字面量（助记符/段名表）
   + parse 的 char/slice 热路径（string_index 145 处）；
   section_props/cc_code_at 的字符串 match 尚未转换（探针用 kind 码绕过）。
5. 本体函数：encode_inst（865–1527，约 660 行）、relax_text
   （1722–2035）、build_elf 本体（2036–2623，探针只抽了常量与
   entry 写）、parse_line/sink_* 全量——均未转换、未编译。
6. obj_encode_test.rt 507 行未转换；探针断言是手写期望值，
   未与 OCaml 原版做差分（等价证明未做）。

结论：最小子集（262 行探针）编译+运行通过；两大文件仍停在
解析层（21/8 errors 为恢复上限），本体 4975 行待类型/容器
语义定版后逐函数转换。
