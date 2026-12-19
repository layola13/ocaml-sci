# RESULT ruili-c strerror 评估（2026-12-19）

只读评估，无代码改动。基线 `5c95d144272db31fcd5319c3d1a0f842483d0871`
（已推送远程，全量 891/0），本机 `~/workspace/ocaml-sci`，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace，未连 25027，
未碰 SAB/仓 AGENTS.md（已读，C deferred 与派工冲突按派工走）。
探针 scratch `~/workspace/ocaml-sci-tmp/strerror-eval/`。
errno A 已关闭更新面分叉，本段评估 errno-eval 选项 B/C 余面。

## 现状三端实测

- 解释器：strerror、__errno_location 皆 unknown extern rc1。
  errno 模型仍为消息串单槽 `file_errno : string ref`（初值
  "Success"，置位点现读 23 处），无数值码。
- emit_c：strerror 弱 stub 与 string.h conflicting types
  （void *(int32_t) vs char *(int)）cc 失败；__errno_location
  生成 C 不含 errno.h，弱 stub 可编译、运行诊断 stub rc1
  （POSIX 名形，同 getline 先例）。直连集两名皆缺席。
- emit_asm：两名 stub exit 99。
- sweep 278 程序两名零命中。合法程序无静默错值，纯可用性
  分叉（解释器/asm 不可用，C 端 strerror 不可编译）。

## glibc 语义钉

- strerror(0)="Success"，2/9/21/22/39/40/110 皆标准串；
  未知码顺序实测 "Unknown error -1" / "Unknown error 9999"
  （同 printf 形，静态缓冲覆写：同批传参 sneg/sbig 串扰，
  评估探针首版即撞）。
- 已知码指针互异（strerror(2) != strerror(9)，内容互不
  覆写）；未知码共用静态缓冲。strerror 不改 errno。
- __errno_location 恒返同址；fopen 缺失后 *p=2；写 *p=42
  后同址读回 42；写 13 后 perror 印 "Permission denied"，
  strerror(*p) 随之。槽即 errno 本体，非副本。

## 地基与风险

- strerror 需 int→消息映射：OCaml `Unix.error_message` 只收
  Unix.error 变体，无数值入口；既有 `fs_err_code` 是
  SA_STD_ERR 小码（1–6），非 errno 数值，不可复用。须内嵌
  glibc 码表（常用码子集 + "Unknown error N" 回退，或全表
  约 130 码逐串对齐，locale 固定 C 形）。
- 返回指针需静态缓冲块（块模型 id<<40，getline 先例）：
  单缓冲重写则跨调用持指针内容被覆（glibc 已知码不覆，
  分叉）；按码缓存块则已知码形对、未知码互异（glibc 共用，
  分叉）。二选一登记。
- __errno_location 需数值模型全改：23 处消息串置位改置码
  （Unix 变体→数值映射表 + 固定串点改 EINVAL/EBADF/EISDIR
  等码），perror 改 strerror(码)；槽块 4 字节须为权威源，
  程序 store 后 perror/strerror 立即随动，置位点写槽字节
  而非 ref。别名/宽度（i32 load/store、越界写槽）风险面
  大于 strerror 本身。
- emit_c：strerror 直连集 +1 行即解冲突（string.h 已含）；
  __errno_location 直连 + 自带原型一行（fileno POSIX 原型
  形，_WIN32 守卫，windows 为 _errno）。

## 选项定价（请 muse 裁）

- A strerror 子集（推荐）：解释器分支 + 常用码表（约
  30–40 码，覆盖现置位面与常见码）+ 未知码回退 + 按码
  缓存静态块 + 直连集 1 行。约 70–110 行 + 探针两例。
  不动 errno 数值模型，perror 形不变。
- B A + __errno_location：数值模型全改（23 置位点 + 变体
  映射表 + 槽权威化），约 +120–180 行，探针三例。关闭
  errno 族全形，风险在槽别名与置位点漏改。
- C 只补直连集两名（+原型）：C 端可用、解释器仍缺席，
  分叉反转，不推荐。
- D 保登记：可用性分叉登记不变。

## 全量

本段现跑 **891 passed; 0 failed; 0 skipped**，无失败名（383s）。

## 残差

AGENTS B 归属、unknown B 支持面、demos 语料落点、
strerror A/B/C/D 待 muse 裁；tmpnam 保登记；recv sentinel
已裁保不变（63269）；剩余 stub 209 名全已裁集，待镜像 0。
