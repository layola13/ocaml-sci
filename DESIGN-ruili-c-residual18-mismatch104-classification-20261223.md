# DESIGN ruili-c 残项18 mismatch 104 分类清剿（2026-12-23）

muse relay 82052 裁定：「下一项残项18：mismatch 104
分类清剿，先出分类表（静默错值/响亮拒绝/形状差异）
加可修簇排序，设计先行报 muse 定序再实施；残项11
held、166/169/resweep99/hello 不碰。」基线残项17 头
6862fe97270671bbc716ef15681dbb4cc96f3ef1（suite
1344/0，语料 478 match 261 / mismatch 104 / timeout
10），隔离 worktree ~/workspace/ocaml-sci-residual18、
分支 ruili-c-residual18。本段只做设计+分类：lib/ 零
改动、pin 预期零改动、suite 未跑（无代码改动，基线
读数引残项17 RESULT）；不推送、不发 relay、不更新
水位。残项11/inventory166/169/resweep99/ococ hello
不碰。

## 结论先行

- **合法程序静默错值：0 例。** 104 例中双端 rc 0 且
  stdout 值分叉的 5 例（S1）全部是误用面（长度超
  分配界、非法 accmode flags），且分叉方向为解释器
  严于 libc（截断不越界读），与残项15 登记裁定一致。
  按观测形仍单独标红列 S1，请 muse 定规格端。
- 响亮拒绝 97 例：解释器 Runtime_error exit 1 响亮
  拒，C 侧真 libc 续跑 rc 0（56 例）/ SIGSEGV
  -11（34 例）/ SIGABRT -6（7 例）/ 其余见全表。
  无一例双端静默续跑出不同值。
- 形状差异 2 例：双端响亮 panic，stdout 一致或同
  为空，仅 exit/panic 编码分叉（S2）。
- 三类计数闭合：5 + 97 + 2 = 104。
- 可修性：97 loud 例的根因是单一路线问题（解释器
  严于 libc 的安全侧分叉，残项15 已裁登记非缺陷），
  不是 97 个独立缺陷。清剿前须 muse 先定路线
  （登记分叉关闭 / emit_c 加响亮守卫 / 解释器改返
  错误码 / 解释器放宽到 glibc），再按簇实施。建议
  顺序见「可修簇与排序」，待裁问题见文末 Q1-Q6。

## 名单来源与 101 -> 104 差额对账

语料口径（resweep/残项15/16/17 同口径，本段独立
重建抽取器复现）：抽 test/test_sci.ml 内嵌含
@main/@ffi_wrapper main 的字符串字面量，合并 ^ 拼接
链（含 String.make 段），跳过与变量拼接的链片段
（prelude ^ 形），按源码去重，得内嵌 475 例 +
examples/ 3 例 = 478。程序 hash 为源码 md5 前 10
位（现核：pty_src 6178197065、thr_mt_src
0c5c771cc3、cpu_ns_src acfa451075、m 856b063763
与残项16 登记逐字相同）。prog 形程序（body 用
prelude 的 sa_print_bytes/OK_MSG）运行时补 prelude，
hash 仍按 body 计；不补时 44 例 build-c 误报
unknown '@sa_print_bytes'，补后分类与残项17 逐类
对上（见下）。

差额逐名对账：

- 残项15（语料 474）：mismatch 101 = 94 interp
  loud + 2 双端 panic 编码 + 4 cap/errno 值分叉 +
  1 pty flaky。
- 残项15 五 pin 入集净增 4 例 mismatch 程序：
  loud_cap_src（20b9cc63b3，send+write cap 合并
  形）与 interp loud fragment arms 三新形（sscanf
  尾 % 2bf46c2e60、printf %q 2891cbcbef、fopen
  mode "q" ffd01e4fc5；第四臂 remove null
  3cbaef8c01 与旧语料同源码去重不增；
  loud_forks_src 为 prelude ^ 形不入集）。
- pty_src（6178197065）残项16 扫翻 match，
  mismatch 101 + 4 - 1 = 104（语料 478）。
- 残项17：thr_mt_src timeout -> match，mismatch
  不变 104，timeout 11 -> 10。

