# RESULT ruili-sart 移植段14：sa_net21+sa_env17整批38名

承 gap13（f622f293），DESIGN c21afbb0。OCaml
对照只读头 b0c908d。脚本/产物在
~/workspace/rattle-refactor/gap14-out/。

## 做了什么

ec_body_ac 加 38 臂（sa_net 21 含 fallible
status 臂 9、unix_addr 7、flush 常量臂；
sa_env 17 全 value），新 shard ec_helpers_an
（p02.rt 接线，am 后，23,213B，54 块 helper
闭包逐字移植 OCaml 生成 C）。适配登记：
sa_cx_fs_i63->sa_cx_i63；SA_CX_DATA_MAX->
1073741824LL；SA_CX_ENV_GETCWD/CHDIR 保留
宏名、shard 内 define getcwd/chdir（宏名
替换会使 #ifdef 失效，实测修正）；
SA_CX_FS_CLOSE->close；sa_cx_stage 去除
（恒等）；sa_reg_add 去除（sart 无
reg/shadow）；accept 4 参改名 accept4、
sockaddr int 形改名 sockaddr_i、listen
6 参改名 listen6（sart 既有形状不同，
改名自包含）；addr_family e->v6 改
e->a.v6（sart addr_ent 嵌套 a）。不改语义。

## 读数（rattle+.rti 冷编 17/17 rc0 3.44s，bin 11,351,616B）

- 38 名探针：sart 生成 C 59,834B，OCaml
  297,229B；臂行 38/38 逐字 IDENTICAL
  （除 sart 固有 n_ 行）。cc sart rc0
  零警告，OCaml rc0；全零参两版同
  loud store rc1。
- 真 harness 两版逐行一致 rc0：env
  set_var/has rc0、vars_json 含测试键、
  remove 后 has=3、current_dir/home/
  temp/xdg 六路文本、join [a,b]->a:b、
  split a:b->["a","b"]、set_current_dir
  /tmp 后 current_dir=/tmp；net loopback
  bind/local_addr family=2/connect/
  accept/write_all/flush/read_exact
  ping/read+write_timeout/shutdown/
  read_eof/stream+listener close 全 rc0；
  unix_addr 坏句柄 kind/path_len/
  abstract_len=0、is_unnamed=1、free=0、
  ptr 双 null，addr_family(0)=0。
- 覆盖（census.py 复核）：1062->1100，
  sa_net/sa_env 缺口清零，登记臂缺口
  179->141。下一族 sa_io 14。
- 不回归：hello/fib/vtable shrink
  6,443/8,220/8,582B（gap13 6,230/
  8,007/8,369，+213 无名块），cc 零
  警告运行 rc0。
- 逃逸：hello --shrink=0 与
  SA_EMIT_C_SHRINK=0 md5 同 c486d844…
  （716,279B，gap13 693,066，+23,213
  新 shard 全发）。
- 478/541 语料未随附，未跑，不冒认
  （541 整合时 BEAR 跑）。

## 后续

下一族 sa_io 14（+sa_str 9 可同批）。
未推远端，等主会话推回读。未碰 OCaml 树/
held/SAB。
