# DESIGN ruili-c 段183 sa_hexdec/mfind/test/buf/esc/hkdf/host 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；本轮只收段183
（合并 SPEC190-196 七小族共10名），不开下一段。规格
`~/workspace/goals/muse-family-relay-watch/hidden_files/seg190/SPEC190.md`
至 `seg196/SPEC196.md`（规格基线 96728b8/臂488/残余729，
行号现读复核，数字按段182后口径）。基线头 `670951e`
（段182 RESULT，登记臂578、无臂残余639名、
suite2980 分段、478 mismatch0 有效
match348/timeout7、change_log221、hello md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B），分支
`ruili-c-panic-residual-design` 亲核一致，tracked 干净
（既有 untracked scratch 不动、不纳入提交），磁盘 88G。
不碰 held（inventory166 opendir/169 recvfrom、
residual11/21/24/25、resweep99、SAB）；47 类型差不碰
待 BEAR；process_ext 通用臂不碰；默认流式不切
（仍 shadow）；不合并 ruili-c；不推送、不发 relay，
完工待 watch 核推回读汇报。
staging 只落树内 `.tmp/stream183/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。

## 盘点（基线亲核）

方法同段165-182：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
578 名（简单臂568 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形，无重名，臂区
14625-16145 行）；**core 名无登记臂 639 名**
（1217-578），与段182 RESULT 残余读数一致。其中
`sa_std_process_*_command_ext*` 通用臂本段不碰。
478 语料 uncovered0 只是语料触发面，语料外无臂名
minim 仍 uncovered=1。

选族：合并七小族全10名——sa_hexdec 全2名
sa_hexdec/sa_hexdec_simd（core_externs 356-357 行）、
sa_mfind 全2名 sa_mfind_u8/sa_mfind_u32（357 行）、
sa_test_* 全2名 sa_test_debug_i64/
sa_test_fallible_i32_value（922-923 行）、buf 全1名
buf_length（751 行）、esc 全1名 sa_esc_html
（357 行）、hkdf 全1名 sa_hkdf_sha256（739 行）、
host 全1名 sa_host_is_bun（868 行），
无一已登记、不留半族。形状：单值 Some([],...)、
无 status 臂，与段165-182 同形；8 名单 helper
引用臂、2 名空引用臂（sa_test_fallible_i32_value
体 p 0、sa_host_is_bun 体常数 "0"，均无 helper
引用，段181 教训下逐名核 C md5，偏差如实登记
不 silently 改）。

## 消费者盘点（10 名）

- emit_core 臂：hexdec/simd 共臂（56800，n>=3，
  sa_cx_hexdec(ptr_p 0, int_p 1, ptr_p 2)）；
  mfind_u8（56805，n>=4，sa_cx_mfind_u8(ptr_p 0,
  int_p 1, ptr_p 2, int_p 3)）、mfind_u32（56810，
  n>=3，sa_cx_mfind_u32(ptr_p 0, int_p 1,
  (uint32_t)u64_p 2)）；esc_html（56815，n>=3，
  sa_cx_esc_html(ptr_p 0, int_p 1, ptr_p 2)）；
  hkdf_sha256（58572，n>=8，sa_cx_cr_hkdf
  8 参 ptr/int 交替）；buf_length（58618，n>=1，
  sa_cx_cr_buf_length(u64_p 0)）；host_is_bun
  （58850，n>=0，常数 "0"，无 helper 引用，
  特别核：minim 生成体 `return (uint64_t)(0);`
  无参）；test_debug_i64（58972，n>=3，
  sa_cx_js_test_debug(ptr_p 0, int_p 1,
  int_p 2)）、test_fallible_i32_value（58977，
  n>=1，体 p 0 恒等、无 helper）；与 SPEC190-196
  guard/helper/参数形现读一致（规格行号
  96728b8 口径，当前基线如上）。
- helper 面：7 个 helper 全已登记（Bk_func 标签
  core2 3539-3540、crypto 3572/3593、js 3859 行；
  fam 声明表 core2 6618-6619、crypto 6202/6216、
  js 7677 行；fam_refs core2 6654-6657、crypto
  6239/6282、js 7703 行），helper closure 由既有
  core2/crypto/js 族承载（hexdec/mfind/esc 同在
  core2_externs 2904-2905 行、hkdf 同在
  crypto_externs 2008 行、buf_length 同在
  crypto 名单 2020 行、test 两名同在 js 名单
  2187-2188 行、host_is_bun 同在 env 名单
  2135 行），无需新 helper、无新表面；两空引用
  名无 helper 需登记。
- provider 面：10 名不在 stream145_provider_externs
  （198-211 行），亦不在 stream145_override_externs
  （16474 行起），登记臂只作用于默认模式记账，
  provider 字节不变。
- 登记面缺口：core_batch_refs 10 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-182 同形）。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|<名>||false|true` 逐名。hexdec/simd/
mfind 两名/esc 5名同形
aligned287/families11/declared195/named211/unnamed76/
ref_edges1059；test 两名同形
aligned256/families12/declared168/named184/unnamed72/
ref_edges921；buf_length/hkdf 同形
aligned343/families14/declared256/named272/unnamed71/
ref_edges1313；host_is_bun
aligned292/families12/declared191/named207/unnamed85/
ref_edges1093。C md5：hexdec
`cb56b22c3d7459767d6343981257d240` 36509B、
hexdec_simd `ebcfabf4f715b136a326412700967b1f`
36524B、mfind_u8
`9a065f5e7f39b8387338cc82e91542b9` 28878B、
mfind_u32 `4eff465af71830fefea3e138695de07c`
28637B、test_debug_i64
`0ebb38be7a843a0dac8d3368e535c096` 11146B、
test_fallible_i32_value
`7cf6759568da533058e4dda73be974a8` 9143B、
buf_length `4b17d5adf1926abcbbc1c8995a1eee7d`
10069B、esc_html
`def124997e7154b3afea6c3eef782f92` 36884B、
hkdf_sha256 `4db2f2ab3981ff800e559e14b3ab816e`
53307B、host_is_bun
`7cebc66294add6938060a81fc518c2fe` 11137B。
10 名合源 aligned496/uncovered1（仅
sa_hexdec 一条 untagged：10 个 body
连续发射、细块记账只首个落 untagged 条，如实
登记不按 10 冒称）/families17/declared377/
named393/unnamed103/ref_edges2015，C 66712B md5
`b80528ea01c0b33c44732ddc0865c293`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-182 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs sa_crypto 臂后加 10 臂
   （guard 镜像 emit_core，8 名单 helper value、
   2 名空引用 Some([],false)、无 status），
   lib/emit_c.ml 一文件。
3. pin：blocklist183 7 检（merged10_family_covers/
   merged10_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界
   （guard0/1/3/4/8；host_is_bun guard0 以
   0 参/1 参均登记核）。
4. registry：change_log221->222（合并段只进一位）
   + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、hello 不变、478 corpus
mismatch0、suite 分段 judge by failing names（已知
环境红 emit_c core_http_client loopback 基线复现
不算回归）、登记臂578->588、无臂残余639->629。
单次测试上限 10 分钟，分段跑。
