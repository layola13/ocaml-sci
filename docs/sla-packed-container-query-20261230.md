# Container scalar queries (epoch 98)

Output-use proofs allow only zero-argument len/is_empty on typed Vec/array output projections. These operations return scalars and neither retain input addresses nor expose element views. No iterator, clear, push or aggregate-store exemptions are introduced.

Local packed subset: 93/93, with native/compat/repack exact stdout 42 newline and borrowed Vec element store negatives. Unchanged bob still rejects read__mf3 at cli.rt:1513; Loaded::add iteration and owned insertion need additional constructive proofs. SA backend and bob source unchanged.
