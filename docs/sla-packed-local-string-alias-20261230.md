# Scoped String output aliases (epoch 96)

A local borrow of a proven String output projection is allowed only after recursively checking every remaining statement and block tail using that alias as the output parameter (depth limit retained). Whole alias assignment/return or unknown use rejects. Original output uses continue being checked independently. This supports appending via a checked helper, not arbitrary borrowed-output escape.

Packed native/compat/repack regression 84/84: local String output alias passed to concatenation helper emits exact '*' newline; direct assignment through the same alias remains rejected. bob remains blocked at read__mf3 cli.rt:1513; macro Piece::put_to and aggregate Loaded::add paths still need proof work. Previous three commits full CI green. No bob/backend edits.
