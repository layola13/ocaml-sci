# Active tagged payload equality（epoch124）

原版 bob spec_text:6080 的 `bytes.get(k) == Some(&b' ')` 在
None端仍读取payload并解引用0，spec shapes signal11。最小
空字符串get(0)比较复现同一问题。旧Option/Result equality用
and/or屏蔽结果，却已提前读取未激活payload；nested Option也
只手写一层且无有效标签保护。

现在tagged_content_eq先比双方tag，仅同tag对应分支读取payload。
None无需读取；Ok/Err只读当前variant。嵌套Option/Result递归使用
同一门，避免空引用、较大inactive payload读出界。不同tag直接
false。仍不支持任意用户enum比较；native tagged二元运算保持
响亮拒绝。本修复不修改bob、SA后端、堆大小或优化开关。

borrowed字节None/Some两向比较、None/None、三层Option、
Result<&i64,Option<&i64>>、Option<Result>、native拒绝加邻接：
默认10/10、move0 10/10；dune build、diff --check通过。

unchanged bob冷编译exit0/fallback1。spec/core exit0/3368字节，
spec/all exit0/23194字节，spec/cube exit0/233字节；spec/shapes
现在exit229并响亮报no spec topic，不再崩溃。shapes不是实际
列出的主题，不把正常错误响应当成成功主题输出。

六模型最新12份GLB/OBJ均exit0/ok:true/parts非空且几何有效，
assembly保留base/ball；cube fast/trace均exit0、有非黑PNG。
证据 `/mnt/e/projects/bob-models-20261230/geometry-validation-124.json`
及`cube-fast-124.png`、`cube-trace-124.png`。

此前7feac6f GHA52758635070、ea6c5d6 GHA52760511981均确认
全绿。本笔完整CI另登记。convert、STEP/SVG OOM及其他入口/
crates/tests sweep仍未闭，不宣称全部bob通过。
