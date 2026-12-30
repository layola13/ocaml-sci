# Packed to_vec / into_bytes 大快照（epoch118）

`lower_to_vec` 先把 packed 来源变成8-byte slots 快照，再同步复制到
owned Vec。快照以前动态 stack_alloc；1.36MB 字符串因此需要10.88MB
栈，原版最小例 signal11，ptrace 确认停在 stack 清零 rep stos。

仅该同步 materialisation 使用 heap scratch，walk 完成后立即释放；
其余迭代器的既有快照/生命周期不扩大修改。元素复制、独立来源、
输出 Vec 所有权不变；无 SA 后端或默认堆改动。

新增1.2MB bytes四轮（检查长度与首尾值）与数字/字符串快照独立性，
加邻接默认5/5、SLA_MOVE=0 5/5；原1.36MB带后续借用读取最小例
修后exit42。dune build通过。最新unchanged bob epoch118冷编译
exit0/fallback1、fast16x16 exit0。sphere/torus/boolean仍signal11，
本修复不是该崩溃的解决方案。

独立诊断：sphere无导出exit0、仅GLB exit0、仅OBJ后signal11。
OBJ返回时Mesh faces内容仍正确，随后report分配已占用的faces块，
指针被清零/写成消息文本，ring_normal闭包读坏指针崩溃。仍需定位
前序错误释放/allocator状态，不改bob、不以关闭优化掩盖。

前一提交0ebee24的GHA 52737275130全部成功：test_sla1853/1853、
native149/149、moves-disabled84/84。与本提交验证、bob全部入口及
274 crates/1042 tests验收分开记账。
