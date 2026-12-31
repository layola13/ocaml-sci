(* rust2rattle conversion driver.

   Pipeline (docs/rust2rattle-design.md): Rust source ->
   pre-scan (recover what the SLA parser records-and-skips:
   [use] lines, [mod] declarations, [derive] attributes,
   [pub] visibility, [impl Trait for Type] heads; strip
   [cfg(test)] blocks and [derive] attributes before parse,
   registering every strip) -> Sla_parser in rattle_compat
   mode -> R2r_print -> .rt source.

   Unsupported constructs fail loudly with file:line; nothing
   is silently dropped.  Every strip/mapping is recorded in
   [notes] for the CLI to report. *)

type result = {
  output : string;
  notes : string list;
}

exception Convert_error of string

let starts_with s prefix =
  let n = String.length s and m = String.length prefix in
  n >= m && String.sub s 0 m = prefix

let trim = String.trim

let contains_sub s needle =
  let n = String.length s and m = String.length needle in
  let rec go i =
    i + m <= n && (String.sub s i m = needle || go (i + 1))
  in
  m = 0 || go 0

(* Blank out line comments, block comments and string/char
   literal contents, preserving byte positions and newlines,
   so the pre-scan never matches inside them. *)
let blank_noncode src =
  let b = Bytes.of_string src in
  let n = Bytes.length b in
  let blank i = if Bytes.get b i <> '\n' then Bytes.set b i ' ' in
  let rec go i =
    if i >= n then ()
    else
      match Bytes.get b i with
      | '/' when i + 1 < n && Bytes.get b (i + 1) = '/' ->
          let rec eol j =
            if j < n && Bytes.get b j <> '\n' then begin
              blank j; eol (j + 1)
            end else j
          in
          go (eol i)
      | '/' when i + 1 < n && Bytes.get b (i + 1) = '*' ->
          let rec block j depth =
            if j >= n then j
            else if j + 1 < n && Bytes.get b j = '/' && Bytes.get b (j + 1) = '*' then begin
              blank j; blank (j + 1); block (j + 2) (depth + 1)
            end else if j + 1 < n && Bytes.get b j = '*' && Bytes.get b (j + 1) = '/' then begin
              blank j; blank (j + 1);
              if depth = 1 then j + 2 else block (j + 2) (depth - 1)
            end else begin
              blank j; block (j + 1) depth
            end
          in
          go (block i 0)
      | '"' ->
          blank i;
          let rec str j =
            if j >= n then j
            else if Bytes.get b j = '\\' then begin
              blank j; if j + 1 < n then blank (j + 1); str (j + 2)
            end else if Bytes.get b j = '"' then begin
              blank j; j + 1
            end else begin
              blank j; str (j + 1)
            end
          in
          go (str (i + 1))
      | _ -> go (i + 1)
  in
  go 0;
  Bytes.to_string b

let split_lines s =
  let rec go acc start i =
    if i >= String.length s then
      List.rev (String.sub s start (i - start) :: acc)
    else if s.[i] = '\n' then
      go (String.sub s start (i - start) :: acc) (i + 1) (i + 1)
    else go acc start (i + 1)
  in
  go [] 0 0

let count_char s c =
  let n = ref 0 in
  String.iter (fun x -> if x = c then incr n) s;
  !n