本段复跑（同口径自建 sweep，.tmp/probe18/ 不提交：
interp sa run 对 sa build-c + cc -std=c99 -O1 -lm，
exit/stdout 逐字比对，5s 超时，4 线程，85.4s）：
match 260、mismatch 105、timeout 10、emit_reject
71、match_stub 20、stub_surface 8+4=12（prog 补
prelude 后）、cc_fail/buildc_fail 0。与残项17
（261/104/10/71/20/12）唯一差为 pty_src 本跑
interp ok / C err 翻 mismatch——与残项15/16 登记
的 pty flaky 同形（残项16 手工双端 5/5 ok）。
下表 104 名为残项17 口径名单（不含 pty_src）；
本跑 mismatch 105 = 下表 104 + pty_src flaky 1。
timeout 10 逐 hash 与残项17 登记相同（thr_mt_src
本跑 match 实证）。

## 三类定义（观测口径）

- **S1 静默值分叉（标红）**：双端 rc 0、stdout 值
  不同。5 例，全部误用面、解释器安全侧；合法程序
  静默错值 0 例。仍标红是因为观测形与真静默错值
  不可区分，规格端（哪端为准）须 muse 定。
- **L 响亮拒绝**：解释器 Runtime_error exit 1
  （错误原文见全表），C 侧续跑或信号死。97 例。
- **S2 形状差异**：双端响亮停、stdout 一致，仅
  exit/panic 编码不同。2 例。

## 可修簇与排序

排序原则：静默值分叉优先，其次名数/风险比。
行数估为 emit_c 守卫路线下的模板+路由+pin 量级，
仅供定序参考，非承诺。

| 序 | 簇 | 名数 | 代表 | 根因 | 修法草案 | 估行/风险 | 需新裁 |
|---|---|---|---|---|---|---|---|
| 1 | S1 cap | 4 | f043b8a771 send cap、0a2362ff5e sendto cap、a33df6abe4 write short、20b9cc63b3 loud_cap_src | interp 把 len/count 截到分配界，C 真 libc 越界读续发（n=100/109632、wr=10 含越界字节） | emit_c 为 send/sendto/write 加 bounds-aware wrapper（registry inbound 查剩余界后 cap）；或登记分叉；interp 放宽不建议（越界读） | 200-300 / 中（热路径、部分写语义、len=-1 巨值形） | 是：规格端 |
| 2 | S1 errno | 1 | a4d978fcbb open accmode3 | 双端同 -1 失败，errno interp 22 EINVAL vs glibc 21 EISDIR | interp 改返 21（pin 同步改）；或登记分叉 | <10 / 低 | 是：errno 以 glibc 为准否 |
| 3 | S2 panic 编码 | 2 | d49c0efa46 abort_src、2123de8233 getenv_src | abort：interp exit 134 vs C SIGABRT -6（stdout 同 "before"）；getenv null 解引用：interp PANIC 105 exit 233 vs C panic 101 exit 229 | sweep 口径归一/登记分叉（零代码）；代码对齐须定 canonical 码，abort 信号形对齐要改信号语义不建议 | 0 / 低 | 是：归一或登记 |
| 4 | L4 unsupported | 7 | e28d763336 fopen mode "q"、2316269671 socket domain 16 | interp 拒不支持 mode/domain/type/whence，glibc 续跑 rc 0 全 7 例 | emit_c wrapper 校验 mode 串/domain/type/whence 后响亮拒；或登记 | ~150 / 低-中 | 是：路线（下同） |
| 5 | L1 null 路径/字符串 | 18 | 3cbaef8c01 remove null | interp 拒 null 路径/字符串，glibc 多续跑 rc 0（14）或 SIGSEGV（4） | emit_c 17 名 null-check wrapper（共享宏）；或登记 | ~300 / 中（open 变参、symlink 双参等） | 路线 |
| 6 | L6 bad/null 指针参数 | 25 | 189e9b8e79 accept bad sockaddr | interp 拒 bad/null 指针参数，glibc 续跑 rc 0（19）或 SIGSEGV（6） | emit_c 21 名指针校验 wrapper（null/registry inbound）；或登记 | ~350 / 中 | 路线 |
| 7 | L2 bad stream | 24 | 76b279e009 fclose bad stream | interp 拒 bad/已关 FILE*，glibc 多 SIGSEGV（17） | emit_c FILE* 有效性注册表（fopen/fdopen/freopen 登记、fclose 注销、stdin/out/err 预登记）+ 18 名校验；或登记 | 200-400 / 高（外来 FILE*、dup、freopen 换绑） | 路线 |
| 8 | L3 格式转换 | 16 | c37f02ce62 printf %n、b599bd1eee sscanf %p | interp 拒 %n/未知转换/尾 %/null fmt，glibc 续跑或崩 | emit_c printf/scanf 族格式扫描 wrapper（变参转发须 v* 形）；或登记 | 300+ / 高（变参、%n 写回、scanf 写界） | 路线 |
| 9 | L5 无源/注册表 | 7 | ede20be5ee readdir、a106846c5a freeifaddrs、3ddfc1eabb store | readdir/closedir：interp 无 DIR 源（opendir 未实现，**与 inventory166 held 相连，不碰**）；freeifaddrs 非活表头；sa_global_u64_get null out | freeifaddrs/store 两小项可 emit_c 守卫（~120 行）；readdir/closedir 随 166 放行另议；或登记 | ~120（不含 DIR 3 例）/ 中 | 路线 + 166 held |

