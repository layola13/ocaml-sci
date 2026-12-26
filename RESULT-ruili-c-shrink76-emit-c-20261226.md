# RESULT ruili-c 段76 emit_c shrink（2026-12-26）

依据 muse relay 97687「ruili段75入账，段76 emit_c
shrink开工」+ 用户主会话 2026-12-26 19:15 令
（moonbit 学习结论落地：emit_c 产物级 shrink
probe 先测导出根闭包未达占比，三边读数生成C
字节/suite/冷编，opt-in 默认关，再常量池去重；
OCOC 暂停，全力 SA compile to C）。基线
8ddada703d2ec9fd11e871e15a63bcf3e4328f18
（段75头，开工现读复核，tracked 干净，仅既有
untracked scratch 未删未入仓），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
参考笔记 NOTES-ruili-c-backend-20261226.md 与
NOTES-ruili-moonbit-size-mem-20261226.md
（只读）。不推送、不发 relay、不改水位/memory
（完工后 watch 核推回读汇报 muse）；不碰 held
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、SAB）；不派活给别人。

**结论：段76实施闭合，段内静默错值 0，闸过。**
probe 未达占比 30-54%（hello 39.61%、std
37.68%、pure 51.16%、vtable 29.96%）判定可剪；
opt-in shrink 默认关，默认路径生成 C 字节
等价（pin + 七形 cmp 逐字节同）；opt-in 开
hello 58323->35049、std 68127->42281、pure
7062->3449、478 语料 C 总量 -45.58% 且两扫
类别逐项同；pin 10 名净增 10，suite 2290/0/0
分段定版；登记 23/0/18 不变、change_log116；
478 match345/mismatch0/timeout10 静默0
未解释0。冷编噪声内中性偏小降，不冒充收益；
二进制基本同（cc 本就 DCE static 未用），
本刀收益是生成 C 字节与下游解析/审阅面。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 8ddada7 | 段75头 |
| probe | ff61eff | PROBE+证据7行：未达占比30-54%，冷编中性，判定 opt-in 实施 |
| 实施+pin | 964ae07 | emit_c_opt shrink 闭包+build-c --shrink+pin10名 |
| 登记+语料 | 8734240 | change_log116、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_c.ml：emit_c 更名 emit_c_full，
  emit_c = emit_c_full（默认路径不跑 shrink，
  字节等价）；新增 shrink_c 产物级闭包 +
  emit_c_opt ~shrink。生成 C 按顶层块切分
  （预处理行/函数定义/全局/原型/typedef/
  struct/enum/extern），引用=块内标识符
  （注释/字符串/字符字面量剥离后）。根=main
  + SA_WEAK/SA_CORE_LINK/非 static 定义
  （弱覆盖面链接可见）+ constructor 函数 +
  预处理/typedef/struct/enum/extern 块
  （#define 体标识符作根引用）+ @export
  定义名（无 @main 时全部定义名，library 形
  保守）。只剪未达 static 函数定义/全局/原型，
  输出是全文子序列。名提取不明/切分残片
  （预处理行截断的声明）一律作根保留；
  标识符同名误引只多留不多剪。不改语义、
  不动守卫面。
- bin/main.ml：build-c 新增 --shrink flag
  （opt-in，默认关），usage 同步。
- test/test_sci.ml：shrink76 pin 10 名
  （default_off_byte_eq/hello_bytes_down/
  hello_run_eq/pure_bytes_down_run/
  std_bytes_down_run/empty_run/
  exportonly_keeps_export/weak_core_root_kept/
  constructor_kept/vtable_fnptr_kept），
  含 cc 编译运行对拍 5 形。

## 读数（三边）

- 生成C字节：hello 58323->35049（-39.9%）、
  fib 59669->36395、vtable 75070->52404、
  std 68127->42281（-37.9%）、pure
  7062->3449（-51.2%）、empty 6741->3128、
  exportonly 58278->34936。实施版比 probe
  原型每形多剪 175 字节（未用
  sa_raw_memset/memmove 函数指针全局，
  probe 靠 void 误引保留，实施版名提取
  正确）。默认关七形与基线 cmp 逐字节同。
  剪后 cc -O2 -std=c11 编译运行 exit/stdout
  与未剪同（hello maybe-uninitialized 警告
  未剪同有，既有）。
