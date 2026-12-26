# RESULT ruili-c 段77 shrink 默认开 + 常量池去重（2026-12-26）

依据 muse relay 97813「ruili shrink默认开，=0逃生，
常量池去重继续」。基线
99de1899a6fa1f3d36b492e9460a3737785cc4c7（段76头，
开工现读复核，tracked 干净，仅既有 untracked
scratch 未删未入仓），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
原 worker 四提交后超时未收口，本 RESULT 为续跑
收尾：逃生对拍、suite 分段定版、478 扫、二进制
A/B、登记、门禁均在 HEAD 代码上实测（main.exe
构建时点与 emit_c.ml 内容核对一致，dune digest
无重链）。不推送、不发 relay、不改水位/memory
（完工后 watch 核推回读汇报 muse）；不碰 held
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、SAB）；不派活给别人。

**结论：段77实施闭合，段内静默错值 0，闸过。**
shrink 与常量池均默认开，两逃生独立、两逃生
同开十一形逐字节回段76默认关基线（语料逃生
C 总量 32383311 与段76默认总量逐字节口径同）；
默认开语料 C 总量 17615524（-45.60% 对逃生，
363 例无一变大），常量池实测净省 3178 字节
（34 例改善、0 例变差）；478 默认开扫定版
match345/mismatch0/timeout10 静默0 未解释0；
pin 21 名净增，suite 2311/0/0 分段定版；登记
23/0/18 不变、change_log117。二进制收益小而
真实（shrink 使 hello -96、detach -272 字节，
常量池二进制增量 0，cc 本就合并字面量）；
-45.60% 是生成 C 体积不是二进制，不冒充。
冷编噪声内中性，RSS 噪声内无差。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 99de189 | 段76头 |
| 刀一 | 23704e2 | shrink 默认开+=0 逃生，修 ## 粘贴宏 impl 误剪与无分号 wrapper 块合并误剪，pin 10 名 |
| probe | 9bf680a | 常量池重复占比小（宏池净省估 3178/17623449=0.018%），判定正收益才入池 |
| 刀二 | 8331df4 | 常量池宏池去重默认开+=0 逃生，pin pool 10 名 |
| 修 | 351e2a9 | static 定义生成宏 wrapper 块可剪（detach 56177->17270），pin +1 名 |
| 登记+语料 | 67bd956 | change_log117、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_c.ml：emit_c 默认 =
  emit_c_opt ~shrink:(SA_EMIT_C_SHRINK<>"0")
  ~constpool:(SA_EMIT_C_CONSTPOOL<>"0")；
  显式 emit_c_opt 选择忽略 env。shrink_c 增
  ## 粘贴宏模板解析（粘贴名展开作引用，impl
  不误剪）、无分号 wrapper 块不与下一块合并、
  static 定义生成宏 invocation 块以粘贴名为
  定义名参与闭包（未用 wrapper+impl 同剪）。
  新增 constpool_c：字符串字面量按原文精确
  重复计，仅净省为正者入池，#define
  SA_CPOOL_n "..." 一次定义、用处换名（展开
  后仍是同一字面量，地址合并/类型/拼接/
  sizeof 语义不变）；预处理行、注释、字面量
  前缀不替换；SA_CPOOL_ 已存在于文本则整池
  跳过。不改语义、不动守卫面。
- bin/main.ml：build-c --shrink[=0|1]/
  --no-shrink、--constpool[=0|1]/
  --no-constpool，最后显式 flag 胜，否则
  env =0 逃生；usage 同步。
- test/test_sci.ml：shrink77 pin 21 名
  （默认开等价/字节降/env0 逃生/env1/
  显式忽略 env/运行对拍/pure/粘贴宏 impl
  保留/wrapper 块保留/未用 wrapper 剪，
  pool fgets 字节降/运行对拍/关池等价/
  env0 逃生/双逃生回全量/hello 无操作/
  显式忽略 env/预处理注释安全/碰撞跳过/
  无收益跳过）。

## 读数

- 逃生对拍（十一形 hello/fib/vtable/pure/
  std/empty/exportonly/th1/ta1/detach/
  poolshape，build-c 实测）：双逃生
  --shrink=0 --constpool=0 与 env 双 =0
  逐形 md5 同；hello 58323 md5 1c66a424、
  std 68127、pure 7062、empty 6741、
  exportonly 58278、fib 59669、vtable
  75070，与段76默认关字节逐形同（hello/
  detach md5 与段77实施前逃生文件逐字节
  同）。独立性：SA_EMIT_C_SHRINK=0 单开
  = pool_only 逐形 md5 同，
  SA_EMIT_C_CONSTPOOL=0 单开 =
  shrink_only 逐形 md5 同。
- 生成C字节（逃生/shrink_only/pool_only/
  默认双开）：hello 58323/35049/58323/
  35049、std 68127/42281/68127/42281、
  pure 7062/3449/7062/3449、th1 126596/
  81347/126456/81347、ta1 122182/79627/
  122030/79597、detach 97857/17270/
  97717/17270、poolshape 60664/41819/
  60597/41774。常量池在 shrink 之上净省
  ta1 30、poolshape 45，th1/detach 池化
  字面量已被 shrink 剪掉故增量 0。
