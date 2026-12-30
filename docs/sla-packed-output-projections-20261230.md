# Packed aggregate-output projection proof (epoch 92)

Do not exempt Img/owned String wholesale. Instead recursively inspect a borrowed output's uses: direct access to fields/elements whose types cannot carry addresses is safe; calls receiving the whole output require the same check on the corresponding callee parameter, with depth limit 8 and unknown/prototype rejection. Alias creation, whole-object stores, String/view-field mutation, unknown syntax and recursive limit remain conservative errors. Closure bodies and loop conditions are visited. No bob names are whitelisted, no input-buffer lifetime extended.

Native/compat/repack tests of Image containing String + Vec<i32>, with scalar pixel updates delegated through a mutable method, now run exit42. All retained packed negatives still reject: packed subset 51 passed, 0 failed.

Unchanged bob frontend now passes both uv__decode_png and cli__decode_hdr at cli.rt:552 and advances to cli.rt:1472:23, read__gltf_text packed return rejection. Frontend-only run 6.66s, RSS 177776 KiB; not full-bob or memory acceptance. Remaining generic packed return proof, outlining and execution still open. SA/backend and bob untouched.
