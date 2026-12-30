# SIMD floating select branch join（epoch123）

最小 `(c-c).simd_ge(zero).select(c*splat(0.625),zero)` 中 c、
乘积与 mask bitmask=15 都正确，但结果全0。生成SA的多定义
float register 在后续发码 copy propagation 中被错误替换成
false lane：ASM合流之后加载false输入，不读取分支写入结果。
此问题同样解释原版 bob fast paint：look返回非零光色，而draw
的RGB平面全0（coverage非0）。

SLA浮点select改为两臂向显式f64 home存值、合流load后round，
保留分支语义及NaN/-0.0，不改SA后端、不关闭优化。不把SIMD
标量fallback改成真正向量执行。本轮只覆盖SIMD select，其他
多定义float合流仍需分别验证，不能据此声称全部合流已修复。

native/compat f32/f64、混合真假mask、嵌套结果、NaN payload与
负零bits三项，加each_ref/array-map邻接默认9/9、move0 9/9。
dune build 与 diff --check 通过。

unchanged bob pin689603988d84789473f795b675bbe93106859ee0冷编译
exit0/fallback1。cube16x16 spp1：fast exit0/ok:true、PNG147种
颜色RGB约100..215；trace exit0/ok:true、163种颜色RGB52..207。
sphere/boolean/assembly fast同样exit0、有效非黑PNG（174/144/
162种颜色）；不冒认逐像素oracle一致。

六种cube/cylinder/sphere/torus/boolean/assembly最新GLB+OBJ六
命令全部exit0/ok:true/parts非空，12份文件几何校验通过，assembly
仍base/ball。证据 `/mnt/e/projects/bob-models-20261230/` 下
`geometry-validation-123.json`、`render-validation-123.json`。

未闭：spec shapes signal11，convert exit229/unsupported空format，
STEP/SVG exit235默认arena OOM；未扩堆掩盖。完整crates/tests sweep
仍另账。前一笔7feac6f GHA52758635070本轮查询in_progress。
