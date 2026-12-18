# RESULT ruili-c 残差总览评估段 2026-12-19

只读评估，无代码改动。基线 ruili-c 头
`03cc497a36e234956da5d63fb53be10c9cab2b8a`（已推送远程，
全量 824/1 tls flaky），本机 `~/workspace/ocaml-sci`，
工作树干净，OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace，
未连 25027，未碰 SAB/仓 AGENTS.md（已读，C deferred 与
派工冲突按派工走）。本段复核五项登记残差现状与定价，
不重测旧形（各评估 RESULT 探针读数沿用），仅核码面
未动点。

## 总览表

| # | 残差 | 性质 | 定价 | 建议 |
|---|---|---|---|---|
| 1 | merge A（emit_asm 文本序 reg_ty） | 静默错值 | 250–400 行 | 做，请 muse 裁序 |
| 2 | unknown B（derived 注册） | 越界/崩溃分叉 | 150–250 行生成 C | 暂缓，待支持面裁定 |
| 3 | repeat count 上限/C 展开 | 资源面 OOM | 上限 2 行 / 根治 30–60 行 | 上限随手、根治请裁 |
| 4 | recv/epoll sentinel | 安全侧分叉 | 保 0 / shadow 40–80+ | 保登记（63269） |
| 5 | 仓 AGENTS.md deferred | 文档失实 | B 最小修订 6–10 行 | 裁 B 并定归属 |

## 1. merge A

现状未动：`lib/emit_asm.ml:733` reg_ty 仍单趟文本序
Hashtbl 扫描，消费者 emit_op lhs（:247）与 variadic
extra 分类（:592）。merge 四形（fi/if/loop/zext2）
静默错值、emit_c 流敏感冲突响亮，结论同
merge-unknown 评估 §1；其后 div 符号性、stack/const、
repeat A、resweep15–17 落地均未触此面。
A 移植流敏感分析 250–400 行，唯一不缩表面方案；
B 文本序冲突响亮 20–30 行误杀合法重定型，不推荐。
这是五项中唯一「合法程序静默错值」项，优先级最高。

## 2. unknown B

A+F 后状态未变。past-tail/before_base/freed/wild
分叉同 merge-unknown 评估 §2。B 150–250 行生成 C
+ 增长/失效协议（环内条目无界、free generation、
地址复用）。语料 ptr_add 仅 1 处，覆盖面即手写
slack 形。past-tail 算术解引用不裁为支持面则继续
暂缓；裁支持面则全价接受协议。请 muse 裁支持面，
不裁则不投入。

## 3. repeat count 上限 / C 展开

repeat A 已落地（flattener:1769/1772 count>=0、
byte 0..255 解析期 trap，三端同响亮）。残差：
count 无上限，合法大 repeat（如 2^31）解释器实分配、
build-c const_bytes 展开 OOM、asm `.fill` 一行，
资源面分叉（repeat 评估 §1）。
- 上限对齐注册表 1 GiB：A 落点加
  count<=1073741824 约 2 行，超限三端同响亮；
  但 512 MiB 合法形 C 展开巨文件/OOM 仍在。
- 根治 emit_c 指定初始化/填充循环：30–60 行，
  语料无大 repeat，收益面窄。
建议上限 2 行随下一 flattener 小段顺手，根治请
muse 裁是否值得。

## 4. recv / epoll sentinel

recv/read cap sentinel-on-cap muse 63269 已裁保，
15 站点未转换，结论不变。epoll wait sentinel 6
同类（partial-epoll 评估 §四：buf<max*16 时 C 返
6/0、解释器零增长 0/count；`return 6;` 全 emit_c
206 处通用 sentinel，本段复核计数未变）。shadow
化须 max*16 上界 staging，大 max 仍需 sentinel
兜底，不闭合。建议保登记，零投入；仅当 muse
改裁 recv 口径时一并重估。

## 5. 仓 AGENTS.md

现状未动（本段已读原文）：方向仍「只做 x86-64 ASM，
C 暂不处理」、测试数 89、命令表无 build-c、施工
顺序三阶段。与盘上事实（build-c 现行、core 1119
镜像、suite 824、resweep17 match 116）冲突四处，
同 agents-global 评估 §1。每段 RESULT 续登记冲突。
B 最小修订 6–10 行（措辞已拟入该 RESULT），属文档
非语义，但仓约定文件未授权 ruili 改。请 muse 裁 B
并定归属；全文重写需 bear 确认 ASM 线现状。

## 排序建议（请 muse 裁）

1. merge A——唯一合法程序静默错值，先行。
2. AGENTS B——6–10 行消除每段登记税，归属定了即做。
3. repeat 上限 2 行——随手项，根治另裁。
4. unknown B——等支持面裁定，不裁不投入。
5. recv/epoll——保登记，零投入。

其余登记（global null A、vars_json A、os 表 A、
partial C 不做/D·E 随 runtime、flattener 单 token
面、剩余 stub 209 全已裁集）本段未复核，维持原裁。

## 全量与产物

全量 **825 passed; 0 failed; 0 skipped**，无失败名
（基线 824/1 tls flaky 本轮绿，总数 825 一致；
suite 残留已删未提交）。
本 RESULT 单提交收尾，bundle 更新（prerequisite
30b3d93）。

## 残差

- 五项排序请 muse 裁；recv sentinel 待裁不变
  （63269）；AGENTS.md deferred 未变；剩余 stub
  209 名全已裁集。
