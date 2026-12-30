# Reference name scope（epoch127）

固定 unchanged bob `689603988d84789473f795b675bbe93106859ee0`。
epoch126 eval/convert 的 --from/--to 请求3513973063679664587 bytes，
exit235；无单位选项正常。read_script 返回正确完整76字节 load()
脚本，text::st 的路径和 m 均正确，不是 CLI 拼接或数组字段赋值。

ptrace 核 Word::within 的字符串参数为错误文本的前两个机器字，
不是(ptr,len)。Interp::eval_inner 的 owned Err(e) binder 本已加载
Box allocation base，但后面的 &e→&str coercion 又 load base+0，
把 buffer 当 Box home。生成SA直接证实双重load。

根因：同函数早先另一个块内 let e=&Expr 使 ref_params 按名字
留下 e 标记。块结束只恢复 active_borrows，未恢复 ref_params；
后面的 owned let/match binder 同名还继承旧借用身份。最小例
result-owned-box-str exit42，对照加已结束块的 let e=&Expr 后
exit1；借用 &Result 的对照exit42。修后三者均42。

通用修复：lower_block_into 和非keep_views的 lower_stmts_gen
恢复名称借用表；let先在旧环境求initializer，再清旧名称身份，
引用let重新登记，直接引用别名保持身份。match每arm恢复外环境，
payload binder覆盖同名身份，arm结束恢复。ref_slots仍按生成的
独立register追踪借用home，不清空有效slot，不放宽native coercion。
不改bob、SA后端、默认堆、优化开关。

新增native/compat scoped Box<i32>、借用→owned同名let、外层引用
在owned块/owned Result和borrowed Result/Ok arm后恢复、动态与空
Box<String>、native &Box<String>→&str响亮拒绝。邻接nested owner、
Rc替换、aggregate、dyn共享/遮蔽及trait拒绝：默认14/14，move0
14/14；dune build通过。epoch127 unchanged bob冷编exit0，8.70s，
fallback1仅既有fsin。

实际验收：plain/from-m/mm-to-mm eval GLB→OBJ均exit0、ok:true，
volume1、bbox±0.5；to-mm/m-to-mm均exit0、ok:true，volume10^9、
bbox±500，实际OBJ 8vertices/12faces，体积和面积对应1000倍缩放。
convert m→mm同样exit0且实际几何通过。bogus单位正确JSON error，
exit229，stdout另有process::exit：compat exit降级的既有偏差，
本笔未修，不把第一行JSON解析当完整stdout可解析。

六模型最新12份GLB/OBJ均exit0/ok:true/parts非空，几何检查通过；
assembly保留base/ball。cube STEP+SVG exit0/ok:true，SVG XML解析
通过；fast/trace16×16 spp1均exit0/ok:true，RGB100–215/52–207，
256非黑像素，仅内容有效性，不是逐像素oracle证明。
证据 `/mnt/e/projects/bob-models-20261230/` 的
unit-validation-127.json、geometry-validation-127.json、
render-validation-127.json和*-127模型。

上游4例独立小批量仍1通过/3失败：round-outline通过，复杂plate+
ball的PLY/OFF默认arena OOM（core_live约231MB），SVG pocket顶部
直线分段断言失败。完整bob验收未通过。epoch126 GHA52771758080
仍in_progress，卡在依赖安装；本笔完整CI随独立提交触发。
主线摘取保留bounded Vec<u8> retain+warning，c-float仍默认off。
