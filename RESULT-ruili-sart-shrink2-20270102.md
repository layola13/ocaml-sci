# RESULT ruili-sart 移植段2：定义级判定 + registry 对账

承 shrink1（85a595c），DESIGN 2c24fa4。用户令同段1
（ocaml 暂停、rattle+.rti、BEAR 基座、自己分支）。

## 做了什么

- 定义级闭包替代 shard 级判定（sa_ec_d/p02.rt）：
  29 shard 切顶层块（函数/typedef/全局/原型/预处理行，
  花括号深度 + 字符串/注释感知，typedef 尾名并入）；
  块定义名（sa_/SA_）∈ needed 才保留，无名块
  （#include/#if/#endif/注释，约 1.65KB）恒保留保配对；
  种子 rest-head token，保留块 token 并入闭包不动点。
  切分拼接恒等，shrink 关全发原序。
- registry 臂对账（脚本提取，OCaml 树只读头 b0c908d）：
  见下表。

## 读数（rattle+.rti 冷编 17/17 rc0 3.679s，bin 11,032,032B）

| 例 | shrink2 | shrink1 | shrink 关 | cc+运行 |
|---|---|---|---|---|
| hello | 5,557B | 3,903B | 493,908B | hello, saasm rc0 |
| fib | 7,334B | 5,680B | 495,685B | ok rc0 |
| vtable | 7,696B | 6,042B | 496,047B | ok rc0 |
| wsprobe | 7,135B | 493,851B | 495,408B | ok rc0 |

- wsprobe（extern 重）493,851 -> 7,135B（-98.6%）：
  定义级判定解决 shard 级假阳性主量。
- hello/fib/vtable 比 shrink1 大约 1.65KB：无名块
  （各 shard 的 #include/#if 段）恒保留的代价；
  shrink1 整 shard 丢弃时连带丢掉。正确性优先，
  后续可按头文件需求细化，不在本段冒进。
- cc 四例零警告（shrink1 的 unused-label 警告亦消失，
  未引用定义已删）；运行全 rc0。
- 逃逸 byte-identical：四例 --shrink=0 md5 与 shrink1
  基线逐一相同（hello c6df9c7c…），SA_EMIT_C_SHRINK=0
  同。478/541 语料未随附，未跑，不冒认。

## registry 臂对账表

| 面 | 名数 |
|---|---|
| OCaml core_externs | 1,195 |
| OCaml core_batch_refs 登记臂 | 1,098（22 名不在 core） |
| OCaml 无臂残余 | 119（宇宙 1,217） |
| sart ec_body_* extern body 覆盖 | 717（684 臂，intern 已解析） |
| sart ∩ core / ∩ 登记臂 / ∩ 残余 | 670 / 574 / 105 |
| core 中 sart 无 body | 525（登记臂 524 + 残余 14） |
| sart 独有（非 core） | 47（libc/ee/hash/math 等） |

缺口大族（登记臂中 sart 无 body 524 名）：
sa_std_net 153、sa_std_process 46、sa_fs_metadata 38、
sa_std_fs 23、sa_http_server 18、sa_net_tcp 13、
sa_fs_dir 13、sa_http_client 11、sa_fs_file 9、
sa_std_tui 8、sa_net_unix 7、sa_bytes_buffer 7，
其余约 128 名散布小族。
残余中 sart 无 body 14 名：sa_string_index_stat、
sa_string_last_byte、sa_string_last_index_of、
sa_string_pad_end、sa_string_pad_start、
sa_string_repeat、sa_string_replace、
sa_string_to_lower_ascii、sa_string_to_upper_ascii、
sa_sync_mutex_lock、sa_sync_waitgroup_add/done/new/wait。

结论：sart build-c 是核心子集（覆盖 core 670/1195）；
net/process/fs/http 全面覆盖是后续移植主量，
按族移植 extern body 时以本表为清单，逐族对 OCaml
登记臂的 helper 引用闭包。定义级判定已使已覆盖
部分的生成 C 体积与引用面成比例，不再受 shard 粒度
拖累。4 处真 type 对齐、差分口径仍欠，语料到位后过门。

## 边界/后续

- 宏拼接生成符号名不在文本中时定义级判定可能漏保；
  shard 内已盘无生成函数的宏。字符串/注释 token
  保守计引用，多保不多删。
- 未推远端，等主会话推回读。未碰 OCaml 树/held/SAB。
