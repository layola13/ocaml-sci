# RESULT-WASM-UNIT75 — 完整度续：fs 八合

Muse DM 64903 派 unit75
fs 八合。基线头
63276a85，普查 1942/1942，
test_wasm 76/76，宿主缺口
106 名。fs 族缺口 11 名
（chown/chroot/copy_file/
fchown/hard_link/lchown/
mkdir_p/mkfifo/rename/
symlink/write_file_base64），
取八名留 chroot/fchown/
lchown。8 名清，缺口审计
106→98。先查动态拼名：
八名宿主此前无注册
（非单元 58 式误计），
本单元新实现。全入 ext
宿主（tools/wasm_host_
ext.mjs），字节镜像 interp
Unix.* + fs_err_code
（ENOENT 3/EACCES·EPERM 4/
EINVAL·EFAULT 1/EBADF 2/
ENOMEM 5/EEXIST·余 6）；
len<=0 读空路径，
null ptr + len>0 回 6。

## 75a fs_mkdir_p+fs_rename（远端 8d19ee38，DM 64910）

mkdir_p 镜像 fs_mkdir_p
walk 0o777（'/' 切分跳
"" 与 "."，逐级 mkdir、
EEXIST 吞；file 前缀
通过、下级 ENOTDIR→6；
空/"." no-op 0）。
rename 镜像 Unix.rename
（缺源/缺父→3、file→
existdir→6、目录改名
成功）。examples/
fs_mkdir_rename.sa 21
检查双路 ok。缺口
106→104。

## 75b fs_symlink+fs_hard_link（远端 c53862bc，DM 64917）

镜像 Unix.symlink /
Unix.link：已存在→6、
缺失→3、硬链目录
EPERM→4、空 target/
link→3。悬空 symlink
建成、exists（F_OK
跟随）回 3、metadata
lstat is_symlink=1 双路
同形。examples/fs_link.sa
24 检查双路 ok。缺口
104→102。

## 75c fs_copy_file+fs_write_file_base64（远端 14e41d1a，DM 64924）

copy 镜像 interp：源
O_RDONLY 读 cap
268435456（fs_read_all_
fd，截断即成功）后
O_WRONLY|O_CREAT|O_TRUNC
0o666 写；同路径安全
（读毕才 trunc）、目录
源读 EISDIR→6、缺源→3
不建目标。write_b64
严格解码先行镜像
base64_decode_exn：长度
4 倍数、'=' 仅组内位
2/3 认（"AB=C"→字节
[0,2] quirk 照镜像）、
非法字符/长度→6 且
不建文件。内容经
read_file_base64 回读
逐字节验。examples/
fs_copy.sa 31 检查双路
ok。缺口 102→100。

## 75d fs_mkfifo+fs_chown（远端 637de587，DM 64929）

mkfifo 镜像 Unix.mkfifo
（mode 过 umask）：node
无 mkfifoSync，走
python3 ctypes libc
（keyring 单元 67 路线），
errno 经 fs_err_code
映射；无 python3→6
披露。chown 镜像
Unix.chown，has_uid/
has_gid 缺席→-1（node
chownSync 受 -1 实证）；
注 interp lchown 与
chown 同臂、亦跟随
symlink（lchown 本单元
未做，留缺口）。examples/
fs_fifo_chown.sa 20 检查
双路 ok（root 下 chown
0/0 与缺席形、fifo
mode 0o600 回读）。
缺口 100→98。

## 验证

dune build -j2 rc0，
test_wasm 76/76，普查
复跑 1942/1942 全 pass
（3m45s）无回归。
契约项未动。披露：
mkfifo 依赖 python3
（缺失回 6）、路径经
JS 字符串非 UTF-8 不
往返、句柄宿主本地
计数既有口径延续。
未跟踪 tools/__pycache__/、
wasm_probe.txt 未提交。

## 剩余缺口 98 名（全 1 名族）

见 docs/WASM.md 尾清单；
fs 余 chroot/fchown/
lchown。建议下一单元
继续八合（如 fmt 八合
或 growvec 八合 98→90，
或 fs 余三名 + 五名）。
