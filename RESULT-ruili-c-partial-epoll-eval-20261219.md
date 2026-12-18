# RESULT ruili-c partial C/D、narrow E、epoll sentinel 评估段 2026-12-19

## 基线与范围

- 基线：`ruili-c` 头 `8ddd51e0f9142c19ddeeb0c30f98f4e2721935be`
  （已推送远程，全量 798/0），本机 `~/workspace/ocaml-sci`，
  工作树干净，OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace，
  未连 25027，未碰 SAB/仓 AGENTS.md（已读，C deferred 与
  派工冲突按派工走）。
- 只读评估，无代码改动。登记来源：partial override 评估
  （2026-12-18）C handle 标记 / D 注册握手、narrow E ABI
  版本符号均随 runtime 约定面待裁（A+B/A+D 已落地头注释
  5111bc6）；epoll sentinel 6 为 cut2 登记待裁。探针
  `~/workspace/ocaml-sci-tmp/partial-epoll-eval/{probe.py,results.txt}`，
  模拟形改生成 C 副本（scratch），仓代码零改动。先读
  partial 评估与 runtime-override-header RESULT 全文。

## 一、partial C handle 命名空间标记（模拟实测）

fmt 一表模拟 bit62 标记（`sa_fmt_new` 返回值加标记、
`sa_fmt_valid` 查标记后掩码、三读者先 valid 后掩码索引，
生成 C 副本 7 处）：

| 形 | 读数 | 性质 |
|---|---|---|
| plain 标记版 | h=4611686018427387906（2\|bit62）dnull=0 n=2 | 自洽 |
| partial rt 返 1（无标记） | h=1 dnull=1 n=0 | 碰撞变可检（现状 n=2 错内容） |
| partial rt 返 1\|bit62 | dnull=0 n=2 | 仍静默错内容（读回 "42"） |

即 C 只防无约定 runtime；守约标记但 partial 的 runtime
同命名空间仍碰撞。且不覆盖非 handle 状态分裂（modstate
形 C 无效，评估已测）。

规模面（本机 grep）：emit_c 字符串 sa_ 名 2851 个（含
sa_cx 内部 1613），`_data` 27/`_len` 72/`_free` 92 名；
`_find/_valid/_new` 形函数名 105 个；next_handle/fs_next/
next_fmt 引用 emit_c 68 处、interp 294 处；test_sci 中
100000/1000000 字面 440 处（计数器基数钉值面）。标记
改 handle 数值本身：只 C 标记则 handle 数值双端分叉
（解释器 next_handle 基数 100000、fs_next 1000000、
fmt 基数 1 均无标记）；双端标记则解释器 294 处引用面
+ 探针钉值大面积翻钉，且程序可观察的 handle 算术/
比较/排序语义全变。

定价复核：原估 ~50–150 行 + 大面积翻钉偏乐观——全表
（fmt/fs/next_handle 等多表）分配点+读者点逐处改，
且双端一致要求解释器同步。收益仅把无约定 partial 的
错内容档降为可检档，守约 partial 与状态分裂仍在。

建议：不做 C。A+B 头注释已落地；partial 若裁为支持面，
D（下）覆盖面严格大于 C。

## 二、partial D 运行时注册握手（模拟实测）

生成 C 副本：`sa_fmt_buffer_data` 包装首调用查弱引用
`sa_rt_family_state("fmt")`，==1（partial 注册）则
stderr 诊断 exit 3；rt 构造器注册状态：

| 形 | 读数 | 性质 |
|---|---|---|
| plain（无 rt） | h=2 n=2 rc0 | 弱引用缺失不报错 |
| rt partial 无注册 | h=1 n=2 rc0 | 静默错内容，零保护 |
| rt partial 注册=1 | rc3 诊断 | 响亮 |
| rt 注册=2（整家表态） | h=1 n=2 rc0 | 放行（内容仍 rt 自家语义） |

构造器可用性：zig cc x86_64-windows-gnu 编译过
（未运行）、linux-musl 运行 st=1；真 MSVC 未测
（本机无 cl），GNU/Clang 属性形。家族分组面：emit_c
sa_ 名按 sa_X 前缀 88 组（sa_std 348、sa_http 116、
sa_fs 105、sa_json 64、sa_net 61、sa_cookie 43 等），
core 1119 名分组表需人工定界（前缀≠家族，如 sa_std
横跨多表）。

定价复核：原估 ~300–500 行成立（分组表 + 每包装首
调用核对缓存 + 构造器约定文档）。根本限制不变：
单方落地对存量/无约定 runtime 零保护（上表第二行），
强制力来自 runtime 配合约定；且注册表态可谎报
（注册=2 但实际 partial 仍静默）。

建议：仅当 muse 裁 partial/整家 runtime 为支持面且
runtime 侧约定一并裁时做 D；否则维持 A+B。C 不做
（见一）。

