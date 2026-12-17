# RESULT ruili-c fs 整族扩面段一 (2026-12-18)

基线：`ruili-c` 头 `7bfa7b941e27d46ab1ab1731a1c485027319d89a`
（mem/dl/signal，F 纯序走完，已推远程），本机
`~/workspace/ocaml-sci`，工作树干净，OCaml 5.3.0/dune
3.25.0，TMPDIR 指 workspace，未连 25027，未碰
SAB/仓 AGENTS.md/emit_asm/解释器。全量基线
628 passed; 0 failed。IO backbone 序 muse 未下，本段
按盘点建议自取 fs（用户 2026-12-17 16:45 主动令），
muse 下序后调整后续。

提交链：checkpoint `d5cda77f93b4560c3f1e58b7a96de747dface45f`
（5 例探针入 test_sci，+1751 行）→ 实现 `d81632ca03db6f97da80fe74be0d33a04c62c8d6`
（lib/emit_c.ml +1286/-9）→ 本 RESULT。主会话推送远程，
本段未自行推送。

## 扩面名清单（39 名 core 镜像）

盘点 fs 族三段切（file+read+write / metadata+dir /
其余）第一段，段内整族子集完整，SA_CORE_LINK 弱
定义，零新链接依赖（libc only）：

- sa_fs_file_* 12：open / create / close / read /
  read_exact / write / write_all / flush / sync /
  sync_data / truncate / seek
- sa_fs_read_* 7：read_file / read_to_string /
  read_file_base64 / read_file_view /
  read_buffer_data / read_buffer_len /
  read_buffer_free
- sa_fs_write_* 2：write_file / write_file_base64
- sa_std_fs_* 16：open_read / open_write /
  open_options / open_create_excl / file_from_raw_fd /
  file_read / file_read_at / file_read_exact_at /
  file_write / file_write_at / file_write_all_at /
  file_seek / len / read_file / read_to_string /
  read_file_base64
- sa_std_read / sa_std_close

复数登记：盘点 fs 142 名，本段逐字复数 interp.ml
派发表得 sa_fs_* 103 + sa_std_fs_* 27 + sa_std_fd_*
7 = 137，加 fs 形 sa_std_read / sa_std_close = 139，
与盘点差 3（同 string 组 76 对 74 类，盘点计数
口径差，未深究）。三段切按复数：本段 39 + 段二
metadata+dir 62（sa_fs_metadata* 40 + sa_std_fs
metadata/metadata_free/metadata_json 3 + dir 14 +
read_dir 5）+ 段三其余 38（chown/chroot/copy_file/
create_dir 系/mkfifo/remove 系/rename/symlink 等
20 + fd 7 + watch 6 + sa_std_fs remove/exists/
try_exists/canonicalize/read_link 5）= 139。
同族共表，切分不破句柄口径。

## 语义（镜像 lib/interp.ml）

- 句柄走共享 sa_fs_alloc（fs_next 基数 1000000，
  append-only），(fd, path) 表同解释器 fs_files；
  create/write_file/read_file 直开直关不消耗句柄号。
  整文件读 buffer 走共享 sa_fmt 表（next_fmt 基数
  1）；read_file_view / read_buffer_data intern 文本，
  同内容指针恒等。
- 错误码 fs_err_code：ENOENT 3、EACCES/EPERM 4、
  EINVAL/EFAULT 1、EBADF 2、ENOMEM 5、余 6；
  sa_std_fs_file_* 读写臂全失败折 6（解释器同）；
  miss 句柄 2；flush 恒 0 不查句柄；sync/sync_data
  同 fsync；truncate 按存路径（空路径 6），非
  ftruncate；seek whence 非 0/1/2 返 1。
- open flags 位 read1/write2/create4/trunc8/
  append16，accmode 形同 fs_open_flags；custom
  128 O_EXCL、65536 须目录（ENOTDIR→6）、131072
  拒 symlink（ELOOP→6，实测钉）；open_write 是
  O_RDWR|O_CREAT（+trunc 位），create_excl 是
  read|write|create+EXCL；file_from_raw_fd 负 fd
  返 1、其余不验真伪直接包装（9999 读 EBADF 形
  钉：std 臂 6、sa_fs 臂 2、seek 2）。
