# RESULT-WASM-UNIT56 — 完整度续：regex

Muse DM 63863 派单 unit56 regex 22 名
（完整度优先续）。基线头 5f2f0c1e，普查
1942/1942，test_wasm 76/76，宿主缺口 301 名。
regex 22 名全清，缺口审计 301→279。interp
自研回溯引擎整段移植 pure 宿主
（PURE_NAME 扩 sa_regex_），未用 JS RegExp。

## 56a compile/match/group/list 12 名（远端 434b8907，DM 63883）

compile/match/group_ptr/len/start/count/free/
match_free/match_all/match_list_count/at/free。
引擎镜像 interp rx_*：cflags bit0 ERE/bit1
icase/bit2 newline；BRE/ERE 双语法（\( \| \+
\? \{ \} vs 裸算子、BRE ^/$ 位置规则、BRE
裸 * literal）、类（范围/取反/[]a]/[-a]/
collating [[.a.]]）、\w\W\s\S 位图、\b\B\<\>
词界、反向引用（未置组失败）、区间 {lo,hi}
上限 255（溢出 63 位回绕照镜像）、贪婪回溯
左most-first、2M 步上限/起点。exec 改显式
回溯栈（步数计数与 interp 递归版一致，
split 点 caps 快照代 save/restore），选择栈
>1M 抛错回 0（interp 同类深递归崩溃经
dispatch try 回 0）。quirk 照镜像：POSIX 类
名首字母被跳（[[:digit:]] 编译失败、
[[:ddigit:]] 可用、[[:^digit:]] 读作
digit）、\d/\n literal 字母、叠量词
nullable body（a**/(a*)*）空转至步数上限
无匹配、a+? 无 lazy 读作 (a+)?、pattern
NUL 截断、text 含 NUL 拒、负 len 空串、
null ptr 正 len 回 0、字节语义（é 匹配
len2、. 匹配单字节）。regex 740 检查双路
ok。缺口 301→289。

## 56b replace/buffer/split 10 名（远端 c54010bf，DM 63884）

replace/replace_all/buffer_data/len/free/
split/split_count/ptr/len/free。$ 展开照
interp：$& $` $' $$、$1-$99 两位在界优先
越界退一位、再越界 literal $、$0 literal、
未置组空、repl 含 NUL 可而 text NUL 拒；
replace_all 走 collect 空匹配推进。split
保留捕获组 piece（未置 None，ptr 回 0）、
空匹配在 piece 起点只推进不切、limit 截断
丢尾（不并入末 piece）、负 limit 首 piece
即停、空文本匹配零 piece/不匹配一空 piece。
regex_replace 356 检查双路 ok。缺口
289→279，regex 族清零。

## 收官验证

dune build -j2 rc0，test_wasm 76/76。普查
复跑 1942/1942 全 pass，无回归。契约项未动。
披露：句柄 pure 本地计数（regex 家族内共
一计数，interp fs_next 全局，数值不同、跨
家族可能数值碰撞，沿既有口径）、返回 ptr
为 hostAlloc 新分配（interp intern 缓存，
内容/长度等）、步数上限类病态 pattern 宿主
慢于 interp（regex.sa 双路 0.1s vs 4.2s，
选择栈快照开销；完整度优先未优化）。
未跟踪 tools/__pycache__/、wasm_probe.txt
未提交。

## 下一单元建议

sa_std_tls 余部 9 名，或 time 族
（sa_time_get 8 + buffer 3 + cpu/format/iso/
parse/set/utc 各 1 = 17 名），缺口预计
279→270 / 262。
