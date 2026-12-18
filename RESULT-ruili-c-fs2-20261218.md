# RESULT ruili-c fs 整族扩面段二 (2026-12-18)

基线：`ruili-c` 头 `747349853182794591bca4eaad2f11da4613c42a`
（fs 段一，已推远程），本机 `~/workspace/ocaml-sci`，
工作树干净，OCaml 5.3.0/dune 3.25.0，TMPDIR 指
workspace，未连 25027，未碰 SAB/仓 AGENTS.md/emit_asm/
解释器。全量基线 633 passed; 0 failed。IO backbone 序
muse 未下，本段按段一登记切分自取 fs 段二（用户
2026-12-17 16:45 主动令），muse 下序后调整后续。

提交链：checkpoint `cbc5dac1d8d191319f05b2f03ae485b4f8809192`（4 例探针入 test_sci，
+1354 行）→ 实现 `db9a59a15862a3d8386e21a8d29e344f67203fb4`（lib/emit_c.ml
+1046/-12）→ 本 RESULT。主会话推送远程，本段未自行
推送。

## 扩面名清单（62 名 core 镜像）

盘点 fs 族三段切第二段 metadata+dir，段内整族子集
完整，SA_CORE_LINK 弱定义，零新链接依赖（libc only；
opendir/readdir/closedir 入 libc_externs 防弱桩劫持）：

- sa_fs_metadata* 40：metadata / metadata_json /
  is_file / is_directory / is_symlink / is_block_device /
  is_char_device / is_fifo / is_socket / len / st_size /
  mode / st_mode / uid / st_uid / gid / st_gid / ino /
  st_ino / dev / st_dev / nlink / st_nlink / rdev /
  st_rdev / blksize / st_blksize / blocks / st_blocks /
  modified_ms / created_ms / accessed_ms / changed_ms /
  st_atime / st_atime_nsec / st_mtime / st_mtime_nsec /
  st_ctime / st_ctime_nsec / free
- sa_std_fs metadata 系 3：metadata / metadata_json /
  metadata_free
- dir 14：dir_buffer_data / dir_buffer_len /
  dir_buffer_free / dir_entries_bulk / dir_entries_entry /
  dir_entries_free / dir_entries_len /
  dir_entry_file_name_len / dir_entry_file_name_ptr /
  dir_entry_free / dir_entry_ino / dir_entry_kind /
  dir_entry_name_len / dir_entry_name_ptr
- read_dir 5：sa_fs_read_dir_entries / sa_fs_read_dir_json /
  sa_std_fs_dir_entries_get / sa_std_fs_read_dir_entries /
  sa_std_fs_read_dir_json

与解释器派发表集合差核对：metadata/dir 名（除
create_dir/make_dir/remove_dir/mkdir 系段三名）与本段
62 名双向差为空。fs 三段 39+62+38=139，段三其余
38 名待续。

## 语义（镜像 lib/interp.ml）

- metadata/entries 句柄走共享 sa_fs_alloc（fs_next
  基数 1000000，与 file 族同序），fs_metas/fs_entries
  形表；metadata_json/read_dir_json buffer 走共享
  sa_fmt 表，dir_buffer_* 与 read_buffer_* 同表互读
  互放（探针钉）。entry 名 intern，同内容指针恒等。
- metadata 是 lstat 形：mode 只权限位（07777 掩），
  rdev 恒 0，blksize/blocks 跟随 symlink 目标
  （解释器 shell 出 stat -c '%o %b'，C 直 stat，
  失败回退 4096/0）；symlink 差分实测 is_symlink=1、
  len=目标路径长、blksize=4096 双端一致。时间 float
  秒，*_ms 截断、json 时间戳 floor（解释器两形
  不一，逐字镜像）；st_*_nsec 由 float 小数部
  ×1e9 截断。严格 C99 隐藏 st_atim 成员，纳秒半
  按 POSIX timespec 对布局从 st_atime 等秒字段后
  读（glibc/musl/BSD 形，越界回退整秒）。
