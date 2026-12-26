# RESULT ruili-c 段78 块清单 probe（2026-12-26）

依据 muse relay 98005「ruili段77入账，段78块清单
probe」。基线 9696d850a56f606d2965df30c31c787f7ef94878
（段77头，开工现读复核，tracked 干净，仅既有
untracked scratch 未删未入仓），分支
ruili-c-panic-residual-design。probe 定价段，不改
生产发射行为：本段 diff 只有 probe 脚本、证据与
本 RESULT。不推送、不发 relay、不改水位/memory；
不碰 held（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、SAB）。

**结论：go（增量清单，非全量 C AST），但收益口径
是消误剪风险不是省字节。** 现文本法在 478 语料
363 例逃生版 C 上分类覆盖率已极高：97681 块中
含糊/保守保留仅 774 块（0.79%）、13537 字节
（0.042%）；pp/type 引用敏感性为 0（去掉这两类
根引用多剪 0 字节）。即清单化可回收字节上限约
1.35 万字节/3238 万（0.04%），不冒充体积收益。
清单的价值在段77两处误剪同类风险（## 粘贴宏
impl、无分号 wrapper 块合并）由结构登记消除、
以及未来新 helper 形态不再靠文本猜测。建议刀序
见下，先 shadow 登记+双跑对拍，行为切换排第三刀。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 9696d85 | 段77头 |
| probe | 3c3d0b6 | tools/blocklist78_probe.py + 证据12行 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 现文本法摸清（lib/emit_c.ml 53625-54591）

- shrink_c：先剥注释/字符串/字符字面量（保长保
  换行），再扫 #define 解析 ## 粘贴模板（参数表、
  模板段、static+花括号+非 WEAK/CORE_LINK/
  constructor 判 droppable_def）；顶层切块三形：
  预处理逻辑行（续行合并）、定义生成宏 invocation
  （无分号，括号配平单独成块，段77修）、普通块
  （花括号深度/分号/预处理行边界，terminated 标记
  区分自终止与被截断残片）。
- 定义名提取：函数定义取首个 '(' 前最后一个非
  type_words 标识符；static 声明（static 在前三
  标识符内）按顶层逗号分 declarator，函数指针
  `(*name)` 优先、其次原型名、再次数组/全局名
  （'=' 前最后非类型标识符）；宏 invocation 以
  粘贴展开名为定义名。
- 依赖：块内全部标识符（剥字面量后）即引用，
  #define 块引用=宏体标识符（去宏名），其余 pp
  块引用空；粘贴宏 invocation 合成粘贴名引用，
  参数非单标识符或参数个数不符则 fallback 引用
  全部定义名（全保留）且 invocation 不可剪。
- 可剪性：仅未达的 static 函数定义/static 声明/
  static 定义生成宏 invocation 可剪。根=main 与
  非 static/SA_WEAK/SA_CORE_LINK/constructor 函数
  定义、全部 pp/typedef/struct/union/enum/extern
  块、名提取不明块、未终止残片块，及 extra_roots
  （@export 名；无 @main 时全部定义名，库形）。
  输出是全文子序列。同名局部/字段撞 helper 名
  只多留。
- constpool_c：独立文本扫描，跳 pp 行/注释/字符
  字面量/前缀字面量，SA_CPOOL_ 碰撞整池跳过，
  仅净省为正入池；与块结构无耦合，@const 数组
  不去重（段77登记）。

## Probe 实测（可复跑）

口径：tools/blocklist78_probe.py 是 shrink_c 的
Python 复刻（剥字面量/粘贴宏/切块/分类/合成引用/
闭包同构），extra_roots 不可由 C 文本得知故取空，
以预测 shrink 字节对实际 shrink_only 对拍界定
缺口。样本：十一形（hello/std/pure/empty/
exportonly/fib/vtable/th1/ta1/detach/poolshape，
th1/ta1/detach/poolshape 新鲜 build-c 生成，
余沿段77 ab 逃生/shrink_only）+ 478 语料 363 例
逃生版 C 全量（.tmp/shrink77/corpus478-default，
scratch 口径披露；证据入仓
known-fork-registry-blocklist78-evidence-20261226.jsonl
12行 md5 959a3dcf758a2f6b859651d3b420cc89）。

- 复刻忠实度：十一形中十形预测字节与实际
  shrink_only 逐字节同（delta 0）；exportonly
  差 -26998，系 extra_roots 库形（无 @main 全
  定义名作根）文本不可见，已知缺口。语料 363 例
  360 例 delta 0，3 例 delta -21835/-18390x2
  同为 extra_roots 形。复刻可信。
- 语料总量：32383311 字节、97681 块。分类：
  func_static 42260 块/26591181B、static_decl
  18639/1884735（global 14969、array 1898、
  proto 935、fnptr 837）、macro_invocation
  66/4017、func_root 1013/171152（SA_CORE_LINK
  581、nonstatic 363 即各例 main、SA_WEAK 68、
  constructor 1）、pp_define 8215/283458、
  pp_other 21056/1796781（endif/if/include/else/
  注释块/ifndef/elif）、type_extern_root
  5658/1638450（struct 2617、extern 1962、
  typedef 1079）。
- 覆盖率：明确归类 96907/97681=99.21% 块、
  99.958% 字节。含糊/保守保留 774 块/13537B，
  只有两形：ambig_nonstatic_decl 411 块/13174B
  （9 种文本，例 `long syscall(long, ...);` 368
  例、`int clock_gettime(...)` 13 例、pthread
  自声明形等，皆非 static 原型，作根正确）、
  ambig_unterminated 363 块/363B（每例尾部
  1 字节残片）。ambig_static_noname 与
  ambig_func_noname 语料 0 例：定义名提取对
  static 声明/函数定义成功率 100%（60965 个
  可剪块+1013 个 func_root 全部有名）。
