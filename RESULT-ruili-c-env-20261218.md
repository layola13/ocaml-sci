# RESULT ruili-c env/os 整族扩面 (2026-12-18)

基线：`ruili-c` 头 `ddc60fcbf4b38702f74c99ecae93bf13c8e03de4`
（string 组，已推送远程），本机 `~/workspace/ocaml-sci`，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace，未连 25027，
未碰 SAB/仓 AGENTS.md/emit_asm/解释器。全量基线
610 passed; 0 failed。muse 61117 F 族序第 5 段
（compress→cookie→crypto_rest→string 组→env/os）。

提交链：checkpoint `50b17fa`（3 例探针入 test_sci，
fail-before）→ 实现 `b849c14`（emit_c.ml +885/-3，含探针一字
修正 PNOPE plen 23→22，ASan 抓出探针越界读）→ 本 RESULT。

## 扩面名清单（32 core，整族）

env 23：sa_env_get/has/set_var/remove_var/vars_json/
buffer_data/buffer_len/buffer_free/home_dir/temp_dir/
current_dir/set_current_dir/current_exe/argc/args_json/
split_paths_json/join_paths_json/xdg_data_home_dir/
xdg_config_home_dir/xdg_state_home_dir/xdg_cache_home_dir/
xdg_data_dirs/xdg_config_dirs。
npm/os 9：npm_isabs/npm_ns_isabs/npm_iseq/npm_ns_iseq/
npm_totalmem/npm_parallelism/os_user_info/ui_username/
sa_host_is_bun（恒 0）。

句柄不自起计数器：env buffer 产出走既有 sa_fmt 表
（next_fmt 基数 1，与 sa_fmt_*/string 产出同表交错，
探针钉句柄 1/2 序与跨臂 free）；os_user_info 走共享
sa_nh_alloc（基数 100000，首句柄探针钉 100000）。
SA_CORE_LINK，零新链接依赖（libc only）；arity 不符
回落 weak stub（手验哨兵 0 形诊断响亮）；未声明 env
程序零 sa_cx_env_/sa_cx_npm_/sa_nh_ 符号（手验 grep 0）。
生成 C 自调用 getenv/fgets/strchr/strncmp/getlogin/
readlink/getcwd/chdir 八名入 libc_externs 防劫持；
POSIX 原型自声明（-std=c99 feature 宏藏 unistd 声明，
自声明与 libc 原型一致可重声明）。

## 语义镜像（逐字对 interp.ml）

- env_overrides 分层：set_var/remove_var 只写 override
  表，不动真 environ（不调 setenv/unsetenv）；get/has/
  home/temp/xdg/vars_json 先查 override 后真 environ。
  remove HOME 后 get 返 0、has 返 3、vars_json 无 HOME
  键，探针钉死分层。vars_json 真 environ 序 + override
  替换原位/删除 + extra 追加；extra 序解释器为 Hashtbl
  fold 不确定，C 用插入序（登记，探针只钉单 extra
  子串在/不在）。
- 坏 key（空/NUL/'='）get 返 0 不耗句柄、has 返 1、
  set/remove 返 1；缺失 get 0/has 3；空值命中产空
  句柄；value 含 '='、NUL 全字节往返（vars_json 中
  NUL 转义 \u0000）；负 klen 空 key 坏、负 vlen 空值。
- buffer 三臂同 sa_fmt 表；env_buffer_free 恒 0
  （解释器无条件 remove，与 sa_time_buffer_free 返 2
  不同），miss/double-free 皆 0，len miss 0、data miss
  null。
- home_dir HOME 缺失返 0、空串产空句柄；xdg_home
  key 非空胜、空落 HOME 拼接、HOME 缺失返 0、HOME=""
  按 "/" 拼、尾斜杠不双拼；xdg_dirs key 非空胜否则
  默认（/usr/local/share/:/usr/share/、/etc/xdg）。
- temp_dir TMPDIR>TMP>TEMP>/tmp，空串跳过，全经
  override 可控差分。
- current_dir getcwd 失败空串句柄；set_current_dir
  真 chdir，失败/空路径/负 plen/含 NUL 返 3（NUL 形
  C 显查，不截断成功）；探针 /tmp 往返并恢复原 cwd。
