# DESIGN ruili-sart 移植段19：残余119 census + 14名补齐 + constpool盘点

承 gap18（a0e3bb77，登记臂缺口0、覆盖1241）。
OCaml 对照只读头 b0c908d。脚本/产物在
~/workspace/rattle-refactor/gap19-out/。

## census（census19.py 复核 shrink2 口径）

core_externs 1195、登记臂 1098、残余 119
（yaml31/toml29/time20/sync16/task13/string10），
sart 覆盖残余 105，缺口 14 名：

- string 9：sa_string_index_stat、last_byte、
  last_index_of、pad_end、pad_start、repeat、
  replace、to_lower_ascii、to_upper_ascii
- sync 5：sa_sync_mutex_lock、waitgroup_add/
  done/new/wait

14 名在 OCaml 无登记臂（core_batch_refs），但有
另一张臂表（emit_c.ml 61031/61444 行起）：
index_stat/waitgroup_wait 恒 0，其余单 helper
value 臂（sa_cx_st_last_index_of/last_byte/case/
repeat/pad/replace、sa_cx_tk_mutex_lock/wg_add/
wg_done/sync_new+waitgroups 表）。sart 现为
weak stub（probe14 实测）。本段 ec_body_ac 加
14 臂 + 新 shard ec_helpers_as（helper 闭包逐字
移植 OCaml 生成 C，适配按既有口径登记），
p02.rt 接线 ar 后。

## constpool 盘点（本段只盘点不实现）

OCaml 口径（emit_c.ml 68831 段77/68848 刀四）：
重复字符串字面量池化为对象式宏
`#define SA_CPOOL_n "..."` 定义一次、use site
换宏名，展开即原字面量，语义不变；仅 exact
byte accounting 为正才池（saving =
v*len - define_len - v*name_len > 0）；注释/
char 字面量/预处理行不替换，前缀字面量
（L/u8）跳过，文本已含 SA_CPOOL_ 整池跳过；
归属按登记块（fine/coarse 候选、gap 保守保留）。
开关：默认开，SA_EMIT_C_CONSTPOOL=0 关（与
shrink 独立）；OCaml 实测 corpus net 0.018%、
大 std 形状 78B，无量级宣称。

sart 现状：--constpool/--no-constpool 已解析
但 no-op（app/glue/p06.rt:637 登记 follow-up）；
helpers_am 已含 SA_CPOOL_0/1 两宏（http 移植
带入），按 OCaml 口径文本含 SA_CPOOL_ 即整池
bail——移植时须先定：或改名 http 两宏、或池
命名避开既有、或 bail 条件收窄为池名冲突。
收益估算（本机生成 C 重复字面量 exact 口径）：
hello shrink 7,906B 字面量8 池0 省0；
probe43 73,072B 字面量35 池0 省0；
probe14 14,658B 字面量22 池0 省0。定义级
shrink 后重复字面量主量已被删，constpool 在
sart 当前形状收益约 0；大 std 形状（全发
逃逸 833,954B 级）才可能有小收益。结论：
constpool 移植优先级低，待大形状实测有正
收益再做，不在本段冒进。

## 验证口径

14 名探针两版 build-c 臂行逐字对照、cc 运行、
真 harness（string 变换/waitgroup/mutex）；
hello/fib/vtable 不回归、逃逸两路 md5 登记；
census 复核残余缺口 14->0。478/541 不冒认。
