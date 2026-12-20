(* Flattener: SA text -> flat IR.

   Mirrors sci/src/flattener.zig pipeline (simplified to v0.1 scope):
     1. @import expansion (depth-first, seen-set dedup, .sai/.sal
        sidecars for every .sa file);
     2. forbidden-syntax scan ({ } if else while for a.b.c);
     3. [MACRO] collection, then per-line emission with EXPAND /
        [REP n] / [IF] expansion (hygienic renaming of body-defined
        registers and labels, recursion budget 256);
     4. #def constant dictionary (integer expressions over + - *,
        parentheses, decimal/hex literals; redefinition with a
        different value is DuplicateDef) with token folding;
     5. line classification into the flat instruction stream.

   Known deliberate simplifications vs sci are listed in
   docs/MIGRATION.md (builtin macros PRINT!/FORMAT!/INCLUDE! etc.,
   @target-* conditional blocks, package-layout namespacing). *)

open Syntax
open Sa_types

(* unit 115: a line is a span into its file content (or a whole
   synthetic string with off=0); read_split no longer copies every
   line with String.sub.  Consumers scan the span in place and
   materialize only where a string is required. *)
(* unit 171: [fnw] caches the first-non-ws offset (absolute
   index into src, -1 = unknown); the collect walks each
   re-scanned the indent (import gate, bracket kind,
   maybe_def, trim_text -- all the same ws_tab set).  Pure
   function of (src, off, len); line_of_text resets it. *)
type line = { src : string; off : int; len : int; file : string;
              lineno : int; mutable fnw : int }

let line_text ln =
  if ln.off = 0 && ln.len = String.length ln.src then ln.src
  else String.sub ln.src ln.off ln.len

let line_of_text ln text =
  { ln with src = text; off = 0; len = String.length text; fnw = -1 }

let is_ws_c = function
  | ' ' | '\012' | '\n' | '\r' | '\t' -> true
  | _ -> false

(* unit 140: trim bounds + comment-cut scan at top level (was
   2-3 refs and a scan closure allocated per line; classify/emit
   call these per line).  Bounds identical to the ref loops. *)
(* unit 162: ws byte table + unsafe reads (was is_ws_c call +
   bounds-checked src.[a] per indent byte; tt_lo/tt_hi/bk_skip
   run per line in collect/classify).  Table is is_ws_c's set
   exactly. *)
let ws_tab =
  Array.init 256 (fun i ->
      match Char.chr i with
      | ' ' | '\012' | '\n' | '\r' | '\t' -> true
      | _ -> false)

(* unit 168: Util.trim gated on the end bytes (ws_tab is
   Util.trim's ws set verbatim); a token with non-ws ends --
   the common operand shape -- is returned without the
   trim_lo/trim_hi scans.  Empty and all-ws inputs take the
   Util.trim path, so results are identical. *)
let trim_gate tok =
  let n = String.length tok in
  if n > 0
     && not (Array.unsafe_get ws_tab
               (Char.code (String.unsafe_get tok 0)))
     && not (Array.unsafe_get ws_tab
               (Char.code (String.unsafe_get tok (n - 1))))
  then tok
  else Util.trim tok

(* unit 163: first-byte gate tables for the collect walks
   (was a 6-arm match per line in cm_maybe / walk_line;
   sets verbatim: '[' or ws, '@' or ws) *)
let cm_tab =
  Array.init 256 (fun i ->
      match Char.chr i with
      | '[' | ' ' | '\012' | '\n' | '\r' | '\t' -> true
      | _ -> false)

let imp_tab =
  Array.init 256 (fun i ->
      match Char.chr i with
      | '@' | ' ' | '\012' | '\n' | '\r' | '\t' -> true
      | _ -> false)

(* unit 165: first-byte gate tables for the materialize and
   collect_defs walks (was is_ws_c match / fnw_scan indent scan
   per line; sets verbatim: '@'/'/' or ws, '#' or ws) *)
let tm_tab =
  Array.init 256 (fun i ->
      match Char.chr i with
      | '@' | '/' | ' ' | '\012' | '\n' | '\r' | '\t' -> true
      | _ -> false)

let def_tab =
  Array.init 256 (fun i ->
      match Char.chr i with
      | '#' | ' ' | '\012' | '\n' | '\r' | '\t' -> true
      | _ -> false)

let rec tt_lo src b a =
  if a < b
     && Array.unsafe_get ws_tab
          (Char.code (String.unsafe_get src a))
  then tt_lo src b (a + 1)
  else a

let line_fnw ln =
  if ln.fnw >= 0 then ln.fnw
  else begin
    let j = tt_lo ln.src (ln.off + ln.len) ln.off in
    ln.fnw <- j;
    j
  end

let rec tt_hi src a b =
  if b > a
     && Array.unsafe_get ws_tab
          (Char.code (String.unsafe_get src (b - 1)))
  then tt_hi src a (b - 1)
  else b

(* bounded scan: index_from_opt would memchr past the line
   into the rest of the file content *)
(* unit 143: plain-run skip -- a byte that is not '/', '"' or
   '\\' changes no tt_cut state in either quote state (esc is
   only set outside quotes and consumed before this branch),
   so a run of such bytes is skipped in one scan; a special
   byte reaching the last branch ('\\' in quotes, lone '/')
   advances one byte, then the run.  Transitions identical. *)
let tt_plain =
  Array.init 256 (fun i ->
      let c = Char.chr i in
      c <> '/' && c <> '"' && c <> '\\')

let rec tt_skip_plain src stop i =
  if i < stop
     && Array.unsafe_get tt_plain (Char.code (String.unsafe_get src i))
  then tt_skip_plain src stop (i + 1)
  else i

let rec tt_cut src stop i in_q esc =
  if i >= stop then stop
  else
    let c = String.unsafe_get src i in
    if esc then tt_cut src stop (i + 1) in_q false
    else if c = '\\' && not in_q then tt_cut src stop (i + 1) in_q true
    else if c = '"' then tt_cut src stop (i + 1) (not in_q) false
    else if not in_q && c = '/' && i + 1 < stop
            && String.unsafe_get src (i + 1) = '/'
    then i
    else tt_cut src stop (tt_skip_plain src stop (i + 1)) in_q false

(* [Util.trim (line_text ln)] with one substring copy *)
let trim_text ln =
  let stop = ln.off + ln.len in
  let a = line_fnw ln in
  let b = tt_hi ln.src a stop in
  if a = 0 && b = String.length ln.src then ln.src
  else String.sub ln.src a (b - a)

(* [Util.trim (Util.strip_comment (line_text ln))] with one
   substring copy: comment cut scan transcribed from
   Util.strip_comment (escape outside quotes), then trim bounds *)
let trimmed_text ln =
  let src = ln.src in
  let stop = ln.off + ln.len in
  let cut = tt_cut src stop ln.off false false in
  let a = tt_lo src cut ln.off in
  let b = tt_hi src a cut in
  if a = 0 && b = String.length src then src
  else String.sub src a (b - a)

(* unit 149: body stored reversed as scanned; forward list
   materialized lazily on first expansion and memoized (most
   registered macros are never expanded, and the old eager
   List.rev paid a full copy per macro at collect time) *)
type macro = {
  mparams : string list;
  mbody_rev : line list;
  mutable mbody_fwd : line list option;
  (* unit 161: per-macro expansion caches, filled on first
     expansion (was: params re-sorted and every body line's
     raw lhs names recomputed at every call site).
     [msorted] is mparams by descending length; [mlhs_pct]
     is the body's %-containing raw lhs names in body/lhs
     order -- both pure functions of the definition. *)
  mutable msorted : string list option;
  mutable mlhs_pct : string list option;
}

let macro_body mac =
  match mac.mbody_fwd with
  | Some body -> body
  | None ->
      let body = List.rev mac.mbody_rev in
      mac.mbody_fwd <- Some body;
      body

type ctx = {
  seen : (string, bool) Hashtbl.t;
  visiting : (string, bool) Hashtbl.t;
  defs : (string, int64) Hashtbl.t;
  def_first : bool array; (* unit 122: first chars of def names *)
  macros : (string, macro) Hashtbl.t;
  consts : (string, const_decl) Hashtbl.t;
  const_first : bool array; (* unit 128: first chars of const names *)
  extra_paths : string list;
  mutable sigs_rev : string list;
  sig_tbl : (string, func_sig) Hashtbl.t;
  mutable consts_rev : const_decl list;
  mutable insts_rev : instruction list;
  mutable inst_count : int;
  mutable expanded_counter : int;
  mutable pending_upstream : upstream_loc option;
  mutable macro_serial : int;
  mutable sig_counter : int;
  mutable include_stack : string list;
  mutable macro_depth : int;
  mutable expanded_lines : int;
}

(* unit 128: const membership gated on first char (was a
   Hashtbl.mem string hash per ident operand); registration
   sets the bit, so a clear bit proves absence *)
let const_mem ctx s =
  String.length s > 0
  && ctx.const_first.(Char.code s.[0])
  && Hashtbl.mem ctx.consts s

let trap_at (t : Trap.t) ~file ~lineno ~msg ?hint ?reg () =
  Trap.raise_report
    (Trap.make t ~message:msg ~file ~line:lineno ~source_line:lineno
       ?register:reg ?hint ())

(* unit 95: SA_PROFILE sub-stage accumulators (seconds) *)
let prof_on = Sys.getenv_opt "SA_PROFILE" <> None
let tm_classify = ref 0.0
let tm_collect_read = ref 0.0
let tm_resolve = ref 0.0
let cnt_classify = ref 0
(* unit 97: finer load accumulators *)
let tm_read_io = ref 0.0
let tm_read_split = ref 0.0
let tm_import_scan = ref 0.0
let cnt_files = ref 0
let cnt_bytes = ref 0
let tm_fold = ref 0.0
let tm_find_assign = ref 0.0
let tm_classify_body = ref 0.0
(* unit 101: classify_body sub-attribution *)
let tm_assign_call = ref 0.0
let tm_assign_op = ref 0.0
let tm_assign_other = ref 0.0
let tm_direct = ref 0.0
(* unit 108: check_forbidden composition counters *)
let cnt_fb_lines = ref 0
let cnt_fb_skip = ref 0
let cnt_fb_scan_bytes = ref 0
let cnt_cm_macros = ref 0
let cnt_cm_body = ref 0
let cnt_cm_dup = ref 0

(* unit 146: split scan feeds each line record straight to
   the collect walk (was: raw list cons+rev, then a second
   walk consing into the import accumulator) *)
(* Lexical path normalization: make absolute against cwd and fold
   "." / ".." components without touching the filesystem. *)
let cwd_cache = ref None
let getcwd_cached () =
  match !cwd_cache with
  | Some d -> d
  | None ->
      let d = Sys.getcwd () in
      cwd_cache := Some d;
      d

(* unit 97: already-normalized absolute paths (the common case:
   resolve_import output re-normalized by collect_file) return
   as-is; identity holds iff no empty/dot/dotdot components and
   no trailing slash, which the scan below verifies. *)
(* unit 185: normalize scans at top level (were a go closure
   + List.iter closure with a stack ref per call; verdict and
   stack order verbatim) *)
let rec np_clean_scan path n i =
  if i >= n then true
  else if path.[i] = '/' then
    (* component after this slash must not be "", ".", ".." *)
    if i + 1 >= n then false
    else if path.[i + 1] = '/' then false
    else if path.[i + 1] = '.' then
      if i + 2 >= n then false
      else if path.[i + 2] = '/' then false
      else if path.[i + 2] = '.' && (i + 3 >= n || path.[i + 3] = '/')
      then false
      else np_clean_scan path n (i + 1)
    else np_clean_scan path n (i + 1)
  else np_clean_scan path n (i + 1)

let rec np_parts_walk stack = function
  | [] -> stack
  | ("" | ".") :: rest -> np_parts_walk stack rest
  | ".." :: rest ->
      np_parts_walk (match stack with [] -> [] | _ :: r -> r) rest
  | x :: rest -> np_parts_walk (x :: stack) rest

let normalize_path path =
  let n = String.length path in
  let already =
    n > 1 && path.[0] = '/' && path.[n - 1] <> '/'
    && np_clean_scan path n 0
  in
  if already then path
  else
  let absolute =
    if Util.starts_with path "/" then path
    else Filename.concat (getcwd_cached ()) path
  in
  let parts = Util.split_on_char '/' absolute in
  "/" ^ String.concat "/" (List.rev (np_parts_walk [] parts))

let dirname path =
  match String.rindex_opt path '/' with
  | None -> "."
  | Some 0 -> "/"
  | Some i -> String.sub path 0 i

let env_list_cache : (string * string option * string list) list ref = ref []

(* unit 185: cache lookup at top level (was a find_opt closure
   per call; first hit verbatim) *)
let rec env_cache_find name v = function
  | [] -> None
  | (n, ov, xs) :: _ when n = name && ov = v -> Some xs
  | _ :: rest -> env_cache_find name v rest

(* unit 190: nonempty walk at top level (was a filter closure
   per cache miss; order verbatim) *)
let rec env_nonempty acc = function
  | [] -> List.rev acc
  | "" :: rest -> env_nonempty acc rest
  | x :: rest -> env_nonempty (x :: acc) rest

let env_list name =
  let v = Sys.getenv_opt name in
  match env_cache_find name v !env_list_cache with
  | Some xs -> xs
  | None ->
      let xs =
        match v with
        | None -> []
        | Some v -> env_nonempty [] (Util.split_on_char ':' v)
      in
      env_list_cache := (name, v, xs) :: !env_list_cache;
      xs

(* unit 187: import-resolution walks at top level (were
   has_known_ext/probe_ext/find_with_stripping/first_hit plus
   three attempt closures per resolve_import call; base order,
   segment-stripping, probe order and raise verbatim) *)
let ri_has_known_ext p =
  Util.ends_with p ".sa" || Util.ends_with p ".sal" ||
  Util.ends_with p ".sai" || Util.ends_with p ".sla"

let ri_probe_ext cand =
  if ri_has_known_ext cand then cand
  else if Sys.file_exists (cand ^ ".sa") then cand ^ ".sa"
  else if Sys.file_exists (cand ^ ".sal") then cand ^ ".sal"
  else if Sys.file_exists (cand ^ ".sai") then cand ^ ".sai"
  else cand

let rec ri_find_stripping base cur =
  let cand =
    if Util.starts_with cur "/" then cur else Filename.concat base cur
  in
  let cand = ri_probe_ext cand in
  if Sys.file_exists cand then Some cand
  else
    match String.index_opt cur '/' with
    | Some i ->
        ri_find_stripping base
          (String.sub cur (i + 1) (String.length cur - i - 1))
    | None -> None

let rec ri_first_bases path = function
  | [] -> None
  | base :: rest ->
      (match ri_find_stripping base path with
       | Some _ as hit -> hit
       | None -> ri_first_bases path rest)

let rec ri_first_std path stripped = function
  | [] -> None
  | b :: rest ->
      (match ri_find_stripping b path with
       | Some _ as hit -> hit
       | None ->
           (match stripped with
            | Some r ->
                (match
                   ri_find_stripping (Filename.concat b "sa_std") r
                 with
                 | Some _ as hit -> hit
                 | None -> ri_first_std path stripped rest)
            | None -> ri_first_std path stripped rest))

let rec ri_first_sibling_names parent path = function
  | [] -> None
  | name :: rest ->
      let d = Filename.concat parent name in
      (match
         if Sys.is_directory d then ri_find_stripping d path
         else None
       with
       | Some _ as hit -> hit
       | None -> ri_first_sibling_names parent path rest)

let rec ri_first_sibling path = function
  | [] -> None
  | base :: rest ->
      let parent = dirname base in
      (match ri_find_stripping parent path with
       | Some _ as hit -> hit
       | None ->
           (match
              (try
                 ri_first_sibling_names parent path
                   (Array.to_list (Sys.readdir parent))
               with _ -> None)
            with
            | Some _ as hit -> hit
            | None -> ri_first_sibling path rest))

let resolve_import ~from_file ~extra_paths path =
  (* Mirrors sci pkg/resolver.zig resolveRelativeImport: try
     base/import_path; on failure strip the first path segment and
     retry (this is what lets [src/helpers/index.sa] resolve from
     [src/index.sa] while bare cross-directory imports fail). *)
  let bases =
    dirname from_file :: Sys.getcwd () ::
    (extra_paths @ env_list "SA_PATH" @ env_list "SA_STD_PATH")
  in
  let std_bases =
    (Sys.getcwd ()) :: env_list "SA_STD_PATH" @ extra_paths
  in
  let stripped =
    if Util.starts_with path "sa_std/" then
      Some (String.sub path 7 (String.length path - 7))
    else None
  in
  (* unit 93b: same attempt order as the old eager list, but stop
     at the first hit (the eager version probed every base and ran
     the sibling readdir search on every import) *)
  let hit =
    match ri_first_bases path bases with
    | Some _ as h -> h
    | None ->
        (match ri_first_std path stripped std_bases with
         | Some _ as h -> h
         | None ->
             (* last resort: one-level sibling search under each std
                root's parent (plugin layout: sa_plugin_deno imports
                the bare "sa_http_client.sai" shipped by
                sa_plugin_http_client) *)
             ri_first_sibling path
               (env_list "SA_STD_PATH" @ extra_paths
                @ env_list "SA_PATH"))
  in
  match hit with
  | Some c -> normalize_path c
  | None ->
      Trap.raise_report
        (Trap.make Trap.Import_resolution_failed
           ~message:(Printf.sprintf "cannot resolve import \"%s\"" path)
           ~file:from_file
           ~hint:"searched relative to the importing file (with segment stripping), SA_PATH and sa_std"
           ())

let is_import_line ln =
  (* unit 93b fast path: only a leading '@' can start an import;
     unit 115: scan the span, materialize only for '@' lines *)
  let text = ln.src in
  let n = ln.off + ln.len in
  (* unit 140: tt_lo scan (was a ref per gated line; ws set
     identical: space/tab/LF/CR/FF) *)
  let i = tt_lo text n ln.off in
  if i >= n || text.[i] <> '@' then false
  else
    (* unit 127: span check for "@import" -- trimmed_text
       materialized every '@' line (@const/@extern/@export);
       first non-ws char is '@', so trimmed starts_with
       "@import" iff the next 6 span chars are "import"
       (a comment cut inside the word breaks the match in
       both shapes) *)
    i + 7 <= n
    && text.[i + 1] = 'i' && text.[i + 2] = 'm'
    && text.[i + 3] = 'p' && text.[i + 4] = 'o'
    && text.[i + 5] = 'r' && text.[i + 6] = 't'

(* unit 187: quoted-path scan at top level (was a [go] closure
   per @import line; escape/quote transitions verbatim) *)
let rec pip_scan rest n i esc =
  if i >= n then None
  else if esc then pip_scan rest n (i + 1) false
  else if rest.[i] = '\\' then pip_scan rest n (i + 1) true
  else if rest.[i] = '"' && i > 0 then Some i
  else pip_scan rest n (i + 1) false

let parse_import_path text ~file ~lineno =
  let t = Util.trim (Util.strip_comment text) in
  let rest = Util.trim (String.sub t 7 (String.length t - 7)) in
  if rest = "" || rest.[0] <> '"' then
    trap_at Trap.Forbidden_syntax ~file ~lineno
      ~msg:"@import requires a quoted path"
      ~hint:"@import \"path/file.sa\"" ();
  let endq = pip_scan rest (String.length rest) 1 false in
  match endq with
  | None ->
      trap_at Trap.Forbidden_syntax ~file ~lineno
        ~msg:"unterminated @import path" ();
  | Some i ->
      let trailing = Util.trim (String.sub rest (i + 1) (String.length rest - i - 1)) in
      if trailing <> "" && not (Util.starts_with trailing "//") then
        trap_at Trap.Forbidden_syntax ~file ~lineno
          ~msg:"unexpected text after @import path" ();
      String.sub rest 1 (i - 1)

let stem_of path =
  let n = String.length path in
  if n > 3 && String.sub path (n - 3) 3 = ".sa" then String.sub path 0 (n - 3)
  else path

(* unit 106d: thread a reversed accumulator through the import
   walk; the old shape rev_append-copied every imported file's
   lines at each nesting level and append-copied sidecars.  Order
   preserved exactly: sidecars (.sai then .sal) before the file's
   own lines, imports inline at the import point, seen/visiting
   marking at the same points. *)
(* unit 186: collect walk + read split scan at top level
   (were a walk_line closure per file called indirectly per
   line through read_file_lines_into's scan closure; import
   recursion point, line order and profile timing verbatim) *)
let rec cf_walk_line ctx acc canon ln =
  let is_imp =
    if ln.len = 0
       || not (Array.unsafe_get imp_tab
                 (Char.code (String.unsafe_get ln.src ln.off)))
    then false
    else begin
      let n = ln.off + ln.len in
      let i = line_fnw ln in
      if i >= n || String.unsafe_get ln.src i <> '@'
      then false
      else if prof_on then begin
        let t0 = Unix.gettimeofday () in
        let r =
          i + 7 <= n
          && ln.src.[i + 1] = 'i' && ln.src.[i + 2] = 'm'
          && ln.src.[i + 3] = 'p' && ln.src.[i + 4] = 'o'
          && ln.src.[i + 5] = 'r' && ln.src.[i + 6] = 't'
        in
        tm_import_scan :=
          !tm_import_scan +. (Unix.gettimeofday () -. t0);
        r
      end
      else
        i + 7 <= n
        && ln.src.[i + 1] = 'i' && ln.src.[i + 2] = 'm'
        && ln.src.[i + 3] = 'p' && ln.src.[i + 4] = 'o'
        && ln.src.[i + 5] = 'r' && ln.src.[i + 6] = 't'
    end
  in
  if is_imp then begin
    let p = parse_import_path (line_text ln) ~file:ln.file
        ~lineno:ln.lineno in
    let resolved =
      if prof_on then begin
        let t0 = Unix.gettimeofday () in
        let r =
          resolve_import ~from_file:canon
            ~extra_paths:ctx.extra_paths p
        in
        tm_resolve := !tm_resolve +. (Unix.gettimeofday () -. t0);
        r
      end
      else
        resolve_import ~from_file:canon
          ~extra_paths:ctx.extra_paths p
    in
    collect_file_into ctx acc ~sidecar:false resolved
  end
  else acc := ln :: !acc

and rf_scan ctx acc canon content n start lineno =
  match String.index_from_opt content start '\n' with
  | Some i ->
      let len = i - start in
      let len =
        if len > 0 && content.[i - 1] = '\r' then len - 1 else len
      in
      cf_walk_line ctx acc canon
        { src = content; off = start; len; file = canon; lineno;
          fnw = -1 };
      rf_scan ctx acc canon content n (i + 1) (lineno + 1)
  | None ->
      let len = n - start in
      let len =
        if len > 0 && content.[n - 1] = '\r' then len - 1 else len
      in
      cf_walk_line ctx acc canon
        { src = content; off = start; len; file = canon; lineno;
          fnw = -1 }

and read_collect_lines ctx acc canon =
  let t_io0 = if prof_on then Unix.gettimeofday () else 0.0 in
  let content =
    try Util.read_path_capped canon with
    | Unix.Unix_error _ ->
        Trap.raise_report
          (Trap.make Trap.Import_resolution_failed
             ~message:(Printf.sprintf "cannot open '%s'" canon)
             ~file:canon ~hint:"check the @import path or SA_PATH" ())
    | Sys_error msg ->
        Trap.raise_report
          (Trap.make Trap.Import_resolution_failed ~message:msg
             ~file:canon
             ~hint:"split the file or raise SA_MAX_SOURCE_BYTES" ())
  in
  if prof_on then begin
    let now = Unix.gettimeofday () in
    tm_read_io := !tm_read_io +. (now -. t_io0);
    incr cnt_files;
    cnt_bytes := !cnt_bytes + String.length content
  end;
  let t_sp0 = if prof_on then Unix.gettimeofday () else 0.0 in
  rf_scan ctx acc canon content (String.length content) 0 1;
  if prof_on then
    tm_read_split := !tm_read_split +. (Unix.gettimeofday () -. t_sp0)

and collect_file_into ctx acc ~sidecar path =
  let canon = normalize_path path in
  if Hashtbl.mem ctx.seen canon then ()
  else if Hashtbl.mem ctx.visiting canon then
    Trap.raise_report
      (Trap.make Trap.Forbidden_syntax
         ~message:(Printf.sprintf "import cycle involving '%s'" path)
         ~file:path ~hint:"remove the cyclic @import" ())
  else begin
    Hashtbl.add ctx.visiting canon true; (* unit 157: mem checked above *)
    if not sidecar && Util.ends_with path ".sa" then begin
      (* unit 185: explicit sidecar calls (was a List.iter
         closure + list literal per file; .sai then .sal) *)
      let sib = stem_of canon ^ ".sai" in
      if Sys.file_exists sib then
        collect_file_into ctx acc ~sidecar:true sib;
      let sib = stem_of canon ^ ".sal" in
      if Sys.file_exists sib then
        collect_file_into ctx acc ~sidecar:true sib
    end;
    (* unit 130/144/146/173: import gate + split-fed walk,
       now cf_walk_line / rf_scan at top level (unit 186) *)
    if prof_on then begin
      let t0 = Unix.gettimeofday () in
      read_collect_lines ctx acc canon;
      tm_collect_read := !tm_collect_read +. (Unix.gettimeofday () -. t0)
    end
    else read_collect_lines ctx acc canon;
    Hashtbl.remove ctx.visiting canon;
    Hashtbl.add ctx.seen canon true (* unit 157: absent at entry *)
  end

let collect_file ctx ~sidecar path =
  let acc = ref [] in
  collect_file_into ctx acc ~sidecar path;
  List.rev !acc

(* ---------------- forbidden syntax ---------------- *)

let is_ident_char c = Util.is_ident_char c

(* unit 93b: single-pass equivalent of the old masked-string scan
   (mask quotes to spaces, then brace / keyword / a.b.c searches).
   Quoted regions act as spaces for boundary purposes; an ident span
   is a maximal run of ident chars outside quotes, so keyword
   word-boundaries and chain adjacency match the masked version.
   Report priority unchanged: first brace, then if/else/while/for,
   then property chain. *)
(* unit 95: allocation-free rewrite.  Semantics identical to the
   ref-loop version: skip empty/$/@const lines (after comment strip
   and trim); otherwise first brace wins, else if/else/while/for
   keyword (ident not preceded by ident char), else a.b.c chain;
   quoted regions count as spaces. *)
(* unit 108: byte classes for the clean-segment fast loop:
   1 ident_start, 2 digit, 3 quote/backslash (bail to the full
   dual-quote machine), 4 brace, 5 slash, 0 other. *)
