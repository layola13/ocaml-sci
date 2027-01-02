# DESIGN ruili-sart 移植段7：fs_metadata 38 名 + fs 族盘点

承 proc2（17838436），OCaml 对照只读头 b0c908d。
起点覆盖 829、登记臂缺口 412、net 缺口 87。

## fs_metadata 38 名分组（OCaml 登记臂，脚本复核）

- meta_field 37 名（n>=1 value，单 helper
  sa_cx_fs_meta_field(h, field)）：is_file0/is_dir1/
  is_symlink2/is_block3/is_char4/is_fifo5/is_socket6/
  len7/mode8/uid9/gid10/ino11/dev12/nlink13/rdev14/
  blksize15/blocks16/modified_ms17/created_ms18/
  accessed_ms19/changed_ms20/st_atime21/
  st_atime_nsec22/st_mtime23/st_mtime_nsec24/
  st_ctime25/st_ctime_nsec26（st_size=len7、st_mode=
  mode8 等别名同序号）。
- meta_fallible 1 名：sa_fs_metadata_json（n>=2
  status 臂，kind=1）。

## sart 现状与适配（登记，不改语义）

- sa_fs_metadata/_free sart 已有 raw-fallible 臂
  （sa_cx2_fs_metadata/_free，表 sa_cx2_meta
  {h, struct stat st, live}，stat 跟随符号链接）。
  OCaml 侧同名臂是 value 形（sa_fr.value，status
  丢失）——fallible loss 真 type 对齐（4 处之一）
  登记：本段不改 sart 既有臂，field 臂读同一
  cx2 表保证句柄一致；后果是 is_symlink 经
  sa_fs_metadata 句柄恒 0（stat 已跟随），与
  OCaml lstat 口径偏差登记待对齐裁决。
- metadata_json 按 OCaml 口径逐字移植 value 臂
  （status 丢失同上登记）：新 shard ec_helpers_ag
  放 OCaml meta 闭包（meta 结构/floor/stat_nsec/
  meta_fill/json_handle/meta_fallible kind<=1 部分），
  类型适配 sa_cx_fs_stat_t->struct stat、
  SA_CX_FS_LSTAT->lstat、SA_CX_FS_STAT->stat、
  sa_cx_fs_i63->sa_cx_i63；meta_fill 保留 lstat+
  blksize/blocks 跟随 stat 回退 4096/0 原语义，
  故 json 的 isSymlink 与 field 臂口径不同，登记。
- meta_field 本体 switch 逐字移植，find 改读
  cx2 表 live 项并由 st 现算 meta 字段（perm=
  mode&07777、rdev 恒 0、*_ms 截断、st_* floor/
  nsec、blksize/blocks 直取 st）。
- ag shard 接在 af 后：cx2 meta 表、sa_cx_fs_path、
  sa_cx_fs_err、sa_fmt_new、sa_cx_i63 均已定义。

## fs 族 23 名盘点（sa_std_fs，本段只盘点）

read_whole 3（read_file/read_file_base64/
read_to_string n>=4）、std_metadata 2（metadata/
metadata_json n>=3）、read_dir 2（entries/json
n>=4）、dir_get 1、exists/try_exists 2、from_raw_fd
1、file_read_at/read_exact_at/seek/write/
write_all_at/write_at 6、len 1、metadata_free 1
（meta_free）、open_create_excl 1、open_options 1
（n>=6）、read_link 1、remove 1（path_op）。
另 sa_fs_* 非 metadata 缺口 56 名（path_op 12、
watch 6、two_path 4、dir_entry 9、read_fallible 3、
chown/fchown 3、file_* 8、read_dir fallible 2、
write_file 2、set_times 1、read_view 1 等），
fs 全族缺口 117-38=79 名后续分批。

## 验证

38 名探针（含 sa_fs_metadata/_free 对照）逐名
build-c，臂行与 OCaml 生成 C 对照；cc+运行
（全零参 field 返 0、json 空路径 status 丢失返 0，
两版同形）；真路径探针：对真实文件
sa_fs_metadata 取句柄后 field 读 is_file/len/mode
与 metadata_json 输出校验（sart 侧，OCaml 侧
value 臂句柄同跑对照）。hello/fib 不回归；
逃逸两路 md5 登记（新 shard 全发增量）。
478/541 未随附不冒认（541 整合时 BEAR 跑）。
预期覆盖 829->867，登记臂缺口 412->374，
fs_metadata 缺口 38->0。