- maxb 是截断帽：内容超 maxb 静默截断成功，
  maxb 0 空内容成功，maxb 负返 6（len 0 > maxb
  检查形）；read_to_string 严格 UTF-8 校验
  （utf8_scalar_at 形，surrogate 返 1）；base64
  编码标准形，解码严格四字符组、尾残组抛错
  返 6 且文件不动（解码先于打开），"=" 槽形同
  解释器（"TW=u"→"M." 钉）。
- read_exact 短读返 6 且 buf 不动（临时缓冲全
  成功才拷）；read_at/write_at 系存位/跳位/恢复，
  失败不恢复（exact_at 短读后位置停 EOF 钉）；
  std file_write 单次 write、负长返 6（Unix.write
  抛形）、write_all_at 负长返 0；sa_fs write 负长
  空写返 0；可选 out 参（file_read/seek 等尾参）
  省略形实测。
- 路径形：plen≤0 空路径（open 返 3）；null 指针
  plen>0 返 6；路径内嵌 NUL 返 3（解释器 Unix
  stub 抛 ENOENT，实测四臂一致）；数据 null
  len>0 返 6 且 write_file 不截断原文件。
- 三个 sa_fs_read_* 带真 fallible status（emit_core
  原硬编码 status 0，本段加 sa_fr 通道，仅此三名
  用真 status，余 core 名不变）；plain 声明形返
  句柄/0 实测。libc 名 open/close/lseek/fsync/
  truncate/stat/lstat 入 libc_externs 防弱桩劫持
  （read/write 已在表）；POSIX 原型自声明过严格
  C99，Windows 形 _open/_close/_lseek/_commit/
  _stat 守卫（未实测，同既有口径）。

## 探针与读数

5 例入 test_sci，临时目录可控形（探针文件
sa_c_fs_*.txt 落 suite cwd，create/trunc 每跑重置；
sa_c_fs_missing_xyz.txt 永不创建）：core_fs_file
97 检查、core_fs_std 110 检查、core_fs_read_write
119 检查、core_fs_fallible_missing exit 3、
core_fs_fallible_utf8 exit 1。解释器干净目录差分
5 例全过（326 检查 + 2 exit）。
fail-before 全量 629 passed; 4 failed，失败正是
core_fs_file/std/read_write/fallible_missing 四新
探针（fallible_utf8 弱桩 status 1 巧合过）。
pass-after 全量 **633 passed; 0 failed**。
手工 build-c + cc -std=c99 -pedantic-errors -Wall
-Wextra 五例全过（仅探针自带未用 helper 与既有
fallible 形警告），ASan/UBSan 五例全过。
补检实测：arity 不符回弱桩（sa_fs_file_open 二参
形）、未声明程序零 sa_cx_fs 符号、可选 out 省略、
plain fallible 声明、symlink custom 拒、NUL 路径
四臂 3。

## 残差登记

- 解释器 net_streams/listeners/udps 表 generated
  C 尚无：sa_fs_file_close / sa_std_close 对 net
  句柄 miss 返 2（解释器关真 fd 返 0），待 net 段
  共表后消（跨族表既有类）。
- read_buffer_data 返 intern 指针，sa_fmt_buffer_
  data 返 fmt 拷贝指针，两者恒等分叉（解释器同
  intern）；free 后 data 两边同 null（fmt 表共享，
  本段已齐）。
- 超大 cap/len 单次读写截 1GiB 分块（解释器
  Bytes.create 全量）；read_exact 超大 len malloc
  失败返 6；oversized 正长小缓冲 over-read 既有
  类未钉。out 槽 null：解释器 mem_store 崩、C
  守卫跳过（安全侧分叉既有类）。
- Windows 形未实测（_stat st_mode 位、_chsize
  truncate）；partial override 分裂句柄语义既有
  类（core 弱定义，runtime 覆盖须整族）。
- 既有残差不变：abort-vs-sentinel、仓 AGENTS.md
  C-backend-deferred、emit_asm 分叉、json 空 key
  崩对返 3 等。

后续：fs 段二 metadata+dir 62 名（同表续扩），
段三其余 38 名（watch inotify 形、chown/chroot/
mkfifo 权限面）；IO backbone 余 process →
std_net+net_plain → http_server → http_client
待 muse 下序。
