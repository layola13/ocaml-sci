# RESULT ruili-c 段136 hook 命名契约（2026-12-29）

依据 muse relay 104478：「段135入账。立即自选
清单下一项开段136真实现带测试,推后报小节名
与号;流式默认切换仍等裁定不自切。」接口待裁
清单（RESULT 段135 末尾）剩余 6 项第一项 =
hook 命名 sa_reg_init__<stem>。基线 0762bf2，
DESIGN checkpoint 963a081，实现 41eeecb，
registry 62613e6。

## probe：现形与缺陷（现读+实测 29 形）

hook 名拼接两处内联 `"sa_reg_init__" ^
stream131_sanitize_stem stem`（定义重命名、
dispatcher hook_of_stem），无单一真相源、无
契约注释；bin/main.ml、lib/compile.ml 不涉。
stem = chunk 文件名去 .sa（段133 保证非空）；
sanitize 逐字节 [A-Za-z0-9_] 原样、其余每
字节折 '_'（非 ASCII 逐字节）。定义落本
chunk .c 外部链接，声明+调用在 carrier
dispatcher，manifest hooks 同序，每 hook 至多
一次；无 registry chunk 无 hook；inits 按 stem
或精确 hook 名定序。
合法实测保留：runtime+main const 定义/声明/
调用/manifest 一致 cc 链接运行 rc0 ok；
a-b/a.b/a+b c/反斜杠折 a_b/a_b/a_b_c/a_b
cc rc0；Main+main 大小写精确双 hook cc rc0；
关键字 stem int/static 合法；stem=sa_reg_init
hook 与 dispatcher 不撞；200 字符 stem 原样；
'-' hook sa_reg_init___；café hook
sa_reg_init__caf__；a__b 与 a-b 相异；
9lives hook 本身合法；用户 @export
sa_reg_init__main 产物 sa_ 前缀不撞；无 const
hooks=[]；单 chunk 回退无重命名。撞名现状已
响亮：a-b+a_b、a.b+a-b、'-'+'_'、café+caf__
双 const rc1 Emit_error、out_dir 未建；孪生
仅一侧 const 合法、hook 只调一次；空 stem
段133 响亮。
缺陷一无单一真相源、契约未 pin；缺陷二撞名
错误只报 hook 名不报相撞两 stem。登记不改：
inits 写 sanitized 形 a_b 静默不匹配回退
（匹配规则项）；引号 stem manifest JSON 损坏
（字段项）；数字首 stem shard 头 guard
9LIVES_TU_H0000_H 非法、cc 失败（段128 guard
邻面，非 hook 之过）；用户 @extern 冒名 hook
属 sa_ 保留命名空间。

## 契约（真实现，41eeecb）

单一真相源 lib/emit_c.ml：
stream131_hook_prefix = "sa_reg_init__" +
stream131_hook_name_of_stem + 契约注释（stem
来源/sanitize 映射与多对一折叠/大小写精确/
前缀保 C 标识符形/与 dispatcher 永不撞/定义
声明调用 manifest 四处同名至多一次/无
registry 无 hook/孪生单侧合法双侧响亮/inits
命名口径/单 chunk 无 hook）。两拼接点改调用
该函数。缺陷二闭合：hooks 表携 (hook, stem)，
撞名 Emit_error 指名 hook 与相撞两 stem
「hook name collision <hook> (chunks '<a>' and
'<b>')」。bin/main.ml 零改，lib/compile.ml
diff0；流式仍 shadow/env 门控，不切默认。

## bin 级复测 / 等价核

probe 29 形复测产物 md5 与改前比对 213 份
（manifest vm_hwm 除外）diffs0：合法形逐字节
不变，差异仅撞名错误文本指名两 stem。cc 按
link_order 链接运行均 rc0、stdout ok 同改前。
hello 默认 md5
c522e7de0392ba0f47aab8e55550d8fc 同段135。
语料 478 四模式 1452 份 md5 + dual 逐例同
段135 final diffs0；fam_aligned
94388/94606 uncovered218；默认 17616826、
逃生 32390255、shrink_only 17620004、
pool_only 32385693。

## pin / suite / 478 / registry

pin stream136 5 名（hook_name_contract：函数
值表+定义声明调用 manifest 一致计数；
hook_collision_loud：三组撞名响亮指名两 stem
且 out 未建、孪生单侧合法；hook_case_and_shape：
大小写双 hook、关键字/双下划线形；
hook_inits_names：stem 定序、精确 hook 名
定序、sanitized 形不匹配回退；
hook_single_and_default：单 chunk 无 hook、
无 const hooks 空、默认无 hook 名），A4 含
5 名全 ok。
suite 分段 2678/0/0 非 full（基线 2673 +5；
A450+450+450+889=2239/0，B426/0，尾13/0，
67 调用恰覆盖一次，stdin</dev/null；A1/A2/A3/
B/尾日志 md5 同段135
9d453a81/1ffaca1d/234c347d/c6cf2b7d/
e8e34230，A4 1cbf0b19 含 stream136 5 名；
test_sci.ml 还原 pin 版 md5 9b6db876；TMPDIR
落 .tmp/stream136/tmpdir；A 段中途 runtime
重启中断 A3，变体版 test_sci.ml 已 git 还原
md5 核对，A3/A4 重跑）。
478 全扫 match345/mismatch0/emit_reject115/
match_stub5/stub_surface3/timeout10，
silent0；timeout 中 3 例单跑 30s interp/C
rc0 stdout 同（e4bc24474d/acfa451075/
ad9bab9cfa），有效口径 match348/timeout7，
同段135 有效口径。
registry entries/candidates/tombstones
23/0/18 不变，change_log 174->175 末条
stream136-hook-naming-contract ruling104478；
evidence 9 行；validate violations 空、
generate 后 check-view diffs 空、gate
--expect 23,0,18 ok，registry_sha256
132bc1142e1aabb1c0a5d0ec97302396eecec71d80
bf271c60dec096399929e2。

## 冻结面

相对 0762bf2：lib/emit_c.ml +77/-26（hook
单一真相源+契约注释+撞名指名接线，emit 逻辑
其余零改）、test/test_sci.ml +213（pin 5 名）；
bin/main.ml、lib/compile.ml diff0。其余为
DESIGN/RESULT/registry/evidence/harness 同步。

## 接口待裁清单（剩余 5 项，原样登记）

hook 命名本段定版（如上）。剩余：dispatcher
形状（carrier 内 sa_reg_init 顺序调 hook）、
manifest131 字段集、link_order 文件、
inits/segments 匹配规则、单 chunk 回退。
不擅自切默认。

## 残差

刀五仍未做；fam_uncovered 218 不变；47 pin
类型差待 BEAR；流式未切默认（接口待裁如
上）；manifest 引号 stem JSON 损坏、数字首
stem shard guard 非法登记待裁；held
（resweep99、residual11/21/24/25、
inventory166/169）与 SAB 未动；不合并
ruili-c；不推送不发 relay 不改水位/memory，
待 watch 核推回读。
