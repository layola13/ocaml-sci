# RESULT ruili-c errno-location 评估（2026-12-19）

只读评估，无代码改动。基线 `50431a351d195c167ca52c98cefcdddb20330361`
（已推送远程，全量 897/0），本机 `~/workspace/ocaml-sci`，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace，未连 25027，
未碰 SAB/仓 AGENTS.md（已读，C deferred 与派工冲突按派工走）。
探针 scratch `~/workspace/ocaml-sci-tmp/errno-loc-eval/`。
strerror A 已关闭子集面，本段评估 strerror-eval 选项 B 余面
`__errno_location` 数值模型。

## 现状现读

- 解释器：`__errno_location` unknown extern rc1（strerror-eval
  实测，未变）。errno 模型仍消息串单槽 `file_errno : string ref`
  （初值 "Success"，置位点现读 26 处，较 strerror-eval 时 23 处
  +3，mkstemp/remove 等新面），无数值码。perror 读串槽；
  strerror 44 码表 + 按码缓存块已在（strerror A）。
- emit_c：直连集无 `__errno_location`，生成 C 不含 errno.h，
  弱 stub 可编译、运行诊断 rc1。emit_asm stub exit 99。
- sweep 278 程序零命中。合法程序无静默错值，纯可用性分叉。

## glibc 语义钉（本段探针复测）

- 恒返同址，初值 0；errno=13 后 *p=13；写 *p=2 后 perror 印
  "No such file or directory"；fopen 缺失后 *p=2；成功 fopen
  不改槽（预置 0 仍 0）；写 -5 后 strerror(*p)="Unknown
  error -5"。槽即 errno 本体，非副本，写后 perror/strerror
  立即随动。

## 地基与风险

- 数值化地基已半备：strerror 码表可反用（码→串），perror 改
  strerror(码) 一行形；缺串→码与 Unix 变体→码映射。
- 26 置位点分三类：Unix.error_message e（须变体→数值表，
  约 30 变体）、固定串（Invalid argument=22、Is a directory
  =21、File exists=17、Bad file descriptor=9、Input/output
  error=5，直改码）、msg 透传（上游串，须追源改码，风险点）。
- 槽块：4 字节静态块为权威源，置位点写槽字节而非 ref；
  程序 i32 load/store 槽、perror 读槽。别名/宽度风险：i64
  写槽越界入邻字节、槽块被 free/越界写、持槽指针跨置位
  读新值（glibc 同形，正确）。块模型 id<<40 先例现成
  （strerror_cache）。
- emit_c：直连集 +1 名 + 自声明原型一行（fileno POSIX 形，
  !_WIN32 守卫；windows 为 _errno，登记分叉）。
- 线程：解释器单线程模型，槽单例与 glibc TLS 形在单线程
  程序不可区分；多线程面本就同步模型，登记。

## 选项定价（请 muse 裁）

- A 数值全改（推荐）：槽块 + 26 置位点改码 + 变体映射表 +
  perror 读槽 + 直连/原型。约 120–180 行 + 探针两例
  （interp/emit_c 同源差分：读初值、失败置码、写槽后
  perror/strerror 随动、成功不改槽）。
- B 只加槽读面（置位仍串槽、槽恒 0）：写后 perror 不随动，
  静默错值新面，不推荐。
- C 只补 emit_c 直连：分叉反转（C 可用、解释器 rc1），
  不推荐。
- D 保登记：零成本，errno 数值面继续不可用。

## 全量

本段现跑两遍皆 896 passed; 1 failed; 0 skipped，失败名
`tls server asm 1302 mtls openssl` 既往 flaky（基线 897/0）。

## 残差

AGENTS B 归属、unknown B 支持面、demos 语料落点、
errno-location A/B/C/D 待 muse 裁；tmpnam/tempnam 保登记；
recv sentinel 已裁保不变（63269）；剩余 stub 209 名全已裁集，
待镜像 0。
