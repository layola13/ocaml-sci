(* Single source of truth for the compiler version and the
   cache epoch (AL, 2026-12-24).

   [version] below is the ONLY definition of the compiler
   version in the tree: the [sa] driver banner, the backend
   (SA) cache key, the SLA defcache envtag and every other
   reference derive from it.  Do not hard-code the version
   string anywhere else; grep for the literal must find it
   only here.  (dune-project carries no package version for
   the same reason.)

   The version is a built-in constant, never read from the
   environment: a user who upgrades or downgrades SLA must
   not be served cache entries minted by another version,
   and an env override would let a stale cache masquerade
   as current.  Negative tests inject a different version
   through the [_of] / [_with] parameterised helpers, not
   through the environment.

   [cache_epoch] is the cache-invalidation generation: bump
   it whenever cache semantics or emitted output change in
   a way that must orphan every existing cache entry even
   though [version] did not move (or vice versa).  Version
   or epoch mismatch rekeys / falls back to whole; a stale
   entry is never reused. *)

let version = "0.1.0"

let cache_epoch = 17 (* BG unsafe transparency (2026-12-26): the
   JS/wasm/C subset backends now emit [unsafe { ... }] inner
   blocks transparently instead of rejecting them, so emitted
   output changed and older entries must not false-hit; epoch 16
   was the unsafe boundary (raw-pointer dereference / raw memory
   access / C-string scan / pointer arithmetic require an
   [unsafe] block), epoch 15 the BEAR sync merge
   (bear-ocaml-asm 43233c55) *)

let version_string = "ocaml-sci " ^ version

let cache_tag_of ~version ~epoch =
  version ^ "+epoch" ^ string_of_int epoch

let cache_tag = cache_tag_of ~version ~epoch:cache_epoch

(* Plaintext label segments for cache-key / envtag preimages
   (BEAR shape): [sla_version=<v>] on the SLA side,
   [sa_version=<v>] on the backend side, each followed by
   its epoch label, placed after the build fingerprint and
   before the switch list so the preimage stays auditable
   before digesting. *)
let sla_version_label_of v = "sla_version=" ^ v

let sla_epoch_label_of e = "sla_epoch=" ^ string_of_int e

let sa_version_label_of v = "sa_version=" ^ v

let sa_epoch_label_of e = "sa_epoch=" ^ string_of_int e

let sla_version_label = sla_version_label_of version

let sla_epoch_label = sla_epoch_label_of cache_epoch

let sa_version_label = sa_version_label_of version

let sa_epoch_label = sa_epoch_label_of cache_epoch

(* Plaintext stamp persisted in cache file headers so a
   human (or a loader) can see which version+epoch minted
   an entry without recomputing the envtag digest. *)
let sla_cache_stamp_of ~version ~epoch =
  "sla=" ^ cache_tag_of ~version ~epoch

let sla_cache_stamp =
  sla_cache_stamp_of ~version ~epoch:cache_epoch
