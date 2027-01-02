# RESULT ruili-sart 移植段19：残余14名补齐 + constpool盘点

承 gap18（a0e3bb77），DESIGN 5ff6174c。OCaml
对照只读头 b0c908d。脚本/产物在
~/workspace/rattle-refactor/gap19-out/。

## census

core 1195、登记臂 1098、残余 119
（yaml31/toml29/time20/sync16/task13/string10），
sart 覆盖残余 105->119，残余缺口 14->0；
总覆盖 1241->1255（census19.py 复核）。
14 名：string 9（index_stat/last_byte/
last_index_of/pad_end/pad_start/repeat/replace/
to_lower_ascii/to_upper_ascii）+ sync 5
（mutex_lock/waitgroup_add/done/new/wait），
OCaml 无登记臂、走另一张臂表
（emit_c.ml 61031/61444），sart 原 weak stub。

## 做了什么

ec_body_ac 加 14 臂（index_stat/waitgroup_wait
恒 0，余单 helper value），新 shard
ec_helpers_as（p02.rt 接线 ar 后，helper 闭包
逐字移植 OCaml 生成 C）。适配登记：tk glock
wrapper 展开为普通函数直调 impl（宏拼接名
定义级 shrink 不可见，实测漏保后修正；sart
无 glock 同前段），tk_tl/thread-local 块不移植。

## constpool 盘点（只盘点，未实现）

OCaml：重复字面量池化为 SA_CPOOL_n 宏、exact
accounting 为正才池、默认开
SA_EMIT_C_CONSTPOOL=0 关、文本含 SA_CPOOL_
整池 bail；实测 corpus net 0.018%。
sart：--constpool 已解析 no-op；helpers_am
已含 SA_CPOOL_0/1，移植须先处理 bail 冲突。
收益估算 exact 口径：hello/probe43/probe14
shrink 形状池 0 省 0——定义级 shrink 后重复
字面量主量已删，当前形状收益约 0，优先级低，
待大形状实测正收益再做。详 DESIGN。

## 读数（rattle+.rti 冷编 17/17 rc0 3.321s，bin 11,507,264B）

- 14 名探针：sart 生成 C 25,823B，OCaml
  69,453B；臂行 14/14 逐字 IDENTICAL（除
  sart 固有 n_ 行）。cc 两版 rc0；全零参两版
  同 loud store rc1（waitgroup_new 空 out）。
- 真 harness 两版逐行一致 rc0：index_stat/
  wait=0、last_byte=3、last_index=4、lower
  abc/upper ABC、repeat ababab、pad 0007/
  7000、replace bbaa、wg add/done/mutex rc0、
  坏句柄 last_byte=-1/case h=0。
- 不回归：hello/fib/vtable shrink
  7,906/9,683/10,045B 与 gap18 逐一相同，
  cc 运行 rc0。
- 逃逸：hello --shrink=0 与
  SA_EMIT_C_SHRINK=0 md5 同 f7618a6b…
  （842,046B，gap18 833,954，+8,092 新
  shard 全发）。
- 478/541 语料未随附，未跑，不冒认
  （541 整合时 BEAR 跑）。

## 后续

登记臂+残余缺口全清零，覆盖 1255。
未推远端，等主会话推回读。未碰 OCaml 树/
held/SAB。
