# RESULT ruili-sart 移植段3：net 族 body 臂首批（tcp opt set/get 24 名）

承 shrink2（cd3b102），DESIGN 86a45e3。OCaml 对照只读
头 b0c908d。

## 盘点复核

脚本提取（intern 解析 + core_batch_refs 全臂解析，
含多名臂形态）：sart ec_body 覆盖 717 名，OCaml 登记臂
1098 名，缺口 524，sa_std_net 153 名，与 shrink2 一致。
net 按 helper 分组：opt_set_arm 31、opt_get_arm 23、
from_raw_fd 6、try_clone 6、空引用 5，其余小族。

## 做了什么

- 首批 24 名（guard 均 n>=2，单 helper value）：
  set 13（listener only_v6/reuseaddr/reuseport/ttl +
  stream deferaccept/keepalive/nodelay/quickack/rtime/
  rcvbuf/sndbuf/ttl/wtime）、get 11（listener only_v6/ttl +
  stream deferaccept/keepalive/nodelay/quickack/rtime/
  rcvbuf/sndbuf/ttl/wtime）。
- ec_body_ac 新臂（sa_ec_d/p01.rt，名字字面量）+
  ec_extern_body 接线；ec_helpers_ad 新 shard
  （opt_ent/opts 表/opt_set/opt_get/opt_set_arm/
  opt_get_arm，OCaml 生成 C 逐字移植，唯一改名
  sa_cx_fs_i63 -> sa_cx_i63，sart 同义 helper 名）+
  ec_emit_module shards 列表尾。
- 附带修 shrink 定义名提取：ec_last_sa_token 跳过
  SA_UNUSED（全局 `*name SA_UNUSED;` 原误判定义名为
  SA_UNUSED 而被闭包丢弃，cc 报未声明；既有 fd 表
  全局同 latent bug 一并修复）。

## 读数（rattle+.rti 冷编 17/17 rc0 3.582s，bin 11,044,416B）

- netprobe.sa（24 名逐名声明+调用，无效句柄 424242）：
  sart 生成 C 20,362B，cc 零错误（仅 unused-label 警告，
  既有），运行 ok rc0；OCaml 版同探针 80,135B 运行
  ok rc0（opt 臂纯表操作，无句柄检查，两侧一致）。
- helper 文本对照：opt_ent/opt_set/opt_get/opt_set_arm/
  opt_get_arm 五块与 OCaml 生成 C 逐字 IDENTICAL
  （i63 改名后）；24 条臂行逐字相同。
- 覆盖：net 缺口 153 -> 129，登记臂缺口 524 -> 500。
- 不回归：hello shrink 5,557B / fib 7,334B /
  wsprobe 7,135B，与 shrink2 逐一相同，cc+运行 rc0。
- 逃逸：--shrink=0 与 SA_EMIT_C_SHRINK=0 md5 相同
  （hello 379fbd04…）；与 shrink2 逃逸不同因新增
  helpers_ad shard 全发（hello noshrink 493,908 ->
  495,784B，+1,876B = 新 shard 文本），已登记不冒认。
- 478/541 语料未随附，未跑，不冒认。

## 后续

net 余 129 名：opt_set 余 18（udp/unix/linger/
keepalive_params）、opt_get 余 12、from_raw_fd/
try_clone 各 6、空引用 5、小族约 82。下一批可收
opt 余部（helper 已在，纯加臂）或 from_raw_fd+
try_clone（helper 闭包另查）。
未推远端，等主会话推回读。未碰 OCaml 树/held/SAB。
