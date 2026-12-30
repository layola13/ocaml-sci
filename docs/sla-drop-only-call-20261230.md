# Compat 纯丢弃调用（epoch117）

bob `math::let_go<T: Drop>(x)` 仅执行 `let _ = x`。原生成代码先
深拷贝 Stage 参数，丢弃语句又深拷贝一次，最后绘制完成后仍 OOM。

本次只识别 compat、无 receiver、非 extern/proto、void 返回、无
caps/fails、单参数且函数体只有 `let _ = 参数` 的调用（含 Let_const）。
参数必须按值，实参只接受完整 owned local 或可静态确认的 fresh value。
直接深释放实参并标记 local 已消费；普通函数、借用及部分移动的
local 仍保留既有 ABI。没有修改 bob、SA 后端、默认堆或 native &mut 门。

验证：新增 Rc 计数、UseAfterMove、普通/借用复制边界、循环大缓冲
压力四项，加邻接共默认7/7、SLA_MOVE=0 7/7；dune build 通过。
最新 epoch117 unchanged bob 冷编译 exit0/fallback1，fast16x16 exit0，
ok:true。PNG CRC/尺寸/解压通过，但像素全黑，内容验收仍未通过。

多模型 epoch117：cube/cylinder GLB+OBJ exit0；assembly 加 --scene 后
包含 base 与 ball，exit0。sphere/torus 导出后 signal11、boolean
导出前 signal11，不能以已有文件计作通过；几何数据还需单独检查。
trace、STEP/SVG、全部入口与274 crates/1042 tests仍未闭合。

epoch116 GHA 52734973630 实际1851 passed/2 failed：旧 r9j 用例仍
要求大请求截断后 Ok，以及已移除的32MiB警告，需独立更新测试。
本提交不宣称全量测试或 bob 全通。
