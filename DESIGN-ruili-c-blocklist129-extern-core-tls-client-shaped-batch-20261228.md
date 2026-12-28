# DESIGN ruili-c 段129 extern core-link 第九批（2026-12-28）

依据 muse relay 103383「段128入账e041db6f,
下一段自选开工。」基线 e041db6f（段128头，
tracked 干净，仅既有 untracked scratch）。
用户 2026-12-28 10:06 排法：分批清零后紧随
刀五；本段只做第九批，不做刀五。

## probe（现读复核）

段115 rest649 取 SA_CORE_LINK 581 去
sa_global 与段117-123 批名得残差 245 条/
42 例/107 名，refs 1412，字节 42658，
fallible/sa_fr 0，anchored 全 true。构成：
sa_std_ssh 140/16/26、sa_std_tls 50/3/42、
sa_std_process 11、sa_std_ws 9、http2 5、
net 5、小名（pthread/fd/signal/aes/bcrypt/
io/last/unicode/sha256/fs/close）23。段123
建议的 fs 余 42 名已不存在（fs 仅 1 条），
如实更正。extra refs 每条恰 1：全部单
helper value 形。基线现读：十一形默认
427630、语料 fam_aligned 94361/94606、
uncovered 245，与段128 final 合。

## 定批

sa_std_tls 切分第一刀：tls_client 语料
11 名 + tls_shaped 语料 14 名 = 25 臂，
语料 27 条/2 例/25 名，refs 152，字节
4914。逐臂著录 emit_core 守卫/helper
（connect 系 oe1/of1、rw/close oe1、
add_ca oi1、json of1_json、hello of1_hello、
status/buffer probe 系、supported
oc1_supported），全单 helper value、无
prelude、无 status、无条件名。refs 公式
SA_CORE_LINK + 自名 + helper + 每参
sa_p<i> + sa_fallible iff fallible-or-status
+ sa_fr iff status，27/27 exact。批几何
26 条单换行头、1 条双换行头，} 止次字节
换行全合。tls_server 23 条留下一批。

## 实施与验证口径

core_batch_refs 逐臂扩 25 名 + 独立 cut
标记 extern_core_tls_client_shaped_cut，
shadow（cut=false）先行：十一形 44 份 +
语料 1452 份 md5 与基线逐份同、双跑
deltas 恰 est27（aligned 94361→94388、
uncovered 245→218、ref_edges +152），
零差才翻 cut 切默认。接口面零新增：
emit_c_files_opt 签名不动，bin/ 与
lib/compile.ml diff 0，lib/emit_c.ml 仅
内部登记表。pin、suite 分段、478
mismatch0、registry change_log168 +
evidence、RESULT 同段123口径。held 项
（resweep99、residual11/21/24/25、
inventory166/169）、SAB、47 pin 类型差
不碰；不合主线、不动 BEAR 分支；完工不
推送不发 relay，待 watch 核推回读。
