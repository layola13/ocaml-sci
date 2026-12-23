# PROBE ruili-c KF-NBR-01 peer compare helpers 负 len/null 守卫（2026-12-23）

依据 muse relay 87527「下一段自选开工」。
基线 d59c5779df5d5da2cf90489a73eb9eb09e3ad687
（第五段 KF-NBR-01 unicode len 帽头，已推
回读，suite1575/0/0，登记 23/0/18、
change_log45，478 match328/mismatch0/
timeout10/静默0），分支
ruili-c-panic-residual-design。开工现读
HEAD/分支一致、tracked 干净（既有
untracked scratch 不入仓不删）；已读
AGENTS.md、第五段 RESULT 与登记表 23 条。
不推送、不发 relay、不改水位；不碰 held
项（residual11、inventory166/169、
resweep99 收尾、ococ hello、27 备份、
SAB）与待裁项（40M arena 扩容、len 极大/
i63 三端文案、超帽正数 fork2、calloc ASM
面规格、RSA>2048、KF-TLS-01 销登记阈值
N——只探现形/登记，不自定规格实施）。

## 选型

登记表 23/0/18 现读后排序同第五段：
KF-DIR-05 held 随166；KF-LDN-01/02
writev/sendmsg 待实施批；KF-SIG-01
SIGPIPE 翻向无裁定；KF-NBR-04/05 shapes
陈旧纯证据；PAN/TMO 登记等价与 flaky
无真推进面；KF-TLS-01 残差待裁。
KF-NBR-01 gaps 余点「null-OOB SIGSEGV/
累积超帽」中，null 面在 peer compare
helpers 簇（sa_hexdec(+simd)/sa_esc_html/
sa_b64dec(+simd)/sa_mfind_u8/sa_mfind_u32，
emit_asm 同段 transcribe）有可闭合子面：
interp/emit_c 对负 len/cnt、null in/out、
null hay/ndl 均有明确守卫值（现读
lib/interp.ml、lib/emit_c.ml sa_cx_*），
唯 ASM stub 用无符号循环比较，负 len 被
当巨大长度越界读/写（静默错值或
SIGSEGV），且 sa_b64dec null out、
sa_mfind_u32 null hay 直接解引用。
方向已锁（镜像既有两端守卫值），单段
可闭合，选之。累积超帽与一般 null-OOB
维持登记，本段不动。

附带同簇一处 interp  outlier：
sa_b64dec null in（len>0）interp 无守卫
抛 Runtime「expected pointer」rc1，
emit_c 返 0，且同簇 hexdec/esc_html
interp 均显式 null 返 0；ASM SIGSEGV。
按同簇既有守卫口径三端归一返 0。

## probe（fail-before）

脚本 .tmp/mf1/probe.py（不入仓），24 形
× interp/ASM/emit_c 三端同源码，期望值
编码 ok/rc42、哨兵 170 验不写，静默=
同 rc 异 stdout。before：match10/
fork14/静默10。

- match10：p01 hex 正常、p04/p05 hex
  null in/out、p06 esc 正常、p08 esc
  nulls、p09 b64 正常、p14 mf8 正常、
  p18 mf8 null hay+nlen 负返 hlen、
  p19 mf8 nlen0/null ndl、p20 mf32 正常。
- 静默9（ASM bad/rc42 对两端 ok）：
  p02 hex len-1、p03 hex_simd len-100
  （越界解码返正数）、p10 b64 len-1、
  p11 b64_simd len-8（同）、p15 mf8
  nlen-1 返 hlen 对两端 0、p16 mf8
  hlen-1 越界找到 idx2 对两端 0、p17
  mf8 null hay+nlen0 返 0 对两端 hlen、
  p21 mf32 cnt-1 越界找到 idx1 对两端
  返 cnt、p24 mf8 hlen/nlen 双负返
  hlen 对两端 0。
- fork 非静默4：p07 esc len-1 ASM
  SIGSEGV（rc-11）对两端返 0；p12 b64
  null out ASM SIGSEGV 对两端返 5；
  p13 b64 null in interp rc1 Runtime
  错、ASM SIGSEGV、emit_c 返 0；p22
  mf32 null hay ASM SIGSEGV 对两端返
  cnt。
- 残差形1（待裁，只探登记）：p23 hex
  len=2^62，interp i63 截断负返 0、
  emit_c 超 DATA_MAX 返 0、ASM 越界
  解码静默 bad。len 极大/i63 口径待裁，
  本段不实施，登记残差。

证据 before 24 行 md5
daf242bb542ee8891c4758e0ff88ee52，入仓
known-fork-registry-mf1-evidence-
20261223.jsonl（before 段，after 补
同文件）。

补记（pin 抽块时发现，同簇）：p25
sa_b64dec 单独声明（无 simd/deno）正常
形，ASM stub 调用 .Lb64_val 而其发射
条件只认 deno_btoa/atob/b64dec_simd，
ld undefined reference 对两端 ok。
before fork 非静默，修发射条件含
sa_b64dec。合计 25 形 before match10/
fork15/静默10，after match24/fork1
（p23 i63 残差）/段内静默0。

## 实施口径（镜像既有两端，不翻规格）

- ASM sa_hexdec/sa_esc_html：len 有符号
  <=0 返 0（旧 test/jz 只挡 0），null
  守卫不变。
- ASM sa_b64dec：len<=0 或 in null 返
  0；out null 只计数不写（旧无守卫
  SIGSEGV），返解码长同两端。
- interp sa_b64dec：len>0 且 in null
  返 0（同 emit_c 与同簇 hexdec/
  esc_html interp 守卫）；out null
  既有不写返长不变。emit_c 零改。
- ASM sa_mfind_u8 守卫序镜像两端：
  hlen>0 且 hay null 返 hlen（先于
  nlen 判定，锁 p17/p18）；nlen<=0
  返 0；hlen<=0 返 0；nlen>hlen 返
  hlen；ndl null 返 hlen；其余搜索
  不变（有符号比较）。
- ASM sa_mfind_u32：cnt<=0 返 cnt；
  hay null 返 cnt；其余搜索不变。
- 残差：len/cnt 极大正数（>emit_c
  DATA_MAX 1GiB、i63 截断形 p23）ASM
  仍越界读/写对两端返守卫值，属
  len 极大/i63 待裁登记，不在本段
  自决。