- 二进制体积（cc -std=c11 -O2，逃生/
  shrink_only/pool_only/双开，单独与组合
  分开不相加）：hello 21608/21512/21608/
  21512、fib 22120/22024/22120/22024、
  vtable 26896/26800/26896/26800、std
  26984/26896/26984/26896、pure/empty
  15776 全同、exportonly .o 1368/1176/
  1368/1176、th1 40408/40360/40408/
  40360、ta1 48576/48528/48576/48528、
  detach 16504/16232/16504/16232、
  poolshape 26656/26432/26656/26432。
  shrink 二进制降 48-272 字节（cc 本就
  DCE 未用 static，残差是未用全局/表项
  等）；常量池二进制增量全形 0。双开
  运行 exit/stdout 与逃生逐形同。
- 冷编（cc -O2 -std=c11 -c，5 跑中位，
  逃生/shrink_only/双开）：std 279.9/
  281.3/289.1ms、th1 533.1/507.8/516.8、
  detach 48.0/39.1/40.3、hello 175.6/
  305.2/248.5（hello 各跑 162-593ms 负载
  抖动大，中位不可信）。噪声内中性偏小
  降，不冒充收益。RSS（ru_maxrss，含
  python wrapper 约 11MB 基线）：hello
  逃生 11288KB/双开 11620KB、th1 11572/
  11532、detach 11532/11756，噪声内无差，
  帧大小未单独测。
- suite：**分段定版** 2311/0/0，非 full
  一次定版，如实披露。口径同段76（A=main
  首段33调用、B=31、尾=3，67调用恰覆盖
  一次，stdin </dev/null；A 计数门控四段
  1-450/451-900/901-1350/1351-末，门控
  补丁未入仓，test_sci.ml 已还原 tracked
  干净）：450/0/0+450/0/0+450/0/0+522/0/0
  =A 1872/0/0（日志631/631/631/703行
  md5 9d453a81/1ffaca1d/234c347d/
  254dc34d，A1-A3 与段76逐字节同，A4 含
  shrink77 pin 21名全 ok）；B 426/0/0
  （428行 md5 c6cf2b7d，与段76同）；尾
  13/0/0（15行 md5 e8e34230，与段76
  同）。合计 2311/0/0，基线2290+净增21
  逐名合。口径披露：A1-A3 沿用原 worker
  HEAD 后分段日志（时间戳在 351e2a9
  之后、md5 与段76同），A4/B/尾由续跑
  复跑定版，md5 与原日志逐字节同。full
  未跑（单次10分钟上限内分段定版）。
- 登记表：entries/candidates/tombstones
  23/0/18 不变（无守卫面变更，不退役），
  change_log 116->117（末条
  shrink77-shrink-default-constpool，
  97813，type 改，entry_id -），layers
  A24/B12/C5 不变，registry_sha256
  1affd853920ac0cee269078c93263e7140176
  eaf51f66de20b0cfe4f6ce02476。validate
  （--probes negative-probes）violations
  []、check-view diffs []、gate --expect
  23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行73/104/138，
  锚同步 change_log117/末条97813，
  segment 1/2/3 证据文件已还原未入仓）。
- 478 全扫（默认双开，corpus.json 475 +
  examples 3，interp run 对 build-c+cc，
  单例5s；内存紧张用 3 并发，段76为 4，
  如实披露）：首扫 106.0s match343/
  mismatch0/emit_reject115/match_stub5/
  stub_surface3/timeout12 静默0，与段76
  shrink 扫逐例类别差仅 2 例
  （29755ec96b、e1c00fe092，均 match->
  timeout）；两例串行复跑各 3 次 interp/
  C 均 rc0 stdout 同，系负载抖动，定版
  match345/mismatch0/timeout10 静默0
  未解释0。语料 C 总量（363例有 C）：
  逃生 32383311（与段76默认总量同）、
  shrink_only 17618702（段76 shrink
  17623955，wrapper 修再省 5253）、
  pool_only 32378749、默认双开
  17615524（对逃生 -45.60%，363 例全
  变小、无一变大无一相等）。常量池实测
  净省：shrink 之上 3178 字节（34 例
  改善、0 例变差；与 probe 估算 3178
  恰同，实测口径），单独 pool_only 净
  省 4562（62 例改善）。证据
  known-fork-registry-corpus478-shrink77-
  evidence-20261226.jsonl.gz 入仓（478行
  首扫原始类别，gz 28416字节 md5
  6364a8a9edc476007e909ce770c5ffaf，解压
  md5 2b0a1c8a4f431c554ca8d03afd30395f）；
  probe 证据 known-fork-registry-shrink77-
  evidence-20261226.jsonl 7行。原始 sweep
  与 A/B 在 .tmp/shrink77/（scratch 保留
  未清）。

## 未验/残差/下一刀明列

- 常量池残差（probe 已列，登记不碰）：
  预处理行内字面量不池化（宏体引用）；
  用户 @const 字节数组不去重（两 const
  地址身份与 registry 按基址查尺寸语义
  存疑）；数字字面量重复超额语料 62628
  字节但 C 源码层无池化形态。池化收益
  上限万分之二量级，本段为 muse 明令
  实施，不冒充体积收益。
- shrink 边界未验：同名局部变量撞 helper
  名只多留（保守，未构造 pin）；非 GNU
  编译器 SA_CORE_LINK=static 形根集同
  （弱面按名保留，未实测 MSVC）；帧大小
  未测。下一刀候选（段76登记）：
  need_out/registry 细粒度门控（hello
  双开后仍 35049，stage->registry->
  shadow 链整块保留是剩余大头），待 muse
  裁。
- suite full 未跑（分段定版如上披露）。
  held 项与 abort/bcrypt/rsa/ed25519/
  ecdsa sign-verify 规格面维持登记，未动。
