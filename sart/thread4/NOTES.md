# thread4/8 sart 抄袭 — obj_encode / emit-obj（rattle .rt + .rti 预留）

源：`~/workspace/bear-ocaml/wasm-replay-20261231/repo`
目标：`~/workspace/bear-ocaml/sart-copy-20261231/thread4/`
方法：仅 cp/sed/cat 逐字转写 + 头注；**严禁且未做编译/运行证明**（未编译、未运行任何 .rt/.rti/源文件；只做了 `wc`/`grep`/`cmp`/`sha256sum` 文本核对）。

## 文件与行数

| 源 | 源行数 | 目标 | 目标行数 | 说明 |
|---|---:|---|---:|---|
| `lib/obj_encode.ml` | 2811 | `obj_encode.rt` | 2829 | 18 行头 + 正文逐字 |
| `lib/obj_parse.ml` | 2128 | `obj_parse.rt` | 2146 | 18 行头 + 正文逐字 |
| `test/obj_encode_test.ml` | 489 | `obj_encode_test.rt` | 507 | 18 行头 + 正文逐字；测试可执行，无 .rti |
| —（预留） | — | `obj_encode.rti` | 29 | 预编译接口复用预留，见下 |
| —（预留） | — | `obj_parse.rti` | 96 | 类型块 sed 逐字摘自源 + 导出 val 草案 |
| — | — | `NOTES.md` | 本文件 | 可变点清单 |

逐字核对：三份 .rt 去掉 18 行头后与源文件 `cmp` 逐字节一致（VERBATIM-OK ×3）。
源 sha256：obj_encode.ml `8c2150bd53bbf5050b3c94b497572261a1be2434338c7937076ba97e9ff74657`；
obj_parse.ml `95e7ad20914ae377441e2e73053341bb999db6f8873f301e7ed4d8be20b58e39`；
obj_encode_test.ml `9542802f6ab2d0f7af1e1f4aea1edf66cdd85ad9b3bcac0b48d8663a86e09f25`。
下文行号均为**源文件行号**；.rt 内行号 = 源行号 + 18。

## 可变性约定（每份 .rt 头已注明）

- 默认不可变：普通 `let` 不可重赋值。
- 只有 `let mut`（及 mut 记录字段）可重赋值。
- 正文逐字保留 OCaml 拼写，以下拼写即未来转 `let mut` 的**全部**候选点，普通 `let` 不动：
  `let x = ref …` / `!x` / `x := …` / `incr`·`decr` → `let mut x`；
  `mutable` 字段 / `r.f <- …` → mut 字段；
  `Hashtbl`/`Buffer`/`Bytes`/`Array` 原地写 → 需定版：容器内部可变，还是绑定本身须 `let mut`（未定，见文末待决）。
- 绑定不可变但内容可变的（如 `let t = Hashtbl.create …` 后 `Hashtbl.replace t …`）单独列出，不与 `let mut` 混同。

## .rti 预编译接口复用（结构预留，头/NOTES 已注明）

- 配对：`obj_parse.rt`↔`obj_parse.rti`、`obj_encode.rt`↔`obj_encode.rti`；`obj_encode_test.rt` 无 .rti（测试入口）。
- 复用边界：下游只消费 .rti（类型 + 导出 val），不重解析 .rt 正文；`obj_encode` 对 `Obj_parse` 只经 `obj_parse.rti`（`item`/`sink_stats`/`line_sink`），测试经两份 .rti 消费两模块。
- 预编译缓存键预留：.rti 自身摘要 + 编译器版本（obj_encode.rti 另加 obj_parse.rti 摘要），防版本错配假绿；本线程只预留结构，未实现、未验证。
- 导出面收窄：`obj_parse.rti` 导出 reg/mem/operand/directive/item/fallback/sink_stats/stats 类型（sed 逐字摘源 20–68、1638–1647、1880–1884 行）+ `find_reg/parse_fold/parse/shape_stats/sink_*`；`line_sink` 在 .rti 中**不透明**（sk_* mut 字段不外露，只能经 sink_* 改状态）。
  `obj_encode.rti` 只导出 `reject` 类型 + `encode_classified/encode/encode_string_classified/encode_string/encode_feed`；encoder `state`、section Bytes、reloc/fixup 列表、`rm_*` scratch 全部不导出。
- .rti 无 `let mut` 导出绑定；语法为预留草案，待 rattle .rti 定版后对齐，未编译未运行。

## 可变点计数（grep 文本计数，非语义证明）

| 文件 | mut 字段声明 | `ref` 词 | `:=` | `<-` | incr/decr | Hashtbl. 提及/写 | Buffer. | Bytes 原地写 | Array.make/set 等 |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| obj_encode | 31 | 36 | 41 | 98 | 6 | 100 / 20 | 9 | 79 | 9 |
| obj_parse | 13 | 57 | 58 | 30 | 50 | 83 / 9 | 25 | 7 | 1 |
| obj_encode_test | 0 | 1 | 0 | 0 | 1 | 0 | 0 | 0 | 0 |

（Hashtbl 写 = replace/add/clear/remove；Bytes 原地写 = set/unsafe_set/blit/blit_string/fill/set_int*。）

## obj_parse.rt 可变点

