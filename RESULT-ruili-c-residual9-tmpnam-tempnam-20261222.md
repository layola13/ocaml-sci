# RESULT residual9 tmpnam/tempnam（2026-12-22）

裁定：残项表 #9 tmpnam/tempnam 不推荐，竞态 API
保登记，安全形 mkstemp 已入面（inventory62 残差
全表 #9；inventory4 更正登记并落地 mkstemp A，
tmpnam/tempnam 保登记不镜像，glibc 本身警告其
危险）。muse relay 80816 派单（残项8入账残余
11，清单顺序自选，recon 先报再实施），recon
已报 muse id 80818。本段不改裁、不实现竞态
API：探针核现形 + 补 pin 缺口 + 登记关闭。
基线：残项8头 7010864d14e654464f40266b6cdd953d00bbc802
（suite 1282/0，隔离分支 ruili-c-residual8 已推
layola13/ocaml-sci 回读），新建隔离 worktree
~/workspace/ocaml-sci-residual9、分支
ruili-c-residual9 自该头续。主树与远程 ruili-c
不动；本段不推送、不发 relay，完工回报父级
核推。inventory166/169、resweep99、ococ hello
等用户本人放行维持不碰；未碰 SAB。

## 结论

现形与登记逐格一致，无静默错值，无竞态面被
新开，无实现改动（lib/ 零改）。tmpnam/tempnam
两名在 lib/ 仅注释登记（lib/interp.ml remove/
mkstemp 头注「stay registered」），无 dispatch
臂、不在 emit_c libc_externs、无原型自声明；
三端全响亮：interp unknown extern 陷阱、emit_c
致命 weak stub（诊断 + exit(1)，tmpnam stub
签名与 <stdio.h> 原型冲突 cc 直接拒）、
emit_asm stub exit 99。安全形 mkstemp 确已入面
（interp 真实现 O_EXCL mode 600 + emit_c 直连
libc + POSIX 原型自声明，既有 pin「interp/
emit_c mkstemp a」），tmpfile 同为安全形
（interp 真实现 + emit_c 直连）。pin 缺口六处
已补，suite 1282 -> 1288。残余 11 -> 10
（#9 保登记关闭；下述登记面不新增残项）。

## 探针读数（三端同源小程序）

声明形：tmpnam(&s: ptr) -> ptr、
tempnam(&dir: ptr, &pfx: ptr) -> ptr，调用后
判空打印/返码；mkstemp 安全形对照组。

| 形 | interp | emit_c | emit_asm |
|---|---|---|---|
| tmpnam 调用 | rc1 unknown extern 'tmpnam' | weak stub `void *tmpnam(void*)` 与 stdio `char *tmpnam(char*)` 冲突，cc 拒（conflicting types） | stub exit 99 |
| tempnam 调用 | rc1 unknown extern 'tempnam' | c99：weak stub（nm W）诊断 + exit 1；gnu99：stdio POSIX 原型冲突 cc 拒 | stub exit 99 |
| 仅声明未调用 | rc0 ok | stub 照发，cc 仍拒（tmpnam 冲突） | stub 在文，rc0 ok |
| 强符号 rt 覆盖 | — | tempnam rt 强符号覆盖 weak stub rc0 ok（已裁强符号路线）；tmpnam rt 仍 cc 拒（stub 签名冲突先行） | — |
| mkstemp 安全形 | rc0 ok（O_EXCL 建文件、改写模板、close/remove） | rc0 ok（直连 libc，`extern int mkstemp(char *);` 自声明） | stub exit 99（asm 缺席登记面，同 residual5 族） |

逐格对照登记：不镜像——三端无一返名、无一
静默错值，竞态面（先得名后开文件 TOCTOU）
未被新开；强符号覆盖是用户自带 runtime 的
已裁路线（residual7/8 同口径），非本侧开面。
安全形已入面——mkstemp interp/emit_c 真形
实测 rc0，emit_asm 缺席为既有 asm 登记面，
不属 #9 新增。可用性分叉（声明 tmpnam 即
emit_c cc 拒、interp/asm 可跑）为保登记的
安全侧分叉，登记于此不扩面：若日后改裁
镜像，须连 libc_externs + 原型 + interp 臂
一并定价，本段不预做。

## Pin 覆盖核与补钉（test/test_sci.ml，+134 行，suite +6）

既有覆盖：mkstemp 安全形「interp mkstemp a」/
「emit_c mkstemp a」（含坏模板 EINVAL、缺目录
ENOENT、fdopen 回读）；tmpnam/tempnam 本体
三端零 pin（仅注释登记）。

新增（mkstemp pin 后）：

- interp tmpnam tempnam loud：两名均
  Runtime_error unknown extern '<name>'。
- emit_c tmpnam tempnam stub text：两名
  SA_WEAK stub 签名 + 诊断文在生成 C，
  无 libc 直连原型。
- emit_c tmpnam cc loud：生成 C cc -std=c99
  拒（stdio 原型冲突），响亮不静默。
- emit_c tempnam_stub_exit：c99 编过、运行
  exit 1 无 stdout（诊断走 stderr）。
- asm tmpnam exit99 / asm tempnam exit99：
  stub 文在 asm、as/ld 运行 exit 99
  （run_asm_src 的 thr_asm_dir 已删，pin 内
  自建 as/ld 运行）。

## Suite

全量 ./_build/default/test/test_sci.exe（TMPDIR
指 worktree .tmp）：1287 passed; 1 failed; 0 skipped，
失败名 tls server asm 1302 mtls openssl
（tls flaky，前两跑同名 ok；基线 1282/0，
+6 新 pin 六名 ok，判失败看名字）。过程：
首跑 asm 两 pin 因 run_asm_src 目录已删
code=-1 失败（1286/2，失败名 asm tmpnam/
tempnam exit99，非实现问题），改 pin 自建
运行后第二跑 1286/2（失败名 emit_c
core_http_client、core_http_client_sse，
首跑同名 ok，网络 flaky），第三跑如上。suite 残留
已清理，工作树干净（.tmp/ 探针目录除外，
不提交）。

## 提交

- checkpoint(unproven)：test/test_sci.ml。
- 本 RESULT 收尾提交（见 git log 头）。
- 未推送（父级核推）；未发 relay。
