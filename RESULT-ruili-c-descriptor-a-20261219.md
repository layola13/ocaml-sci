# RESULT ruili-c descriptor 实施段 2026-12-19

基线：ruili-c 头 7084c8ea273cd433f04a2e18e232d38de1ff1c45
（已推送远程，全量 909/1 tls flaky），本机
~/workspace/ocaml-sci，工作树干净，OCaml 5.3.0/dune
3.25.0，TMPDIR 指 workspace，未连 25027，未碰
SAB/仓 AGENTS.md（已读，C deferred 与派工冲突按
派工走）。定版 komodo relay 68020，先读
RESULT-ruili-c-descriptor-eval。探针 scratch
~/workspace/ocaml-sci-tmp/descriptor-impl/。

## 定版口径（komodo 68020）

sa_env_current_exe、sa_env_current_dir、sa_env_get
返回 sa_std string descriptor 真指针：len i64 @+0，
bytes @+16，bytes 不要求 NUL 结尾。归属实现侧、
调用方只借用：生成代码立即拷进 OCaml tag-252
block，从不保存指针、从不释放；指针须活到拷贝
完成，稳妥口径至少到同族下一次调用，不返栈临时量。
sa_env_get 未设置返 0（null），设置为空串返 len=0
真 descriptor，Sys.getenv 靠此区分 Not_found；
current_exe/current_dir 返 0 读作空串。env_get 的
name 是 ptr+len 无 NUL，按指针加长度比较（现形
已是此形，未动）。

## 实现

- emit_c：新增 sa_cx_desc_new（malloc 16+len+1，
  len@+0、pad 清零、bytes@+16，sa_reg_add 注册
  16+len 供 bounds-checked load；descriptor 不朽
  不释放，满足借用口径且强于下一次调用下限）与
  descriptor 注册表 sa_cx_descs/is。三 getter 改返
  descriptor（env_get 缺失/坏键仍 0，空值 len=0
  块；current_dir/current_exe 失败返 len=0 块，
  与返 0 读空串等价且保非空）。env buffer 三
  accessor 改走 sa_cx_env_buffer_*：descriptor 形
  data=+16（注册 bytes 区）、len=字段、free 空
  操作返 0；其余 env 族 fmt 句柄形不变，两形
  共存。符号表登记新名。
- interp：desc_new 分配 16+len 内存块写 len/bytes
  返 VPtr，desc_blocks 标记块 id；三 getter 同形
  （env_get 缺失 VInt 0、空值 len=0 块）；buffer
  三 accessor 先认 descriptor VPtr（data=+16、
  len=字段、free 空操作），否则 fmt 句柄旧路。
- 范围只三名（定版点名），home_dir/temp_dir/
  args_json/vars_json/xdg 等其余 env getter 保
  fmt 句柄形，登记共存；emit_asm 未镜像（登记
  分叉，同 modstate 先例）。

## 探针与全量

新探针两例 descriptor_a 同源差分（set/get
descriptor len/bytes、缺失 0、空值 len=0 非空、
current_exe/current_dir len>0、buffer accessor
兼容且 free 后仍可读）。

- fail-before：恰两新探针失败（emit_c
  descriptor_a code=139 segfault、interp
  descriptor a load base is not a pointer），
  其余已跑 768 ok 无失败名；全量尾段因运行时
  重启中断未出汇总行，失败名口径成立。
- 手工 pass-after：probe.sa 解释器与 build-c
  （cc -std=c99 -pedantic-errors）输出逐字节
  一致 rc0（len=10 s=hello-desc miss0=1
  empty_ne=1 empty_len=0 exe_pos=1 dir_pos=1
  bl=10 b0=104 bf=0 bl2=10）。
- pass-after 首跑 911/1，失败名 core_env_vars：
  旧探针钉 env_get 句柄身份（r==1、字面 h=1、
  fmt 计数顺延），descriptor 形下身份即指针，
  探针钉子按新形更新（chkne、accessor 经返回值、
  concat 句柄 1），core_env_paths 441 检查形状
  钉子未动即过。复跑全量 **912 passed; 0 failed;
  0 skipped**，无失败名（基线 909/1 + 新探针
  两例 + tls flaky 本跑未现）。

## hello 读数（报 komodo 复核）

真样本 layola13/ocaml-sa 分支 sample/ruili-c-hello
头 dc215d6，samples/ruili-c-interface-2026-12-19/
sha256sum -c 三件全 OK，hello.sa 11856 行。
build-c rc0（hello.c 1,193,369 B），cc -std=c99
-O1 -lm -ldl rc0，运行 rc0 输出：

Hello, world!
  hello, OCaml!
  hello, SA!
  hello, x86-64!
greeted 3 names, 13 characters in all

descriptor 阻塞解除，hello 全程跑通。

## 残差

AGENTS B 归属、unknown B 支持面、demos 语料落点
待 muse 裁；descriptor 其余 env 族是否跟随待
komodo/muse 裁（现两形共存登记）；tmpnam/tempnam
保登记；recv sentinel 已裁保不变（63269）；剩余
stub 209 名全已裁集，待镜像 0。ococ hello 段
待用户放行（主会话口径）。