### mut 记录字段（13，全部在 line_sink，1651–1664）
`sk_buf sk_len sk_line_no sk_equ_names sk_fast_n sk_generic_n sk_equ_n sk_total sk_last sk_chunks_n sk_ctx sk_pos sk_pos_i`
（`sk_emit`、`sk_equ_tbl` 绑定不可变；sk_equ_tbl 内容可变。）写入集中 sink_*（1681、1693、1700、1779–1873、2011–2116）。

### `let … = ref` 局部（→ `let mut`）
- trim 140 `i j`；parse_imm 172 `ok`、179 `acc`；split 192–194 `parts depth inq start i`；
- parse_mem 225–229 `base index disp rip_label label i sign first`；
- unescape 368 `i`、381 `v k`；strip_comment 604–606 `inq cut i`；
- parse_line 632–662 `items rest i j`（多处同名不同作用域）；
- expand_equ 1475–1546 `def_ranges bad j i chunk ri k d`；
- parse_fold 1581 `acc`（emit 闭包捕获，1584 `acc :=`）；
- sink_substitute 1722–1752 `i chunk replaced j k d`；sink_line 1783 `i`；
- shape_stats 1888 `insts`、1890 `c`；
- sink_substitute_range 1931–1961 `i chunk replaced j k d`；sink_add_chunk 2103 `acc`。

### 绑定不可变、内容可变的容器
- 顶层表：`reg_table`（73，Hashtbl.create 96 后 replace 填充）、`reg_operand_table`（106）；slice 表 buckets `Array.make 512`（715）+ `buckets.(b) <-`（719）。
- 局部：expand_equ `defs` Hashtbl（1474）；shape_stats `shapes` Hashtbl（1887，replace 计数）；line_sink `sk_equ_tbl`（1670）。
- Buffer：367、437、1508、1721、1930（add_char/add_string/contents）；Bytes：`sk_buf` create 1669、扩容 blit+回填 1698–1700。
- 只读冻结候选（初始化后无写）：`st_operands`、`imm_cache`（Array.init，类型可变但正文无元素写）——转写时应按不可变处理，勿误标 let mut。

## obj_encode.rt 可变点

### mut 记录字段（31）
- section（70–73）：`sbytes slen salign spresent`
- reloc（177）：`roff`；fixup（185–188）：`foff fstart fshort`
- state（206–235）：`sec_order cur cur_sec cur_no_inst sec_stack group_order label_order alias_order relocs fixups aligns seq ref_order reject_bucket`
- state scratch（245–254）：`rm_len rm_rex_b rm_rex_x rm_force_rex rm_reloc_off rm_reloc_ty rm_reloc_label rm_reloc_add`
- symbol（1676）：`sym_name_off`（strtab 回填）
写入遍布 sec_add_*/add_imm/add_fill_*（82–145）、emit_rm/emit_packed（410–585）、encode_directive/encode_item（1512–1667）、relaxation（1852 起 fx.fshort/roff/foff/fstart 重映射）。

### state 内绑定不可变、内容可变的容器（new_state 2666–2682）
Hashtbl：`sections sec_group hiddens labels globals weaks types aliases label_seq referenced`（10 个）；
Bytes：`rm_scratch`（32B 指令 scratch，emit_rm/rm_plan 原地写，非重入，见源 236–243 注）。

### `let … = ref` 局部（→ `let mut`）
- encode_branch 780 `kind`；
- relaxation 1722–1987：`lo hi cands changed nshort events align_slack out_len pos adj j text_labels`；
- build_elf 2078–2433：`fixup_relocs patches needed_section_syms cell last_bucket`（2198，内含三元 ref 组）`bc`（2206）`final_names locals globals n_local n_global cur`（2433，ELF 写游标）。

### 局部可变容器
- Array：relaxation `cand_lo/cand_hi/cand_fwd/cand_disp`（1800–1803）、`short/prefix`（1817–1818）、`enew_start/enew_len`（1895–1896）、`edelta_prefix`（1926），元素写 1807–1838、1905 起；
- Bytes：section `sbytes` 原地写/扩容（77–145、546–585）、relaxation 输出 `out`（1893）、ELF 输出 `out`（2432，set_int*/blit 回填，含 fixup patch 2535–2537）；
- Hashtbl memo/索引：`resolve_memo`（2027）、`reloc_target_memo`/`key_cells`（2149–2150，cell 为 ref）、`relocs_by_sec_tbl`（2197）、`sec_index_tbl`（2251）、`seen`（2275）、strtab `offsets`（2362）、`sec_offsets`（2416）；
- Buffer：strtab `buf`（2360–2371）。

## obj_encode_test.rt 可变点

- 唯一可变点：顶层 `let failures = ref 0`（5）+ `incr failures`（10）→ `let mut failures`。
- 其余绑定默认不可变；无 mut 字段、无 Hashtbl/Buffer/Bytes/Array 原地写。

## 待决（不在本线程定版）

1. rattle 容器语义：Hashtbl/Buffer/Bytes/Array 是内部可变（绑定可保持不可变）还是须 `let mut` 绑定——影响上表全部容器点的标注方式。
2. .rti 语法定版后，obj_parse.rti/obj_encode.rti 的 val 签名需逐条对齐（现为预留草案）；`encode_feed` 的 feed 参数类型按正文推定 `line_sink -> unit`。
3. 本线程未编译、未运行、未做等价证明；正文逐字性只由 cmp 保证，语义等价待后续线程在 rattle 定版后验证。
