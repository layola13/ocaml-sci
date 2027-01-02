# pc-thin

bevy 架构 + rt→sla→sa→js/wasm + HTML，跑通 PlayCanvas 所有
examples（322 例 / 25 类），按官网原组织方式
`examples/src/examples/<类>/<例>/main.rt`，薄接口/薄映射。

## 链

main.rt → tools/rt2sla.py → main.sla → sa build-sla --dump-sa
→ main.sa → sa build-js --lib → logic.mjs

一条命令：`./build-rt.sh examples/src/examples/misc/hello-world`

## sa 基座（钉死）

- sart 分支头 `8ef0e09`（tag sart-next11-20270102）
- kit-sart-js 分支头 `0466e2a`（rebase 于 8ef0e09；含
  build-js --lib、类型映射、static mut、sa_set_host）
- 构建：克隆 layola13/ocaml-sci 切 kit-sart-js，
  `cd sart/canonical && python3 build_kit.py cold`
  （build_kit.py 本机适配，未入仓；rattle 路径须换本机）
- 用法：`SA=/path/to/sa ./build-rt.sh <example-dir>`
  默认 `~/workspace/sart-trial/sart/canonical/bin/sa-cold`

## 边界

- vendor/playcanvas-stable.min.js 与 assets/ 不入仓，
  本地放 vendor/ 与 assets 软链（playcanvas/engine
  examples/assets）后静态服务即可预览。
- logic.mjs / main.sa 构建产物不入仓，build-rt.sh 再生。
- rt2sla.py 子集转译器，超集响亮拒绝；与科莫多 rt2sa
  对照定版前不扩超集。
