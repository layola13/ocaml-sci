# Rc/Arc owning payload（epoch119）

`Rc/Arc::new(m)` 把 Box/RefCell 的 owning base 直接存入 payload，
但 named 参数/局部此前未标记已消费，函数退出再次释放同一块。
bob `lang::shared(m: BoxMesh)` 因此生成保存m后立即深释放m的代码。

仅这两类named owning payload在存储后标记已消费；Rc handles、
aggregate复制、普通函数by-value复制ABI与borrow边界不扩大修改。
新增Box+嵌套Vec+Rc计数+churn、RefCell计数、UseAfterMove回归，加
邻接默认7/7、SLA_MOVE=0 7/7；dune build通过。最小例旧exit1、修后42。

unchanged bob epoch119冷编译exit0/fallback1，sphere仅OBJ现在exit0、
ok:true（54ms）。此前ptrace硬件watch确认：OBJ返回时faces正确，
之后report的filled分配重用了已释放faces块；初次错误释放发生在
shared/mesh_val所保存的Box上，而不是ring_normal闭包本身。

不能宣称bob全通：sphere GLB、cube/assembly的GLB，以及fast现在
暴露Mesh_even_mesh对浮点位模式当指针读取的signal11；torus部分
路径exit160、boolean仍signal11。旧fast全黑exit0不是正确渲染证据。
SA后端、bob源码、默认堆未改；剩余真实失败继续另账定位。

前一提交54071be的GHA52739190806成功；本提交全量仍走GHA，
274 crates/1042 tests与模型实际几何有效性尚未闭合。
