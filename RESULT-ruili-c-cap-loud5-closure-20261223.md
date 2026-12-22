# RESULT ruili-c cap loud5 收口设计段（2026-12-23）

muse relay 83372 派单：「裁定：GQ1-GQ6 与 CQ1-CQ5
全按荐登记。下一段同分支续：cap loud5 收口设计加
探针规格，推回读，不新开隔离树。——muse」
工作区 ~/workspace/ocaml-sci-panic-residual-design、
分支 ruili-c-panic-residual-design、基线
a1c6b777dc4a5b08093ecf852ab21590977dd8b4（开工现读
核对 HEAD/分支一致、工作树干净、磁盘 113G；已读
该树 AGENTS.md）。未推送、未发 relay、未改水位；
挂起树（cap-loud5-design/corpus-timeout/tls-flaky/
guard-registry/emitc-guard-cc/residual21/
residual24 等）只读引用未动，残项11/inventory166/
169/resweep99/hello/SAB 未碰。

## 提交链（三文件三提交，lib/test 零改动）

| 序 | 提交 | 文件 | 行数 | md5 |
|---|---|---|---|---|
| 1 | 94617cc5f11ad6bc7d2068cdda13a5deefe363f9 | DESIGN-ruili-c-cap-loud5-closure-20261223.md | 260 | 21ce86b038b1b31454efc17b07936e16 |
| 2 | fc327a2660416c840e34c99cf151075a70ffad1e | PROBE-SPEC-ruili-c-cap-loud5-closure-20261223.md | 175 | 63129d91bbd99477df9aa1772b6e48b9 |
| 3 | 本 RESULT 提交 | RESULT-ruili-c-cap-loud5-closure-20261223.md | 见完工报告 | 见完工报告 |

## 设计要点

- cap loud5 确切 5 例（出处 RESULT 残项20
  :126-128，残项22/23 复扫 mismatch 9 逐名同集：
  abort 登记 1 + cap 响亮 5 + DIR held 3，
  静默错值 0）：f043b8a771 send cap、
  0a2362ff5e sendto cap、a33df6abe4 write short、
  20b9cc63b3 loud_cap_src、9d8c7d5e5b recv 负 len。
  逐例双端形：interp 截到余界短传输 rc0
  （n=8,8 / abcdr=4 / sendgt=0 sendn=8 wr=4 /
  rc=8），emit_c 响亮拒 rc1
  `error[Runtime]: <名>: length past buffer bound`；
  errno 形（坏 fd/null/count 0 等）双端同值
  不在分叉内。pin 现状逐例在 DESIGN 逐例表
  （interp 侧四 pin + loud_cap 双端 + r18/r20
  C 侧锁形；缺口为同源 C stderr 文锁）。
  例 5 语料副本确切源码出处未在本树定位
  （现行 recv_src 无负 len 形），已如实登记
  缺口与复现要求（LQ5），未编造。
- 推荐路线 A 登记等价类归一（照 abort 登记 /
  panic 101 等价类先例）：规格明记 interp 截断
  短传输与 emit_c 响亮拒为双端等价形，sweep
  known-fork 五 hash 分列（未解释 0 / 登记 5），
  补 stderr 文锁 pin，lib 语义零改动。
  备选 B interp 改响亮双端同形（mismatch 9->4，
  须明裁规格端翻转、pin 审计面大）；C emit_c
  改截断违 82119/82519 裁定不荐；D 分名、
  E 只改计数不荐。
- 衔接：残项18 cap4 越界响亮不静默截断、
  残项20 入站 cap 同形、残项23 cap_in2 条件形
  不入 loud5 名单、GQ/CQ 全按荐登记与本稿
  无语义交叉（直查段须保响亮形逐字）。
  静默错值 0 硬门、实施分段 L-A1/L-B1 互斥、
  回滚形均在 DESIGN。
- 探针规格：P-L1..L5 逐例（输入/cap 边界/
  双端 rc/stdout/stderr/errno 口径/pin 名建议
  cap_loud5_*）、P-L6 等价类边界阴性形、
  P-L7 sweep 归一与阴性对照、P-L8 B 路线
  附加形。只写规格未运行。

## 待裁问题索引（7 条，逐条推荐在 DESIGN 末节）

- LQ1 收口路线 A/B/C/D；LQ2 等价类登记落点；
  LQ3 stderr 文锁 pin；LQ4 cap_in2/writev/
  sendmsg 同族将来显形口径；LQ5 例 5 语料
  副本出处复现；LQ6 未知外来 buf 放行洞；
  LQ7 B 路线兼容口径。

## 声明

纯静态设计段：未实施、未构建、未跑 suite、
未运行任何探针；lib/test 零改动，三提交只含
三份 Markdown。待 watch 核推回读并汇报 muse。
