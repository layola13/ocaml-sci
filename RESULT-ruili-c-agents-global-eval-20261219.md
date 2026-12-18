# RESULT ruili-c AGENTS.md / global null / vars_json / os_user_info 评估

日期：2026-12-19（CST）
基线：`ruili-c` 头 `ba6f0c855d8bf4e6c800f910024d92b98151e00f`
（已推送远程，全量 771/0），本机 `~/workspace/ocaml-sci`，
工作树干净，OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace，
未连 25027，未碰 SAB/仓 AGENTS.md（只读）/emit_asm/解释器。
只读评估，无代码改动；20 形双端实测，scratch
`~/workspace/ocaml-sci-tmp/agents-global-eval/`
（probe.py、results.txt、suite.log）。

## 1. 仓 AGENTS.md C deferred 措辞

现状（原文要点）：方向「只做 x86-64 ASM，其他平台
（JS/LLVM/WASM/C）暂不处理」；施工顺序基础语法→ASM 覆盖→
sa_std 推广；「不在当前范围：…JS/LLVM/WASM/C 后端发码…
相关 CLI 子命令保留，但响亮报错（deferred）」；工具链节
测试数写 89 项、命令表无 build-c。

与盘上事实冲突四处：

- `build-c` 是现行 CLI（bin/main.ml 有命令与实现），
  emit_c 已镜像 core 1119 + builtin 8 + math 20 + libc 15，
  剩余 weak stub 209 全已裁强符号/不镜像集；C 不是 deferred。
- 全量 suite 现 771 例，非 89。
- 施工顺序三阶段均已越过：sa_std 全面覆盖基本完成
  （resweep14 match 97、mismatch 1 已登记）。
- JS/LLVM/WASM 子命令仍在 CLI 表中（build-js/build-ll/
  build-wasm），其真实状态本段未验，不宜在改版中顺手断言。

每段 RESULT 都要登记「AGENTS.md deferred 与派工冲突，
按派工走」，新工人先读到的是错误方向。定价：

- A 保现状：零成本，冲突登记无限续。
- B 最小修订（建议）：只改方向段 + 范围段 + 测试数三处，
  约 6–10 行。建议措辞：「方向已定（2026-12）：x86-64 ASM
  与 C99（build-c，emit_c）双后端；JS/LLVM/WASM 暂不处理。
  先保证基础语法与语义正确，sa_std 覆盖已基本完成，
  残差见各 RESULT 登记。」「不在当前范围：SAB 二进制
  互通、JS/LLVM/WASM 后端发码、包管理子系统。」
  测试数改「700+ 项（以 test_sci 尾行读数为准）」防再 stale。
- C 全文重写（含施工顺序、工具链、双后端约定）：
  约 40–60 行，需 muse/bear 确认 ASM 线现状，本段无据。

建议 muse 裁 B 并定归属（ruili 可代改，属文档非语义；
但仓约定文件历来未授权 ruili 改，故本段未动）。

## 2. global null key/value crash-vs-return-1

6 臂（u64_add/set/set_once/get、bytes_set/get）实测：

| 形 | 解释器 | C |
|---|---|---|
| null key, klen=3（六臂） | Runtime expected pointer, exit 1 | return 1 |
| bytes_set null value, vlen=3 | 同上 exit 1 | return 1 |
| null key, klen=0 | ok（空 key，set/get 往返 7） | 同 |
| null value, vlen=0 | ok（空值往返） | 同 |
| klen=-1 | ok（63 位截断视空） | 同 |
| bytes_get null buf, cap=16 | ok return 0（decode None 跳写） | 同 return 0 |
| u64_get null out | Runtime store to non-pointer, exit 1 | return 0（slot 跳写） |
| klen=2^40 | PANIC 101, exit 229 | return 1（DATA_MAX cap） |

根源：解释器 `bytes_of_ptr` 对非指针值抛 Runtime_error
未捕获；C `sa_cx_st_in` 把 len>0 null / 超 cap 标 bad，
各臂 return 1。非 global 独有：`sa_cx_st_in` 在 emit_c
有 59 处引用，整个 string 组同形（解释器崩、C 返 1），
与 json 空 key（muse 63522 裁 A+ 保哨兵）同类。

定价：

- A 保 return 1（建议）：零成本，安全侧；与 json 裁定、
  data over-read cap 哨兵先例一致。null out 跳写、
  超长 return 1 一并保登记。