- current_exe readlink /proc/self/exe，失败空串；
  argc/args_json 读 /proc/self/cmdline 按 NUL 切、空
  段丢弃（空 argv 丢弃既有登记），JSON 转义同
  json_escape_str。不可控值只钉形状（argc>=1、JSON
  首尾形、exe 非空首 '/'）。
- split_paths_json split_keep_empty ':'（空输入 [""]、
  尾冒号尾空段）；join_paths_json parse_json_string_
  array 逐字镜像：尾随垃圾不查、尾逗号合法、\u 代理
  对合并、孤代理按 CESU 三字节编码、hex 下划线形同
  OCaml int_of_string "0x"（1_23/123_ 合法、_123 拒）、
  坏形/NUL 段返 0 不耗句柄。
- npm_isabs/ns len<=0 返 0 不读指针，首字节 '/'
  返 1；npm_iseq/ns 先比截断后长度（-1 vs 0 不等
  返 0、-1 vs -1 等返 1），等长逐字节含 NUL。
- npm_totalmem /proc/meminfo MemTotal kB*1024，失败
  1 GiB；npm_parallelism /proc/cpuinfo processor 行
  数，失败 1。探针钉形状（>=1GiB、1024 倍数、1..4096）。
- os_user_info getlogin 失败 "user"，句柄 next_handle；
  ui_username 未命中 "user"，out_len 先写，cap<len
  返 1 不写 buf，cap 足写 buf 返 0，null buf 静默
  返 0。handles 表与 crypto hash 表分离（解释器共表，
  跨族 ui_username 读 hash 句柄分叉登记，同 cookie/
  jar 分离口径）。
- 入参长度 63 位截断（Int64.to_int 形 sa_cx_env_i63）；
  len>0 null 指针解释器 bytes_of_ptr 抛 Runtime_error，
  C 取失败形（get 0/has 1/set 1/chdir 3/split 空输入
  形/join 0/isabs 0/iseq 0），更安全侧登记未钉。

## 探针与读数

3 例差分探针共 589 检查（core_env_vars 106 /
core_env_paths 441 / core_env_os 42），期望值先经
解释器 `sa run` 三例 ok 核实再编码入 test_sci。
编码修正登记：npm_iseq 负长先比长、join 尾逗号
合法、\u1_23=U+0123 两字节，三处期望以解释器为准
修正；PNOPE plen ASan 抓越界后修正。

- fail-before 全量：610 passed; 3 failed; 0 skipped，
  FAIL 正是 3 新探针（weak stub code=139），无其他
  失败名。
- pass-after 全量：613 passed; 0 failed; 0 skipped
  （610 基线 + 3 新探针），无新失败名。
- 手工 build-c 三例 `-std=c99 -pedantic-errors -Wall
  -Wextra` 零 helper 警告（os 例探针 chkne unused 一
  警告，非生成代码），运行 ok；ASan/UBSan
  （detect_leaks=0）三例干净，期间抓修探针 PNOPE
  plen 越界与 readlink 严格 C99 隐式声明（自声明
  POSIX 原型）。

## 残差

- vars_json extra 多键序：解释器 Hashtbl fold 序
  不确定，C 插入序，分叉登记。
- os_user_info handles 表与 crypto hash/ee 共表
  语义未镜像（表分离），跨族读数分叉登记。
- len>0 null 指针、超大正长度小缓冲过读、窄声明
  参数截断 ABI 分歧沿既往登记，未扩探针。
- current_exe/argc/args_json 非 Linux 无 /proc 形
  返空/0（解释器同读 /proc，口径一致）；Windows
  getcwd/chdir 走 direct.h，readlink/getlogin 无，
  未验。
- 剩余 stub 约 875 名；F 类序下一段 io+time_rest；
  tls/ssh/quic/db 强符号不镜像、keyring 不镜像按
  muse 61117；partial override、abort-vs-sentinel、
  AGENTS.md deferred、emit_asm 分叉、json 空 key
  崩溃对齐未变。

代推请求：请主会话推送分支 `ruili-c` 本头并回读
（本段未自行推送）。
