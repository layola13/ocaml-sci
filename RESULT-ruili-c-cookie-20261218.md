# RESULT ruili-c cookie 整族扩面段（F 类 muse 61117 序 2）

日期：2026-12-18。分支 `ruili-c`，基线头
`cff6e44c6b1f6d39985256acc2f4aceaef5ddcef`（compress 整族，
已推远程），全量基线 604 passed; 0 failed。本机
`~/workspace/ocaml-sci`，OCaml 5.3.0/dune 3.25.0，TMPDIR 指
workspace，未连 25027，未碰 SAB/仓 AGENTS.md/emit_asm/解释器。

## 提交链

- checkpoint `dcb866c`（3 例探针入 test_sci，替换 stub_f_cookie）
- 实现 `481c865`（lib/emit_c.ml +1959/-4）
- 本 RESULT 提交收尾（hash 见 git log）

## 扩面名清单（43 core，整族）

值层 29：sa_cookie_last_error / parse_set_cookie / new / free /
name / value / domain / path / serialize / serialize_pair /
expires / max_age / flags / same_site / is_host_only /
set_domain / set_path / set_expires / set_max_age /
clear_expiry / set_secure / set_http_only / set_partitioned /
set_same_site / is_expired / domain_match / path_match /
header_pair_count / header_pair_at。
jar 层 14：sa_cookie_jar_new / free / set_policy / policy /
store / header / count / at / clear / evict_expired / save /
load / request_header / store_response。

句柄走共享 `sa_nh_alloc`（基数 100000，与
multipart/toml/yaml/compress 同计数器，门控扩到
cookie_present；toml 交错句柄探针钉死）。cookie/jar 两表
分离，跨表误用 miss。SA_CORE_LINK，arity 不符回落 weak
stub（手验哨兵 -1），未声明 cookie 程序零
sa_cx_ck_/sa_cx_cookie_/sa_cx_jar_/sa_nh_ 符号（手验）。
零新链接依赖（libc only；生成 C 自调用 fopen/fclose/fread/
time 四名已入 libc_externs 名单防 weak stub 劫持，helper 块
自带 `#include <time.h>`）。

## 语义镜像（逐字对 lib/interp.ml）

- 值层：token 名/cookie-octet 值校验、引号值去引号、属性
  大小写折叠、坏属性忽略（Expires/Max-Age/Domain/Path/
  SameSite）、重复属性后胜、Domain 去一前导点+小写+清
  host_only、Path 须 `/` 开头且无 ctl。
- cookie-date 5.1.1 全形：IMF-fixdate/RFC850/asctime、2 位年
  70 分界、年 <1601/日界/时分秒界拒绝；serialize IMF 形。
- Max-Age 解析饱和 cap 2^62、负值、`+` 形拒绝。
- 读数口径：字符串读 miss 返 2 且 out 槽不动，None 返 3
  槽清零，空文本指针 null len 0；标量读先清 i32/i64 槽
  （flags 三槽只写低 4 字节，高字节保留，探针钉死）；
  last_error 空返 3 槽清零、读后不清、parse/new/pair_at
  入口清、new 空指针失败不设 err、jar_load 坏文件设 err
  其余路径不动 err（陈旧 err 保留，手工差分钉死）。
- domain-match（IP host 只等值）/path-match（空请求路径
  作 `/`）/header pair 计数与按序取（坏段在目标前跳过
  不解析）。
- jar：policy 0/1/2（accept-none 返 outcome 4、host-only
  策略忽略 Domain 属性）、Domain 不匹配 4、Secure 非可信
  源 4（https/wss/localhost/.localhost/127.0.0.1/::1）、
  default-path、Max-Age 折算 expires（<=0 即 now、饱和加）、
  过期删除 2/忽略 3、替换保 seq 与位置、header 先懒淘汰
  再按 path 长降序+seq 升序、jar_at 拷贝清 max_age 且
  改拷贝不影响 jar、clear 不重置 seq。
- URL 切分逐字：scheme 校验、userinfo 末 `@`、括号 IPv6、
  端口、query/fragment 截断。
- save/load：Netscape 形逐字（#HttpOnly_ 前缀、域前导点
  与 TRUE/FALSE 对应 host_only、expires 0=session）；
  load 严格原子（坏行整单拒绝 jar 不动、last_error 带
  行号文本：字段数/域标志/secure 标志/expiry/domain/
  name/value/path 八形）、16 MiB 上限、错误码 6（IO）/
  1（参数与坏文件）/2（miss）；路径含 NUL 返 6、负 plen
  返 6、plen 0 返 1。request_header/store_response 读
  墙钟（time(0) 秒截断，同解释器 Int64.of_float Unix.time）。

## 探针与读数

期望值先经解释器 `sa run` 三例 ok 核实再编码入套件：
core_cookie_value 345 检查 / core_cookie_jar 203 /
core_cookie_edge 74，共 622 检查。

- fail-before 全量 **603 passed; 3 failed; 0 skipped**，
  FAIL 正是 3 新探针（weak stub 哨兵 code=139）。
- pass-after 两跑均 605 passed; 1 failed; 0 skipped，
  唯一 FAIL 名 `tls server asm 1302 mtls openssl`（预存
  tls mtls flaky，compress 段 604/0 时通过；两轮上限内
  未取到全绿，如实登记），无新失败名。
- 手工 build-c 三例 `-std=c99 -pedantic-errors -Wall
  -Wextra` 零警告，ASan/UBSan
  （-fno-sanitize-recover=all，detect_leaks=0）三例 ok
  无报告。
- 探针外手工差分：Netscape 坏文件 13 例（八种坏行形+
  CRLF 正常形+负/加号 expiry）解释器与生成 C 输出逐字
  一致（r/loaded/count/last_error 全对）；jar_save 字节形
  两端 diff 一致。

## 残差

- next_handle 跳号在 stub 同计数器生产者（ssh/http/db 等
  未扩面族）交错时不可复现，同既有族登记。
- intern 指针 identity 跨族分叉（cookie 自有 intern 表，
  与 toml/yaml 等族同文本指针不同；族内同文本同指针、
  free 后存活与解释器一致）。
- cookie/jar 存储 append-only 按设计泄漏（free 置 dead
  保留字节）；jar 替换/删除的旧 entry 不回收。
- 超大正长度（>2^62）小缓冲过读、句柄/idx 63 位截断
  同既有 core 族登记未探；null out 槽 C 返 1 与解释器
  一致（本族 dispatch 全有 null 检查，无 Runtime_error
  分叉面）。
- jar_load 文件在读中途增长/缩短、save 写满磁盘等 IO
  竞态口径未探（fwrite/fclose 失败返 6，解释器
  output_string/close_out 异常同返 6）。
- narrow-declaration 截断、partial override 分裂语义、
  abort-vs-sentinel、仓 AGENTS.md C-deferred 注记、
  emit_asm 分叉、json 空 key 崩溃对齐未变。
- 剩余 stub 1004 名；F 类序下一段 crypto_rest（muse
  61117 裁定序），tls/ssh/quic/db 强符号不镜像、keyring
  不镜像。
