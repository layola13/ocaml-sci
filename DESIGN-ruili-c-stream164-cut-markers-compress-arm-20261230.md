# DESIGN ruili-c 段164 extern_core 标记清 + compress 登记臂（2026-12-30）

依据：用户 2026-12-30 20:40 CST 主会话放行段164 执行 +
muse relay 108548 派单。范围 = 段163 RESULT 残留面第 3、4 条：
(3) `extern_core_*_cut` 等 cut 标记未清；(4)
`sa_std_compress_supported` core body 无 extern_core 登记臂。
47 类型差避开（待 BEAR，不碰）。基线头 `3328bf4`（段163
knife5 RESULT，已推远端回读，uncovered0，suite2847/0/0 分段，
流式仍 shadow 未切默认），tracked 干净（既有 untracked
scratch 不动、不删）。本轮只收这一段，不开下一段；不碰 held
（residual11/21/24/25、inventory166/169、resweep99、ococ
hello、SAB）；不合并 ruili-c；默认流式不切；不推送、不发
relay、不改水位/memory，完工待 watch 核推回读汇报 muse。
staging 只落树内 `.tmp/stream164/`，禁 /tmp staging、禁整
env 探查，凭证不入文件/日志/提交。

## 消费者盘点（基线亲核）

`lib/emit_c.ml` 内 `let <name>_cut = true in` 共 34 个，
全部恒 true，无一处被赋 false、无 env/参数来源：

- 动态/静态族开关 7 个：`cond_dyn_cut`（dyn_close 默认参）、
  `argc_builtin_cut`、`fs_nh_std_cut`、`thr_fd_sig_cut`、
  `thr_other_cut`（emit_family_pieces ~cut: 共 9 处）、
  `header_cut`（header family_span 构造 1 处）、
  `extern_weak_cut`（dyn_close ~cut: 2 处）。
- extern_core 批次开关 27 个：`extern_core_cut`（段116
  sa_global）+ fs_env/http_client/http_server/net_thr/
  http_fmt/netx_rsa_modstate/ecdsa_x509_ed25519_time/
  thr_spawn/tls_client_shaped/ssh/tls_server/process/ws/
  pthread/http2/net/fd/signal/aes/bcrypt/io/last/unicode/
  fs/close/sha256（段117-162），唯一消费者是
  `core_batch_refs`（14858 起）每臂三元组第三元，汇入
  返回值 `(refs, batch_cut)`，再由 externs 发射循环
  （63217 起）传 `dyn_close ~cut:batch_cut`。
- `emit_family_pieces ?(cut = true)` 与
  `dyn_close ?(cut = cond_dyn_cut)` 的 cut 形参：生产调用
  全部传恒 true 标记或默认，无 false 调用。
- `family_span.fs_cut` 字段：生产构造点 3 处
  （emit_family_pieces、dyn_close、header 直构），清标记后
  恒 true；分析侧消费者在 blocklist 分析
  （65767/65775/65796：aligned 且 fs_cut 才读声明
  verdict/refs 并记 from_family，否则保守 root +
  词法 refs）与 constpool 归属（66542：in_family 要求
  fs_cut）。test 合成 span 构造 116 处，其中 uncut
  （fs_cut=false）形验证 shadow 记账与保守 root 语义
  （synthetic_shadow_uncut 等 pin 面）。
- test 内 34 个标记名各出现 1 次，均为注释提及
  （如 240144 `extern_core_sha256_cut=false` 历史叙述），
  无代码引用，删标记不牵连 test 编译。

`sa_std_compress_supported`：在 core_externs（667）与
compress_externs（1939）名单内，emit_core 臂在 58057
（`n >= 1`，body 调 `sa_cx_comp_supported(ptr_p 0)`，
无 prelude、无 status 臂）；但 `core_batch_refs` 无此名臂
（其余 5 个 compress 名同样无臂，段163 只实测
supported 一名 uncovered=1，本段口径只补 supported 一臂，
不扩面）。无臂时 externs 循环走 `None -> emit_core s`
不登记 family，body 作 untagged 保守 root
（段163 pin `untagged|sa_std_compress_supported||false|true`，
test 240527）。compress helper 族 compress_decl
（7631，sa_cx_comp_* 17 名 droppable）已登记，helper
closure 由既有族承载。

## 每标记裁定

清（34 个恒 true 局部标记全清，真删除非改名）：

1. 删 34 个 `let *_cut = true in` 定义及其专属注释块
   （段109 cond_dyn 的 collector 机制注释保留、只去
   shadow/cut 尾句；其余批次注释随定义删，历史在各段
   RESULT/registry 内，不靠源码注释存档）。
