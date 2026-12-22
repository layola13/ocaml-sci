# RESULT residual14 global null/vars_json/os 表（2026-12-22）

裁定：残项表 #14 global null / vars_json / os 表已裁保 A，
验证关闭（inventory62 残差全表 #14，零投入；源
agents-global-eval §2/§3/§4 评估建议 A）。muse relay
81565 派单：残项13 关账、残余 7，残项14。探针设计先
落盘 hidden_files/residual14/PROBE-DESIGN-residual14-
global-null-vars-json-os-20261222.md。基线残项13 头
085934f6ed2e4703e2c87aa14c3e025be48b9640（分支
ruili-c-residual13，suite 1312/0，已推回读），新建隔离
worktree ~/workspace/ocaml-sci-residual14、分支
ruili-c-residual14 自该头续。主树、residual13 worktree
（未跟踪 .tmp/ 未碰）与远程 ruili-c 不动；本段不推送、
不发 relay、不更新水位，完工回报父级核推。残项11
（held）/inventory166/169、resweep99、ococ hello 维持
不碰；未碰 SAB。

## 结论

三面现形与裁定 A/登记逐项一致，无合法程序静默错值，
无实现改动（lib/ 零改）：global null 保 C return 1
（安全侧）、vars_json extra 保 C 插入序、os 表保 C
分离。asm 端三面分叉手工探针实测登记并钉现形（null
误用形崩/存 null 返 0、neg klen miss、os 指针形假
句柄），均为误用面或既登记 asm 形，合法形三端一致。
pin 缺口二十二处已补，suite +22。残项14 关账与否待
muse 入账，不自称残余已降（派单口径残余 7）。

## 三面逐项核验（手工探针同源小程序三端）

探针在 worktree .tmp/probe14/（不提交）：gnull_all/gok/
gloud_*（global）、vars/vars_asm（vars_json 八 extra
键 + HOME 覆盖 + remove）、os_cross/os_asm（跨族六形）；
interp（main.exe run）、emit_c（build-c + cc -std=c99
-O1）、asm（build-asm + as/ld）。

### 面1 global null（裁定 A 保 C return 1）

| 格 | interp | emit_c | asm | 判定 |
|---|---|---|---|---|
| null key klen=3 六臂 | Runtime expected pointer，exit 1（逐臂单例） | 全 return 1 | add/set/set_once 返 0（存 null 指针不解引用）；get/bytes_get 空表 miss 3；bytes_set 名字拷贝崩 139；set 后 get 解引用已存 null 崩 139 | 登记分叉本体；asm 误用面新登记 |
| bytes_set null value vlen=3 | Runtime expected pointer，exit 1 | return 1 | 崩 139 | 同上 |
| null key klen=0 | ok，set/get 往返 7 | 同 | 同 ok | 合法面三端一致 |
| null value vlen=0 | ok，空值往返 olen 0 | 同 | 同 ok | 同上 |
| klen=-1 | ok（63 位截断视空，空 key get 11） | 同 | set 返 0 存不匹配长度，空 key get miss 3 | asm 分叉登记 |
| bytes_get null buf cap=16 | ok return 0 olen 3（跳写） | 同 | 崩 139（向 null 拷贝） | asm 分叉登记 |
| u64_get null out | Runtime store to non-pointer，exit 1 | return 0（slot 跳写） | 崩 139 | 登记分叉本体 |
| klen=2^40 null key | Runtime expected pointer，exit 1 | return 1 | set 返 0（存 null） | 同上 |
| klen=2^40 有效指针 | PANIC 101，exit 229 | return 1（DATA_MAX cap） | 未探（同 null 形存长度） | 与评估表逐字 |

C 一行读数：add=1 set=1 once=1 get=1 bset=1 bget=1
nullval=1 negset=0 negget=0 negv=11 emptyset=0
emptyget=0 emptyv=7 bnullset=0 bnullget=0 bnullolen=0
bset2=0 nullbuf=0 nullbuf_olen=3 kset=0 nullout=0
huge=1 hugeptr=1。interp ok 形同值（neg/empty/null
value/null buf 段逐字一致）。根源同评估：interp
bytes_of_ptr 非指针抛 Runtime_error，C sa_cx_st_in
len>0 null / 超 cap 标 bad 各臂 return 1，sa_cx_slot64
跳写 null out。保 A 成立：不做 C 崩溃对齐（波及
string 组）、不修解释器、不 panic 化。

### 面2 vars_json extra 多键序（裁定 A 保插入序）

八 extra 键 SA_R14_ZZA..ZZH（值 1..8）+ 覆盖 HOME=
r14home + remove ZZD 后复查，index_of 读数：

| 格 | interp | emit_c | asm | 判定 |
|---|---|---|---|---|
| extra 八键序 | Hashtbl fold 序（index 9722,9524,9623,9557,9755,9590,9656,9689，集合/值同） | 插入序严格递增（9524,9557,…,9755） | 插入序（槽序，严格递增核 ok） | 登记分叉本体 |
| base 段 HOME 覆盖 | 原位生效（index 5208） | 同 index 5208 | 存在且在 extra 段前 | 双端一致 |
| remove extra 后 | 该键消失（-1），余键在 | 同，首 extra index 不变 | 同 | 一致 |

