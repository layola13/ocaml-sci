# RESULT ruili-sart 移植段15：sa_io14+sa_str9+sa_std_tui8整批31名

承 gap14（c4fedb49），DESIGN 6ee67965。OCaml
对照只读头 b0c908d。脚本/产物在
~/workspace/rattle-refactor/gap15-out/。

## 做了什么

ec_body_ac 加 31 臂（全 value），新 shard
ec_helpers_ao（p02.rt 接线 an 后，21,315B，43 块
helper 闭包逐字移植 OCaml 生成 C）。适配登记：
sa_cx_fs_i63->sa_cx_i63；SA_CX_DATA_MAX->
1073741824LL；SA_CX_IO_READ/WRITE->read/write、
SA_CX_TM_POSIX 守卫+termios include；
sa_cx_stage 去除（恒等）；sa_cx_out_ok 检查去除、
sa_reg_add 去除（sart 无 reg/shadow）；
sa_fmt_data/len/free 复用 sart 既有 fmt 表；
slot64/32 改名 ao 局部 null 守卫版（sart 既有
slot64 无 null 守卫，OCaml 有守卫，全零参探针
utf8_char_at 实测 segfault 后修正）。不改语义。

## 读数（rattle+.rti 冷编 17/17 rc0 3.614s，bin 11,380,288B）

- 31 名探针：sart 生成 C 44,183B，OCaml
  366,426B；臂行 31/31 逐字 IDENTICAL
  （除 sart 固有 n_ 行）。cc 两版 rc0
  （sart 仅既有 unused-label 警告）；
  全零参两版同 ok rc0。
- 真 harness 两版逐行一致 rc0：io stdin/out/err
  =1/2/3、write/write_all 落 stdout、坏句柄
  rc2；str trim_start=2/trim_end=12/count=11/
  validate 0/坏字节 1、eq 1/0、char_at_byte
  cp=233、lossy；tui_supported rc0、坏句柄
  size/clear/invalidate/resize/feed/render/
  set_cell 全 rc2；buffer 坏句柄全 0。
- 覆盖（census.py 复核）：1100->1131，
  sa_io/sa_str/sa_std_tui 缺口清零，
  登记臂缺口 141->110。下一族 sa_bytes 7。
- 不回归：hello/fib/vtable shrink
  6,661/8,438/8,800B（gap14 6,443/8,220/8,582，
  +218 无名块），cc 运行 rc0。
- 逃逸：hello --shrink=0 与
  SA_EMIT_C_SHRINK=0 md5 同 33d8cfa6…
  （737,594B，gap14 716,279，+21,315
  新 shard 全发）。
- 478/541 语料未随附，未跑，不冒认
  （541 整合时 BEAR 跑）。

## 后续

下一族 sa_bytes 7（+sa_thr 7/sa_thread 7 可同批）。
未推远端，等主会话推回读。未碰 OCaml 树/
held/SAB。
