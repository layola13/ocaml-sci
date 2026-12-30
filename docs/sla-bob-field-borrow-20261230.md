# bob field borrow follow-up (epoch 91)

Unchanged bob 689603988d84789473f795b675bbe93106859ee0 frontend run exposed `cli.rt:426:23: borrowed string element lost its length`. The Vec<&String> pair-read special case was too broad: generic dereferenced String borrows represent pair-home addresses, unlike indexed Vec borrowed pairs. Restrict the special case to Index expressions; field/parameter dereferences retain the computed reference-home path.

Owner-container subset expanded with four String field-borrow execution/stdout regressions: 32 passed, 0 failed, including exact alive newline. Unchanged bob frontend now gets beyond line 426 to a new conservative packed-output rejection at `cli.rt:552:49`, `uv__decode_png(&d, color, &mut im)` where Img includes an owned String field. No broad owned-String output exemption applied: that would fail to prove absence of packed aliases. This remains the next safety/compatibility blocker, before default outlining and full bob execution.

Observed frontend-only run: 4.92 seconds, peak RSS 177436 KiB, exit1 at packed gate. Not a full build/memory acceptance result. bob tree remains clean. Full bob rebuild >1GiB avoided.
