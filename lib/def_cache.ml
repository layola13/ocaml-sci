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
  hash : string; (* Digest hex of [section] *)
  section : string;
}

type edge_kind = Call | Inline | Const_ref

type edge = { src : string; dst : string; ekind : edge_kind }

let kind_name = function
  | Const -> "const" | Extern -> "extern" | Func -> "func"
  | Other -> "other" | Preamble -> "preamble"

let edge_kind_name = function
  | Call -> "call" | Inline -> "inline" | Const_ref -> "const_ref"

let hash_of section = Digest.to_hex (Digest.string section)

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
  let i = ref 0 in
  while !i < n do
    let line_end =
      match String.index_from_opt source !i '\n' with
      | Some e -> e
      | None -> n
    in
    let line = String.sub source !i (line_end - !i) in
    (match def_start line with
     | Some (name, kind) -> starts := (!i, name, kind) :: !starts
     | None -> ());
    i := line_end + 1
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
       let section = String.sub source off (upto - off) in
       let count = try Hashtbl.find seen name with Not_found -> 0 in
       Hashtbl.replace seen name (count + 1);
       let name =
         if count = 0 then name
         else Printf.sprintf "%s#%d" name (count + 1)
       in
       { name; kind; hash = hash_of section; section })
    (build bounds)

(* ---------- reference graph ---------- *)

(* Edges out of each definition.  Token scan over the section:
   [call @name] -> Call; other [@name] -> Inline (approximation,
   see header); [&CONST] or a bare token naming a @const ->
   Const_ref.  Only edges to known definition names are kept;
   self-edges are dropped (they cannot widen a closure). *)
let extract_edges defs =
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
    let s = d.section in
    let n = String.length s in
    let found : (string * edge_kind, unit) Hashtbl.t = Hashtbl.create 16 in
    let add dst ekind =
      if dst <> d.name then Hashtbl.replace found (dst, ekind) ()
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
  List.concat_map edges_of defs

(* ---------- replaceable storage ---------- *)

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
  val close : t -> unit
end

let ensure_dir dir =
  try Unix.mkdir dir 0o755
  with Unix.Unix_error (Unix.EEXIST, _, _) -> ()

module Duck_store : STORE = struct
  type t = { db : Duck_db.db; path : string }
  let name = "duck"

  let die = function Ok x -> x | Error e -> failwith ("duck-db: " ^ e)

  let open_store dir =
    ensure_dir dir;
    let path = Filename.concat dir "defcache.duck" in
    if Sys.file_exists path then { db = die (Duck_db.load path); path }
    else begin
      let db = Duck_db.open_db () in
      die (Duck_db.create_table db "defs" [ "name"; "hash"; "section" ]);
      die (Duck_db.create_table db "edges" [ "src"; "dst"; "kind" ]);
      die (Duck_db.create_index db "defs" "name");
      die (Duck_db.create_index db "edges" "dst");
      die (Duck_db.create_index db "edges" "src");
      { db; path }
    end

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
                        Duck_db.Text d.section ])
                   defs)));
    List.iter
      (fun e ->
         die (Duck_db.insert t.db "edges"
                [ Duck_db.Text e.src; Duck_db.Text e.dst;
                  Duck_db.Text (edge_kind_name e.ekind) ]))
      edges;
    die (Duck_db.save t.db t.path)

  let close _ = ()
end

(* Non-duck backend proving the interface is replaceable:
   whole-state Marshal file.  Deliberately naive (rewrites all
   state per store); it is a correctness witness, not a
   performance contender. *)
module File_store : STORE = struct
  type state = {
    defs : (string * string * string) list; (* name, hash, section *)
    edges : (string * string * string) list;
  }
  type t = { path : string; mutable state : state }
  let name = "file"

  let open_store dir =
    ensure_dir dir;
    let path = Filename.concat dir "defcache.marshal" in
    let state =
      if Sys.file_exists path then begin
        let ic = open_in_bin path in
        let s : state = Marshal.from_channel ic in
        close_in ic;
        s
      end
      else { defs = []; edges = [] }
    in
    { path; state }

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
      { defs =
          kept_defs
          @ List.map (fun d -> (d.name, d.hash, d.section)) defs;
        edges =
          kept_edges
          @ List.map (fun e -> (e.src, e.dst, edge_kind_name e.ekind)) edges };
    let tmp = t.path ^ ".tmp" in
    let oc = open_out_bin tmp in
    Marshal.to_channel oc t.state [];
    close_out oc;
    Unix.rename tmp t.path

  let close _ = ()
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
let assemble (module S : STORE) ~dir ~source =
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
       if Hashtbl.mem in_closure d.name then Buffer.add_string buf d.section
       else
         match Hashtbl.find_opt fetched d.name with
         | Some s when hash_of s = d.hash ->
             incr reused;
             Buffer.add_string buf s
         | _ ->
             extra_rebuild := d :: !extra_rebuild;
             Buffer.add_string buf d.section)
    defs;
  let rebuild_all = rebuild @ !extra_rebuild in
  let rebuild_set : (string, unit) Hashtbl.t = Hashtbl.create 64 in
  List.iter (fun d -> Hashtbl.replace rebuild_set d.name ()) rebuild_all;
  S.store store ~defs:rebuild_all
    ~edges:(List.filter (fun e -> Hashtbl.mem rebuild_set e.src) edges)
    ~deleted;
  S.close store;
  ( Buffer.contents buf,
    { store_name = S.name;
      defs = List.length defs;
      edges = List.length edges;
      changed = List.length changed;
      deleted = List.length deleted;
      closure = List.length rebuild_all;
      reused = !reused } )
