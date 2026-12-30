# Constructive String output operations (epoch 95)

Permit only known String-field len/is_empty/clear operations and concatenation assignment, where generated lowering creates independent copied bytes. Inspect nested unsafe blocks (String push lowering), concatenation pieces and other output uses. Direct String assignments still reject conservatively; no broad String ownership exemption. Scalar projection, borrowed-field and aggregate output gates unchanged.

Packed subset 78/78. Native/compat/repack exact stdout '*' newline verifies String output concatenation. Direct String assignment and boxed borrowed-field stores remain negative gates. This is a separately validated repair, not closure of the 3MF gate: unchanged bob still blocks at cli.rt:1513 read__mf3, with Model::tag writing got.unit through more complex macro-generated code and Loaded::add storing owned aggregate contents requiring additional constructive proofs.
