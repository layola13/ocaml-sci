# Vec-owned readonly packed backing (epoch 93)

The glTF text reader genuinely returns input views. Its input is an immutable borrowed Vec<u8> parameter. Pack those exact-width, single-input calls into spare bytes of the existing Vec allocation, starting after capacity*8 word-slot bytes. Vec allocation/grow/reserve/copy paths reserve bytes/8+8 extra bytes, preserving the 32-byte home and root/drop ABI. Empty Vec alloc8 already supplies the empty terminator. No separate allocation is leaked or freed after the call. Primitive slots and raw byte observation are unchanged.

Restricted to exact u8 immutable parameter homes, no aliases/shadows, no mutable callee parameter, no unknown prototype, one input. Width repacks, locals, mutable inputs and output-bearing calls retain call-scoped copies and the existing packed escape gate. Returned aggregate origins propagate through borrowed Vec parameters; returning a view of a local Vec rejects. Readonly repeated calls still have the conservative existing invalidation rule. No native mutable-return unfreeze, bob/source/backend edits or name whitelist.

Small local results: packed 63/63, views 59/59, owner-container 32/32. Added native/compat retained/direct-content/forwarded/aggregate backing and local-return/mutable negative regressions. Unchanged bob frontend now passes cli.rt:1472 read__gltf_text and blocks next at cli.rt:1512 read__ply aggregate output; frontend-only RSS178372 KiB, 5.17 seconds. Not a complete bob acceptance result.

Previous c5afe22 full CI succeeded: https://github.com/layola13/ocaml-sci/actions/runs/52685811850 . Full-suite verification of this repair belongs to GitHub Actions.