- dir 扫描：先 opendir（maxe 0/负也先开，缺失目录
  仍报错），. 与 .. 跳过不计数，maxe 截断帽；
  kind/ino 逐项 lstat（reg 1/dir 2/lnk 3/余 255，
  失败 255/0）；read_dir_json isDirectory/isFile
  同 lstat 形，json_escape_str 逐字（引号/反斜杠/
  \n\r\t/\u00xx 小写）。entries_entry miss 2、越界
  3，kind 以 u32 写槽；dir_entry_* 读首项，miss/空
  null/0；std get 新单项句柄、失败 out 不动（预置
  777 钉）；bulk 写 {str*,is_dir,kind} 记录指针
  数组，cap≤0/null out/miss 返 0，分配按解释器形
  泄漏。
- 四个 sa_fs_metadata/read_dir 名带真 fallible
  status（sa_fr 通道扩至七名）；plain 声明形返
  句柄/0。std 臂 out 先清零后读路径，失败码
  fs_err_code（ENOENT 3、ENOTDIR 折 6 实测钉）。
  路径内嵌 NUL 返 3、空路径 3、null 指针 plen>0
  返 0（plain 形 status 6 折值 0）同段一形。

## 探针与读数

4 例入 test_sci，临时目录可控形（探针文件
sa_c_fs2_*.txt 落 suite cwd，write_file 每跑重置；
sa_c_fs2_missing_xyz.txt 永不创建；"." 条目按不变量
查：计数界、kind 集合、首项三读一致，不钉名序）：
core_fs_meta 98 检查、core_fs_dir 85 检查、
core_fs_meta_fallible exit 3、core_fs_dir_fallible
exit 6。解释器干净目录差分 4 例全过（183 检查 +
2 exit）；symlink 形手工差分双端 ok。
fail-before 全量 633 passed; 4 failed，失败正是四
新探针。pass-after 全量 **636 passed; 1 failed; 0 skipped**，
唯一失败 tls server asm 1302 mtls openssl 为预存
flaky，四新探针全 ok，无新失败名。
手工 build-c + cc -std=c99 -pedantic-errors -Wall
-Wextra 四例全过（仅探针自带未用 helper 与既有
fallible 形警告），ASan/UBSan（detect_leaks=0）
四例全过。补检实测：arity 不符回弱桩哨兵 -1
（sa_fs_metadata 一参形）、未声明程序零 sa_cx_fs
符号。

## 残差登记

- 纳秒半布局读法依赖 POSIX timespec 对内存形
  （st_atime 后随 nsec long）；非常规 libc 布局
  越界守卫回退整秒，*_ms 与 st_*_nsec 随之粗化，
  未在 musl/BSD 实测。
- dev/ino 为 C stat 原值，解释器 OCaml Unix int
  形；本机差分只钉非零/配对相等/与 dir ino 同源
  类不变量，未钉绝对值，跨端绝对值等价未证。
- Windows 形未实测：metadata 读 _stat（时间整秒、
  blksize/blocks 回退 4096/0），dir 扫描无 dirent
  恒返 6。
- readdir 中途错误与 EOF 不分（解释器同 End_of_file
  形）；bulk 记录分配泄漏同解释器 block 形；
  out 槽 null 解释器崩、C 守卫跳过（安全侧既有
  类）；partial override 分裂句柄语义既有类。
- 既有残差不变：abort-vs-sentinel、仓 AGENTS.md
  C-backend-deferred、emit_asm 分叉、json 空 key
  崩对返 3、net 表未建 close miss 返 2 等。

后续：fs 段三其余 38 名（chown/chroot/copy_file/
create_dir 系/mkfifo/remove 系/rename/symlink 等
20 + fd 7 + watch 6 + sa_std_fs remove/exists/
try_exists/canonicalize/read_link 5）；IO backbone
余 process → std_net+net_plain → http_server →
http_client 待 muse 下序。