L1-L6 共 97 例共享同一路线裁定，四条路线：

- **路线甲 登记分叉关闭**（残项15 现行裁定）：零
  代码，mismatch 104 为已解释读数；可选 sweep
  加 known-fork 名单使新 mismatch 一眼可见。
- **路线乙 emit_c 响亮守卫**：C 侧对误用面响亮拒
  （abort 形，与 interp exit 1 对齐到「双端响亮
  停」；exit 码/stdout 仍可能不同，sweep 仍记
  mismatch 除非口径归一）。保安全侧，动 libc
  直连面（现生成 C 为直连 libc，如 remove(/
  fclose(/sscanf(，无 sa_cx wrapper，现核代表例）。
- **路线丙 interp 改返错误码**：Runtime_error 改
  返 -1/errno 形与 glibc 对齐。动 46 个 interp
  * loud pin 预期与安全姿态，量大。
- **路线丁 interp 放宽到 glibc**：删响亮检查，
  双端同崩/同续跑。安全倒退，不建议。

建议实施顺序（待 muse 定序）：先裁 S1 规格端与
S2 归一（序 1-3，名数小、观测形最危险）；L 簇先
裁路线甲/乙/丙/丁一题，若乙则按 L4 -> L1 -> L6
-> L2 -> L3 -> L5（DIR 3 例除外）逐簇推进，每簇
独立 pin 与复扫读数；若甲则本项以登记关闭，
mismatch 104 读数保留解释。

pin 现状：interp * loud check 现存 46 名（grep
test/test_sci.ml 现读），cap/errno interp 侧 pin
与 loud_cap 双端 pin 已有（残项15），abort 双端
134 pin 已有。缺口在 C 侧形（路线乙实施时补）。

## 分类全表（104 名，hash 为源码 md5 前 10 位）

interp/C 两列为 exit code（负数为信号）。S1 行
err 列为双端 stdout 原文；其余为 interp 错误原文
（去 error[Runtime]: 前缀，截 110 字）。

| # | hash | 名 | 族 | 簇 | interp | C | 证据 |
|---|---|---|---|---|---|---|---|
| 1 | 0a2362ff5e | - | cap/errno | S1 | 0 | 0 | interp out='n=8,8 e=42,42 b=65,72' C out='n=100,109632 e=42,42 b=65,0' |
| 2 | 20b9cc63b3 | loud_cap_src | cap/errno | S1 | 0 | 0 | interp out='sendgt=0 sendn=8 wr=4' C out='sendgt=1 sendn=100 wr=10' |
| 3 | a33df6abe4 | - | cap/errno | S1 | 0 | 0 | interp out='abcdr=4 e=42' C out='abcd\x00\x08\x00\x00\x00\x00r=10 e=42' |
| 4 | a4d978fcbb | - | cap/errno | S1 | 0 | 0 | interp out='acc3=-1 e=22' C out='acc3=-1 e=21' |
| 5 | f043b8a771 | - | cap/errno | S1 | 0 | 0 | interp out='n=8,8 e=42,42 b=65,72' C out='n=100,109632 e=42,42 b=65,0' |
| 6 | 2123de8233 | getenv_src | panic | S2 | 233 | 229 | PANIC: code=105 null or invalid pointer dereference |
| 7 | d49c0efa46 | abort_src | panic | S2 | 134 | -6 | PANIC: code=134 abort |
| 8 | d87b34deb1 | - | access | L1 | 1 | 0 | access: null string |
| 9 | a6fc0927a6 | - | chmod | L1 | 1 | 0 | chmod: null string |
| 10 | 472259128e | - | chown | L1 | 1 | 0 | chown: null string |
| 11 | 4e1115019a | - | chroot | L1 | 1 | 0 | chroot: null string |
| 12 | 9e5e85ad5e | - | execvpe | L1 | 1 | -11 | execvpe: null string |
| 13 | 0325c888df | - | gethostbyname | L1 | 1 | -11 | gethostbyname: null string |
| 14 | 1104d51cfe | - | if_nametoindex | L1 | 1 | -11 | if_nametoindex: null string |
| 15 | 043ab9a6c8 | - | inet_addr | L1 | 1 | -11 | inet_addr: null string |
| 16 | bb18c17dd3 | - | link | L1 | 1 | 0 | link: null string |
| 17 | c94e99f317 | - | mkdir | L1 | 1 | 0 | mkdir: null string |
| 18 | b4643df582 | - | mkfifo | L1 | 1 | 0 | mkfifo: null string |
| 19 | 63774948c4 | - | open | L1 | 1 | 0 | open: null string |
| 20 | 3cbaef8c01 | - | remove | L1 | 1 | 0 | remove: null string |
| 21 | 4bc5f4ddbb | - | rename | L1 | 1 | 0 | rename: null string |
| 22 | 9f4eadddc6 | - | rename | L1 | 1 | 0 | rename: null string |
| 23 | 59f32a8ddd | - | rmdir | L1 | 1 | 0 | rmdir: null string |
| 24 | 5e739e9582 | - | symlink | L1 | 1 | 0 | symlink: null string |
| 25 | 2fdee79a23 | - | unlink | L1 | 1 | 0 | unlink: null string |
| 26 | c78e84bac5 | - | clearerr | L2 | 1 | -11 | clearerr: bad stream |
| 27 | 590c477aa2 | - | fclose | L2 | 1 | -6 | fclose: bad stream |
| 28 | 76b279e009 | - | fclose | L2 | 1 | -6 | fclose: bad stream |
| 29 | cfe029c327 | - | fclose | L2 | 1 | 0 | fclose: bad stream |
| 30 | eb767c1465 | - | feof | L2 | 1 | -11 | feof: bad stream |
| 31 | b48b0c9222 | - | fgetc | L2 | 1 | 0 | fgetc: bad stream |
| 32 | 04d963df67 | - | fgetpos | L2 | 1 | -11 | fgetpos: bad stream |
| 33 | f33093eb18 | - | fileno | L2 | 1 | -11 | fileno: bad stream |
| 34 | fac642d0e3 | - | fileno | L2 | 1 | 0 | fileno: bad stream |
| 35 | 97ee70400b | - | fprintf | L2 | 1 | -11 | fprintf: bad stream |
| 36 | 3249eb3499 | - | fread | L2 | 1 | -11 | fread: bad stream |
| 37 | bfc09b32fd | - | freopen | L2 | 1 | -11 | freopen: bad stream |
| 38 | 170fd0b7de | - | fscanf | L2 | 1 | -11 | fscanf: bad stream |
| 39 | 7739b6bd23 | - | fseek | L2 | 1 | -11 | fseek: bad stream |
| 40 | b5c8884e8b | - | ftell | L2 | 1 | -11 | ftell: bad stream |
| 41 | bbe227aefc | - | ftell | L2 | 1 | 0 | ftell: bad stream |
| 42 | 79b0623a6c | - | getc | L2 | 1 | -11 | getc: bad stream |
| 43 | e60704a1f6 | - | getdelim | L2 | 1 | -11 | getdelim: bad stream |
| 44 | 74e90a48d6 | - | getline | L2 | 1 | 0 | getline: bad stream |
| 45 | a24b307148 | - | getline | L2 | 1 | -11 | getline: bad stream |
| 46 | a115014731 | - | putc | L2 | 1 | -11 | putc: bad stream |
| 47 | 42fe09787c | - | setvbuf | L2 | 1 | -11 | setvbuf: bad stream |
| 48 | 5c1ba6ce11 | - | ungetc | L2 | 1 | -11 | ungetc: bad stream |
| 49 | 9326a77663 | - | ungetc | L2 | 1 | -11 | ungetc: bad stream |
| 50 | 2891cbcbef | - | printf | L3 | 1 | 0 | printf: unsupported conversion '% ' |
| 51 | c37f02ce62 | - | printf | L3 | 1 | -11 | printf: %n unsupported |
| 52 | e5037fc6e9 | - | printf | L3 | 1 | 0 | printf: unsupported conversion '% ' |
| 53 | 9b3fcc9d6f | - | scanf | L3 | 1 | 0 | scanf: null format |
| 54 | 4b5f12b7c9 | - | snprintf | L3 | 1 | -11 | snprintf: %n unsupported |
| 55 | 991d3bf503 | - | snprintf | L3 | 1 | -11 | snprintf: null buffer |
| 56 | 9b4065ca0d | - | snprintf | L3 | 1 | -6 | snprintf: buffer too small |
| 57 | ee6c4713d3 | - | sprintf | L3 | 1 | -11 | sprintf: %n unsupported |
| 58 | 234e63f585 | - | sscanf | L3 | 1 | 0 | sscanf: trailing % in format |
| 59 | 2bf46c2e60 | - | sscanf | L3 | 1 | 0 | sscanf: trailing % in format |
| 60 | 4565c86155 | - | sscanf | L3 | 1 | 0 | sscanf: destination too small |
| 61 | 49ac670e1b | - | sscanf | L3 | 1 | -11 | sscanf: null input |
| 62 | 62c7ae26d7 | - | sscanf | L3 | 1 | 0 | sscanf: wide char unsupported |
| 63 | 669a15a009 | - | sscanf | L3 | 1 | -11 | sscanf: null destination |
| 64 | b599bd1eee | - | sscanf | L3 | 1 | 0 | sscanf: unsupported conversion '%p' |
| 65 | df7568b204 | - | sscanf | L3 | 1 | 0 | sscanf: unsupported conversion '%y' |
| 66 | 3cb58744e9 | - | fdopen | L4 | 1 | 0 | fdopen: unsupported mode "q" |
| 67 | e28d763336 | - | fopen | L4 | 1 | 0 | fopen: unsupported mode "q" |
| 68 | ffd01e4fc5 | - | fopen | L4 | 1 | 0 | fopen: unsupported mode "q" |
| 69 | 64db1405c1 | - | freopen | L4 | 1 | 0 | freopen: unsupported mode "q" |
| 70 | 79cfd60d9e | - | lseek | L4 | 1 | 0 | lseek: SEEK_DATA/SEEK_HOLE unsupported |
| 71 | 2316269671 | - | socket | L4 | 1 | 0 | socket: unsupported domain 16 |
| 72 | f440d0a1c0 | - | socket | L4 | 1 | 0 | socket: unsupported type SOCK_PACKET |
| 73 | 0222a233a8 | - | closedir | L5 | 1 | -6 | closedir: no DIR source in the interpreter yet (opendir unimplemented) |
| 74 | 272dbe14ef | - | freeifaddrs | L5 | 1 | -6 | freeifaddrs: not a live getifaddrs list head (glibc double-free / invalid-pointer shape) |
| 75 | 7174c30025 | - | freeifaddrs | L5 | 1 | -6 | freeifaddrs: not a live getifaddrs list head (glibc double-free / invalid-pointer shape) |
| 76 | a106846c5a | - | freeifaddrs | L5 | 1 | -6 | freeifaddrs: not a live getifaddrs list head (glibc double-free / invalid-pointer shape) |
| 77 | aa9973f338 | - | readdir | L5 | 1 | 0 | readdir: no DIR source in the interpreter yet (opendir unimplemented) |
| 78 | ede20be5ee | - | readdir | L5 | 1 | -11 | readdir: no DIR source in the interpreter yet (opendir unimplemented) |
| 79 | 3ddfc1eabb | - | store | L5 | 1 | 0 | store to non-pointer |
| 80 | 189e9b8e79 | - | accept | L6 | 1 | 0 | accept: bad sockaddr pointer |
| 81 | 748d5158cc | - | clock_gettime | L6 | 1 | -11 | clock_gettime: null timespec pointer |
| 82 | ab8874a3f0 | - | fcntl | L6 | 1 | 0 | fcntl: expected argument pointer |
| 83 | 4113b0d962 | - | freopen | L6 | 1 | 0 | freopen: null path |
| 84 | 94f97ac974 | - | freopen | L6 | 1 | 0 | freopen: null path |
| 85 | 5268e646a0 | - | gethostbyaddr | L6 | 1 | -11 | gethostbyaddr: NULL or oversized address (glibc segfault shape) |
| 86 | b233bd3d85 | - | gethostname | L6 | 1 | -11 | gethostname expects a pointer |
| 87 | a2ef441ef6 | - | getifaddrs | L6 | 1 | -11 | getifaddrs: NULL ifap (glibc segfault shape) |
| 88 | b8ccd2a6bf | - | getline | L6 | 1 | 0 | getline: null buffer |
| 89 | e28ec0b14d | - | getline | L6 | 1 | 0 | getline: null buffer |
| 90 | 75dac08e18 | - | inet_ntop | L6 | 1 | -11 | inet_ntop expects a pointer |
| 91 | 66cc8aae45 | - | ioctl | L6 | 1 | 0 | ioctl: unknown request with pointer argument |
| 92 | 8de45c1418 | - | ioctl | L6 | 1 | 0 | ioctl: expected argument pointer |
| 93 | 45f101fd94 | - | lstat | L6 | 1 | 0 | lstat: bad pointer argument |
| 94 | 6e9422514d | - | pipe | L6 | 1 | 0 | pipe expects a pointer |
| 95 | ff666d7775 | - | poll | L6 | 1 | 0 | poll: bad fds pointer |
| 96 | 9fe0c713cd | - | realpath | L6 | 1 | -11 | realpath expects a pointer or null |
| 97 | 27e676428d | - | recv | L6 | 1 | 0 | recv: expected buffer pointer |
| 98 | 4d510f9035 | - | select | L6 | 1 | 0 | select: bad fd_set pointer |
| 99 | c8f220910c | - | send | L6 | 1 | 0 | send: expected buffer pointer |
| 100 | 345bc70cdb | - | sendto | L6 | 1 | 0 | sendto: bad destination pointer |
| 101 | ccb6d95569 | - | sendto | L6 | 1 | 0 | sendto: expected buffer pointer |
| 102 | f32d29ac72 | - | setgroups | L6 | 1 | 0 | setgroups: bad list pointer |
| 103 | e0b788afab | - | stat | L6 | 1 | 0 | stat: bad pointer argument |
| 104 | 1f86d9d31e | - | waitpid | L6 | 1 | 0 | waitpid expects a pointer or NULL |

## 待 muse 定序的问题清单

- Q1 S1 cap 规格端：emit_c 加 bounds cap 对齐
  interp（序 1 实施），还是登记分叉？interp 放宽
  越界读是否明确否决？
- Q2 S1 errno：open accmode3 errno 以 glibc 21
  为准改 interp（pin 同步），还是登记？
- Q3 S2 panic 编码：sweep 口径归一、登记分叉、
  还是代码对齐 canonical 码（哪端为准）？
- Q4 L1-L6 路线：甲登记关闭 / 乙 emit_c 守卫 /
  丙 interp 改返错误码 / 丁 interp 放宽，四选一
  （或按簇混选）。
- Q5 若路线乙：C 侧响亮形定 abort（双端响亮停、
  sweep 仍 mismatch）还是返 -1/errno（须 interp
  同步改形才双端一致）？sweep 口径是否同步归一
  「双端响亮停 = match_loud」新类？
- Q6 L5 中 readdir/closedir 3 例与 inventory166
  held 相连，本项是否明确排除、随 166 放行另议？
  freeifaddrs/store 4 例是否先行？

## 证据与产物

- 复跑 sweep：.tmp/probe18/sweep18.py +
  sweep18.jsonl（478 例双端 rc/stdout/stderr），
  抽取器 .tmp/probe18/extract2.py（内嵌 475 例），
  分类 .tmp/probe18/mismatch104.json。均在 worktree
  .tmp/ 不提交。
- 本段无代码/pin 改动，suite 未跑；基线 suite
  1344/0 引残项17 RESULT。工作树除 .tmp/ 与本
  DESIGN 外干净。
