# DESIGN ruili-c 段136 hook 命名契约（2026-12-29）

依据 muse relay 104478：「段135入账。立即自选
清单下一项开段136真实现带测试,推后报小节名
与号;流式默认切换仍等裁定不自切。」接口待裁
清单（RESULT 段135 末尾）剩余 6 项第一项 =
hook 命名 sa_reg_init__<stem>。基线 0762bf2，
suite2673/0/0 分段，478 mismatch0 有效
match348/timeout7，hello md5
c522e7de0392ba0f47aab8e55550d8fc，
uncovered218，change_log174。

## probe 现读

hook 名拼接点两处（lib/emit_c.ml staged 内）：
定义重命名处与 dispatcher hook_of_stem 处，
均为 `"sa_reg_init__" ^ stream131_sanitize_stem
stem` 内联，无单一真相源、无契约注释；
bin/main.ml、lib/compile.ml 不涉。stem =
chunk 文件名去 .sa 后缀（段133 入口保证非空、
无 shard 名撞）。sanitize 逐字节映射：
[A-Za-z0-9_] 原样，其余每字节 -> '_'（非
ASCII 多字节逐字节折叠，如 café -> caf__）。
定义：chunk runtime 面 sa_reg_init 定义片
（need_registry 时才有）首个 sa_reg_init 子串
替换为 hook 名，外部链接落本 chunk .c；
声明+调用：carrier 文件 dispatcher 前
`void <hook>(void);` 逐 hook 一行、dispatcher
体内 `  <hook>();` 逐 hook 一行；manifest
"hooks" = dispatcher 调用序同表。每 chunk
至多一个 hook（定义片至多一份）；无 registry
需求的 chunk 无 hook，dispatcher 不调。
inits 可按 stem 或精确 hook 名指定序。

## probe 实测（段135头二进制，131=1，29 形）

合法须保留：runtime+main const 形 hook
sa_reg_init__runtime/__main 定义各落本文件、
声明+调用各一份在 carrier、manifest hooks
同序，cc 链接运行 rc0 stdout ok；a-b/a.b/
a+b c/反斜杠 stem 分别折 a_b/a_b/a_b_c/a_b
定义声明调用一致 cc rc0；大小写精确
Main+main 双 hook sa_reg_init__Main/__main
并存 cc rc0，ABC 原样；关键字 stem int/static
hook sa_reg_init__int/__static 合法 cc rc0；
stem=sa_reg_init 时 hook
sa_reg_init__sa_reg_init 与 dispatcher
sa_reg_init 不撞 cc rc0；200 字符 stem hook
原样长名；'-' stem hook sa_reg_init___；
café hook sa_reg_init__caf__ cc rc0；
a__b 与 a-b hook a__b/a_b 相异并存 cc rc0；
9lives hook sa_reg_init__9lives 本身合法
（前缀保标识符形）；inits 按 stem 与按精确
hook 名均 match 且定序；用户 @export
sa_reg_init__main 产物名 sa_sa_reg_init__main
（用户函数 sa_ 前缀）与 hook 不撞 cc rc0；
无 const 两 chunk hooks=[] dispatcher 空调用
一份；单 chunk const 形回退段130 无 hook
重命名（dispatcher 项/回退项原样）。
撞名响亮（现状已闭合）：a-b+a_b、a.b+a-b、
'-'+'_'、café+caf__ 双 const 形均 rc1
Emit_error「hook name collision <hook>」且
out_dir 未建（段133 staging 原子性）；孪生
仅一侧 const 形合法、hook 只定义调用一次
（两侧互换皆然，cc rc0）；空 stem .sa 段133
入口响亮。
缺陷（本段闭合）：一、无单一真相源，两拼接
点靠字面一致，契约未 pin；二、撞名错误只报
hook 名不报相撞两 stem，定位靠猜。
登记不改（属后续清单项/邻面）：inits 写
sanitized 形 a_b（stem a-b）既非 stem 又非
hook 名，inits_match=false 静默回退 chunk 序
（inits/segments 匹配规则项）；引号 stem
a"b hook 正常但 manifest JSON 损坏（manifest
字段项）；数字首 stem 9lives 的 shard 头
guard 9LIVES_TU_H0000_H 非法预处理标识符、
cc 编译失败——段128 shard guard 命名邻面，
非 hook 名之过，登记待裁不顺手改；用户
@extern 冒名 sa_reg_init__<stem> 属 sa_
保留命名空间，与冒名 sa_reg_init 同类，
登记不改。

## 契约设计（真实现）

单一真相源 lib/emit_c.ml：
stream131_hook_prefix = "sa_reg_init__" +
stream131_hook_name_of_stem stem = prefix ^
stream131_sanitize_stem stem + 契约注释
（stem 来源与非空保证/sanitize 逐字节映射表
与多对一折叠/大小写精确/前缀保 C 标识符形
数字首关键字 stem 皆合法/与 dispatcher
sa_reg_init 永不撞/定义声明调用 manifest
四处同名每 hook 至多一次/无 registry chunk
无 hook/孪生仅一侧 hook 合法双侧响亮/
inits 按 stem 或精确 hook 名、sanitized 形
不匹配登记匹配项/单 chunk 无 hook 回退
后续项）。两拼接点改调用该函数，合法产物
逐字节不变。
缺陷二闭合：hooks 表携 (hook, stem)，撞名
Emit_error 指名 hook 与相撞两 stem
「hook name collision <hook> (chunks '<a>'
and '<b>')」；仅错误文本变化，产物零变化。
不切流式默认（仍 shadow/env 门控）；held
（resweep99、residual11/21/24/25、
inventory166/169）与 SAB、47 类型差不碰；
不合并 ruili-c。

## pin / 验证计划

新增 stream136 pin：hook_name_contract
（函数值表+合法形定义声明调用 manifest
一致计数）；hook_collision_loud（四组撞名
响亮指名两 stem 且 out 未建、孪生单侧合法）；
hook_case_and_shape（大小写双 hook、关键字/
数字首/双下划线/长 stem 形）；hook_inits_names
（stem 定序、精确 hook 名定序、sanitized 形
不匹配回退 pin 现状）；hook_single_and_default
（单 chunk 无 hook、无 const hooks 空、默认
emit 无 hook 名）。单跑 pin 先绿；probe 29 形
复测产物 md5 与改前比对（仅撞名错误文本
预期变化，manifest vm_hwm 除外）；suite 分段
+478 mismatch 复核；hello 默认 md5 同段135
c522e7de0392ba0f47aab8e55550d8fc。
