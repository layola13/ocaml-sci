# RESULT-WASM-UNIT40 — 完整度续：fs_metadata + fs_dir

Muse 派单 unit40 fs_metadata+fs_dir（完整度优先续）。
基线头 9af57d6c，普查 1942/1942，test_wasm 76/76，
宿主缺口 787 名（tools/wasm_gap_audit.py 字面名差集上界）。

## 40a sa_fs_metadata 族 40 名（远端 7acd8143，DM 62838）

fallible sa_fs_metadata / sa_fs_metadata_json 返回
[status,payload]（错误码镜像 interp fs_err_code：ENOENT=3
等）；访问器 is_file/is_directory/is_symlink/is_block_device/
is_char_device/is_fifo/is_socket、len/st_size、mode/st_mode
（perm 位）、uid/gid/ino/dev/nlink/blksize/blocks（st_ 别名
同值）、rdev/st_rdev 恒 0（interp fm_rdev=0）、
modified/created/accessed/changed_ms（created=changed=ctime
截断毫秒）、st_atime/mtime/ctime 秒 + nsec。与
sa_std_fs_metadata 共用 ext metas 表，坏句柄访问器回 0，
free 恒 0。examples/fs_metadata.sa interp/wasm 双 ok
（missing status=3 双一致）。缺口 787→747。

## 40b sa_fs_dir 族 14 名 + fallible read_dir（远端 b6b6774b，DM 62842）

sa_fs_read_dir_entries / sa_fs_read_dir_json fallible
[status,payload]，与 sa_std_fs_read_dir_entries 共用 ext
entries 表（kind 1 file / 2 dir / 3 symlink / 255 other，
lstat 失败 kind=255 ino=0）。entries_len、entries_entry
（状态 2 坏句柄 / 3 越界，out name ptr/len/kind u32）、
entries_bulk（记录布局 {str{ptr,len}, isDir u64, kind i64}
镜像 interp，cap<=0 或 out=0 回 0）、entries_free；
entry_name_ptr/file_name_ptr、name_len/file_name_len、kind、
ino 取首项语义（空/坏句柄回 0），entry_free；
dir_buffer_data/len/free 走 fmt handles。examples/fs_dir.sa
interp/wasm 双 ok（missing status=3 双一致）。缺口 747→731。

## 收官验证

- dune build -j2 rc0，test_wasm 76/76。
- 普查复跑 1942/1942 全 pass（五类失败全 0），无回归。
- 契约项（export/import 名、memory64）未动。

## 剩余缺口（731 名，逐单元推进）

sa_std_tls 53、sa_std_process 50、sa_std_ssh 26、
sa_json_writer 21、sa_std_ws 17、sa_std_tui 15、
sa_cookie_jar 14、sa_ts_node 14、sa_json_object 13、
sa_std_dtls 11 等；宿主残项 raw_socket 权限码、
from_raw_fd 无真 socket、QUIC 缺库语义、阻塞 120s 上限仍在。