(* unit 121: int array (was Bytes + Char.code per byte) *)
let fb_class =
  Array.init 256 (fun i ->
      let c = Char.chr i in
      if (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || c = '_'
      then 1
      else if c >= '0' && c <= '9' then 2
      else if c = '"' || c = '\\' then 3
      else if c = '{' || c = '}' then 4
      else if c = '/' then 5
      else 0)

let fb_ident =
  Array.init 256 (fun i ->
      let c = Char.chr i in
      (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || c = '_'
      || (c >= '0' && c <= '9'))

(* unit 134: reusable scan state (was ~12 ref allocations + a
   [bad] closure per line; 963 case scans 49,794 lines).
   check_forbidden is not reentrant (no callbacks; traps raise),
   and every field is reset at entry, so one shared record is
   exact. *)
type fb_state = {
  mutable fb_i0 : int; mutable fb_i : int;
  mutable fb_q : bool; mutable fb_esc : bool;
  mutable fb_sq : bool; mutable fb_sesc : bool;
  mutable fb_prev_ident : bool;
  mutable fb_brace : int; mutable fb_kw : int;
  mutable fb_chain : bool; mutable fb_stop : bool;
  mutable fb_clean : bool;
  (* unit 152: chain-lookahead ident end, reused when the scan
     reaches that ident (was fb_ident_end twice per a.b link) *)
  mutable fb_pend_start : int; mutable fb_pend_end : int;
}

let fb_state =
  { fb_i0 = 0; fb_i = 0; fb_q = false; fb_esc = false;
    fb_sq = false; fb_sesc = false; fb_prev_ident = false;
    fb_brace = 0; fb_kw = 0; fb_chain = false; fb_stop = false;
    fb_clean = true; fb_pend_start = -1; fb_pend_end = -1 }

(* unit 135: top-level predicates/scan (was is_ws/ident_start/
   ident_char closures + j/k refs allocated per line / ident run;
   fb_class=1 is ident_start, fb_ident is ident_char, exactly;
   unit 163: fb_is_ws retired, its one call site uses ws_tab) *)
let rec fb_ident_end raw n j =
  if j < n
     && Array.unsafe_get fb_ident (Char.code (String.unsafe_get raw j))
  then fb_ident_end raw n (j + 1)
  else j

(* unit 164: is_ident_fast over the fb tables (was cross-module
   is_ident_start + ident_rest recursion per call; sets verbatim:
   fb_class=1 is ident_start, fb_ident is ident_char) *)
let is_ident_fast s =
  let n = String.length s in
  n > 0
  && Array.unsafe_get fb_class
       (Char.code (String.unsafe_get s 0)) = 1
  && fb_ident_end s n 1 = n

(* unit 143: clean-loop run skips -- a class-0 byte only clears
   prev_ident, a digit only sets it; neither touches kw/chain/
   brace/comment state, so runs collapse to one scan with the
   same end state (digit scan stops at the first non-digit, so
   a following ident run still takes the class-1 branch with
   prev_ident=true, exactly as byte-at-a-time did) *)
let rec fb_skip_other raw n j =
  if j < n
     && Array.unsafe_get fb_class (Char.code (String.unsafe_get raw j)) = 0
  then fb_skip_other raw n (j + 1)
  else j

let rec fb_digit_end raw n j =
  if j < n
     && Array.unsafe_get fb_class (Char.code (String.unsafe_get raw j)) = 2
  then fb_digit_end raw n (j + 1)
  else j

(* unit 148: full-machine (post-quote/backslash) run skips.
   In-quote run (bytes other than quote/backslash/slash):
   strip state only consumes sesc, sq/q/esc unchanged,
   prev_ident cleared, comment check cannot fire (no slash).
   Out-of-quote plain run (class 0/2, slash is class 5):
   same strip effect, prev_ident ends as fb_ident of the
   last byte (digit true, class 0 false), kw/chain/brace
   untouched.  End states identical to byte-at-a-time. *)
let rec fb_skip_qrun raw n j =
  if j < n then begin
    let c = String.unsafe_get raw j in
    if c <> '"' && c <> '\\' && c <> '/'
    then fb_skip_qrun raw n (j + 1)
    else j
  end
  else j

let rec fb_skip_plain raw n j =
  if j < n then begin
    let cl =
      Array.unsafe_get fb_class (Char.code (String.unsafe_get raw j))
    in
    if cl = 0 || cl = 2 then fb_skip_plain raw n (j + 1) else j
  end
  else j

let fb_bad line tok =
  trap_at Trap.Forbidden_syntax ~file:line.file ~lineno:line.lineno
    ~msg:(Printf.sprintf "forbidden syntax '%s' in SA text" tok)
    ~hint:"SA is flat: use labels + jmp/br and #def offsets, no blocks or keywords" ()

(* unit 170: unsafe reads in skip gate + full machine (every
   index guarded by fb_i<n / ident span / lookahead checks;
   clean loop already unsafe since unit 108) *)
let check_forbidden line =
  (* unit 97: comment stripping fused into the scan (a [//] outside
     quotes ends the scan, exactly where strip_comment cut), and a
     found brace returns at once (brace outranks every other
     finding, first brace wins). *)
  let raw = line.src in
  let n = line.off + line.len in
  let st = fb_state in
  st.fb_i0 <- line.off;
  (* unit 163: ws_tab (fb_is_ws's set verbatim) + unsafe read *)
  while st.fb_i0 < n
        && Array.unsafe_get ws_tab
             (Char.code (String.unsafe_get raw st.fb_i0))
  do st.fb_i0 <- st.fb_i0 + 1 done;
  let skip =
    st.fb_i0 >= n
    || (String.unsafe_get raw (st.fb_i0) = '/' && st.fb_i0 + 1 < n && String.unsafe_get raw (st.fb_i0 + 1) = '/')
    || String.unsafe_get raw (st.fb_i0) = '$'
    || (n - st.fb_i0 >= 6
        && String.unsafe_get raw (st.fb_i0) = '@' && String.unsafe_get raw (st.fb_i0 + 1) = 'c' && String.unsafe_get raw (st.fb_i0 + 2) = 'o'
        && String.unsafe_get raw (st.fb_i0 + 3) = 'n' && String.unsafe_get raw (st.fb_i0 + 4) = 's' && String.unsafe_get raw (st.fb_i0 + 5) = 't')
  in
  if prof_on then begin
    incr cnt_fb_lines;
    if skip then incr cnt_fb_skip
    else cnt_fb_scan_bytes := !cnt_fb_scan_bytes + line.len
  end;
  if skip then ()
  else begin
    (* kw bits: if=1 else=2 while=4 for=8; brace: 0 none, else char code.
       Dual quote state: [q]/[esc] is the forbidden scan's (escape
       inside quotes), [sq]/[sesc] is strip_comment's (escape
       outside quotes) deciding where a [//] comment cuts; the two
       diverged historically and both are preserved exactly. *)
    (* unit 106d: while loop with local predicates (was 8-arg
       recursion + cross-module Util.is_ident_* calls per char);
       state transitions transcribed exactly *)
    (* unit 152: start at the first non-ws byte -- the indent
       bytes are all class 0, so the clean loop only cleared
       the already-false prev_ident over them *)
    st.fb_i <- st.fb_i0;
    st.fb_q <- false; st.fb_esc <- false;
    st.fb_sq <- false; st.fb_sesc <- false;
    st.fb_prev_ident <- false;
    st.fb_brace <- 0; st.fb_kw <- 0; st.fb_chain <- false;
    st.fb_stop <- false;
    st.fb_pend_start <- -1; st.fb_pend_end <- -1;
    (* unit 108: clean-segment fast loop.  While no quote or
       backslash has been seen, both quote states are false and
       the full machine below reduces to: ident runs (keyword +
       chain lookahead), brace stop, [//] comment stop, and
       prev_ident tracking.  On the first quote/backslash, bail
       to the full machine at that byte with kw/chain/prev_ident
       carried over; transitions are otherwise transcribed
       exactly. *)
    st.fb_clean <- true;
    while st.fb_clean && not st.fb_stop && st.fb_i < n do
      let c = String.unsafe_get raw st.fb_i in
      match Array.unsafe_get fb_class (Char.code c) with
      | 1 ->
          let start = st.fb_i in
          let j =
            if start = st.fb_pend_start then st.fb_pend_end
            else fb_ident_end raw n (st.fb_i + 1)
          in
          let len = j - start in
          if not st.fb_prev_ident then
            st.fb_kw <-
              (match len with
               | 2
                 when String.unsafe_get raw start = 'i'
                      && String.unsafe_get raw (start + 1) = 'f' ->
                   st.fb_kw lor 1
               | 4
                 when String.unsafe_get raw start = 'e'
                      && String.unsafe_get raw (start + 1) = 'l'
                      && String.unsafe_get raw (start + 2) = 's'
                      && String.unsafe_get raw (start + 3) = 'e' ->
                   st.fb_kw lor 2
               | 5
                 when String.unsafe_get raw start = 'w'
                      && String.unsafe_get raw (start + 1) = 'h'
                      && String.unsafe_get raw (start + 2) = 'i'
                      && String.unsafe_get raw (start + 3) = 'l'
                      && String.unsafe_get raw (start + 4) = 'e' ->
                   st.fb_kw lor 4
               | 3
                 when String.unsafe_get raw start = 'f'
                      && String.unsafe_get raw (start + 1) = 'o'
                      && String.unsafe_get raw (start + 2) = 'r' ->
                   st.fb_kw lor 8
               | _ -> st.fb_kw);
          if (not st.fb_chain) && j + 1 < n
             && String.unsafe_get raw j = '.'
             && Array.unsafe_get fb_class (Char.code (String.unsafe_get raw (j + 1)))
                = 1
          then begin
            let k = fb_ident_end raw n (j + 1) in
            st.fb_pend_start <- j + 1;
            st.fb_pend_end <- k;
            st.fb_chain <-
              k + 1 < n && String.unsafe_get raw k = '.'
              && Array.unsafe_get fb_class (Char.code (String.unsafe_get raw (k + 1)))
                 = 1
          end;
          st.fb_prev_ident <- true;
          st.fb_i <- j
      | 2 ->
          st.fb_prev_ident <- true;
          st.fb_i <- fb_digit_end raw n (st.fb_i + 1)
      | 3 -> st.fb_clean <- false
      | 4 ->
          st.fb_brace <- Char.code c;
          st.fb_stop <- true
      | 5 ->
          if st.fb_i + 1 < n && String.unsafe_get raw (st.fb_i + 1) = '/' then
            st.fb_stop <- true
          else begin
            st.fb_prev_ident <- false;
            st.fb_i <- fb_skip_other raw n (st.fb_i + 1)
          end
      | _ ->
          st.fb_prev_ident <- false;
          st.fb_i <- fb_skip_other raw n (st.fb_i + 1)
    done;
    while not st.fb_stop && st.fb_i < n do
      let c = String.unsafe_get raw (st.fb_i) in
      if (not st.fb_sesc) && (not st.fb_sq) && c = '/' && st.fb_i + 1 < n
         && String.unsafe_get raw (st.fb_i + 1) = '/'
      then st.fb_stop <- true
      else if st.fb_q && not st.fb_esc && c <> '"' && c <> '\\'
              && c <> '/'
      then begin
        st.fb_sesc <- false;
        st.fb_prev_ident <- false;
        st.fb_i <- fb_skip_qrun raw n (st.fb_i + 1)
      end
      else if (not st.fb_q) && not st.fb_esc
              && (let cl =
                    Array.unsafe_get fb_class (Char.code c)
                  in
                  cl = 0 || cl = 2)
      then begin
        let j = fb_skip_plain raw n (st.fb_i + 1) in
        st.fb_sesc <- false;
        st.fb_prev_ident <-
          Array.unsafe_get fb_class
            (Char.code (String.unsafe_get raw (j - 1)))
          = 2;
        st.fb_i <- j
      end
      else begin
        (* unit 108: tuple-free form of the strip-state update *)
        if st.fb_sesc then st.fb_sesc <- false
        else if c = '\\' && not st.fb_sq then st.fb_sesc <- true
        else if c = '"' then st.fb_sq <- not st.fb_sq;
        if st.fb_esc then begin
          st.fb_esc <- false; st.fb_prev_ident <- false; st.fb_i <- st.fb_i + 1
        end
        else if c = '\\' && st.fb_q then begin
          st.fb_esc <- true; st.fb_prev_ident <- false; st.fb_i <- st.fb_i + 1
        end
        else if c = '"' then begin
          st.fb_q <- not st.fb_q; st.fb_prev_ident <- false; st.fb_i <- st.fb_i + 1
        end
        else if st.fb_q then begin
          st.fb_prev_ident <- false; st.fb_i <- st.fb_i + 1
        end
        else if Array.unsafe_get fb_class (Char.code c) = 1 then begin
          let start = st.fb_i in
          let j =
            if start = st.fb_pend_start then st.fb_pend_end
            else fb_ident_end raw n st.fb_i
          in
          let len = j - start in
          if not st.fb_prev_ident then
            st.fb_kw <-
              (match len with
               | 2 when String.unsafe_get raw (start) = 'i' && String.unsafe_get raw (start + 1) = 'f' ->
                   st.fb_kw lor 1
               | 4
                 when String.unsafe_get raw (start) = 'e' && String.unsafe_get raw (start + 1) = 'l'
                      && String.unsafe_get raw (start + 2) = 's' && String.unsafe_get raw (start + 3) = 'e' ->
                   st.fb_kw lor 2
               | 5
                 when String.unsafe_get raw (start) = 'w' && String.unsafe_get raw (start + 1) = 'h'
                      && String.unsafe_get raw (start + 2) = 'i' && String.unsafe_get raw (start + 3) = 'l'
                      && String.unsafe_get raw (start + 4) = 'e' ->
                   st.fb_kw lor 4
               | 3
                 when String.unsafe_get raw (start) = 'f' && String.unsafe_get raw (start + 1) = 'o'
                      && String.unsafe_get raw (start + 2) = 'r' ->
                   st.fb_kw lor 8
               | _ -> st.fb_kw);
          if (not st.fb_chain) && j + 1 < n && String.unsafe_get raw (j) = '.'
             && Array.unsafe_get fb_class (Char.code (String.unsafe_get raw (j + 1))) = 1
          then begin
            let k = fb_ident_end raw n (j + 1) in
            st.fb_pend_start <- j + 1;
            st.fb_pend_end <- k;
            st.fb_chain <-
              k + 1 < n && String.unsafe_get raw (k) = '.'
              && Array.unsafe_get fb_class (Char.code (String.unsafe_get raw (k + 1))) = 1
          end;
          (* ident chars cannot change strip state; sesc was
             consumed by the first char above *)
          st.fb_sesc <- false;
          st.fb_prev_ident <- true;
          st.fb_i <- j
        end
        else if c = '{' || c = '}' then begin
          st.fb_brace <- Char.code c; st.fb_stop <- true
        end
        else begin
          st.fb_prev_ident <-
            Array.unsafe_get fb_ident (Char.code c);
          st.fb_i <- st.fb_i + 1
        end
      end
    done;
    let (brace, kw, chain) = (st.fb_brace, st.fb_kw, st.fb_chain) in
    if brace <> 0 then fb_bad line (String.make 1 (Char.chr brace))
    else if kw land 1 <> 0 then fb_bad line "if"
    else if kw land 2 <> 0 then fb_bad line "else"
    else if kw land 4 <> 0 then fb_bad line "while"
    else if kw land 8 <> 0 then fb_bad line "for"
    else if chain then fb_bad line "a.b.c"
  end

(* ---------------- macros ---------------- *)

(* unit 95: no trim allocation; skip leading ws by index.  Equivalent
   to the old trim-then-compare: trailing ws after the word counts as
   end-of-text, matching trimmed length. *)
(* unit 134: ref-free (was a ref allocation per call; emit_lines
   called it 3x per line).  Semantics transcribed exactly.
   unit 139: skip/eq/rest_ws scans at top level (was three
   closures allocated on every call; 26 call sites). *)
(* unit 164: ws_tab (same set as the inline match) + unsafe *)
let rec sw_skip text n i =
  if i < n
     && Array.unsafe_get ws_tab
          (Char.code (String.unsafe_get text i))
  then sw_skip text n (i + 1)
  else i

let rec sw_eq text i word m j =
  j >= m || (text.[i + j] = word.[j] && sw_eq text i word m (j + 1))

let rec sw_rest_ws text n j =
  j >= n
  || (Array.unsafe_get ws_tab
        (Char.code (String.unsafe_get text j))
      && sw_rest_ws text n (j + 1))

let starts_word text word =
  let n = String.length text and m = String.length word in
  let i = sw_skip text n 0 in
  if n - i < m then false
  else if not (sw_eq text i word m 0) then false
  else if i + m >= n then true
  else begin
    let c = text.[i + m] in
    if c = ' ' || c = '\t' then true
    else sw_rest_ws text n (i + m)
  end

let strip_macro_param tok =
  let tok = Util.trim tok in
  let tok =
    if Util.starts_with tok "%" then
      String.sub tok 1 (String.length tok - 1)
    else tok
  in
  (* definitions write params comma-separated: "%a, %b" *)
  let n = ref (String.length tok) in
  while !n > 0 && (tok.[!n - 1] = ',' || tok.[!n - 1] = ' ' || tok.[!n - 1] = '\t') do
    decr n
  done;
  String.sub tok 0 !n

(* unit 101: first non-ws char of a line, or '\000' if blank.
   unit 139: ref-free scan (collect_defs calls it per line). *)
(* unit 171: fnw_scan retired, first_non_ws uses line_fnw *)

let first_non_ws ln =
  let m = ln.off + ln.len in
  let j = line_fnw ln in
  if j < m then ln.src.[j] else '\000'

(* unit 108: parse a [MACRO] opener line directly by spans.
   Equivalent to the old trim / sub / comma-to-space Buffer /
   split_ws / strip_macro_param pipeline: tokens are split on
   space/tab/CR/comma within the trimmed extent of the line;
   each param span is ws-trimmed, one leading '%' stripped,
   then trailing comma/space/tab stripped (strip_macro_param
   order).  Returns None when there is no name token. *)
(* unit 139: opener scans at top level (was is_ws/skip_ws/
   trim_end/is_sep/skip_sep/tok_end/strip_span+3/params
   closures allocated per opener; 4725 openers on 963) *)
(* unit 164: ws_tab (pmo_is_ws's set verbatim) + sep table
   (pmo_is_sep's set verbatim); both predicates retired *)
let pmo_sep =
  Array.init 256 (fun i ->
      match Char.chr i with
      | ' ' | '\t' | '\r' | ',' -> true
      | _ -> false)

let rec pmo_skip_ws txt n i =
  if i < n
     && Array.unsafe_get ws_tab
          (Char.code (String.unsafe_get txt i))
  then pmo_skip_ws txt n (i + 1)
  else i

let rec pmo_trim_end txt j e =
  if e > j + 7
     && Array.unsafe_get ws_tab
          (Char.code (String.unsafe_get txt (e - 1)))
  then pmo_trim_end txt j (e - 1)
  else e

let rec pmo_skip_sep txt e i =
  if i < e
     && Array.unsafe_get pmo_sep
          (Char.code (String.unsafe_get txt i))
  then pmo_skip_sep txt e (i + 1)
  else i

let rec pmo_tok_end txt e i =
  if i < e
     && not
          (Array.unsafe_get pmo_sep
             (Char.code (String.unsafe_get txt i)))
  then pmo_tok_end txt e (i + 1)
  else i

let rec pmo_fwd txt b a =
  if a < b
     && Array.unsafe_get ws_tab
          (Char.code (String.unsafe_get txt a))
  then pmo_fwd txt b (a + 1)
  else a

let rec pmo_back txt a b =
  if b > a
     && Array.unsafe_get ws_tab
          (Char.code (String.unsafe_get txt (b - 1)))
  then pmo_back txt a (b - 1)
  else b

let rec pmo_back2 txt a b =
  if b > a then begin
    let c = String.unsafe_get txt (b - 1) in
    if c = ',' || c = ' ' || c = '\t' then pmo_back2 txt a (b - 1)
    else b
  end
  else b

(* strip_macro_param on span [a,b): ws-trim, one leading '%',
   trailing comma/space/tab *)
let pmo_strip_span txt a b =
  let a = pmo_fwd txt b a in
  let b = pmo_back txt a b in
  let a =
    if a < b && String.unsafe_get txt a = '%' then a + 1 else a
  in
  let b = pmo_back2 txt a b in
  String.sub txt a (b - a)

let rec pmo_params txt e i acc =
  let i = pmo_skip_sep txt e i in
  if i >= e then List.rev acc
  else begin
    let j = pmo_tok_end txt e i in
    pmo_params txt e j (pmo_strip_span txt i j :: acc)
  end

let parse_macro_opener ln =
  (* unit 117: state-passing token scan (was refs + spans list +
     rev + strip closures per opener; 4725 openers on 963).
     Token/strip semantics transcribed exactly. *)
  let txt = ln.src in
  let n = ln.off + ln.len in
  let j = pmo_skip_ws txt n ln.off in
  let e = pmo_trim_end txt j n in
  let i = pmo_skip_sep txt e (j + 7) in
  if i >= e then None
  else begin
    let j = pmo_tok_end txt e i in
    Some (String.sub txt i (j - i), pmo_params txt e j [])
  end

(* unit 125: fused bracket-line classification for
   collect_macros (was bracket_led + bracket_starts_word /
   trimmed_eq, each rescanning leading ws): 1 = [MACRO] opener
   (starts_word boundary: end, space/tab, or all-ws rest),
   2 = [END_MACRO] (trimmed_eq: all-ws rest), 0 = other.
   First-byte fast path: most lines start non-ws non-'['.
   unit 139: skip/eq/rest_ws scans at top level (was three
   closures allocated on every bracket-led line). *)
(* unit 171: bk_skip retired, cm_bracket_kind uses line_fnw *)

let rec bk_eq txt j word m k =
  k >= m
  || (String.unsafe_get txt (j + k)
      = String.unsafe_get word k
      && bk_eq txt j word m (k + 1))

let rec bk_rest_ws txt n k =
  k >= n
  || (Array.unsafe_get ws_tab
        (Char.code (String.unsafe_get txt k))
      && bk_rest_ws txt n (k + 1))

(* unit 147: gate fused into the kind scan (was cm_maybe_bracket
   scanning the indent via tt_lo, then bracket_kind re-scanning
   it via bk_skip -- two indent scans + three calls per line;
   ws sets of tt_lo/bk_skip identical, kind outcomes identical:
   first non-ws byte not '[' or all-ws -> 0) *)
let cm_bracket_kind ln =
  if ln.len = 0 then 0
  else begin
    let txt = ln.src in
    let n = ln.off + ln.len in
    let c0 = String.unsafe_get txt ln.off in
    let j =
      if c0 = '[' then ln.off
      (* unit 163: ws_tab (same set as the inline match) *)
      else if Array.unsafe_get ws_tab (Char.code c0)
      then line_fnw ln (* unit 171: bk_skip = tt_lo, cached *)
      else -1
    in
    if j < 0 || j >= n || String.unsafe_get txt j <> '[' then 0
    else if j + 1 < n && String.unsafe_get txt (j + 1) = 'M' then
      if n - j >= 7 && bk_eq txt j "[MACRO]" 7 1
         && (j + 7 >= n
             || (let c = String.unsafe_get txt (j + 7) in
                 c = ' ' || c = '\t' || bk_rest_ws txt n (j + 7)))
      then 1
      else 0
    else if j + 1 < n && String.unsafe_get txt (j + 1) = 'E' then
      if n - j >= 11 && bk_eq txt j "[END_MACRO]" 11 1
         && bk_rest_ws txt n (j + 11)
      then 2
      else 0
    else 0
  end

(* unit 149: inline first-byte gate at the three scan sites --
   a line whose first byte is neither '[' nor ws has kind 0
   (cm_bracket_kind's own fast path), so most lines skip the
   call entirely *)
let cm_maybe ln =
  (* unit 163: cm_tab (same set as the inline match) *)
  ln.len > 0
  && Array.unsafe_get cm_tab
       (Char.code (String.unsafe_get ln.src ln.off))

let rec cm_find_first i = function
  | [] -> None
  | ln :: rest ->
      if cm_maybe ln && cm_bracket_kind ln = 1 then Some (i, ln :: rest)
      else cm_find_first (i + 1) rest

let rec cm_scan_body ln body_rev = function
  | [] ->
      trap_at Trap.Forbidden_syntax ~file:ln.file
        ~lineno:ln.lineno
        ~msg:"unterminated [MACRO] (missing [END_MACRO])"
        ()
  | bl :: tl ->
      let bk = if cm_maybe bl then cm_bracket_kind bl else 0 in
      if bk = 2 then (body_rev, tl)
      else if bk = 1 then
        trap_at Trap.Forbidden_syntax ~file:bl.file
          ~lineno:bl.lineno
          ~msg:"nested [MACRO] definition" ()
      else cm_scan_body ln (bl :: body_rev) tl

let rec cm_eqc x y i =
  i >= x.len
  || (String.unsafe_get x.src (x.off + i)
      = String.unsafe_get y.src (y.off + i)
      && cm_eqc x y (i + 1))

let rec cm_eq_body a b =
  match a, b with
  | [], [] -> true
  | x :: xs, y :: ys ->
      x.len = y.len && cm_eqc x y 0 && cm_eq_body xs ys
  | _ -> false

(* unit 126: list walk (was unit 124 array in-place
   compaction: Array.of_list over every line + build).
   Scan/trap/registration order identical: opener parse,
   body scan (nested/unterminated traps), dup check, then
   continue after [END_MACRO].
   unit 151: kept runs recorded as (cell, len) segments
   instead of consing every kept line into an accumulator
   and reversing at the end (prefix was copied twice:
   cm_take_rev + final rev).  Assembly copies each kept
   cell once via an array fill, and the final run -- a
   suffix of the input list -- is shared as-is. *)
(* unit 169: top-level state-passing assembly (was fold/iter
   closures + pos/acc refs + List.hd/tl per kept cell) *)
let rec cm_seg_total acc = function
  | [] -> acc
  | (_, len) :: rest -> cm_seg_total (acc + len) rest

let rec cm_fill arr pos cell k =
  if k <= 0 then pos
  else begin
    Array.unsafe_set arr pos (List.hd cell);
    cm_fill arr (pos + 1) (List.tl cell) (k - 1)
  end

let rec cm_fill_segs arr pos = function
  | [] -> ()
  | (cell, len) :: rest ->
      cm_fill_segs arr (cm_fill arr pos cell len) rest

let rec cm_cons_rev arr i acc =
  if i < 0 then acc
  else cm_cons_rev arr (i - 1) (Array.unsafe_get arr i :: acc)

let cm_assemble segs_rev suffix =
  let segs = List.rev segs_rev in
  let total = cm_seg_total 0 segs in
  if total = 0 then suffix
  else begin
    let arr = Array.make total (List.hd (fst (List.hd segs))) in
    cm_fill_segs arr 0 segs;
    cm_cons_rev arr (total - 1) suffix
  end

let rec cm_walk ctx segs_rev run_cell run_len = function
  | [] ->
      (* a final kept run is a suffix of the input: share it;
         a macro at the end leaves no suffix to share *)
      if run_len > 0 then cm_assemble segs_rev run_cell
      else cm_assemble segs_rev []
  | ln :: rest as cell ->
      if cm_maybe ln && cm_bracket_kind ln = 1 then begin
        if prof_on then incr cnt_cm_macros;
        match parse_macro_opener ln with
        | None ->
            trap_at Trap.Forbidden_syntax ~file:ln.file
              ~lineno:ln.lineno
              ~msg:"[MACRO] requires a name" ()
        | Some (name, params) ->
            let (body, after) = cm_scan_body ln [] rest in
            if prof_on then
              cnt_cm_body := !cnt_cm_body + List.length body;
            let new_mac =
              { mparams = params; mbody_rev = body; mbody_fwd = None;
                msorted = None; mlhs_pct = None }
            in
            (match Hashtbl.find_opt ctx.macros name with
             | Some old_mac
               when old_mac.mparams = new_mac.mparams
                    && cm_eq_body old_mac.mbody_rev new_mac.mbody_rev ->
                 if prof_on then incr cnt_cm_dup
             | Some _ ->
                 trap_at Trap.Duplicate_def ~file:ln.file
                   ~lineno:ln.lineno
                   ~msg:(Printf.sprintf "duplicate macro '%s'" name)
                   ()
             | None -> Hashtbl.add ctx.macros name new_mac); (* unit 157 *)
            let segs_rev =
              if run_len > 0 then (run_cell, run_len) :: segs_rev
              else segs_rev
            in
            cm_walk ctx segs_rev after 0 after
      end
      else
        cm_walk ctx segs_rev
          (if run_len = 0 then cell else run_cell)
          (run_len + 1) rest

let collect_macros ctx lines =
  (* unit 101: no '['-led line -> no macro can open; return the
     list itself instead of Array.of_list + cons + rev copies *)
  (* unit 123: no actual [MACRO] opener -> identity (was:
     bracket-led pre-scan, then cons+rev walk of the whole
     file even when no opener exists) *)
  (* unit 133: locate first opener once (was List.exists
     pre-scan, then walk re-checking bracket_kind over the
     prefix); no opener -> identity *)
  (* unit 151: prefix is the initial kept segment, not copied *)
  match cm_find_first 0 lines with
  | None -> lines
  | Some (prefix_len, from_opener) ->
      cm_walk ctx [] lines prefix_len from_opener

(* ---------------- #def dictionary ---------------- *)

(* Integer literal with wrapping (mod 2^64) semantics so literals
   like 18446744073709551615 parse to their u64 bit pattern. *)
(* unit 141: state-passing scan (was acc/ok/i refs + a [go]
   closure per call; numeric operands on assign/op/call lines).
   [pit_scan] returns None on the first non-digit (the ref loop
   stopped there too); the caller still requires s.[i0] itself
   to be a digit, exactly as the old has_digit check did. *)
let rec pit_scan s n hex base i acc =
  if i >= n then Some acc
  else
    let c = s.[i] in
    if c = '_' then pit_scan s n hex base (i + 1) acc
    else if c >= '0' && c <= '9' then
      pit_scan s n hex base (i + 1)
        (Int64.add (Int64.mul acc base)
           (Int64.of_int (Char.code c - Char.code '0')))
    else if hex && c >= 'a' && c <= 'f' then
      pit_scan s n hex base (i + 1)
        (Int64.add (Int64.mul acc base)
           (Int64.of_int (10 + Char.code c - Char.code 'a')))
    else if hex && c >= 'A' && c <= 'F' then
      pit_scan s n hex base (i + 1)
        (Int64.add (Int64.mul acc base)
           (Int64.of_int (10 + Char.code c - Char.code 'A')))
    else None

let parse_int_token s =
  let s = Util.trim s in
  let n = String.length s in
  if n = 0 then None
  else begin
    let (neg, start) =
      if s.[0] = '-' then (true, 1) else if s.[0] = '+' then (false, 1) else (false, 0)
    in
    let hex =
      start + 1 < n && s.[start] = '0' && (s.[start + 1] = 'x' || s.[start + 1] = 'X')
    in
    let base = if hex then 16L else 10L in
    let i0 = if hex then start + 2 else start in
    if i0 >= n then None
    else begin
      (* require at least one digit, at i0 itself *)
      let c0 = s.[i0] in
      let has_digit =
        (c0 >= '0' && c0 <= '9')
        || (hex && ((c0 >= 'a' && c0 <= 'f') || (c0 >= 'A' && c0 <= 'F')))
      in
      if not has_digit then None
      else
        match pit_scan s n hex base i0 0L with
        | Some acc -> Some (if neg then Int64.neg acc else acc)
        | None -> None
    end
  end

(* unit 187: #def expression parser at top level (were
   skip_ws/peek/fail/parse_expr/parse_term/parse_factor plus
   two loop closures and pos/acc refs per eval_def_expr call;
   precedence, depth cap, pos advance and raise verbatim) *)
type de_state = {
  de_file : string;
  de_lineno : int;
  de_defs : (string, int64) Hashtbl.t;
  de_s : string;
  de_n : int;
  mutable de_pos : int;
}

let de_skip_ws st =
  while st.de_pos < st.de_n
        && (st.de_s.[st.de_pos] = ' ' || st.de_s.[st.de_pos] = '\t')
  do st.de_pos <- st.de_pos + 1 done

let de_peek st =
  de_skip_ws st;
  if st.de_pos < st.de_n then Some st.de_s.[st.de_pos] else None

let de_fail st msg =
  trap_at Trap.Forbidden_syntax ~file:st.de_file ~lineno:st.de_lineno
    ~msg:(Printf.sprintf "#def evaluation: %s" msg) ()

let rec de_expr_loop st depth acc =
  match de_peek st with
  | Some '+' ->
      st.de_pos <- st.de_pos + 1;
      de_expr_loop st depth (Int64.add acc (de_parse_term st depth))
  | Some '-' ->
      st.de_pos <- st.de_pos + 1;
      de_expr_loop st depth (Int64.sub acc (de_parse_term st depth))
  | _ -> acc

and de_parse_expr st depth =
  if depth > 32 then de_fail st "expression too deep";
  de_expr_loop st depth (de_parse_term st depth)

and de_term_loop st depth acc =
  match de_peek st with
  | Some '*' ->
      st.de_pos <- st.de_pos + 1;
      de_term_loop st depth (Int64.mul acc (de_parse_factor st depth))
  | _ -> acc

and de_parse_term st depth =
  de_term_loop st depth (de_parse_factor st depth)

and de_parse_factor st depth =
  match de_peek st with
  | Some '-' ->
      st.de_pos <- st.de_pos + 1;
      Int64.neg (de_parse_factor st (depth + 1))
  | Some '+' ->
      st.de_pos <- st.de_pos + 1;
      de_parse_factor st (depth + 1)
  | Some '(' ->
      st.de_pos <- st.de_pos + 1;
      let v = de_parse_expr st (depth + 1) in
      (match de_peek st with
       | Some ')' -> st.de_pos <- st.de_pos + 1; v
       | _ -> de_fail st "missing ) in #def expression")
  | Some c when Array.unsafe_get fb_class (Char.code c) = 1 ->
      let start = st.de_pos in
      st.de_pos <- fb_ident_end st.de_s st.de_n st.de_pos;
      let name = String.sub st.de_s start (st.de_pos - start) in
      (match Hashtbl.find_opt st.de_defs name with
       | Some v -> v
       | None -> de_fail st (Printf.sprintf "undefined name '%s'" name))
  | Some _ ->
      let start = st.de_pos in
      st.de_pos <- fb_ident_end st.de_s st.de_n st.de_pos;
      let tok = String.sub st.de_s start (st.de_pos - start) in
      (match parse_int_token tok with
       | Some v -> v
       | None -> de_fail st (Printf.sprintf "bad literal '%s'" tok))
  | None -> de_fail st "unexpected end of #def expression"

let eval_def_expr ~file ~lineno defs s =
  let st =
    { de_file = file; de_lineno = lineno; de_defs = defs;
      de_s = s; de_n = String.length s; de_pos = 0 }
  in
  let v = de_parse_expr st 0 in
  (match de_peek st with
   | None -> v
   | Some c ->
       de_fail st (Printf.sprintf "unexpected character '%c'" c))

let register_def ctx ln t =
  let rest = Util.trim (String.sub t 4 (String.length t - 4)) in
  match Util.split_once_outside_quotes rest '=' with
  | name, Some expr ->
      let name = Util.trim name in
      if not (is_ident_fast name) then
        trap_at Trap.Forbidden_syntax ~file:ln.file ~lineno:ln.lineno
          ~msg:(Printf.sprintf "invalid #def name '%s'" name) ();
      let v = eval_def_expr ~file:ln.file ~lineno:ln.lineno ctx.defs (Util.trim expr) in
      (match Hashtbl.find_opt ctx.defs name with
       | Some old when old <> v ->
           trap_at Trap.Duplicate_def ~file:ln.file ~lineno:ln.lineno
             ~msg:(Printf.sprintf "#def %s redefined with a different value" name) ();
       | Some _ -> () (* unit 157: same value already registered *)
       | None ->
          if String.length name > 0 then
            ctx.def_first.(Char.code name.[0]) <- true;
          Hashtbl.add ctx.defs name v)
  | _ ->
      trap_at Trap.Forbidden_syntax ~file:ln.file ~lineno:ln.lineno
        ~msg:"#def requires NAME = expression" ()

(* unit 165: first-byte gate -- a line whose first byte is
   neither '#' nor ws has first_non_ws <> '#', exactly *)
let maybe_def ln =
  ln.len > 0
  && Array.unsafe_get def_tab
       (Char.code (String.unsafe_get ln.src ln.off))
  && first_non_ws ln = '#'

(* unit 167: segment-sharing walk (was a maybe_def pre-scan
   over every line, then cons+rev copying the whole list
   whenever any '#'-led line existed).  Kept runs are
   (cell, len) segments assembled by cm_assemble (unit 151
   shape); with no #def the single run is the input list
   itself, shared.  Registration order/traps identical:
   maybe_def + starts_word "#def" per '#'-led line, in
   list order. *)
let rec cd_walk ctx segs_rev run_cell run_len = function
  | [] ->
      if run_len > 0 then cm_assemble segs_rev run_cell
      else cm_assemble segs_rev []
  | ln :: rest as cell ->
      if maybe_def ln then begin
        let t = trim_text ln in
        if starts_word t "#def" then begin
          register_def ctx ln t;
          let segs_rev =
            if run_len > 0 then (run_cell, run_len) :: segs_rev
            else segs_rev
          in
          cd_walk ctx segs_rev rest 0 rest
        end
        else
          cd_walk ctx segs_rev
            (if run_len = 0 then cell else run_cell)
            (run_len + 1) rest
      end
      else
        cd_walk ctx segs_rev
          (if run_len = 0 then cell else run_cell)
          (run_len + 1) rest

let collect_defs ctx lines = cd_walk ctx [] lines 0 lines

(* unit 95: lazy buffer -- most lines fold nothing and now return
   [text] itself with no allocation.  Scan semantics unchanged,
   including the trailing-dot token rule and the separator char
   emitted after each token (space at end of text). *)
(* unit 141: state-passing scan (was buf/in_q/esc/i refs +
   emit_upto closure per line when #defs exist; token end and
   trailing-dot strip were ref loops per token).  Lazy-buffer
   semantics unchanged: [buf] stays None until the first fold,
   and the separator char after each token is emitted exactly
   as before (space at end of text). *)
let fd_emit_upto text buf pos =
  match buf with
  | Some _ -> buf
  | None ->
      let b = Buffer.create (String.length text) in
      Buffer.add_substring b text 0 pos;
      Some b

(* unit 147: byte tables + plain-run skip for fd_scan (was
   per-byte recursion with cross-module is_ident_char on every
   token byte and a buf match on every plain byte).  fd_tok is
   ident_char-or-dot exactly; a plain byte (not ident_start,
   quote, or backslash) changes no fd_scan state outside
   quotes, and inside quotes only quote/backslash do, so runs
   collapse with identical bytes/state. *)
let fd_tok =
  Array.init 256 (fun i ->
      let c = Char.chr i in
      (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || c = '_'
      || (c >= '0' && c <= '9') || c = '.')

let fd_plain =
  Array.init 256 (fun i ->
      let c = Char.chr i in
      not
        ((c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || c = '_'
         || c = '"' || c = '\\'))

let rec fd_tok_end text n j =
  if j < n
     && Array.unsafe_get fd_tok (Char.code (String.unsafe_get text j))
  then fd_tok_end text n (j + 1)
  else j

let rec fd_run_end text n j =
  if j < n
     && Array.unsafe_get fd_plain (Char.code (String.unsafe_get text j))
  then fd_run_end text n (j + 1)
  else j

let rec fd_qrun_end text n j =
  if j < n then
    let c = String.unsafe_get text j in
    if c <> '"' && c <> '\\' then fd_qrun_end text n (j + 1) else j
  else j

let rec fd_dot_end text start j =
  if j > start && String.unsafe_get text (j - 1) = '.'
  then fd_dot_end text start (j - 1)
  else j

let rec fd_scan ctx text n i in_q esc buf =
  if i >= n then buf
  else
    let c = String.unsafe_get text i in
    if esc then begin
      (match buf with Some b -> Buffer.add_char b c | None -> ());
      fd_scan ctx text n (i + 1) in_q false buf
    end
    else if c = '\\' && in_q then begin
      (match buf with Some b -> Buffer.add_char b c | None -> ());
      fd_scan ctx text n (i + 1) in_q true buf
    end
    else if c = '"' then begin
      (match buf with Some b -> Buffer.add_char b c | None -> ());
      fd_scan ctx text n (i + 1) (not in_q) false buf
    end
    else if not in_q && Array.unsafe_get fb_class (Char.code c) = 1 then begin
      let start = i in
      let endpos = fd_dot_end text start (fd_tok_end text n i) in
      (* unit 122: first-char gate -- a token whose first char
         starts no def name cannot fold; skip substring+hash,
         emit span+separator exactly as the miss path did *)
      let buf =
        match
          if ctx.def_first.(Char.code (String.unsafe_get text start)) then
            Hashtbl.find_opt ctx.defs
              (String.sub text start (endpos - start))
          else None
        with
        | Some v ->
            let buf = fd_emit_upto text buf start in
            (match buf with
             | Some b -> Buffer.add_string b (Int64.to_string v)
             | None -> ());
            buf
        | None ->
            (match buf with
             | Some b ->
                 Buffer.add_substring b text start (endpos - start)
             | None -> ());
            buf
      in
      (match buf with
       | Some b ->
           Buffer.add_char b
             (if endpos < n then String.unsafe_get text endpos else ' ')
       | None -> ());
      fd_scan ctx text n (endpos + 1) in_q false buf
    end
    else begin
      (* unit 147: plain-run skip (see fd_plain); a lone
         backslash outside quotes is a one-byte run *)
      let j =
        if in_q then fd_qrun_end text n i else fd_run_end text n i
      in
      let j = if j = i then i + 1 else j in
      (match buf with
       | Some b -> Buffer.add_substring b text i (j - i)
       | None -> ());
      fd_scan ctx text n j in_q false buf
    end

let fold_defs ctx text =
  if Hashtbl.length ctx.defs = 0 then text
  else
    match fd_scan ctx text (String.length text) 0 false false None with
    | None -> text
    | Some b -> Buffer.contents b

(* ---------------- value / operand parsing ---------------- *)

(* unit 141: tail scan (was an i ref per string literal) *)
let rec dsl_scan ~file ~lineno s n b i =
  if i < n - 1 then begin
    let c = s.[i] in
    if c = '\\' && i + 1 < n - 1 then begin
      let e = s.[i + 1] in
      (match e with
       | 'n' -> Buffer.add_char b '\n'
       | 't' -> Buffer.add_char b '\t'
       | 'r' -> Buffer.add_char b '\r'
       | '0' -> Buffer.add_char b '\000'
       | '\\' -> Buffer.add_char b '\\'
       | '"' -> Buffer.add_char b '"'
       | 'x' when i + 3 < n ->
           let hex = String.sub s (i + 2) 2 in
           (try Buffer.add_char b (Char.chr (int_of_string ("0x" ^ hex)))
            with _ -> Buffer.add_char b e)
       | _ -> Buffer.add_char b e);
      dsl_scan ~file ~lineno s n b
        (if e = 'x' && i + 3 < n then i + 4 else i + 2)
    end
    else begin
      Buffer.add_char b c;
      dsl_scan ~file ~lineno s n b (i + 1)
    end
  end

let decode_string_literal ~file ~lineno s =
  (* s includes the surrounding quotes *)
  let n = String.length s in
  if n < 2 || s.[0] <> '"' || s.[n - 1] <> '"' then
    trap_at Trap.Forbidden_syntax ~file ~lineno
      ~msg:"expected a quoted string literal" ();
  (* unit 168: no backslash before the last inner byte =>
     dsl_scan copies the inner span verbatim (a backslash at
     n-2 is literal there); skip Buffer + per-byte scan *)
  match String.index_from_opt s 1 '\\' with
  | None -> String.sub s 1 (n - 2)
  | Some i when i >= n - 2 -> String.sub s 1 (n - 2)
  | Some _ ->
      let b = Buffer.create n in
      dsl_scan ~file ~lineno s n b 1;
      Buffer.contents b

(* Decode an unquoted byte-escape sequence (\xNN, \n, ...) as used
   by [hex:] const literals: [hex:\\x01\\x00]. *)
(* unit 141: tail scan (was an i ref per hex literal) *)
let rec deb_scan ~file ~lineno s n b i =
  if i < n then begin
    let c = s.[i] in
    if c = '\\' && i + 1 < n then begin
      let e = s.[i + 1] in
      (match e with
       | 'n' -> Buffer.add_char b '\n'
       | 't' -> Buffer.add_char b '\t'
       | 'r' -> Buffer.add_char b '\r'
       | '0' -> Buffer.add_char b '\000'
       | '\\' -> Buffer.add_char b '\\'
       | 'x' when i + 3 < n ->
           let hex = String.sub s (i + 2) 2 in
           (try Buffer.add_char b (Char.chr (int_of_string ("0x" ^ hex)))
            with _ ->
              trap_at Trap.Forbidden_syntax ~file ~lineno
                ~msg:"invalid \\x escape in hex literal" ())
       | _ -> Buffer.add_char b e);
      deb_scan ~file ~lineno s n b
        (if e = 'x' && i + 3 < n then i + 4 else i + 2)
    end
    else begin
      Buffer.add_char b c;
      deb_scan ~file ~lineno s n b (i + 1)
    end
  end

let decode_escape_bytes ~file ~lineno s =
  let n = String.length s in
  let b = Buffer.create n in
  deb_scan ~file ~lineno s n b 0;
  Buffer.contents b

(* unit 141: state-passing scan (was ok/any_digit refs per
   call).  A bad char settles false at once (ok stayed false
   in the ref loop); otherwise the result is any_digit. *)
let rec iip_scan s n hex i any_digit =
  if i >= n then any_digit
  else
    let c = s.[i] in
    if c >= '0' && c <= '9' then iip_scan s n hex (i + 1) true
    else if hex && ((c >= 'a' && c <= 'f') || (c >= 'A' && c <= 'F')) then
      iip_scan s n hex (i + 1) true
    else if c = '_' then iip_scan s n hex (i + 1) any_digit
    else false

let is_int_pattern s =
  let s = trim_gate s in
  let n = String.length s in
  if n = 0 then false
  else begin
    let start = if s.[0] = '-' || s.[0] = '+' then 1 else 0 in
    if start >= n then false
    else begin
      let hex =
        start + 1 < n && s.[start] = '0' &&
        (s.[start + 1] = 'x' || s.[start + 1] = 'X')
      in
      let i0 = if hex then start + 2 else start in
      if i0 >= n then false
      else iip_scan s n hex i0 false
    end
  end

(* unit 126: Util.trim (String.sub s a (b-a)) as one span-trimmed
   sub (same ws set); was two copies for prefixed operands *)
(* unit 137: scan helpers at top level (was is_ws/lo/hi closures
   allocated on every call; op/alloc/load rest paths per line) *)
(* unit 164: ws_tab (same set as the inline match) + unsafe *)
let rec tss_lo s b i =
  if i < b
     && Array.unsafe_get ws_tab
          (Char.code (String.unsafe_get s i))
  then tss_lo s b (i + 1)
  else i

let rec tss_hi s a j =
  if j > a
     && Array.unsafe_get ws_tab
          (Char.code (String.unsafe_get s (j - 1)))
  then tss_hi s a (j - 1)
  else j

let trim_span_sub s a b =
  let a = tss_lo s b a in
  let b = tss_hi s a b in
  if b <= a then "" else String.sub s a (b - a)

(* unit 138: parse_value cast-suffix token scans at top level
   (was is_sep/skip/take closures on every non-ident operand) *)
(* unit 164: sep byte table (same set as the inline compares) *)
let pv_sep =
  Array.init 256 (fun i ->
      match Char.chr i with
      | ' ' | '\t' | '\r' -> true
      | _ -> false)

let rec pv_skip_sep tok n i =
  if i < n
     && Array.unsafe_get pv_sep
          (Char.code (String.unsafe_get tok i))
  then pv_skip_sep tok n (i + 1) else i

let rec pv_take_tok tok n i =
  if i < n
     && not
          (Array.unsafe_get pv_sep
             (Char.code (String.unsafe_get tok i)))
  then pv_take_tok tok n (i + 1) else i

(* unit 141: state-passing scan for the fused int-pattern
   check in parse_value_atom (was acc/ok/any_digit refs per
   numeric operand).  (None, _) = a bad char was seen (the
   ref loop's ok=false); (Some acc, any) = clean scan. *)
let rec pva_scan s n hex base i acc any_digit =
  if i >= n then (Some acc, any_digit)
  else
    let c = s.[i] in
    if c >= '0' && c <= '9' then
      pva_scan s n hex base (i + 1)
        (Int64.add (Int64.mul acc base)
           (Int64.of_int (Char.code c - Char.code '0'))) true
    else if hex && c >= 'a' && c <= 'f' then
      pva_scan s n hex base (i + 1)
        (Int64.add (Int64.mul acc base)
           (Int64.of_int (10 + Char.code c - Char.code 'a'))) true
    else if hex && c >= 'A' && c <= 'F' then
      pva_scan s n hex base (i + 1)
        (Int64.add (Int64.mul acc base)
           (Int64.of_int (10 + Char.code c - Char.code 'A'))) true
    else if c = '_' then pva_scan s n hex base (i + 1) acc any_digit
    else (None, any_digit)

(* unit 145: pure-int span fast path.  [Some (Imm _)] iff the
   span is exactly an int pattern with a leading digit (the
   value parse_value_atom's fused scan returns); traps exactly
   where it traps (pattern-true but '_' first after sign/0x);
   [None] otherwise (cast suffixes, floats, text atoms and
   digit-less patterns fall through to the full path).  The
   caller gates on a digit/sign first char, which is never an
   ident/quote/&/* start, so no earlier branch is skipped. *)
let int_span_value s ra rb ~file ~lineno =
  let (neg, start) =
    if s.[ra] = '-' then (true, ra + 1)
    else if s.[ra] = '+' then (false, ra + 1)
    else (false, ra)
  in
  if start >= rb then None
  else begin
    let hex =
      start + 1 < rb && s.[start] = '0'
      && (s.[start + 1] = 'x' || s.[start + 1] = 'X')
    in
    let i0 = if hex then start + 2 else start in
    if i0 >= rb then None
    else begin
      let base = if hex then 16L else 10L in
      match pva_scan s rb hex base i0 0L false with
      | (Some acc, true) ->
          let c0 = s.[i0] in
          let first_digit =
            (c0 >= '0' && c0 <= '9')
            || (hex && ((c0 >= 'a' && c0 <= 'f')
                        || (c0 >= 'A' && c0 <= 'F')))
          in
          if first_digit then
            Some (Imm (if neg then Int64.neg acc else acc))
          else
            trap_at Trap.Forbidden_syntax ~file ~lineno
              ~msg:(Printf.sprintf "bad integer literal '%s'"
                      (String.sub s ra (rb - ra))) ()
      | _ -> None
    end
  end

let rec parse_value ctx tok ~file ~lineno =
  let tok = trim_gate tok in
  if tok = "" then
    trap_at Trap.Forbidden_syntax ~file ~lineno ~msg:"empty operand" ();
  (* unit 145: digit/sign-led pure int skips the cast-suffix
     scan and parse_value_atom's rechecks (see int_span_value) *)
  let int_fast =
    match tok.[0] with
    | '0' .. '9' | '+' | '-' ->
        int_span_value tok 0 (String.length tok) ~file ~lineno
    | _ -> None
  in
  match int_fast with
  | Some v -> v
  | None ->
  (* unit 113: pure-ident fast path -- the common operand shape;
     an ident cannot be a string/&/*/cast form, so this is exactly
     what parse_value_atom would return, minus the cast-suffix
     scan.  Non-idents fail is_ident at their first non-ident
     char (digit/quote/sign starts fail immediately). *)
  (* unit 116: &name/*name operand name bound once (was
     substring+trim in both the condition and the branch) *)
  let amp_name =
    if tok.[0] = '&' || tok.[0] = '*' then
      Some (trim_span_sub tok 1 (String.length tok))
    else None
  in
  if is_ident_fast tok then
    if const_mem ctx tok then Const_ref tok else Reg tok
  else if tok.[0] = '"' then Text_lit (decode_string_literal ~file ~lineno tok)
  else if
    (match amp_name with Some nm -> is_ident_fast nm | None -> false)
  then begin
    let nm = match amp_name with Some nm -> nm | None -> assert false in
    if const_mem ctx nm then Const_ref nm else Reg nm
  end
  else begin
    (* strip a trailing " as TYPE" cast suffix used by typed
       literals in assign/op/call/store positions: [0 as i64] *)
    let tok =
      (* unit 97: same [v as ty]/[v to ty] 3-token check by index
         scan, no split_ws allocation per operand *)
      let n = String.length tok in
      let a0 = pv_skip_sep tok n 0 in
      let a1 = pv_take_tok tok n a0 in
      let b0 = pv_skip_sep tok n a1 in
      if b0 >= n then tok
      else begin
        let b1 = pv_take_tok tok n b0 in
        let c0 = pv_skip_sep tok n b1 in
        if c0 >= n then tok
        else begin
          let c1 = pv_take_tok tok n c0 in
          if pv_skip_sep tok n c1 < n then tok
          else begin
            let kw = String.sub tok b0 (b1 - b0) in
            if kw = "as" || kw = "to" then String.sub tok a0 (a1 - a0)
            else tok
          end
        end
      end
    in
    parse_value_atom ctx tok ~file ~lineno
  end

and parse_value_atom ctx tok ~file ~lineno =
  if tok.[0] = '"' then Text_lit (decode_string_literal ~file ~lineno tok)
  else if is_ident_fast tok then
    if const_mem ctx tok then Const_ref tok else Reg tok
  else begin
    (* unit 101: is_int_pattern + parse_int_token fused into one
       scan. Pattern-true but parse-None (leading '_' after the
       sign/0x, e.g. 0x_1) still traps, as before. *)
    let s = trim_gate tok in
    let n = String.length s in
    let int_value =
      if n = 0 then None
      else begin
        let (neg, start) =
          if s.[0] = '-' then (true, 1)
          else if s.[0] = '+' then (false, 1)
          else (false, 0)
        in
        if start >= n then None
        else begin
          let hex =
            start + 1 < n && s.[start] = '0'
            && (s.[start + 1] = 'x' || s.[start + 1] = 'X')
          in
          let i0 = if hex then start + 2 else start in
          if i0 >= n then None
          else begin
            let base = if hex then 16L else 10L in
            (match pva_scan s n hex base i0 0L false with
             | (Some acc, true) ->
                 let c0 = s.[i0] in
                 let first_digit =
                   (c0 >= '0' && c0 <= '9')
                   || (hex && ((c0 >= 'a' && c0 <= 'f')
                               || (c0 >= 'A' && c0 <= 'F')))
                 in
                 if first_digit then
                   Some (Imm (if neg then Int64.neg acc else acc))
                 else
                   trap_at Trap.Forbidden_syntax ~file ~lineno
                     ~msg:(Printf.sprintf "bad integer literal '%s'" tok) ()
             | _ -> None)
          end
        end
      end
    in
    match int_value with
    | Some v -> v
    | None ->
        (try Float_lit (float_of_string tok)
         with _ ->
           (* dotted/qualified names and other atoms become text operands *)
           Text_lit tok)
  end

(* unit 138: base ident-end scan at top level (was a [go]
   closure + idx ref on every load/store line) *)
let rec pbo_ident_end tok n i =
  if i < n && Array.unsafe_get fb_ident (Char.code (String.unsafe_get tok i)) then pbo_ident_end tok n (i + 1)
  else i

let rec pbo_skip_blank tok n i =
  if i < n && (tok.[i] = ' ' || tok.[i] = '\t')
  then pbo_skip_blank tok n (i + 1) else i

let parse_base_offset tok ~file ~lineno =
  let tok = trim_gate tok in
  (* find + or - that follows an identifier *)
  let n = String.length tok in
  let base_end = pbo_ident_end tok n 0 in
  if base_end = 0 || Array.unsafe_get fb_class (Char.code tok.[0]) <> 1 then
    trap_at Trap.Forbidden_syntax ~file ~lineno
      ~msg:(Printf.sprintf "invalid base operand '%s'" tok) ();
  let base = String.sub tok 0 base_end in
  let idx = pbo_skip_blank tok n base_end in
  if idx >= n then (base, 0L)
  else begin
    let c = tok.[idx] in
    if c <> '+' && c <> '-' then
      trap_at Trap.Forbidden_syntax ~file ~lineno
        ~msg:(Printf.sprintf "invalid base+offset '%s'" tok) ();
    let offs = Util.trim (String.sub tok (idx + 1) (n - idx - 1)) in
    match parse_int_token ((if c = '-' then "-" else "") ^ offs) with
    | Some v -> (base, v)
    | None ->
        trap_at Trap.Forbidden_syntax ~file ~lineno
          ~msg:(Printf.sprintf "offset '%s' is not a constant (#def or integer expected; use ptr_add for register offsets)" offs) ()
  end

let append_inst ctx ln body =
  ctx.expanded_counter <- ctx.expanded_counter + 1;
  let inst =
    { body;
      source_line = ln.lineno;
      expanded_line = ctx.expanded_counter;
      upstream = ctx.pending_upstream;
      origin_file = ln.file;
      raw_src = ln.src; raw_off = ln.off; raw_len = ln.len;
      from_macro = ctx.macro_depth > 0 }
  in
  ctx.pending_upstream <- None;
  ctx.inst_count <- ctx.inst_count + 1;
  ctx.insts_rev <- inst :: ctx.insts_rev

let parse_ty tok ~file ~lineno =
  match parse_nominal_type tok with
  | Ok (ty, _) -> ty
  | Error _ ->
      trap_at Trap.Unsupported_type ~file ~lineno
        ~msg:(Printf.sprintf "unsupported type '%s'" (Util.trim tok)) ()

(* unit 190: option form at top level (was an Option.map closure
   on every store/op/atomic line carrying [as TYPE]) *)
let parse_ty_opt ~file ~lineno = function
  | None -> None
  | Some t -> Some (parse_ty t ~file ~lineno)

(* Split trailing "as TYPE" from an operand token sequence.
   unit 138: scans at top level (was find_rev/drop_last2/go
   closures on every store/op line) *)
let rec sat_find_rev = function
  | [] -> None
  | [ "as"; ty ] -> Some ty
  | [ "to"; ty ] -> Some ty
  | _ :: r -> sat_find_rev r

let rec sat_drop_last2 = function
  | [] -> []
  | [ _; _ ] -> []
  | x :: r -> x :: sat_drop_last2 r

let split_as_type toks =
  match sat_find_rev toks with
  | Some ty -> (sat_drop_last2 toks, Some ty)
  | None -> (toks, None)

let rec sos_go acc = function
  | [] -> (List.rev acc, [])
  | x :: r ->
      (match parse_ordering x with
       | Some _ -> (List.rev acc, x :: r)
       | None -> sos_go (x :: acc) r)

let split_ordering_suffix toks = sos_go [] toks

(* unit 116: parse_call_args scan as state-passing tail recursion
   (was ref loop + push closure).  Split semantics identical to
   unit 113: depth-0 commas, quote/escape state, pre-trimmed
   parts (same ws set). *)
(* unit 163: ws_tab + unsafe reads (was a 5-arm match +
   bounds-checked s.[a] per ws byte; table set verbatim) *)
let rec ca_skip_ws s a b =
  if a <= b
     && Array.unsafe_get ws_tab
          (Char.code (String.unsafe_get s a))
  then ca_skip_ws s (a + 1) b
  else a

let rec ca_skip_ws_rev s a b =
  if b >= a
     && Array.unsafe_get ws_tab
          (Char.code (String.unsafe_get s b))
  then ca_skip_ws_rev s a (b - 1)
  else b

let ca_part s start stop =
  let a = ca_skip_ws s start (stop - 1) in
  let b = ca_skip_ws_rev s a (stop - 1) in
  if b < a then "" else String.sub s a (b - a + 1)

(* unit 148: plain-run skips for the ca_scan/ca_scan_build
   state machines -- in-quote bytes other than quote/backslash
   and out-of-quote bytes other than quote/paren/comma leave
   depth/in_q/esc unchanged, so a run collapses to one scan
   with the same end state *)
let rec ca_skip_qrun s n j =
  if j < n then begin
    let c = String.unsafe_get s j in
    if c <> '"' && c <> '\\' then ca_skip_qrun s n (j + 1) else j
  end
  else j

let rec ca_skip_plain s n j =
  if j < n then begin
    let c = String.unsafe_get s j in
    if c <> '"' && c <> '(' && c <> ')' && c <> ','
    then ca_skip_plain s n (j + 1)
    else j
  end
  else j

let rec ca_scan s n i depth in_q esc start parts =
  if i >= n then List.rev (ca_part s start n :: parts)
  else
    let c = String.unsafe_get s i in
    if esc then ca_scan s n (i + 1) depth in_q false start parts
    else if c = '\\' && in_q then
      ca_scan s n (i + 1) depth in_q true start parts
    else if c = '"' then
      ca_scan s n (i + 1) depth (not in_q) false start parts
    else if in_q then
      ca_scan s n (ca_skip_qrun s n (i + 1)) depth in_q false
        start parts
    else if c = '(' then
      ca_scan s n (i + 1) (depth + 1) in_q false start parts
    else if c = ')' then
      ca_scan s n (i + 1) (depth - 1) in_q false start parts
    else if c = ',' && depth = 0 then
      ca_scan s n (i + 1) depth in_q false (i + 1)
        (ca_part s start i :: parts)
    else
      ca_scan s n (ca_skip_plain s n (i + 1)) depth in_q false
        start parts

(* unit 175: span form of ca_scan (was: trimmed part strings
   materialized per op operand, then parse_value re-scanned
   each).  Same state machine and ca_part trim bounds; an
   empty part is the empty span (ra, ra), exactly ca_part's
   "".  Parts stay unbuilt so the op path still parses the
   trailing type before evaluating operands (trap order). *)
let ca_part_span s start stop =
  let a = ca_skip_ws s start (stop - 1) in
  let b = ca_skip_ws_rev s a (stop - 1) in
  if b < a then (s, a, a) else (s, a, b + 1)

let rec ca_scan_spans s n i depth in_q esc start parts =
  if i >= n then List.rev (ca_part_span s start n :: parts)
  else
    let c = String.unsafe_get s i in
    if esc then ca_scan_spans s n (i + 1) depth in_q false start parts
    else if c = '\\' && in_q then
      ca_scan_spans s n (i + 1) depth in_q true start parts
    else if c = '"' then
      ca_scan_spans s n (i + 1) depth (not in_q) false start parts
    else if in_q then
      ca_scan_spans s n (ca_skip_qrun s n (i + 1)) depth in_q false
        start parts
    else if c = '(' then
      ca_scan_spans s n (i + 1) (depth + 1) in_q false start parts
    else if c = ')' then
      ca_scan_spans s n (i + 1) (depth - 1) in_q false start parts
    else if c = ',' && depth = 0 then
      ca_scan_spans s n (i + 1) depth in_q false (i + 1)
        (ca_part_span s start i :: parts)
    else
      ca_scan_spans s n (ca_skip_plain s n (i + 1)) depth in_q false
        start parts

(* unit 135: arg builder/split at top level (was build_one_span/
   build_one/present/split/build closures allocated per call plus
   trim_span/go per arg).  Semantics transcribed exactly from
   units 124/125/130. *)
let ca_trim_span s x b =
  let ra = ca_skip_ws s x (b - 1) in
  let rb = ca_skip_ws_rev s ra (b - 1) + 1 in
  (ra, if rb < ra then ra else rb)

(* unit 163: fb_ident table + unsafe read (fb_ident is
   Util.is_ident_char's set exactly: ident_start or digit;
   was a cross-module call + bounds check per ident byte) *)
let rec ca_ident_rest s rb i =
  i >= rb
  || (Array.unsafe_get fb_ident
        (Char.code (String.unsafe_get s i))
      && ca_ident_rest s rb (i + 1))

(* unit 175: parse_value over a pre-trimmed span (the op
   operand shape).  Branch order is parse_value's: digit/sign
   pure-int, pure ident, &/* ident (trim_span_sub bounds),
   else the materialized token through parse_value itself
   (quote/cast/float/text shapes, empty-span trap). *)
let value_of_span ctx s ra rb ~file ~lineno =
  if rb <= ra then parse_value ctx "" ~file ~lineno
  else
    let c0 = String.unsafe_get s ra in
    if (c0 >= '0' && c0 <= '9') || c0 = '+' || c0 = '-' then
      (match int_span_value s ra rb ~file ~lineno with
       | Some v -> v
       | None -> parse_value ctx (String.sub s ra (rb - ra)) ~file ~lineno)
    else if Array.unsafe_get fb_class (Char.code c0) = 1
            && ca_ident_rest s rb (ra + 1) then begin
      let name = String.sub s ra (rb - ra) in
      if const_mem ctx name then Const_ref name else Reg name
    end
    else if c0 = '&' || c0 = '*' then begin
      let (a2, b2) = ca_trim_span s (ra + 1) rb in
      if b2 > a2
         && Array.unsafe_get fb_class
              (Char.code (String.unsafe_get s a2)) = 1
         && ca_ident_rest s b2 (a2 + 1) then begin
        let name = String.sub s a2 (b2 - a2) in
        if const_mem ctx name then Const_ref name else Reg name
      end
      else parse_value ctx (String.sub s ra (rb - ra)) ~file ~lineno
    end
    else parse_value ctx (String.sub s ra (rb - ra)) ~file ~lineno

let ca_build_one_span ctx s start stop ~file ~lineno =
  let a = ca_skip_ws s start (stop - 1) in
  let b = ca_skip_ws_rev s a (stop - 1) + 1 in
  if b <= a then
    { acap = By_value; aval = parse_value ctx "" ~file ~lineno }
  else begin
    let (acap, (ra, rb)) =
      match s.[a] with
      | '&' ->
          if b - a >= 4 && s.[a + 1] = 'm' && s.[a + 2] = 'u'
             && s.[a + 3] = 't'
             && (a + 4 >= b || s.[a + 4] = ' ' || s.[a + 4] = '\t')
          then (Borrow, ca_trim_span s (a + 4) b)
          else (Borrow, ca_trim_span s (a + 1) b)
      | '^' -> (Move, ca_trim_span s (a + 1) b)
      | '*' -> (Raw, ca_trim_span s (a + 1) b)
      | _ -> (By_value, (a, b))
    in
    let aval =
      (* unit 128: ident rest is exactly parse_value's
         ident branch for every cap (rest is pre-trimmed) *)
      if rb > ra && Array.unsafe_get fb_class (Char.code s.[ra]) = 1
         && ca_ident_rest s rb (ra + 1)
      then begin
        let name = String.sub s ra (rb - ra) in
        if const_mem ctx name then Const_ref name else Reg name
      end
      else if rb > ra
              && (match s.[ra] with
                  | '0' .. '9' | '+' | '-' -> true
                  | _ -> false)
      then begin
        (* unit 145: pure-int arg built from the span (was a
           substring copy + full parse_value per int arg) *)
        match int_span_value s ra rb ~file ~lineno with
        | Some v -> v
        | None ->
            parse_value ctx (String.sub s ra (rb - ra)) ~file ~lineno
      end
      else
        parse_value ctx (String.sub s ra (rb - ra)) ~file ~lineno
    in
    { acap; aval }
  end

(* unit 170: one byte scan for quote/paren presence (was up to
   three index_from_opt rescans of the args span); bit0 quote,
   bit1 '(', bit2 ')'; early exit once every wanted bit is set *)
let rec ca_present_scan s b i want got =
  if got = want || i >= b then got
  else
    let got =
      match String.unsafe_get s i with
      | '"' -> got lor 1
      | '(' -> got lor 2
      | ')' -> got lor 4
      | _ -> got
    in
    ca_present_scan s b (i + 1) want got

let rec ca_split_build ctx args_text b start acc ~file ~lineno =
  match String.index_from_opt args_text start ',' with
  | Some i when i < b ->
      ca_split_build ctx args_text b (i + 1)
        (ca_build_one_span ctx args_text start i ~file ~lineno :: acc)
        ~file ~lineno
  | _ ->
      List.rev
        (ca_build_one_span ctx args_text start b ~file ~lineno :: acc)

(* unit 145: ca_scan fused with arg build -- the scan state
   machine is ca_scan's exactly (depth-0 commas, quote/escape),
   but each part is built in place from its span at the comma
   instead of materializing the trimmed part string, consing
   it, reversing, and re-trimming it in ca_build_one_span.
   ca_part trimmed [start, stop) and ca_build_one_span trims
   the same span, so the built arg is identical (empty part
   included); the scan itself never traps, and args still
   build left-to-right, so trap order is unchanged. *)
let rec ca_scan_build ctx s n i depth in_q esc start acc ~file ~lineno =
  if i >= n then
    List.rev (ca_build_one_span ctx s start n ~file ~lineno :: acc)
  else
    let c = String.unsafe_get s i in
    if esc then
      ca_scan_build ctx s n (i + 1) depth in_q false start acc
        ~file ~lineno
    else if c = '\\' && in_q then
      ca_scan_build ctx s n (i + 1) depth in_q true start acc
        ~file ~lineno
    else if c = '"' then
      ca_scan_build ctx s n (i + 1) depth (not in_q) false start acc
        ~file ~lineno
    else if in_q then
      ca_scan_build ctx s n (ca_skip_qrun s n (i + 1)) depth in_q
        false start acc ~file ~lineno
    else if c = '(' then
      ca_scan_build ctx s n (i + 1) (depth + 1) in_q false start acc
        ~file ~lineno
    else if c = ')' then
      ca_scan_build ctx s n (i + 1) (depth - 1) in_q false start acc
        ~file ~lineno
    else if c = ',' && depth = 0 then
      ca_scan_build ctx s n (i + 1) depth in_q false (i + 1)
        (ca_build_one_span ctx s start i ~file ~lineno :: acc)
        ~file ~lineno
    else
      ca_scan_build ctx s n (ca_skip_plain s n (i + 1)) depth in_q
        false start acc ~file ~lineno

(* unit 124: span form -- call rhs passes [open+1, close) of the
   rhs string directly (was: args_text substring copy + trim);
   parts/build identical, presence scans bounded by [b] *)
let parse_call_args_span ?(no_quote = false) ?(no_paren = false)
    ?(has_paren = false) ctx args_text a0 b0 ~file ~lineno =
  let a = ca_skip_ws args_text a0 (b0 - 1) in
  let b = ca_skip_ws_rev args_text a (b0 - 1) + 1 in
  if b <= a then []
  (* unit 144: [has_paren] = caller already proved '(' inside the
     span, so the presence scan outcome (ca_scan path) is known *)
  else if has_paren then
    ca_scan_build ctx args_text b a 0 false false a [] ~file ~lineno
  else if ca_present_scan args_text b a
            ((if no_quote then 0 else 1 lor 4)
             lor (if no_paren then 0 else 2)) 0 = 0
  then ca_split_build ctx args_text b a [] ~file ~lineno
  else ca_scan_build ctx args_text b a 0 false false a [] ~file ~lineno

let parse_call_args ctx args_text ~file ~lineno =
  parse_call_args_span ctx args_text 0 (String.length args_text)
    ~file ~lineno

(* unit 138: state-passing scan at top level (was depth/in_q/
   esc refs + go closure on every header/call paren match);
   branch order and state transitions identical *)
(* unit 149: plain-run skips -- outside quotes only
   quote/backslash/paren bytes change fmp state, inside only
   the quote byte does (backslash does not escape in-quote
   here, unlike ca_scan); run end state identical *)
let rec fmp_skip_plain s n j =
  if j < n then begin
    let c = String.unsafe_get s j in
    if c <> '"' && c <> '\\' && c <> '(' && c <> ')'
    then fmp_skip_plain s n (j + 1)
    else j
  end
  else j

let rec fmp_skip_qrun s n j =
  if j < n && String.unsafe_get s j <> '"' then
    fmp_skip_qrun s n (j + 1)
  else j

let rec fmp_scan s n i depth in_q esc =
  if i >= n then None
  else
    let c = String.unsafe_get s i in
    if esc then fmp_scan s n (i + 1) depth in_q false
    else if c = '\\' && not in_q then fmp_scan s n (i + 1) depth in_q true
    else if c = '"' then fmp_scan s n (i + 1) depth (not in_q) esc
    else if in_q then
      fmp_scan s n (fmp_skip_qrun s n (i + 1)) depth in_q esc
    else if c = '(' then fmp_scan s n (i + 1) (depth + 1) in_q esc
    else if c = ')' then
      if depth - 1 = 0 then Some i
      else fmp_scan s n (i + 1) (depth - 1) in_q esc
    else fmp_scan s n (fmp_skip_plain s n (i + 1)) depth in_q esc

let find_matching_paren s open_idx =
  fmp_scan s (String.length s) open_idx 0 false false

(* unit 137: paren scans at top level (was scan/jump closures
   allocated on every call) *)
(* unit 149: plain-run skips -- outside quotes only
   quote/paren bytes change pcr state (backslash plain),
   inside only quote/backslash do; run end state identical *)
let rec pcr_skip_plain s n j =
  if j < n then begin
    let c = String.unsafe_get s j in
    if c <> '"' && c <> '(' && c <> ')' then
      pcr_skip_plain s n (j + 1)
    else j
  end
  else j

let rec pcr_scan rhs n i in_q esc depth open_idx =
  if i >= n then (open_idx, None)
  else
    let c = String.unsafe_get rhs i in
    if esc then pcr_scan rhs n (i + 1) in_q false depth open_idx
    else if c = '\\' && in_q then
      pcr_scan rhs n (i + 1) in_q true depth open_idx
    else if c = '"' then pcr_scan rhs n (i + 1) (not in_q) false depth open_idx
    else if in_q then
      pcr_scan rhs n (ca_skip_qrun rhs n (i + 1)) in_q false depth
        open_idx
    else if c = '(' then
      if open_idx < 0 then pcr_scan rhs n (i + 1) false false 1 i
      else pcr_scan rhs n (i + 1) false false (depth + 1) open_idx
    else if c = ')' && open_idx >= 0 then
      if depth = 1 then (open_idx, Some i)
      else pcr_scan rhs n (i + 1) false false (depth - 1) open_idx
    else
      pcr_scan rhs n (pcr_skip_plain rhs n (i + 1)) false false depth
        open_idx

let rec pcr_jump rhs i depth nested =
  match String.index_from_opt rhs i '(',
        String.index_from_opt rhs i ')' with
  | None, None -> (None, nested)
  | Some _, None -> (None, nested)
  | None, Some c ->
      if depth = 1 then (Some c, nested)
      else pcr_jump rhs (c + 1) (depth - 1) nested
  | Some o, Some c ->
      if o < c then pcr_jump rhs (o + 1) (depth + 1) true
      else if depth = 1 then (Some c, nested)
      else pcr_jump rhs (c + 1) (depth - 1) nested

(* Parse "[dst =] call ..."/"[dst =] call_indirect ..." RHS text.
   unit 107b: single scan over [rhs] (was open-paren scan +
   find_matching_paren rescan + [rest] substring copy); trap
   order/messages unchanged, args still parsed before callee
   validation. *)
let parse_call_rhs ?known_indirect ?(pretrimmed = false) ctx rhs
    ~file ~lineno =
  (* unit 144: assignment caller passes an already-trimmed rhs *)
  let rhs = if pretrimmed then rhs else Util.trim rhs in
  (* unit 126: callers dispatching on first_word already know
     indirect-ness and the starts_word boundary holds there *)
  let indirect =
    match known_indirect with
    | Some b -> b
    | None -> Util.starts_with rhs "call_indirect"
  in
  let kw = if indirect then "call_indirect" else "call" in
  if known_indirect = None && not (starts_word rhs kw) then
    trap_at Trap.Forbidden_syntax ~file ~lineno
      ~msg:(Printf.sprintf "expected '%s ...'" kw) ();
  let n = String.length rhs in
  (* original open scan started with esc=true (first char of
     [rest] treated as escaped); [rest] began after kw+trim, so
     replicate by starting esc=true at the first non-ws index *)
  let start = ca_skip_ws rhs (String.length kw) (n - 1) in
  (* unit 150: no quote can sit in [0, start) -- the keyword
     matched at 0 and only ws follows it up to [start] *)
  let no_quote = String.index_from_opt rhs start '"' = None in
  (* unit 133: [nested] = args span contains '(' (depth exceeded
     1 while matching; no-quote path only, where present '(' in
     parse_call_args_span is exactly that) -> skip its rescan *)
  let (open_idx, close, nested) =
    (* unit 123: no quote anywhere -> in_q never set, esc only
       swallows the char at [start]; paren matching is memchr
       jumps between '(' / ')' (depth semantics identical,
       ')' before open ignored as in scan) *)
    if no_quote then begin
      match (if start + 1 > n then None
             else String.index_from_opt rhs (start + 1) '(') with
      | None -> (-1, None, false)
      | Some open_idx ->
          let (close, nested) = pcr_jump rhs (open_idx + 1) 1 false in
          (open_idx, close, nested)
    end
    else
      let (open_idx, close) = pcr_scan rhs n start false true 0 (-1) in
      (open_idx, close, true)
  in
  if open_idx < 0 then
    trap_at Trap.Forbidden_syntax ~file ~lineno
      ~msg:"call requires an argument list" ();
  let close =
    match close with
    | Some c -> c
    | None ->
        trap_at Trap.Forbidden_syntax ~file ~lineno
          ~msg:"unbalanced parentheses in call" ()
  in
  (* unit 124: span-trim then one sub (was sub + trim, two subs
     when ws present); unit 144: keep the span, the direct path
     validates in place and subs once, callee_text materializes
     only for indirect / trap paths *)
  let callee_a = ca_skip_ws rhs start (open_idx - 1) in
  let callee_b = ca_skip_ws_rev rhs callee_a (open_idx - 1) + 1 in
  let callee_text () =
    if callee_b <= callee_a then ""
    else String.sub rhs callee_a (callee_b - callee_a)
  in
  let carried_sig =
    if indirect then begin
      let tail =
        Util.trim (String.sub rhs (close + 1) (n - close - 1))
      in
      if tail = "" then None
      else begin
        let t =
          if Util.starts_with tail ":" then
            Util.trim (String.sub tail 1 (String.length tail - 1))
          else tail
        in
        let t =
          if String.length t >= 2 && t.[0] = '('
             && t.[String.length t - 1] = ')'
          then String.sub t 1 (String.length t - 2)
          else t
        in
        Some (Util.trim t)
      end
    end
    else None
  in
  let args =
    parse_call_args_span ~no_quote ~no_paren:(not nested)
      ~has_paren:(nested && no_quote) ctx rhs
      (open_idx + 1) close ~file ~lineno
  in
  if indirect then begin
    let callee_text = callee_text () in
    let fn =
      if is_ident_fast callee_text then
        if const_mem ctx callee_text then Const_ref callee_text
        else Reg callee_text
      else parse_value ctx callee_text ~file ~lineno
    in
    (fn, args, carried_sig)
  end
  else begin
    (* unit 144: in-place equivalent of strip '@' then
       is_ident fname || starts_with fname "\"" *)
    let fa =
      if callee_b > callee_a && rhs.[callee_a] = '@' then callee_a + 1
      else callee_a
    in
    if not
         (callee_b > fa
          && (rhs.[fa] = '"'
              || (Array.unsafe_get fb_class (Char.code rhs.[fa]) = 1
                  && ca_ident_rest rhs callee_b (fa + 1))))
    then
      trap_at Trap.Forbidden_syntax ~file ~lineno
        ~msg:(Printf.sprintf "invalid callee '%s'" (callee_text ())) ();
    (Reg (String.sub rhs fa (callee_b - fa)), args, carried_sig)
  end

let value_of_text ctx tok ~file ~lineno = parse_value ctx tok ~file ~lineno

(* ---------------- function headers ---------------- *)

(* unit 166: index form of Util.split_once_outside_quotes
   (same quote/escape state machine as Util.soq_loop; was two
   substring copies per call in parse_param / br / br_null) *)
let rec soq_index s sep n i in_q esc =
  if i >= n then -1
  else begin
    let c = String.unsafe_get s i in
    if esc then soq_index s sep n (i + 1) in_q false
    else if c = '\\' && in_q then soq_index s sep n (i + 1) in_q true
    else if c = '"' then soq_index s sep n (i + 1) (not in_q) esc
    else if c = sep && not in_q then i
    else soq_index s sep n (i + 1) in_q esc
  end

(* unit 166: parse_header '(' scan -- -1 iff no '(' outside
   quotes (the old split_once_outside_quotes trap condition),
   else the first '(' overall (the old find-from-0 result,
   quoted or not); was two substring copies + a find closure *)
let rec ph_open_scan s n i in_q esc first =
  if i >= n then -1
  else begin
    let c = String.unsafe_get s i in
    let first = if first < 0 && c = '(' then i else first in
    if esc then ph_open_scan s n (i + 1) in_q false first
    else if c = '\\' && in_q then
      ph_open_scan s n (i + 1) in_q true first
    else if c = '"' then ph_open_scan s n (i + 1) (not in_q) esc first
    else if c = '(' && not in_q then first
    else ph_open_scan s n (i + 1) in_q esc first
  end

(* unit 166: first split_ws token length + span equality for
   the @test flag loop (fw_len_scan/fw_eq_span are defined
   below parse_header; split_ws ws set is space/tab/CR) *)
let rec ph_tok_len s n i =
  if i < n then begin
    let c = String.unsafe_get s i in
    if c <> ' ' && c <> '\t' && c <> '\r' then ph_tok_len s n (i + 1)
    else i
  end
  else i

let rec ph_span_eq_go s word m i =
  i >= m
  || (String.unsafe_get s i = String.unsafe_get word i
      && ph_span_eq_go s word m (i + 1))

let ph_span_eq s len word =
  len = String.length word && ph_span_eq_go s word len 0

(* unit 166: header parameter walk at top level (was a
   List.iteri closure + two refs per header; frags arrive
   span-trimmed from ca_scan, trap/eval order verbatim) *)
let rec ph_params ctx frags idx total params variadic ~file ~lineno =
  match frags with
  | [] -> (List.rev params, variadic)
  | frag :: rest ->
      if frag = "..." then begin
        if idx <> total - 1 || params = [] then
          trap_at Trap.Forbidden_syntax ~file ~lineno
            ~msg:"'...' variadic marker must be last and follow a fixed parameter" ();
        ph_params ctx rest (idx + 1) total params true ~file ~lineno
      end
      else
        ph_params ctx rest (idx + 1) total
          (parse_param ctx frag ~file ~lineno :: params) variadic
          ~file ~lineno

and parse_param _ctx frag ~file ~lineno =
  (* unit 166: frag arrives trimmed (ca_scan part); the old
     re-trim was an identity scan.  Name/type are span trims
     of [rest] (was split_once substring copies + trims). *)
  if frag = "" then
    trap_at Trap.Forbidden_syntax ~file ~lineno ~msg:"empty parameter" ();
  let (pcap, rest) = parse_cap_prefix frag in
  let ci = soq_index rest ':' (String.length rest) 0 false false in
  if ci < 0 then
    trap_at Trap.Forbidden_syntax ~file ~lineno
      ~msg:"parameter requires ': type'" ()
  else begin
      let nm = trim_span_sub rest 0 ci in
      if not (is_ident_fast nm) then
        trap_at Trap.Forbidden_syntax ~file ~lineno
          ~msg:(Printf.sprintf "invalid parameter name '%s'" nm) ();
      let ty_text = trim_span_sub rest (ci + 1) (String.length rest) in
      (match parse_nominal_type ty_text with
       | Ok (ty, nominal) -> { pname = nm; pty = ty; pcap; pnominal = nominal }
       | Error _ ->
           trap_at Trap.Unsupported_type ~file ~lineno
             ~msg:(Printf.sprintf "unsupported parameter type '%s'" ty_text) ())
  end

let header_kind_of_prefix t =
  (* unit 166: every prefix starts with '@'; a non-'@' first
     byte matched nothing in the chain below *)
  if t = "" || t.[0] <> '@' then None
  else if starts_word t "@ffi_wrapper" then Some (Ffi_wrapper, "@ffi_wrapper")
  else if starts_word t "@extern" then Some (External, "@extern")
  else if starts_word t "@export" then Some (Exported, "@export")
  else if starts_word t "@test" then Some (Test_func, "@test")
  else if starts_word t "@gpu" then Some (Gpu, "@gpu")
  else if not (starts_word t "@const") then
    Some (Normal, "@")
  else None

let parse_header ctx ln ~entry =
  let t = trim_text ln in
  let (kind, prefix) =
    match header_kind_of_prefix t with
    | Some x -> x
    | None ->
        trap_at Trap.Forbidden_syntax ~file:ln.file ~lineno:ln.lineno
          ~msg:(Printf.sprintf "unrecognized declaration '%s'" t) ()
  in
  (* colon-less @export lines are contract declarations (.sai
     sidecars), treated like @extern declarations *)
  (* unit 166: span trims (was sub+trim copy pairs per header;
     t is trimmed and prefix-matched, so nonempty) *)
  let (kind, require_colon) =
    if kind = Exported && t.[String.length t - 1] <> ':' then (External, false)
    else (kind, kind <> External)
  in
  let body =
    let b = trim_span_sub t (String.length prefix) (String.length t) in
    if require_colon then begin
      let n = String.length b in
      if n = 0 || b.[n - 1] <> ':' then
        trap_at Trap.Forbidden_syntax ~file:ln.file ~lineno:ln.lineno
          ~msg:"function definition header must end with ':'" ();
      trim_span_sub b 0 (n - 1)
    end
    else if b <> "" && b.[String.length b - 1] = ':' then
      trim_span_sub b 0 (String.length b - 1)
    else b
  in
  let (body, ignored, should_panic) =
    if kind = Test_func then begin
      let rest = ref (Util.trim body) in
      let ign = ref false and sp = ref false in
      let changed = ref true in
      while !changed do
        changed := false;
        (* unit 166: first split_ws token as a span (rest is
           trimmed, so the token starts at 0; split_ws ws set
           is space/tab/CR exactly) *)
        let r = !rest in
        let tok_len = ph_tok_len r (String.length r) 0 in
        if not !ign && ph_span_eq r tok_len "ignored" then begin
          ign := true; changed := true;
          rest := trim_span_sub r 7 (String.length r)
        end
        else if not !sp && ph_span_eq r tok_len "should_panic" then begin
          sp := true; changed := true;
          rest := trim_span_sub r 12 (String.length r)
        end
      done;
      (!rest, !ign, !sp)
    end
    else (body, false, false)
  in
  let open_idx =
    let i = ph_open_scan body (String.length body) 0 false false (-1) in
    if i < 0 then
      trap_at Trap.Forbidden_syntax ~file:ln.file ~lineno:ln.lineno
        ~msg:"missing '(' in function header" ()
    else i
  in
  let name_text = trim_span_sub body 0 open_idx in
  if kind <> Test_func && not (is_ident_fast name_text) then
    trap_at Trap.Forbidden_syntax ~file:ln.file ~lineno:ln.lineno
      ~msg:(Printf.sprintf "invalid function name '%s'" name_text) ();
  if kind = Test_func && (String.length name_text < 2 || name_text.[0] <> '"') then
    trap_at Trap.Forbidden_syntax ~file:ln.file ~lineno:ln.lineno
      ~msg:"@test name must be a quoted string" ();
  let close =
    match find_matching_paren body open_idx with
    | Some c -> c
    | None ->
        trap_at Trap.Forbidden_syntax ~file:ln.file ~lineno:ln.lineno
          ~msg:"unbalanced '(' in function header" ()
  in
  let params_text = trim_span_sub body (open_idx + 1) close in
  let tail = trim_span_sub body (close + 1) (String.length body) in
  let (return_cap, return_ty, return_nominal, return_fallible) =
    if tail = "" then (None, Void, None, false)
    else if String.length tail < 2 || tail.[0] <> '-' || tail.[1] <> '>' then
      trap_at Trap.Forbidden_syntax ~file:ln.file ~lineno:ln.lineno
        ~msg:"expected '-> type' in function header" ()
    else begin
      let rt = trim_span_sub tail 2 (String.length tail) in
      let (fallible, rt) =
        let n = String.length rt in
        if n > 0 && rt.[n - 1] = '!' then
          (true, trim_span_sub rt 0 (n - 1))
        else (false, rt)
      in
      let (rcap_opt, rest) =
        let (c, r) = parse_cap_prefix rt in
        if c = By_value then (None, r) else (Some c, r)
      in
      (* unit 166: parse_cap_prefix already returns trimmed *)
      if rest <> "" && (rest.[0] = '*' || rest.[0] = '&' || rest.[0] = '^') then
        (rcap_opt, Ptr, None, fallible)
      else
        (match parse_nominal_type rest with
         | Ok (ty, nominal) -> (rcap_opt, ty, nominal, fallible)
         | Error _ ->
             trap_at Trap.Unsupported_type ~file:ln.file ~lineno:ln.lineno
               ~msg:(Printf.sprintf "unsupported return type '%s'" rest) ())
    end
  in
  let (params, is_variadic) =
    if params_text = "" then ([], false)
    else begin
      (* unit 166: ca_scan parts are split_top_level ',' +
         trim exactly (unit 121); top-level walk, no iteri
         closure / refs / per-'...' List.length *)
      let frags =
        ca_scan params_text (String.length params_text) 0 0 false false 0 []
      in
      ph_params ctx frags 0 (List.length frags) [] false
        ~file:ln.file ~lineno:ln.lineno
    end
  in
  ctx.sig_counter <- ctx.sig_counter + 1;
  { fid = ctx.sig_counter - 1;
    fname = name_text;
    params;
    fkind = kind;
    return_cap;
    return_ty;
    return_nominal;
    return_fallible;
    entry;
    is_variadic;
    ignored;
    should_panic }

(* ---------------- line classification ---------------- *)

(* unit 159: span form (was Util.trim + String.sub copies per
   ordinary line); trim ws set is is_ws_c's exactly, and the
   ident test is is_ident over [a, b-1) *)
let is_label_line t =
  let n = String.length t in
  (* unit 165: last-byte gate -- a last byte that is neither
     ':' nor ws is the trimmed end itself and not ':', so the
     tt_lo/tt_hi scans cannot change the outcome *)
  if n = 0 then false
  else begin
    let cl = String.unsafe_get t (n - 1) in
    if cl <> ':'
       && not (Array.unsafe_get ws_tab (Char.code cl))
    then false
    else begin
      let a = tt_lo t n 0 in
      let b = tt_hi t a n in
      b - a >= 2 && t.[b - 1] = ':'
      && Array.unsafe_get fb_class (Char.code t.[a]) = 1
      && ca_ident_rest t (b - 1) (a + 1)
    end
  end

(* unit 191: comma-join / mem / assoc / trim-map walks at top
   level (were String.concat over Util.drop, List.mem,
   List.assoc and Util.map Util.trim per store/atomic/va/
   macro line; element order and first-hit verbatim) *)
let rec join_comma_walk b = function
  | [] -> ()
  | [ x ] -> Buffer.add_string b x
  | x :: rest ->
      Buffer.add_string b x;
      Buffer.add_string b ", ";
      join_comma_walk b rest

let join_comma parts =
  match parts with
  | [] -> ""
  | [ x ] -> x
  | _ ->
      let b = Buffer.create 64 in
      join_comma_walk b parts;
      Buffer.contents b

let rec mem_str x = function
  | [] -> false
  | y :: rest -> x = y || mem_str x rest

let rec assoc_str x = function
  | [] -> raise Not_found
  | (k, v) :: rest -> if x = k then v else assoc_str x rest

let rec trim_map_walk acc = function
  | [] -> List.rev acc
  | x :: rest -> trim_map_walk (Util.trim x :: acc) rest

let rec check_forbidden_walk = function
  | [] -> ()
  | ln :: rest ->
      check_forbidden ln;
      check_forbidden_walk rest

let parse_store_like ctx rhs ~kind ~file ~lineno =
  (* rhs after "store": BASE+OFF, VALUE [as TY] ; atomic_store handled by caller *)
  ignore kind;
  (* unit 191: parts destructured directly (was List.length/
     List.nth/Util.drop+String.concat per store line; arity
     trap still precedes base parsing) *)
  let (p0, rest_parts) =
    match Util.split_top_level rhs ',' with
    | p0 :: (_ :: _ as rest) -> (p0, rest)
    | _ ->
        trap_at Trap.Forbidden_syntax ~file ~lineno
          ~msg:"store requires: store base+off, value [as type]" ()
  in
  let base_tok = Util.trim p0 in
  let (base, offset) = parse_base_offset base_tok ~file ~lineno in
  let rest = join_comma rest_parts in
  let toks = Util.split_ws rest in
  let (vtoks, ty_opt) = split_as_type toks in
  let vtext = String.concat " " vtoks in
  let value = value_of_text ctx vtext ~file ~lineno in
  let ty = parse_ty_opt ~file ~lineno ty_opt in
  (base, offset, value, ty)

(* unit 132: top-level span compares (was per-assignment-line
   fw_eq/fw_starts/first_word-cache/rest_of/one_dst closures);
   unit 138: the eq scan itself at top level (was a closure
   allocated on every fw_eq_span/fw_starts_span call) *)
let rec fw_eq_from s start kw len i =
  i >= len
  || (String.unsafe_get s (start + i) = String.unsafe_get kw i
      && fw_eq_from s start kw len (i + 1))

let fw_eq_span s start len kw =
  len = String.length kw && fw_eq_from s start kw len 0

let fw_starts_span s len kw =
  let m = String.length kw in
  len >= m && fw_eq_from s 0 kw m 0

(* unit 138: first-word start scan at top level (was a [go]
   closure per direct line; fw_len_scan below is the end scan) *)
let rec fw_start_scan t n i =
  if i < n && (t.[i] = ' ' || t.[i] = '\t' || t.[i] = '\r')
  then fw_start_scan t n (i + 1) else i

(* unit 136: first-word length scan at top level (was a [go]
   closure per assignment line) *)
let rec fw_len_scan rhs n i =
  if i < n && rhs.[i] <> ' ' && rhs.[i] <> '\t' && rhs.[i] <> '\r'
  then fw_len_scan rhs n (i + 1) else i

(* unit 136: special-keyword test gated by first char (was 16
   fw_eq_span/fw_starts_span calls per assignment line; a keyword
   whose first char differs can never match, so the result is
   identical) *)
(* unit 150: caller already computed is_call/is_indirect for the
   call branch below; reuse instead of re-comparing spans *)
let is_special_fw rhs fw_len is_call is_indirect =
  match rhs.[0] with
  | 'c' ->
      is_call || is_indirect
      || fw_eq_span rhs 0 fw_len "cmpxchg"
  | 'a' ->
      fw_eq_span rhs 0 fw_len "alloc"
      || fw_eq_span rhs 0 fw_len "arena_alloc"
      || fw_eq_span rhs 0 fw_len "atomic_load"
      || fw_starts_span rhs fw_len "atomic_rmw_"
      || fw_eq_span rhs 0 fw_len "assume_safe"
      || fw_eq_span rhs 0 fw_len "assume_borrow"
  | 's' -> fw_eq_span rhs 0 fw_len "stack_alloc"
  | 'l' -> fw_eq_span rhs 0 fw_len "load"
  | 't' -> fw_eq_span rhs 0 fw_len "take"
  | 'p' -> fw_eq_span rhs 0 fw_len "ptr_add"
  | 'r' -> fw_eq_span rhs 0 fw_len "rdtsc"
  | 'v' -> fw_eq_span rhs 0 fw_len "va_arg"
  | _ -> false

(* unit 137: op-rest scans at top level (was clean/rskip closures
   allocated on every op line) *)
(* unit 174: unsafe reads (i<n / i+1<n guarded) and a span
   floor for op_rskip so the op/load rest can stay a span of
   rhs instead of a trim_span_sub copy; lo=0 is the old shape *)
let rec op_rest_clean rest n i =
  i >= n
  || (let c = String.unsafe_get rest i in
      c <> '"' && c <> '\t' && c <> '\r'
      && not (c = ' ' && i + 1 < n
              && String.unsafe_get rest (i + 1) = ' ')
      && op_rest_clean rest n (i + 1))

let rec op_rskip rest lo i =
  if i >= lo && String.unsafe_get rest i <> ' '
  then op_rskip rest lo (i - 1) else i

let classify_assignment ctx ln lhs rhs =
  let file = ln.file and lineno = ln.lineno in
  (* unit 121: no-comma lhs (the common case) skips the
     one-element list; [lhs_names] is [] then and only the
     comma paths (cmpxchg multi-dst, op arity) consult it *)
  (* unit 150: find_assignment's fa_bounds already trimmed both
     spans (same ws set as Util.trim), so the per-line re-trims
     only rescanned both ends and returned the same strings *)
  let lhs_single =
    if String.index_opt lhs ',' = None then Some lhs else None
  in
  let lhs_names =
    match lhs_single with
    | Some _ -> []
    | None -> Util.map Util.trim (Util.split_on_char ',' lhs)
  in
  (* unit 128: first word as a span of the trimmed rhs (was a
     substring copy per assignment line); the string is
     materialized only for op dispatch / trap messages.
     Special keywords are disjoint from op names (58 ops, max
     length 12), so special-shape lines skip the op hash. *)
  let fw_len = fw_len_scan rhs (String.length rhs) 0 in
  (* unit 150: call-shape tests computed once (was fw_eq_span
     "call"/"call_indirect" in is_special_fw, again in the call
     branch condition, again for known_indirect, and again for
     the body constructor); fw_eq_span is length-gated, so
     non-call lines pay only the length compares *)
  let is_call = fw_eq_span rhs 0 fw_len "call" in
  let is_indirect = fw_eq_span rhs 0 fw_len "call_indirect" in
  let dst =
    if fw_eq_span rhs 0 fw_len "cmpxchg" then
      (match lhs_single with
       | Some d -> d
       | None ->
           (match lhs_names with
            | d :: _ -> d
            | [] ->
                trap_at Trap.Forbidden_syntax ~file ~lineno
                  ~msg:"expected a single destination register" ()))
    else
      (match lhs_single with
       | Some d -> d
       | None ->
           (match lhs_names with
            | [ d ] -> d
            | _ ->
                trap_at Trap.Forbidden_syntax ~file ~lineno
                  ~msg:"expected a single destination register" ()))
  in
  (* unit 127: op dispatch first -- op names are disjoint from
     every special keyword below (call/alloc/load/atomic_*/
     cmpxchg/ptr_add/assume_*/rdtsc/va_arg) and from the
     &/*/^/? prefix shapes, so this is the same branch the
     long else-if chain reached last, minus ~20 string
     compares per op line (inline, no closure).  Multi-dst
     op lines already trap
     in [dst] above, as before. *)
  match
    (if fw_len > 12 || fw_len = 0
        || Array.unsafe_get fb_class (Char.code rhs.[0]) <> 1
        || is_special_fw rhs fw_len is_call is_indirect
     then None
     else parse_op_kind (String.sub rhs 0 fw_len))
  with
  | Some op when lhs_single <> None || List.length lhs_names = 1 ->
         (* unit 101: when the rest has no quote/tab/CR/
            double-space, split_ws+concat is the identity, so
            find the trailing [as ty]/[to ty] by index scan
            instead of allocating the token list and re-joining
            it.  unit 174: the rest stays a span [lo,hi) of rhs
            (trim_span_sub's bounds, same ws_tab set) and
            ca_scan runs over the arg span in place -- was a
            rest copy plus an arg_text copy per op line; the
            non-clean fallback materializes the rest once,
            exactly the old string.  unit 175: operands stay
            spans (ca_scan_spans) and build via value_of_span
            after target_ty, preserving trap order. *)
         let rn = String.length rhs in
         let lo = tss_lo rhs rn fw_len in
         let hi = tss_hi rhs lo rn in
         let (arg_spans, ty_opt) =
           if hi <= lo then ([], None)
           else if not (op_rest_clean rhs hi lo) then begin
             let rest = String.sub rhs lo (hi - lo) in
             let toks0 = Util.split_ws rest in
             let (toks1, ty_opt) = split_as_type toks0 in
             let arg_text = String.concat " " toks1 in
             ((if arg_text = "" then []
               else ca_scan_spans arg_text (String.length arg_text)
                      0 0 false false 0 []),
              ty_opt)
           end
           else begin
             let ty0 = op_rskip rhs lo (hi - 1) + 1 in
             if ty0 = lo then
               (ca_scan_spans rhs hi lo 0 false false lo [], None)
             else begin
               let kw1 = ty0 - 1 in
               let kw0 = op_rskip rhs lo (kw1 - 1) + 1 in
               if fw_eq_span rhs kw0 (kw1 - kw0) "as"
                  || fw_eq_span rhs kw0 (kw1 - kw0) "to" then
                 ((if kw0 <= lo then []
                   else ca_scan_spans rhs (kw0 - 1) lo 0 false false lo []),
                  Some (String.sub rhs ty0 (hi - ty0)))
               else
                 (ca_scan_spans rhs hi lo 0 false false lo [], None)
             end
           end
         in
         (* unit 121: ca_scan parts are exactly split_top_level ','
            + trim (same quote/escape/depth state, same ws set);
            arity dispatch matches the list directly instead of
            List.length/List.nth per operand.  Present operands
            still evaluate in order before an arity trap. *)
         let target_ty = parse_ty_opt ~file ~lineno ty_opt in
         if op_is_unary op then
           (match arg_spans with
            | a :: _ ->
                let a = (let (s, ra, rb) = a in
                           value_of_span ctx s ra rb ~file ~lineno) in
                append_inst ctx ln (Op { dst; op; a; b = None; c = None; target_ty })
            | [] ->
                trap_at Trap.Forbidden_syntax ~file ~lineno
                  ~msg:(Printf.sprintf "unary op '%s' needs an operand" (String.sub rhs 0 fw_len)) ())
         else if op_is_ternary op then
           (match arg_spans with
            | a :: b :: c :: _ ->
                let a = (let (s, ra, rb) = a in
                           value_of_span ctx s ra rb ~file ~lineno) in
                let b = (let (s, ra, rb) = b in
                           value_of_span ctx s ra rb ~file ~lineno) in
                let c = (let (s, ra, rb) = c in
                           value_of_span ctx s ra rb ~file ~lineno) in
                append_inst ctx ln (Op { dst; op; a; b = Some b; c = Some c; target_ty })
            | a :: b :: [] ->
                ignore (let (s, ra, rb) = a in
                           value_of_span ctx s ra rb ~file ~lineno); ignore (let (s, ra, rb) = b in
                           value_of_span ctx s ra rb ~file ~lineno);
                trap_at Trap.Forbidden_syntax ~file ~lineno
                  ~msg:(Printf.sprintf "op '%s' needs three operands" (String.sub rhs 0 fw_len)) ()
            | a :: [] ->
                ignore (let (s, ra, rb) = a in
                           value_of_span ctx s ra rb ~file ~lineno);
                trap_at Trap.Forbidden_syntax ~file ~lineno
                  ~msg:(Printf.sprintf "op '%s' needs three operands" (String.sub rhs 0 fw_len)) ()
            | [] ->
                trap_at Trap.Forbidden_syntax ~file ~lineno
                  ~msg:(Printf.sprintf "op '%s' needs three operands" (String.sub rhs 0 fw_len)) ())
         else
           (match arg_spans with
            | a :: b :: _ ->
                let a = (let (s, ra, rb) = a in
                           value_of_span ctx s ra rb ~file ~lineno) in
                let b = (let (s, ra, rb) = b in
                           value_of_span ctx s ra rb ~file ~lineno) in
                append_inst ctx ln (Op { dst; op; a; b = Some b; c = None; target_ty })
            | a :: [] ->
                (* unary-looking use of a binary op name: treat as assign-like op with zero *)
                let a = (let (s, ra, rb) = a in
                           value_of_span ctx s ra rb ~file ~lineno) in
                append_inst ctx ln
                  (Op { dst; op; a; b = Some (Imm 0L); c = None; target_ty })
            | [] ->
                trap_at Trap.Forbidden_syntax ~file ~lineno
                  ~msg:(Printf.sprintf "op '%s' needs operands" (String.sub rhs 0 fw_len)) ())
  | _ ->
  if is_call || is_indirect then begin
    let (fnv, args, carried) = parse_call_rhs ~known_indirect:is_indirect ~pretrimmed:true ctx rhs ~file ~lineno in
    match fnv with
    | Reg fname ->
        let body =
          if is_indirect then
            Call_indirect { dst = Some dst; fn = Reg fname; args; carried_sig = carried }
          else Call { dst = Some dst; func = fname; args }
        in
        append_inst ctx ln body
    | other ->
        append_inst ctx ln
          (Call_indirect { dst = Some dst; fn = other; args; carried_sig = carried })
         
  end
  else if fw_eq_span rhs 0 fw_len "alloc" && starts_word rhs "alloc" then
    append_inst ctx ln (Alloc { dst; size = value_of_text ctx (trim_span_sub rhs 5 (String.length rhs)) ~file ~lineno; stack = false; arena = false })
  else if fw_eq_span rhs 0 fw_len "arena_alloc" then
    (* arena_alloc N: ownership transfers to the arena/GC at birth.
       Referee never demands !p (no MemoryLeak) and no backend ever
       recycles the block on !p; reclaimed whole-arena only.  This is
       the sanctioned escape shape for GC-heap allocators (komodo
       59991): derived pointers may outlive the root register. *)
    append_inst ctx ln (Alloc { dst; size = value_of_text ctx (trim_span_sub rhs 11 (String.length rhs)) ~file ~lineno; stack = false; arena = true })
  else if fw_eq_span rhs 0 fw_len "stack_alloc" then
    append_inst ctx ln (Alloc { dst; size = value_of_text ctx (trim_span_sub rhs 11 (String.length rhs)) ~file ~lineno; stack = true; arena = false })
  else if fw_eq_span rhs 0 fw_len "load" || fw_eq_span rhs 0 fw_len "take" then begin
    let is_take = fw_eq_span rhs 0 fw_len "take" in
    (* unit 165: clean-span as/to split (was split_ws + concat
       per load/take line; same clean condition and index
       logic as the op path, unit 101 -- split_ws+concat is
       the identity on a clean rest, and the trailing
       [as ty]/[to ty] is its last two space-separated toks).
       unit 174: rest stays a span of rhs (was trim_span_sub
       copy + btext sub; now btext is the only copy, and the
       non-clean fallback materializes the rest once) *)
    let rn = String.length rhs in
    let lo = tss_lo rhs rn 4 in
    let hi = tss_hi rhs lo rn in
    let (btext, ty_opt) =
      if hi <= lo then ("", None)
      else if not (op_rest_clean rhs hi lo) then begin
        let rest = String.sub rhs lo (hi - lo) in
        let toks = Util.split_ws rest in
        let (btoks, ty_opt) = split_as_type toks in
        (String.concat " " btoks, ty_opt)
      end
      else begin
        let ty0 = op_rskip rhs lo (hi - 1) + 1 in
        if ty0 = lo then (String.sub rhs lo (hi - lo), None)
        else begin
          let kw1 = ty0 - 1 in
          let kw0 = op_rskip rhs lo (kw1 - 1) + 1 in
          if fw_eq_span rhs kw0 (kw1 - kw0) "as"
             || fw_eq_span rhs kw0 (kw1 - kw0) "to" then
            ((if kw0 <= lo then ""
              else String.sub rhs lo (kw0 - 1 - lo)),
             Some (String.sub rhs ty0 (hi - ty0)))
          else (String.sub rhs lo (hi - lo), None)
        end
      end
    in
    let (base, offset) = parse_base_offset btext ~file ~lineno in
    let ty =
      match ty_opt with Some t -> parse_ty t ~file ~lineno | None -> I64
    in
    append_inst ctx ln (Load { dst; base; offset; ty; is_take })
  end
  else if fw_eq_span rhs 0 fw_len "atomic_load" then begin
    let rest = trim_span_sub rhs 11 (String.length rhs) in
    let toks0 = Util.split_ws rest in
    let (toks1, ords1) = split_ordering_suffix toks0 in
    let (btoks, ty_opt) = split_as_type toks1 in
    let (base, offset) = parse_base_offset (String.concat " " btoks) ~file ~lineno in
    let ty = match ty_opt with Some t -> parse_ty t ~file ~lineno | None -> U64 in
    let ordering =
      match ords1 with
      | [ o ] -> (match parse_ordering o with Some x -> x | None -> Seq_cst)
      | _ -> Seq_cst
    in
    append_inst ctx ln (Atomic_load { dst; base; offset; ty; ordering })
  end
  else if fw_starts_span rhs fw_len "atomic_rmw_" && not (fw_eq_span rhs 0 fw_len "atomic_rmw") then begin
    let opname = String.sub rhs 11 (fw_len - 11) in
    let rmw_op =
      match parse_rmw_op opname with
      | Some o -> o
      | None ->
          trap_at Trap.Forbidden_syntax ~file ~lineno
            ~msg:(Printf.sprintf "unknown atomic_rmw op '%s'" opname) ()
    in
    let rest = trim_span_sub rhs fw_len (String.length rhs) in
    let (p0, p1) =
      match Util.split_top_level rest ',' with
      | p0 :: p1 :: _ -> (p0, p1)
      | _ ->
          trap_at Trap.Forbidden_syntax ~file ~lineno
            ~msg:"atomic_rmw requires base+off, value" ()
    in
    let (base, offset) = parse_base_offset (Util.trim p0) ~file ~lineno in
    let rest2 = Util.trim p1 in
    let toks0 = Util.split_ws rest2 in
    let (toks1, ords) = split_ordering_suffix toks0 in
    let (vtoks, ty_opt) = split_as_type toks1 in
    let value = value_of_text ctx (String.concat " " vtoks) ~file ~lineno in
    let ordering =
      match ords with [ o ] -> (match parse_ordering o with Some x -> x | None -> Seq_cst) | _ -> Seq_cst
    in
    let ty = parse_ty_opt ~file ~lineno ty_opt in
    append_inst ctx ln (Atomic_rmw { dst; base; offset; value; rmw_op; ordering; ty })
  end
  else if fw_eq_span rhs 0 fw_len "cmpxchg" then begin
    let (dst', ok') =
      match lhs_single with
      | Some d -> (d, None)
      | None ->
          (match lhs_names with
           | [ d ] -> (d, None)
           | [ d; o ] -> (d, Some o)
           | _ ->
               trap_at Trap.Forbidden_syntax ~file ~lineno
                 ~msg:"cmpxchg destination is 'dst' or 'dst, ok'" ())
    in
    let rest = trim_span_sub rhs 7 (String.length rhs) in
    let (p0, p1, p2) =
      match Util.split_top_level rest ',' with
      | p0 :: p1 :: p2 :: _ -> (p0, p1, p2)
      | _ ->
          trap_at Trap.Forbidden_syntax ~file ~lineno
            ~msg:"cmpxchg requires base+off, expected, new" ()
    in
    let (base, offset) = parse_base_offset (Util.trim p0) ~file ~lineno in
    let expected = value_of_text ctx (Util.trim p1) ~file ~lineno in
    let third = Util.trim p2 in
    let toks0 = Util.split_ws third in
    let (toks1, ords) = split_ordering_suffix toks0 in
    let (vtoks, ty_opt) = split_as_type toks1 in
    let new_value = value_of_text ctx (String.concat " " vtoks) ~file ~lineno in
    let (succ, fail) =
      match ords with
      | [ a; b ] ->
          (parse_ordering a, parse_ordering b)
      | [ a ] -> (parse_ordering a, None)
      | _ -> (None, None)
    in
    let ty = parse_ty_opt ~file ~lineno ty_opt in
    (* sci atomic.zig cmpxchgFailureAllowed, with its defaults:
       no ordering -> (seq_cst, acquire); one ordering X ->
       (X, acquire); two -> (success, failure) as written *)
    let (eff_succ, eff_fail) =
      match (succ, fail) with
      | Some so, Some fo -> (so, fo)
      | Some so, None -> (so, Acquire)
      | None, Some fo -> (Seq_cst, fo)
      | None, None -> (Seq_cst, Acquire)
    in
    let allowed =
      match eff_succ with
      | Relaxed -> eff_fail = Relaxed
      | Acquire | Acq_rel -> eff_fail = Relaxed || eff_fail = Acquire
      | Release -> eff_fail = Relaxed
      | Seq_cst ->
          eff_fail = Relaxed || eff_fail = Acquire || eff_fail = Seq_cst
    in
    if not allowed then
      trap_at Trap.Invalid_atomic_ordering ~file ~lineno
        ~msg:"invalid cmpxchg ordering combination" ();
    append_inst ctx ln
      (Cmpxchg { dst = dst'; ok = ok'; base; offset; expected; new_value; ty;
                 succ_ordering = succ; fail_ordering = fail })
     
  end
  else if fw_eq_span rhs 0 fw_len "ptr_add" then begin
    let rest = trim_span_sub rhs 7 (String.length rhs) in
    let (p0, p1) =
      match Util.split_top_level rest ',' with
      | [ p0; p1 ] -> (p0, p1)
      | _ ->
          trap_at Trap.Forbidden_syntax ~file ~lineno
            ~msg:"ptr_add requires base, offset" ()
    in
    let base = Util.trim p0 in
    if not (is_ident_fast base) then
      trap_at Trap.Forbidden_syntax ~file ~lineno ~msg:"ptr_add base must be a register" ();
    let off = value_of_text ctx (Util.trim p1) ~file ~lineno in
    append_inst ctx ln (Ptr_add { dst; base; off })
  end
  (* unit 165: prefix byte checks (was cross-module
     Util.starts_with per assignment line reaching here) *)
  else if String.length rhs >= 4 && rhs.[0] = '&' && rhs.[1] = 'm'
          && rhs.[2] = 'u' && rhs.[3] = 't'
          && (String.length rhs = 4 || rhs.[4] = ' ' || rhs.[4] = '\t') then begin
    let src = trim_span_sub rhs 4 (String.length rhs) in
    if not (is_ident_fast src) && not (const_mem ctx src) then
      trap_at Trap.Forbidden_syntax ~file ~lineno ~msg:"borrow source must be a register or @const" ();
    append_inst ctx ln (Borrow { dst; src; mut = true })
  end
  else if String.length rhs >= 1 && rhs.[0] = '&'
          && not (String.length rhs >= 2 && rhs.[1] = '@') then begin
    let src = trim_span_sub rhs 1 (String.length rhs) in
    if not (is_ident_fast src) then
      trap_at Trap.Forbidden_syntax ~file ~lineno ~msg:"borrow source must be a register" ();
    append_inst ctx ln (Borrow { dst; src; mut = false })
  end
  else if String.length rhs >= 1 && rhs.[0] = '*'
          && is_ident_fast (trim_span_sub rhs 1 (String.length rhs)) then begin
    let src = trim_span_sub rhs 1 (String.length rhs) in
    append_inst ctx ln (Raw_cast { dst; src })
  end
  else if String.length rhs >= 1 && rhs.[0] = '^' then begin
    let srcv = value_of_text ctx (trim_span_sub rhs 1 (String.length rhs)) ~file ~lineno in
    append_inst ctx ln (Assign { dst; src = srcv })
  end
  else if String.length rhs >= 1 && rhs.[0] = '?' then begin
    let src = trim_span_sub rhs 1 (String.length rhs) in
    if not (is_ident_fast src) then
      trap_at Trap.Forbidden_syntax ~file ~lineno ~msg:"? source must be a register" ();
    append_inst ctx ln (Try_op { dst; src })
  end
  else if fw_eq_span rhs 0 fw_len "assume_safe" then begin
    let src = Util.trim (trim_span_sub rhs 11 (String.length rhs)) in
    append_inst ctx ln (Assume_safe { dst; src })
  end
  else if fw_eq_span rhs 0 fw_len "assume_borrow" then begin
    let rest = trim_span_sub rhs 13 (String.length rhs) in
    let (src, mut) =
      match Util.split_top_level rest ',' with
      | p0 :: p1 :: _ -> (Util.trim p0, Util.trim p1 = "mut")
      | [ p0 ] -> (Util.trim p0, false)
      | [] -> (Util.trim (List.nth [] 0), false)
    in
    append_inst ctx ln (Assume_borrow { dst; src; mut })
  end
  else if fw_eq_span rhs 0 fw_len "rdtsc" then
    append_inst ctx ln (Rdtsc dst)
  else if fw_eq_span rhs 0 fw_len "va_arg" then begin
    let rest = trim_span_sub rhs 6 (String.length rhs) in
    let inner =
      let r = Util.trim rest in
      if Util.starts_with r "(" && Util.ends_with r ")" then
        String.sub r 1 (String.length r - 2)
      else r
    in
    let operands = trim_map_walk [] (Util.split_top_level inner ',') in
    append_inst ctx ln (Va_op { what = "va_arg"; operands })
  end
  else begin
    (* plain assign: dst = value (op names dispatched above) *)
    let src = value_of_text ctx rhs ~file ~lineno in
    append_inst ctx ln (Assign { dst; src })
  end

let classify_direct ctx ln t =
  let file = ln.file and lineno = ln.lineno in
  (* unit 129: first word as a span of [t] (was a substring copy
     per direct line + long else-if string compares; unit 128
     did the assignment side).  Span bounds replicate
     Util.first_word exactly (skip space/tab/CR, then to
     space/tab/CR or end); the string materializes only where
     a branch needs it (rest_of length, va_op name, trap msg).
     Branch order unchanged. *)
  let n_t = String.length t in
  (* unit 138: top-level scans (was two [go] closures per
     direct line); bounds identical *)
  let fw_start = fw_start_scan t n_t 0 in
  let fw_len = fw_len_scan t n_t fw_start - fw_start in
  (* unit 131: first-word kind dispatch by (length, first char);
     the fw_eq chain cost up to ~11 closure calls per direct line.
     Kinds are mutually exclusive (unique first word), so branch
     selection is identical; !/^/? prefix lines and panic( forms
     never match a kind and keep their original checks. *)
  let kind =
    if fw_len = 0 then 0
    else
      match (fw_len, t.[fw_start]) with
      | 5, 's' -> if fw_eq_span t fw_start fw_len "store" then 1 else 0
      | 12, 'a' -> if fw_eq_span t fw_start fw_len "atomic_store" then 2 else 0
      | 3, 'j' -> if fw_eq_span t fw_start fw_len "jmp" then 3 else 0
      | 7, 'b' -> if fw_eq_span t fw_start fw_len "br_null" then 4 else 0
      | 2, 'b' -> if fw_eq_span t fw_start fw_len "br" then 5 else 0
      | 4, 'c' -> if fw_eq_span t fw_start fw_len "call" then 6 else 0
      | 13, 'c' -> if fw_eq_span t fw_start fw_len "call_indirect" then 7 else 0
      | 6, 'r' -> if fw_eq_span t fw_start fw_len "return" then 8 else 0
      | 3, 'r' -> if fw_eq_span t fw_start fw_len "ret" then 8 else 0
      | 5, 'p' -> if fw_eq_span t fw_start fw_len "panic" then 9 else 0
      | 9, 'p' -> if fw_eq_span t fw_start fw_len "panic_msg" then 9 else 0
      | 5, 'f' -> if fw_eq_span t fw_start fw_len "fence" then 10 else 0
      | 8, 't' -> if fw_eq_span t fw_start fw_len "transfer" then 11 else 0
      | 6, 'm' ->
          if fw_eq_span t fw_start fw_len "memcpy" then 12
          else if fw_eq_span t fw_start fw_len "memset" then 14 else 0
      | 7, 'm' -> if fw_eq_span t fw_start fw_len "memmove" then 13 else 0
      | 4, 'w' -> if fw_eq_span t fw_start fw_len "wipe" then 15 else 0
      | 6, 'l' -> if fw_eq_span t fw_start fw_len "lfence" then 16 else 0
      | 4, 'v' -> if fw_eq_span t fw_start fw_len "verw" then 16 else 0
      | 8, 'v' -> if fw_eq_span t fw_start fw_len "va_start" then 17 else 0
      | 6, 'v' -> if fw_eq_span t fw_start fw_len "va_end" then 17 else 0
      | _ -> 0
  in
  (* unit 165: prefix byte checks (was cross-module
     Util.starts_with per direct line; [t] may be empty) *)
  if n_t > 0 && t.[0] = '!' then begin
    let reg = trim_span_sub t 1 (String.length t) in
    if not (is_ident_fast reg) then
      trap_at Trap.Forbidden_syntax ~file ~lineno ~msg:"release requires a register: !reg" ();
    append_inst ctx ln (Release reg)
  end
  else if n_t > 0 && t.[0] = '^' then begin
    let reg = trim_span_sub t 1 (String.length t) in
    if not (is_ident_fast reg) then
      trap_at Trap.Forbidden_syntax ~file ~lineno ~msg:"move requires a register: ^reg" ();
    append_inst ctx ln (Move_inst reg)
  end
  else if kind = 1 then begin
    let (base, offset, value, ty) =
      parse_store_like ctx (trim_span_sub t 5 (String.length t)) ~kind:"store" ~file ~lineno
    in
    append_inst ctx ln (Store { base; offset; value; ty })
  end
  else if kind = 2 then begin
    let rest = trim_span_sub t 12 (String.length t) in
    let (p0, rest_parts) =
      match Util.split_top_level rest ',' with
      | p0 :: (_ :: _ as rest) -> (p0, rest)
      | _ ->
          trap_at Trap.Forbidden_syntax ~file ~lineno
            ~msg:"atomic_store requires base+off, value" ()
    in
    let (base, offset) = parse_base_offset (Util.trim p0) ~file ~lineno in
    let rest2 = join_comma rest_parts in
    let toks0 = Util.split_ws rest2 in
    let (toks1, ords) = split_ordering_suffix toks0 in
    let (vtoks, ty_opt) = split_as_type toks1 in
    let ty = parse_ty_opt ~file ~lineno ty_opt in
    let value = value_of_text ctx (String.concat " " vtoks) ~file ~lineno in
    let ordering =
      match ords with [ o ] -> (match parse_ordering o with Some x -> x | None -> Seq_cst) | _ -> Seq_cst
    in
    append_inst ctx ln (Atomic_store { base; offset; value; ordering; ty })
  end
  else if kind = 3 then begin
    let label = trim_span_sub t 3 (String.length t) in
    if not (is_ident_fast label) then
      trap_at Trap.Forbidden_syntax ~file ~lineno ~msg:"jmp requires a label" ();
    append_inst ctx ln (Jmp label)
  end
  else if kind = 4 then begin
    (* unit 166: span form (was split_once substring copies +
       trim copies + split_top_level/map-trim per br line;
       ca_scan parts are split_top_level ',' + trim exactly,
       and the old outer labels trim cannot change the parts) *)
    let rest = trim_span_sub t 7 (String.length t) in
    let n = String.length rest in
    let i = soq_index rest '-' n 0 false false in
    if i < 0 then
      trap_at Trap.Forbidden_syntax ~file ~lineno
        ~msg:"br_null requires 'reg -> L_NULL, L_NOTNULL'" ()
    else begin
      let a0 = tss_lo rest n (i + 1) in
      if a0 >= n || rest.[a0] <> '>' then
        trap_at Trap.Forbidden_syntax ~file ~lineno ~msg:"br_null requires 'reg -> L_NULL, L_NOTNULL'" ();
      let labels = ca_scan rest n (a0 + 1) 0 false false (a0 + 1) [] in
      (match labels with
       | [ a; b ] ->
           append_inst ctx ln
             (Br_null { reg = trim_span_sub rest 0 i; null_label = a; notnull_label = b })
       | _ ->
           trap_at Trap.Forbidden_syntax ~file ~lineno
             ~msg:"br_null requires two labels" ())
    end
  end
  else if kind = 5 then begin
    (* unit 166: span form, as br_null above *)
    let rest = trim_span_sub t 2 (String.length t) in
    let n = String.length rest in
    let i = soq_index rest '-' n 0 false false in
    if i < 0 then
      trap_at Trap.Forbidden_syntax ~file ~lineno
        ~msg:"br requires 'cond -> L1, L2'" ()
    else begin
      let a0 = tss_lo rest n (i + 1) in
      if a0 >= n || rest.[a0] <> '>' then
        trap_at Trap.Forbidden_syntax ~file ~lineno ~msg:"br requires 'cond -> L1, L2'" ();
      let labels = ca_scan rest n (a0 + 1) 0 false false (a0 + 1) [] in
      (match labels with
       | [ a; b ] ->
           append_inst ctx ln
             (Br { cond = trim_span_sub rest 0 i; then_label = a; else_label = b })
       | _ ->
           trap_at Trap.Forbidden_syntax ~file ~lineno ~msg:"br requires two labels" ())
    end
  end
  else if kind = 6 || kind = 7 then begin
    let (fnv, args, carried) = parse_call_rhs ~known_indirect:(fw_eq_span t fw_start fw_len "call_indirect") ctx t ~file ~lineno in
    (match fnv with
     | Reg fname when fw_eq_span t fw_start fw_len "call" ->
         append_inst ctx ln (Call { dst = None; func = fname; args })
     | other ->
         append_inst ctx ln
           (Call_indirect { dst = None; fn = other; args; carried_sig = carried }))
  end
  else if n_t > 0 && t.[0] = '?' then begin
    let src = trim_span_sub t 1 (String.length t) in
    if not (is_ident_fast src) then
      trap_at Trap.Forbidden_syntax ~file ~lineno ~msg:"bare ? requires a register" ();
    append_inst ctx ln (Try_bare src)
  end
  else if kind = 8 then begin
    let rest = trim_span_sub t fw_len (String.length t) in
    if rest = "" then append_inst ctx ln (Return None)
    else begin
      let tok =
        if rest.[0] = '^' then String.sub rest 1 (String.length rest - 1)
        else rest
      in
      append_inst ctx ln (Return (Some (value_of_text ctx tok ~file ~lineno)))
    end
  end
  else if kind = 9 ||
          (n_t >= 6 && t.[0] = 'p' && t.[1] = 'a' && t.[2] = 'n'
           && t.[3] = 'i' && t.[4] = 'c' && t.[5] = '(')
          || (n_t >= 10 && t.[0] = 'p' && t.[1] = 'a' && t.[2] = 'n'
              && t.[3] = 'i' && t.[4] = 'c' && t.[5] = '_'
              && t.[6] = 'm' && t.[7] = 's' && t.[8] = 'g'
              && t.[9] = '(') then begin
    let is_msg =
      n_t >= 9 && t.[0] = 'p' && t.[1] = 'a' && t.[2] = 'n'
      && t.[3] = 'i' && t.[4] = 'c' && t.[5] = '_'
      && t.[6] = 'm' && t.[7] = 's' && t.[8] = 'g'
    in
    let rest = trim_span_sub t (if is_msg then 9 else 5) (String.length t) in
    let inner =
      let n = String.length rest in
      if n >= 2 && rest.[0] = '(' && rest.[n - 1] = ')' then
        String.sub rest 1 (n - 2)
      else rest
    in
    (* unit 166: ca_scan parts = split_top_level ',' + trim *)
    let parts = ca_scan inner (String.length inner) 0 0 false false 0 [] in
    let panic_code tok =
      match value_of_text ctx tok ~file ~lineno with
      | (Reg _ | Const_ref _ | Imm _ | Imm_u _) as v -> v
      | Float_lit _ | Text_lit _ ->
          trap_at Trap.Forbidden_syntax ~file ~lineno
            ~msg:"panic code must be an integer literal or register" ()
    in
    if not is_msg then begin
      let code =
        match parts with
        | [ c ] -> panic_code c
        | _ ->
            trap_at Trap.Forbidden_syntax ~file ~lineno
              ~msg:"panic requires one code argument" ()
      in
      append_inst ctx ln (Panic code)
    end
    else begin
      let (code, msg, len) =
        match parts with
        | [ c; m; l ] ->
            (panic_code c,
             Some (value_of_text ctx m ~file ~lineno),
             Some (value_of_text ctx l ~file ~lineno))
        | [ c ] -> (panic_code c, None, None)
        | _ ->
            trap_at Trap.Forbidden_syntax ~file ~lineno
              ~msg:"panic_msg requires (code, ptr, len)" ()
      in
      append_inst ctx ln (Panic_msg { code; msg; len })
    end
  end
  else if kind = 10 then begin
    let rest = trim_span_sub t 5 (String.length t) in
    let ordering =
      if rest = "" then None
      else parse_ordering rest
    in
    (match ordering with
     | None when rest <> "" ->
         trap_at Trap.Invalid_atomic_ordering ~file ~lineno
           ~msg:(Printf.sprintf "invalid fence ordering '%s'" rest) ();
     | _ -> append_inst ctx ln (Fence ordering))
  end
  else if kind = 11 then begin
    let rest = trim_span_sub t 8 (String.length t) in
    let parts = ca_scan rest (String.length rest) 0 0 false false 0 [] in
    (match parts with
     | [ c; v ] -> append_inst ctx ln (Transfer { container = c; value_reg = v })
     | _ ->
         trap_at Trap.Forbidden_syntax ~file ~lineno
           ~msg:"transfer requires container, value" ());
  end
  else if kind = 12 || kind = 13 then begin
    let rest = trim_span_sub t fw_len (String.length t) in
    let parts = ca_scan rest (String.length rest) 0 0 false false 0 [] in
    (match parts with
     | [ d; s; n ] ->
         let body =
           if fw_eq_span t fw_start fw_len "memcpy" then
             Memcpy { dst = value_of_text ctx d ~file ~lineno; src = value_of_text ctx s ~file ~lineno; n = value_of_text ctx n ~file ~lineno }
           else
             Memmove { dst = value_of_text ctx d ~file ~lineno; src = value_of_text ctx s ~file ~lineno; n = value_of_text ctx n ~file ~lineno }
         in
         append_inst ctx ln body
     | _ ->
         trap_at Trap.Forbidden_syntax ~file ~lineno
           ~msg:(Printf.sprintf "%s requires dst, src, n" (String.sub t fw_start fw_len)) ());
  end
  else if kind = 14 then begin
    let rest = trim_span_sub t 6 (String.length t) in
    let parts = ca_scan rest (String.length rest) 0 0 false false 0 [] in
    (match parts with
     | [ d; v; n ] ->
         append_inst ctx ln
           (Memset { dst = value_of_text ctx d ~file ~lineno; val_byte = value_of_text ctx v ~file ~lineno; n = value_of_text ctx n ~file ~lineno })
          
     | _ ->
         trap_at Trap.Forbidden_syntax ~file ~lineno ~msg:"memset requires dst, val, n" ());
  end
  else if kind = 15 then begin
    let rest = trim_span_sub t 4 (String.length t) in
    let parts = ca_scan rest (String.length rest) 0 0 false false 0 [] in
    (match parts with
     | [ pv; nv ] ->
         append_inst ctx ln
           (Memset { dst = value_of_text ctx pv ~file ~lineno;
                     val_byte = Imm 0L;
                     n = value_of_text ctx nv ~file ~lineno })
          
     | _ ->
         trap_at Trap.Forbidden_syntax ~file ~lineno ~msg:"wipe requires ptr, len" ())
  end
  else if kind = 16 then
    append_inst ctx ln (Fence (Some Seq_cst))
  else if kind = 17 then begin
    let rest = trim_span_sub t fw_len (String.length t) in
    let inner =
      let n = String.length rest in
      if n >= 2 && rest.[0] = '(' && rest.[n - 1] = ')' then
        String.sub rest 1 (n - 2)
      else rest
    in
    let operands = ca_scan inner (String.length inner) 0 0 false false 0 [] in
    append_inst ctx ln (Va_op { what = String.sub t fw_start fw_len; operands })
  end
  else if t = "early_return" then
    append_inst ctx ln Early_return
  else if n_t > 0 && t.[0] = '#'
          && (Util.starts_with t "#version" || Util.starts_with t "#npm_bind") then
    ()
  else if n_t > 0 && t.[0] = '@' && Util.starts_with t "@target-" then
    ()
  else
    trap_at Trap.Forbidden_syntax ~file ~lineno
      ~msg:(Printf.sprintf "unrecognized line '%s'" t)
      ~hint:"see docs/llm_cheat_sheet.md for the SA line forms" ()

(* unit 116: find_assignment helpers at top level (explicit [t]/[n])
   -- was per-call closures + refs inside find_assignment, allocated
   for every classified line.  Validation identical to unit 112. *)
(* unit 163: ws_tab/fb_ident/fb_class tables + unsafe reads
   (was fa_is_ws match, Util.is_ident_* cross-module calls and
   bounds-checked t.[j] per byte; sets verbatim -- ws_tab is
   fa_is_ws's set, fb_ident is is_ident_char's, fb_class=1 is
   is_ident_start's; every index is guarded by its bound) *)
let rec fa_skip_ws t a b =
  if a < b
     && Array.unsafe_get ws_tab
          (Char.code (String.unsafe_get t a))
  then fa_skip_ws t (a + 1) b else a

let rec fa_skip_ws_rev t a b =
  if b > a
     && Array.unsafe_get ws_tab
          (Char.code (String.unsafe_get t (b - 1)))
  then fa_skip_ws_rev t a (b - 1) else b

let fa_bounds t a b =
  let a = fa_skip_ws t a b in
  let b = fa_skip_ws_rev t a b in
  (a, b)

let rec fa_ident_rest t b j =
  j >= b
  || (Array.unsafe_get fb_ident
        (Char.code (String.unsafe_get t j))
      && fa_ident_rest t b (j + 1))

let fa_span_ident t a b =
  b > a
  && Array.unsafe_get fb_class
       (Char.code (String.unsafe_get t a)) = 1
  && fa_ident_rest t b (a + 1)

let rec fa_find_comma t lb j =
  if j >= lb then -1
  else if String.unsafe_get t j = ',' then j
  else fa_find_comma t lb (j + 1)

let rec fa_second_comma t lb j =
  j < lb
  && (String.unsafe_get t j = ',' || fa_second_comma t lb (j + 1))

let fa_validate t n i =
  let (la, lb) = fa_bounds t 0 i in
  let (ra, rb) = fa_bounds t (i + 1) n in
  if la >= lb || ra >= rb then None
  else if fa_span_ident t la lb then
    Some (String.sub t la (lb - la), String.sub t ra (rb - ra))
  else begin
    (* pair lhs: exactly one comma, both sides ident *)
    let k = fa_find_comma t lb la in
    if k < 0 then None
    else if fa_second_comma t lb (k + 1) then None
    else begin
      let (a1, b1) = fa_bounds t la k in
      let (a2, b2) = fa_bounds t (k + 1) lb in
      if fa_span_ident t a1 b1 && fa_span_ident t a2 b2 then
        Some (String.sub t la (lb - la), String.sub t ra (rb - ra))
      else None
    end
  end

let rec fa_clean t i j =
  j >= i
  || (let c = String.unsafe_get t j in
      c <> '"' && c <> '\\' && c <> '(' && c <> ')' && fa_clean t i (j + 1))

let rec fa_scan t n i in_q esc depth =
  if i >= n then None
  else
    let c = String.unsafe_get t i in
    if esc then fa_scan t n (i + 1) in_q false depth
    else if c = '\\' && in_q then fa_scan t n (i + 1) in_q true depth
    else if c = '"' then fa_scan t n (i + 1) (not in_q) false depth
    else if not in_q && c = '(' then fa_scan t n (i + 1) in_q false (depth + 1)
    else if not in_q && c = ')' then fa_scan t n (i + 1) in_q false (depth - 1)
    else if not in_q && depth = 0 && c = '=' then fa_validate t n i
    else fa_scan t n (i + 1) in_q false depth

(* unit 188: #loc colon scan + @const hex decode at top level
   (were closures per #loc/@const line; scan order, escape and
   raise points verbatim) *)
let rec loc_find_colon rest n i in_q esc =
  if i >= n then None
  else if esc then loc_find_colon rest n (i + 1) in_q false
  else if rest.[i] = '\\' && in_q then
    loc_find_colon rest n (i + 1) in_q true
  else if rest.[i] = '"' then
    loc_find_colon rest n (i + 1) (not in_q) false
  else if rest.[i] = ':' && not in_q then Some i
  else loc_find_colon rest n (i + 1) in_q false

let const_decode_hex ln lit =
  let inner = Util.trim (String.sub lit 4 (String.length lit - 4)) in
  if Util.starts_with inner "\"" then
    decode_string_literal ~file:ln.file ~lineno:ln.lineno inner
  else
    decode_escape_bytes ~file:ln.file ~lineno:ln.lineno inner

(* unit 189: vtable slot / struct field walks at top level
   (was Util.filter_map / List.iter closures per @const
   literal; part order, trap points and buffer bytes
   verbatim) *)
let rec vt_slots_walk ln acc = function
  | [] -> List.rev acc
  | part :: rest ->
      let part = Util.trim part in
      if part = "" then vt_slots_walk ln acc rest
      else
        (match Util.split_once_outside_quotes part '=' with
         | (sname, Some ftext) ->
             let sname = Util.trim sname in
             let ftext = Util.trim ftext in
             let fname =
               if Util.starts_with ftext "@" then
                 String.sub ftext 1 (String.length ftext - 1)
               else ftext
             in
             vt_slots_walk ln ((sname, fname) :: acc) rest
         | _ ->
             trap_at Trap.Forbidden_syntax ~file:ln.file
               ~lineno:ln.lineno
               ~msg:"vtable slot requires name = @function" ())

let rec st_fields_walk ln ob = function
  | [] -> ()
  | part :: rest ->
      let part = Util.trim part in
      if part <> "" then begin
        (* name: size = literal *)
        let (lhs, lit_text) =
          match Util.split_once_outside_quotes part '=' with
          | (l, Some rhs) -> (Util.trim l, Util.trim rhs)
          | _ ->
              trap_at Trap.Forbidden_syntax ~file:ln.file
                ~lineno:ln.lineno
                ~msg:"struct field requires name: size = literal" ()
        in
        let size =
          match Util.split_once_outside_quotes lhs ':' with
          | (_, Some sz) ->
              (match parse_int_token (Util.trim sz) with
               | Some v -> Int64.to_int v
               | None ->
                   trap_at Trap.Forbidden_syntax ~file:ln.file
                     ~lineno:ln.lineno
                     ~msg:"bad struct field size" ())
          | _ ->
              trap_at Trap.Forbidden_syntax ~file:ln.file
                ~lineno:ln.lineno
                ~msg:"struct field requires name: size" ()
        in
        let field_bytes =
          if Util.starts_with lit_text "hex:" then
            const_decode_hex ln lit_text
          else if Util.starts_with lit_text "utf8:" then
            decode_string_literal ~file:ln.file ~lineno:ln.lineno
              (Util.trim
                 (String.sub lit_text 5 (String.length lit_text - 5)))
          else
            trap_at Trap.Unsupported_type ~file:ln.file
              ~lineno:ln.lineno
              ~msg:(Printf.sprintf
                      "unsupported struct field literal '%s'"
                      lit_text) ()
        in
        if String.length field_bytes <> size then
          trap_at Trap.Forbidden_syntax ~file:ln.file
            ~lineno:ln.lineno
            ~msg:"struct field value length does not match declared size" ();
        let cur = Buffer.length ob in
        Buffer.add_string ob field_bytes;
        for _ = Buffer.length ob to cur + size - 1 do
          Buffer.add_char ob '\000'
        done;
        if Buffer.length ob > cur + size then begin
          (* truncate overshoot: rebuild *)
          let contents = Buffer.contents ob in
          Buffer.clear ob;
          Buffer.add_substring ob contents 0 (cur + size)
        end
      end;
      st_fields_walk ln ob rest

let rec classify_line_go ctx ln t =
  (* unit 116: first-char dispatch.  [t] is trimmed at every call
     site; a leading-whitespace [t] (defensive) takes the original
     predicate chain.  For c0 in {'#','@','$'} the label predicate
     is always false (is_ident rejects those first chars), and the
     other prefix predicates are false by first char, so branch
     selection is identical. *)
  let c0 = if t = "" then '\000' else t.[0] in
  let lead_ws =
    match c0 with ' ' | '\012' | '\n' | '\r' | '\t' -> true | _ -> false
  in
  let is_loc = c0 = '#' && Util.starts_with t "#loc" in
  let is_const =
    if lead_ws then starts_word t "@const"
    else c0 = '@' && starts_word t "@const"
  in
  let is_def =
    if lead_ws then starts_word t "#def"
    else c0 = '#' && starts_word t "#def"
  in
  let is_header =
    if lead_ws then header_kind_of_prefix t <> None
    else c0 = '@' && header_kind_of_prefix t <> None
  in
  let is_label =
    if lead_ws then is_label_line t
    else
      c0 <> '#' && c0 <> '@' && c0 <> '$' && c0 <> '\000'
      && is_label_line t
  in
  let is_native = c0 = '$' in
  if t = "" then ()
  else if is_loc then begin
    let rest = Util.trim (String.sub t 4 (String.length t - 4)) in
    (* form: "file":line:col *)
    (match loc_find_colon rest (String.length rest) 0 false false with
     | None ->
         trap_at Trap.Forbidden_syntax ~file:ln.file ~lineno:ln.lineno
           ~msg:"#loc requires \"file\":line:col" ();
     | Some c1 ->
         let file_part = Util.trim (String.sub rest 0 c1) in
         let rest2 = Util.trim (String.sub rest (c1 + 1) (String.length rest - c1 - 1)) in
         (match Util.split_once_outside_quotes rest2 ':' with
          | (ls, Some cs) ->
              let fname =
                if String.length file_part >= 2 && file_part.[0] = '"' then
                  decode_string_literal ~file:ln.file ~lineno:ln.lineno file_part
                else file_part
              in
              let uline = try int_of_string (Util.trim ls) with _ -> 0 in
              let ucol = try int_of_string (Util.trim cs) with _ -> 0 in
              ctx.pending_upstream <- Some { ufile = fname; uline; ucol }
          | _ ->
              trap_at Trap.Forbidden_syntax ~file:ln.file ~lineno:ln.lineno
                ~msg:"#loc requires \"file\":line:col" ()));
  end
  else if is_const then begin
    let rest = Util.trim (String.sub t 6 (String.length t - 6)) in
    match Util.split_once_outside_quotes rest '=' with
    | _, None ->
        trap_at Trap.Forbidden_syntax ~file:ln.file ~lineno:ln.lineno
          ~msg:"@const requires NAME = literal" ();
    | (nm, Some lit) ->
        let nm = Util.trim nm in
        let lit = Util.trim lit in
        if not (is_ident_fast nm) then
          trap_at Trap.Forbidden_syntax ~file:ln.file ~lineno:ln.lineno
            ~msg:(Printf.sprintf "invalid @const name '%s'" nm) ();
        let duplicate_const = Hashtbl.mem ctx.consts nm in
        let repeat_info = ref None in
        let (ckind, bytes, vtable_slots) =
          if Util.starts_with lit "utf8:" then begin
            (Utf8, decode_string_literal ~file:ln.file ~lineno:ln.lineno
              (Util.trim (String.sub lit 5 (String.length lit - 5))), [])
          end
          else if Util.starts_with lit "hex:" then begin
            (Hex, const_decode_hex ln lit, [])
          end
          else if Util.starts_with lit "repeat:" then begin
            let body = Util.trim (String.sub lit 7 (String.length lit - 7)) in
            match Util.split_once_outside_quotes body ' ' with
            | _, None ->
                trap_at Trap.Forbidden_syntax ~file:ln.file ~lineno:ln.lineno
                  ~msg:"repeat literal requires <count> of <byte>" ()
            | (count_text, Some rest) ->
                let rest = Util.trim rest in
                if not (Util.starts_with rest "of ") && not (Util.starts_with rest "of\t") then
                  trap_at Trap.Forbidden_syntax ~file:ln.file ~lineno:ln.lineno
                    ~msg:"repeat literal requires <count> of <byte>" ();
                let byte_text =
                  Util.trim (String.sub rest 3 (String.length rest - 3))
                in
                let count =
                  match parse_int_token (Util.trim count_text) with
                  | Some v -> Int64.to_int v
                  | None ->
                      trap_at Trap.Forbidden_syntax ~file:ln.file ~lineno:ln.lineno
                        ~msg:"bad repeat count" ()
                in
                let byte =
                  if Util.starts_with byte_text "0x" then begin
                    (try int_of_string byte_text
                     with _ ->
                       trap_at Trap.Forbidden_syntax ~file:ln.file ~lineno:ln.lineno
                         ~msg:"bad repeat byte" ())
                  end
                  else if Util.starts_with byte_text "\\x" then begin
                    let hex = String.sub byte_text 2 (String.length byte_text - 2) in
                    (try int_of_string ("0x" ^ hex)
                     with _ ->
                       trap_at Trap.Forbidden_syntax ~file:ln.file ~lineno:ln.lineno
                         ~msg:"bad repeat byte" ())
                  end
                  else if String.length byte_text = 3 && byte_text.[0] = '\'' && byte_text.[2] = '\'' then
                    Char.code byte_text.[1]
                  else
                    (match parse_int_token byte_text with
                     | Some v -> Int64.to_int v
                     | None ->
                         trap_at Trap.Forbidden_syntax ~file:ln.file ~lineno:ln.lineno
                           ~msg:"bad repeat byte" ())
                in
                repeat_info := Some (count, byte);
                (Repeat, "", [])
          end
          else if Util.starts_with lit "vtable" then begin
            let open_brace =
              match String.index_opt lit '{' with
              | Some i -> i
              | None ->
                  trap_at Trap.Forbidden_syntax ~file:ln.file ~lineno:ln.lineno
                    ~msg:"vtable literal requires { slot = @fn, ... }" ()
            in
            let close_brace =
              match String.rindex_opt lit '}' with
              | Some i -> i
              | None ->
                  trap_at Trap.Forbidden_syntax ~file:ln.file ~lineno:ln.lineno
                    ~msg:"unterminated vtable literal" ()
            in
            let inner =
              String.sub lit (open_brace + 1) (close_brace - open_brace - 1)
            in
            let slots =
              vt_slots_walk ln [] (Util.split_top_level inner ',')
            in
            (VTable, "", slots)
          end
          else if Util.starts_with lit "struct" then begin
            let open_brace =
              match String.index_opt lit '{' with
              | Some i -> i
              | None ->
                  trap_at Trap.Forbidden_syntax ~file:ln.file ~lineno:ln.lineno
                    ~msg:"struct literal requires { name: size = literal, ... }" ()
            in
            let close_brace =
              match String.rindex_opt lit '}' with
              | Some i -> i
              | None ->
                  trap_at Trap.Forbidden_syntax ~file:ln.file ~lineno:ln.lineno
                    ~msg:"unterminated struct literal" ()
            in
            let inner =
              String.sub lit (open_brace + 1) (close_brace - open_brace - 1)
            in
            let ob = Buffer.create 64 in
            st_fields_walk ln ob (Util.split_top_level inner ',');
            (Struct_, Buffer.contents ob, [])
          end
          else
            trap_at Trap.Unsupported_type ~file:ln.file ~lineno:ln.lineno
              ~msg:(Printf.sprintf "unsupported @const literal '%s' (utf8:/hex:/vtable/struct supported)" lit) ()
        in
        let (rep_count, rep_byte) =
          match !repeat_info with
          | Some (c, b) -> (Some c, Some b)
          | None -> (None, None)
        in
        let decl =
          { cname = nm; literal_text = lit; ckind; cbytes = bytes;
            crepeat_count = rep_count; crepeat_byte = rep_byte;
            vtable_slots;
            const_source_line = ln.lineno;
            const_expanded_line = ctx.expanded_counter + 1 }
        in
        if duplicate_const then begin
          match Hashtbl.find_opt ctx.consts nm with
          | Some old
            when old.ckind = decl.ckind && old.cbytes = decl.cbytes &&
                 old.vtable_slots = decl.vtable_slots -> ()
          | _ ->
              trap_at Trap.Duplicate_def ~file:ln.file ~lineno:ln.lineno
                ~msg:(Printf.sprintf "duplicate @const '%s'" nm) ()
        end
        else begin
          Hashtbl.add ctx.consts nm decl; (* unit 157: not duplicate *)
          if String.length nm > 0 then
            ctx.const_first.(Char.code nm.[0]) <- true;
          ctx.consts_rev <- decl :: ctx.consts_rev
        end;
        ctx.expanded_counter <- ctx.expanded_counter + 1
  end
  else if is_def then
    register_def ctx ln t
  else if is_header then begin
    (* entry is the index the next instruction will occupy *)
    let next_idx = ctx.inst_count in
    let fsig = parse_header ctx ln ~entry:next_idx in
    (* duplicate declarations: @externs may be redeclared (including
       target-conditional variants) and an @extern may later be
       satisfied by a definition; two bodies for one name trap *)
    (match Hashtbl.find_opt ctx.sig_tbl fsig.fname with
     | None ->
         Hashtbl.add ctx.sig_tbl fsig.fname fsig; (* unit 157 *)
         ctx.sigs_rev <- fsig.fname :: ctx.sigs_rev
     | Some old ->
         if old.fkind = External && fsig.fkind <> External then
           (* unit 157: shadow the extern decl; find returns the
              body, no remove/iterate over sig_tbl *)
           Hashtbl.add ctx.sig_tbl fsig.fname fsig
         else if fsig.fkind = External || old.fkind = External then
           () (* keep the first declaration *)
         else
           trap_at Trap.Duplicate_def ~file:ln.file ~lineno:ln.lineno
             ~msg:(Printf.sprintf "duplicate function definition '%s'" fsig.fname) ())
  end
  else if is_label then begin
    let label = String.sub t 0 (String.length t - 1) in
    append_inst ctx ln (Label label)
  end
  else if is_native then begin
    if not (Util.ends_with t "$" && String.length t >= 2) then
      trap_at Trap.Forbidden_syntax ~file:ln.file ~lineno:ln.lineno
        ~msg:"unterminated native escape ($ ... $)" ();
    let inner = String.sub t 1 (String.length t - 2) in
    append_inst ctx ln (Native (Util.trim inner))
  end
  else begin
    let folded =
      if prof_on then begin
        let t0 = Unix.gettimeofday () in
        let r = fold_defs ctx t in
        tm_fold := !tm_fold +. (Unix.gettimeofday () -. t0);
        r
      end
      else fold_defs ctx t
    in
    let folded_ln = line_of_text ln folded in
    let found =
      if prof_on then begin
        let t0 = Unix.gettimeofday () in
        let r = find_assignment folded in
        tm_find_assign := !tm_find_assign +. (Unix.gettimeofday () -. t0);
        r
      end
      else find_assignment folded
    in
    if prof_on then begin
      let t0 = Unix.gettimeofday () in
      (match found with
       | Some (lhs, rhs) ->
           classify_assignment ctx folded_ln lhs rhs;
           let dt = Unix.gettimeofday () -. t0 in
           tm_classify_body := !tm_classify_body +. dt;
           let fw = Util.first_word (Util.trim rhs) in
           if fw = "call" || fw = "call_indirect" then
             tm_assign_call := !tm_assign_call +. dt
           else if parse_op_kind fw <> None then
             tm_assign_op := !tm_assign_op +. dt
           else tm_assign_other := !tm_assign_other +. dt
       | None ->
           classify_direct ctx folded_ln folded;
           let dt = Unix.gettimeofday () -. t0 in
           tm_classify_body := !tm_classify_body +. dt;
           tm_direct := !tm_direct +. dt)
    end
    else
      match found with
      | Some (lhs, rhs) -> classify_assignment ctx folded_ln lhs rhs
      | None -> classify_direct ctx folded_ln folded
  end

and find_assignment t =
  let n = String.length t in
  (* unit 106e: fast path -- first '=' with no quote/backslash/
     paren before it is exactly the candidate the full scan finds
     (depth 0, outside quotes); validation identical.  Avoids
     scanning the whole rhs of every assignment line. *)
  match String.index_opt t '=' with
  | None -> None
  | Some i ->
      if fa_clean t i 0 then fa_validate t n i
      else fa_scan t n 0 false false 0

(* [t] is trim (strip_comment ln.text), precomputed by emit_lines so
   the per-line strip+trim happens once, not twice (unit 95). *)
let classify_line_t ctx ln t =
  if prof_on then begin
    let t0 = Unix.gettimeofday () in
    classify_line_go ctx ln t;
    tm_classify := !tm_classify +. (Unix.gettimeofday () -. t0);
    incr cnt_classify
  end
  else classify_line_go ctx ln t

let classify_line ctx ln =
  classify_line_t ctx ln (trimmed_text ln)

(* ---------------- macro expansion emission ---------------- *)

(* unit 169: plain-run scan (was per-byte Buffer.add_char + ref
   loop; match test allocated a String.sub per candidate name).
   Bytes before the next [%] copy verbatim in one substring;
   [%] not followed by ident_start copies as one byte; the
   longest-prefix match and the no-match ident copy are span
   operations with identical outcomes. *)
let rec sp_eq text pos pname pl k =
  k >= pl
  || (String.unsafe_get text (pos + k)
      = String.unsafe_get pname k
      && sp_eq text pos pname pl (k + 1))

let rec sp_match text n pos = function
  | [] -> None
  | pname :: rest ->
      let pl = String.length pname in
      if pos + pl <= n && sp_eq text pos pname pl 0 then Some pname
      else sp_match text n pos rest

let rec sp_scan text n b map names i =
  if i >= n then ()
  else
    match String.index_from_opt text i '%' with
    | None -> Buffer.add_substring b text i (n - i)
    | Some j ->
        if j > i then Buffer.add_substring b text i (j - i);
        if j + 1 < n
           && Array.unsafe_get fb_class
                (Char.code (String.unsafe_get text (j + 1))) = 1
        then begin
          (* longest parameter-name prefix wins: [%name_SIZE]
             with param [name] substitutes the prefix, leaving
             [_SIZE] *)
          match sp_match text n (j + 1) names with
          | Some pname ->
              Buffer.add_string b (assoc_str pname map);
              sp_scan text n b map names
                (j + 1 + String.length pname)
          | None ->
              let e = fb_ident_end text n (j + 1) in
              Buffer.add_substring b text j (e - j);
              sp_scan text n b map names e
        end
        else begin
          Buffer.add_char b '%';
          sp_scan text n b map names (j + 1)
        end

let subst_params_sorted text map names_sorted =
  let n = String.length text in
  let b = Buffer.create n in
  sp_scan text n b map names_sorted 0;
  Buffer.contents b

(* unit 189: parameter-name collection / length comparator
   at top level (was Util.map fst + sort closure per macro
   expansion; name order into the sort verbatim) *)
let sp_len_cmp a b = compare (String.length b) (String.length a)

let rec sp_names_walk acc = function
  | [] -> List.rev acc
  | (name, _) :: rest -> sp_names_walk (name :: acc) rest

let subst_params_map text map =
  let names_sorted =
    List.sort sp_len_cmp (sp_names_walk [] map)
  in
  subst_params_sorted text map names_sorted

let replace_word text from_name to_name =
  let n = String.length text and m = String.length from_name in
  let b = Buffer.create n in
  let i = ref 0 in
  let in_q = ref false and esc = ref false in
  while !i < n do
    let c = text.[!i] in
    if !esc then begin Buffer.add_char b c; esc := false; incr i end
    else if c = '\\' && !in_q then begin Buffer.add_char b c; esc := true; incr i end
    else if c = '"' then begin Buffer.add_char b c; in_q := not !in_q; incr i end
    else if not !in_q && c = from_name.[0] && !i + m <= n &&
            String.sub text !i m = from_name &&
            (!i = 0 || not (Array.unsafe_get fb_ident (Char.code text.[!i - 1]))) &&
            (!i + m >= n || not (Array.unsafe_get fb_ident (Char.code text.[!i + m]))) then begin
      Buffer.add_string b to_name;
      i := !i + m
    end
    else begin Buffer.add_char b c; incr i end
  done;
  Buffer.contents b

(* Raw LHS names of a (possibly unsubstituted) body line, tolerant
   of %parameter prefixes that find_assignment would reject. *)
let raw_lhs_names t =
  if is_label_line t then [ String.sub t 0 (String.length t - 1) ]
  else
    match String.index_opt t '=' with
    | Some i ->
        Util.map Util.trim
          (Util.split_on_char ',' (String.sub t 0 i))
    | None -> []

(* unit 169: hygiene rename second pass as top-level plain-run
   scan (was per-byte Buffer.add_char + in_q/esc/i refs + a
   closure per body line).  State outcomes identical: inside
   quotes a backslash escapes the next byte verbatim; outside,
   an ident run at a word boundary (start, or previous byte
   not ident_char) is replaced iff in the rename map; an ident
   run failing the boundary copies plain (every later byte of
   the run has an ident previous byte, exactly as the
   byte-at-a-time scan judged it). *)
let rec hr_run_out raw n j =
  if j < n then begin
    let c = String.unsafe_get raw j in
    if c <> '"'
       && Array.unsafe_get fb_class (Char.code c) <> 1
    then hr_run_out raw n (j + 1)
    else j
  end
  else j

let rec hr_run_in raw n j =
  if j < n then begin
    let c = String.unsafe_get raw j in
    if c <> '"' && c <> '\\' then hr_run_in raw n (j + 1) else j
  end
  else j

let rec hr_scan rename_map raw n b in_q i =
  if i >= n then ()
  else if in_q then begin
    let j = hr_run_in raw n i in
    if j > i then Buffer.add_substring b raw i (j - i);
    if j < n then begin
      let c = String.unsafe_get raw j in
      if c = '"' then begin
        Buffer.add_char b c;
        hr_scan rename_map raw n b false (j + 1)
      end
      else begin
        (* backslash inside quotes: it and the next byte (the
           esc byte) copy verbatim *)
        let e = if j + 2 <= n then j + 2 else n in
        Buffer.add_substring b raw j (e - j);
        hr_scan rename_map raw n b true e
      end
    end
  end
  else begin
    let j = hr_run_out raw n i in
    if j > i then Buffer.add_substring b raw i (j - i);
    if j < n then begin
      let c = String.unsafe_get raw j in
      if c = '"' then begin
        Buffer.add_char b c;
        hr_scan rename_map raw n b true (j + 1)
      end
      else begin
        let e = fb_ident_end raw n j in
        if j = 0
           || not (Array.unsafe_get fb_ident
                     (Char.code (String.unsafe_get raw (j - 1))))
        then begin
          let word = String.sub raw j (e - j) in
          (match Hashtbl.find_opt rename_map word with
           | Some rep -> Buffer.add_string b rep
           | None -> Buffer.add_string b word)
        end
        else Buffer.add_substring b raw j (e - j);
        hr_scan rename_map raw n b false e
      end
    end
  end

let hr_line rename_map raw =
  let n = String.length raw in
  let b = Buffer.create n in
  hr_scan rename_map raw n b false 0;
  Buffer.contents b

(* unit 185: hygiene def collection at top level (were
   add_def + two List.iter closures per macro expansion;
   first-def order and exclude test verbatim).  Names
   arriving via %parameter substitution are caller-visible
   registers/labels by design and must not be renamed. *)
let hr_add_def defined rename_map exclude suffix nm =
  if not (Hashtbl.mem defined nm) && not (mem_str nm exclude) then begin
    Hashtbl.add defined nm true; (* unit 157: mem checked *)
    Hashtbl.add rename_map nm (nm ^ suffix)
  end

let rec hr_lhs_walk defined rename_map exclude suffix = function
  | [] -> ()
  | nm :: rest ->
      hr_add_def defined rename_map exclude suffix (Util.trim nm);
      hr_lhs_walk defined rename_map exclude suffix rest

let rec hr_def_walk defined rename_map exclude suffix = function
  | [] -> ()
  | raw :: rest ->
      let t = Util.trim (Util.strip_comment raw) in
      if is_label_line t then
        hr_add_def defined rename_map exclude suffix
          (String.sub t 0 (String.length t - 1))
      else
        (match find_assignment t with
         | Some (lhs, _) ->
             hr_lhs_walk defined rename_map exclude suffix
               (Util.split_on_char ',' lhs)
         | None -> ());
      hr_def_walk defined rename_map exclude suffix rest

let hygiene_rename ctx ?(exclude = []) body_lines =
  ctx.macro_serial <- ctx.macro_serial + 1;
  let suffix = Printf.sprintf "__m%d" ctx.macro_serial in
  let rename_map : (string, string) Hashtbl.t = Hashtbl.create 32 in
  let defined = Hashtbl.create 32 in
  hr_def_walk defined rename_map exclude suffix body_lines;
  if Hashtbl.length rename_map = 0 then body_lines
  else
    Util.map (hr_line rename_map) body_lines

let find_block_end arr start opener closer =
  let depth = ref 1 in
  let i = ref (start + 1) in
  let found = ref None in
  while !i < Array.length arr && !found = None do
    let t = trimmed_text arr.(!i) in
    if starts_word t opener then incr depth
    else if t = closer then begin
      decr depth;
      if !depth = 0 then found := Some !i
    end;
    incr i
  done;
  !found

let eval_if_cond ctx tok ~file ~lineno =
  let tok = Util.trim tok in
  if tok = "true" then true
  else if tok = "false" then false
  else if Util.starts_with tok "defined(" && Util.ends_with tok ")" then begin
    let nm =
      Util.trim
        (String.sub tok 8 (String.length tok - 9))
    in
    Hashtbl.mem ctx.defs nm
  end
  else
    (match Hashtbl.find_opt ctx.defs tok with
     | Some v -> v <> 0L
     | None ->
         (match parse_int_token tok with
          | Some v -> v <> 0L
          | None ->
              trap_at Trap.Forbidden_syntax ~file ~lineno
                ~msg:(Printf.sprintf "cannot evaluate [IF %s]" tok) ()))

(* [@target-begin] / [@target NAME] / [@target-end] conditional
   blocks (sci decl_materialize): ocaml-sci targets [native], so
   only the native segment is kept.  Markers may be bare lines or
   // comments. *)
(* unit 146: starts_word over a span [a, b) (same skip/eq/
   boundary rules; b is the trimmed end, so rest-ws to b is
   rest-ws to end of the trimmed string) *)
let starts_word_span text a b word =
  let m = String.length word in
  let i = sw_skip text b a in
  if b - i < m then false
  else if not (sw_eq text i word m 0) then false
  else if i + m >= b then true
  else begin
    let c = text.[i + m] in
    if c = ' ' || c = '\t' then true
    else sw_rest_ws text b (i + m)
  end

(* first split_ws field of trim(span [a, b)): trim ws set is
   is_ws_c, split_ws delimiters are space/tab/CR only *)
let rec tm_fw_scan text b i =
  if i < b && text.[i] <> ' ' && text.[i] <> '\t' && text.[i] <> '\r'
  then tm_fw_scan text b (i + 1) else i

let target_marker_of ln =
  (* unit 93b fast path: markers start (after trim) with '@' or
     "//"; anything else cannot be a marker, skip the trim alloc.
     unit 115: scan the span, materialize only for candidates.
     unit 146: candidates tested in place too (was trim_text
     copy per '@'/'/' line, plus sub+trim for "//" lines);
     span bounds are trim_text's, ws sets identical *)
  let text = ln.src in
  let n = ln.off + ln.len in
  (* first-byte gate: a non-ws first byte that is not '@'/'/'
     cannot become a marker after trim *)
  if ln.len > 0 then begin
    (* unit 165: tm_tab (same set as the is_ws_c match) *)
    if not
         (Array.unsafe_get tm_tab
            (Char.code (String.unsafe_get text ln.off)))
    then None
    else
  let i = tt_lo text n ln.off in
  if i >= n || (text.[i] <> '@' && text.[i] <> '/') then None
  else begin
    let b = tt_hi text i n in
    let a =
      if text.[i] = '/' then
        if i + 1 < b && text.[i + 1] = '/' then tt_lo text b (i + 2)
        else -1 (* lone '/': trimmed text cannot start a marker *)
      else i
    in
    if a < 0 || a >= b then None
    else if starts_word_span text a b "@target-begin" then Some `Begin
    else if starts_word_span text a b "@target-end" then Some `End
    else if starts_word_span text a b "@target" then begin
      let a2 = tt_lo text b (a + 7) in
      let b2 = tt_hi text a2 b in
      if a2 >= b2 then Some (`Variant "")
      else Some (`Variant (String.sub text a2 (tm_fw_scan text b2 a2 - a2)))
    end
    else None
  end
  end
  else None

(* unit 146: segment assembly -- kept runs are (node, len)
   slices of the original list; only runs before the final
   open run are copied, the final run shares its cons cells *)
let rec mt_take_rev n node acc =
  if n <= 0 then acc
  else match node with
    | [] -> acc
    | x :: r -> mt_take_rev (n - 1) r (x :: acc)

let rec mt_assemble segs_rev suffix =
  match segs_rev with
  | [] -> suffix
  | (node, len) :: rest ->
      mt_assemble rest (List.rev_append (mt_take_rev len node []) suffix)

(* unit 187: target-materialize walk at top level (were
   close/walk closures per materialize_target_native call,
   walking every line of every file; segment sharing, depth/
   variant state transitions and trap points verbatim) *)
let mt_close seg_node seg_len segs =
  if seg_len > 0 then (seg_node, seg_len) :: segs else segs

let rec mt_walk lines node depth current saw_variant selected
    block_line saw_marker seg_node seg_len segs =
  match node with
  | [] ->
      if depth > 0 then begin
        (match block_line with
         | Some bl ->
             trap_at Trap.Forbidden_syntax ~file:bl.file
               ~lineno:bl.lineno
               ~msg:"unterminated @target-begin block" ()
         | None -> ());
        lines
      end
      else if not saw_marker then lines
      else if seg_len > 0 then
        (* final run reaches EOF: share it *)
        mt_assemble segs seg_node
      else mt_assemble segs []
  | ln :: rest ->
      (match target_marker_of ln with
       | Some `Begin ->
           let segs = mt_close seg_node seg_len segs in
           if depth = 0 then
             mt_walk lines rest 1 false false false (Some ln) true [] 0 segs
           else
             mt_walk lines rest (depth + 1) current saw_variant selected
               block_line true [] 0 segs
       | Some `End ->
           let segs = mt_close seg_node seg_len segs in
           if depth > 0 then begin
             let depth = depth - 1 in
             if depth = 0 then begin
               if saw_variant && not selected then
                 (match block_line with
                  | Some bl ->
                      trap_at Trap.Forbidden_syntax ~file:bl.file
                        ~lineno:bl.lineno
                        ~msg:"@target block has no native variant" ()
                  | None -> ());
               mt_walk lines rest 0 false false false None true [] 0 segs
             end
             else
               mt_walk lines rest depth current saw_variant selected
                 block_line true [] 0 segs
           end
           else
             mt_walk lines rest depth current saw_variant selected
               block_line true [] 0 segs
       | Some (`Variant name) ->
           let segs = mt_close seg_node seg_len segs in
           if depth = 1 then begin
             let is_native = name = "native" in
             mt_walk lines rest depth (is_native && not selected) true
               (selected || is_native) block_line true [] 0 segs
           end
           else
             mt_walk lines rest depth current saw_variant selected
               block_line true [] 0 segs
       | None ->
           if depth = 0 || current then
             mt_walk lines rest depth current saw_variant selected
               block_line saw_marker
               (if seg_len = 0 then node else seg_node)
               (seg_len + 1) segs
           else
             mt_walk lines rest depth current saw_variant selected
               block_line saw_marker [] 0
               (mt_close seg_node seg_len segs))

let materialize_target_native lines =
  (* unit 124: no @target marker anywhere -> identity.
     unit 146: single segment walk (was exists-scan + walk
     with marker test twice per line, then cons+rev copy of
     every kept line); state transitions and trap points
     identical, traps still require a Begin marker first *)
  mt_walk lines lines 0 false false false None false [] 0 []

(* unit 186: macro-expansion walks at top level (were bind /
   sort-cmp / subst / exclude / pct / new-lines closures per
   EXPAND; binding, substitution and exclude order verbatim) *)
let rec me_bind ln name params args acc =
  match (params, args) with
  | [], _ -> acc
  | [ p ], _ when List.length args > 1 ->
      (p, String.concat ", " args) :: acc
  | p :: ps, a :: ars -> me_bind ln name ps ars ((p, a) :: acc)
  | _ :: _, [] ->
      trap_at Trap.Forbidden_syntax ~file:ln.file ~lineno:ln.lineno
        ~msg:(Printf.sprintf "macro '%s' called with too few arguments"
                name) ()

let me_sorted_cmp a b = compare (String.length b) (String.length a)

let rec me_subst_walk bindings sorted_names acc = function
  | [] -> List.rev acc
  | b :: rest ->
      me_subst_walk bindings sorted_names
        (subst_params_sorted (line_text b) bindings sorted_names
         :: acc)
        rest

let rec me_exclude_walk acc = function
  | [] -> List.rev acc
  | (_p, v) :: rest ->
      let v = Util.trim v in
      me_exclude_walk
        (if is_ident_fast v then v :: acc else acc) rest

let rec me_pct_filter acc = function
  | [] -> acc
  | nm :: rest ->
      me_pct_filter
        (if Util.contains nm "%" then nm :: acc else acc) rest

let rec me_pct_walk acc = function
  | [] -> List.rev acc
  | raw :: rest ->
      me_pct_walk
        (me_pct_filter acc (raw_lhs_names (trimmed_text raw))) rest

let rec me_pct_subst_walk bindings sorted_names acc = function
  | [] -> List.rev acc
  | nm :: rest ->
      me_pct_subst_walk bindings sorted_names
        (subst_params_sorted nm bindings sorted_names :: acc) rest

let rec me_lines_walk ln acc = function
  | [] -> List.rev acc
  | text :: rest -> me_lines_walk ln (line_of_text ln text :: acc) rest

(* unit 190: [REP] walks + macro-builtin helpers at top level
   (were Util.map/concat_map/filter_map closures per iteration
   and emit_synth/unquote/escape/hex/read closures per EXPAND;
   substitution, exclude order, escape bytes and trap points
   verbatim) *)
let rec rep_subst_walk istr acc = function
  | [] -> List.rev acc
  | bl :: rest ->
      rep_subst_walk istr
        (line_of_text bl (subst_params_map (line_text bl) [ ("i", istr) ])
         :: acc)
        rest

let rec rep_exclude_names istr acc = function
  | [] -> acc
  | nm :: rest ->
      rep_exclude_names istr
        (if Util.contains nm "%" then
           subst_params_map nm [ ("i", istr) ] :: acc
         else acc)
        rest

let rec rep_exclude_walk istr acc = function
  | [] -> List.rev acc
  | bl :: rest ->
      rep_exclude_walk istr
        (rep_exclude_names istr acc (raw_lhs_names (trimmed_text bl)))
        rest

let rec rep_texts_walk acc = function
  | [] -> List.rev acc
  | bl :: rest -> rep_texts_walk (line_text bl :: acc) rest

let rec rep_lines_walk acc xs ys =
  match (xs, ys) with
  | [], [] -> List.rev acc
  | x :: xr, y :: yr -> rep_lines_walk (line_of_text x y :: acc) xr yr
  | _ -> invalid_arg "Util.map2"

let mb_emit_synth ctx ln text = classify_line ctx (line_of_text ln text)

let mb_unquote_arg ln txt =
  let txt = Util.trim txt in
  if Util.starts_with txt "\"" then
    decode_string_literal ~file:ln.file ~lineno:ln.lineno txt
  else txt

let rec mb_escape_scan b content n i =
  if i < n then begin
    (match String.unsafe_get content i with
     | '"' -> Buffer.add_string b "\\\""
     | '\\' -> Buffer.add_string b "\\\\"
     | '\n' -> Buffer.add_string b "\\n"
     | '\r' -> Buffer.add_string b "\\r"
     | '\t' -> Buffer.add_string b "\\t"
     | c when Char.code c < 32 || Char.code c > 126 ->
         Buffer.add_string b (Printf.sprintf "\\x%02x" (Char.code c))
     | c -> Buffer.add_char b c);
    mb_escape_scan b content n (i + 1)
  end

let mb_escape_sa_string content =
  let b = Buffer.create (String.length content + 8) in
  mb_escape_scan b content (String.length content) 0;
  Buffer.contents b

let rec mb_hex_scan b content n i =
  if i < n then begin
    Buffer.add_string b
      (Printf.sprintf "\\x%02x"
         (Char.code (String.unsafe_get content i)));
    mb_hex_scan b content n (i + 1)
  end

let mb_hex_escape_bytes content =
  let b = Buffer.create (String.length content * 4) in
  mb_hex_scan b content (String.length content) 0;
  Buffer.contents b

let mb_read_all_file ln path =
  try
    let ic = open_in_bin path in
    let content = Util.read_channel_capped ic path in
    close_in ic;
    content
  with Sys_error msg ->
    trap_at Trap.Import_resolution_failed ~file:ln.file ~lineno:ln.lineno
      ~msg ()
  | _ ->
    trap_at Trap.Import_resolution_failed ~file:ln.file ~lineno:ln.lineno
      ~msg:(Printf.sprintf "cannot read include file '%s'" path) ()

let rec emit_lines ctx ~depth lines =
  let prev_depth = ctx.macro_depth in
  ctx.macro_depth <- depth;
  (* unit 150: array first, budget count from its length (was a
     List.length traversal plus Array.of_list traversal per
     emit_lines call, incl. every macro expansion); budget trap
     still precedes the depth trap *)
  let arr = Array.of_list lines in
  let n = Array.length arr in
  ctx.expanded_lines <- ctx.expanded_lines + n;
  if ctx.expanded_lines > 10_000_000 then
    Trap.raise_report
      (Trap.make Trap.Macro_recursion_limit
         ~message:"macro expansion budget exceeded 10000000 expanded lines" ());
  (try
     if depth > 256 then
    Trap.raise_report
      (Trap.make Trap.Macro_recursion_limit
         ~message:"macro expansion depth exceeded 256" ());
  let i = ref 0 in
  while !i < n do
    let ln = arr.(!i) in
    let t = trimmed_text ln in
    (* unit 134: first-char gates -- [t] is trimmed (no leading
       ws), so [REP/[IF require '[' and EXPAND requires 'E'
       exactly as starts_word would find *)
    let c0 = if t = "" then '\000' else t.[0] in
    if c0 = '[' && starts_word t "[REP" then begin
      let rest = Util.trim (String.sub t 4 (String.length t - 4)) in
      let rest =
        if Util.ends_with rest "]" then
          Util.trim (String.sub rest 0 (String.length rest - 1))
        else rest
      in
      let count =
        match Hashtbl.find_opt ctx.defs rest with
        | Some v -> Int64.to_int v
        | None ->
            (match parse_int_token rest with
             | Some v -> Int64.to_int v
             | None ->
                 trap_at Trap.Forbidden_syntax ~file:ln.file ~lineno:ln.lineno
                   ~msg:"[REP n] requires an integer or #def count" ())
      in
      (match find_block_end arr !i "[REP" "[END_REP]" with
       | None ->
           trap_at Trap.Forbidden_syntax ~file:ln.file ~lineno:ln.lineno
             ~msg:"unterminated [REP] (missing [END_REP])" ();
       | Some stop ->
           let body = Array.sub arr (!i + 1) (stop - !i - 1) |> Array.to_list in
           let body_len = List.length body in
           if count < 0 || (body_len > 0 && count > 10_000_000 / body_len) then
             trap_at Trap.Macro_recursion_limit ~file:ln.file ~lineno:ln.lineno
               ~msg:"[REP n] expansion exceeds 10000000 expanded-line budget" ();
           for iter = 0 to count - 1 do
             let istr = string_of_int iter in
             let subst_lines = rep_subst_walk istr [] body in
             let renamed_texts =
               hygiene_rename ctx
                 ~exclude:(rep_exclude_walk istr [] subst_lines)
                 (rep_texts_walk [] subst_lines)
             in
             let renamed_lines =
               rep_lines_walk [] subst_lines renamed_texts
             in
             emit_lines ctx ~depth:(depth + 1) renamed_lines
           done;
           i := stop + 1)
    end
    else if c0 = '[' && starts_word t "[IF" then begin
      let rest = Util.trim (String.sub t 3 (String.length t - 3)) in
      let rest =
        if Util.ends_with rest "]" then
          Util.trim (String.sub rest 0 (String.length rest - 1))
        else rest
      in
      let cond = eval_if_cond ctx rest ~file:ln.file ~lineno:ln.lineno in
      (* locate ELSE / END_IF at this nesting level *)
      let else_pos = ref None and end_pos = ref None in
      let d = ref 1 and j = ref (!i + 1) in
      while !j < n && !end_pos = None do
        let bt = trimmed_text arr.(!j) in
        if starts_word bt "[IF" then incr d
        else if bt = "[END_IF]" then begin
          decr d;
          if !d = 0 then end_pos := Some !j
        end
        else if bt = "[ELSE]" && !d = 1 && !else_pos = None then else_pos := Some !j;
        incr j
      done;
      (match !end_pos with
       | None ->
           trap_at Trap.Forbidden_syntax ~file:ln.file ~lineno:ln.lineno
             ~msg:"unterminated [IF] (missing [END_IF])" ();
       | Some stop ->
           let (then_lines, else_lines) =
             match !else_pos with
             | Some ep ->
                 (Array.sub arr (!i + 1) (ep - !i - 1) |> Array.to_list,
                  Array.sub arr (ep + 1) (stop - ep - 1) |> Array.to_list)
             | None ->
                 (Array.sub arr (!i + 1) (stop - !i - 1) |> Array.to_list, [])
           in
           emit_lines ctx ~depth:(depth + 1) (if cond then then_lines else else_lines);
           i := stop + 1)
    end
    else if c0 = 'E' && starts_word t "EXPAND" then begin
      let rest = Util.trim (String.sub t 6 (String.length t - 6)) in
      let toks = Util.split_ws rest in
      (match toks with
       | [] ->
           trap_at Trap.Forbidden_syntax ~file:ln.file ~lineno:ln.lineno
             ~msg:"EXPAND requires a macro name" ();
       | name :: arg_toks ->
           let arg_text =
             let raw =
               String.sub rest (String.length name) (String.length rest - String.length name)
             in
             Util.trim raw
           in
           let args =
             if arg_text = "" then []
             else Util.map Util.trim (Util.split_top_level arg_text ',')
           in
           ignore arg_toks;
           let effective_name = if name = "CFG!" then "CFG" else name in
           let handled =
             match name with
             | "LINE!" | "COLUMN!" ->
                 (match args with
                  | [ out_reg ] ->
                      let (n, col) =
                        match ctx.pending_upstream with
                        | Some u -> (u.uline, u.ucol)
                        | None -> (ln.lineno, 1)
                      in
                      let _ = n in
                      let value =
                        if name = "LINE!" then
                          (match ctx.pending_upstream with
                           | Some u -> u.uline
                           | None -> ln.lineno)
                        else col
                      in
                      mb_emit_synth ctx ln (Printf.sprintf "%s = add 0, %d" out_reg value);
                      true
                  | _ ->
                      trap_at Trap.Forbidden_syntax ~file:ln.file ~lineno:ln.lineno
                        ~msg:(Printf.sprintf "%s requires one register argument" name) ())
             | "FILE!" | "MODULE_PATH!" ->
                 (match args with
                  | [ out_reg ] ->
                      let cname =
                        Printf.sprintf "__%s_%d_%d"
                          (if name = "FILE!" then "SOURCE_FILE" else "MODULE_PATH")
                          ln.lineno (List.length ctx.consts_rev)
                      in
                      mb_emit_synth ctx ln
                        (Printf.sprintf "@const %s = utf8:\"%s\"" cname
                           (mb_escape_sa_string ln.file));
                      if name = "FILE!" then
                        mb_emit_synth ctx ln (Printf.sprintf "%s = add 0, 0" out_reg);
                      mb_emit_synth ctx ln (Printf.sprintf "%s = ^%s" out_reg cname);
                      true
                  | _ ->
                      trap_at Trap.Forbidden_syntax ~file:ln.file ~lineno:ln.lineno
                        ~msg:(Printf.sprintf "%s requires one register argument" name) ())
             | "ENV!" | "OPTION_ENV!" ->
                 (match args with
                  | [ out_reg; key_text ] ->
                      let key = mb_unquote_arg ln key_text in
                      (match Sys.getenv_opt key with
                       | None ->
                           if name = "ENV!" then
                             trap_at Trap.Forbidden_syntax ~file:ln.file ~lineno:ln.lineno
                               ~msg:(Printf.sprintf "ENV! variable '%s' is not set" key) ()
                           else begin
                             mb_emit_synth ctx ln
                               (Printf.sprintf "store %s+Option_tag, Option_NONE as u64" out_reg);
                             mb_emit_synth ctx ln
                               (Printf.sprintf "store %s+Option_value, 0 as u64" out_reg);
                             true
                           end
                       | Some value ->
                           let cname =
                             Printf.sprintf "__ENV_LIT_%d_%d" ln.lineno
                               (List.length ctx.consts_rev)
                           in
                           mb_emit_synth ctx ln
                             (Printf.sprintf "@const %s = hex:%s" cname
                                (mb_hex_escape_bytes value));
                           if name = "ENV!" then begin
                             mb_emit_synth ctx ln
                               (Printf.sprintf "store %s+Slice_ptr, &%s as ptr" out_reg cname);
                             mb_emit_synth ctx ln
                               (Printf.sprintf "store %s+Slice_len, %d as u64" out_reg
                                  (String.length value))
                           end
                           else begin
                             let slice_reg =
                               Printf.sprintf "__ENV_SLICE_%d_%d" ln.lineno
                                 (List.length ctx.consts_rev)
                             in
                             mb_emit_synth ctx ln
                               (Printf.sprintf "%s = stack_alloc Slice_SIZE" slice_reg);
                             mb_emit_synth ctx ln
                               (Printf.sprintf "store %s+Slice_ptr, &%s as ptr" slice_reg cname);
                             mb_emit_synth ctx ln
                               (Printf.sprintf "store %s+Slice_len, %d as u64" slice_reg
                                  (String.length value));
                             mb_emit_synth ctx ln
                               (Printf.sprintf "store %s+Option_tag, Option_SOME as u64" out_reg);
                             mb_emit_synth ctx ln
                               (Printf.sprintf "store %s+Option_value, %s as ptr" out_reg slice_reg)
                           end;
                           true)
                  | _ ->
                      trap_at Trap.Forbidden_syntax ~file:ln.file ~lineno:ln.lineno
                        ~msg:(Printf.sprintf "%s requires out_reg, \"KEY\"" name) ())
             | "INCLUDE!" ->
                 (match args with
                  | [ path_text ] ->
                      let raw = mb_unquote_arg ln path_text in
                      let resolved =
                        if Util.starts_with raw "/" then raw
                        else Filename.concat (dirname ln.file) raw
                      in
                      let resolved =
                        if Sys.file_exists resolved then resolved
                        else begin
                          let rec try_ancestors dir depth =
                            let cand = Filename.concat dir raw in
                            if Sys.file_exists cand then cand
                            else if depth <= 0 then resolved
                            else
                              let parent = dirname dir in
                              if parent = dir then resolved
                              else try_ancestors parent (depth - 1)
                          in
                          try_ancestors (dirname ln.file) 8
                        end
                      in
                      let canon = normalize_path resolved in
                      if mem_str canon ctx.include_stack then
                        trap_at Trap.Forbidden_syntax ~file:ln.file ~lineno:ln.lineno
                          ~msg:"include cycle" ();
                      ctx.include_stack <- canon :: ctx.include_stack;
                      (try
                         let inc_lines = collect_file ctx ~sidecar:false canon in
                         let inc_lines = materialize_target_native inc_lines in
                         let inc_lines = collect_macros ctx inc_lines in
                         let inc_lines = collect_defs ctx inc_lines in
                         emit_lines ctx ~depth:(depth + 1) inc_lines
                       with exn ->
                         ctx.include_stack <- List.tl ctx.include_stack;
                         raise exn);
                      ctx.include_stack <- List.tl ctx.include_stack;
                      true
                  | _ ->
                      trap_at Trap.Forbidden_syntax ~file:ln.file ~lineno:ln.lineno
                        ~msg:"INCLUDE! requires one quoted path" ())
             | "INCLUDE_STR!" | "INCLUDE_BYTES!" ->
                 (match args with
                  | [ path_text ] ->
                      let raw = mb_unquote_arg ln path_text in
                      let resolved =
                        if Util.starts_with raw "/" then raw
                        else Filename.concat (dirname ln.file) raw
                      in
                      let content =
                        let rec try_ancestors dir depth =
                          let cand = Filename.concat dir raw in
                          if Sys.file_exists cand then mb_read_all_file ln cand
                          else if depth <= 0 then mb_read_all_file ln resolved
                          else
                            let parent = dirname dir in
                            if parent = dir then mb_read_all_file ln resolved
                            else try_ancestors parent (depth - 1)
                        in
                        if Sys.file_exists resolved then mb_read_all_file ln resolved
                        else try_ancestors (dirname ln.file) 8
                      in
                      let cname =
                        Printf.sprintf "__INCLUDE_%d_%d" ln.lineno
                          (List.length ctx.consts_rev)
                      in
                      if name = "INCLUDE_STR!" then
                        mb_emit_synth ctx ln
                          (Printf.sprintf "@const %s = utf8:\"%s\"" cname
                             (mb_escape_sa_string content))
                      else
                        mb_emit_synth ctx ln
                          (Printf.sprintf "@const %s = hex:%s" cname
                             (mb_hex_escape_bytes content));
                      true
                  | _ ->
                      trap_at Trap.Forbidden_syntax ~file:ln.file ~lineno:ln.lineno
                        ~msg:"INCLUDE_STR!/BYTES! requires one quoted path" ())
             | _ -> false
           in
           if handled then incr i else begin
           (match Hashtbl.find_opt ctx.macros effective_name with
            | None ->
                trap_at Trap.Undefined_macro ~file:ln.file ~lineno:ln.lineno
                  ~msg:(Printf.sprintf "undefined macro '%s'" name)
                  ~hint:"macros are defined with [MACRO] NAME %p ... [END_MACRO]" ();
            | Some mac ->
                let bindings = me_bind ln name mac.mparams args [] in
                let sorted_names =
                  match mac.msorted with
                  | Some sn -> sn
                  | None ->
                      let sn = List.sort me_sorted_cmp mac.mparams in
                      mac.msorted <- Some sn;
                      sn
                in
                let subst_texts =
                  me_subst_walk bindings sorted_names []
                    (macro_body mac)
                in
                let exclude =
                  me_exclude_walk [] bindings
                  @
                  (* names constructed from %parameters (e.g.
                     [async_result_%id_%field]) are caller-visible
                     exports by design and must not be renamed *)
                  (let pct_names =
                     match mac.mlhs_pct with
                     | Some ns -> ns
                     | None ->
                         let ns = me_pct_walk [] (macro_body mac) in
                         mac.mlhs_pct <- Some ns;
                         ns
                   in
                   (* bindings keys are exactly mparams, so the
                      cached sorted order substitutes identically
                      to subst_params_map's per-name re-sort *)
                   me_pct_subst_walk bindings sorted_names []
                     pct_names)
                in
                let renamed = hygiene_rename ctx ~exclude subst_texts in
                let new_lines = me_lines_walk ln [] renamed in
                emit_lines ctx ~depth:(depth + 1) new_lines;
                incr i) end);
    end
    (* unit 165: '[' gate (was four string compares per
       ordinary line; all four literals start with '[') *)
    else if c0 = '['
            && (t = "[ELSE]" || t = "[END_IF]" || t = "[END_REP]"
                || t = "[END_MACRO]") then
      trap_at Trap.Forbidden_syntax ~file:ln.file ~lineno:ln.lineno
        ~msg:(Printf.sprintf "unmatched '%s'" t) ()
    else begin
      classify_line_t ctx ln t;
      incr i
    end
  done;
  with exn ->
    ctx.macro_depth <- prev_depth;
    raise exn);
  ctx.macro_depth <- prev_depth

(* ---------------- public entry points ---------------- *)

let profile_enabled () = Sys.getenv_opt "SA_PROFILE" <> None

(* unit 188: sig materialization walk at top level (was
   List.rev_map closure per flatten; order verbatim) *)
let rec fl_sigs_walk sig_tbl acc = function
  | [] -> acc
  | n :: rest -> fl_sigs_walk sig_tbl (Hashtbl.find sig_tbl n :: acc) rest

let flatten_lines ~extra_paths root_lines =
  let t0 = if profile_enabled () then Unix.gettimeofday () else 0.0 in
  let ctx =
    { seen = Hashtbl.create 128;
      visiting = Hashtbl.create 128;
      (* unit 129: presize to sa_std scale (963 case: 4725
         macros, ~1560 defs, ~1569 sigs, 41 consts, 51 files;
         was 1024/64/64/32/32 -- repeated rehash + long chains
         on every registration/lookup).  Fragment ctxs below
         stay small. *)
      defs = Hashtbl.create 2048; def_first = Array.make 256 false;
      macros = Hashtbl.create 8192;
      consts = Hashtbl.create 128; const_first = Array.make 256 false;
      extra_paths;
      sigs_rev = []; sig_tbl = Hashtbl.create 2048;
      consts_rev = [];
      insts_rev = []; inst_count = 0;
      expanded_counter = 0;
      pending_upstream = None;
      macro_serial = 0;
      sig_counter = 0; include_stack = []; macro_depth = 0; expanded_lines = 0 }
  in
  let mark = ref t0 in
  let delta name extra =
    if profile_enabled () then begin
      let now = Unix.gettimeofday () in
      Printf.eprintf "[profile] %s %.4fs%s\n%!" name (now -. !mark) extra;
      mark := now
    end
  in
  let root_lines = materialize_target_native root_lines in
  delta "materialize" (Printf.sprintf " lines=%d" (List.length root_lines));
  check_forbidden_walk root_lines;
  delta "check_forbidden"
    (Printf.sprintf " lines=%d skip=%d scan_bytes=%d" !cnt_fb_lines
       !cnt_fb_skip !cnt_fb_scan_bytes);
  let after_macros = collect_macros ctx root_lines in
  delta "collect_macros"
    (Printf.sprintf " lines=%d macros=%d body=%d dup=%d"
       (List.length after_macros) !cnt_cm_macros !cnt_cm_body
       !cnt_cm_dup);
  let after_defs = collect_defs ctx after_macros in
  delta "collect_defs" (Printf.sprintf " lines=%d" (List.length after_defs));
  let t1 = if profile_enabled () then Unix.gettimeofday () else 0.0 in
  emit_lines ctx ~depth:0 after_defs;
  if profile_enabled () then
    Printf.eprintf
      "[profile] emit %.4fs insts~%d classify=%.4fs/%d collect_read=%.4fs resolve=%.4fs read_io=%.4fs read_split=%.4fs import_scan=%.4fs files=%d bytes=%d fold=%.4fs find_assign=%.4fs classify_body=%.4fs assign_call=%.4fs assign_op=%.4fs assign_other=%.4fs direct=%.4fs\n%!"
      (Unix.gettimeofday () -. t1) (List.length ctx.insts_rev)
      !tm_classify !cnt_classify !tm_collect_read !tm_resolve
      !tm_read_io !tm_read_split !tm_import_scan !cnt_files !cnt_bytes
      !tm_fold !tm_find_assign !tm_classify_body
      !tm_assign_call !tm_assign_op !tm_assign_other !tm_direct;
  { sigs = fl_sigs_walk ctx.sig_tbl [] ctx.sigs_rev;
    consts = List.rev ctx.consts_rev;
    insts = Array.of_list (List.rev ctx.insts_rev) }

let parse_file ?(extra_paths = []) path =
  let ctx0 =
    { seen = Hashtbl.create 8; visiting = Hashtbl.create 8;
      defs = Hashtbl.create 8; def_first = Array.make 256 false; macros = Hashtbl.create 8;
      consts = Hashtbl.create 8; const_first = Array.make 256 false; extra_paths; sigs_rev = []; sig_tbl = Hashtbl.create 64; consts_rev = [];
      insts_rev = []; inst_count = 0; expanded_counter = 0; pending_upstream = None;
      macro_serial = 0; sig_counter = 0; include_stack = []; macro_depth = 0; expanded_lines = 0 }
  in
  let t0 = if profile_enabled () then Unix.gettimeofday () else 0.0 in
  let lines = collect_file ctx0 ~sidecar:false path in
  if profile_enabled () then
    Printf.eprintf "[profile] collect_file %.4fs lines=%d\n%!"
      (Unix.gettimeofday () -. t0) (List.length lines);
  flatten_lines ~extra_paths lines

(* unit 188: parse_string line scan + import expansion walks at
   top level (were scan/concat_map closures per parse_string;
   line order, CR strip and import recursion verbatim) *)
let rec ps_scan source filename n start lineno acc =
  match String.index_from_opt source start '\n' with
  | Some i ->
      let len = i - start in
      let len =
        if len > 0 && source.[i - 1] = '\r' then len - 1 else len
      in
      ps_scan source filename n (i + 1) (lineno + 1)
        ({ src = source; off = start; len; file = filename; lineno;
           fnw = -1 } :: acc)
  | None ->
      let len = n - start in
      let len =
        if len > 0 && source.[n - 1] = '\r' then len - 1 else len
      in
      List.rev
        ({ src = source; off = start; len; file = filename; lineno;
           fnw = -1 } :: acc)

let rec ps_expand ctx0 filename extra_paths acc = function
  | [] -> List.rev acc
  | ln :: rest ->
      if is_import_line ln then begin
        let p =
          parse_import_path (line_text ln) ~file:ln.file
            ~lineno:ln.lineno in
        let resolved =
          resolve_import ~from_file:filename ~extra_paths p in
        ps_expand ctx0 filename extra_paths
          (List.rev_append
             (collect_file ctx0 ~sidecar:false resolved) acc)
          rest
      end
      else ps_expand ctx0 filename extra_paths (ln :: acc) rest

let parse_string ?(filename = "<string>") ?(extra_paths = []) source =
  (* unit 115: span scan, same lines as split_on_char + CR strip *)
  let lines = ps_scan source filename (String.length source) 0 1 [] in
  (* @import inside a string resolves relative to the virtual file's
     directory (usually the current directory for "<string>"). *)
  let ctx0 =
    { seen = Hashtbl.create 8; visiting = Hashtbl.create 8;
      defs = Hashtbl.create 8; def_first = Array.make 256 false; macros = Hashtbl.create 8;
      consts = Hashtbl.create 8; const_first = Array.make 256 false; extra_paths; sigs_rev = []; sig_tbl = Hashtbl.create 64; consts_rev = [];
      insts_rev = []; inst_count = 0; expanded_counter = 0; pending_upstream = None;
      macro_serial = 0; sig_counter = 0; include_stack = []; macro_depth = 0; expanded_lines = 0 }
  in
  let expanded = ps_expand ctx0 filename extra_paths [] lines in
  flatten_lines ~extra_paths expanded

(* Shared with the SAB decoder: parse a rendered call argument list. *)
let parse_call_args_text args_text =
  let ctx =
    { seen = Hashtbl.create 4; visiting = Hashtbl.create 4;
      defs = Hashtbl.create 4; def_first = Array.make 256 false; macros = Hashtbl.create 4;
      consts = Hashtbl.create 4; const_first = Array.make 256 false; extra_paths = []; sigs_rev = []; sig_tbl = Hashtbl.create 64;
      consts_rev = []; insts_rev = []; inst_count = 0; expanded_counter = 0;
      pending_upstream = None; macro_serial = 0; sig_counter = 0;
      include_stack = []; macro_depth = 0; expanded_lines = 0 }
  in
  parse_call_args ctx args_text ~file:"<sab>" ~lineno:0
