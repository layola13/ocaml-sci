# DESIGN ruili-c 段182 sa_num/assert/b64dec/base64url/crypto 11 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；本轮只收段182
（合并 SPEC185-189 五小族共11名），不开下一段。规格
`~/workspace/goals/muse-family-relay-watch/hidden_files/seg185/SPEC185.md`
至 `seg189/SPEC189.md`（规格基线 96728b8/臂488/残余729，
行号现读复核，数字按段181后口径）。基线头 `8a8ad52`
（段181 RESULT，登记臂567、无臂残余650名、
suite2973/0/0 分段、478 mismatch0 有效
match348/timeout7、change_log220、hello md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B），分支
`ruili-c-panic-residual-design` 亲核一致，tracked 干净
（既有 untracked scratch 不动、不纳入提交），磁盘 88G。
不碰 held（inventory166 opendir/169 recvfrom、
residual11/21/24/25、resweep99、SAB）；47 类型差不碰
待 BEAR；process_ext 通用臂不碰；默认流式不切
（仍 shadow）；不合并 ruili-c；不推送、不发 relay，
完工待 watch 核推回读汇报。
staging 只落树内 `.tmp/stream182/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。

## 盘点（基线亲核）

方法同段165-181：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
567 名（简单臂557 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形，无重名，臂区
14625-16114 行）；**core 名无登记臂 650 名**
（1217-567），与段181 RESULT 残余读数一致。其中
`sa_std_process_*_command_ext*` 通用臂本段不碰。
478 语料 uncovered0 只是语料触发面，语料外无臂名
minim 仍 uncovered=1。

选族：合并五小族全11名——sa_num_* 全3名
add_checked/sub_checked/mul_checked（core_externs
829-831 行）、sa_assert_* 全2名 eq_i64/eq_i64_at
（920-921 行）、sa_b64dec 全2名 sa_b64dec/sa_b64dec_simd
（356 行）、sa_base64url_* 全2名 encode/decode
（355-356 行）、sa_crypto_* 全2名
random_bytes/timing_safe_equal（740-741 行），
无一已登记、不留半族。形状：单值 Some([],...)、
无 status 臂，与段165-181 同形；11 名均为
helper 引用臂（无空引用臂，段181 教训下仍逐名
核 C md5，偏差如实登记不 silently 改）。

## 消费者盘点（11 名）

- emit_core 臂：num add/sub/mul_checked
  （58731/58733/58735，n>=2，
  sa_cx_st_num_checked(int_p 0, int_p 1, op)，
  op 0/1/2）；assert eq_i64/eq_i64_at 共臂
  （58936，n>=3，sa_cx_js_assert_eq(int_p 0,
  int_p 1, int_p 2)）；b64dec/simd 共臂（56764，
  n>=3，sa_cx_b64dec(ptr_p 0, int_p 1, ptr_p 2)）；
  base64url encode（56754，n>=5，
  sa_cx_base64url_encode(ptr_p 0, int_p 1, ptr_p 2,
  u64_p 3, ptr_p 4)）、decode（56759，n>=5，
  sa_cx_base64url_decode 同参形）；crypto
  random_bytes（58546，n>=2，
  sa_cx_cr_random(ptr_p 0, int_p 1)）、
  timing_safe_equal（58549，n>=5，
  sa_cx_cr_timing_equal(ptr_p 0, int_p 1, ptr_p 2,
  int_p 3, ptr_p 4)）；与 SPEC185-189
  guard/helper/参数形现读一致（规格行号
  96728b8 口径，当前基线如上）。
- helper 面：7 个 helper 全已登记（Bk_func 标签
  st 4352、js 3858、core2 3537-3538、crypto
  3572-3573 行；fam 声明表 st 5032、js 7676、
  core2 6617-6618、crypto 6202-6203 行；fam_refs
  st 5133、js 7700、core2 6650/6652/6653、
  crypto 6240-6241 行），helper closure 由既有
  st/js/core2/crypto 族承载（num 同在 st 名单
  2097-2099 行、assert 同在 js_externs
  2185-2186 行、b64dec/base64url 同在
  core2_externs 2903-2904 行、crypto 同在
  crypto_externs 2009-2010 行），无需新 helper、
  无新表面。
- provider 面：11 名不在 stream145_provider_externs
  （198-210 行），亦不在 stream145_override_externs
  （16443 行起），登记臂只作用于默认模式记账，
  provider 字节不变。
- 登记面缺口：core_batch_refs 11 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-181 同形）。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|<名>||false|true` 逐名。num 3名同形
aligned334/families13/declared245/named261/unnamed73/
ref_edges1345；assert 2名同形
aligned256/families12/declared168/named184/unnamed72/
ref_edges921；b64dec/base64url 4名同形
aligned287/families11/declared195/named211/unnamed76/
ref_edges1059；crypto 2名同形
aligned343/families14/declared256/named272/unnamed71/
ref_edges1313。C md5：num_add_checked
`b173abf086119241922b248e45f3ff88` 13170B、
num_sub_checked `b5661752e24d2539b8c85b856a5daf8c`
13170B、num_mul_checked
`69bab88ce8a38017a926014e85e66b33` 13170B、
assert_eq_i64 `6c12189fdab901ba608ecc520a8d8fe8`
11486B、assert_eq_i64_at
`e26eccbaf1f0100574dc2863d724fa23` 11495B、
b64dec `e43577bc1db2f0f52c05c9e4be1d34fb` 36897B、
b64dec_simd `20e1171cd258ea12a498a08e60afc5c7`
36912B、base64url_encode
`2b8a2b95f442cfc2c8f711d1da60530f` 40568B、
base64url_decode `815fd16e75ad5eb880b953003611dfca`
40862B、crypto_random_bytes
`d1d5b80e19bbe70d92a0472e735f5939` 30091B、
crypto_timing_safe_equal
`b1b79c74117fa2f48f3fdb2a8c872d6c` 37109B。
11 名合源 aligned538/uncovered1（仅
sa_num_add_checked 一条 untagged：11 个 body
连续发射、细块记账只首个落 untagged 条，如实
登记不按 11 冒称）/families18/declared431/
named447/unnamed91/ref_edges2267，C 55428B md5
`e391f90ae48b837452b029d73e0205ed`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-181 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs sa_math 臂后加 11 臂
   （guard 镜像 emit_core，各单 helper value、
   无 status），lib/emit_c.ml 一文件。
3. pin：blocklist182 7 检（merged11_family_covers/
   merged11_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界
   （guard2/3/5 同段181 形）。
4. registry：change_log220->221（合并段只进一位）
   + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、hello 不变、478 corpus
mismatch0、suite 分段 judge by failing names（已知
环境红 emit_c core_http_client loopback 基线复现
不算回归）、登记臂567->578、无臂残余650->639。
单次测试上限 10 分钟，分段跑。
