# Boxed scalar output projections (epoch 94)

Extend the constructive output-use proof to dereferenced Box/Rc/RefCell/reference payload projections, without exempting pointer-carrying fields. Method arguments containing the output are recursively checked at their actual parameter position; when receiver type is unknown, every same-name method candidate must pass. For_keys iteration expressions and bodies are visited. Unknown syntax, aliases, whole outputs, borrowed fields and recursion limits still reject.

Packed subset 72/72, including native/compat/repack scalar boxed writes and method output arguments; boxed Str-store negatives reject. Unchanged bob now passes read__ply at cli.rt:1512 and blocks at read__mf3 line1513. SA backend and bob untouched. Not complete bob execution evidence.
