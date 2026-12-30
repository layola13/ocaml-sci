# Vec 末尾返回深释放修复（epoch113）

## 缺陷

函数末尾的 Vec 表达式一直 deep-copy 到 out home，却从退出清理中
豁免该末尾 binding，导致源缓冲及嵌套资源泄漏。显式 return 与末尾
表达式路径不一致。最小 Rc 探针在旧编译器 exit1；仿 bob 的 room /
one / Sheet / Rows 连续40次1Mi元素分配在 epoch112 exit235。

## 修复

- 末尾 Vec 返回复用显式 return 的 consuming copy/move，fresh/local
  home 转移；SLA_MOVE=0 深拷贝后释放源。
- 识别返回所消费的本帧 Vec home 不再依赖可选 move 开关。
- 禁用 moves 时，push 的聚合/嵌套 Vec staging home 在第二次拷贝后
  深释放，不遗留一份临时所有权。
- cache epoch113。仅 SLA frontend；未改原 bob 或 SA 后端，未扩堆。

## 证据

- `dune build -j 1 bin/main.exe test/test_sla.exe` exit0。
- 三个新增回归＋邻接七例：10 passed / 0 failed。
- SLA_MOVE=0 三个新增回归＋邻接四例：7 passed / 0 failed。
- 三个独立大缓冲探针从 exit235 修为 exit42。
- unchanged bob 默认阈值 build0，但最小 fast render 仍 exit235。
  诊断副本现在首次19个 shadow maps 全部完成；之后 map 从0又开始，
  第二批在 map3 耗尽。旧版在首次 map3 已耗尽。继续检查串行 crew
  调用中 next/out 捕获是否被错误复制，不能宣称 render 已通过。
- STEP/SVG 仍 exit235，trace8x8仍 exit160（尾返回修复的前次bob构建）。
- 全量GHA随提交触发，结果待核；不替代274/1042执行证据 sweep。