2. `emit_family_pieces`/`dyn_close` 删 `?cut` 形参，
   构造 `fs_cut = true` 直写；9+3 处 `~cut:` 调用点去参。
3. `core_batch_refs` 三元组降二元组 `(helpers, status)`，
   返回值只剩 refs 列表；发射循环 `Some refs`、
   dyn_close 不再传 cut。臂的 helpers/status/arity guard
   一字不动。
4. header 构造 `fs_cut = true` 直写。

保留（逐个说明，不冒称全清）：

- `family_span.fs_cut` 字段与分析侧 uncut 分支保留。
  理由：它不是恒 true 标记，而是 shadow/cut 语义机制
  本身——下一批新族登记仍走「shadow 先行（fs_cut=false，
  对齐计数但 verdict/refs 保守）、dual 全零后切」流程
  （段88-162 每批皆此形，compress 臂本段即以此机制
  验证）；且 test 116 处合成 span 的 uncut 形是该语义
  的 pin 面，删字段须重写全部合成 pin 并放弃 shadow
  流程，超出本段口径。生产路径清标记后 fs_cut 恒 true，
  语义与基线逐字节同；字段保留登记为残留，待 shadow
  流程本身退役时再删。
- 历史注释中提及 cut/shadow 的段落叙述（family decl
  头注释等）保留：是登记来历记录，不是开关。

## compress 登记臂

`core_batch_refs` 末尾（sha256 臂后）加一臂，仿段162
单 helper 形：

```
| "sa_std_compress_supported" when n >= 1 ->
    Some ([ "sa_cx_comp_supported" ], false)
```

arity guard 与 emit_core 臂同（n>=1）；单 helper value、
无 prelude、无 status 臂（status=false；fallible 声明时
refs 公式自带 sa_fallible）。refs 公式不变：
SA_CORE_LINK + 自名 + helper + 每参 sa_p<i> +
(sa_fallible iff fallible-or-status) + (sa_fr iff status)。
登记后该 body 成 extern_core 动态族 root unit
（root_names=[sa_std_compress_supported]），
fam_uncovered 该形状 1->0；生成 C 字节须不变（登记只改
记账/verdict 来源，body 文本与闭包保留集不变，须证明）。

pin 同步面：test 240520 附近 blocklist163
residual_conservative_root 期望
`fr_uncovered=1` + untagged 列表，补臂后改为
uncovered=0、列表空、aligned 增 1（实测数写入 pin，
语义变化在 RESULT 明示：该形状由保守 root 转登记
root，字节不变）。其余 pin 若因计数变化红，逐处核因
同步，不机械改数掩盖回归。

## 红探针与字节不变证明

- 红探针先行（改前失败/改后过）：minim 程序
  （段163 pin 同源 src）基线读数 uncovered=1 +
  untagged 列表 + 默认 C md5/字节；补臂后 uncovered=0、
  C md5 同基线。cut 标记清的红探针：基线 grep
  `let \w+_cut = true` 计数 34，改后 0，且
  `~cut:`/`?cut`/`batch_cut` 计数 0（fs_cut 字段保留
  除外，单独计数说明）。
- hello md5 须仍 `c522e7de0392ba0f47aab8e55550d8fc`
  35049B；478 四模式语料 1452 份 md5 对段163
  corpus-after diffs 0、四模式总量全同、dual 计数
  全同（compress 名不在 478 语料触发面，预期 dual
  差 0；若有差逐例核因）。
- suite 分段（SEG_ONLY 既有机制，仿段163 seg163.py
  改 stream164 路径）：A 四段 + B + tail，单次上限
  10 分钟，judge by failing names，如实报分段读数
  不冒充整跑；新 pin blocklist164 7 检（仿 blocklist163
  式：compress 覆盖/条件声明/合成 shadow uncut 仍活/
  verdict 登记/记账恒等/逃生独立/report 字段），
  基线 2847 + 7 = 2854 预期。
- 478 全扫 interp vs C mismatch 须 0，分类口径同段163
  （match/timeout 等如实，30s 单跑复核 timeout 例）。
- registry change_log 202->203 + evidence jsonl 新文件，
  validate/generate/check-view/gate 全过，记
  registry_sha256；harness 计数 pin 同步（仿段163）。

## 提交序列

DESIGN（本文件）/ 实现（cut 标记清 + compress 臂，
可 checkpoint）/ pin（blocklist164 7 检 + 163 残差 pin
同步）/ registry / RESULT，提交信息带 (relay 108548)。
`bin/main.ml`、`lib/compile.ml` 预期 diff0。