- suite：**分段定版** 2290/0/0，非 full
  一次定版，如实披露。口径同段75（A=main
  首段33调用、B=31、尾=3，67调用恰覆盖
  一次，stdin </dev/null；A 临时计数门控
  四段 1-450/451-900/901-1350/1351-末，
  门控补丁未入仓，test_sci.ml 已还原 tracked
  干净）：450/0/0+450/0/0+450/0/0+501/0/0
  =A 1851/0/0（日志631/631/631/682行 md5
  9d453a81/1ffaca1d/234c347d/e08969b2，
  A1-A3 与 oi1 逐字节同，A4 含 shrink76
  pin 10名全 ok）；B 426/0/0（428行 md5
  c6cf2b7d，与 oi1 同）；尾 13/0/0（15行
  md5 e8e34230，与 oi1 同）。合计 2290/0/0，
  基线2280+净增10逐名合。抖动如实披露：
  A2 首跑 449/1（emit_c core_http_client
  code=1 out=[err]，oi1 同名抖动），复跑
  450/0 定版。full 未跑（单次10分钟上限内
  分段定版，不冒充 full）。
- 冷编（同机 cc -O2 -std=c11 -c，7跑中位）：
  hello 170.5->160.8ms、std 274.6->273.7、
  pure 19.6->19.6。噪声内中性偏小降；
  shrink 本身是 emit_c 后处理 O(n) 扫描，
  build-c 侧未单独计量（478 两扫 elapsed
  95.2s 默认 vs 106.9s shrink 含 cc/运行
  抖动，不作冷编收益宣称）。
- 登记表：entries/candidates/tombstones
  23/0/18 不变（无守卫面变更，不退役），
  change_log 115->116（末条
  shrink76-emit-c-shrink，97687，type 改，
  entry_id -），layers A24/B12/C5 不变，
  registry_sha256 38b69304290fb7f861cb677
  1db196b63272f1bb5a44947b5399a3c3533832eb2。
  validate（--probes negative-probes）
  violations []、check-view diffs []、gate
  --expect 23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行73/104/138，锚
  同步 change_log116/末条97687，segment
  1/2/3 证据文件已还原未入仓）。
- 478 全扫**已跑两扫**：同 oi1 口径
  corpus.json 475 + examples 3，interp run
  对 build-c+cc，单例5s、4并发。默认扫
  95.2s match345/mismatch0/emit_reject115/
  match_stub5/stub_surface3/timeout10 静默0，
  与 oi1 定版类别逐例同（cat_diff 空、
  timeout 哈希同集，consumer 判定沿用：
  mismatch 未解释0、timeout 登记等价10/
  未解释0）。shrink 扫（build-c --shrink）
  106.9s 类别计数与逐例类别与默认扫逐项同，
  静默0。语料 C 总量（363例有 C）默认
  32383311 -> shrink 17623955 字节
  （-45.58%），无一例变大、无一例相等。
  证据 known-fork-registry-corpus478-
  shrink76-evidence-20261226.jsonl.gz 入仓
  （478行，gz 30062字节 md5
  9e8d6a385f56af9bc7160d0786ab0610，解压
  md5 82c34908ca37b7d4c83d064674fa0f10）；
  probe 证据 known-fork-registry-shrink76-
  evidence-20261226.jsonl 7行 md5
  15ceddb5c9c4518cf2a90f34b54e81be。
  原始 sweep 在 .tmp/shrink76/（scratch
  保留未清）。

## 未验/残差/下一刀明列

- 下一刀（用户令序）：常量池去重（生成 C
  字符串字面量/错误文本/名字表重复字节
  probe 先行）。再后：need_out/registry
  细粒度门控（hello 剪后仍 35KB，
  stage->registry->shadow 链整块保留是
  剩余大头）；shrink 默认开与否待 muse
  裁（本段只交 opt-in）。
- shrink 边界未验：宏展开引用 helper 的
  形（现生成 C 宏不引用 helper，#define
  根引用已保守覆盖）；同名局部变量撞
  helper 名只多留（保守，未构造 pin）；
  非 GNU 编译器 SA_CORE_LINK=static 形
  根集同（弱面按名保留，未实测 MSVC）。
- suite full 未跑（分段定版如上披露）。
  held 项与 abort/bcrypt/rsa/ed25519/
  ecdsa sign-verify 规格面维持登记，未动。
