# RESULT ruili-c repeat/merge/unknown 复核评估段 2026-12-19

只读评估，无代码改动。基线 ruili-c 头
`1cc010fa0c4507dcd617f1b32003ad646f11005a`（已推送远程，
全量 817/1 tls flaky），本机 `~/workspace/ocaml-sci`，
工作树干净，OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace，
未连 25027，未碰 SAB/仓 AGENTS.md（已读，C deferred 与
派工冲突按派工走）。探针 scratch
`~/workspace/ocaml-sci-tmp/repeat-eval/`（probe.py + .sa/.c/.s，
解释器/build-c/build-asm+as 三路）。

## 1. repeat 负 count/byte>255 三端形态

stack/const 段登记项实测，六形：

- neg_count（repeat:-1 of 'A'）：解释器 rc2 未捕获
  `Invalid_argument("Bytes.create")`；build-c rc2 同因
  （const_bytes String.make 发射期异常）；build-asm rc0
  发 `.fill -1, 1, 65`，as rc0 仅 Warning
  `repeat < 0; .fill ignored`——**asm 静默空 const**，
  与另两端崩溃分叉，非仅形态不一。
- byte300（repeat:3 of 300）：解释器/build-c rc2
  `Invalid_argument("Char.chr")`；asm `.fill 3, 1, 300`
  as rc0 无警告，字节截断 44 静默错值。
- byte_neg（repeat:3 of -1）：同上 rc2/rc2，asm
  `.fill 3, 1, -1` 截断 255 静默。
- count0/byte255 对照三端 rc0 一致。
- count_huge（repeat:2147483648）：解释器 rc0（2 GiB
  Bytes 实分配）；build-c **OOM 被杀**（const_bytes
  String.make 展开 2 GiB 后逐字节发射）；build-asm rc0
  `.fill` 一行，.s 仅 25,198 B。C 端展开是资源面
  分叉，合法大 repeat 亦中招（1 GiB 上限内同形，
  只是程度）。

定价与建议：
- A flattener 解析期校验（count>=0、byte 0..255，
  repeat_info 落点一处 trap Forbidden_syntax）：
  约 6–10 行，三端同响亮、形态统一，零表面收缩
  （非法形本无合法语义）。建议做小段。
- count 上限：与注册表 1 GiB 形对齐在 A 内加
  count<=1073741824 约 2 行；但合法 512 MiB repeat
  的 C 展开 OOM/巨文件仍在，根治须 emit_c 改
  指定初始化/填充循环约 30–60 行，是否值得请
  muse 裁（语料无大 repeat）。
- B 各端分别修（interp/emit_c 捕获转 trap、emit_asm
  校验）：三处重复，不推荐。

## 2. merge A 复核

merge/unknown 评估 §1 后 div 符号性、stack/const、
resweep16 已落地，emit_asm reg_ty 仍单趟文本序
（lib/emit_asm.ml:733 Hashtbl 扫描未动），merge
四形静默错值结论不变。A 移植流敏感分析定价
250–400 行不变，建议不变，请 muse 裁。

## 3. unknown B 复核

A+F 后状态未变（本轮未复测旧形，无相关提交），
B 定价 150–250 行生成 C + 增长/失效协议不变，
建议不变：past-tail 不裁支持面则继续暂缓，请
muse 裁。

## 全量与产物

全量 **818 passed; 0 failed; 0 skipped**，无失败名
（基线 817/1 tls flaky 本轮绿，总数 818 一致；
suite 残留已删未提交）。
本 RESULT 单提交收尾，bundle 更新（prerequisite
30b3d93）。

## 残差

- repeat A 小段、count 上限/C 展开、merge A、
  unknown B 均请 muse 裁；recv sentinel 待裁不变
  （63269）；AGENTS.md deferred 未变；剩余 stub
  209 名全已裁集。
