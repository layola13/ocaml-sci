# RESULT ruili-c json 空 key 评估段 (2026-12-18)

只读评估，无代码改动，不擅自改语义；建议请 muse 裁。

## 基线

- 分支 `ruili-c` 头 `c5eeafcb4355ce29fa314cd6e8877dc68d59d7fb`
  （已推送远程，全量 728 passed; 1 failed，唯一 tls mtls 预存 flaky），
  本机 `~/workspace/ocaml-sci`，工作树干净。
- OCaml 5.3.0 / dune 3.25.0，TMPDIR 指 workspace；未连 25027，
  未碰 SAB / 仓 AGENTS.md / emit_asm / 解释器。
- 登记出处：`RESULT-ruili-c-json-20261217.md` 残差节
  "get_bool/get_i64/get_f64 with empty key or unreadable key
  bytes crash the interpreter (uncaught Not_found); C returns
  3 (missing). Ruling pending if exact crash parity is wanted."

## 源码形状（读码）

解释器 `lib/interp.ml` 三臂（get_bool 23588、get_i64 23617、
get_f64 23657）同形：

- out 为 null 先返 1；handle 不存在返 2；root 非 object（jk != 7）
  返 2。以上均不崩。
- object 且 `klen = 0`：显式 `raise Not_found`，外层
  `with _ -> raise Not_found` 重抛，未捕获，进程崩。
  空 key 在文档中存在也崩（检查在查找之前）。
- object 且 key 字节不可读（key 非指针、klen 超 1 GiB cap 等
  `bytes_of_ptr` 抛错）：同被 `with _` 转 Not_found 崩。
- `klen < 0`：`bytes_of_ptr` 对 len <= 0 返 ""，走空 key 查找，
  存在返 0 + 值、不存在返 3，不崩。
- 全仓 `raise Not_found` 仅此三臂未捕获，其余均在 try 内。

C 侧 `lib/emit_c.ml` `sa_cx_json_obj_child`（get_string /
get_bool / get_i64 / get_f64 共用）：key 字节失败或 `klen == 0`
先于 handle/kind 检查，返 empty_code（get_string 1，
get_bool/i64/f64 3）；handle 不存在或非 object 返 2；
查找不到返 3。`klen < 0` 走空 key 查找，与解释器同。

由此除崩溃分叉外还有一处非崩溃分叉：get_bool/i64/f64 在
handle 坏 / root 非 object 且 key 空或不可读时，解释器返 2
（handle/kind 先查），C 返 3（key 先查）。get_string 无此
分叉（解释器 klen=0 返 1 在 handle 检查之前，C 同序）。

## 逐臂实测（15 例，双端）

探针在 `~/workspace/ocaml-sci-tmp/json-empty-key/`，每例一程序，
返回值 +10 作退出码以区别崩溃 exit 2；解释器 `main.exe run`，
C `build-c` + `cc -std=c99 -pedantic-errors -Wall -Wextra -lm`。

| 例 | 解释器 | C |
|---|---|---|
| get_bool 空 key，""=true 存在 | 崩 Not_found exit 2 | 返 3 |
| get_i64 空 key，""=42 存在 | 崩 Not_found exit 2 | 返 3 |
| get_f64 空 key，""=1.5 存在 | 崩 Not_found exit 2 | 返 3 |
| get_bool 空 key，"" 不存在 | 崩 Not_found exit 2 | 返 3 |
| get_bool key=null, klen=0 | 崩 Not_found exit 2 | 返 3 |
| get_bool klen=2^40 | 崩 Not_found exit 2 | 返 3 |
| get_bool key=整数 12345, klen=2 | 崩 Not_found exit 2 | segfault exit 139 |
| get_bool handle=77, klen=0 | 返 2 | 返 3（次序分叉） |
| get_bool root=array, klen=0 | 返 2 | 返 3（次序分叉） |
| get_bool out=null, klen=0 | 返 1 | 返 1 |
| get_bool klen=-1, ""=true 存在 | 返 0，值 1 | 返 0，值 1 |
| get_i64 klen=-1, "" 不存在 | 返 3 | 返 3 |
| get_bool 正常 key 类型不符 | 返 1 | 返 1 |
| get_string 空 key（对照） | 返 1 | 返 1 |
| object_get 空 key（对照） | 返 1 | 返 1 |

注：key=整数例 C segfault 属未知指针洞通类（provenance），
非本段新洞；解释器同例崩 Not_found，两端皆崩、信号不同。

## 选项定价

A. 保返 3（现状）：零成本。分叉限于解释器崩溃的程序，
   与 sentinel 家族（cut2 recv sentinel 等）安全侧口径一致；
   但次序分叉（坏 handle/array + 空 key 返 3 对 2）是非崩溃
   分叉，A 原样保留。

A+. 保 sentinel + 修次序：`sa_cx_json_obj_child` 对
   get_bool/i64/f64 改 handle/kind 先查（返 2），空/不可读
   key 后查；get_string 保现序（空 key 返 1 先于 handle，
   与解释器同）。约 15 行 emit_c + 探针约 8 检查，一小段。
   消除唯一非崩溃分叉，崩溃分叉仍登记。
   附带码值子选项：空/不可读 key 返 3（现状，missing 形）
   或返 1（与 object_get/get_string/set/remove 空 key 返 1
   的家族口径对齐；改码是可见行为变化，需 muse 裁）。

B. 崩溃对齐：空/不可读 key 时打印
   `Fatal error: exception Not_found` 并 exit(2)，约 10 行。
   代价：空 key 是合法 JSON，算出的 klen=0 会让出货 C 程序
   直接死而非可恢复错误码；wild key 指针 C 仍 segfault
   139，对齐不完整；且 abort-vs-sentinel 总裁未下，
   B 等于先行预裁三臂。不推荐。

C. 修解释器（raise 改返码或查 ""）：不在 ruili 范围，
   需 muse/bear 裁。形状上 klen<0 已能查 "" 且成功，
   klen=0 显式 raise 与兄弟臂返 1 均不一致，疑似解释器
   缺陷形；若解释器改返 1，C 侧 A+ 返 1 即全对齐。

## 建议

请 muse 裁 A+（修次序，码值 3 或 1 二选一）或 A 原样登记；
不建议 B。裁定到后一小段落地（探针 fail-before checkpoint、
pass-after 全量、RESULT），或维持现状仅登记。

## 全量读数

评估段无代码改动，全量复跑与基线一致：首跑 727 passed;
2 failed（尾部未捕获失败名，如实登记），复跑 **728 passed;
1 failed; 0 skipped**，唯一 `tls server asm 1302 mtls openssl`
预存 flaky，无新失败名。

## 残差

- json 空 key 崩溃分叉 + 次序分叉待 muse 裁（本评估）。
- recv/read cap sentinel 待裁不变（63269 不变）；未知指针洞
  （provenance）；abort-vs-sentinel、AGENTS.md deferred、
  emit_asm 分叉未变；剩余 stub 仅已裁强符号/不镜像集
  （tls/ssh/quic/db + C/ts/keyring）。