- B C 崩溃对齐 exit(1)：st_in bad 处约 3–5 行，但波及
  string 组全部 59 引用面，出货程序 null key 直接死，
  且 wild 非 null 指针仍不可对齐；不推荐（同 json B 否决）。
- C 修解释器返 1：6 臂加 guard 约 15–20 行 interp，
  但只修 global 留 string 组其余臂同崩，口径不一致；
  全族修约 40–60 行且动 bear 解释器面，归属请 muse 裁。
- D panic 101：约 3 行，exit 229 与解释器 exit 1 仍分叉，
  无收益。

建议 muse 裁 A 保登记（或 C 全族修并定归属）。

## 3. vars_json extra 多键序

实测（env 仅 BASEK/AAA，set_var 插入 ZZA..ZZH 八键 +
覆盖 BASEK=9）：

- base 段双端一致：environ 序，覆盖值生效
  （BASEK=9 在原位）。
- extra 段：解释器 Hashtbl fold 序
  ZZF,ZZC,ZZE,ZZD,ZZH,ZZA,ZZG,ZZB，5 次复跑逐字相同
  （默认种子确定，但序由 hash/表容量决定，增删键即变）；
  C 插入序 ZZA..ZZH。集合与值双端相同，仅序分叉。

定价：

- A 保插入序（建议）：零成本。JSON 数组序语义上是
  键值集合，解析方不应依赖 extra 序；C 序还更可预期。
- B 双端排序：解释器 extra 排序约 3 行 + C 插入排序
  约 15–25 行，序 canonical；动解释器面。
- C C 镜像 Hashtbl fold：需复刻 OCaml hash 种子与
  扩容时序，不可行/不值得。
- D 解释器改插入序（override 表换有序结构）：
  约 20–40 行 interp，动 env 全族查表。

建议 muse 裁 A 保登记；若下游有字节级 golden 依赖，
再裁 B。

## 4. os_user_info 表分离

解释器 `it.handles` 一表四族共用：ee_new、os_user_info、
hash_new/update/digest 写，ui_username/buf_length/
hash_update 读，sa_js_value_release 删。C 四表分离
（crypto hash 表、env users 表、js ee/cb 表），
计数器同为 next_handle 基数 100000，句柄号本身一致。
跨族实测（getlogin 失败 uname="user"）：

| 形 | 解释器 | C |
|---|---|---|
| hash_new → ui_username | len 0, "" | len 4, "user" |
| ee_new → ui_username | len 0, "" | len 4, "user" |
| os_user_info → buf_length | 4 | 0 |
| os → hash_update(+X) → ui_username | "userX" len 5 | "user" len 4 |
| os → hash_digest → ui_username | len 32（零字节串） | len 4 |
| os → js_value_release → ui_username | "user"（已删） | "user"（本就 miss） |

末形因 uname 恰为 "user" 双端同读数，删除语义实际
仍分叉（uname≠"user" 时显形）。

定价：

- A 保分离（建议）：零成本。跨族读是句柄误用，
  正常程序不跨族；C 读数（miss→"user"/0）安全侧。
- B C 统一表：共享 handles 表须跨 crypto/env/js 三个
  条件发射块（crypto_present/env_present/js_present
  各自门控），要抽公共 prelude 块 + 三族改查表 +
  js_release 删表 + 保留名，约 80–150 行 emit_c，
  且单族程序也要带表。为误用面付此价不值。
- C 修解释器分表：handles 拆 hash/os 两表（ee 只写
  空串可删），约 20–30 行 interp，跨读变 C 口径；
  动 bear 面，归属请 muse 裁。
- D 生成头注释登记跨族误用：约 2 行，与 partial
  override 头注释同体例，可随 A 一并做。

建议 muse 裁 A（+D 可选）保登记。

## 全量读数

**771 passed; 0 failed; 0 skipped**，无失败名
（suite 残留已删未提交，工作树干净）。

## 残差

- 四项均待 muse 裁（AGENTS B 归属、global A/C、
  vars_json A/B、os 表 A/C）。
- recv sentinel 待裁不变（63269）；未知指针洞 B 暂缓、
  emit_asm 分叉（上段评估）未变；剩余 stub 209 名
  全已裁强符号/不镜像集。

代推请求：请主会话推送分支 `ruili-c` 本头并回读
（本段未自行推送）。
