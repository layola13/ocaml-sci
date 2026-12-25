(* Definition-level SA incremental cache (2026-12-23, user order:
   refine the incremental cache from module/chunk level to
   definition level, storage via ugly duckling's duck-db).

   Unit boundary, stated plainly: in this unit a cached [section]
   is the SA source block of one top-level definition, not a
   per-definition ASM/object section.  What is real here:
   definition splitting, per-definition hash, the reference graph
   (call / inline / const_ref edges), reverse-closure
   invalidation, and section reuse fetched from duck-db (only the
   invalidated closure is re-stored).  Assembly concatenates
   reused + rebuilt sections in source order and is byte-identical
   to the input source (sections partition the source exactly, and
   a reused section is only taken when its stored hash equals the
   current definition hash).  Per-definition ASM section emit --
   where reuse would skip emit work -- is the next unit; this unit
   does not claim that saving.

   Inline-edge approximation: SA text has no explicit inline
   marker at this layer, so any [@name] mention that is not a
   [call @name] (address-of, tail reference, table entry, ...) is
   recorded as an [Inline] edge.  That is a conservative
   over-approximation: the invalidation closure contains every
   call/inline/const_ref edge we can see, plus possible extras
   from comments or string literals mentioning a name.  Extra
   edges only widen the rebuild set, never shrink it.

   Storage is replaceable behind [STORE]: [Duck_store] is the
   production backend (vendored duck-db phase41, see
   lib/duck_db.ml header); [File_store] (Marshal file) exists to
   prove the interface is not duck-shaped. *)

type kind = Const | Extern | Func | Other | Preamble

type def = {
  name : string;
  kind : kind;
  hash : string; (* Digest hex of the section bytes *)
  (* section as a slice of the unit source: copying every
     section of every changed unit (the whole source, again)
     was split slope; materialize only on demand *)
  dsrc : string;
  doff : int;
  dlen : int;
  mutable section_cache : string option;
}

let section_of d =
  match d.section_cache with
  | Some s -> s
  | None ->
      let s = String.sub d.dsrc d.doff d.dlen in
      d.section_cache <- Some s;
      s

type edge_kind = Call | Inline | Const_ref

type edge = { src : string; dst : string; ekind : edge_kind }

let kind_name = function
  | Const -> "const" | Extern -> "extern" | Func -> "func"
  | Other -> "other" | Preamble -> "preamble"

let edge_kind_name = function
  | Call -> "call" | Inline -> "inline" | Const_ref -> "const_ref"

let hash_of section = Digest.to_hex (Digest.string section)

(* Substring search without allocating a substring per position.
   The naive [String.sub source i m = pat] scan cost ~40ms per
   pattern per MB of SA (measured 2026-12-24: two patterns over
   a 2.1MB unit = 0.082s, and the batch path scanned twice,
   ~0.16s of a 0.26s changed-unit wall -- the dominant slope
   term at k=50).  Anchor on the first byte via the C memchr
   behind [String.index_from_opt], verify in place. *)
let contains_substring source pat =
  let n = String.length source and m = String.length pat in
  if m = 0 then true
  else if m > n then false
  else
    let rec verify i j =
      j >= m || (source.[i + j] = pat.[j] && verify i (j + 1))
    in
    let rec go i =
      match String.index_from_opt source i pat.[0] with
      | None -> false
      | Some i ->
          if i + m > n then false
          else if verify i 1 then true
          else go (i + 1)
    in
    go 0

(* ---------- definition splitting ---------- *)

let is_ident c =
  (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z')
  || (c >= '0' && c <= '9') || c = '_'

(* If [line] (without trailing newline) starts a top-level
   definition, return (name, kind).  Top-level forms in SA text:
   [@const NAME = ...], [@extern name(...)], [@name(...) -> ...:]
   functions, and any other [@word ...] directive ([@import],
   macros, ...) kept as its own [Other] definition so the
   partition stays exact. *)
let def_start line =
  let n = String.length line in
  if n < 2 || line.[0] <> '@' then None
  else begin
    let j = ref 1 in
    while !j < n && is_ident line.[!j] do incr j done;
    if !j = 1 then None
    else
      let word = String.sub line 1 (!j - 1) in
      let skip_ws k =
        let k = ref k in
        while !k < n && (line.[!k] = ' ' || line.[!k] = '\t') do incr k done;
        !k
      in
      let ident_at k =
        let e = ref k in
        while !e < n && is_ident line.[!e] do incr e done;
        if !e = k then None else Some (String.sub line k (!e - k), !e)
      in
      match word with
      | "const" ->
          (match ident_at (skip_ws !j) with
           | Some (name, _) -> Some (name, Const)
           | None -> Some ("@const", Other))
      | "extern" ->
          (match ident_at (skip_ws !j) with
           | Some (name, _) -> Some (name, Extern)
           | None -> Some ("@extern", Other))
      | "export" | "test" | "ffi_wrapper" | "gpu" ->
          (* expert review 2026-12-24: these carry a real function
             name/body; classifying them Other hid the body from
             func_order/fingerprint, so editing an @export body
             reused the stale section.  Skeleton eligibility
             still excludes them (whole-module parse path). *)
          (match ident_at (skip_ws !j) with
           | Some (name, _) -> Some (name, Func)
           | None -> Some ("@" ^ word, Other))
      | _ ->
          let k = skip_ws !j in
          if k < n && line.[k] = '(' then Some (word, Func)
          else Some ("@" ^ word, Other)
  end

(* Split [source] into definitions whose sections partition the
   source byte-for-byte (concatenation = source).  Text before the
   first definition is a [Preamble] pseudo-definition; comments
   and blank lines between definitions belong to the preceding
   section.  Duplicate names (legal for directives, an error the
   referee reports for const/func) are disambiguated with a [#n]
   suffix so no section is ever lost. *)
let split_definitions source =
  let n = String.length source in
  let starts = ref [] in
  (* scan for '@' at a line start via memchr: a unit has
     ~50x fewer '@' than lines, and the previous per-line
     OCaml loop was the split slope *)
  let i = ref 0 in
  let searching = ref true in
  while !searching do
    match String.index_from_opt source !i '@' with
    | None -> searching := false
    | Some at ->
        if at = 0 || source.[at - 1] = '\n' then begin
          let line_end =
            match String.index_from_opt source at '\n' with
            | Some e -> e
            | None -> n
          in
          let line = String.sub source at (line_end - at) in
          (match def_start line with
           | Some (name, kind) ->
               starts := (at, name, kind) :: !starts
           | None -> ());
          i := line_end + 1;
          if !i > n then searching := false
        end else
          i := at + 1
  done;
  let starts = List.rev !starts in
  let bounds =
    match starts with
    | [] -> if n = 0 then [] else [ (0, "__preamble__", Preamble) ]
    | (0, _, _) :: _ -> starts
    | _ -> (0, "__preamble__", Preamble) :: starts
  in
  let seen : (string, int) Hashtbl.t = Hashtbl.create 256 in
  let rec build = function
    | [] -> []
    | [ (off, name, kind) ] -> [ (off, n, name, kind) ]
    | (off, name, kind) :: ((next, _, _) :: _ as rest) ->
        (off, next, name, kind) :: build rest
  in
  List.map
    (fun (off, upto, name, kind) ->
       let count = try Hashtbl.find seen name with Not_found -> 0 in
       Hashtbl.replace seen name (count + 1);
       let name =
         if count = 0 then name
         else Printf.sprintf "%s#%d" name (count + 1)
       in
       { name; kind;
         hash =
           Digest.to_hex
             (Digest.substring source off (upto - off));
         dsrc = source; doff = off; dlen = upto - off;
         section_cache = None })
    (build bounds)

(* ---------- reference graph ---------- *)

(* Edges out of each definition.  Token scan over the section:
   [call @name] -> Call; other [@name] -> Inline (approximation,
   see header); [&CONST] or a bare token naming a @const ->
   Const_ref.  Only edges to known definition names are kept.
   Self-edges are kept: they cannot widen a closure, but the
   recursive-caller fact (inline depth-2/budget) needs them. *)
let extract_edges_gen defs only =
  let wanted d =
    match only with
    | None -> true
    | Some set -> Hashtbl.mem set d.name
  in
  let funcs : (string, unit) Hashtbl.t = Hashtbl.create 256 in
  let consts : (string, unit) Hashtbl.t = Hashtbl.create 256 in
  List.iter
    (fun d ->
       match d.kind with
       | Func | Extern -> Hashtbl.replace funcs d.name ()
       | Const -> Hashtbl.replace consts d.name ()
       | Other | Preamble -> ())
    defs;
  let edges_of d =
    let s = section_of d in
    let n = String.length s in
    let found : (string * edge_kind, unit) Hashtbl.t = Hashtbl.create 16 in
    let add dst ekind =
      Hashtbl.replace found (dst, ekind) ()
    in
    let prev_word = ref "" in
    let i = ref 0 in
    while !i < n do
      let c = s.[!i] in
      if is_ident c then begin
        let j = ref !i in
        while !j < n && is_ident s.[!j] do incr j done;
        let tok = String.sub s !i (!j - !i) in
        let before = if !i = 0 then ' ' else s.[!i - 1] in
        if before = '@' && Hashtbl.mem funcs tok then
          add tok (if !prev_word = "call" then Call else Inline)
        else if !prev_word = "call" && Hashtbl.mem funcs tok then
          (* hand-written SA may call without @: still an edge *)
          add tok Call
        else if Hashtbl.mem consts tok then add tok Const_ref;
        prev_word := tok;
        i := !j
      end
      else begin
        (* keep prev_word across whitespace and the @/& sigil so
           [call @name] still classifies as Call *)
        if c <> ' ' && c <> '\t' && c <> '\r' && c <> '@' && c <> '&'
        then prev_word := "";
        incr i
      end
    done;
    Hashtbl.fold (fun (dst, ekind) () acc -> { src = d.name; dst; ekind } :: acc)
      found []
  in
  List.concat_map edges_of (List.filter wanted defs)

let extract_edges defs = extract_edges_gen defs None

(* ---------- replaceable storage ---------- *)

(* Per-definition ASM section (unit 2): the exact byte slice of
   object-mode emit for one function, plus the text literals and
   panic stubs that function introduced into the module suffix. *)
type asm_entry = {
  a_key : string;
  (* content address: digest of envtag + name + own definition
     hash + transitive dependency fingerprints.  A section is
     reusable across units (std hot package) exactly when this
     key matches, because inline/pure-callee emit facts are
     functions of the transitive dependency closure. *)
  a_name : string;
  a_hash : string; (* hash of the SA definition section *)
  a_section : string;
  a_texts : (string * string) list; (* literal, label *)
  a_panics : int list;
  a_impure : bool;
  a_fragment : string;
  (* "FRAG2\n" ^ Marshal of (2, Obj_encode.fragment): encoded form
     of [a_section] for splice direct-.o (merge fragments, skip
     writing the whole .s and running as).  "" = not encoded
     (older store / encoder reject); obj path re-encodes from
     [a_section] once and backfills. *)
  (* pin-clobber seed of this definition (call_indirect / native /
     call to a non-candidate), computed on the parsed module when
     the section was stored.  Lets a later skeleton emit recompute
     the pure-callee set without parsing reused bodies.  Duck
     encoding: sentinel -1 in the panics cell. *)
}

(* exact est_cost by definition content hash, shared across
   units in one process: a definition parsed verbatim in one
   unit carries its exact allocation context into every other
   unit that reuses it stripped *)
let est_by_hash : (string, int) Hashtbl.t = Hashtbl.create 1024

module type STORE = sig
  type t
  val name : string
  val open_store : string -> t
  (* (name, hash) for every stored definition *)
  val hashes : t -> (string * string) list
  (* sections for the requested names that are present *)
  val fetch : t -> string list -> (string * string) list
  (* direct reverse dependents of the given names, per stored edges *)
  val reverse_dependents : t -> string list -> string list
  (* upsert [defs] and replace their outgoing [edges];
     drop [deleted] definitions and their edges *)
  val store : t -> defs:def list -> edges:edge list -> deleted:string list -> unit
  val fetch_asm : t -> string list -> asm_entry list (* by a_key *)
  (* by a_key, fragment+metadata only: [a_section] may be ""
     so the obj path never fetches whole ASM section text *)
  val fetch_asm_obj : t -> string list -> asm_entry list
  val store_asm : t -> asm_entry list -> deleted:string list -> unit
  val get_meta : t -> string -> string option
  val set_meta : t -> (string * string) list -> unit
  val close : t -> unit
  (* called in a forked batch worker before any store use:
     drop inherited file descriptors whose offsets fork shares *)
  val after_fork : t -> unit
end

(* SA version retained in the cache database (user order
   2026-12-24): global meta [sa_version] for inspection plus a
   per-unit stamp.  The per-unit stamp is the safety gate --
   manifest/layout/hot facts are not envtag-keyed, so a unit
   whose stamp is missing (pre-version database) or differs
   (SA upgrade/downgrade) must ignore them and rebuild full;
   a global stamp alone would be overwritten by the first
   rebuilt unit and falsely bless the rest. *)
let sa_version_meta_key = "sa_version"
let sa_version_unit_key unit_id = "sa_version:" ^ unit_id

let ensure_dir dir =
  try Unix.mkdir dir 0o755
  with Unix.Unix_error (Unix.EEXIST, _, _) -> ()

(* ---- expert P1: project single-writer lock, atomic publish,
   corruption quarantine (2026-12-24) ----
   One lock per cache directory covers load -> build ->
   publish: a second def-cache process on the same project
   waits instead of interleaving store writes / .o patches.
   Reentrant within a process (CLI wraps the whole command
   incl. the final .o write; library entries re-enter).
   Forked batch workers inherit the held lock and never
   re-acquire: the parent holds it for the whole batch. *)
let held_locks : (string, Unix.file_descr * int ref) Hashtbl.t =
  Hashtbl.create 4

(* flock(2), not lockf/fcntl: SLA and SA layers share one
   .defcache.lock and the two kinds do not exclude each other
   on Linux (expert review 2026-12-24).  Blocking try loop. *)
external flock_try : Unix.file_descr -> int
  = "sa_defcache_flock_try"

let with_project_lock dir f =
  ensure_dir dir;
  match Hashtbl.find_opt held_locks dir with
  | Some (_, depth) ->
      incr depth;
      Fun.protect ~finally:(fun () -> decr depth) f
  | None ->
      let path = Filename.concat dir ".defcache.lock" in
      let fd =
        Unix.openfile path
          [ Unix.O_CREAT; Unix.O_RDWR; Unix.O_CLOEXEC ] 0o644
      in
      (try
         let rec wait () =
           match flock_try fd with
           | 0 -> ()
           | -4 -> wait ()
           | -11 | -13 ->
               ignore (Unix.select [] [] [] 0.05);
               wait ()
           | e ->
               failwith
                 (Printf.sprintf "def-cache: flock errno %d" (-e))
         in
         wait ()
       with e -> Unix.close fd; raise e);
      Hashtbl.replace held_locks dir (fd, ref 1);
      Fun.protect
        ~finally:(fun () ->
          Hashtbl.remove held_locks dir;
          Unix.close fd)
        f

(* Publish [bytes] at [path] via a unique temp file in the
   same directory + fsync + atomic rename: concurrent readers
   see the complete old or complete new object, never a
   half-written one, and no fixed .tmp name collides. *)
let atomic_write_counter = ref 0
let create_unique_temp path =
  let dir = Filename.dirname path in
  let rec attempt n =
    incr atomic_write_counter;
    let tmp =
      Printf.sprintf "%s/.%s.tmp-%d-%d" dir
        (Filename.basename path) (Unix.getpid ())
        !atomic_write_counter
    in
    match
      try
        Some
          (Unix.openfile tmp
             [ Unix.O_CREAT; Unix.O_EXCL; Unix.O_RDWR ] 0o644)
      with Unix.Unix_error (Unix.EEXIST, _, _) -> None
    with
    | None when n < 100 -> attempt (n + 1)
    | None -> failwith ("def-cache: cannot create temp for " ^ path)
    | Some fd -> (tmp, fd)
  in
  attempt 0

let atomic_write_file path bytes =
  let (tmp, fd) = create_unique_temp path in
  (try
     let rec wr pos =
       if pos < String.length bytes then
         wr
           (pos
            + Unix.write_substring fd bytes pos
                (String.length bytes - pos))
     in
     wr 0;
     Unix.fsync fd;
     Unix.close fd;
     Unix.rename tmp path
   with e ->
     (try Unix.close fd with _ -> ());
     (try Sys.remove tmp with _ -> ());
     raise e)

external copy_file_range_c : Unix.file_descr -> Unix.file_descr
  -> int64 -> int64 = "sa_copy_file_range_c"

(* Publish a patched .o without reading/rewriting the whole
   previous object through OCaml (the k=100 slope: ~112MB of
   .o per 100 units, job-write was half the CPU): clone the
   previous .o into a unique temp with copy_file_range
   (reflink on btrfs/xfs, kernel copy elsewhere; chunked
   read/write fallback when the syscall is unavailable or
   cross-device), apply only the patch ranges/deltas in the
   temp, fsync, atomic rename.  Same reader guarantee as
   atomic_write_file: complete old or complete new, never
   half-patched, and the published .o is never edited in
   place.  An empty patch leaves the live .o untouched. *)
external syncfs_c : Unix.file_descr -> int = "sa_syncfs_c"

(* One syncfs for a set of output directories: the batch
   durability point.  Best effort (a filesystem without
   syncfs still has atomic renames). *)
let sync_output_dirs dirs =
  List.iter
    (fun dir ->
       try
         let fd = Unix.openfile dir [ Unix.O_RDONLY ] 0 in
         ignore (syncfs_c fd);
         Unix.close fd
       with _ -> ())
    dirs

let atomic_patch_file ?(sync = true) path ranges deltas =
  if ranges = [] && deltas = [] then ()
  else begin
    let prev = Unix.openfile path [ Unix.O_RDONLY ] 0 in
    let size = (Unix.fstat prev).Unix.st_size in
    let (tmp, fd) = create_unique_temp path in
    (try
       let cloned =
         let rec loop done_ =
           if done_ >= size then true
           else
             let n =
               copy_file_range_c prev fd
                 (Int64.of_int (size - done_))
             in
             if n <= 0L then false
             else loop (done_ + Int64.to_int n)
         in
         size = 0 || loop 0
       in
       if not cloned then begin
         (* partial clone: restart as a plain chunked copy *)
         Unix.ftruncate fd 0;
         ignore (Unix.lseek prev 0 Unix.SEEK_SET);
         ignore (Unix.lseek fd 0 Unix.SEEK_SET);
         let buf = Bytes.create 262144 in
         let rec copy left =
           if left > 0 then
             let n = Unix.read prev buf 0 (min left 262144) in
             if n = 0 then failwith "def-cache: short prev .o";
             let rec wr pos =
               if pos < n then
                 wr (pos + Unix.write fd buf pos (n - pos))
             in
             wr 0;
             copy (left - n)
         in
         copy size
       end;
       let write_at off bytes =
         if off < 0 || off + String.length bytes > size then
           failwith "def-cache: patch range out of bounds";
         ignore (Unix.lseek fd off Unix.SEEK_SET);
         let rec wr pos =
           if pos < String.length bytes then
             wr
               (pos
                + Unix.write_substring fd bytes pos
                    (String.length bytes - pos))
         in
         wr 0
       in
       List.iter (fun (off, bytes) -> write_at off bytes) ranges;
       List.iter
         (fun (off, delta) ->
            if off < 0 || off + 8 > size then
              failwith "def-cache: patch delta out of bounds";
            ignore (Unix.lseek fd off Unix.SEEK_SET);
            let buf = Bytes.create 8 in
            let rec rd pos =
              if pos < 8 then
                let n = Unix.read fd buf pos (8 - pos) in
                if n = 0 then
                  failwith "def-cache: short patch delta";
                rd (pos + n)
            in
            rd 0;
            let v =
              Int64.add (Bytes.get_int64_le buf 0) delta
            in
            Bytes.set_int64_le buf 0 v;
            write_at off (Bytes.unsafe_to_string buf))
         deltas;
       (* [sync=false] is the batch path: the parent syncfses
          the output directories once before publishing
          batch_state, so durability is per-batch, not per-.o
          (100 fsyncs were ~0.65s of the k=100 wall).  The
          rename is atomic either way, and batch_state --
          the record that lets a later batch skip a unit --
          is only saved after that syncfs. *)
       if sync then Unix.fsync fd;
       Unix.close fd;
       Unix.close prev;
       Unix.rename tmp path
     with e ->
       (try Unix.close fd with _ -> ());
       (try Unix.close prev with _ -> ());
       (try Sys.remove tmp with _ -> ());
       raise e)
  end

(* Cache corruption is a cold rebuild, never a fatal build
   error and never silently trusted: quarantine the bad
   cache files (kept for diagnosis, not deleted), say so on
   stderr, and let the caller retry once with an empty store
   (full emit).  Only cache-owned files are touched; source
   and .o outputs are not.  batch_state goes too, so stat
   records cannot skip the repopulating rebuild. *)
let quarantine_cache dir why =
  let stamp =
    Printf.sprintf ".corrupt-%d-%d" (Unix.getpid ())
      (int_of_float (Unix.gettimeofday ()))
  in
  List.iter
    (fun name ->
       let path = Filename.concat dir name in
       if Sys.file_exists path then
         try Unix.rename path (path ^ stamp) with _ -> ())
    [ "defcache.duck"; "defcache.marshal"; "batch_state.tsv" ];
  Printf.eprintf
    "[def-cache] cache corruption (%s): quarantined cache in %s, degrading to no-cache full rebuild\n%!"
    why dir

let is_cache_corruption = function
  | Failure msg ->
      let has sub =
        let n = String.length msg and m = String.length sub in
        let rec go i =
          i + m <= n && (String.sub msg i m = sub || go (i + 1))
        in
        go 0
      in
      has "duck-db:" || has "checksum" || has "corrupt"
      || has "input_value" || has "Marshal"
  | End_of_file -> true
  | _ -> false

let hex_digits = "0123456789abcdef"

let hex_encode s =
  let n = String.length s in
  let b = Bytes.create (n * 2) in
  for i = 0 to n - 1 do
    let c = Char.code s.[i] in
    Bytes.set b (2 * i) hex_digits.[c lsr 4];
    Bytes.set b (2 * i + 1) hex_digits.[c land 15]
  done;
  Bytes.unsafe_to_string b

let hex_decode s =
  let n = String.length s / 2 in
  let b = Bytes.create n in
  let nib c =
    if c >= '0' && c <= '9' then Char.code c - Char.code '0'
    else if c >= 'a' && c <= 'f' then Char.code c - Char.code 'a' + 10
    else if c >= 'A' && c <= 'F' then Char.code c - Char.code 'A' + 10
    else invalid_arg "hex_decode"
  in
  for i = 0 to n - 1 do
    Bytes.set b i
      (Char.chr ((nib s.[2 * i] lsl 4) lor nib s.[2 * i + 1]))
  done;
  Bytes.unsafe_to_string b

(* Marshal payloads in duck Text cells ride raw (cells are
   length-prefixed binary-safe, as fragments already rely on);
   hex doubled every meta/texts journal byte, and journal bytes
   are what trip duck auto-compaction (8MiB) into a whole-file
   snapshot rewrite at batch close.  Legacy hex cells decode. *)
let marshal_cell x = "RAW1\n" ^ Marshal.to_string x []

let unmarshal_cell s =
  if String.length s > 5 && String.sub s 0 5 = "RAW1\n" then
    Marshal.from_string (String.sub s 5 (String.length s - 5)) 0
  else Marshal.from_string (hex_decode s) 0


(* B0 same-key/different-payload conflict detector (expert
   review 2026-12-24): a content-addressed key must determine
   its payload bytes; a second payload under one key is proof
   the key misses an emit-context fact (the 81/100 byte-identity
   gap), never a legitimate overwrite.  Mode from
   SA_DEFCACHE_CONFLICT: strict = hard error (test/gate mode,
   also checks the persisted store, not just in-process
   caches), log = stderr + counter (default; cache/intra-batch
   checks only, ~zero cost), off = disabled. *)
let conflict_count = ref 0
let conflict_mode () =
  match Sys.getenv_opt "SA_DEFCACHE_CONFLICT" with
  | Some "strict" -> `Strict
  | Some "off" -> `Off
  | _ -> `Log

let entry_payload_digest a =
  Digest.to_hex
    (Digest.string
       (a.a_name ^ "\n" ^ a.a_hash ^ "\n" ^ a.a_section ^ "\n"
        ^ String.concat "\n"
            (List.map (fun (l, t) -> l ^ "=" ^ t) a.a_texts)
        ^ "\n"
        ^ String.concat "," (List.map string_of_int a.a_panics)
        ^ "\n" ^ (if a.a_impure then "1" else "0") ^ "\n"
        ^ a.a_fragment))

(* Compare only fields both sides carry: fragment-only entries
   have a_section/a_hash = "", section-only have a_fragment = "". *)
let entries_conflict old_e new_e =
  let field o n = o <> "" && n <> "" && o <> n in
  (* Section-text-only difference with identical encoded
     fragments is generated-label numbering (unit-global
     counters the key deliberately normalizes): the .o
     payload is byte-identical, verified all100 100/100.
     Without fragments the section IS the payload and a
     difference still conflicts. *)
  (field old_e.a_section new_e.a_section
   && not
        (old_e.a_fragment <> "" && new_e.a_fragment <> ""
         && old_e.a_fragment = new_e.a_fragment))
  || field old_e.a_fragment new_e.a_fragment
  || (old_e.a_texts <> [] && new_e.a_texts <> []
      && old_e.a_texts <> new_e.a_texts)
  || old_e.a_panics <> new_e.a_panics
  || old_e.a_impure <> new_e.a_impure

let report_conflict old_e new_e =
  incr conflict_count;
  let msg =
    Printf.sprintf
      "def-cache CONFLICT key=%s name=%s fields=%s old=%s new=%s (same key, different payload: key misses an emit-context fact)"
      new_e.a_key new_e.a_name
      (String.concat ","
         (List.filter_map
            (fun (n, d) -> if d then Some n else None)
            [ ("section",
               old_e.a_section <> "" && new_e.a_section <> ""
               && old_e.a_section <> new_e.a_section);
              ("fragment",
               old_e.a_fragment <> "" && new_e.a_fragment <> ""
               && old_e.a_fragment <> new_e.a_fragment);
              ("texts",
               old_e.a_texts <> [] && new_e.a_texts <> []
               && old_e.a_texts <> new_e.a_texts);
              ("panics", old_e.a_panics <> new_e.a_panics);
              ("impure", old_e.a_impure <> new_e.a_impure) ]))
      (entry_payload_digest old_e)
      (entry_payload_digest new_e)
  in
  match conflict_mode () with
  | `Strict -> failwith msg
  | `Log -> Printf.eprintf "[def-cache] %s\n%!" msg
  | `Off -> ()

(* Check [entries] against [existing] (same-key entries already
   known) and against each other. *)
let check_conflicts existing entries =
  if conflict_mode () <> `Off then begin
    let known : (string, asm_entry) Hashtbl.t = Hashtbl.create 64 in
    List.iter (fun a -> Hashtbl.replace known a.a_key a) existing;
    List.iter
      (fun a ->
         (match Hashtbl.find_opt known a.a_key with
          | Some old_e when entries_conflict old_e a ->
              report_conflict old_e a
          | _ -> ());
         Hashtbl.replace known a.a_key a)
      entries
  end


(* A2 patch-fallback reason statistics (expert review
   2026-12-24): obj-render+job-write only shrink with patch
   hit rate, so count why patch declines instead of guessing.
   SA_DEFCACHE_STATS=1 prints the table at batch close. *)
let patch_stats : (string, int) Hashtbl.t = Hashtbl.create 16
let patch_stat reason =
  let n = try Hashtbl.find patch_stats reason with Not_found -> 0 in
  Hashtbl.replace patch_stats reason (n + 1)
let print_patch_stats () =
  if Sys.getenv_opt "SA_DEFCACHE_STATS" = Some "1" then
    Hashtbl.iter
      (fun r n ->
         Printf.eprintf "[def-cache] patch-stat %s=%d\n%!" r n)
      patch_stats

(* ---- storage bounds (expert review remainder 2026-12-24) ----
   Measured on 10 real SLA units, seed + 25 rounds changing
   1 definition in every unit per round: duck file grew a
   constant 178,769 journal bytes per unit-round and the live
   snapshot ~107KB per unit-round, because content-addressed
   section/fragment rows were never evicted and both manifest
   versions were journaled whole per unit per round.  At
   100 units that is ~18MB journal per round; compaction
   rewrites the whole snapshot with every table materialized
   plus all segment payloads resident (~2-3x file size RSS),
   so an unbounded 1GB cache compacts into OOM, and per-round
   journal replay + index builds grow with total history.
   Bounds below: in-process caches are byte-budgeted (a count
   bound of 16384 entries at ~100KB per section is not a
   bound), manifest v2 is no longer written (see store_back),
   and close prunes unreachable rows once the file passes a
   cap.  Deleting a content-addressed row is always
   correctness-safe: worst case is a fingerprint miss and a
   re-emit, never stale reuse. *)
let entry_bytes a =
  String.length a.a_key + String.length a.a_name
  + String.length a.a_section + String.length a.a_fragment
  + List.fold_left
      (fun acc (l, t) -> acc + String.length l + String.length t)
      0 a.a_texts

let cache_budget_bytes = 96 * 1024 * 1024

(* Wholesale clear past the budget, the existing pattern;
   accounting is approximate (replaces double-count), which
   only clears earlier. *)
let cache_put cache bytes a =
  if !bytes > cache_budget_bytes then begin
    Hashtbl.clear cache;
    bytes := 0
  end;
  bytes := !bytes + entry_bytes a;
  Hashtbl.replace cache a.a_key a

(* Store size cap for eviction.  SA_DEFCACHE_MAX_BYTES=0
   disables pruning.  The default sits above the measured
   100-module seed working set (~294MB) and well below the
   ~1GB size whose compaction OOMs; a reachable working set
   larger than the cap is kept whole (pruning only ever
   removes unreachable rows). *)
let store_cap_bytes () =
  match Sys.getenv_opt "SA_DEFCACHE_MAX_BYTES" with
  | Some s -> (try int_of_string s with _ -> 384 * 1024 * 1024)
  | None -> 384 * 1024 * 1024

let has_prefix s p =
  String.length s >= String.length p
  && String.sub s 0 (String.length p) = p

(* Section/fragment keys still referenced by stored per-unit
   records: obj layout keys (prefix, functions, suffix) and
   hot-record keys.  Meta pairs are (key, value) for layout /
   hot keys only.  The hot record is parsed as its field
   tuple (hot_record is declared later in this file; Marshal
   representation is identical). *)
let reachable_keys_of_meta pairs =
  let tbl : (string, unit) Hashtbl.t = Hashtbl.create 1024 in
  List.iter
    (fun (k, v) ->
       if has_prefix k "asm_layout:" then
         (try
            let (_, keys, _, _) =
              (unmarshal_cell v
               : string * string list
                 * (string * string) list
                 * (string * int * int * int) list)
            in
            List.iter (fun key -> Hashtbl.replace tbl key ()) keys
          with _ -> ())
       else if has_prefix k "asm_hot:" then
         (try
            let (_, _, _, _, _, _, hot_keys) =
              (unmarshal_cell v
               : string * string * int * int * string * string
                 * (string * string) list)
            in
            List.iter
              (fun (_, key) -> Hashtbl.replace tbl key ())
              hot_keys
          with _ -> ()))
    pairs;
  tbl

(* Stale manifest versions: only v5 is read when present and
   only v5 is written now; v1-v4 rows are dead weight (a
   downgraded binary ignores them anyway once its envtag
   differs, which forces a full emit). *)
let stale_manifest_key k =
  has_prefix k "asm_manifest:"
  || has_prefix k "asm_manifest2:"
  || has_prefix k "asm_manifest3:"
  || has_prefix k "asm_manifest4:"

module Duck_store : STORE = struct
  type t = {
    db : Duck_db.db;
    path : string;
    mutable dirty : bool;
    (* in-process caches: section/fragment entries are
       content-addressed by key and immutable, meta is
       write-through cached; a batch over a project re-fetches
       the same shared sections for every changed unit *)
    frag_cache : (string, asm_entry) Hashtbl.t;
    frag_cache_bytes : int ref;
    section_cache : (string, asm_entry) Hashtbl.t;
    section_cache_bytes : int ref;
    meta_cache : (string, string option) Hashtbl.t;
    meta_cache_bytes : int ref;
  }
  let name = "duck"

  let die = function Ok x -> x | Error e -> failwith ("duck-db: " ^ e)

  let open_store dir =
    ensure_dir dir;
    let path = Filename.concat dir "defcache.duck" in
    let db =
      if Sys.file_exists path then
        match Duck_db.load path with
        | Ok db -> db
        | Error e ->
            quarantine_cache dir ("duck load: " ^ e);
            Duck_db.open_db ()
      else Duck_db.open_db ()
    in
    let have = Duck_db.table_names db in
    let ensure_table name cols idx =
      if not (List.mem name have) then begin
        die (Duck_db.create_table db name cols);
        List.iter (fun c -> die (Duck_db.create_index db name c)) idx
      end
    in
    ensure_table "defs" [ "name"; "hash"; "section" ] [ "name" ];
    ensure_table "edges" [ "src"; "dst"; "kind" ] [ "dst"; "src" ];
    ensure_table "asm_defs"
      [ "name"; "hash"; "section"; "texts"; "panics" ] [ "name" ];
    ensure_table "asm_sections"
      [ "key"; "name"; "hash"; "section"; "texts"; "panics" ] [ "key" ];
    ensure_table "asm_meta" [ "k"; "v" ] [ "k" ];
    ensure_table "asm_fragments"
      [ "key"; "name"; "texts"; "panics"; "frag" ] [ "key" ];
    (* A def-cache directory is a rebuildable cache, not a
       precious database: duck's default 8MiB journal
       compaction threshold rewrites the whole ~150MB snapshot
       at batch close once accumulated journal passes it
       (~1s, measured 2026-12-24), dwarfing the append it
       saves.  Raise the bound so compaction is amortized over
       hundreds of changed units; the cost is journal replay
       on open, bounded by the same 64MiB. *)
    ignore
      (Duck_db.set_journal_compaction db ~max_frames:100000
         ~max_bytes:(64 * 1024 * 1024));
    { db; path; dirty = false;
      frag_cache = Hashtbl.create 1024;
      frag_cache_bytes = ref 0;
      section_cache = Hashtbl.create 256;
      section_cache_bytes = ref 0;
      meta_cache = Hashtbl.create 256;
      meta_cache_bytes = ref 0 }

  let text = function Duck_db.Text s -> s | _ -> ""

  let hashes t =
    List.map
      (fun row -> (text (List.nth row 0), text (List.nth row 1)))
      (die (Duck_db.select_all t.db "defs"))

  let fetch t names =
    let rows =
      die (Duck_db.lookup_many_by t.db "defs" "name"
             (List.map (fun n -> Duck_db.Text n) names))
    in
    List.concat_map
      (List.map (fun row -> (text (List.nth row 0), text (List.nth row 2))))
      rows

  let reverse_dependents t names =
    let rows =
      die (Duck_db.lookup_many_by t.db "edges" "dst"
             (List.map (fun n -> Duck_db.Text n) names))
    in
    List.concat_map (List.map (fun row -> text (List.nth row 0))) rows

  let store t ~defs ~edges ~deleted =
    let touched =
      List.map (fun d -> d.name) defs @ deleted
    in
    let touched_set : (string, unit) Hashtbl.t = Hashtbl.create 64 in
    List.iter (fun n -> Hashtbl.replace touched_set n ()) touched;
    if deleted <> [] then begin
      let del_set : (string, unit) Hashtbl.t = Hashtbl.create 16 in
      List.iter (fun n -> Hashtbl.replace del_set n ()) deleted;
      ignore
        (die (Duck_db.delete_where t.db "defs" (fun row ->
                 Hashtbl.mem del_set (text (List.nth row 0)))))
    end;
    if touched <> [] then
      ignore
        (die (Duck_db.delete_where t.db "edges" (fun row ->
                 Hashtbl.mem touched_set (text (List.nth row 0)))));
    if defs <> [] then
      ignore
        (die (Duck_db.upsert_changed_rows t.db "defs" "name"
                (List.map
                   (fun d ->
                      [ Duck_db.Text d.name; Duck_db.Text d.hash;
                        Duck_db.Text (section_of d) ])
                   defs)));
    List.iter
      (fun e ->
         die (Duck_db.insert t.db "edges"
                [ Duck_db.Text e.src; Duck_db.Text e.dst;
                  Duck_db.Text (edge_kind_name e.ekind) ]))
      edges;
    t.dirty <- true

  (* text literals may hold arbitrary bytes: hex-encode the
     Marshal of the (literal,label) list into the text cell *)
  let fetch_asm_uncached t keys =
    if keys = [] then []
    else begin
      let rows =
        die (Duck_db.lookup_many_by t.db "asm_sections" "key"
               (List.map (fun n -> Duck_db.Text n) keys))
      in
      List.concat_map
        (List.map (fun row ->
             { a_key = text (List.nth row 0);
               a_name = text (List.nth row 1);
               a_hash = text (List.nth row 2);
               a_section = text (List.nth row 3);
               a_texts =
                 (unmarshal_cell (text (List.nth row 4))
                  : (string * string) list);
               a_panics =
                 (match text (List.nth row 5) with
                  | "" -> []
                  | s ->
                      List.filter
                        (fun n -> n >= 0)
                        (List.map int_of_string
                           (String.split_on_char ',' s)));
               a_impure =
                 (match text (List.nth row 5) with
                  | "" -> false
                  | s ->
                      List.mem (-1)
                        (List.map int_of_string
                           (String.split_on_char ',' s)));
               a_fragment = "" }))
        rows
    end

  let fetch_cached cache bytes uncached t keys =
    let hits = ref [] and missing = ref [] in
    List.iter
      (fun k ->
         match Hashtbl.find_opt cache k with
         | Some a -> hits := a :: !hits
         | None -> missing := k :: !missing)
      keys;
    if !missing = [] then !hits
    else begin
      let fetched = uncached t (List.rev !missing) in
      List.iter (cache_put cache bytes) fetched;
      !hits @ fetched
    end

  let fetch_asm t keys =
    fetch_cached t.section_cache t.section_cache_bytes
      fetch_asm_uncached t keys

  let fetch_asm_obj_uncached t keys =
    if keys = [] then []
    else begin
      let rows =
        die (Duck_db.lookup_many_by t.db "asm_fragments" "key"
               (List.map (fun n -> Duck_db.Text n) keys))
      in
      List.concat_map
        (List.map (fun row ->
             let panics_s = text (List.nth row 3) in
             { a_key = text (List.nth row 0);
               a_name = text (List.nth row 1);
               a_hash = "";
               a_section = "";
               a_texts =
                 (unmarshal_cell (text (List.nth row 2))
                  : (string * string) list);
               a_panics =
                 (match panics_s with
                  | "" -> []
                  | s ->
                      List.filter
                        (fun n -> n >= 0)
                        (List.map int_of_string
                           (String.split_on_char ',' s)));
               a_impure =
                 (match panics_s with
                  | "" -> false
                  | s ->
                      List.mem (-1)
                        (List.map int_of_string
                           (String.split_on_char ',' s)));
               a_fragment = text (List.nth row 4) }))
        rows
    end

  let fetch_asm_obj t keys =
    fetch_cached t.frag_cache t.frag_cache_bytes
      fetch_asm_obj_uncached t keys

  (* Content-addressed sections are a shared hot package:
     [deleted] definitions do not evict sections other units
     may still hit on the store path.  Eviction happens only
     at close, only past the size cap, and only for keys no
     stored layout/hot record references (see prune below);
     a pruned key is a future miss, never stale reuse. *)
  let store_asm t entries ~deleted:_ =
    if entries <> [] then begin
      (* B0: known = in-process caches; strict also reads the
         persisted rows so a fresh process still catches a
         payload flip under an existing key *)
      let known =
        List.filter_map
          (fun a ->
             match Hashtbl.find_opt t.section_cache a.a_key with
             | Some _ as v -> v
             | None -> Hashtbl.find_opt t.frag_cache a.a_key)
          entries
      in
      let known =
        if conflict_mode () = `Strict then
          let keys = List.map (fun a -> a.a_key) entries in
          fetch_asm_uncached t keys @ fetch_asm_obj_uncached t keys
          @ known
        else known
      in
      check_conflicts known entries;
      (* fragment-only entries (obj fetch, a_section="") must
         never overwrite stored section text *)
      let section_entries =
        List.filter (fun a -> a.a_section <> "") entries
      in
      if section_entries <> [] then
      ignore
        (die (Duck_db.upsert_changed_rows t.db "asm_sections" "key"
                (List.map
                   (fun a ->
                      [ Duck_db.Text a.a_key; Duck_db.Text a.a_name;
                        Duck_db.Text a.a_hash;
                        Duck_db.Text a.a_section;
                        Duck_db.Text
                          (marshal_cell a.a_texts);
                        Duck_db.Text
                          (String.concat ","
                             (List.map string_of_int
                                ((if a.a_impure then [ -1 ] else [])
                                 @ a.a_panics))) ])
                   section_entries)));
      (* a section stored without a fragment must not leave a
         stale fragment/texts/panics row for the same key *)
      let stale_keys =
        List.filter_map
          (fun a ->
             if a.a_fragment = "" then Some (Duck_db.Text a.a_key)
             else None)
          section_entries
      in
      (* absent rows are fine: nothing stale to clear *)
      List.iter
        (fun k ->
           ignore
             (Duck_db.delete_by_key t.db "asm_fragments" "key" k))
        stale_keys;
      List.iter
        (fun a ->
           if a.a_fragment = "" then
             Hashtbl.remove t.frag_cache a.a_key)
        section_entries;
      List.iter
        (cache_put t.section_cache t.section_cache_bytes)
        section_entries;
      let frag_entries =
        List.filter (fun a -> a.a_fragment <> "") entries
      in
      if frag_entries <> [] then
        ignore
          (die (Duck_db.upsert_changed_rows t.db "asm_fragments" "key"
                  (List.map
                     (fun a ->
                        [ Duck_db.Text a.a_key; Duck_db.Text a.a_name;
                          Duck_db.Text
                            (marshal_cell a.a_texts);
                          Duck_db.Text
                            (String.concat ","
                               (List.map string_of_int
                                  ((if a.a_impure then [ -1 ] else [])
                                   @ a.a_panics)));
                          Duck_db.Text a.a_fragment ])
                     frag_entries)));
      List.iter
        (cache_put t.frag_cache t.frag_cache_bytes)
        frag_entries;
      t.dirty <- true
    end

  let meta_cache_put t k v =
    if !(t.meta_cache_bytes) > cache_budget_bytes then begin
      Hashtbl.clear t.meta_cache;
      t.meta_cache_bytes := 0
    end;
    (match v with
     | Some s ->
         t.meta_cache_bytes :=
           !(t.meta_cache_bytes) + String.length k
           + String.length s
     | None -> ());
    Hashtbl.replace t.meta_cache k v

  let get_meta t k =
    match Hashtbl.find_opt t.meta_cache k with
    | Some v -> v
    | None ->
        let v =
          match
            die
              (Duck_db.lookup_many_by t.db "asm_meta" "k"
                 [ Duck_db.Text k ])
          with
          | [ row :: _ ] -> Some (text (List.nth row 1))
          | _ -> None
        in
        meta_cache_put t k v;
        v

  let set_meta t kvs =
    if kvs <> [] then begin
      ignore
        (die (Duck_db.upsert_changed_rows t.db "asm_meta" "k"
                (List.map
                   (fun (k, v) -> [ Duck_db.Text k; Duck_db.Text v ]) kvs)));
      List.iter (fun (k, v) -> meta_cache_put t k (Some v)) kvs;
      t.dirty <- true
    end

  (* Eviction past the size cap: delete section/fragment rows
     no stored layout/hot record (and no in-process cache,
     i.e. this session's working set) references, plus stale
     manifest-version meta.  Key enumeration reads only the
     persisted index segments; deletes are chunked keyed
     batches (journal carries keys only, and the prepared
     old rows stay bounded).  Returns dead bytes found.
     Failure to prune is not fatal: the cache stays correct,
     just large, so errors are reported and swallowed. *)
  let prune_unreachable t =
    try
      let meta_keys =
        die (Duck_db.index_keys_with_len t.db "asm_meta" "k")
      in
      let record_keys =
        List.filter_map
          (fun (k, _) ->
             match k with
             | Duck_db.Text s
               when has_prefix s "asm_layout:"
                    || has_prefix s "asm_hot:" -> Some s
             | _ -> None)
          meta_keys
      in
      let pairs =
        if record_keys = [] then []
        else
          List.concat_map
            (List.map (fun row ->
                 (text (List.nth row 0), text (List.nth row 1))))
            (die
               (Duck_db.lookup_many_by t.db "asm_meta" "k"
                  (List.map (fun k -> Duck_db.Text k)
                     record_keys)))
      in
      let reachable = reachable_keys_of_meta pairs in
      Hashtbl.iter
        (fun k _ -> Hashtbl.replace reachable k ())
        t.section_cache;
      Hashtbl.iter
        (fun k _ -> Hashtbl.replace reachable k ())
        t.frag_cache;
      let dead_bytes = ref 0 in
      let delete_chunked table column keys =
        let rec go = function
          | [] -> ()
          | keys ->
              let rec take n acc = function
                | [] -> (List.rev acc, [])
                | _ :: _ as l when n = 0 -> (List.rev acc, l)
                | x :: rest -> take (n - 1) (x :: acc) rest
              in
              let chunk, rest = take 64 [] keys in
              ignore
                (die
                   (Duck_db.delete_many_by_key t.db table column
                      chunk));
              go rest
        in
        go keys
      in
      List.iter
        (fun table ->
           let keys =
             die (Duck_db.index_keys_with_len t.db table "key")
           in
           let dead =
             List.filter_map
               (fun (k, len) ->
                  match k with
                  | Duck_db.Text s
                    when not (Hashtbl.mem reachable s) ->
                      dead_bytes := !dead_bytes + len;
                      Some k
                  | _ -> None)
               keys
           in
           delete_chunked table "key" dead)
        [ "asm_sections"; "asm_fragments" ];
      let stale_meta =
        List.filter_map
          (fun (k, len) ->
             match k with
             | Duck_db.Text s when stale_manifest_key s ->
                 dead_bytes := !dead_bytes + len;
                 Some k
             | _ -> None)
          meta_keys
      in
      delete_chunked "asm_meta" "k" stale_meta;
      List.iter
        (fun k ->
           match k with
           | Duck_db.Text s -> Hashtbl.remove t.meta_cache s
           | _ -> ())
        stale_meta;
      if !dead_bytes > 0 then t.dirty <- true;
      !dead_bytes
    with e ->
      Printf.eprintf
        "[def-cache] eviction prune failed (%s); cache kept \
         whole\n%!"
        (Printexc.to_string e);
      0

  (* batched persistence: one save per assemble, at close *)
  let close t =
    if t.dirty then begin
      let cap = store_cap_bytes () in
      let estimate = Duck_db.file_bytes_estimate t.db in
      if cap > 0 && estimate > cap then begin
        let dead = prune_unreachable t in
        (* Reclaim now only when the dead share is worth a
           snapshot rewrite; otherwise the keyed-delete
           journal frames ride to the next natural
           compaction.  The overshoot arm matters: per-round
           dead is small, so without it the file would sit
           over cap forever with deletes only journaled.
           Forcing is a one-save threshold drop. *)
        if
          dead > 0
          && (dead > 16 * 1024 * 1024
              || dead * 10 > estimate
              || estimate > cap + 16 * 1024 * 1024)
        then
          ignore
            (Duck_db.set_journal_compaction t.db ~max_frames:1
               ~max_bytes:1)
      end;
      (* A compaction rewrite materializes every table plus
         all segment payloads; drop this session's caches
         first so they do not stack on that peak.  Close is
         end-of-batch / end-of-process, and a reused store
         simply refetches. *)
      let t_gc = Unix.gettimeofday () in
      if estimate > 64 * 1024 * 1024 then begin
        Hashtbl.clear t.frag_cache;
        Hashtbl.clear t.section_cache;
        Hashtbl.clear t.meta_cache;
        t.frag_cache_bytes := 0;
        t.section_cache_bytes := 0;
        t.meta_cache_bytes := 0;
        Gc.full_major ()
      end;
      if Sys.getenv_opt "SA_DEFCACHE_PROFILE" <> None then begin
        let (jf, jb) = Duck_db.journal_stats t.db in
        Printf.eprintf
          "[defcache-prof] close-gc %.3fs estimate=%d cap=%d \
           journal-frames=%d journal-bytes=%d\n%!"
          (Unix.gettimeofday () -. t_gc) estimate cap jf jb
      end;
      let t_save = Unix.gettimeofday () in
      die (Duck_db.save t.db t.path);
      if Sys.getenv_opt "SA_DEFCACHE_PROFILE" <> None then
        Printf.eprintf "[defcache-prof] close-save %.3fs\n%!"
          (Unix.gettimeofday () -. t_save);
      (* restore the amortized thresholds a forced compaction
         may have dropped, in case this store is reused *)
      ignore
        (Duck_db.set_journal_compaction t.db ~max_frames:100000
           ~max_bytes:(64 * 1024 * 1024));
      t.dirty <- false
    end

  let after_fork t = Duck_db.drop_snap_fd t.db
end

(* Non-duck backend proving the interface is replaceable:
   whole-state Marshal file.  Deliberately naive (rewrites all
   state per store); it is a correctness witness, not a
   performance contender. *)
module File_store : STORE = struct
  type state = {
    defs : (string * string * string) list; (* name, hash, section *)
    edges : (string * string * string) list;
    asm : asm_entry list;
    meta : (string * string) list;
  }
  type t = { path : string; mutable state : state; mutable dirty : bool }
  let name = "file"

  let open_store dir =
    ensure_dir dir;
    let path = Filename.concat dir "defcache.marshal" in
    let state =
      if Sys.file_exists path then
        try
          let ic = open_in_bin path in
          let s : state = Marshal.from_channel ic in
          close_in ic;
          s
        with e ->
          quarantine_cache dir
            ("marshal load: " ^ Printexc.to_string e);
          { defs = []; edges = []; asm = []; meta = [] }
      else { defs = []; edges = []; asm = []; meta = [] }
    in
    { path; state; dirty = false }

  let hashes t = List.map (fun (n, h, _) -> (n, h)) t.state.defs

  let fetch t names =
    let want : (string, unit) Hashtbl.t = Hashtbl.create 64 in
    List.iter (fun n -> Hashtbl.replace want n ()) names;
    List.filter_map
      (fun (n, _, s) -> if Hashtbl.mem want n then Some (n, s) else None)
      t.state.defs

  let reverse_dependents t names =
    let want : (string, unit) Hashtbl.t = Hashtbl.create 64 in
    List.iter (fun n -> Hashtbl.replace want n ()) names;
    List.filter_map
      (fun (src, dst, _) -> if Hashtbl.mem want dst then Some src else None)
      t.state.edges

  let store t ~defs ~edges ~deleted =
    let drop : (string, unit) Hashtbl.t = Hashtbl.create 64 in
    List.iter (fun d -> Hashtbl.replace drop d.name ()) defs;
    List.iter (fun n -> Hashtbl.replace drop n ()) deleted;
    let kept_defs =
      List.filter (fun (n, _, _) -> not (Hashtbl.mem drop n)) t.state.defs
    in
    let kept_edges =
      List.filter (fun (src, _, _) -> not (Hashtbl.mem drop src)) t.state.edges
    in
    t.state <-
      { t.state with
        defs =
          kept_defs
          @ List.map (fun d -> (d.name, d.hash, section_of d)) defs;
        edges =
          kept_edges
          @ List.map (fun e -> (e.src, e.dst, edge_kind_name e.ekind)) edges };
    t.dirty <- true

  let persist t = t.dirty <- true

  let fetch_asm t keys =
    let want : (string, unit) Hashtbl.t = Hashtbl.create 64 in
    List.iter (fun n -> Hashtbl.replace want n ()) keys;
    List.filter (fun a -> Hashtbl.mem want a.a_key) t.state.asm

  let fetch_asm_obj t keys = fetch_asm t keys

  let store_asm t entries ~deleted:_ =
    check_conflicts t.state.asm entries;
    let drop : (string, unit) Hashtbl.t = Hashtbl.create 64 in
    List.iter (fun a -> Hashtbl.replace drop a.a_key ()) entries;
    t.state <-
      { t.state with
        asm =
          List.filter (fun a -> not (Hashtbl.mem drop a.a_key)) t.state.asm
          @ entries };
    persist t

  let get_meta t k = List.assoc_opt k t.state.meta

  let set_meta t kvs =
    let keys = List.map fst kvs in
    t.state <-
      { t.state with
        meta =
          List.filter (fun (k, _) -> not (List.mem k keys)) t.state.meta
          @ kvs };
    persist t

  let close t =
    if t.dirty then begin
      (* same eviction contract as Duck_store: past the cap,
         drop unreachable asm entries + stale manifest meta;
         a pruned key is a future miss, never stale reuse *)
      let cap = store_cap_bytes () in
      let estimate =
        List.fold_left
          (fun acc a -> acc + entry_bytes a)
          0 t.state.asm
        + List.fold_left
            (fun acc (k, v) ->
               acc + String.length k + String.length v)
            0 t.state.meta
      in
      if cap > 0 && estimate > cap then begin
        let reachable =
          reachable_keys_of_meta
            (List.filter
               (fun (k, _) ->
                  has_prefix k "asm_layout:"
                  || has_prefix k "asm_hot:")
               t.state.meta)
        in
        t.state <-
          { t.state with
            asm =
              List.filter
                (fun a -> Hashtbl.mem reachable a.a_key)
                t.state.asm;
            meta =
              List.filter
                (fun (k, _) -> not (stale_manifest_key k))
                t.state.meta }
      end;
      atomic_write_file t.path (Marshal.to_string t.state []);
      t.dirty <- false
    end

  let after_fork _ = ()
end

(* ---------- incremental assemble ---------- *)

type stats = {
  store_name : string;
  defs : int;
  edges : int;
  changed : int;   (* new or hash-different definitions *)
  deleted : int;
  closure : int;   (* rebuild set: changed + reverse dependents *)
  reused : int;    (* sections fetched from the store *)
}

(* Assemble [source] reusing stored sections for every definition
   outside the invalidation closure.  The closure is computed over
   the union of stored edges and current edges (conservative: an
   edge removed in this edit still invalidates its old dependents
   once).  Returns the assembled source (byte-identical to
   [source]) and stats. *)
let assemble_inner (module S : STORE) ~dir ~source =
  let defs = split_definitions source in
  let edges = extract_edges defs in
  let store = S.open_store dir in
  let old_hashes : (string, string) Hashtbl.t = Hashtbl.create 256 in
  List.iter (fun (n, h) -> Hashtbl.replace old_hashes n h) (S.hashes store);
  let current : (string, def) Hashtbl.t = Hashtbl.create 256 in
  List.iter (fun d -> Hashtbl.replace current d.name d) defs;
  let changed =
    List.filter
      (fun d ->
         match Hashtbl.find_opt old_hashes d.name with
         | Some h -> h <> d.hash
         | None -> true)
      defs
  in
  let deleted =
    Hashtbl.fold
      (fun n _ acc -> if Hashtbl.mem current n then acc else n :: acc)
      old_hashes []
  in
  (* reverse adjacency of current edges *)
  let rev_new : (string, string list) Hashtbl.t = Hashtbl.create 256 in
  List.iter
    (fun e ->
       let prev = try Hashtbl.find rev_new e.dst with Not_found -> [] in
       Hashtbl.replace rev_new e.dst (e.src :: prev))
    edges;
  let in_closure : (string, unit) Hashtbl.t = Hashtbl.create 256 in
  let frontier = ref (List.map (fun d -> d.name) changed @ deleted) in
  List.iter (fun n -> Hashtbl.replace in_closure n ()) !frontier;
  while !frontier <> [] do
    let from_store = S.reverse_dependents store !frontier in
    let from_new =
      List.concat_map
        (fun n -> try Hashtbl.find rev_new n with Not_found -> [])
        !frontier
    in
    let next = ref [] in
    List.iter
      (fun n ->
         if not (Hashtbl.mem in_closure n) then begin
           Hashtbl.replace in_closure n ();
           next := n :: !next
         end)
      (from_store @ from_new);
    frontier := !next
  done;
  let rebuild =
    List.filter (fun d -> Hashtbl.mem in_closure d.name) defs
  in
  let reuse_names =
    List.filter_map
      (fun d -> if Hashtbl.mem in_closure d.name then None else Some d.name)
      defs
  in
  let fetched : (string, string) Hashtbl.t = Hashtbl.create 256 in
  List.iter (fun (n, s) -> Hashtbl.replace fetched n s)
    (S.fetch store reuse_names);
  (* A reused section must hash to the current definition hash;
     anything missing or mismatched falls back to rebuild. *)
  let extra_rebuild = ref [] in
  let reused = ref 0 in
  let buf = Buffer.create (String.length source) in
  List.iter
    (fun d ->
       if Hashtbl.mem in_closure d.name then Buffer.add_substring buf d.dsrc d.doff d.dlen
       else
         match Hashtbl.find_opt fetched d.name with
         | Some s when hash_of s = d.hash ->
             incr reused;
             Buffer.add_string buf s
         | _ ->
             extra_rebuild := d :: !extra_rebuild;
             Buffer.add_substring buf d.dsrc d.doff d.dlen)
    defs;
  let rebuild_all = rebuild @ !extra_rebuild in
  let rebuild_set : (string, unit) Hashtbl.t = Hashtbl.create 64 in
  List.iter (fun d -> Hashtbl.replace rebuild_set d.name ()) rebuild_all;
  S.store store ~defs:rebuild_all
    ~edges:(List.filter (fun e -> Hashtbl.mem rebuild_set e.src) edges)
    ~deleted;
  S.set_meta store [ (sa_version_meta_key, Sa_version.cache_tag) ];
  S.close store;
  ( Buffer.contents buf,
    { store_name = S.name;
      defs = List.length defs;
      edges = List.length edges;
      changed = List.length changed;
      deleted = List.length deleted;
      closure = List.length rebuild_all;
      reused = !reused } )

(* ---------- per-definition ASM section assembly (unit 2) ---------- *)

let assemble (module S : STORE) ~dir ~source =
  with_project_lock dir (fun () ->
      try assemble_inner (module S) ~dir ~source
      with e when is_cache_corruption e ->
        quarantine_cache dir (Printexc.to_string e);
        assemble_inner (module S) ~dir ~source)

type asm_stats = {
  asm_store_name : string;
  asm_defs : int;
  asm_funcs : int;
  asm_changed : int;
  asm_closure : int; (* functions re-emitted *)
  asm_reused : int; (* ASM sections fetched from the store *)
  asm_full : bool; (* fell back to whole-module emit *)
  asm_reason : string;
}

(* Render one panic stub exactly as Emit_asm's object-mode suffix. *)
let render_panic_stub st =
  let l = Printf.sprintf "sa_pk_%d" st in
  Printf.sprintf
    "    .pushsection .text.%s,\"axG\",@progbits,%s,comdat\n\
    \    .globl %s\n\
    \    .hidden %s\n\
     %s:\n\
    \    mov edi, %d\n\
    \    mov eax, 231\n\
    \    syscall\n\
    \    ud2\n\
    \    .popsection\n"
    l l l l l st

let render_text_entry (lit, label) =
  Printf.sprintf "%s:\n    .ascii \"%s\"\n    .byte 0\n" label
    (Emit_asm.escape_ascii lit)

(* Patch an object-mode suffix produced by a closure-only emit so
   its panic-stub region and text-literal region hold the union
   over reused + re-emitted sections.  Returns None when the
   expected markers are absent (caller falls back to full emit).
   Density/regalloc stubs would also live in the panic region;
   the caller gates those regimes to full emit. *)
let patch_suffix suffix ~texts ~panics =
  let lines = String.split_on_char '\n' suffix in
  let rec find_idx pred i = function
    | [] -> None
    | l :: r -> if pred l then Some i else find_idx pred (i + 1) r
  in
  let starts pre l =
    String.length l >= String.length pre
    && String.sub l 0 (String.length pre) = pre
  in
  match
    ( find_idx (starts "# bare-name aliases:") 0 lines,
      find_idx (fun l -> l = "    .section .rodata") 0 lines,
      find_idx (fun l -> l = "    .p2align 3") 0 lines )
  with
  | Some alias_i, Some rodata_i, Some align_i
    when alias_i < rodata_i && rodata_i < align_i ->
      let arr = Array.of_list lines in
      (* text region: contiguous sa_text_ blocks after .p2align *)
      let text_end = ref (align_i + 1) in
      while
        !text_end < Array.length arr
        && starts "sa_text_" arr.(!text_end)
      do
        text_end := !text_end + 3
      done;
      let sorted_texts =
        List.sort (fun (_, a) (_, b) -> compare a b) texts
      in
      let buf = Buffer.create (String.length suffix + 1024) in
      for i = 0 to alias_i do
        Buffer.add_string buf arr.(i);
        Buffer.add_char buf '\n'
      done;
      List.iter
        (fun st -> Buffer.add_string buf (render_panic_stub st))
        (List.sort_uniq compare panics);
      for i = rodata_i to align_i do
        Buffer.add_string buf arr.(i);
        Buffer.add_char buf '\n'
      done;
      List.iter
        (fun t -> Buffer.add_string buf (render_text_entry t))
        sorted_texts;
      for i = !text_end to Array.length arr - 2 do
        Buffer.add_string buf arr.(i);
        Buffer.add_char buf '\n'
      done;
      Some (Buffer.contents buf)
  | _ -> None

(* Assemble object-mode ASM for [source], re-emitting only the
   invalidation closure of changed definitions and splicing
   cached per-definition ASM sections for the rest.  The module
   is parsed and verified whole (module-level emit facts --
   inline plan, pure-callee closure -- are computed on the full
   module), so a spliced result is byte-identical to a full
   emit in the same regime (object mode, content-hash text
   labels).  Any doubt falls back to full emit and re-stores
   every section; the fallback reason is reported, never hidden. *)
(* Hot record for one unit: everything needed to reassemble the
   object ASM without splitting/parsing/verifying the source.
   Stored in meta (hex Marshal) under a per-unit key so several
   units can share one hot-package directory. *)
(* Splice parts: prefix + ordered per-function sections +
   suffix.  Rendered either as .s text (concatenation, the
   original path) or directly as .o (merge encoded fragments,
   skipping the whole-.s write and the as run). *)
type splice_part =
  | New_section of Emit_asm.section_info
  | Cached_section of asm_entry

type splice_parts = {
  sp_prefix : string;
  sp_parts : (string * splice_part) list;
  sp_suffix : string;
}

type asm_out =
  | Text_out of string
  | Obj_out of string
  | Patch_out of (int * string) list * (int * int64) list
    (* ranges + rela addend deltas to apply in place to the
       previous .o; only when the caller allows patching *)
  | Obj_fallback_out of string * string (* why, asm text *)

(* Duck Text cells are length-prefixed binary-safe, so the
   fragment Marshal rides raw (hex would double fetch/decode
   bytes); legacy hex form still decodes. *)
let fragment_string_of_fragment fr =
  "FRAG2\n" ^ Marshal.to_string (2, fr) []

(* Resident-size estimate of a decoded fragment: section
   payloads dominate; label/reloc/fixup lists are charged a
   flat per-entry cost.  Used for byte budgets below -- the
   old count bounds (4096/16384 entries) let a seed batch
   hold the whole corpus several times over. *)
let fragment_bytes fr =
  List.fold_left
    (fun acc (name, _, _, _, _, _, payload) ->
       acc + String.length name + String.length payload + 64)
    0 fr.Obj_encode.fr_sections
  + 64
    * (List.length fr.Obj_encode.fr_labels
       + List.length fr.Obj_encode.fr_relocs
       + List.length fr.Obj_encode.fr_fixups
       + List.length fr.Obj_encode.fr_aligns)

let encoded_text_memo :
    (string, (Obj_encode.fragment, Obj_encode.reject) result) Hashtbl.t =
  Hashtbl.create 256

let encoded_text_memo_bytes = ref 0

let encode_text_memo text =
  let k = hash_of text in
  match Hashtbl.find_opt encoded_text_memo k with
  | Some r -> r
  | None ->
      if !encoded_text_memo_bytes > cache_budget_bytes then begin
        Hashtbl.clear encoded_text_memo;
        encoded_text_memo_bytes := 0
      end;
      let r = Obj_encode.encode_fragment_string text in
      (match r with
       | Ok fr ->
           encoded_text_memo_bytes :=
             !encoded_text_memo_bytes + fragment_bytes fr
       | Error _ -> ());
      Hashtbl.replace encoded_text_memo k r;
      r

let fragment_string_of_text text =
  match encode_text_memo text with
  | Ok fr -> fragment_string_of_fragment fr
  | Error _ -> ""

let fragment_of_entry a =
  let from_section () =
    match Obj_encode.encode_fragment_string a.a_section with
    | Ok fr ->
        Ok
          ( fr,
            Some
              { a with
                a_fragment = fragment_string_of_fragment fr } )
    | Error rj -> Error rj.Obj_encode.rj_why
  in
  if a.a_fragment <> "" then
    try
      let raw =
        if String.length a.a_fragment > 6
           && String.sub a.a_fragment 0 6 = "FRAG2\n"
        then
          String.sub a.a_fragment 6
            (String.length a.a_fragment - 6)
        else hex_decode a.a_fragment
      in
      match
        (Marshal.from_string raw 0 : int * Obj_encode.fragment)
      with
      | (2, fr) -> Ok (fr, None)
      | _ ->
          (* stale/corrupt fragment self-heals from section *)
          if a.a_section <> "" then from_section ()
          else Error "fragment version mismatch"
    with _ ->
      if a.a_section <> "" then from_section ()
      else Error "fragment decode failed"
  else if a.a_section <> "" then
    match Obj_encode.encode_fragment_string a.a_section with
    | Ok fr ->
        Ok
          ( fr,
            Some
              { a with
                a_fragment = fragment_string_of_fragment fr } )
    | Error rj -> Error rj.Obj_encode.rj_why
  else Error "fragment missing and section not fetched"

let render_text_parts parts =
  let buf = Buffer.create 65536 in
  Buffer.add_string buf parts.sp_prefix;
  List.iter
    (fun (_, part) ->
       Buffer.add_string buf
         (match part with
          | New_section sec -> sec.Emit_asm.sec_text
          | Cached_section a -> a.a_section))
    parts.sp_parts;
  Buffer.add_string buf parts.sp_suffix;
  Buffer.contents buf

(* Returns (result, backfilled entries whose fragment was
   re-encoded from section text and should be stored). *)
(* Decoded fragments and text encodings repeat across units in
   a batch (shared sections, identical prefix/suffix); both are
   pure functions of content, so cache by key/digest in-process.
   Cleared wholesale past a bound rather than LRU-tracked. *)
let decoded_frag_cache : (string, Obj_encode.fragment) Hashtbl.t =
  Hashtbl.create 1024

let decoded_frag_cache_bytes = ref 0

let decoded_frag_put key fr =
  if !decoded_frag_cache_bytes > cache_budget_bytes then begin
    Hashtbl.clear decoded_frag_cache;
    decoded_frag_cache_bytes := 0
  end;
  decoded_frag_cache_bytes :=
    !decoded_frag_cache_bytes + fragment_bytes fr;
  Hashtbl.replace decoded_frag_cache key fr

(* (payload, structure) digests by fragment content key: the
   same key recurs across units in a batch, and digesting
   ~1MB of payload + marshaling structure per unit was most
   of the patch path's remaining render cost.  Keyed by the
   content address, but the digest is of the actual fragment
   in hand, so a same-key overwrite with different payload
   still digests differently on first sight in this process;
   across processes the layout digest comparison catches it. *)
let frag_digest_cache :
    (string, Obj_encode.fragment * (string * string)) Hashtbl.t =
  Hashtbl.create 1024

let frag_digest_cache_bytes = ref 0

(* Collect the encoded fragments for [parts] in order
   (prefix, functions, suffix) without merging.  Returns
   (result, backfilled entries). *)
let collect_obj_fragments parts =
  let backfill = ref [] in
  let frag_of_text = encode_text_memo in
  let rec collect acc = function
    | [] -> Ok (List.rev acc)
    | (_, New_section sec) :: rest ->
        (match frag_of_text sec.Emit_asm.sec_text with
         | Ok fr -> collect (fr :: acc) rest
         | Error rj -> Error rj.Obj_encode.rj_why)
    | (_, Cached_section a) :: rest ->
        (match Hashtbl.find_opt decoded_frag_cache a.a_key with
         | Some fr -> collect (fr :: acc) rest
         | None ->
             (match fragment_of_entry a with
              | Ok (fr, back) ->
                  decoded_frag_put a.a_key fr;
                  (match back with
                   | Some e -> backfill := e :: !backfill
                   | None -> ());
                  collect (fr :: acc) rest
              | Error why -> Error why))
  in
  let prof = Sys.getenv_opt "SA_DEFCACHE_PROFILE" <> None in
  let t0 = Unix.gettimeofday () in
  let pre = frag_of_text parts.sp_prefix in
  let mids = collect [] parts.sp_parts in
  let suf = frag_of_text parts.sp_suffix in
  if prof then
    Printf.eprintf "[defcache-prof] frag-decode %.3fs\n%!"
      (Unix.gettimeofday () -. t0);
  let result =
    match (pre, mids, suf) with
    | Ok pre, Ok mids, Ok suf -> Ok (pre :: mids @ [ suf ])
    | Error rj, _, _ -> Error rj.Obj_encode.rj_why
    | _, Error why, _ -> Error why
    | _, _, Error rj -> Error rj.Obj_encode.rj_why
  in
  (result, !backfill)

let render_obj_parts parts =
  let prof = Sys.getenv_opt "SA_DEFCACHE_PROFILE" <> None in
  let t0 = Unix.gettimeofday () in
  let (collected, backfill) = collect_obj_fragments parts in
  let result =
    match collected with
    | Error why -> Error why
    | Ok frags ->
        (match Obj_encode.merge_fragments frags with
         | Ok bytes ->
             if prof then
               Printf.eprintf "[defcache-prof] frag-merge+elf %.3fs\n%!"
                 (Unix.gettimeofday () -. t0);
             Ok bytes
         | Error rj -> Error rj.Obj_encode.rj_why)
  in
  (result, backfill)

type hot_record = {
  hot_source_digest : string;
  hot_envtag : string;
  hot_defs : int;
  hot_funcs : int;
  hot_prefix : string;
  hot_suffix : string;
  hot_keys : (string * string) list; (* func name, section key, emit order *)
}

let assemble_asm_slow (type a) (module S : STORE with type t = a) ~(store : a) ~close_store ~dir:_ ~source ~envtag
    ~unit_id ~hot_meta_key ~source_digest ~load_source ~verify
    ~obj ~seed_fragments ~store_hot ~prev_obj ~allow_patch
    ~version_ok =
  let prof = Sys.getenv_opt "SA_DEFCACHE_PROFILE" <> None in
  let t_prof = ref (Unix.gettimeofday ()) in
  let mark label =
    if prof then begin
      let now = Unix.gettimeofday () in
      Printf.eprintf "[defcache-prof] %s %.3fs\n%!" label (now -. !t_prof);
      t_prof := now
    end
  in
  let defs = split_definitions source in
  mark "split-defs";
  (* per-unit manifest in meta: several units share one hot
     package directory without polluting each other's
     changed/closure accounting.  Manifest v2 additionally caches
     per-definition normalized hashes and edge kinds, so an
     unchanged definition is neither re-scanned for edges nor
     re-normalized for its fingerprint -- only its section hash
     (Digest over the bytes) is recomputed. *)
  let manifest_key = "asm_manifest:" ^ unit_id in
  let manifest2_key = "asm_manifest2:" ^ unit_id in
  (* v3: v2 + per-definition impure-seed scan results, and
     edges include self-edges (v2 edges dropped them, so a v2
     manifest forces one full edge rescan) *)
  let manifest3_key = "asm_manifest3:" ^ unit_id in
  (* v4: seed entries additionally carry per-function
     stack_bytes and instruction-like count, the allocation
     context an inline site-budget verdict reads from a
     stripped inner callee (est_cost) *)
  let manifest4_key = "asm_manifest4:" ^ unit_id in
  (* v5: seed entries additionally carry the exact est_cost
     captured from the last emit that parsed the body (-1 =
     unknown, text estimate stands in) *)
  let manifest5_key = "asm_manifest5:" ^ unit_id in
  let layout_key = "asm_layout:" ^ unit_id in
  (* Previous render layout for the incremental .o patch:
     (envtag, fragment keys in render order -- prefix, funcs,
     suffix).  Read before store_back overwrites it. *)
  let old_layout :
      (string * string list * (string * string) list
       * (string * int * int * int) list) option =
    if not obj || not version_ok then None
    else
      match S.get_meta store layout_key with
      | None -> None
      | Some v ->
          (try
             Some
               (unmarshal_cell v
                : string * string list * (string * string) list
                  * (string * int * int * int) list)
           with _ -> None)
  in
  let (old_hash_list, old_edge_list, old_norm_list, old_edges_v2,
       old_seed_list) :
      (string * string) list * (string * string) list
      * (string * string) list * edge list option
      * (string * bool * bool * int * int * int) list =
    let decode_edges e =
      List.map
        (fun (src, dst, k) ->
           { src; dst;
             ekind =
               (match k with
                | "inline" -> Inline
                | "const_ref" -> Const_ref
                | _ -> Call) })
        e
    in
    match
      if version_ok then S.get_meta store manifest5_key else None
    with
    | Some v ->
        (try
           let (h, e, n, seeds) :
               (string * string) list
               * (string * string * string) list
               * (string * string) list
               * (string * bool * bool * int * int * int) list =
             unmarshal_cell v
           in
           (h, List.map (fun (a, b, _) -> (a, b)) e, n,
            Some (decode_edges e), seeds)
         with _ -> ([], [], [], None, []))
    | None ->
        (match (if version_ok then S.get_meta store manifest4_key else None) with
         | Some v ->
             (try
                let (h, e, n, seeds) :
                    (string * string) list
                    * (string * string * string) list
                    * (string * string) list
                    * (string * bool * bool * int * int) list =
                  unmarshal_cell v
                in
                (h, List.map (fun (a, b, _) -> (a, b)) e, n,
                 Some (decode_edges e),
                 List.map
                   (fun (a, i, u, sb, ic) -> (a, i, u, sb, ic, -1))
                   seeds)
              with _ -> ([], [], [], None, []))
         | None ->
        (match (if version_ok then S.get_meta store manifest3_key else None) with
         | Some v ->
             (try
                let (h, e, n, seeds) :
                    (string * string) list
                    * (string * string * string) list
                    * (string * string) list
                    * (string * bool * bool) list =
                  unmarshal_cell v
                in
                (* v3 seeds lack stack/inst facts: -1 forces a
                   rescan of those definitions *)
                (h, List.map (fun (a, b, _) -> (a, b)) e, n,
                 Some (decode_edges e),
                 List.map
                   (fun (a, i, u) -> (a, i, u, -1, -1, -1))
                   seeds)
              with _ -> ([], [], [], None, []))
         | None ->
        (match (if version_ok then S.get_meta store manifest2_key else None) with
         | Some v ->
             (try
                let (h, e, n) :
                    (string * string) list
                    * (string * string * string) list
                    * (string * string) list =
                  unmarshal_cell v
                in
                (* v2 edges lack self-edges: keep hashes/norm,
                   force a full edge rescan *)
                (h, List.map (fun (a, b, _) -> (a, b)) e, n,
                 None, [])
              with _ -> ([], [], [], None, []))
         | None ->
             (match (if version_ok then S.get_meta store manifest_key else None) with
              | None -> ([], [], [], None, [])
              | Some v ->
                  (try
                     let (h, e) :
                         (string * string) list
                         * (string * string) list =
                       unmarshal_cell v
                     in
                     (h, e, [], None, [])
                   with _ -> ([], [], [], None, []))))))
  in
  let old_hashes : (string, string) Hashtbl.t = Hashtbl.create 256 in
  List.iter (fun (n, h) -> Hashtbl.replace old_hashes n h) old_hash_list;
  let rev_old : (string, string list) Hashtbl.t = Hashtbl.create 256 in
  List.iter
    (fun (src, dst) ->
       let prev = try Hashtbl.find rev_old dst with Not_found -> [] in
       Hashtbl.replace rev_old dst (src :: prev))
    old_edge_list;
  let current : (string, def) Hashtbl.t = Hashtbl.create 256 in
  List.iter (fun d -> Hashtbl.replace current d.name d) defs;
  let changed =
    List.filter
      (fun d ->
         match Hashtbl.find_opt old_hashes d.name with
         | Some h -> h <> d.hash
         | None -> true)
      defs
  in
  let deleted =
    Hashtbl.fold
      (fun n _ acc -> if Hashtbl.mem current n then acc else n :: acc)
      old_hashes []
  in
  let added =
    List.filter (fun d -> not (Hashtbl.mem old_hashes d.name)) defs
  in
  (* Edge extraction is a token scan of every section; reuse the
     stored edges of unchanged definitions when the definition
     name set is unchanged (extraction depends on that set), and
     scan only changed definitions. *)
  mark "manifest";
  let edges =
    match old_edges_v2 with
    | Some old_edges when added = [] && deleted = [] ->
        let changed_set : (string, unit) Hashtbl.t =
          Hashtbl.create 64
        in
        List.iter
          (fun d -> Hashtbl.replace changed_set d.name ()) changed;
        List.filter
          (fun e -> not (Hashtbl.mem changed_set e.src)) old_edges
        @ extract_edges_gen defs (Some changed_set)
    | _ -> extract_edges defs
  in
  let rev_new : (string, string list) Hashtbl.t = Hashtbl.create 256 in
  List.iter
    (fun e ->
       let prev = try Hashtbl.find rev_new e.dst with Not_found -> [] in
       Hashtbl.replace rev_new e.dst (e.src :: prev))
    edges;
  let in_closure : (string, unit) Hashtbl.t = Hashtbl.create 256 in
  let frontier = ref (List.map (fun d -> d.name) changed @ deleted) in
  List.iter (fun n -> Hashtbl.replace in_closure n ()) !frontier;
  while !frontier <> [] do
    let from_store =
      List.concat_map
        (fun n -> try Hashtbl.find rev_old n with Not_found -> [])
        !frontier
    in
    let from_new =
      List.concat_map
        (fun n -> try Hashtbl.find rev_new n with Not_found -> [])
        !frontier
    in
    let next = ref [] in
    List.iter
      (fun n ->
         if not (Hashtbl.mem in_closure n) then begin
           Hashtbl.replace in_closure n ();
           next := n :: !next
         end)
      (from_store @ from_new);
    frontier := !next
  done;
  mark "split+edges+closure";
  let regalloc_on =
    match Sys.getenv_opt "SA_REGALLOC" with
    | Some ("1" | "true") -> true
    | _ -> false
  in
  let zero_elide_on =
    Sys.getenv_opt "SA_ZERO_ELIDE" = Some "1"
  in
  (* Skeleton eligibility: every top-level form is one the
     splitter understands exactly (@const/@extern/@name(...)
     functions/preamble).  @export/@test/@import/macro directives
     land in Other and keep the whole-module parse path, as do
     duplicate names (splitter #n suffixes) and the density
     regimes whose suffix facts are not spliced. *)
  let header_line d =
    match String.index_from_opt d.dsrc d.doff '\n' with
    | Some i when i < d.doff + d.dlen ->
        String.sub d.dsrc d.doff (i - d.doff)
    | _ -> String.sub d.dsrc d.doff d.dlen
  in
  let header_has_body d =
    let h = header_line d in
    let n = String.length h in
    let i = ref (n - 1) in
    while !i >= 0 && (h.[!i] = ' ' || h.[!i] = '\t' || h.[!i] = '\r')
    do decr i done;
    !i >= 0 && h.[!i] = ':'
  in
  let skeleton_eligible =
    (not regalloc_on) && (not zero_elide_on)
    && List.for_all
         (fun d ->
            d.kind <> Other
            && not (String.contains d.name '#')
            && not
                 (let h = header_line d in
                  List.exists
                    (fun pre ->
                       String.length h >= String.length pre
                       && String.sub h 0 (String.length pre) = pre)
                    [ "@export "; "@test "; "@ffi_wrapper ";
                      "@gpu " ]))
         defs
  in
  (* Whole-module parse is lazy: on the skeleton splice path it
     never runs.  Unchanged definitions are trusted by hash --
     they were parsed and verified when their section was stored
     under this envtag; only the emit closure (plus small inline
     callees) is parsed and verified, in a skeleton module
     carrying every signature/const/extern verbatim. *)
  let m_full : Syntax.module_ option ref = ref None in
  let load_full () =
    match !m_full with
    | Some m -> m
    | None ->
        let m = load_source source in
        ignore (verify m);
        m_full := Some m;
        m
  in
  let (func_order, has_test, dup_func) =
    if skeleton_eligible then
      ( List.filter_map
          (fun d ->
             if d.kind = Func && header_has_body d then Some d.name
             else None)
          defs,
        false, false )
    else begin
      let m = load_full () in
      let order =
        List.filter_map
          (fun fs ->
             if Syntax.has_body fs
                && fs.Syntax.fkind <> Sa_types.Test_func
             then Some fs.Syntax.fname
             else None)
          m.Syntax.sigs
      in
      let dup =
        let seen = Hashtbl.create 64 in
        List.exists
          (fun n ->
             if Hashtbl.mem seen n then true
             else begin
               Hashtbl.replace seen n ();
               false
             end)
          order
      in
      ( order,
        List.exists
          (fun fs -> fs.Syntax.fkind = Sa_types.Test_func) m.Syntax.sigs,
        dup )
    end
  in
  (* Content-addressed section keys: fingerprint of envtag +
     name + own hash + allocation context (below).  A key hit
     is reusable across units -- this is the std hot package:
     seed the directory once with std/common units, later
     units splice matching sections on first compile. *)
  let fwd : (string, string list) Hashtbl.t = Hashtbl.create 256 in
  List.iter
    (fun e ->
       let prev = try Hashtbl.find fwd e.src with Not_found -> [] in
       if not (List.mem e.dst prev) then
         Hashtbl.replace fwd e.src (e.dst :: prev))
    edges;
  (* ---- allocation context (key v2) ----
     A function's section bytes depend on its own body, its
     recursive status (inline depth-2/budget), and per callee:
     the callee body only when the callee can inline (small),
     otherwise just the callee signature header and pure flag
     (call emit + pin flush).  The previous key hashed every
     transitive dependency body, so changing one large
     definition re-emitted its whole caller closure even
     though those sections were byte-identical.  Context is
     computed from text facts only (edges, headers, seed
     scan) and only in the skeleton regime, where those facts
     are exact; other regimes keep the transitive key. *)
  let max_body =
    match Sys.getenv_opt "SA_INLINE_MAX_BODY" with
    | Some v ->
        (match int_of_string_opt v with
         | Some n -> max 0 (min 512 n)
         | None -> 128)
    | None -> 128
  in
  let inst_like_count sec start slen limit =
    let insts = ref 0 in
    let i = ref start in
    let len = start + slen in
    while !i < len && !insts <= limit do
      let j =
        match String.index_from_opt sec !i '\n' with
        | Some j when j < len -> j
        | _ -> len
      in
      let a = ref !i in
      while !a < j
            && (sec.[!a] = ' ' || sec.[!a] = '\t'
                || sec.[!a] = '\r')
      do incr a done;
      if !a < j && sec.[!a] <> '#'
         && not (!a + 1 < j && sec.[!a] = '/' && sec.[!a + 1] = '/')
      then begin
        let b = ref (j - 1) in
        while !b > !a
              && (sec.[!b] = ' ' || sec.[!b] = '\t'
                  || sec.[!b] = '\r')
        do decr b done;
        let bare_label =
          sec.[!b] = ':'
          && (let ok = ref true in
              for k = !a to !b - 1 do
                if not (is_ident sec.[k]) then ok := false
              done;
              !ok)
        in
        if not bare_label then incr insts
      end;
      i := j + 1
    done;
    !insts
  in
  let small_cache : (string, bool) Hashtbl.t = Hashtbl.create 64 in
  let small_callee name =
    match Hashtbl.find_opt small_cache name with
    | Some b -> b
    | None ->
        let b =
          match Hashtbl.find_opt current name with
          | Some d when d.kind = Func && d.dlen <= 262144 ->
              inst_like_count d.dsrc d.doff d.dlen (max_body + 32)
              <= max_body + 32
          | _ -> false
        in
        Hashtbl.replace small_cache name b;
        b
  in
  (* impure seed scan, mirroring Emit_asm's pure-callee seed:
     call_indirect, native ($...$ line), or a call to a
     non-candidate/unknown sig.  A macro invocation makes the
     scan inexact (unknown): such definitions taint their
     reverse call closure and fall back to transitive keys. *)
  let candidate name =
    match Hashtbl.find_opt current name with
    | Some d -> d.kind = Func && header_has_body d
    | None -> false
  in
  let seed_scan d =
    let sec = section_of d in
    let len = String.length sec in
    let impure = ref false in
    let unknown = ref (contains_substring sec "!(") in
    let prev_word = ref "" in
    let i = ref 0 in
    while !i < len do
      let c = sec.[!i] in
      if c = '$' && (!i = 0 || sec.[!i - 1] = '\n'
                     || sec.[!i - 1] = ' '
                     || sec.[!i - 1] = '\t')
      then impure := true;
      if is_ident c then begin
        let j = ref !i in
        while !j < len && is_ident sec.[!j] do incr j done;
        let tok = String.sub sec !i (!j - !i) in
        let before = if !i = 0 then ' ' else sec.[!i - 1] in
        if tok = "call_indirect" then impure := true
        else if !prev_word = "call"
                && (before = '@' || candidate tok
                    || Hashtbl.mem current tok)
                && not (candidate tok)
        then impure := true;
        prev_word := tok;
        i := !j
      end else begin
        if c <> ' ' && c <> '\t' && c <> '\r' && c <> '@'
           && c <> '&'
        then prev_word := "";
        incr i
      end
    done;
    (* allocation context: stack_bytes mirrors emit's
       stack_areas accounting (per dst max rounded immediate
       stack_alloc up to 1MiB, summed); insts is the
       instruction-like line count.  Both feed est_cost of a
       stripped inner callee. *)
    let areas : (string, int) Hashtbl.t = Hashtbl.create 8 in
    let rec scan_alloc i =
      match
        let needle = "stack_alloc " in
        let nl = String.length needle in
        let rec find j =
          if j + nl > len then None
          else if String.sub sec j nl = needle then Some j
          else find (j + 1)
        in
        find i
      with
      | None -> ()
      | Some j ->
          let k = ref (j + 12) in
          while !k < len && sec.[!k] = ' ' do incr k done;
          let d0 = !k in
          while !k < len && sec.[!k] >= '0' && sec.[!k] <= '9'
          do incr k done;
          if !k > d0 then begin
            (match int_of_string_opt (String.sub sec d0 (!k - d0)) with
             | Some n when n > 0 && n <= 1048576 ->
                 (* dst: identifier before '=' on the same line *)
                 let eq = ref (j - 1) in
                 while !eq >= 0 && sec.[!eq] <> '\n'
                       && sec.[!eq] <> '='
                 do decr eq done;
                 if !eq >= 0 && sec.[!eq] = '=' then begin
                   let b = ref (!eq - 1) in
                   while !b >= 0
                         && (sec.[!b] = ' ' || sec.[!b] = '\t')
                   do decr b done;
                   let a = ref !b in
                   while !a >= 0 && is_ident sec.[!a] do decr a done;
                   let dst = String.sub sec (!a + 1) (!b - !a) in
                   let sz = ((n + 15) / 16) * 16 in
                   (match Hashtbl.find_opt areas dst with
                    | Some old when old >= sz -> ()
                    | _ -> Hashtbl.replace areas dst sz)
                 end
             | _ -> ())
          end;
          scan_alloc (j + 12)
    in
    scan_alloc 0;
    let stack_bytes =
      Hashtbl.fold (fun _ sz acc -> acc + sz) areas 0
    in
    let insts =
      inst_like_count d.dsrc d.doff d.dlen 1000000
    in
    (!impure, !unknown, stack_bytes, insts)
  in
  let old_seeds :
      (string, bool * bool * int * int * int) Hashtbl.t =
    Hashtbl.create 256
  in
  List.iter
    (fun (n, i, u, sb, ic, est) ->
       Hashtbl.replace old_seeds n (i, u, sb, ic, est))
    old_seed_list;
  let est_exact : (string, int) Hashtbl.t = Hashtbl.create 64 in
  let seed_entries =
    List.filter_map
      (fun d ->
         if d.kind <> Func || not (header_has_body d) then None
         else
           let (imp, unk, sb, ic, est) =
             match
               ( Hashtbl.find_opt old_hashes d.name,
                 Hashtbl.find_opt old_seeds d.name )
             with
             | Some oh, Some ((_, _, sb, _, _) as s)
               when oh = d.hash && sb >= 0 -> s
             | _ ->
                 let (i, u, sb, ic) = seed_scan d in
                 (i, u, sb, ic, -1)
           in
           let est =
             if est >= 0 then est
             else
               match Hashtbl.find_opt est_by_hash d.hash with
               | Some e -> e
               | None -> -1
           in
           Some (d.name, imp, unk, sb, ic, est))
      defs
  in
  let call_fwd_ctx : (string, string list) Hashtbl.t =
    Hashtbl.create 256
  in
  let rev_call_ctx : (string, string list) Hashtbl.t =
    Hashtbl.create 256
  in
  List.iter
    (fun e ->
       if e.ekind = Call then begin
         let prev =
           try Hashtbl.find call_fwd_ctx e.src
           with Not_found -> []
         in
         if not (List.mem e.dst prev) then
           Hashtbl.replace call_fwd_ctx e.src (e.dst :: prev);
         let prev =
           try Hashtbl.find rev_call_ctx e.dst
           with Not_found -> []
         in
         if not (List.mem e.src prev) then
           Hashtbl.replace rev_call_ctx e.dst (e.src :: prev)
       end)
    edges;
  let propagate seeds =
    let set : (string, unit) Hashtbl.t = Hashtbl.create 64 in
    let queue = ref [] in
    List.iter
      (fun n ->
         if not (Hashtbl.mem set n) then begin
           Hashtbl.replace set n ();
           queue := n :: !queue
         end)
      seeds;
    while !queue <> [] do
      let n = List.hd !queue in
      queue := List.tl !queue;
      List.iter
        (fun c ->
           if not (Hashtbl.mem set c) then begin
             Hashtbl.replace set c ();
             queue := c :: !queue
           end)
        (try Hashtbl.find rev_call_ctx n with Not_found -> [])
    done;
    set
  in
  let impure_set =
    propagate
      (List.filter_map
         (fun (n, imp, unk, _, _, _) ->
            if imp || unk then Some n else None)
         seed_entries)
  in
  let tainted_set =
    propagate
      (List.filter_map
         (fun (n, _, unk, _, _, _) -> if unk then Some n else None)
         seed_entries)
  in
  (* recursive = nontrivial SCC / self-edge over call edges *)
  let recursive_set : (string, unit) Hashtbl.t =
    Hashtbl.create 16
  in
  begin
    let visited : (string, unit) Hashtbl.t = Hashtbl.create 64 in
    let order = ref [] in
    List.iter
      (fun start ->
         if not (Hashtbl.mem visited start) then begin
           let stack = ref [ (start, false) ] in
           while !stack <> [] do
             match !stack with
             | [] -> ()
             | (n, expanded) :: rest ->
                 stack := rest;
                 if expanded then order := n :: !order
                 else if not (Hashtbl.mem visited n) then begin
                   Hashtbl.replace visited n ();
                   stack := (n, true) :: !stack;
                   List.iter
                     (fun c ->
                        if Hashtbl.mem current c then
                          stack := (c, false) :: !stack)
                     (try Hashtbl.find call_fwd_ctx n
                      with Not_found -> [])
                 end
           done
         end)
      func_order;
    let comp : (string, unit) Hashtbl.t = Hashtbl.create 64 in
    List.iter
      (fun start ->
         if not (Hashtbl.mem comp start) then begin
           let members = ref [] in
           let stack = ref [ start ] in
           Hashtbl.replace comp start ();
           while !stack <> [] do
             match !stack with
             | [] -> ()
             | n :: rest ->
                 stack := rest;
                 members := n :: !members;
                 List.iter
                   (fun c ->
                      if Hashtbl.mem current c
                         && not (Hashtbl.mem comp c)
                      then begin
                        Hashtbl.replace comp c ();
                        stack := c :: !stack
                      end)
                   (try Hashtbl.find rev_call_ctx n
                    with Not_found -> [])
           done;
           match !members with
           | [ single ] ->
               if
                 List.mem single
                   (try Hashtbl.find call_fwd_ctx single
                    with Not_found -> [])
               then Hashtbl.replace recursive_set single ()
           | _ ->
               List.iter
                 (fun n -> Hashtbl.replace recursive_set n ())
                 !members
         end)
      !order
  end;
  let fwd_edges : (string, (string * edge_kind) list) Hashtbl.t =
    Hashtbl.create 256
  in
  List.iter
    (fun e ->
       let prev =
         try Hashtbl.find fwd_edges e.src with Not_found -> []
       in
       if not (List.mem (e.dst, e.ekind) prev) then
         Hashtbl.replace fwd_edges e.src ((e.dst, e.ekind) :: prev))
    edges;
  (* Const identity is content, not name: frontends renumber
     SLA_STR_N per unit, and the emit regime already labels
     consts by content hash (COMDAT), so a caller section is
     byte-identical across units when only const numbering
     differs.  Normalize const names out of definition text
     before hashing for fingerprints. *)
  let const_content : (string, string) Hashtbl.t = Hashtbl.create 64 in
  List.iter
    (fun d ->
       if d.kind = Const then begin
         let (off, len) =
           match String.index_from_opt d.dsrc d.doff '=' with
           | Some i when i < d.doff + d.dlen ->
               (i, d.doff + d.dlen - i)
           | _ -> (d.doff, d.dlen)
         in
         Hashtbl.replace const_content d.name
           (Digest.to_hex (Digest.substring d.dsrc off len))
       end)
    defs;
  let norm_cache : (string, string) Hashtbl.t = Hashtbl.create 256 in
  List.iter
    (fun (n, h) ->
       (* cached normalized hash is valid only for the exact
          section it was computed from *)
       match (Hashtbl.find_opt old_hashes n, Hashtbl.find_opt current n) with
       | Some oh, Some d when oh = d.hash ->
           Hashtbl.replace norm_cache n h
       | _ -> ())
    old_norm_list;
  let normalized_own_hash d =
    match Hashtbl.find_opt norm_cache d.name with
    | Some h -> h
    | None ->
    let h =
    if d.kind = Const then
      try Hashtbl.find const_content d.name with Not_found -> d.hash
    else begin
      (* canonicalize frontend-generated names whose numbering
         is unit-global: sla_tNNNN temps and L_..._NNNN labels.
         Renaming preserves def-use structure; spliced sections
         keep their own local labels, so reuse stays sound *)
      let sec = section_of d in
      let n = String.length sec in
      let buf = Buffer.create n in
      let canon : (string, string) Hashtbl.t = Hashtbl.create 64 in
      let canon_count = ref 0 in
      let canonical tok =
        match Hashtbl.find_opt canon tok with
        | Some c -> c
        | None ->
            incr canon_count;
            let c = "v" ^ string_of_int !canon_count in
            Hashtbl.replace canon tok c;
            c
      in
      let is_digit c = c >= '0' && c <= '9' in
      let generated tok =
        let len = String.length tok in
        (len > 5 && String.sub tok 0 5 = "sla_t"
         && is_digit tok.[5])
        || (len > 2 && String.sub tok 0 2 = "L_"
            && is_digit tok.[len - 1]
            && (try
                  let i = String.rindex tok '_' in
                  i > 2
                  && (let rec alldig j =
                        j >= len || (is_digit tok.[j] && alldig (j + 1))
                      in
                      alldig (i + 1))
                with Not_found -> false))
      in
      let i = ref 0 in
      while !i < n do
        if is_ident sec.[!i] then begin
          let j = ref !i in
          while !j < n && is_ident sec.[!j] do incr j done;
          let tok = String.sub sec !i (!j - !i) in
          (match Hashtbl.find_opt const_content tok with
           | Some h -> Buffer.add_string buf ("K" ^ h)
           | None ->
               if generated tok then
                 Buffer.add_string buf (canonical tok)
               else Buffer.add_string buf tok);
          i := !j
        end else begin
          Buffer.add_char buf sec.[!i];
          incr i
        end
      done;
      hash_of (Buffer.contents buf)
    end
    in
    Hashtbl.replace norm_cache d.name h;
    h
  in
  (* est_cost per function from text facts ONLY, mirroring
     Inline_asm.est_cost (insts + params + 8 + stack/64);
     params counted from the header line.  Capped at 1025:
     site-budget verdicts only distinguish up to the 384
     inner cap and the 1024 added cap.
     Expert P0 attribution (2026-12-24): the 29 B0 conflicts /
     19 inconsistent .o were state-dependent emit inputs --
     a captured exact est (manifest/est_by_hash, present only
     after a previous emit of that unit) replaced the text
     estimate in est_override, flipping inline site-budget
     verdicts under an unchanged key (small-callee est was
     not in the key at all; large-callee key recorded
     exact-or-unk, not the value emit actually read).
     Cache-on vs fresh-full can only byte-match if emit is a
     pure function of source text + key, so exact capture no
     longer feeds est_of, every def-cache emit path receives
     the same text-derived est/pure/recursive overrides, and
     ctx5 keys record the est/pure/stack facts emit reads. *)
  let est_of : (string, int) Hashtbl.t = Hashtbl.create 256 in
  List.iter
    (fun (n, _, _, sb, ic, _est_exact_ignored) ->
       let params =
         match Hashtbl.find_opt current n with
         | Some d ->
             let h = header_line d in
             (match
                ( String.index_opt h '(',
                  String.rindex_opt h ')' )
              with
              | Some a, Some b when b > a + 1 ->
                  1
                  + String.fold_left
                      (fun acc c -> if c = ',' then acc + 1 else acc)
                      0 (String.sub h a (b - a))
              | _ -> 0)
         | None -> 0
       in
       Hashtbl.replace est_of n
         (min 1025 (ic + params + 8 + sb / 64)))
    seed_entries;
  let sb_of : (string, int) Hashtbl.t = Hashtbl.create 256 in
  List.iter
    (fun (n, _, _, sb, _, _) -> Hashtbl.replace sb_of n sb)
    seed_entries;
  let pure_of dst =
    candidate dst && not (Hashtbl.mem impure_set dst)
  in
  (* text-derived pure set handed to every emit path *)
  let pure_text : (string, unit) Hashtbl.t = Hashtbl.create 256 in
  List.iter
    (fun n -> if pure_of n then Hashtbl.replace pure_text n ())
    func_order;
  let fp_memo : (string, string) Hashtbl.t = Hashtbl.create 256 in
  let fp_visiting : (string, unit) Hashtbl.t = Hashtbl.create 64 in
  let rec fingerprint name =
    match Hashtbl.find_opt fp_memo name with
    | Some fp -> fp
    | None ->
        let own =
          match Hashtbl.find_opt current name with
          | Some d -> normalized_own_hash d
          | None -> "absent"
        in
        if Hashtbl.mem fp_visiting name then
          (* cycle back-edge: own hash stands in; a change to any
             cycle member still changes every member fingerprint
             through the non-back edges *)
          hash_of ("cycle:" ^ name ^ ":" ^ own)
        else begin
          Hashtbl.replace fp_visiting name ();
          let dep_fps =
            if not skeleton_eligible then
              let deps =
                try Hashtbl.find fwd name with Not_found -> []
              in
              List.sort compare
                (List.map
                   (fun d -> d ^ "=" ^ fingerprint d)
                   deps)
            else
              let deps =
                try Hashtbl.find fwd_edges name
                with Not_found -> []
              in
              ("rec="
               ^ (if Hashtbl.mem recursive_set name then "1"
                  else "0"))
              :: List.sort compare
                   (List.map
                      (fun (dst, ekind) ->
                         match ekind with
                         | Const_ref ->
                             "const:" ^ dst ^ "="
                             ^ (match
                                  Hashtbl.find_opt
                                    const_content dst
                                with
                                | Some h -> h
                                | None -> "absent")
                         | Call | Inline ->
                             (match Hashtbl.find_opt current dst with
                              | None -> "ext:" ^ dst
                              | Some dd ->
                                  let est_s =
                                    match
                                      Hashtbl.find_opt est_of dst
                                    with
                                    | Some e -> string_of_int e
                                    | None -> "unk"
                                  in
                                  let pure_s =
                                    if pure_of dst then "1" else "0"
                                  in
                                  if small_callee dst
                                     || Hashtbl.mem tainted_set dst
                                  then
                                    "inl:" ^ dst ^ "="
                                    ^ fingerprint dst
                                    ^ ":pure=" ^ pure_s
                                    ^ ":est=" ^ est_s
                                  else
                                    "call:" ^ dst ^ "="
                                    ^ hash_of (header_line dd)
                                    ^ ":pure=" ^ pure_s
                                    ^ ":est=" ^ est_s
                                    ^ ":sb="
                                    ^ (match
                                         Hashtbl.find_opt sb_of dst
                                       with
                                       | Some sb ->
                                           string_of_int
                                             (max 16
                                                (min 1048576 sb))
                                       | None -> "unk")))
                      deps)
          in
          Hashtbl.remove fp_visiting name;
          let fp =
            hash_of
              (String.concat "\n"
                 (envtag :: "ctx5" :: name :: own :: dep_fps))
          in
          Hashtbl.replace fp_memo name fp;
          fp
        end
  in
  let key_of name =
    try fingerprint name
    with Stack_overflow ->
      hash_of
        (envtag ^ ":deep:" ^ name ^ ":"
         ^ String.concat ","
             (List.sort compare
                (List.map (fun d -> d.name ^ "=" ^ d.hash) defs)))
  in
  mark "fingerprint";
  let func_keys = List.map (fun n -> (n, key_of n)) func_order in
  (* Touch/checkout-refresh: no definition changed and the
     previous render layout keys match, so the live .o already
     represents this source exactly -- patch nothing, skip
     skeleton/emit/render entirely. *)
  let unchanged_patch =
    if allow_patch && changed = [] && deleted = [] then
      match old_layout with
      | Some (old_env, old_keys, _, _)
        when old_env = envtag
             && List.length old_keys = List.length func_keys + 2
             && List.for_all2
                  (fun (_, k) ok -> k = ok)
                  func_keys
                  (List.filteri
                     (fun i _ ->
                        i >= 1 && i <= List.length func_keys)
                     old_keys) ->
          Some
            ( Patch_out ([], []),
              { asm_store_name = S.name;
                asm_defs = List.length defs;
                asm_funcs = List.length func_order;
                asm_changed = 0; asm_closure = 0;
                asm_reused = List.length func_order;
                asm_full = false; asm_reason = "digest-skip" } )
      | _ -> None
    else None
  in
  match unchanged_patch with
  | Some r -> close_store (); r
  | None ->
  let cached : (string, asm_entry) Hashtbl.t = Hashtbl.create 64 in
  List.iter
    (fun a -> Hashtbl.replace cached a.a_name a)
    ((if obj then S.fetch_asm_obj else S.fetch_asm)
       store (List.map snd func_keys));
  (* emit exactly the functions with no content-addressed hit;
     a hit outside the invalidation closure is the common case,
     a hit inside it is a revert / std-package section whose
     dependency fingerprint already matches *)
  let emit_names =
    List.filter_map
      (fun (n, k) ->
         match Hashtbl.find_opt cached n with
         | Some a when a.a_key = k -> None
         | _ -> Some n)
      func_keys
  in
  let emit_set : (string, unit) Hashtbl.t = Hashtbl.create 64 in
  List.iter (fun n -> Hashtbl.replace emit_set n ()) emit_names;
  let reused_names =
    List.filter (fun n -> not (Hashtbl.mem emit_set n)) func_order
  in
  (* obj upgrade path: a reused entry with no stored fragment
     and no section text (duck obj fetch) needs its section
     fetched once so render can encode + backfill the fragment *)
  if obj then begin
    let missing =
      List.filter_map
        (fun n ->
           let a = Hashtbl.find cached n in
           if a.a_fragment = "" && a.a_section = "" then
             Some a.a_key
           else None)
        reused_names
    in
    if missing <> [] then
      List.iter
        (fun a -> Hashtbl.replace cached a.a_name a)
        (S.fetch_asm store missing)
  end;
  mark "fetch";
  let full_reason =
    if has_test then Some "test-funcs"
    else if dup_func then Some "duplicate-func-names"
    else if regalloc_on then Some "regalloc-density"
    else if reused_names = [] then Some "no-section-hits"
    else None
  in
  let store_back ?hot ?layout new_entries =
    (* layout: prefix/suffix fragments ride the section store
       under their text hash so a later patch can fetch the
       exact fragments that produced the previous .o *)
    let layout_entries =
      match layout with
      | None -> []
      | Some (prefix, suffix, _keys, _digests, _secs) ->
          (* fragment only (no section text: suffix text is
             ~MB per unit and journaled per store), and only
             when the store does not already hold that key --
             re-storing an identical suffix fragment per unit
             per round ballooned the duck journal by ~1.4MB
             per unit (measured 2026-12-24) *)
          let present =
            let tbl : (string, unit) Hashtbl.t = Hashtbl.create 4 in
            (try
               List.iter
                 (fun a -> Hashtbl.replace tbl a.a_key ())
                 (S.fetch_asm_obj store
                    [ hash_of prefix; hash_of suffix ])
             with _ -> ());
            tbl
          in
          List.filter_map
            (fun (name, text) ->
               if Hashtbl.mem present (hash_of text) then None
               else
                 let frag = fragment_string_of_text text in
                 if frag = "" then None
                 else
                   Some
                     { a_key = hash_of text; a_name = name;
                       a_hash = hash_of text; a_section = "";
                       a_texts = []; a_panics = []; a_impure = true;
                       a_fragment = frag })
            [ ("__dc_prefix__", prefix); ("__dc_suffix__", suffix) ]
    in
    let new_entries = new_entries @ layout_entries in
    S.store_asm store new_entries ~deleted;
    let manifest2 =
      ( List.map (fun d -> (d.name, d.hash)) defs,
        List.map
          (fun e -> (e.src, e.dst, edge_kind_name e.ekind)) edges,
        Hashtbl.fold (fun n h acc -> (n, h) :: acc) norm_cache [] )
    in
    (* Manifest v1-v4 are no longer written; v5 is a superset
       and the reader prefers it.  v2 used to be written for
       downgrade, but the whole manifest was journaled per
       unit per round (measured 27.6KB of the 179KB/unit-round
       journal growth), and a downgraded binary's envtag
       differs anyway, forcing a full emit where a stale or
       absent v2 costs only changed-set precision, never
       correctness (fingerprint keys guard reuse).
       SA_DEFCACHE_MANIFEST2=1 restores the downgrade write.
       Stale v1-v4 rows are pruned at eviction time. *)
    let (mh, me, mn) = manifest2 in
    let kvs =
      [ (sa_version_meta_key, Sa_version.cache_tag);
        (sa_version_unit_key unit_id, Sa_version.cache_tag) ]
      @ (if Sys.getenv_opt "SA_DEFCACHE_MANIFEST2" = Some "1"
         then [ (manifest2_key, marshal_cell manifest2) ]
         else [])
      @ [
        ( manifest5_key,
          marshal_cell
            ( mh, me, mn,
              List.map
                (fun ((n, i, u, sb, ic, _est) as e) ->
                   match Hashtbl.find_opt est_exact n with
                   | Some x -> (n, i, u, sb, ic, x)
                   | None -> e)
                seed_entries ) ) ]
    in
    let kvs =
      match layout with
      | Some (_, _, keys, digests, secs) ->
          (layout_key, marshal_cell (envtag, keys, digests, secs))
          :: kvs
      | _ -> kvs
    in
    let kvs =
      match hot with
      | Some (prefix, suffix)
        when store_hot
             && String.length prefix + String.length suffix <= 4194304 ->
          let r =
            { hot_source_digest = source_digest;
              hot_envtag = envtag;
              hot_defs = List.length defs;
              hot_funcs = List.length func_order;
              hot_prefix = prefix;
              hot_suffix = suffix;
              hot_keys = func_keys }
          in
          (hot_meta_key, marshal_cell r) :: kvs
      | _ -> kvs
    in
    S.set_meta store kvs
  in
  (* Pin-clobber seed of one parsed function, mirroring
     Emit_asm's pure-callee classification exactly: a candidate
     (Normal/Exported with body) is seeded impure by a
     call_indirect, a native, or a call to a non-candidate /
     unknown sig. *)
  let impure_seed_of m fs =
    let candidate fs =
      Syntax.has_body fs
      && (fs.Syntax.fkind = Sa_types.Normal
          || fs.Syntax.fkind = Sa_types.Exported)
    in
    if not (candidate fs) then true
    else begin
      let (lo, hi) = Syntax.func_range m fs in
      let seed = ref false in
      for i = lo to hi - 1 do
        match m.Syntax.insts.(i).Syntax.body with
        | Syntax.Call_indirect _ | Syntax.Native _ -> seed := true
        | Syntax.Call { func; _ } ->
            (match Syntax.find_sig m func with
             | Some cs when candidate cs -> ()
             | _ -> seed := true)
        | _ -> ()
      done;
      !seed
    end
  in
  let seed_map_of m =
    let t : (string, bool) Hashtbl.t = Hashtbl.create 64 in
    List.iter
      (fun fs ->
         if Syntax.has_body fs then
           Hashtbl.replace t fs.Syntax.fname (impure_seed_of m fs))
      m.Syntax.sigs;
    t
  in
  let entry_of_section seeds sec =
    { a_key = key_of sec.Emit_asm.sec_name;
      a_name = sec.Emit_asm.sec_name;
      a_hash =
        (match Hashtbl.find_opt current sec.Emit_asm.sec_name with
         | Some d -> d.hash
         | None -> hash_of sec.Emit_asm.sec_text);
      a_section = sec.Emit_asm.sec_text;
      a_texts = sec.Emit_asm.sec_texts;
      a_panics = sec.Emit_asm.sec_panics;
      a_impure =
        (match Hashtbl.find_opt seeds sec.Emit_asm.sec_name with
         | Some b -> b
         | None -> true);
      a_fragment =
        (if obj || seed_fragments then
           fragment_string_of_text sec.Emit_asm.sec_text
         else "") }
  in
  (* Render parts in the requested mode, store new + backfilled
     entries, close.  Obj render failure falls back to the .s
     text (caller encodes / shells to as), never a partial .o. *)
  let finish_parts ?hot parts new_entries st =
    if not obj then begin
      store_back ?hot new_entries;
      close_store ();
      (Text_out (render_text_parts parts), st)
    end else
      match collect_obj_fragments parts with
      | (Ok frags, backfill) ->
          let part_key (name, part) =
            match part with
            | Cached_section a -> a.a_key
            | New_section _ -> key_of name
          in
          let new_keys =
            hash_of parts.sp_prefix
            :: List.map part_key parts.sp_parts
            @ [ hash_of parts.sp_suffix ]
          in
          (* Incremental .o patch: structure-identical fragments
             patch into the previous .o, skipping merge+ELF.
             Any doubt falls through to the full merge. *)
          (* payload digest per fragment: a content-addressed
             key does not guarantee the stored fragment payload
             is the one in the previous .o (another unit may
             have overwritten the same key with a section whose
             stack layout differs -- the known cross-module
             reuse caveat), so changed-ness for patching is
             judged on payload bytes, not keys *)
          let frag_digest fr =
            let payload_digest =
              hash_of
                (String.concat "\x00"
                   (List.map
                      (fun (name, _t, _f, _g, _a, _p, payload) ->
                         name ^ ":" ^ string_of_int
                           (String.length payload) ^ ":" ^ payload)
                      fr.Obj_encode.fr_sections))
            in
            (* structure digest: everything build_elf reads
               besides payload bytes and reloc addends.  The
               previous .o was built from the layout fragments,
               so patching is only sound when every fragment's
               structure still matches the layout's. *)
            let structure_digest =
              hash_of
                (Marshal.to_string
                   ( List.map
                       (fun (n, t, f, g, a, p, pay) ->
                          (n, t, f, g, a, p, String.length pay))
                       fr.Obj_encode.fr_sections,
                     fr.Obj_encode.fr_labels,
                     fr.Obj_encode.fr_globals,
                     List.sort compare fr.Obj_encode.fr_hidden,
                     List.sort compare fr.Obj_encode.fr_types,
                     fr.Obj_encode.fr_aliases,
                     List.map
                       (fun (sec, off, ty, lab, _) ->
                          (sec, off, ty, lab))
                       fr.Obj_encode.fr_relocs,
                     fr.Obj_encode.fr_fixups,
                     fr.Obj_encode.fr_aligns,
                     fr.Obj_encode.fr_referenced,
                     fr.Obj_encode.fr_seq )
                   [])
            in
            (payload_digest, structure_digest)
          in
          let digest_of key fr =
            match Hashtbl.find_opt frag_digest_cache key with
            | Some (cached_fr, d) when cached_fr == fr -> d
            | _ ->
                if !frag_digest_cache_bytes > cache_budget_bytes
                then begin
                  Hashtbl.clear frag_digest_cache;
                  frag_digest_cache_bytes := 0
                end;
                let d = frag_digest fr in
                frag_digest_cache_bytes :=
                  !frag_digest_cache_bytes + fragment_bytes fr;
                Hashtbl.replace frag_digest_cache key (fr, d);
                d
          in
          (* Patch fast path: a position whose key is unchanged
             keeps the previous .o bytes untouched, so its
             payload/structure digests are the layout's by
             construction -- hashing every fragment payload
             (the whole .text) and fetching/decoding every old
             fragment per changed unit was the obj-render
             slope.  Only key-changed positions pay digest +
             old-fragment fetch.  If the patch is declined and
             a full merge runs, digests are recomputed for the
             stored layout below, so the layout invariant
             (digest describes the fragment that produced the
             .o) holds either way. *)
          let layout_match =
            match old_layout with
            | Some (old_env, old_keys, old_digests, _)
              when allow_patch && old_env = envtag
                   && List.length old_keys = List.length new_keys
                   && List.length old_digests
                      = List.length new_keys ->
                Some (old_keys, old_digests)
            | _ -> None
          in
          let new_digests =
            match layout_match with
            | Some (old_keys, old_digests) ->
                List.map2
                  (fun (ok, od) (nk, fr) ->
                     if ok = nk then od else digest_of nk fr)
                  (List.combine old_keys old_digests)
                  (List.combine new_keys frags)
            | None -> List.map2 digest_of new_keys frags
          in
          let patched =
            if Sys.getenv_opt "SA_DEFCACHE_PATCH_DEBUG" <> None then
              Printf.eprintf
                "[patch-debug] prev=%b layout=%b new_keys=%d\n%!"
                (prev_obj <> None) (old_layout <> None)
                (List.length new_keys);
            match (old_layout, layout_match) with
            | (Some (_, old_keys, old_digests, old_secs), Some _) ->
                (try
                   let key_changed =
                     List.map2 (fun ok nk -> ok <> nk)
                       old_keys new_keys
                   in
                   if not
                        (List.for_all2
                           (fun kc ((_, os), (_, ns)) ->
                              not kc || os = ns)
                           key_changed
                           (List.combine old_digests new_digests))
                   then begin
                     patch_stat "structure-mismatch";
                     None
                   end
                   else
                   let changed =
                     List.map2
                       (fun kc ((op, _), (np, _)) ->
                          kc && op <> np)
                       key_changed
                       (List.combine old_digests new_digests)
                   in
                   let fetched : (string, asm_entry) Hashtbl.t =
                     Hashtbl.create 16
                   in
                   List.iter
                     (fun a -> Hashtbl.replace fetched a.a_key a)
                     (S.fetch_asm_obj store
                        (List.filter_map
                           (fun (kc, k) -> if kc then Some k else None)
                           (List.combine key_changed old_keys)));
                   (* old fragments are consulted only at
                      changed positions (structure check);
                      elsewhere the new fragment stands in *)
                   let old_frags =
                     List.map2
                       (fun kc (k, fr) ->
                          if not kc then fr
                          else
                            match Hashtbl.find_opt fetched k with
                            | None -> raise Not_found
                            | Some a ->
                                (match
                                   Hashtbl.find_opt
                                     decoded_frag_cache k
                                 with
                                 | Some ofr -> ofr
                                 | None ->
                                     (match fragment_of_entry a with
                                      | Ok (ofr, _) ->
                                          decoded_frag_put k ofr;
                                          ofr
                                      | Error _ -> raise Not_found)))
                       key_changed
                       (List.combine old_keys frags)
                   in
                   (match
                      Obj_encode.try_patch_fragments
                        ~secs_list:old_secs
                        ~old_frs:old_frags ~new_frs:frags ~changed
                    with
                    | Some _ as v ->
                        patch_stat "patch-ok";
                        v
                    | None ->
                        patch_stat "patch-declined";
                        None)
                 with e ->
                   patch_stat "fetch-decode-exn";
                   if Sys.getenv_opt "SA_DEFCACHE_PATCH_DEBUG" <> None
                   then
                     Printf.eprintf "[patch-debug] fetch exn %s\n%!"
                       (Printexc.to_string e);
                   None)
            | (None, _) ->
                patch_stat "no-layout";
                None
            | (Some _, None) ->
                patch_stat "layout-mismatch";
                None
          in
          let merged =
            match patched with
            | Some (ranges, deltas) ->
                if Sys.getenv_opt "SA_DEFCACHE_PATCH_VERIFY" = Some "1"
                then
                  (match (prev_obj, Obj_encode.merge_fragments frags) with
                   | (Some old_bytes, Ok full) ->
                       let out = Bytes.of_string old_bytes in
                       List.iter
                         (fun (off, bytes) ->
                            Bytes.blit_string bytes 0 out off
                              (String.length bytes))
                         ranges;
                       List.iter
                         (fun (off, delta) ->
                            Bytes.set_int64_le out off
                              (Int64.add
                                 (Bytes.get_int64_le out off) delta))
                         deltas;
                       if Bytes.unsafe_to_string out <> full then begin
                         let oc = open_out_bin "/tmp/patch.o" in
                         output_bytes oc out; close_out oc;
                         let oc = open_out_bin "/tmp/full.o" in
                         output_string oc full; close_out oc;
                         failwith
                           (Printf.sprintf
                              "def-cache: patch bytes differ from full merge unit=%s"
                              unit_id)
                       end
                   | (_, Error rj) ->
                       failwith
                         ("def-cache: patch ok but merge rejects: "
                          ^ rj.Obj_encode.rj_why)
                   | (None, Ok _) ->
                       failwith
                         "def-cache: patch verify needs prev_obj");
                Ok (Patch_out (ranges, deltas), true)
            | None ->
                (match Obj_encode.merge_fragments frags with
                 | Ok bytes -> Ok (Obj_out bytes, false)
                 | Error rj -> Error rj.Obj_encode.rj_why)
          in
          (match merged with
           | Ok (out, was_patch) ->
               mark "obj-render";
               let secs =
                 match (out, old_layout) with
                 | (Patch_out _, Some (_, _, _, old_secs)) -> old_secs
                 | (Obj_out bytes, _) ->
                     (match Obj_encode.elf_sections bytes with
                      | Some secs -> secs
                      | None -> [])
                 | _ -> []
               in
               let layout_digests =
                 if was_patch then new_digests
                 else List.map2 digest_of new_keys frags
               in
               store_back ?hot
                 ~layout:
                   (parts.sp_prefix, parts.sp_suffix, new_keys,
                    layout_digests, secs)
                 (new_entries @ backfill);
               mark "obj-store";
               close_store ();
               mark "obj-close";
               ( out,
                 if was_patch then
                   { st with
                     asm_reason = st.asm_reason ^ "+obj-patch" }
                 else st )
           | Error why ->
               (* merge reject: same fallback as a collect error *)
               let missing_keys =
                 List.filter_map
                   (fun (_, part) ->
                      match part with
                      | Cached_section a when a.a_section = "" ->
                          Some a.a_key
                      | _ -> None)
                   parts.sp_parts
               in
               let fetched : (string, string) Hashtbl.t =
                 Hashtbl.create 16
               in
               if missing_keys <> [] then
                 (try
                    List.iter
                      (fun a ->
                         Hashtbl.replace fetched a.a_key a.a_section)
                      (S.fetch_asm store missing_keys)
                  with _ -> ());
               let filled =
                 { parts with
                   sp_parts =
                     List.map
                       (fun (n, part) ->
                          match part with
                          | Cached_section a when a.a_section = "" ->
                              ( n,
                                Cached_section
                                  { a with
                                    a_section =
                                      (match
                                         Hashtbl.find_opt fetched
                                           a.a_key
                                       with
                                       | Some s -> s
                                       | None -> "") } )
                          | _ -> (n, part))
                       parts.sp_parts }
               in
               let complete =
                 List.for_all
                   (fun (_, part) ->
                      match part with
                      | Cached_section a -> a.a_section <> ""
                      | New_section _ -> true)
                   filled.sp_parts
               in
               let text =
                 if complete then render_text_parts filled
                 else
                   Emit_asm.emit_asm ~mode:Emit_asm.Object
                     ~hash_text_labels:true (load_full ())
               in
               store_back ?hot new_entries;
               close_store ();
               ( Obj_fallback_out (why, text),
                 { st with
                   asm_reason = st.asm_reason ^ "+obj-fallback" } ))
      | (Error why, _backfill) ->
          (* Fallback .s must be complete: reused duck entries
             are fragment-only (a_section=""), so fetch their
             section text before rendering; if any is still
             missing, whole-emit instead of handing [as] a
             hollow unit with undefined reused functions. *)
          let missing_keys =
            List.filter_map
              (fun (_, part) ->
                 match part with
                 | Cached_section a when a.a_section = "" ->
                     Some a.a_key
                 | _ -> None)
              parts.sp_parts
          in
          let fetched : (string, string) Hashtbl.t =
            Hashtbl.create 16
          in
          if missing_keys <> [] then
            (try
               List.iter
                 (fun a ->
                    Hashtbl.replace fetched a.a_key a.a_section)
                 (S.fetch_asm store missing_keys)
             with _ -> ());
          let filled =
            { parts with
              sp_parts =
                List.map
                  (fun (n, part) ->
                     match part with
                     | Cached_section a when a.a_section = "" ->
                         ( n,
                           Cached_section
                             { a with
                               a_section =
                                 (match
                                    Hashtbl.find_opt fetched
                                      a.a_key
                                  with
                                  | Some s -> s
                                  | None -> "") } )
                     | _ -> (n, part))
                  parts.sp_parts }
          in
          let complete =
            List.for_all
              (fun (_, part) ->
                 match part with
                 | Cached_section a -> a.a_section <> ""
                 | New_section _ -> true)
              filled.sp_parts
          in
          let text =
            if complete then render_text_parts filled
            else
              Emit_asm.emit_asm ~mode:Emit_asm.Object
                ~hash_text_labels:true (load_full ())
          in
          store_back ?hot new_entries;
          close_store ();
          ( Obj_fallback_out (why, text),
            { st with
              asm_reason = st.asm_reason ^ "+obj-fallback" } )
  in
  let stats full reason closure reused =
    { asm_store_name = S.name;
      asm_defs = List.length defs;
      asm_funcs = List.length func_order;
      asm_changed = List.length changed;
      asm_closure = closure;
      asm_reused = reused;
      asm_full = full;
      asm_reason = reason }
  in
  let do_full reason =
    let m = load_full () in
    let capture = ref None in
    let src =
      Emit_asm.emit_asm ~mode:Emit_asm.Object ~capture
        ~hash_text_labels:true
        ~pure_callees_override:pure_text
        ~recursive_override:recursive_set ~est_override:est_of m
    in
    match !capture with
    | Some cap ->
        List.iter
          (fun (n, e) ->
             Hashtbl.replace est_exact n e;
             match Hashtbl.find_opt current n with
             | Some d -> Hashtbl.replace est_by_hash d.hash e
             | None -> ())
          cap.Emit_asm.cap_est;
        let parts =
          { sp_prefix = cap.Emit_asm.cap_prefix;
            sp_parts =
              List.map
                (fun sec ->
                   (sec.Emit_asm.sec_name, New_section sec))
                cap.Emit_asm.cap_sections;
            sp_suffix = cap.Emit_asm.cap_suffix }
        in
        finish_parts
          ~hot:(cap.Emit_asm.cap_prefix, cap.Emit_asm.cap_suffix)
          parts
          (List.map (entry_of_section (seed_map_of m))
             cap.Emit_asm.cap_sections)
          (stats true reason (List.length func_order) 0)
    | None ->
        close_store ();
        if obj then
          ( Obj_fallback_out ("no capture", src),
            stats true (reason ^ "+obj-fallback")
              (List.length func_order) 0 )
        else
          ( Text_out src,
            stats true reason (List.length func_order) 0 )
  in
  let do_splice m ?pure_callees_override ?recursive_override
      ?est_override ?parsed_names reason seeds =
    let capture = ref None in
    ignore pure_callees_override;
    ignore recursive_override;
    ignore est_override;
    let _partial =
      Emit_asm.emit_asm ~mode:Emit_asm.Object ~only_funcs:emit_names
        ~capture ~hash_text_labels:true
        ~pure_callees_override:pure_text
        ~recursive_override:recursive_set ~est_override:est_of m
    in
    match !capture with
    | None -> None
    | Some cap ->
        List.iter
          (fun (n, e) ->
             match parsed_names with
             | Some t when not (Hashtbl.mem t n) -> ()
             | _ ->
                 Hashtbl.replace est_exact n e;
                 (match Hashtbl.find_opt current n with
                  | Some d ->
                      Hashtbl.replace est_by_hash d.hash e
                  | None -> ()))
          cap.Emit_asm.cap_est;
        let new_sections : (string, Emit_asm.section_info) Hashtbl.t =
          Hashtbl.create 64
        in
        List.iter
          (fun sec ->
             Hashtbl.replace new_sections sec.Emit_asm.sec_name sec)
          cap.Emit_asm.cap_sections;
        if
          List.exists
            (fun n -> not (Hashtbl.mem new_sections n))
            emit_names
        then None
        else begin
          (* union of suffix facts over reused + re-emitted *)
          let text_by_label : (string, string) Hashtbl.t =
            Hashtbl.create 64
          in
          let conflict = ref false in
          let add_texts ts =
            List.iter
              (fun (lit, label) ->
                 match Hashtbl.find_opt text_by_label label with
                 | Some old when old <> lit -> conflict := true
                 | _ -> Hashtbl.replace text_by_label label lit)
              ts
          in
          List.iter
            (fun n -> add_texts (Hashtbl.find cached n).a_texts)
            reused_names;
          List.iter
            (fun sec -> add_texts sec.Emit_asm.sec_texts)
            cap.Emit_asm.cap_sections;
          let panics =
            List.concat_map
              (fun n -> (Hashtbl.find cached n).a_panics)
              reused_names
            @ List.concat_map
                (fun sec -> sec.Emit_asm.sec_panics)
                cap.Emit_asm.cap_sections
          in
          let texts =
            Hashtbl.fold (fun label lit acc -> (lit, label) :: acc)
              text_by_label []
          in
          if !conflict then None
          else
            match
              patch_suffix cap.Emit_asm.cap_suffix ~texts ~panics
            with
            | None -> None
            | Some suffix ->
                let parts =
                  { sp_prefix = cap.Emit_asm.cap_prefix;
                    sp_parts =
                      List.map
                        (fun n ->
                           if Hashtbl.mem emit_set n then
                             ( n,
                               New_section
                                 (Hashtbl.find new_sections n) )
                           else
                             (n, Cached_section (Hashtbl.find cached n)))
                        func_order;
                    sp_suffix = suffix }
                in
                mark "emit-closure";
                Some
                  (finish_parts
                     ~hot:(cap.Emit_asm.cap_prefix, suffix) parts
                     (List.map (entry_of_section seeds)
                        cap.Emit_asm.cap_sections)
                     (stats false reason (List.length emit_names)
                        (List.length reused_names)))
        end
  in
  (* Skeleton splice: parse+verify only the emit closure and the
     small callees it may inline (1-2 call hops, section-bounded;
     a larger callee cannot be inlineable under any
     SA_INLINE_MAX_BODY setting, and its stripped dummy body
     carries the real stack_bytes plus a dynamic stack_alloc
     that body_allowed rejects, so the dummy never inlines
     while stack-byte gates read the full module's fact;
     est_cost of stripped inners comes from the exact
     captured est table, not the dummy body).
     Every other function contributes only its header line;
     consts/externs/preamble are verbatim, so sig/const
     resolution, const aliasing, suffix consts and the bare-alias
     tally are the full module's.  Pure-callee and recursive
     facts, which stripped bodies cannot carry, are recomputed
     from stored per-section impure seeds + current call edges
     and passed as emit overrides.  Any doubt (parse/verify/emit
     exception, missing section, suffix markers) falls back to
     the whole-module splice, which re-raises a genuine error in
     a changed definition. *)
  let try_skeleton () =
    if not skeleton_eligible then None
    else
      try
        let call_fwd : (string, string list) Hashtbl.t =
          Hashtbl.create 256
        in
        List.iter
          (fun e ->
             if e.ekind = Call then begin
               let prev =
                 try Hashtbl.find call_fwd e.src with Not_found -> []
               in
               if not (List.mem e.dst prev) then
                 Hashtbl.replace call_fwd e.src (e.dst :: prev)
             end)
          edges;
        let include_bodies : (string, unit) Hashtbl.t =
          Hashtbl.create 64
        in
        List.iter
          (fun n -> Hashtbl.replace include_bodies n ()) emit_names;
        (* small_callee (context key section): instruction-like
           line count bound; a callee at or under it is included
           verbatim so the skeleton inline verdict matches the
           full module, a callee over it cannot inline. *)
        let small = small_callee in
        let hop1 = ref [] in
        List.iter
          (fun n ->
             List.iter
               (fun c ->
                  if small c && not (Hashtbl.mem include_bodies c)
                  then begin
                    Hashtbl.replace include_bodies c ();
                    hop1 := c :: !hop1
                  end)
               (try Hashtbl.find call_fwd n with Not_found -> []))
          emit_names;
        List.iter
          (fun n ->
             List.iter
               (fun c ->
                  if small c then
                    Hashtbl.replace include_bodies c ())
               (try Hashtbl.find call_fwd n with Not_found -> []))
          !hop1;
        (* exact-est gate: a stripped inner callee of a small
           verbatim callee feeds the site-budget verdict through
           est_cost; a text estimate undercounts macro-expanded
           bodies and flips the verdict against the full module,
           so unknown exact est falls back to the whole-module
           splice, which also captures the exact table *)
        let est_known : (string, bool) Hashtbl.t =
          Hashtbl.create 64
        in
        List.iter
          (fun (n, _, _, _, _, est) ->
             Hashtbl.replace est_known n (est >= 0))
          seed_entries;
        ignore est_known;
        (* no exact-est gate: est_override is text-derived on
           every path (ctx5), so a stripped inner callee reads
           the same est in skeleton, splice and full emit *)
        let buf = Buffer.create (String.length source / 8 + 4096) in
        List.iter
          (fun d ->
             match d.kind with
             | Func when header_has_body d
                         && not (Hashtbl.mem include_bodies d.name) ->
                 Buffer.add_string buf (header_line d);
                 (* dummy body: real stack_bytes (so stack-byte
                    gates read the full module's fact) plus a
                    dynamic stack_alloc, which body_allowed
                    rejects, so the dummy itself never inlines
                    however small the real function is *)
                 let sb =
                   match Hashtbl.find_opt est_of d.name with
                   | _ ->
                       (match
                          List.find_opt
                            (fun (n, _, _, _, _, _) -> n = d.name)
                            seed_entries
                        with
                        | Some (_, _, _, sb, _, _) -> sb
                        | None -> 1048576)
                 in
                 Printf.bprintf buf
                   "\nL_ENTRY:\n    __dc_stub = stack_alloc %d\n    __dc_n = 1 as u64\n    __dc_stub2 = stack_alloc __dc_n\n    panic(0)\n"
                   (max 16 (min 1048576 sb))
             | _ -> Buffer.add_substring buf d.dsrc d.doff d.dlen)
          defs;
        mark "skeleton-build";
        let m = load_source (Buffer.contents buf) in
        mark "skeleton-load";
        ignore (verify m);
        mark "skeleton-verify";
        (* seeds: exact for parsed bodies, stored for reused *)
        let seeds = seed_map_of m in
        List.iter
          (fun n ->
             if not (Hashtbl.mem include_bodies n) then
               match Hashtbl.find_opt cached n with
               | Some a -> Hashtbl.replace seeds n a.a_impure
               | None -> Hashtbl.replace seeds n true)
          func_order;
        (* pure = candidate funcs whose call closure holds no seed *)
        let impure : (string, unit) Hashtbl.t = Hashtbl.create 64 in
        List.iter
          (fun n ->
             match Hashtbl.find_opt seeds n with
             | Some true -> Hashtbl.replace impure n ()
             | _ -> ())
          func_order;
        let rev_call : (string, string list) Hashtbl.t =
          Hashtbl.create 256
        in
        Hashtbl.iter
          (fun src dsts ->
             List.iter
               (fun dst ->
                  let prev =
                    try Hashtbl.find rev_call dst
                    with Not_found -> []
                  in
                  Hashtbl.replace rev_call dst (src :: prev))
               dsts)
          call_fwd;
        let queue =
          ref (Hashtbl.fold (fun n () acc -> n :: acc) impure [])
        in
        while !queue <> [] do
          let n = List.hd !queue in
          queue := List.tl !queue;
          List.iter
            (fun c ->
               if not (Hashtbl.mem impure c) then begin
                 Hashtbl.replace impure c ();
                 queue := c :: !queue
               end)
            (try Hashtbl.find rev_call n with Not_found -> [])
        done;
        let pure : (string, unit) Hashtbl.t = Hashtbl.create 64 in
        List.iter
          (fun n ->
             if not (Hashtbl.mem impure n) then
               Hashtbl.replace pure n ())
          func_order;
        (* recursive set computed with the context key above
           (SCC + self-edges; extract_edges keeps self-edges
           since manifest v3, so a self-recursive caller gets
           no depth-2 inline, matching the full module) *)
        let recursive = recursive_set in
        do_splice m ~pure_callees_override:pure
          ~recursive_override:recursive ~est_override:est_of
          ~parsed_names:include_bodies "splice-skeleton" seeds
      with _ -> None
  in
  match full_reason with
  | Some reason -> do_full reason
  | None ->
      (match try_skeleton () with
       | Some r -> r
       | None ->
           let m = load_full () in
           (match do_splice m "splice" (seed_map_of m) with
            | Some r -> r
            | None -> do_full "splice-failed"))

let assemble_gen_inner (type a) (module S : STORE with type t = a)
    ~shared_store ~dir ~source ~source_digest ~envtag ~unit_id
    ~load_source ~verify ~obj ~seed_fragments ~store_hot
    ~prev_obj ~allow_patch =
  (* Cache keys cover only the root source text.  A unit that
     still carries @import / INCLUDE-family tokens depends on
     files outside the key, so it must bypass the cache
     entirely (whole emit, nothing stored, no hot hit) until
     the caller feeds flattened SA.  Token scan is
     conservative: a mention in a comment/string also
     bypasses, which costs speed, never correctness. *)
  if contains_substring source "@import"
     || contains_substring source "INCLUDE"
     || contains_substring source "ENV!" then begin
    (* ENV!/OPTION_ENV! read the process environment at
       flatten time: the value is outside every cache key and
       batch stat record, so bypass like @import (expert
       review 2026-12-24).  Conservative substring scan. *)
    let m = load_source source in
    ignore (verify m);
    let text =
      Emit_asm.emit_asm ~mode:Emit_asm.Object
        ~hash_text_labels:true m
    in
    let st =
      { asm_store_name = S.name;
        asm_defs = 0;
        asm_funcs = 0;
        asm_changed = 0;
        asm_closure = 0;
        asm_reused = 0;
        asm_full = true;
        asm_reason =
          (if contains_substring source "ENV!"
           then "env-bypass" else "import-bypass") }
    in
    if not obj then (Text_out text, st)
    else
      match Obj_encode.encode_string text with
      | Ok bytes -> (Obj_out bytes, st)
      | Error why -> (Obj_fallback_out (why, text), st)
  end else
  (* Batch callers share one open store across units and close
     it once at the end (one duck load, one journal save);
     single-unit callers own and close theirs here. *)
  let (store0, close0) =
    match shared_store with
    | Some s -> (s, fun () -> ())
    | None ->
        let s = S.open_store dir in
        (s, fun () -> S.close s)
  in
  let source_digest =
    match source_digest with
    | Some d -> d
    | None ->
        (* batch callers pass None with allow_patch: the whole
           -source MD5 (~6ms per MB-scale unit) buys only the
           hot-record check, which batch stat-skip supersedes *)
        if allow_patch then "" else hash_of source
  in
  let hot_meta_key = "asm_hot:" ^ unit_id in
  let version_ok =
    S.get_meta store0 (sa_version_unit_key unit_id)
    = Some Sa_version.cache_tag
  in
  let hot_hit =
    if allow_patch || not version_ok then None
    else
    match S.get_meta store0 hot_meta_key with
    | None -> None
    | Some v ->
        (try
           let r : hot_record =
             unmarshal_cell v
           in
           if r.hot_source_digest = source_digest
              && r.hot_envtag = envtag
           then Some r else None
         with _ -> None)
  in
  let slow () =
    assemble_asm_slow (module S) ~store:store0 ~close_store:close0
      ~dir ~source
      ~envtag ~unit_id ~hot_meta_key ~source_digest
      ~load_source ~verify ~obj ~seed_fragments ~store_hot
      ~prev_obj ~allow_patch ~version_ok
  in
  match hot_hit with
  | Some r ->
      let fetched : (string, asm_entry) Hashtbl.t = Hashtbl.create 64 in
      List.iter
        (fun a -> Hashtbl.replace fetched a.a_key a)
        ((if obj then S.fetch_asm_obj else S.fetch_asm)
           store0 (List.map snd r.hot_keys));
      if List.for_all (fun (_, k) -> Hashtbl.mem fetched k) r.hot_keys
      then begin
        let parts =
          { sp_prefix = r.hot_prefix;
            sp_parts =
              List.map
                (fun (n, k) -> (n, Cached_section (Hashtbl.find fetched k)))
                r.hot_keys;
            sp_suffix = r.hot_suffix }
        in
        let st =
          { asm_store_name = S.name;
            asm_defs = r.hot_defs;
            asm_funcs = r.hot_funcs;
            asm_changed = 0;
            asm_closure = 0;
            asm_reused = r.hot_funcs;
            asm_full = false;
            asm_reason = "hot" }
        in
        if not obj then begin
          let text = render_text_parts parts in
          close0 ();
          (Text_out text, st)
        end else
          match render_obj_parts parts with
          | (Ok bytes, []) ->
              close0 ();
              (Obj_out bytes, st)
          | _ ->
              (* missing/stale fragments: slow path backfills *)
              slow ()
      end
      else slow ()
  | None -> slow ()

(* Single-unit entry: project lock covers load->build (the
   CLI holds the same reentrant lock across the .o publish);
   batch units pass a shared store under the batch lock.
   Mid-use cache corruption quarantines + retries once as a
   no-cache full rebuild. *)
let assemble_gen (type a) (module S : STORE with type t = a)
    ~shared_store ~dir ~source ~source_digest ~envtag ~unit_id
    ~load_source ~verify ~obj ~seed_fragments ~store_hot
    ~prev_obj ~allow_patch =
  let run () =
    assemble_gen_inner (module S) ~shared_store ~dir ~source
      ~source_digest ~envtag ~unit_id ~load_source ~verify ~obj
      ~seed_fragments ~store_hot ~prev_obj ~allow_patch
  in
  match shared_store with
  | Some _ -> run ()
  | None ->
      with_project_lock dir (fun () ->
          try run ()
          with e when is_cache_corruption e ->
            quarantine_cache dir (Printexc.to_string e);
            run ())

let assemble_asm ?(seed_fragments = false) (module S : STORE) ~dir
    ~source ~envtag ~unit_id ~load_source ~verify =
  match
    assemble_gen (module S) ~shared_store:None ~dir ~source
      ~source_digest:None ~envtag
      ~unit_id ~load_source ~verify ~obj:false ~seed_fragments
      ~store_hot:true ~prev_obj:None ~allow_patch:false
  with
  | (Text_out text, st) -> (text, st)
  | _ -> failwith "def-cache: internal text/object mismatch"

(* Splice direct .o: only the invalidation closure is
   re-emitted and fragment-encoded; reused definitions merge
   their stored encoded fragments.  No whole .s is written and
   no as run happens on the Ok path.  Error (why, asm) is the
   honest fallback: caller may whole-encode the asm or shell
   to as, exactly like --emit-obj fallback. *)
let assemble_obj (module S : STORE) ~dir ~source ~envtag ~unit_id
    ~load_source ~verify =
  match
    assemble_gen (module S) ~shared_store:None ~dir ~source
      ~source_digest:None ~envtag
      ~unit_id ~load_source ~verify ~obj:true ~seed_fragments:true
      ~store_hot:true ~prev_obj:None ~allow_patch:false
  with
  | (Obj_out bytes, st) -> (Ok bytes, st)
  | (Obj_fallback_out (why, asm), st) -> (Error (why, asm), st)
  | _ -> failwith "def-cache: internal text/object mismatch"

(* ---------- batch: one process, stat/manifest hot skip -------

   Gradient measurement (2026-12-24, 100-module simulated
   project) showed the rebuild-all floor is not emit: every
   unchanged unit paid a fresh process, a duck load, fragment
   fetch/merge and a whole .o rewrite (~110ms/unit), so changing
   1 of 100 definitions cost 11.18s rebuild-all -- slower than
   the module cache.  Batch mode fixes the floor, not the emit:
   one process, the store opens lazily on the first unit that
   actually needs work and closes (one journal save) at the
   end, and a unit whose source stat (size/mtime/ctime/inode)
   and output stat still match the batch state record under the
   same envtag is skipped without reading the source, opening
   duck, fetching fragments or rewriting the .o.

   Trust model is git's racy-stat model, not plain make/ninja
   stat trust.  On a filesystem with coarse timestamp
   granularity (1s, FAT 2s) a same-size rewrite inside the
   same tick as the recorded mtime/ctime leaves the whole
   stat tuple unchanged, so stat equality alone would keep a
   stale .o (expert repro: 26-28/30 stale).  Each record
   therefore carries [rec_recorded_at], the wall time its
   stat was captured / last digest-proven.  A record is racy
   when max(src mtime, src ctime) is within
   [batch_racy_margin] (2s, the FAT tick) of recorded_at:
   only then could a later same-size edit still land in the
   recorded tick.  Racy units are never stat-skipped; the
   parent reads and digests the source against the recorded
   digest (recorded for every young source at build time)
   and digest-skips on a match, refreshing recorded_at, or
   reprocesses on a mismatch.  Once recorded_at is more
   than the margin past both timestamps, any later edit
   necessarily moves a tick, so the unit returns to pure
   stat-skip (no source read) -- the hot gradient posture,
   where unchanged sources are old, is unchanged, and only
   just-edited units pay one source digest.  A future-dated
   source stays racy until wall time passes it, as in git.
   SA_DEFCACHE_BATCH_DIGEST=1 additionally reads and digests
   every source before skipping, for callers who want content
   proof over stat proof.  Units carrying @import/INCLUDE are
   never recorded cacheable (their real inputs live outside
   the root stat), and a record only skips when the .o still
   exists with the recorded stat. *)

type batch_job = {
  bj_unit_id : string;
  bj_src : string;
  bj_out : string;
}

type batch_result = {
  br_unit_id : string;
  br_reason : string; (* stat-skip, or the asm_stats reason *)
  br_stats : asm_stats option; (* None on stat-skip *)
  br_code : int;
  br_wall : float;
}

type batch_record = {
  rec_unit_id : string;
  rec_src : string;
  rec_out : string;
  rec_envtag : string;
  rec_cacheable : bool;
  rec_src_size : int;
  rec_src_mtime : float;
  rec_src_ctime : float;
  rec_src_ino : int;
  rec_src_digest : string;
  rec_out_size : int;
  rec_out_mtime : float;
  rec_out_ctime : float;
  rec_out_ino : int;
  (* wall time the source stat was captured, or last
     digest-proven; 0.0 for pre-racy records (always racy) *)
  rec_recorded_at : float;
}

(* Coarsest timestamp tick we defend against (FAT 2s).  A
   stale same-tick edit after recorded_at implies the
   recorded timestamp is within one tick of recorded_at,
   so this margin is sufficient for granularity <= 2s. *)
let batch_racy_margin = 2.0

let batch_record_racy r =
  max r.rec_src_mtime r.rec_src_ctime
  >= r.rec_recorded_at -. batch_racy_margin

let batch_state_path dir = Filename.concat dir "batch_state.tsv"

let batch_record_line r =
  String.concat "\t"
    [ hex_encode r.rec_unit_id; hex_encode r.rec_src;
      hex_encode r.rec_out; r.rec_envtag;
      (if r.rec_cacheable then "1" else "0");
      string_of_int r.rec_src_size;
      Printf.sprintf "%.17g" r.rec_src_mtime;
      Printf.sprintf "%.17g" r.rec_src_ctime;
      string_of_int r.rec_src_ino; r.rec_src_digest;
      string_of_int r.rec_out_size;
      Printf.sprintf "%.17g" r.rec_out_mtime;
      Printf.sprintf "%.17g" r.rec_out_ctime;
      string_of_int r.rec_out_ino;
      Printf.sprintf "%.17g" r.rec_recorded_at ]

let batch_record_of_line line =
  (* 15th field (recorded_at) added with the racy fix;
     14-field pre-racy records parse with recorded_at = 0,
     which is always racy, so they digest-prove or
     reprocess once and are then rewritten in new form --
     never stat-skipped on trust they did not earn. *)
  let fields =
    match String.split_on_char '\t' line with
    | [ _; _; _; _; _; _; _; _; _; _; _; _; _; _ ] as f ->
        Some (f @ [ "0" ])
    | [ _; _; _; _; _; _; _; _; _; _; _; _; _; _; _ ] as f ->
        Some f
    | _ -> None
  in
  match fields with
  | Some
      [ u; s; o; env; cacheable; ssize; smtime; sctime; sino;
        digest; osize; omtime; octime; oino; recorded_at ] ->
      (try
         Some
           { rec_unit_id = hex_decode u; rec_src = hex_decode s;
             rec_out = hex_decode o; rec_envtag = env;
             rec_cacheable = cacheable = "1";
             rec_src_size = int_of_string ssize;
             rec_src_mtime = float_of_string smtime;
             rec_src_ctime = float_of_string sctime;
             rec_src_ino = int_of_string sino;
             rec_src_digest = digest;
             rec_out_size = int_of_string osize;
             rec_out_mtime = float_of_string omtime;
             rec_out_ctime = float_of_string octime;
             rec_out_ino = int_of_string oino;
             rec_recorded_at = float_of_string recorded_at }
       with _ -> None)
  | _ -> None

(* batch_state.tsv header retains the SA version in plain
   text; records under another version (or a pre-version file
   with no header) are ignored wholesale, never stat-skipped. *)
let batch_state_header = "# sa_version\t" ^ Sa_version.cache_tag

let batch_load_state dir =
  let path = batch_state_path dir in
  let tbl : (string, batch_record) Hashtbl.t = Hashtbl.create 128 in
  (match
     try
       let ic = open_in_bin path in
       let lines = ref [] in
       (try
          while true do
            lines := input_line ic :: !lines
          done
        with End_of_file -> ());
       close_in ic;
       Some !lines
     with Sys_error _ -> None
   with
   | None -> ()
   | Some lines ->
       (match List.rev lines with
        | header :: rest when header = batch_state_header ->
            List.iter
              (fun line ->
                 match batch_record_of_line line with
                 | Some r -> Hashtbl.replace tbl r.rec_unit_id r
                 | None -> ())
              rest
        | _ -> ()));
  tbl

let batch_save_state dir tbl =
  ensure_dir dir;
  let buf = Buffer.create 4096 in
  Buffer.add_string buf batch_state_header;
  Buffer.add_char buf '\n';
  Hashtbl.iter
    (fun _ r ->
       Buffer.add_string buf (batch_record_line r);
       Buffer.add_char buf '\n')
    tbl;
  atomic_write_file (batch_state_path dir) (Buffer.contents buf)

let stat_opt path =
  try Some (Unix.stat path) with Unix.Unix_error _ -> None

(* Store mutations a batch worker makes, recorded for replay
   by the parent: workers run on a copy-on-write snapshot of
   the shared store (fork), so their writes would otherwise
   vanish with the child.  The worker also applies each
   mutation locally, so later units in its chunk see earlier
   units' sections/manifests exactly as in serial order
   within the chunk. *)
type store_mutation =
  | Mut_store of def list * edge list * string list
  | Mut_store_asm of asm_entry list * string list
  | Mut_set_meta of (string * string) list

module Recording_store (S : STORE) :
  STORE with type t = S.t * store_mutation list ref = struct
  type t = S.t * store_mutation list ref
  let name = S.name
  let open_store _ = failwith "def-cache: recording store is shared-only"
  let hashes (s, _) = S.hashes s
  let fetch (s, _) = S.fetch s
  let reverse_dependents (s, _) = S.reverse_dependents s
  let store (s, rec_) ~defs ~edges ~deleted =
    rec_ := Mut_store (defs, edges, deleted) :: !rec_;
    S.store s ~defs ~edges ~deleted
  let fetch_asm (s, _) = S.fetch_asm s
  let fetch_asm_obj (s, _) = S.fetch_asm_obj s
  let store_asm (s, rec_) entries ~deleted =
    rec_ := Mut_store_asm (entries, deleted) :: !rec_;
    S.store_asm s entries ~deleted
  let get_meta (s, _) = S.get_meta s
  let set_meta (s, rec_) kvs =
    rec_ := Mut_set_meta kvs :: !rec_;
    S.set_meta s kvs
  let close _ = ()
  let after_fork (s, _) = S.after_fork s
end

(* [jobs] stat-skip in this process; the rest run serially
   here ([parallel] <= 1) or in forked workers sharing a
   copy-on-write store snapshot, with store mutations
   replayed by the parent in chunk order.  A worker that
   dies has its chunk redone serially in the parent (its
   mutations are not replayed), so a crash costs time, never
   a silently half-recorded cache.  [read_source] and
   [write_out] are the caller's file IO (same contract as the
   single-unit CLI); [fallback asm out why] must produce [out]
   from the fallback .s text and return an exit code, exactly
   like --emit-obj fallback.  Returns per-unit results in job
   order; the caller reports and exits nonzero if any code is. *)
let assemble_obj_batch_inner (module S0 : STORE)
    ~dir ~envtag ~jobs ~parallel ~read_source ~load_source ~verify
    ~write_out ~fallback =
  (* Batch allocates whole sources/.o per unit against a
     store-sized major heap; the default minor heap makes
     that a GC-bound loop.  Workers fork after this, so they
     inherit the setting.  space_overhead was 200 (heap
     target 3x live data): on a seed batch whose live set is
     the whole corpus in duck rows + caches, that alone
     tripled RSS (expert-measured 3.69GB seed).  80 keeps
     the heap at 1.8x live; the minor-heap raise carries
     most of the GC relief. *)
  (try
     let c = Gc.get () in
     Gc.set
       { c with Gc.minor_heap_size = 1048576;
                Gc.space_overhead = 80 }
   with _ -> ());
  let module S = S0 in
  let prof = Sys.getenv_opt "SA_DEFCACHE_PROFILE" <> None in
  let t_batch0 = Unix.gettimeofday () in
  let prof_seg label t_from =
    if prof then
      Printf.eprintf "[defcache-prof] parent-%s %.3fs\n%!" label
        (Unix.gettimeofday () -. t_from)
  in
  let digest_check =
    Sys.getenv_opt "SA_DEFCACHE_BATCH_DIGEST" = Some "1"
  in
  let state = batch_load_state dir in
  prof_seg "state-load" t_batch0;
  let store : S.t option ref = ref None in
  let get_store () =
    match !store with
    | Some s -> s
    | None ->
        let s = S.open_store dir in
        store := Some s;
        s
  in
  let seen_units : (string, unit) Hashtbl.t = Hashtbl.create 128 in
  let seen_outs : (string, unit) Hashtbl.t = Hashtbl.create 128 in
  List.iter
    (fun j ->
       if Hashtbl.mem seen_units j.bj_unit_id then
         failwith
           ("def-cache batch: duplicate unit-id " ^ j.bj_unit_id);
       if Hashtbl.mem seen_outs j.bj_out then
         failwith ("def-cache batch: duplicate output " ^ j.bj_out);
       Hashtbl.replace seen_units j.bj_unit_id ();
       Hashtbl.replace seen_outs j.bj_out ())
    jobs;
  (* Parent-side skip classification (no store open).
     Non-racy stat match: pure stat-skip, source not read.
     Racy stat match: read + digest the source here in the
     parent (serial, young units only) and digest-skip on a
     match, refreshing recorded_at; a mismatch or a record
     with no digest goes to a worker to reprocess.  With
     SA_DEFCACHE_BATCH_DIGEST=1 every unit goes to a worker,
     whose digest-skip check reads the source in parallel.
     Returns the result plus the record to install, if any. *)
  let wrote_any = ref false in
  let stat_skip j =
    if digest_check then None
    else
      let t0 = Unix.gettimeofday () in
      match
        (Hashtbl.find_opt state j.bj_unit_id, stat_opt j.bj_src)
      with
      | (Some r, Some ss)
        when r.rec_cacheable && r.rec_src = j.bj_src
             && r.rec_out = j.bj_out && r.rec_envtag = envtag
             && r.rec_src_size = ss.Unix.st_size
             && r.rec_src_mtime = ss.Unix.st_mtime
             && r.rec_src_ctime = ss.Unix.st_ctime
             && r.rec_src_ino = ss.Unix.st_ino ->
          (match stat_opt j.bj_out with
           | Some os
             when r.rec_out_size = os.Unix.st_size
                  && r.rec_out_mtime = os.Unix.st_mtime
                  && r.rec_out_ctime = os.Unix.st_ctime
                  && r.rec_out_ino = os.Unix.st_ino ->
               if not (batch_record_racy r) then
                 Some
                   ( { br_unit_id = j.bj_unit_id;
                       br_reason = "stat-skip"; br_stats = None;
                       br_code = 0;
                       br_wall = Unix.gettimeofday () -. t0 },
                     None )
               else if
                 r.rec_src_digest <> ""
                 && (try
                       hash_of (read_source j.bj_src)
                       = r.rec_src_digest
                     with _ -> false)
               then
                 Some
                   ( { br_unit_id = j.bj_unit_id;
                       br_reason = "digest-skip"; br_stats = None;
                       br_code = 0;
                       br_wall = Unix.gettimeofday () -. t0 },
                     Some
                       { r with
                         rec_recorded_at = Unix.gettimeofday () } )
               else None
           | _ -> None)
      | _ -> None
  in
  (* Process one non-skipped unit.  Returns the result and the
     batch record to install ([None] removes any record).
     [recording] is [Some] in a forked worker. *)
  let process_job recording j =
    let t0 = Unix.gettimeofday () in
    let src_stat = stat_opt j.bj_src in
    let record = Hashtbl.find_opt state j.bj_unit_id in
    let source = read_source j.bj_src in
    let t_read = Unix.gettimeofday () in
    (* one digest per processed unit, shared by the
       digest-skip proof, assemble's hot check and the
       batch record (was computed up to three times) *)
    (* Whole-source MD5 when content-proof digest-skip was
       explicitly requested, or when the source is young
       (mtime/ctime within the racy margin of now, future
       included): its record will be racy, so the next batch
       needs a recorded digest to prove it.  An old source's
       record can never become racy, so it pays no digest;
       touch detection there is definition-hash based inside
       assemble (changed=0 -> empty patch), saving ~6ms per
       MB-scale unit. *)
    let source_young =
      match src_stat with
      | Some ss ->
          max ss.Unix.st_mtime ss.Unix.st_ctime
          >= t0 -. batch_racy_margin
      | None -> false
    in
    let source_digest =
      if digest_check || source_young then hash_of source else ""
    in
    let t_digest = Unix.gettimeofday () in
    (* Stat moved but content did not (touch, checkout
       refresh), or a racy record the parent could not prove
       (no recorded digest): digest proof + live .o still
       skips, and the record stat/recorded_at are refreshed
       so the unit ages into pure stat-skip.  Without
       digest_check this needs a racy record with a recorded
       digest; a non-racy touch keeps the old assemble path
       (definition hashes prove changed=0 there). *)
    let digest_skip_record =
      match (record, src_stat, stat_opt j.bj_out) with
      | (Some r, Some ss, Some os)
        when r.rec_cacheable && r.rec_src = j.bj_src
             && r.rec_out = j.bj_out && r.rec_envtag = envtag
             && r.rec_out_size = os.Unix.st_size
             && r.rec_out_mtime = os.Unix.st_mtime
             && r.rec_out_ctime = os.Unix.st_ctime
             && r.rec_out_ino = os.Unix.st_ino
             && r.rec_src_digest <> ""
             && (digest_check || batch_record_racy r)
             && source_digest = r.rec_src_digest ->
          Some
            { r with rec_src_size = ss.Unix.st_size;
                     rec_src_mtime = ss.Unix.st_mtime;
                     rec_src_ctime = ss.Unix.st_ctime;
                     rec_src_ino = ss.Unix.st_ino;
                     rec_recorded_at = Unix.gettimeofday () }
      | _ -> None
    in
    match digest_skip_record with
    | Some r ->
        ( { br_unit_id = j.bj_unit_id; br_reason = "digest-skip";
            br_stats = None; br_code = 0;
            br_wall = Unix.gettimeofday () -. t0 },
          Some r )
    | None ->
        let assemble_with (type a)
            (module M : STORE with type t = a) (shared : a) =
          assemble_gen (module M) ~shared_store:(Some shared)
            ~dir ~source
            ~source_digest:
              (if digest_check then Some source_digest else None)
            ~envtag
            ~unit_id:j.bj_unit_id
            ~load_source:(load_source j.bj_src) ~verify ~obj:true
            ~seed_fragments:true
            (* batch stat-skip supersedes the hot record for
               unchanged units and a changed unit hot-misses
               anyway; rewriting prefix/suffix meta per changed
               unit is pure journal bytes toward compaction.
               A stale hot record stays valid for a revert
               (digest-checked), and a deleted .o rebuilds via
               the splice path. *)
            ~store_hot:false
            ~allow_patch:
              (* patch only onto the exact .o the record
                 describes: a tampered/replaced .o (stat moved)
                 or a worker-death redo (already-renamed .o,
                 record not yet saved) falls back to full
                 fragment merge + atomic replace, never patches
                 unknown bytes / re-adds addend deltas *)
              (match (record, stat_opt j.bj_out) with
               | (Some r, Some os) ->
                   r.rec_out = j.bj_out
                   && r.rec_out_size = os.Unix.st_size
                   && r.rec_out_mtime = os.Unix.st_mtime
                   && r.rec_out_ctime = os.Unix.st_ctime
                   && r.rec_out_ino = os.Unix.st_ino
               | _ -> false)
            ~prev_obj:
              (* previous .o bytes only for patch verification;
                 the patch itself needs just the layout section
                 table, so the normal path never reads the .o *)
              (if Sys.getenv_opt "SA_DEFCACHE_PATCH_VERIFY"
                  = Some "1"
               then
                 match stat_opt j.bj_out with
                 | Some os when os.Unix.st_size <= 67108864 ->
                     (try Some (read_source j.bj_out)
                      with _ -> None)
                 | _ -> None
               else None)
        in
        let (result, st) =
          match
            match recording with
            | Some rec_ ->
                let module R = Recording_store (S) in
                assemble_with (module R) (get_store (), rec_)
            | None -> assemble_with (module S) (get_store ())
          with
          | (Obj_out bytes, st) -> (`Bytes bytes, st)
          | (Patch_out (ranges, deltas), st) ->
              (`Patch (ranges, deltas), st)
          | (Obj_fallback_out (why, asm), st) ->
              (`Fallback (why, asm), st)
          | _ -> failwith "def-cache: internal text/object mismatch"
        in
        let t_assemble = Unix.gettimeofday () in
        wrote_any := true;
        let code =
          match result with
          | `Bytes bytes -> write_out j.bj_out bytes; 0
          | `Patch (ranges, deltas) ->
              (* Expert P1: never patch the published .o in
                 place.  Clone it into a unique temp
                 (copy_file_range), apply ranges/deltas there,
                 fsync + atomic rename, so readers see old or
                 new, never half-patched -- without reading and
                 rewriting the whole .o through OCaml. *)
              (try
                 atomic_patch_file ~sync:false j.bj_out ranges
                   deltas;
                 0
               with _ -> 1)
          | `Fallback (why, asm) -> fallback asm j.bj_out why
        in
        if Sys.getenv_opt "SA_DEFCACHE_PROFILE" <> None then
          Printf.eprintf
            "[defcache-prof] job-read %.3fs\n[defcache-prof] job-digest %.3fs\n[defcache-prof] job-assemble %.3fs\n[defcache-prof] job-write %.3fs\n%!"
            (t_read -. t0) (t_digest -. t_read)
            (t_assemble -. t_digest)
            (Unix.gettimeofday () -. t_assemble);
        (* Record only a successful build whose source stat did
           not move under us; a moved stat redoes next batch. *)
        let new_record =
          match (code, src_stat, stat_opt j.bj_src, stat_opt j.bj_out)
          with
          | (0, Some before, Some after, Some os)
            when before.Unix.st_size = after.Unix.st_size
                 && before.Unix.st_mtime = after.Unix.st_mtime
                 && before.Unix.st_ctime = after.Unix.st_ctime
                 && before.Unix.st_ino = after.Unix.st_ino ->
              Some
                { rec_unit_id = j.bj_unit_id; rec_src = j.bj_src;
                  rec_out = j.bj_out; rec_envtag = envtag;
                  rec_cacheable =
                    st.asm_reason <> "import-bypass"
                    && st.asm_reason <> "env-bypass";
                  rec_src_size = after.Unix.st_size;
                  rec_src_mtime = after.Unix.st_mtime;
                  rec_src_ctime = after.Unix.st_ctime;
                  rec_src_ino = after.Unix.st_ino;
                  rec_src_digest = source_digest;
                  rec_out_size = os.Unix.st_size;
                  rec_out_mtime = os.Unix.st_mtime;
                  rec_out_ctime = os.Unix.st_ctime;
                  rec_out_ino = os.Unix.st_ino;
                  rec_recorded_at = Unix.gettimeofday () }
          | _ -> None
        in
        ( { br_unit_id = j.bj_unit_id; br_reason = st.asm_reason;
            br_stats = Some st; br_code = code;
            br_wall = Unix.gettimeofday () -. t0 },
          new_record )
  in
  let apply_record j = function
    | Some r -> Hashtbl.replace state j.bj_unit_id r
    | None -> Hashtbl.remove state j.bj_unit_id
  in
  let run () =
    let indexed = List.mapi (fun i j -> (i, j)) jobs in
    let results : batch_result option array =
      Array.make (List.length jobs) None
    in
    let todo = ref [] in
    List.iter
      (fun (i, j) ->
         match stat_skip j with
         | Some (r, record) ->
             (match record with
              | Some rec_ ->
                  Hashtbl.replace state j.bj_unit_id rec_
              | None -> ());
             results.(i) <- Some r
         | None -> todo := (i, j) :: !todo)
      indexed;
    let todo = List.rev !todo in
    prof_seg "scan" t_batch0;
    let run_serial chunk =
      List.iter
        (fun (i, j) ->
           let (r, record) = process_job None j in
           apply_record j record;
           results.(i) <- Some r)
        chunk
    in
    if parallel <= 1 || List.length todo <= 1 then run_serial todo
    else begin
      (* open before fork: workers share the loaded snapshot *)
      let t_open = Unix.gettimeofday () in
      ignore (get_store ());
      prof_seg "store-open" t_open;
      prof_seg "pre-fork-total" t_batch0;
      let workers = min parallel (List.length todo) in
      let chunks = Array.make workers [] in
      List.iteri
        (fun n item ->
           let w = n mod workers in
           chunks.(w) <- item :: chunks.(w))
        todo;
      let children =
        Array.mapi
          (fun _ chunk ->
             let chunk = List.rev chunk in
             match Unix.fork () with
             | 0 ->
                 (try
                    (* inherited duck snap fd shares its offset
                       with sibling workers: drop before use *)
                    (match !store with
                     | Some s -> S.after_fork s
                     | None -> ());
                    let recording = ref [] in
                    let out =
                      List.map
                        (fun (i, j) ->
                           let (r, record) =
                             process_job (Some recording) j
                           in
                           (i, r, record))
                        chunk
                    in
                    let path =
                      Filename.concat dir
                        (Printf.sprintf ".batch-worker-%d.marshal"
                           (Unix.getpid ()))
                    in
                    let oc = open_out_bin path in
                    Marshal.to_channel oc
                      (out, List.rev !recording) [];
                    close_out oc;
                    print_patch_stats ();
                    Unix._exit 0
                  with e ->
                    Printf.eprintf
                      "[def-cache-obj-batch] worker %d failed: %s\n%!"
                      (Unix.getpid ()) (Printexc.to_string e);
                    Unix._exit 3)
             | pid -> (pid, chunk))
          chunks
      in
      Array.iter
        (fun (pid, chunk) ->
           let t_wait = Unix.gettimeofday () in
           let (_, status) = Unix.waitpid [] pid in
           let path =
             Filename.concat dir
               (Printf.sprintf ".batch-worker-%d.marshal" pid)
           in
           let payload =
             match status with
             | Unix.WEXITED 0 ->
                 (try
                    let ic = open_in_bin path in
                    let v :
                        (int * batch_result * batch_record option) list
                        * store_mutation list =
                      Marshal.from_channel ic
                    in
                    close_in ic;
                    Some v
                  with _ -> None)
             | _ -> None
           in
           (try Sys.remove path with Sys_error _ -> ());
           prof_seg "wait+marshal-load" t_wait;
           let t_replay = Unix.gettimeofday () in
           (match payload with
           | Some (out, mutations) ->
               let s = get_store () in
               List.iter
                 (function
                   | Mut_store (defs, edges, deleted) ->
                       S.store s ~defs ~edges ~deleted
                   | Mut_store_asm (entries, deleted) ->
                       (* layout prefix/suffix fragments are
                          content-addressed and ~MB each; both
                          workers store the same keys on a seed
                          round and replaying every copy journals
                          each one.  Drop layout entries the
                          parent store already holds. *)
                       let entries =
                         List.filter
                           (fun a ->
                              if a.a_name = "__dc_prefix__"
                                 || a.a_name = "__dc_suffix__"
                              then
                                S.fetch_asm_obj s [ a.a_key ] = []
                              else true)
                           entries
                       in
                       S.store_asm s entries ~deleted
                   | Mut_set_meta kvs -> S.set_meta s kvs)
                 mutations;
               List.iter
                 (fun (i, r, record) ->
                    if r.br_stats <> None then wrote_any := true;
                    apply_record (List.nth jobs i) record;
                    results.(i) <- Some r)
                 out
           | None ->
               Printf.eprintf
                 "[def-cache-obj-batch] worker %d lost; redoing %d units serially\n%!"
                 pid (List.length chunk);
               run_serial chunk);
           prof_seg "replay" t_replay)
        children
    end;
    if Sys.getenv_opt "SA_DEFCACHE_PROFILE" <> None then
      Printf.eprintf "[defcache-prof] batch-tail-done %.3f\n%!"
        (Unix.gettimeofday ());
    Array.to_list results
    |> List.map (function
         | Some r -> r
         | None -> failwith "def-cache batch: missing result")
  in
  Fun.protect
    ~finally:(fun () ->
      let t_close = Unix.gettimeofday () in
      (match !store with Some s -> S.close s | None -> ());
      prof_seg "close" t_close;
      print_patch_stats ();
      (* batch durability point: patched .o files were
         renamed without per-file fsync; flush the output
         filesystems once before batch_state records them
         as skippable.  A batch that only stat-/digest-
         skipped wrote no .o and syncs nothing. *)
      if !wrote_any then begin
        let t_sync = Unix.gettimeofday () in
        sync_output_dirs
          (List.sort_uniq compare
             (List.map (fun j -> Filename.dirname j.bj_out) jobs));
        prof_seg "syncfs" t_sync;
        let t_refresh = Unix.gettimeofday () in
        (* syncfs bumps ctime on some filesystems (observed
           overlayfs: src and .o ctimes move, mtime/ino/size
           do not), which would stale every record captured
           before the sync and defeat the next batch's
           stat-skip.  Refresh ctime only, and only when
           ino/size/mtime still match the record. *)
        Hashtbl.filter_map_inplace
          (fun _ r ->
             let refresh path size mtime ino =
               match stat_opt path with
               | Some s
                 when s.Unix.st_size = size
                      && s.Unix.st_mtime = mtime
                      && s.Unix.st_ino = ino ->
                   Some s.Unix.st_ctime
               | _ -> None
             in
             match
               ( refresh r.rec_src r.rec_src_size
                   r.rec_src_mtime r.rec_src_ino,
                 refresh r.rec_out r.rec_out_size
                   r.rec_out_mtime r.rec_out_ino )
             with
             | (_, Some oct) ->
                 Some
                   { r with rec_out_ctime = oct }
             | _ -> Some r)
          state;
        prof_seg "ctime-refresh" t_refresh
      end;
      let t_save = Unix.gettimeofday () in
      batch_save_state dir state;
      prof_seg "save-state" t_save;
      prof_seg "total" t_batch0)
    run

(* Whole-batch single-writer lock (load -> build -> publish,
   incl. forked workers and batch_state save); mid-use cache
   corruption quarantines and reruns the batch once with an
   empty store (stat records quarantined too, so every unit
   rebuilds and repopulates). *)
let assemble_obj_batch (module S0 : STORE)
    ~dir ~envtag ~jobs ~parallel ~read_source ~load_source ~verify
    ~write_out ~fallback =
  with_project_lock dir (fun () ->
      let run () =
        assemble_obj_batch_inner (module S0) ~dir ~envtag ~jobs
          ~parallel ~read_source ~load_source ~verify ~write_out
          ~fallback
      in
      try run ()
      with e when is_cache_corruption e ->
        quarantine_cache dir (Printexc.to_string e);
        run ())