- 定义名 57079 个（61978 个有名块），同名多块
  2951 名，组合以 static_decl x3 1982（前置声明
  +定义+再声明形）、func_static+static_decl 805
  为主，macro_invocation 参与 132——清单须容
  一名多块（现 by_name 已是此形）。
- 依赖：引用标识符总计 2453245，命中定义名的
  边 305212，去重边（块,名）194315。
- 可剪判定：droppable 60965 块（62.4%）/
  28479933B（87.96%）；实际剪掉 29305 块/
  14764609B（45.60%，与段77 shrink_only 总量
  17618702 对合）；可剪但可达保留 31660 块/
  13715324B；根 36716 块/3903378B（12.05%）。
- 保守保留敏感性（上界测算）：闭包中去掉
  pp_define 引用、或去掉 type/ambig 引用，多剪
  均为 0 字节——这两类根引用在语料上不额外
  保留任何块。同名局部撞名保留量未测（需语义
  信息，登记），含糊块全回收上界 13537B。
- 粘贴宏：语料共 9 个带模板/花括号的 #define
  （th1/ta1/detach 三形各 3 个），fallback
  0 例；macro_invocation 66 块全部成功登记
  粘贴名。段77两误剪形在现文本法下已封，但
  封法是文本特判（invocation 切块+模板合成），
  新形态（如多行 invocation、嵌套粘贴、非
  static wrapper）仍会再开同类口子。

## 块清单增量定价

数据结构（与现 shrink_chunk 同构，加来源标签）：
`{ bname; bnames; bdeps; bdroppable; broot;
bstart; bstop; bkind }`，bkind =
Pp|Type|Func|Decl|Macro_inv|Const|User_func|Main|
Untagged。未登记区间自动生成 Untagged 根块
（现 ambig 语义），保证覆盖率单调不降。

发射侧登记点：emit_c_full（4628-53591）单
Buffer、局部 emit 闭包，体内 emit 调用点约 375
处，但块产生是分段式的：文件头 pp 段、declared
core 签名段、weak stub（emit_weak_stub 逐 extern）、
core 定义（emit_core 逐 sig，体内大字符串字面量
含多块）、defined 原型循环、consts 循环、defined
函数体、main wrapper。登记不需改 375 处：给 emit
加可选标签参数（默认 Untagged），在约 10 个分段
入口/循环处打标；emit_core 大字面量内部多块先整
段打 Func 标、内部切分仍走文本（子集划界，见下）。
预估刀一 diff 300-500 行（含清单类型与 shadow
收集），不改输出字节。

改动面与刀序：
1. 清单类型+分段登记+shadow 收集（行为零变化，
   输出逐字节同 pin）。风险低，回滚=删收集。
2. 双跑对拍：清单闭包 vs 文本闭包 diff 报告
   （env 门控），十一形+478 语料，期望 diff 仅
   extra_roots/含糊两类已知形；diff 非空即停。
   风险低（只读报告）。
3. shrink 切清单判定（droppable/root/deps 取
   清单，Untagged 块回落文本分类），逃生 env
   回文本法一版。风险中：登记漏标=多留（安全
   向），误标 droppable=误剪（危险向），靠刀二
   对拍封；回滚=逃生开关。
4. constpool 走清单：pp 区间与 @const 块由清单
   给出，替代文本 pp 跳过与碰撞扫描。收益小
   （段77池净省 3178B），可与刀三合并或后置。
5. 删文本切块/粘贴模板解析（soak 一版后）。
   风险中低，收益是维护面。

等价验证法：每刀十一形逃生/默认双开逐字节对
段77基线 + 478 语料 C 总量与类别对拍（同段76/77
口径）+ shrink77 pin 21 名。预估收益如实：
字节回收上限 0.04%，不作体积宣称；收益是
误剪风险面从文本特判收敛为登记纪律、新 helper
形态默认 Untagged 安全保留、need_out/registry
细粒度门控（段76登记的下一刀候选）有了结构
抓手。子集先行划界：仅 runtime 段（头/core/
stub）登记即可覆盖粘贴宏与 wrapper 两误剪形
所在面，user 函数/const 段后置，风险最低。

## 测试与门禁口径

无生产改动（diff 仅 probe 脚本+证据+本文件），
未跑 full suite、未跑 shrink pin 子集（test_sci
无过滤入口，分段定版成本与本段零行为变化不
相称，如实披露）；以十一形预测/实际 shrink
字节对拍（十形 delta 0、exportonly 已知
extra_roots 缺口）+ 语料 360/363 delta 0 为
等价证据。登记表 23/0/18 不变，probe 段沿
段77 probe 先例不记 change_log（仍 117，末条
97813）；validate（--probes
known-fork-registry-negative-probes.json）
violations 空、check-view diffs []、gate
--expect 23,0,18 --untested 0 过，registry_sha256
1affd853... 与段77同。

## 残差挂账

- extra_roots（@export/库形）文本不可见，清单
  刀一须由 emit_c_opt 显式登记，probe 缺口
  3/363 例已界定。
- 同名局部/字段撞 helper 名的保守保留量未测。
- emit_core 大字面量内部多块的细粒度登记未
  定价（先整段标，内部文本切分保留）。
- held 项与 SAB 维持登记，未动。下一刀待 muse
  裁：建议刀一+刀二合并一段（shadow+对拍，
  零行为变化），刀三另段。
