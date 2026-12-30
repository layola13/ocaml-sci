# Borrowed owner String slot（epoch125）

固定 bob `689603988d84789473f795b675bbe93106859ee0`，源码零改动。
epoch124 convert GLB→OBJ 与直接 eval GLB exit229，报告空的
`unsupported mesh format:`。read_script/eval_loaded 已收到完整路径，
iter_mut().skip(1) 小例正常；不是 CLI 参数解析或格式识别问题。

lang::loaded 的 `Some(Value::Str(s))` 中 s 是借用 Box<String>。
parser 合成 nested-pattern match 保留借用 handle slot，旧
string_operand 将该 slot 直接当 inline String pair。ptrace 核到
slot 首字是 Box allocation base、次字0，因而 missing 中路径 len0。
动态字符串→Option<&Value>→Box<String>→match→tuple Vec 最小例
旧 exit2，修后 exit42。String payload 非 Box 版本不触发。

现在 deref_pointer 返回 Box/RefCell<String> pointee 时，先从
handle slot load allocation base，再读取其 inline (ptr,len)。
owned Box 路径仍返回 Prim Ptr，不额外解引用。不改 parser、bob、
SA 后端、默认堆大小或优化开关；不按业务函数名特判。

新增 nested_match_box_string、box_string_ref_slot、
nested_match_refcell_string，覆盖动态/空字符串、重复 match、
tuple push、共享/可变引用槽及 RefCell 同布局。邻接 Box coercion、
owned/mut coercion 拒绝门、nested Rc、string tuple：默认11/11、
SLA_MOVE=0 11/11。可变与共享借用使用独立 scope，不放宽借用门。
dune build 通过。epoch125 冷编 unchanged bob exit0/fallback1；
fallback 为既有 fsin assembler fallback，非编译失败。

整程序复验：convert cube-124.glb→cube-converted-125.obj exit0，
OBJ 12面、area6、volume1；inspect/eval 同 GLB exit0、ok:true。
六模型 cube/cylinder/sphere/torus/boolean/assembly 各导出 GLB+OBJ，
六命令均 exit0/ok:true/parts 非空，12份几何校验通过；assembly
保留 base/ball。cube fast/trace16×16 spp1 均 exit0/ok:true，
PNG RGB范围分别100–215、52–207，均256非黑像素、有不同颜色。
此为有效渲染内容，不是逐像素 oracle 等价证明。

证据在 `/mnt/e/projects/bob-models-20261230/`：
`geometry-validation-125.json`、`render-validation-125.json`、
`*-125.log/glb/obj/png`。冷编日志为
`/tmp/opencode/sla-audit-20261230/bob-125-build.log`。

STEP/SVG 仍 exit235，默认 arena OOM，申请11572793/11567267字节；
单列 `step-svg-validation-125.json`。其他入口与完整 crates/tests
sweep 未闭，不宣称全部 bob 通过。完整 CI 随独立提交触发。

主线摘取仅适配本修复及 epoch 注释；不可覆盖 Vec<u8> bounded
retain+warning 契约为专家分支的 fallible reserve，c-float仍opt-in。