let is_ident_char c =
  (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')
  || (c >= '0' && c <= '9') || c = '_'

(* First identifier at or after [pos], with its end position. *)
let ident_at s pos =
  let n = String.length s in
  let rec skip i =
    if i < n && not (is_ident_char s.[i]) then skip (i + 1) else i
  in
  let start = skip pos in
  let rec take i =
    if i < n && is_ident_char s.[i] then take (i + 1) else i
  in
  let stop = take start in
  if stop = start then ("", start)
  else (String.sub s start (stop - start), stop)

let known_crates = [ "std"; "core"; "alloc"; "crate"; "super"; "self"; "glam" ]

(* Map one [use] line.  Unknown external crates are a loud
   error: their shim does not exist yet (rayon/png/crc32fast
   are later batches, wgpu is excluded). *)
let map_use ~filename ~line ~local_mods text reg =
  let body =
    let t = trim text in
    let t =
      if starts_with t "pub " then
        trim (String.sub t 4 (String.length t - 4))
      else t
    in
    (* t starts with "use " *)
    trim (String.sub t 4 (String.length t - 4))
  in
  let first, _ = ident_at body 0 in
  if List.mem first known_crates || List.mem first local_mods then begin
    reg.R2r_print.use_lines := !(reg.R2r_print.use_lines) @ [ trim text ];
    if first = "glam" then
      reg.R2r_print.notes :=
        !(reg.R2r_print.notes)
        @ [ Printf.sprintf
              "%s:%d: use glam mapped to glam shim module (shims/glam.rt must be in the output crate)"
              filename line ]
  end else
    raise
      (Convert_error
         (Printf.sprintf
            "%s:%d: unsupported use of crate `%s` (no shim yet; known: %s + file-local mods)"
            filename line first (String.concat ", " known_crates)))

type prescan = {
  cleaned : string; (* source with strips blanked, lines preserved *)
  registry : R2r_print.registry;
}

let prescan ~filename src =
  let reg = R2r_print.make_registry () in
  let code = blank_noncode src in
  let lines = Array.of_list (split_lines code) in
  let orig_lines = Array.of_list (split_lines src) in
  let n = Array.length lines in
  let cleaned = Array.copy orig_lines in
  let note fmt =
    Printf.ksprintf
      (fun s -> reg.R2r_print.notes := !(reg.R2r_print.notes) @ [ s ])
      fmt
  in
  (* brace depth at start of each line *)
  let depth_at = Array.make (n + 1) 0 in
  for i = 0 to n - 1 do
    depth_at.(i + 1) <-
      depth_at.(i) + count_char lines.(i) '{' - count_char lines.(i) '}'
  done;
  (* register [as usize] / [as isize] cast sites by line *)
  Array.iteri
    (fun idx line ->
       let count_occ needle =
         let rec go pos acc =
           if pos + String.length needle > String.length line then acc
           else if String.sub line pos (String.length needle) = needle
           then go (pos + String.length needle) (acc + 1)
           else go (pos + 1) acc
         in
         go 0 0
       in
       let u = count_occ "as usize" in
       if u > 0 then
         Hashtbl.replace reg.R2r_print.usize_cast_lines (idx + 1) u;
       let i_ = count_occ "as isize" in
       if i_ > 0 then
         Hashtbl.replace reg.R2r_print.isize_cast_lines (idx + 1) i_)
    lines;
  (* file-local submodule names: [use bsdf::...] inside
     material.rs refers to its own [mod bsdf;] *)
  let local_mods =
    Array.fold_left
      (fun acc line ->
         let t = trim line in
         let t =
           if starts_with t "pub " then
             trim (String.sub t 4 (String.length t - 4))
           else t
         in
         if starts_with t "mod " then
           let name, _ = ident_at t 4 in
           if name = "" then acc else name :: acc
         else acc)
      [] lines
  in
  let pending_derive = ref [] in
  let pending_cfg_test = ref false in
  let current_struct = ref None in
  let i = ref 0 in
  while !i < n do
    let line_no = !i + 1 in
    let code_line = lines.(!i) in
    let t = trim code_line in
    let depth = depth_at.(!i) in
    if !pending_cfg_test then begin
      (* strip the whole cfg(test) item: blank lines until the
         brace depth returns to the item's start depth *)
      let start_depth = depth in
      let j = ref !i in
      let seen_brace = ref false in
      while
        !j < n
        && not
             (!seen_brace && depth_at.(!j) <= start_depth)
      do
        if count_char lines.(!j) '{' > 0 then seen_brace := true;
        cleaned.(!j) <- "";
        incr j
      done;
      note "%s:%d: cfg(test) item stripped (%d lines)"
        filename line_no (!j - !i);
      pending_cfg_test := false;
      i := !j
    end else if starts_with t "#[cfg(test)]" || starts_with t "#[cfg(all(test" then begin
      cleaned.(!i) <- "";
      pending_cfg_test := true;
      incr i
    end else if starts_with t "#[cfg(" then begin
      raise
        (Convert_error
           (Printf.sprintf
              "%s:%d: unsupported cfg attribute (only cfg(test) stripping in first batch): %s"
              filename line_no t))
    end else if starts_with t "#[derive(" then begin
      (* register derive names; strip the attribute before
         parse so the parser does not synthesize marker impls;
         the printer re-emits #[derive(...)] on the type *)
      let inner =
        let a = String.index t '(' + 1 in
        let b = String.rindex t ')' in
        String.sub t a (b - a)
      in
      let names =
        List.map trim (String.split_on_char ',' inner)
        |> List.filter (fun s -> s <> "")
      in
      pending_derive := names;
      cleaned.(!i) <- "";
      note "%s:%d: derive(%s) stripped from AST, registered for re-emit"
        filename line_no (String.concat ", " names);
      incr i
    end else if starts_with t "#[" then begin
      (* other attributes (inline/allow/repr/...): the parser
         records and skips them; register the strip *)
      note "%s:%d: attribute stripped: %s" filename line_no t;
      incr i
    end else if depth = 0 && (starts_with t "use " || starts_with t "pub use ") then begin
      map_use ~filename ~line:line_no ~local_mods orig_lines.(!i) reg;
      incr i
    end else if depth = 0
              && (starts_with t "pub mod " || starts_with t "mod ")
    then begin
      if contains_sub t "{" then
        raise
          (Convert_error
             (Printf.sprintf
                "%s:%d: inline `mod name { ... }` not supported in first batch (use `mod name;` file modules)"
                filename line_no));
      reg.R2r_print.mod_decls :=
        !(reg.R2r_print.mod_decls) @ [ trim orig_lines.(!i) ];
      incr i
    end else if depth = 0
              && (starts_with t "pub struct " || starts_with t "struct "
                  || starts_with t "pub enum " || starts_with t "enum "
                  || starts_with t "pub const " || starts_with t "pub type "
                  || starts_with t "pub trait " || starts_with t "trait ")
    then begin
      let is_pub = starts_with t "pub " in
      let kw_end =
        let kw =
          if contains_sub t "struct " then "struct "
          else if contains_sub t "enum " then "enum "
          else if contains_sub t "const " then "const "
          else if contains_sub t "trait " then "trait "
          else "type "
        in
        let rec find i =
          if i + String.length kw <= String.length t
             && String.sub t i (String.length kw) = kw
          then i + String.length kw
          else find (i + 1)
        in
        find 0
      in
      let name, _ = ident_at t kw_end in
      if is_pub then Hashtbl.replace reg.R2r_print.pub_names name ();
      if !pending_derive <> [] then begin
        Hashtbl.replace reg.R2r_print.derives name !pending_derive;
        pending_derive := []
      end;
      if contains_sub t "struct " then begin
        current_struct := Some name;
        (* same-line fields: pub struct S { pub x: f32, ... } *)
        let rec scan_pub pos =
          if pos + 4 <= String.length t then
            if String.sub t pos 4 = "pub " then begin
              let fname, fend = ident_at t (pos + 4) in
              let rest =
                if fend < String.length t then
                  trim (String.sub t fend (String.length t - fend))
                else ""
              in
              if fname <> "" && starts_with rest ":" then begin
                let tbl =
                  match Hashtbl.find_opt reg.R2r_print.pub_fields name with
                  | Some tbl -> tbl
                  | None ->
                      let tbl = Hashtbl.create 8 in
                      Hashtbl.replace reg.R2r_print.pub_fields name tbl;
                      tbl
                in
                Hashtbl.replace tbl fname ()
              end;
              scan_pub (pos + 4)
            end else scan_pub (pos + 1)
        in
        scan_pub 0
      end;
      incr i
    end else if depth = 0 && starts_with t "impl" then begin
      (* impl [Trait for] Type : register trait heads; the AST
         impl_decl only carries the type name *)
      let body = trim (String.sub t 4 (String.length t - 4)) in
      let body =
        if starts_with body "<" then
          (* skip generic params <...> *)
          let rec skip d j =
            if j >= String.length body then j
            else if body.[j] = '<' then skip (d + 1) (j + 1)
            else if body.[j] = '>' then
              if d = 1 then j + 1 else skip (d - 1) (j + 1)
            else skip d (j + 1)
          in
          trim (String.sub body (skip 0 0)
                  (String.length body - skip 0 0))
        else body
      in
      (match
         let rec find_for j =
           if j + 5 <= String.length body
              && String.sub body j 5 = " for "
           then Some j
           else if j < String.length body then find_for (j + 1)
           else None
         in
         find_for 0
       with
       | Some j ->
           let trait_path = trim (String.sub body 0 j) in
           let type_part =
             trim
               (String.sub body (j + 5)
                  (String.length body - j - 5))
           in
           let type_name, _ = ident_at type_part 0 in
           reg.R2r_print.trait_impls :=
             !(reg.R2r_print.trait_impls) @ [ (type_name, trait_path) ];
           note "%s:%d: impl %s for %s registered (AST carries type only)"
             filename line_no trait_path type_name
       | None -> ());
      incr i
    end else begin
      (* struct field pub registration at depth 1 *)
      (match !current_struct with
       | Some sname when depth = 1 && starts_with t "pub " ->
           let fname, _ = ident_at t 4 in
           let tbl =
             match Hashtbl.find_opt reg.R2r_print.pub_fields sname with
             | Some tbl -> tbl
             | None ->
                 let tbl = Hashtbl.create 8 in
                 Hashtbl.replace reg.R2r_print.pub_fields sname tbl;
                 tbl
           in
           Hashtbl.replace tbl fname ()
       | _ -> ());
      if depth = 0 && t = "}" then current_struct := None;
      incr i
    end
  done;
  { cleaned = String.concat "\n" (Array.to_list cleaned);
    registry = reg }

let convert ~filename src =
  let { cleaned; registry } = prescan ~filename src in
  Sla_error.set_filename filename;
  Sla_error.reset_warnings ();
  Sla_error.set_rattle_compat true;
  let prog =
    try Sla_parser.parse_source ("@rattle_compat; " ^ cleaned)
    with Sla_error.Error (span, msg) ->
      raise
        (Convert_error
           (Printf.sprintf "%s:%d:%d: parse: %s" filename span.line
              span.col msg))
  in
  let warnings =
    List.map
      (fun (span, msg) ->
         Printf.sprintf "%s:%d:%d: parser warning: %s" filename
           span.Sla_error.line span.col msg)
      (Sla_error.warnings ())
  in
  let output =
    try R2r_print.print_program registry prog
    with R2r_print.Unsupported (span, msg) ->
      raise
        (Convert_error
           (Printf.sprintf "%s:%d:%d: unsupported: %s" filename
              span.Sla_error.line span.col msg))
  in
  { output; notes = !(registry.R2r_print.notes) @ warnings }

(* Debug dump of the parsed decl surface (parser loss probe). *)
let dump_decls ~filename src =
  let { cleaned; registry = _ } = prescan ~filename src in
  Sla_error.set_filename filename;
  Sla_error.reset_warnings ();
  Sla_error.set_rattle_compat true;
  let prog = Sla_parser.parse_source ("@rattle_compat; " ^ cleaned) in
  let open Sla_ast in
  List.map
    (fun d ->
       match d with
       | Func f ->
           Printf.sprintf "Func %s pub=%b params=%d line=%d" f.fname
             f.fpub (List.length f.params) f.fspan.line
       | Struct s ->
           Printf.sprintf "Struct %s fields=%s line=%d" s.sname
             (String.concat "," (List.map fst s.sfields)) s.sspan.line
       | Enum e ->
           Printf.sprintf "Enum %s variants=%s line=%d" e.ename
             (String.concat ","
                (List.map (fun v -> v.vname) e.evariants))
             e.espan.line
       | Impl i ->
           Printf.sprintf "Impl %s methods=%s line=%d" i.itype
             (String.concat ","
                (List.map (fun (f, _) -> f.fname) i.imethods))
             i.ispan.line
       | Const c -> Printf.sprintf "Const %s line=%d" c.cname c.cspan.line
       | Import (s, _) -> "Import " ^ s
       | Type_alias a -> "Alias " ^ a.aname
       | Test t -> "Test " ^ t.tname
       | Macro m -> "Macro " ^ m.mname
       | Using (s, _) -> "Using " ^ s
       | Sublanguage_reg (s, _) -> "Sublanguage " ^ s
       | Shader sh -> "Shader " ^ sh.shname
       | Check_hook (s, _) -> "Check_hook " ^ s)
    prog.decls
