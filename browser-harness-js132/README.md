# sa-js browser harness 里程碑重打包（js132 冻结头）

BEAR 定档，用户原话「让js106过期，改审js129/js132」。
选 **js132 冻结头 `sunny-js-clear=1fbccdde`**（理由：晚于 js129，
含 thunk/arrow/affine/chain，connect 2,158,650B），选定后不再追现头。
js106 包不下载、链接让其过期、不再提醒；不跑 js106/js81 旧包。

基线：独立副本 `src1fbcc/`（git archive 自 ocaml-sci-js-clear 的
1fbccdde，未干扰其工作树）编译，connect 产物 2,158,650B sha256
`22428a2ebd2bdfcc2952607fae28a7a5b655dd77a8f55bc805cd235d604dea7c`
与 js132-audit 账本新默认逐字一致（sha 前缀 22428a2ebd2b）。

## 浏览器单文件包

`sa-js-browser-harness.html` 9,989,244B
sha256 `031428fb19bd4004bf88c84dc55aedd66c167de37d56e0f4ffb333e75a51056f`

- 同批 24 样本，样本 JS 由 js132 冻结头 build-js 默认档重新生成
  （`samples/`，无 SA_JS_ 环境开关），gzip 内嵌（解压后样本 JS 未改）
  + expected（stock-OCaml，run_diff.SAMPLES）内嵌，样本数与
  期望字节数写在包里（pack.log 逐样本 mjs/expected 字节）。
- 判定与 node harness 相同：rc=0 且 stdout byte-exact；argv one/two，
  JS_SA_MARKER=hello42，cwd basename=js-sa-cwd，每样本全新内存 fs。
- shim 仅 process/Buffer/node:fs（内存）/node:tty/node:crypto；
  打开自动跑，逐项表 + summary，`window.__SA_BROWSER_RESULT__` 含
  passed/total/ua/results，console 同步逐项。
- 本地 node 模拟浏览器 shim（data URL 代 Blob module，其余同包代码，
  `make_sim.py` 从包内脚本派生）**24/24**，见 `sim.log`。
  真实浏览器未验，不称验过；待 BEAR 在 Chromium 跑并回报版本+逐项。
- 重打包：样本在 `samples/` 后 `python3 pack.py && python3 make_sim.py && node sim.mjs`
  （pack.py 读 ~/workspace/ococ/samples/js-sa/run_diff.py 的 SAMPLES 期望）。
- 交付走分支 `sunny-browser-harness-js132`（html+README+pack 脚本），
  不只给公开链接。
