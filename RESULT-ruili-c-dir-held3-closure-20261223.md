# RESULT ruili-c mismatch DIR held3 收口设计段（2026-12-23）

muse relay 83256 派单独立设计段（cap-loud5 设计树
挂起登记、不催放行，本段不动挂起树）。工作区
~/workspace/ocaml-sci-dir-held3-design、分支
ruili-c-dir-held3-design、基线 abort 设计头
b5f84a898b6d08f85a7546a7a150efa646fe9328（开工现读
核对 HEAD/分支一致、工作树干净、磁盘 113G，已读
AGENTS.md）。纯静态设计：不改 lib/ 与 test/、
不构建、不跑 suite、不运行探针或树内程序、
不推送、不发 relay、不改水位；挂起树
（cap-loud5/residual21/residual24 等）与残项11/
inventory166/169/resweep99/ococ hello 未碰。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | b5f84a8 | abort 设计头 |
| 1 | 08747d2 | DESIGN DIR held3 收口 D0/D1/D2（muse 83256） |
| 2 | cef1ab1 | PROBE-SPEC DIR held3 A-F 形（muse 83256） |
| 3 | 本 RESULT 提交 | 读数与 DQ 摘要（muse 83256） |

## 文件

| 文件 | 行数 | md5 |
|---|---|---|
| DESIGN-ruili-c-dir-held3-closure-20261223.md | 264 | 81b2f71ba256fb110ca3a5f32d64124b |
| PROBE-SPEC-ruili-c-dir-held3-closure-20261223.md | 118 | ca5e24ddfcc104dd1246cd61c7478b60 |
| RESULT-ruili-c-dir-held3-closure-20261223.md | 本文件（行数/md5 以完工汇报现读为准） | — |

lib/test 零改声明：本段三提交只新增上述三份
根目录文档，lib/ 与 test/ 任何文件零改动
（git diff 基线..HEAD --stat 只含三文档，
完工汇报附核）。未构建、未跑 suite、未运行
探针声明：全段只读文档与源码文本（grep/读行/
字面量 md5 核对），无构建/测试/探针执行。

## 设计结论摘要

- DIR held3 三例确切形（hash 以 test loud pin
  字面量 md5 前 10 位现算核对对上）：0222a233a8
  stack buf closedir（interp exited1 响亮文 /
  C SIGABRT -6）、ede20be5ee readdir(0)
  （interp exited1 / C SIGSEGV -11）、aa9973f338
  stack buf readdir（interp exited1 / C rc0，
  de=NULL/ENOTDIR 真形、程序不查）。语料478
  mismatch9 = abort1+cap响亮5+DIR held3，
  静默错值 0（残项20/22/23 逐名不变）。
- 根因同一缺口：interp 无 DIR 来源（opendir
  未实现、inventory166 held），closedir 非空/
  readdir 任意指针响亮拒（lib/interp.ml
  :26619-26661、:27907-27958）；emit_c 直连真
  libc 且 L5 守卫明记排除 DIR（lib/emit_c.ml
  :4236-4237）；ASM 三名 grep 0 处、静态推断
  stub exit99（未实测）。合法对照：closedir(0)
  双端 -1/22 已 pin，emit_c rt DIR 真枚举已 pin
  ——外来 DIR 是现有合法 C 面。
- 推荐路线 D0->D1(待裁)->D2(166 后)：D0 登记
  known-fork + sweep 归一 + pin 锁现形（零 lib
  改，与 abort AB0 同批、aa997 标非等价）；
  D1 emit_c 窄守卫只拒可证非 DIR 形（readdir
  NULL、registry inbound 缓冲），保外来 DIR 与
  closedir NULL 真形，收语料 3 例；D2 随
  inventory166 放行做 opendir+DIR 注册表，
  兑现 inventory151/168 接口边界。拒绝 emit_c
  全响亮（破 rt DIR 面）、interp 返错误码
  （静默 EOF，168 明拒）。
- 衔接：abort AB0 同批归一口径；panic B0 不
  抢序、ASM stub99 同类登记；cap 响亮5 挂起树
  不动、known-fork 名单分形登记（方向相反）。
- 探针规格：A 组语料三例现形锁、B 组合法对照、
  C 组 D1 窄守卫十形、D 组 ASM 现形锁、E 组
  D2 真 DIR 形（166 放行后才可运行）、F 组
  sweep 归一三形，每形触发构造/三端预期/
  判定门/段映射。

## DQ 清单摘要（详见 DESIGN，编号 DQ1-DQ7）

- DQ1 档位：D0 先行+D1 待裁+D2 随 166（荐）。
- DQ2 D0 与 abort AB0 同批名单（荐）。
- DQ3 D1 窄守卫探针先行后实施（荐）/ 等 D2。
- DQ4 D1 文与 interp 逐字同（荐）。
- DQ5 ASM stub99 登记随 D2 修（荐）。
- DQ6 D2 emit_c opendir 入注册表统一校验（荐）。
- DQ7 aa997 非等价 known-fork 单列（荐）。

待 watch 核推回读并汇报 muse；本段未推送。
