# DESIGN ruili-c 段184 http3/last/md5/parse/pbkdf2/pem/sha/ui 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；本轮只收段184
（合并 SPEC197-206 十小族共10名），不开下一段。规格
`~/workspace/goals/muse-family-relay-watch/hidden_files/seg197/SPEC197.md`
至 `seg206/SPEC206.md`（规格基线 96728b8/臂488/残余729，
行号现读复核，数字按段183后口径）。基线头 `f4e864f`
（段183 RESULT，登记臂588、无臂残余629名、
suite2987 分段全绿、478 mismatch0 有效
match348/timeout7、change_log222、hello md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B），分支
`ruili-c-panic-residual-design` 亲核一致，tracked 干净
（既有 untracked scratch 不动、不纳入提交），磁盘 88G。
不碰 held（inventory166 opendir/169 recvfrom、
residual11/21/24/25、resweep99、SAB）；47 类型差不碰
待 BEAR；process_ext 通用臂不碰；默认流式不切
（仍 shadow）；不合并 ruili-c；不推送、不发 relay，
完工待 watch 核推回读汇报。
staging 只落树内 `.tmp/stream184/`，TMPDIR 同落树内，
禁 /tmp staging、禁整 env/ps 探查。

## 盘点（基线亲核）

方法同段165-183：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
588 名（简单臂578 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形，无重名，臂区
14625-16177 行）；**core 名无登记臂 629 名**
（1217-588），与段183 RESULT 残余读数一致。其中
`sa_std_process_*_command_ext*` 通用臂本段不碰。
478 语料 uncovered0 只是语料触发面，语料外无臂名
minim 仍 uncovered=1。

选族：合并十小族全10名（各1名散名）——
sa_std_http3_constants_json（core_externs 408 行）、
sa_std_last_error（902 行）、sa_md5（728 行）、
sa_parse_float（1604 行）、sa_pbkdf2_hmac_sha256
（738 行）、sa_pem_decode（742 行）、sa_sha1
（729 行）、sa_sha384（731 行）、sa_sha512
（732 行）、ui_username（869 行），
无一已登记、不留半族。形状：单值 Some([],...)、
无 status 臂，与段165-183 同形；10 名全单 helper
引用臂（含 sa_std_last_error 体为变量
sa_cx_std_last_error 无调用、http3 体
sa_cx_probe_const，均按规格+现读登记该引用，
无空引用臂；段181 教训下仍逐名核 C md5，
偏差如实登记不 silently 改）。

## 消费者盘点（10 名）

- emit_core 臂：http3_constants_json（57123，n>=1，
  sa_cx_probe_const(0, 常量JSON, ptr_p 0)）；
  last_error（58960，n>=0，体变量
  "sa_cx_std_last_error"，无调用）；md5（58562，
  n>=3，sa_cx_cr_hash(0, ptr_p 0, int_p 1,
  ptr_p 2)）、sha1（58565，alg1）、sha384
  （58571，alg3）、sha512（58574，alg4）同形；
  parse_float（56863，n>=2，
  sa_cx_parse_float(ptr_p 0, u64_p 1)）；
  pbkdf2_hmac_sha256（58599，n>=7，
  sa_cx_cr_pbkdf2 7 参 ptr/int 交替、末二
  ptr_p 5/ptr_p 6）；pem_decode（58616，n>=7，
  sa_cx_cr_pem_decode 7 参）；ui_username
  （58877，n>=4，sa_cx_ui_username((uint64_t)p 0,
  ptr_p 1, int_p 2, ptr_p 3)）；与 SPEC197-206
  guard/helper/参数形现读一致（规格行号
  96728b8 口径，当前基线如上；pbkdf2/pem
  第6参现读 ptr_p、规格记 int_p，helper 同，
  不影响臂形，如实登记）。
