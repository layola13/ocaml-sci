# Container scalar queries (picked 43c075d)

Output-use proofs allow only zero-argument len/is_empty on typed Vec/array output projections. These operations return scalars and neither retain input addresses nor expose element views. No iterator, clear, push or aggregate-store exemptions are introduced.

Picked into mainline epoch98; borrowed-store negative rides the mainline retain+warning route.
