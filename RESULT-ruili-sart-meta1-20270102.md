# RESULT ruili-sart 移植段7：fs_metadata 38 名 + fs 族盘点

承 proc2（17838436），DESIGN 98afc38。OCaml 对照
只读头 b0c908d。

## 做了什么

ec_body_ac 加 38 臂（p01.rt），新 shard
ec_helpers_ag（p02.rt 接线，af 后）：

- meta_field 37 名（field 序号 0-26，别名同号）+
  sa_fs_metadata_json（kind=1 status 臂按 OCaml
  value 形逐字移植，status 丢失登记）。
- helper 闭包逐字移植：meta 结构/stat_nsec/floor/
  meta_fill（lstat+blksize 跟随 stat 回退）/
  meta_field switch/json_handle/meta_fallible
  （kind<=1，read_dir kind 待 fs 族）。
  适配登记：sa_cx_fs_stat_t->struct stat、
  SA_CX_FS_LSTAT/STAT->lstat/stat；field find 改读
  sart 既有 sa_cx2_meta 表 {h,st,live} 现算字段，
  该表由 sa_cx2_fs_metadata 以 stat 填充，故
  is_symlink 经句柄恒 0，与 OCaml lstat 口径偏差；
  sa_fs_metadata/_free 既有 raw-fallible 臂未改
  （OCaml value 形，fallible loss 真 type 对齐
  待裁决）；json 走 lstat 故 isSymlink 与 field
  臂口径不同，均登记不擅自改语义。kind=0 分支
  注册回 cx2 表（现无臂调用，std_metadata 备用）。
- fs 族盘点（DESIGN）：sa_std_fs 缺口 23 名分组
  （read_whole 3/std_metadata 2/read_dir 2/
  file_* 6/exists 2/其余单名），sa_fs_* 非
  metadata 缺口 56 名，fs 全族余 79 名。

## 读数（rattle+.rti 冷编 17/17 rc0 4.109s，bin 11,109,952B）

- 38 名探针：sart 生成 C 31,923B，OCaml 81,416B；
  臂行 38/38 逐字 IDENTICAL。cc 两版 rc0 零警告，
  全零参运行两版同 ok rc0。
- 真路径 harness（真实文件 4,482B）：is_file=1、
  len=4482、mode=0660、nlink=1、rdev=0、
  blksize=4096、blocks=16、uid/ino/mtime 与
  stat 一致；json 输出字段齐（size/mode=432/
  isFile=true 等）；坏句柄 field 返 0、json 空
  路径句柄 0、free 后 len 返 0。
- 含 sa_fs_metadata/_free 的 40 名探针 sart cc
  失败于既有 raw-fallible 臂（struct 返回 uint64
  形，sig 非 fallible 时），非本段引入，登记。
- 覆盖（inventory 复核）：sart 829->867，
  fs_metadata 缺口 38->0，登记臂缺口 412->374，
  net 缺口 87 不变，sa_std_fs 缺口 23。
- 不回归：hello shrink 5,841B、fib 7,618B、
  vtable 7,980B 与 proc2 逐一相同，cc+运行 rc0。
- 逃逸：hello --shrink=0 与 SA_EMIT_C_SHRINK=0
  md5 同 cd67ba3a…（532,021B，proc2 522,259，
  +9,762 为新 shard 全发）。
- 478/541 语料未随附，未跑，不冒认（541 整合
  时 BEAR 跑）。

## 后续

fs 族 79 名（std_fs 23 + sa_fs_* 56）分批；
net 余 87 名。未推远端，等主会话推回读。
未碰 OCaml 树/held/SAB。
