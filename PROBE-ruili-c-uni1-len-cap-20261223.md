# PROBE ruili-c KF-NBR-01 unicode len 帽（2026-12-23）

依据 muse relay 87387「下一段自选开工」。
基线 d50384fe17d133799ac293d28d303957cddd2428
（第四段 KF-NBR-01 malloc 负守卫头，已推
回读，suite1567/0/0，登记 23/0/18、
change_log44，478 match328/mismatch0/
timeout10/静默0），分支
ruili-c-panic-residual-design。开工现读
HEAD/分支一致、tracked 干净（既有
untracked scratch 不入仓不删）；已读
AGENTS.md、第四段 RESULT 与登记表 23 条。
不推送、不发 relay、不改水位；不碰 held
项（残项11/21/24/25、inventory166/169、
resweep99、ococ hello、27备份、SAB）与
待裁项（超帽正数 fork2、calloc ASM 面、
RSA>2048、KF-TLS-01 销登记阈值 N）。

## 选型

登记表 23/0/18 现读后排序：KF-DIR-05
held 随166；KF-LDN-01/02 writev/sendmsg
待实施批；KF-SIG-01 SIGPIPE 翻向无裁定；
KF-NBR-04/05 shapes 陈旧纯证据；PAN/TMO
登记等价与 flaky 无真推进面；KF-TLS-01
残差待裁。KF-NBR-01 gaps 余点
「unicode len帽/null-OOB SIGSEGV/
累积超帽」中 unicode len 帽方向已锁：
interp（len<=0 返 0，其余无帽）与
emit_c（len<=0 返 0，len>1GiB panic101）
均可处理大输入，唯 ASM stub 硬编码
len>200000 panic1402「out of memory」，
且负 len 不返 0（无符号比超帽 panic，
form99 时先报 form 错）。ASM scratch
本就走 heap arena 并有 heap_cap 检查，
200000 帽是冗余低帽。单段可闭合，选之。
null-OOB 与累积超帽维持登记，本段不动。

附带同函数守卫面：ASM out_cap 比较为
无符号 jb，cap=-1 被当作巨大 cap 而
误写 out（interp/emit_c cap<needed 不写，
静默错值）；同段改有符号比较镜像两端。

## probe（fail-before）

脚本 .tmp/uni1/probe.py（不入仓），17 形
× interp/ASM/emit_c 三端同源码，memset
填充 'a'，needed+首尾字节校验编码
ok/rc42，静默=同 rc 异 stdout。
before：match4/fork13/静默1。

- match4：u01 len200000、u09 len0
  form99 返 0、u10 小 EDEC NFC needed2、
  u14 len200001 form99 三端 panic1402
  form exact。
- fork（ASM panic1402 OOM，interp/emit_c
  ok）：u02 len200001、u03 1M、u04 4M、
  u05 200001 NFD、u06 200001 cap0、
  u11 200001 尾 EDEC、u12 12M、u13 20M、
  u15 U+FDFA×70000（210000B，NFKD
  最坏展开 18cp/3B）cap0、u17 40M。
- fork（负 len）：u07 len-1 ASM panic1402
  OOM 对 interp/emit_c 返 0；u08
  len-100 form99 ASM panic1402 form 对
  两端返 0（len<=0 在 form 校验前）。
- 静默1：u16 cap=-1 ASM 误写 out
  （哨兵 170 被覆盖，stdout bad）对
  interp/emit_c 不写（ok），同 rc42。

证据 before 17 行 md5
ff0d6a4aeb34576e98a39f09004d5fee，入仓
known-fork-registry-uni1-evidence-
20261223.jsonl（before 段，after 补
同文件）。

## 实施口径（镜像既有两端，不翻规格）

ASM sa_unicode_normalize 入口：rsi
有符号 <=0 返 0（在 form 校验前，同
interp/emit_c）；form 校验不变；
200000 硬帽改为 rsi>heap_cap
（1090519040）panic1402 OOM（防
scratch 乘法溢出，之后既有
cursor+scratch<=heap_cap 检查为最终
闸）。scratch 系数 80 收紧为 32：表
现读最坏展开 compat U+FDFA 18cp/3B
=6cp/输入字节，canon 最坏 1.5，
Hangul 1，故 count<=6*len、scratch
需 <=24*len 字节，32*len+256 留
33% 余量；arena 内可达 len 由约
13.6M 升至约 34M。out_cap 比较
jb 改 jl（有符号，cap 负不写）。
interp/emit_c 零改。残差：len 使
cursor+32*len 超 heap_cap 时 ASM
仍 panic1402 OOM 而 interp/emit_c
ok（u17 40M 形），属 arena 累积帽
登记类，不在本段自决扩容。
