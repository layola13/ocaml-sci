(* SA compiler version, single source of truth.

   [version] is the user-visible SA version (upgrade/downgrade
   axis).  [cache_epoch] must bump whenever SA semantics, emit
   output, or the def-cache stored format change in a way that
   makes previously cached sections/manifests unsafe to reuse,
   even if [version] has not moved yet.  The incremental cache
   database retains [cache_tag] (global + per-unit meta) and
   folds it into every envtag, so a version change rekeys and
   forces a full rebuild instead of serving stale sections as
   a false green. *)

let version = "0.1.0"

let cache_epoch = 1

let cache_tag = Printf.sprintf "sa=%s+epoch%d" version cache_epoch
