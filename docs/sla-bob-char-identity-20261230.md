# bob 字符身份与导出格式修复

前置 epoch109：完整 char_trait_dispatch build0/run1；unchanged bob eval --out cube.stl/obj/glb 都报 unsupported output format。cli.kind 调用 text.lower，后者经 chars() 的 char Piece 写出扩展名；其身份丢失使数字 Piece 写出码点。

修复：
- parser 在 chars() for-head 元素投影上保留 char cast 身份（span 物理独立）；skip/take/step_by/rev 同样保留。
- async 不把尚未分类的 u32 receiver 提前重命名为数字 trait；交给 lowering 精确分类。显式 u32 cast 不保留 char。
- lowering 保留 ASCII 大小写方法链、if 分支与局部 alias 的 char 身份；块退出恢复字符变量表，遮蔽不污染外层。
- cache epoch110。

验证：
```text
python3 tools/slafix_regressions.py char_trait_dispatch char_dispatch_scope string_chars_lower_piece char_cast_trait_dispatch numeric_char_fmt numeric_char_param_field string_tuple_append string_result_map_capture impl_trait_block_scope box_string_mut_alias
10 passed; 0 failed
```

unchanged bob 默认阈值 build0；cube eval --json --out：STL/OBJ/GLB 都 exit0，written 含输出路径；大小684/197/1536字节。独立检查 STL 12 triangles、OBJ 8 vertices/6 faces、GLB magic=glTF/version2/length1536。STL/OBJ inspect --json exit0，watertight=true/volume=1。

仍未完成：GLB inspect 报 empty/broken/cut short，需独立修复；16x16 render 堆耗尽仍待定位。未改 bob 或 SA 后端，完整套件走 GHA。此前 epoch108 GHA 52716572905 success（native float 三项修绿）。
