# RESULT-WASM-UNIT46 — 完整度续：tui 族

Muse 派单 unit46 tui 族（DM 63189，完整度优先续）。
基线头 f1498970，普查 1942/1942，test_wasm 76/76，
宿主缺口 561 名。sa_std_tui 15 名全清，缺口 561→546。

## 46a 会话/单元格/渲染/feed 11 名（远端 a021b898，DM 63202）

supported/create/destroy/resize/size/clear/invalidate/
set_cell/write_text/render/feed 入 pure 宿主
（tools/wasm_host_pure.mjs，PURE_NAME 路由扩 tui_，
只用 tui 面的程序不解析 net 宿主、不起 bridge），
字节级镜像 interp lib/tui.ml：supported 写 u32 15、
create 1..512 列/1..256 行/最多 16 会话（满回 5）、
out 槽先清零、set_cell 越界回 3/代理区与超
U+10FFFF 回 1/cp0 归一空格/attrs &0x7F、
write_text UTF-8 解码（坏字节按字节值）、\n 回起始
列下一行、\r 回起始列、控制字符跳过、右边缘停、
written 计数含 set_cell 拒掉的 cp（镜像 interp）、
render diff（ESC[y;xH + ESC[0[;attrs][;38;2..]
[;48;2..]m + UTF-8，末尾 ESC[0m）、cap 不足回 9
且 out_len 写所需长度、diff 不提交可重试、
feed 队列帽 4096（满回 5）、len>1MiB 回 1。
examples/tui.sa 51 检查 interp/wasm 双路字节等
（873 字节输出含三帧渲染）。缺口 561→550。

## 46b enter/leave/flush/poll_event 4 名（远端 aa89bb83，DM 63209）

enter：stdin 非 tty 回 8 且不输出；tty 时
setRawMode(true) + 写 alt screen/鼠标 1000/1006/
隐藏光标/清屏序列并强制全量重绘，写失败恢复
raw 并回 6，重复 enter 幂等 0。leave：写恢复
序列 + setRawMode(false)，未 enter 幂等 0，
destroy 先 leave。flush：render 提交后整段
writeSync stdout，失败回 6（diff 已提交，镜像
interp）。poll_event：先消费 feed 队列，解析镜像
interp parse_queue（普通键/控制键 mods、CSI 方向/
Home/End/Backtab/~ 特殊键/F1-F12、SS3、Alt+键、
SGR 鼠标 press/release/wheel、utf8 残片等待）；
队列空时按 timeout_ms 读 stdin（非阻塞读 +
5ms 睡眠轮询，-1 阻塞读），超时回 kind0
（残留 ESC 序列先吐 Esc 键）、EOF kind4、
io 错回 6；事件 32 字节 8×u32。
examples/tui_event.sa 180 检查双路字节等
（stdin /dev/null 的 EOF 路与无数据管道的超时
路均等）。缺口 550→546。

## 验证

dune build -j2 rc0，test_wasm 76/76，普查复跑
1942/1942 全 pass（3m47s）无回归。契约项未动。

## 披露

- enter 的 raw 模式用 node setRawMode（termios
  细节由 node 决定），与 interp 手工 termios
  字段不逐项等；alt/mouse/光标序列字节等。
- poll_event stdin 读用 _handle.setBlocking(false)
  非阻塞轮询；timeout=0 不读 stdin（镜像 interp
  select(0) 立即超时分支）。
- 会话句柄为 pure 宿主本地计数，与 interp
  全局句柄号不同（不透明，语义等）。

剩余缺口 546 名（cookie_jar 14 / ts_node 14 /
json_object 13 / dtls 11 等）。建议下一单元续
完整度 sa_cookie_jar 14 名。