## 三、narrow ABI E 版本符号（模拟实测）

生成 C 副本加 `sa_runtime_abi_slot_v1` 引用（volatile
锚点防优化），rt 为 buffer_free 窄 int32 定义返 -1：

| 形 | 读数 | 性质 |
|---|---|---|
| 软版（弱引用+弱兜底）plain | r=0 rc0 | standalone 不破 |
| 软版 rt 窄定义无版本符号 | r=ffffffff eqm1=0 | 静默错，无诊断 |
| 软版 rt 窄定义+版本符号 | r=ffffffff eqm1=0 | 表态不验签名，仍错 |
| 软版 rt 槽定义+版本符号 | r=全 f eqm1=1 | 正确（靠定义本身） |
| 硬版（强引用无兜底）plain | cc 链接失败 | standalone 废 |
| 硬版 rt 槽+版本（直接对象） | 全 f eqm1=1 | 正确 |
| 硬版 rt archive 同成员 | 全 f eqm1=1 | 强引用拉入成员 |
| 硬版 rt archive 分成员 | 全 f eqm1=1 | 拉入版本成员，其强定义胜出 |
| 软版 rt archive 同/分成员 | r=0 | 弱引用不拉 archive，未覆盖 |

新读数：硬 E 顺带解 archive 不拉入（版本成员被强
引用拉入，覆盖随之生效，分成员时版本成员的强定义
胜出）；软 E 对 archive 与窄定义均零强制，与评估
判断一致。版本符号只表态、不验签名：窄定义+版本
符号仍静默错。

定价复核：~15 行成立。选项：E-软零收益不做；
E-硬以废 standalone（无 runtime 链接失败）换
archive 拉入 + 版本表态强制，属 runtime 约定面
大裁；E-中（强引用但生成侧弱兜底定义、链接期
--no-undefined 式旗标）同软版。

建议：E-软不做；E-硬随 D 一并裁（同 runtime 约定
面：裁支持面则 D+E-硬打包，standalone 退化为
需 runtime；不裁则维持 A+D 头注释签名块）。

## 四、epoll sentinel 6（双端实测）

形：create→ctl(stdout,writable,data=777)→wait，
rc 编码 st*10+count。双端：

| 形 | interp | C | 性质 |
|---|---|---|---|
| buf32 max2 | rc1（0/1） | rc1 | 一致 |
| buf16 max1 精确 | rc1 | rc1 | 一致 |
| buf16 max2（need32） | rc1（0/1 零增长） | rc60（6/0） | sentinel 分叉 |
| buf16 max2 无 ready | rc0（0/0） | rc60（6/0） | sentinel-on-cap，非 exact-need |
| buf32 max=2^40 | rc1 | rc60 | 同上 |
| buf64 max=2^27 | rc1 | rc60 | DATA_MAX/16 cap 形 |
| max0 | rc10（1/0） | rc10 | 一致 |
| bad ep 999 | rc20（2/0） | rc20 | 一致 |

码面：家族码 1（bad buf/out/max<=0）、2（bad ep）、
11（ctl add-exists）、3（mod/del missing）；C term 段
码集含 6（poll select/read error 既有同码），interp
term 码集无 6。`return 6;` 全 emit_c 206 处，6 为
通用 overshoot/错误 sentinel（recv/read cap 同码，
63269 已裁保 sentinel）。

选项定价：
- A 保 6 + 头注释/文档登记：零代码。与 recv 先例
  一致；分叉仅在 buf 注册大小 < max*16 时触发，
  程序按 max 分配 buf 的正常形不触发。
- B 改家族码 1：~1 行。6 与 1 同为错误码，程序
  分支处理面不变，仍与解释器分叉，无收益。
- C shadow 化对齐解释器：wait 结果 count 事后才知，
  须按 max*16 上界 staging（max=2^40 时 staging
  上限 1GiB cap 仍需 sentinel 兜底），且 ready
  记录写回 shadow 后程序读 buf 须 shadow 读回
  （funnel 段 exact-need 形不适用，epoll 是
  cap 形）。~40–80 行 + 大 max 仍分叉。
- D 改 2：同 B 无收益且与 bad ep 混义。

建议：A 保 6（同 recv 63269 口径，sentinel-on-cap
为已裁安全侧分叉）；C 不做（上界 staging 不闭合）。

## 全量与产物

- 全量：**798 passed; 0 failed; 0 skipped**，无失败名，
  与基线一致（无代码改动）。
- 残差：recv sentinel 待裁不变（63269）；未知指针洞
  B 暂缓、AGENTS.md deferred 未变；剩余 stub 209 名
  全已裁集。本段四项建议：C 不做、D/E-硬随 runtime
  支持面一并裁（E-软不做）、epoll 保 6；均请 muse
  裁，未擅自改语义。
