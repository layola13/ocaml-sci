# RESULT ruili-sart 移植段13：缺口208 census + http 29名整批

承 net6（7206f9d6），DESIGN 1ed8d1dd（census
全表在 DESIGN）。OCaml 对照只读头 b0c908d。

## 做了什么

census（census.py 复核）：arms 1098、covered
1033、gap 208；最大族 sa_http 29，其次
sa_net 21、sa_env 17、sa_io 14、sa_str 9、
sa_std_tui 8、sa_bytes/sa_thr/sa_thread 各 7、
6 名族 5 个、sa_fmt 5、sa_mem/sa_std_ws 各 4、
3 名族 4 个、2 名族 7 个、单名族 20。

ec_body_ac 加 29 臂（client 11 + server 18），
新 shard ec_helpers_am（p02.rt 接线，al 后，
55,305B，93 块 helper 闭包逐字移植 OCaml
生成 C）。适配登记：sa_cx_hc_* 整族改名
sa_cx_hcam_*（sart 既有 hc 类型形状不同：
headers/live vs hdrs/dead，改名自包含，
含补入的 client/req/resp 类型、表、find、
method_name、send_all）；req_send 3 参改名
req_send3；sa_cx_fs_i63->sa_cx_i63；
SA_CX_DATA_MAX->1073741824LL；sa_cx_stage
去除（恒等，含条件赋值行）；sa_cx_out_copy
简化 memmove（sart 无 reg/shadow）；
SA_INLINE/SA_CPOOL_0/1 define 补入（constpool
字面量）；闭包块切分的残缺注释去除。
不改语义。

## 读数（rattle+.rti 冷编 17/17 rc0，bin 11,318,848B）

- 29 名探针：sart 生成 C 76,502B，OCaml
  420,244B；臂行 29/29 逐字 IDENTICAL
  （hc->hcam 改名适配，除 sart 固有 n_ 行）。
  cc sart rc0 零警告，OCaml rc0；全零参两版
  同 ok rc0。
- 真 harness 两版逐行一致 rc0：server_new/
  start(127.0.0.1:18173)/accept、req method
  POST、path /hello、body body、header
  X-Test=abc、resp_new/ct/send，client 收到
  87B 含 200 与 pong；req/resp/server free
  rc0；坏句柄 client/req/resp/body_reader
  free 两版同 rc2，req_send rc2、
  resp_body_ptr rc0。
- 覆盖（census.py 复核）：1033->1062，
  http 缺口 29->0，登记臂缺口 208->179。
- 不回归：hello/fib/vtable shrink
  6,230/8,007/8,369B（net6 6,153/7,930/
  8,292，+77 无名块），cc 零警告运行 rc0。
- 逃逸：hello --shrink=0 与
  SA_EMIT_C_SHRINK=0 md5 同 9dced6e3…
  （693,066B，net6 637,761，+55,305
  新 shard 全发）。
- 478/541 语料未随附，未跑，不冒认
  （541 整合时 BEAR 跑）。

## 后续

下一族 sa_net 21（fallible/unix_addr 形）。
未推远端，等主会话推回读。未碰 OCaml 树/
held/SAB。