集合与值三端相同，仅 extra 序分叉。生成文注释在：
「insertion order kept for vars_json extras (the
interpreter folds a Hashtbl, order unspecified)」。
保 A 成立：不双端排序、不镜像 fold、不改解释器表。

### 面3 os_user_info 表分离（裁定 A 保分离）

跨族六形（uname 不可控，读数以相对关系钉；本机
getlogin 失败 uname="user" len 4，句柄号三端同序
100000 起）：

| 格 | interp | emit_c | asm | 判定 |
|---|---|---|---|---|
| hash_new → ui_username | len 0 | len 4 "user"（miss） | len 0（指针形零长） | 登记分叉本体 |
| ee_new → ui_username | len 0 | len 4 "user"（miss） | len 0 | 同上 |
| os → buf_length | uname 长（4） | 0（crypto 表 miss） | 4 | 同上 |
| os → hash_update(+X) → ui(os) / ui(新句柄) | 4 / 5（"userX"） | 4 / 4 "user"（miss） | 4 / 4（update 返同指针） | 同上 |
| os → hash_digest → ui(os) / ui(新句柄) | 4 / 32 零字节 | 4 / 4 "user"（miss） | 4 / 32 | 同上 |
| os → js_value_release → ui(os) | 4 "user"（已删 miss） | 4（users 表未动，uname 本身） | 4（release no-op） | 同读数，语义分叉登记 |

生成文头注在（评估 D 可选项已随 env 段落地）：
「its table is separate from the crypto hash table,
so cross-family ui_username reads miss to "user" (the
interpreter shares one handles table; registered
divergence…)」，同头注登记 null 形「len > 0 with a
null pointer is the failure shape where the
interpreter raises Runtime_error (safer side,
registered)」。跨族读为句柄误用，保 A 成立：不做
C 统一表、不修解释器分表。

## Pin 覆盖核与补钉（test/test_sci.ml，suite +22）

既有覆盖：global 合法形（core string 组 156 检查）、
vars_json 单键 needle/remove/HOME（core_env_vars 106
检查）、os 合法形/miss（core_env_os 42 检查）；null
形、多键 extra 序、跨族六形此前零 pin。

新增（残项13 pin 后）：

- emit_c global_null_forks：C 全形一行读数逐字。
- interp global null ok shapes：ok 形合并一行逐字。
- interp global null loud add/set/once/get/bset/bget/
  nullval/huge/nullout 九名：逐臂 Runtime_error
  消息逐字（expected pointer / store to
  non-pointer）。interp global huge ptr panic：
  exit 229（run_module 吞 Panic 101 返码）。
- asm global null crash：null value/null out/null
  buf/null key bytes_set/set 后 get 五形均 139。
  asm global null store miss：null key
  set/add/set_once/huge 返 0、get/bytes_get miss 3。
  asm global empty shapes：neg klen miss 形（检查
  程序返 1）、空 key/空 value ok。
- emit_c vars_json_extra_order：八键插入序严格递增
  + HOME 在 extra 前 + remove 消失 + 首键 index
  不变（13 检查）。interp vars_json extra set：
  集合/值存在 + extra 在 base 后 + remove 消失 +
  序互异抽查（不钉 fold 序）。asm vars_json extra
  order：同 C 序核。
- emit_c os_cross_family / interp os cross family：
  跨族六形相对读数各 28 检查（句柄号、miss 长、
  update/digest/release 后长关系）。asm os cross
  shape：指针形假句柄 17 检查。
- emit_c global vars os header note：头注六短语
  （separate/cross-family/registered divergence/
  null failure/safer/插入序注释两短语）。

首跑五红为 pin 预期误（check 程序缺 ERR_MSG 常量
四名 UnknownRegister、loud 合并形中 huge ptr panic
经 run_module 返码非抛），手工探针实测先行已证
现形，修正预期后重跑；非实现问题，lib/ 未动。

## Suite

全量 ./_build/default/test/test_sci.exe（dune build
全量先行，TMPDIR 指 worktree .tmp，日志
.tmp/suite14c.log）：1333 passed; 1 failed;
0 skipped。基线 1312/0；总数 1312 -> 1334 恰新
pin 二十二名全 ok（emit_c global_null_forks、interp
global null ok shapes、loud 九名、huge ptr panic、
asm global 三名、vars_json 三名、os 三名、header
note），唯一失败名 ssh server openssh pubkey
interop（ssh_rc=255）为登记 flaky 族（残差 #16
pty/tls/ssh/sse flaky）：同名在本段前两跑
（.tmp/suite14.log、suite14b.log）均 ok，非本段
引入。判失败看名字：无新增失败名。

## 提交

- checkpoint(unproven) 59ed9a9：test/test_sci.ml
  pin 二十二处。checkpoint(unproven) 8eef350：
  ERR_MSG 常量 + loud 逐臂拆名。checkpoint
  (unproven) 4865751：huge ptr panic 返码预期。
- 本 RESULT 收尾提交（见 git log 头）。
- bundle 更新 ~/workspace/ocaml-sci-residual14.bundle
  （prerequisite 残项13 头 085934f）。
- 未推送（父级核推）；未发 relay；未更新水位。
- 工作树干净（.tmp/ 探针目录除外，不提交；探针
  .sa/.c/.bin 与 suite 日志均在 .tmp/probe14、
  .tmp/suite14*.log）。