- helper 面：7 个 helper 全已登记（Bk 标签
  probe 4026、io_time 3840 Bk_decl、crypto
  3570/3572/3574、core2 3540、env 3661 行；
  fam 声明/refs probe 4934/4955、io_time
  5979/5989、std_last_error_decl 8016/8020
  附近、crypto 6200-6204/6234/6238/6244、
  core2 6641/6680、env 6303/6352 行），
  helper closure 由既有 probe/io_time/crypto/
  core2/env 族承载（http3 同在 probe_externs
  1678 行、last_error 同在 io_time_externs
  2168 行、md5/sha/pbkdf2/pem 同在
  crypto_externs 1997-2011 行、parse_float
  同在 core2_externs 2913 行、ui_username
  同在 env_externs 2136 行），无需新 helper、
  无新表面。
- provider 面：10 名不在 stream145_provider_externs
  （198-211 行），亦不在 stream145_override_externs
  （16506 行起），登记臂只作用于默认模式记账，
  provider 字节不变。
- 登记面缺口：core_batch_refs 10 名无臂。无臂时
  externs 发射循环走 `None -> emit_core s` 不登记
  family，body 作 untagged 保守 root（段164-183 同形）。

## 红探针（基线 minim，先红）

逐名单源 minim 基线 uncovered1、
`untagged|<名>||false|true` 逐名。http3
aligned291/families13/declared202/named219/unnamed72/
ref_edges1029；last_error
aligned300/families11/declared160/named176/unnamed124/
ref_edges926；md5/pbkdf2/pem/sha1/sha384/sha512
6名同形 aligned343/families14/declared256/named272/
unnamed71/ref_edges1313；parse_float
aligned287/families11/declared195/named211/unnamed76/
ref_edges1059；ui_username
aligned292/families12/declared191/named207/unnamed85/
ref_edges1093。C md5：http3
`37aae611e3c1c9e87bc0a2d1d90d57c2` 39008B、
last_error `6925094a32993873535993b9c99e6b44`
11798B、md5 `e321009420781acb22b6c693970824dc`
50173B、parse_float
`7cd952cabf31d5571f191257f1397409` 29929B、
pbkdf2 `d3fb1efafd03e3b7c3977340aaa61c24`
53268B、pem_decode
`b2c02b96fa8abe4c3bc1604d3b8f7851` 41553B、
sha1 `4aaaa3286598adfb7948d472500d25f3` 50176B、
sha384 `b2619125ae2d04d6184831e8aecf8bec`
50182B、sha512
`2e85b01e3380fa287631e5d4cba7faed` 50182B、
ui_username `dcded30fa89e2634e1b8cfaf0307d981`
39016B。10 名合源 aligned607/uncovered1（仅
sa_std_http3_constants_json 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families20/declared430/
named447/unnamed160/ref_edges2267，C 76030B md5
`395331a60d72a9b2579e633e8b8c5029`。hello 基线 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 实施计划（仿段165-183 五提交链）

1. 本 DESIGN 提交。
2. 实现：core_batch_refs sa_host_is_bun 臂后加 10 臂
   （guard 镜像 emit_core，10 名单 helper value、
   无 status），lib/emit_c.ml 一文件。
3. pin：blocklist184 7 检（merged10_family_covers/
   merged10_decl_conditional/verdict_registration_only/
   report_fields_byte_eq 红先行 + synthetic_shadow_uncut/
   accounting_identities/escapes_independent 3 不变式），
   先单独跑 pin 核输出再跑全套分段。decl_conditional
   逐名以 guard-1 参未登记、guard 参登记核下界
   （guard0/1/2/3/4/7；last_error guard0 以
   0 参/1 参均登记核）。
4. registry：change_log222->223（合并段只进一位）
   + evidence 9 行。
5. RESULT：读数齐全。

验收门：逐名 minim uncovered 1->0、生成 C md5 逐名
同基线（byte-identical）、hello 不变、478 corpus
mismatch0、suite 分段 judge by failing names（已知
环境红 emit_c core_http_client loopback / core_pty
flake 基线复现不算回归）、登记臂588->598、
无臂残余629->619。单次测试上限 10 分钟，分段跑。
