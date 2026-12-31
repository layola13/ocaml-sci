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
      | '\'' ->
          (* char literal ['x'] / ['\n'] / ['{']: blank it so
             brace counting never sees its contents; lifetimes
             ['a] have no closing quote and stay *)
          let char_end =
            if i + 2 < n && Bytes.get b (i + 1) = '\\' then begin
              let rec esc j =
                if j >= n then None
                else if Bytes.get b j = '\'' then Some (j + 1)
                else esc (j + 1)
              in
              esc (i + 2)
            end else if
              i + 2 < n && Bytes.get b (i + 2) = '\''
              && Bytes.get b (i + 1) <> '\''
            then Some (i + 3)
            else None
          in
          (match char_end with
           | Some e ->
               for j = i to e - 1 do
                 blank j
               done;
               go e
           | None -> go (i + 1))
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

let known_crates =
  [ "std"; "core"; "alloc"; "crate"; "super"; "self"; "glam";
    "rayon"; "symplect3d" ]

(* Map one [use] line.  Unknown external crates are a loud
   error: their shim does not exist yet (rayon/png/crc32fast
   are later batches, wgpu is excluded). *)
(* Strip a leading visibility ([pub], [pub(crate)],
   [pub(super)], [pub(in path)]) from trimmed text.
   Returns (visibility text option, rest). *)
let strip_vis t =
  if starts_with t "pub(" then
    match String.index_opt t ')' with
    | Some j ->
        ( Some (String.sub t 0 (j + 1)),
          trim (String.sub t (j + 1) (String.length t - j - 1)) )
    | None -> (None, t)
  else if starts_with t "pub " then
    (Some "pub", trim (String.sub t 4 (String.length t - 4)))
  else (None, t)

let map_use ~filename ~line ~local_mods text reg =
  let body =
    let _, t = strip_vis (trim text) in
    (* t starts with "use " *)
    trim (String.sub t 4 (String.length t - 4))
  in
  let first, _ = ident_at body 0 in
  if List.mem first known_crates || List.mem first local_mods then begin
    if first = "rayon" && contains_sub body "prelude" then begin
      (* serial rayon mapping: par_iter/into_par_iter/etc.
         are rewritten to the serial iterator forms by the
         pre-scan, so the prelude trait import is not needed
         in the output *)
      reg.R2r_print.notes :=
        !(reg.R2r_print.notes)
        @ [ Printf.sprintf
              "%s:%d: use rayon::prelude::* stripped (serial rayon mapping: par_* methods rewritten to iter forms)"
              filename line ]
    end else begin
      (* self-reference use (batch 7): the bin-side
         [use symplect3d::render::Scene;] names this same
         crate; the converted output is one crate, so the
         crate name maps to the module path root [crate::] *)
      let use_text =
        if first = "symplect3d" then begin
          let t = trim text in
          let rec find pos =
            if pos + 10 > String.length t then t
            else if String.sub t pos 10 = "symplect3d" then
              String.sub t 0 pos ^ "crate"
              ^ String.sub t (pos + 10)
                  (String.length t - pos - 10)
            else find (pos + 1)
          in
          find 0
        end else trim text
      in
      reg.R2r_print.use_lines :=
        !(reg.R2r_print.use_lines) @ [ use_text ];
      if first = "symplect3d" then
        reg.R2r_print.notes :=
          !(reg.R2r_print.notes)
          @ [ Printf.sprintf
                "%s:%d: use symplect3d:: mapped to crate:: (self-reference; converted output is one crate)"
                filename line ];
      if first = "glam" then
        reg.R2r_print.notes :=
          !(reg.R2r_print.notes)
          @ [ Printf.sprintf
                "%s:%d: use glam mapped to glam shim module (shims/glam.rt must be in the output crate)"
                filename line ];
      if first = "rayon" then
        reg.R2r_print.notes :=
          !(reg.R2r_print.notes)
          @ [ Printf.sprintf
                "%s:%d: use rayon mapped to serial rayon shim module (shims/rayon.rt must be in the output crate)"
                filename line ]
    end
  end else
    raise
      (Convert_error
         (Printf.sprintf
            "%s:%d: unsupported use of crate `%s` (no shim yet; known: %s + file-local mods)"
            filename line first (String.concat ", " known_crates)))

(* ---- cfg evaluation (batch 2) ----

   Acceptance caliber: symplect3d default features (Cargo.toml
   has no [default] feature; [wgpu] and [adult-motion] are
   off), unix/x86_64/gnu target, release profile
   (debug_assertions off), not test/doctest.  Unknown cfg
   names/keys/features are a loud error, never silently
   false: a typo'd cfg must not quietly drop code. *)
let cfg_error ~filename ~line msg =
  raise
    (Convert_error
       (Printf.sprintf "%s:%d: cfg: %s" filename line msg))

let eval_cfg ~filename ~line (s : string) : bool =
  let n = String.length s in
  let pos = ref 0 in
  let skip_ws () =
    while !pos < n && (s.[!pos] = ' ' || s.[!pos] = '\t') do
      incr pos
    done
  in
  let peek () =
    skip_ws ();
    if !pos < n then Some s.[!pos] else None
  in
  let ident () =
    skip_ws ();
    let start = !pos in
    while !pos < n && is_ident_char s.[!pos] do
      incr pos
    done;
    if !pos = start then
      cfg_error ~filename ~line (Printf.sprintf "expected a cfg name in cfg(%s)" s);
    String.sub s start (!pos - start)
  in
  let string_lit () =
    skip_ws ();
    if !pos >= n || s.[!pos] <> '"' then
      cfg_error ~filename ~line
        (Printf.sprintf "expected a string value in cfg(%s)" s);
    incr pos;
    let start = !pos in
    while !pos < n && s.[!pos] <> '"' do
      incr pos
    done;
    if !pos >= n then
      cfg_error ~filename ~line (Printf.sprintf "unterminated string in cfg(%s)" s);
    let v = String.sub s start (!pos - start) in
    incr pos;
    v
  in
  let known_feature = function
    | "wgpu" | "adult-motion" -> false
    | f ->
        cfg_error ~filename ~line
          (Printf.sprintf
             "unknown feature %S (symplect3d features: wgpu, adult-motion; both off by default)"
             f)
  in
  let key_value key value =
    match key with
    | "feature" -> known_feature value
    | "target_os" -> value = "linux"
    | "target_arch" -> value = "x86_64"
    | "target_env" -> value = "gnu"
    | "target_family" -> value = "unix"
    | "target_pointer_width" -> value = "64"
    | "target_endian" -> value = "little"
    | "target_vendor" -> value = "unknown"
    | "panic" -> value = "unwind"
    | "target_feature" ->
        cfg_error ~filename ~line
          "cfg(target_feature = ...) is not modelled (CPU feature set not pinned)"
    | _ ->
        cfg_error ~filename ~line
          (Printf.sprintf "unknown cfg key %S" key)
  in
  let bare name =
    match name with
    | "test" | "doctest" | "debug_assertions" | "windows" -> false
    | "unix" -> true
    | _ ->
        cfg_error ~filename ~line
          (Printf.sprintf
             "unknown cfg name %S (modelled: test/doctest/debug_assertions/unix/windows)"
             name)
  in
  let rec expr () =
    let name = ident () in
    match peek () with
    | Some '(' when name = "all" || name = "any" || name = "not" ->
        incr pos;
        let rec args acc =
          match peek () with
          | Some ')' ->
              incr pos;
              List.rev acc
          | _ ->
              let v = expr () in
              (match peek () with
               | Some ',' -> incr pos
               | _ -> ());
              args (v :: acc)
        in
        let vs = args [] in
        (match name with
         | "all" -> List.for_all (fun v -> v) vs
         | "any" -> List.exists (fun v -> v) vs
         | _ ->
             (match vs with
              | [ v ] -> not v
              | _ ->
                  cfg_error ~filename ~line
                    (Printf.sprintf "cfg(not(...)) takes one argument in cfg(%s)" s)))
    | Some '=' ->
        incr pos;
        key_value name (string_lit ())
    | _ -> bare name
  in
  let v = expr () in
  skip_ws ();
  if !pos < n then
    cfg_error ~filename ~line
      (Printf.sprintf "trailing text in cfg(%s)" s);
  v

(* Split [a, b, c] at top-level commas (paren/bracket/angle
   depth zero, string literals skipped). *)
let split_top_commas s =
  let n = String.length s in
  let rec go i depth start acc =
    if i >= n then
      List.rev (trim (String.sub s start (n - start)) :: acc)
    else
      match s.[i] with
      | '"' ->
          let rec str j =
            if j >= n then j
            else if s.[j] = '\\' then str (j + 2)
            else if s.[j] = '"' then j + 1
            else str (j + 1)
          in
          go (str (i + 1)) depth start acc
      | '(' | '[' | '<' -> go (i + 1) (depth + 1) start acc
      | '>' when i > 0 && s.[i - 1] = '-' -> go (i + 1) depth start acc
      | ')' | ']' | '>' -> go (i + 1) (depth - 1) start acc
      | ',' when depth = 0 ->
          go (i + 1) depth (i + 1)
            (trim (String.sub s start (i - start)) :: acc)
      | _ -> go (i + 1) depth start acc
  in
  if trim s = "" then [] else go 0 0 0 []

type prescan = {
  cleaned : string; (* source with strips blanked, lines preserved *)
  registry : R2r_print.registry;
}

let prescan ~filename ?(verbatim_consts = []) src =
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
  let error line fmt =
    Printf.ksprintf
      (fun s ->
         raise (Convert_error (Printf.sprintf "%s:%d: %s" filename line s)))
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
         Hashtbl.replace reg.R2r_print.isize_cast_lines (idx + 1) i_;
       (* tuple field access [.0]..[.9] (not a float literal:
          preceded by an identifier, [)] or []]) *)
       let tup = ref 0 in
       for pos = 1 to String.length line - 2 do
         if
           line.[pos] = '.'
           && line.[pos + 1] >= '0' && line.[pos + 1] <= '9'
           && (is_ident_char line.[pos - 1]
               || line.[pos - 1] = ')' || line.[pos - 1] = ']')
           && not
                (pos + 2 < String.length line
                 && is_ident_char line.[pos + 2])
         then incr tup
       done;
       if !tup > 0 then
         Hashtbl.replace reg.R2r_print.tuple_access_lines
           (idx + 1) !tup;
       let unit_ctors =
         count_occ "Ok(())" + count_occ "Err(())"
         + count_occ "Some(())"
       in
       if unit_ctors > 0 then
         Hashtbl.replace reg.R2r_print.unit_ctor_lines
           (idx + 1) unit_ctors)
    lines;
  (* cfg!(...) expression macro: fold to a boolean literal
     under the acceptance caliber.  The SLA parser evaluates
     cfg! with an empty cfg set (unix would read false), so
     folding here is the correct mapping.  Occurrences with
     a [$] metavariable (inside macro_rules) are left for
     macro expansion. *)
  let fold_cfg_bang () =
    for idx = 0 to n - 1 do
      let line = lines.(idx) in
      let rec scan pos =
        if pos + 5 <= String.length line then
          if String.sub line pos 5 = "cfg!(" then begin
            (* find matching close paren in the original line *)
            let orig = orig_lines.(idx) in
            let rec close j depth =
              if j >= String.length orig then None
              else if orig.[j] = '(' then close (j + 1) (depth + 1)
              else if orig.[j] = ')' then
                if depth = 1 then Some j else close (j + 1) (depth - 1)
              else close (j + 1) depth
            in
            match close (pos + 4) 0 with
            | Some j ->
                let inner =
                  String.sub orig (pos + 5) (j - pos - 5)
                in
                if contains_sub inner "$" then scan (pos + 5)
                else begin
                  let v =
                    eval_cfg ~filename ~line:(idx + 1) inner
                  in
                  let lit = if v then "true" else "false" in
                  let width = j - pos + 1 in
                  let padded =
                    lit ^ String.make (width - String.length lit) ' '
                  in
                  let splice s =
                    String.sub s 0 pos ^ padded
                    ^ String.sub s (j + 1)
                        (String.length s - j - 1)
                  in
                  cleaned.(idx) <- splice cleaned.(idx);
                  lines.(idx) <- splice lines.(idx);
                  note "%s:%d: cfg!(%s) folded to %s (default features, unix/x86_64, release)"
                    filename (idx + 1) (trim inner) lit;
                  scan (j + 1)
                end
            | None ->
                error (idx + 1) "unterminated cfg!(...) on one line"
          end else scan (pos + 1)
      in
      scan 0
    done
  in
  fold_cfg_bang ();
  (* file-local submodule names: [use bsdf::...] inside
     material.rs refers to its own [mod bsdf;] *)
  let local_mods =
    Array.fold_left
      (fun acc line ->
         let _, t = strip_vis (trim line) in
         if starts_with t "mod " then
           let name, _ = ident_at t 4 in
           if name = "" then acc else name :: acc
         else acc)
      [] lines
  in
  (* Blank cleaned.(idx) columns [a, b) with spaces. *)
  let blank_cols idx a b =
    let s = cleaned.(idx) in
    let b = min b (String.length s) in
    if a < b then
      cleaned.(idx) <-
        String.sub s 0 a ^ String.make (b - a) ' '
        ^ String.sub s b (String.length s - b)
  in
  (* Strip the item starting at line [start] (the first line
     after a false cfg attribute): blank it in [cleaned] and
     return the first line after the item.  The item ends at
     a top-level [;] or [,] (use/mod/field/variant/let), at
     the closing brace of its block (fn/struct/impl/if/match
     arm block, plus a trailing [;] or [,]), or before the
     enclosing block's [}] (tail expression). *)
  let strip_item start =
    let brace = ref 0 in
    let paren = ref 0 in
    let bracket = ref 0 in
    let seen_brace = ref false in
    let started = ref false in
    let result = ref n in
    let idx = ref start in
    let finished = ref false in
    while !idx < n && not !finished do
      let line = lines.(!idx) in
      let len = String.length line in
      let col = ref 0 in
      while !col < len && not !finished do
        let c = line.[!col] in
        (match c with
         | ' ' | '\t' | '\r' -> ()
         | '{' ->
             started := true;
             seen_brace := true;
             incr brace
         | '}' ->
             if !brace = 0 then begin
               (* enclosing block closes: item was a tail
                  expression ending on the previous line *)
               result := !idx;
               finished := true
             end else begin
               decr brace;
               if !brace = 0 && !paren = 0 && !bracket = 0 then begin
                 (* block item ends here; consume a trailing
                    [;] or [,] on the same line if present *)
                 let j = ref (!col + 1) in
                 while
                   !j < len && (line.[!j] = ' ' || line.[!j] = '\t')
                 do
                   incr j
                 done;
                 if
                   !j < len
                   && (line.[!j] = ';' || line.[!j] = ',')
                 then begin
                   blank_cols !idx 0 (!j + 1);
                   if trim (String.sub line (!j + 1) (len - !j - 1)) = ""
                   then result := !idx + 1
                   else result := !idx
                 end else begin
                   blank_cols !idx 0 (!col + 1);
                   if trim (String.sub line (!col + 1) (len - !col - 1)) = ""
                   then result := !idx + 1
                   else result := !idx
                 end;
                 finished := true
               end
             end
         | '(' ->
             started := true;
             incr paren
         | ')' -> decr paren
         | '[' ->
             started := true;
             incr bracket
         | ']' -> decr bracket
         | ';' | ','
           when !started && !brace = 0 && !paren = 0 && !bracket = 0
                && not !seen_brace ->
             blank_cols !idx 0 (!col + 1);
             if trim (String.sub line (!col + 1) (len - !col - 1)) = ""
             then result := !idx + 1
             else result := !idx;
             finished := true
         | _ -> started := true);
        incr col
      done;
      if not !finished then begin
        cleaned.(!idx) <- "";
        incr idx
      end
    done;
    !result
  in
  (* Pending attributes waiting for their item: derive names
     and verbatim attribute texts, in source order. *)
  let pending_derive = ref [] in
  let pending_attrs = ref [] in
  let current_struct = ref None (* (name, brace depth of decl) *) in
  let register_field sname fname vis =
    let tbl =
      match Hashtbl.find_opt reg.R2r_print.pub_fields sname with
      | Some tbl -> tbl
      | None ->
          let tbl = Hashtbl.create 8 in
          Hashtbl.replace reg.R2r_print.pub_fields sname tbl;
          tbl
    in
    Hashtbl.replace tbl fname vis
  in
  (* Validate + classify one attribute (inner text, without
     the #[ ]).  Returns [`Derive names | `Reemit text |
     `Strip note-text | `Cfg expr | `Cfg_attr (cond, attr)]. *)
  let classify_attr ~line inner =
    let inner = trim inner in
    let name, rest =
      (* path up to '(' or '=' or end *)
      let rec take i =
        if i < String.length inner
           && (is_ident_char inner.[i] || inner.[i] = ':')
        then take (i + 1)
        else i
      in
      let j = take 0 in
      ( String.sub inner 0 j,
        trim (String.sub inner j (String.length inner - j)) )
    in
    let args =
      if starts_with rest "("
         && String.length rest > 0
         && rest.[String.length rest - 1] = ')'
      then Some (String.sub rest 1 (String.length rest - 2))
      else None
    in
    match name with
    | "cfg" ->
        (match args with
         | Some a -> `Cfg a
         | None -> error line "malformed #[cfg] attribute")
    | "cfg_attr" ->
        (match args with
         | Some a ->
             (match split_top_commas a with
              | cond :: attr_parts when attr_parts <> [] ->
                  `Cfg_attr (cond, String.concat ", " attr_parts)
              | _ -> error line "malformed #[cfg_attr] attribute")
         | None -> error line "malformed #[cfg_attr] attribute")
    | "derive" ->
        (match args with
         | Some a ->
             `Derive
               (List.filter (fun s -> s <> "") (split_top_commas a))
         | None -> error line "malformed #[derive] attribute")
    | "repr" ->
        (match args with
         | Some a ->
             let parts = split_top_commas a in
             List.iter
               (fun p ->
                  let base, _ = ident_at p 0 in
                  if
                    not
                      (List.mem base
                         [ "C"; "transparent"; "align"; "packed";
                           "Rust"; "u8"; "u16"; "u32"; "u64"; "u128";
                           "usize"; "i8"; "i16"; "i32"; "i64"; "i128";
                           "isize" ])
                  then
                    error line
                      "unsupported repr(%s): unknown repr argument %s (layout semantics must not be dropped silently)"
                      a base)
               parts;
             `Reemit ("#[" ^ inner ^ "]")
         | None -> error line "malformed #[repr] attribute")
    | "non_exhaustive" | "inline" | "cold" | "track_caller"
    | "must_use" | "default" | "allow" | "deny" | "warn"
    | "forbid" | "deprecated" ->
        `Reemit ("#[" ^ inner ^ "]")
    | "doc" ->
        if inner = "doc(hidden)" then `Reemit ("#[" ^ inner ^ "]")
        else `Strip "doc attribute (documentation only)"
    | "rustfmt::skip" -> `Strip "rustfmt::skip (formatting only)"
    | "test" | "ignore" ->
        error line
          "#[%s] outside a cfg(test) item: test items are not converted (strip via cfg(test) or exclude the file)"
          name
    | _ ->
        error line
          "unsupported attribute #[%s]: not in the rust2rattle attribute surface (cfg/cfg_attr/derive/repr/non_exhaustive/inline/cold/track_caller/must_use/default/allow/doc); refusing to drop it silently"
          inner
  in
  (* Attach pending derive/attrs to the item on [line_no]
     whose trimmed code text is [t]. *)
  let attach_pending ~line_no t =
    let _, body = strip_vis t in
    let is_type_decl =
      starts_with body "struct " || starts_with body "enum "
      || starts_with body "trait " || starts_with body "union "
    in
    let is_fn =
      starts_with body "fn " || starts_with body "const fn "
      || starts_with body "async fn " || starts_with body "unsafe fn "
    in
    if !pending_derive <> [] then begin
      if is_type_decl then begin
        let kw_len =
          if starts_with body "struct " then 7
          else if starts_with body "enum " then 5
          else if starts_with body "trait " then 6
          else 6
        in
        let name, _ = ident_at body kw_len in
        let prev =
          match Hashtbl.find_opt reg.R2r_print.derives name with
          | Some l -> l
          | None -> []
        in
        Hashtbl.replace reg.R2r_print.derives name
          (prev @ !pending_derive)
      end else
        error line_no
          "#[derive(...)] on a non-type item is not supported: %s" t;
      pending_derive := []
    end;
    if !pending_attrs <> [] then begin
      let keep =
        List.filter
          (fun a ->
             (* allow/doc on fields and other items the printer
                has no span for: strip with a note (lint/doc
                only).  Everything else must re-emit. *)
             let lint_only =
               starts_with a "#[allow" || starts_with a "#[deny"
               || starts_with a "#[warn" || starts_with a "#[forbid"
               || starts_with a "#[doc"
             in
             if
               (not is_type_decl) && (not is_fn)
               && (starts_with a "#[repr" || starts_with a "#[inline"
                   || starts_with a "#[cold"
                   || starts_with a "#[track_caller"
                   || starts_with a "#[must_use")
             then
               error line_no
                 "attribute %s on an item the printer cannot attach it to: %s"
                 a t;
             if
               (not is_type_decl) && (not is_fn)
               && not (starts_with a "#[default]")
               && not (starts_with a "#[non_exhaustive]")
               && lint_only
             then begin
               note "%s:%d: attribute stripped (lint/doc only, no printer span for this item): %s"
                 filename line_no a;
               false
             end else true)
          !pending_attrs
      in
      (match keep with
       | [] -> ()
       | _ ->
           let prev =
             match Hashtbl.find_opt reg.R2r_print.line_attrs line_no with
             | Some l -> l
             | None -> []
           in
           Hashtbl.replace reg.R2r_print.line_attrs line_no
             (prev @ keep));
      pending_attrs := []
    end
  in
  (* Rewrite restricted visibility and [const fn] on one
     line for the parser, registering the exact form.
     [depth] is the brace depth at the line start. *)
  let rewrite_vis_const ~line_no ~depth idx =
    let code_line = lines.(idx) in
    let t = trim code_line in
    (* const fn -> fn, registered *)
    let const_fn_pos =
      let rec find pos =
        if pos + 8 > String.length code_line then None
        else if String.sub code_line pos 8 = "const fn" then
          let before_ok =
            pos = 0
            || (let c = code_line.[pos - 1] in
                c = ' ' || c = '\t' || c = ')')
          in
          let after_ok =
            pos + 8 >= String.length code_line
            || code_line.[pos + 8] = ' '
            || code_line.[pos + 8] = '<'
          in
          if before_ok && after_ok then Some pos else find (pos + 1)
        else find (pos + 1)
      in
      find 0
    in
    (match const_fn_pos with
     | Some pos ->
         blank_cols idx pos (pos + 5);
         Hashtbl.replace reg.R2r_print.fn_const line_no ();
         note "%s:%d: const fn registered for re-emit" filename line_no
     | None -> ());
    (* pub(crate)/pub(super)/pub(in ...) -> pub, registered *)
    let rec scan_vis pos =
      if pos + 4 <= String.length code_line then
        if String.sub code_line pos 4 = "pub(" then begin
          match String.index_from_opt code_line pos ')' with
          | Some j ->
              let vis =
                trim (String.sub orig_lines.(idx) pos (j - pos + 1))
              in
              (* register by item context *)
              let after =
                trim
                  (String.sub code_line (j + 1)
                     (String.length code_line - j - 1))
              in
              let decl_name kw =
                if starts_with after kw then
                  let name, _ = ident_at after (String.length kw) in
                  Some name
                else None
              in
              let registered =
                if
                  starts_with after "fn "
                  || starts_with after "const fn "
                  || starts_with after "async fn "
                  || starts_with after "unsafe fn "
                then begin
                  Hashtbl.replace reg.R2r_print.fn_vis line_no vis;
                  true
                end else
                  match
                    List.fold_left
                      (fun acc kw ->
                         match acc with
                         | Some _ -> acc
                         | None -> decl_name kw)
                      None
                      [ "struct "; "enum "; "trait "; "union ";
                        "const "; "static "; "type " ]
                  with
                  | Some name when name <> "" ->
                      Hashtbl.replace reg.R2r_print.vis_names name vis;
                      true
                  | _ ->
                      if starts_with after "mod " || starts_with after "use "
                      then true (* original line is re-emitted *)
                      else
                        (* field: pub(crate) name: Type *)
                        let fname, fend = ident_at after 0 in
                        let rest =
                          if fend < String.length after then
                            trim
                              (String.sub after fend
                                 (String.length after - fend))
                          else ""
                        in
                        if fname <> "" && starts_with rest ":" then begin
                          (match !current_struct with
                           | Some (sname, _) ->
                               register_field sname fname vis
                           | None ->
                               note "%s:%d: %s field %s outside a tracked struct; visibility registered by name only"
                                 filename line_no vis fname);
                          true
                        end else false
              in
              if not registered then
                note "%s:%d: %s in unregistered context rewritten to pub (visibility widened): %s"
                  filename line_no vis t;
              blank_cols idx (pos + 3) (j + 1);
              scan_vis (j + 1)
          | None -> error line_no "unterminated pub(...) visibility"
        end else scan_vis (pos + 1)
    in
    scan_vis 0;
    let _ = depth in
    ()
  in
  (* ---- macro surface (batch 3) ----

     Macros the SLA parser does not know, or desugars losing
     the message (assert!/panic! with format args), are
     renamed to [__r2r_<name>] placeholder calls; the printer
     restores [<name>!(...)] verbatim for Rattle, which
     implements all of them natively (probed).  Arguments
     parse as ordinary call arguments. *)
  let placeholder_macros =
    [ "write"; "writeln"; "assert"; "assert_eq"; "assert_ne";
      "debug_assert"; "debug_assert_eq"; "debug_assert_ne";
      "panic"; "todo"; "unimplemented"; "unreachable";
      "format_args" ]
  in
  (* macro_rules names defined in this file: calls to them
     expand in the parser and must not be renamed *)
  let local_macros =
    Array.fold_left
      (fun acc line ->
         let t = trim line in
         if starts_with t "macro_rules!" then
           let name, _ = ident_at t 12 in
           if name = "" then acc else name :: acc
         else acc)
      [] lines
  in
  let uses_any_macro =
    Array.exists
      (fun line -> contains_sub line " any!(" || contains_sub line "=any!(" || contains_sub line "(any!(")
      lines
    && not (List.mem "any" local_macros)
  in
  (* env!/option_env! folding: no build.rs in the acceptance
     chain.  CARGO_PKG_* from symplect3d Cargo.toml (0.5.0);
     SYMPLECT3D_GIT_* were build.rs-injected, so option_env!
     reads None (registered downgrade).  Unknown names are
     a loud error. *)
  let env_value name =
    match name with
    | "CARGO_PKG_VERSION" -> Some "0.5.0"
    | "CARGO_PKG_NAME" -> Some "symplect3d"
    | "SYMPLECT3D_GIT_COMMIT" | "SYMPLECT3D_GIT_DIRTY" -> None
    | _ -> raise Not_found
  in
  (* Transform one kept line: placeholder macro renames,
     env!/option_env! folds, include_str!/include_bytes!
     loud rejection.  Scans the blanked code line (strings/
     comments cannot match) and edits [cleaned] at the same
     columns, right to left so columns stay valid. *)
  let transform_macros ~line_no idx =
    let code_line = lines.(idx) in
    let len = String.length code_line in
    let edits = ref [] in
    let rec scan pos =
      if pos < len then begin
        if is_ident_char code_line.[pos]
           && (pos = 0 || not (is_ident_char code_line.[pos - 1]))
        then begin
          let name, stop = ident_at code_line pos in
          if stop < len && code_line.[stop] = '!' then begin
            let after =
              if stop + 1 < len then code_line.[stop + 1] else ' '
            in
            if pos >= 2 && code_line.[pos - 1] = ':' then
              (* path macro std::write!(...): leave for the
                 parser's loud unknown-macro error *)
              scan stop
            else if name = "include_str" || name = "include_bytes" then
              error line_no
                "%s! is not supported: file contents are not inlined by rust2rattle (excluded-feature data must stay excluded)"
                name
            else if name = "env" || name = "option_env" then begin
              (* env!("NAME") in the original line *)
              let orig = orig_lines.(idx) in
              let rec close j depth =
                if j >= String.length orig then None
                else if orig.[j] = '(' then close (j + 1) (depth + 1)
                else if orig.[j] = ')' then
                  if depth = 1 then Some j
                  else close (j + 1) (depth - 1)
                else close (j + 1) depth
              in
              match close (stop + 1) 0 with
              | Some j ->
                  let inner =
                    trim
                      (String.sub orig (stop + 2) (j - stop - 2))
                  in
                  let var =
                    if
                      String.length inner >= 2
                      && inner.[0] = '"'
                      && inner.[String.length inner - 1] = '"'
                    then
                      String.sub inner 1 (String.length inner - 2)
                    else
                      error line_no
                        "%s!(%s): only a string-literal variable name is supported"
                        name inner
                  in
                  let replacement =
                    match
                      (try Some (env_value var)
                       with Not_found -> None)
                    with
                    | None ->
                        error line_no
                          "%s!(%S): unknown environment variable (modelled: CARGO_PKG_VERSION/CARGO_PKG_NAME/SYMPLECT3D_GIT_COMMIT/SYMPLECT3D_GIT_DIRTY)"
                          name var
                    | Some (Some v) ->
                        if name = "env" then
                          Printf.sprintf "%S" v
                        else Printf.sprintf "Some(%S)" v
                    | Some None ->
                        if name = "env" then
                          error line_no
                            "env!(%S): not set in the acceptance build (no build.rs); use option_env! form in source"
                            var
                        else "__r2r_none_str()"
                  in
                  note "%s:%d: %s!(%S) folded to %s (no build.rs in acceptance chain)"
                    filename line_no name var replacement;
                  edits := (pos, j + 1, replacement) :: !edits;
                  scan (j + 1)
              | None ->
                  error line_no "unterminated %s!(...) on one line" name
            end else if
              List.mem name placeholder_macros
              && not (List.mem name local_macros)
            then begin
              if after = '(' then begin
                edits :=
                  (pos, stop + 1, "__r2r_" ^ name) :: !edits;
                scan (stop + 1)
              end else if after = '{' || after = '[' then
                error line_no
                  "%s! with brace/bracket delimiters is not supported (parenthesized form only)"
                  name
              else scan stop
            end else scan stop
          end else scan stop
        end else scan (pos + 1)
      end
    in
    scan 0;
    (* apply right to left *)
    List.iter
      (fun (a, b, text) ->
         let s = cleaned.(idx) in
         cleaned.(idx) <-
           String.sub s 0 a ^ text
           ^ String.sub s b (String.length s - b))
      !edits
  in
  let thread_local_names = ref [] in
  (* ---- trait/generic surface capture (batch 4) ----

     The AST drops generic bounds, where clauses, associated
     type bounds, impl heads and impl-Trait bindings.  The
     pre-scan captures them verbatim from the source header
     text and the printer re-emits them; the cleaned source
     given to the parser has [?Sized] relaxed to [Sized] and
     impl-Trait types replaced by placeholder type names. *)
  let current_trait = ref None in
  let impl_trait_counter = ref 0 in
  (* Balanced [<...>] starting at [pos] in [s] (which points
     at [<]); [->] does not close.  Returns end-exclusive. *)
  let balanced_angle s pos =
    let n = String.length s in
    let rec go j depth =
      if j >= n then None
      else if s.[j] = '-' && j + 1 < n && s.[j + 1] = '>' then
        go (j + 2) depth
      else if s.[j] = '<' then go (j + 1) (depth + 1)
      else if s.[j] = '>' then
        if depth = 1 then Some (j + 1) else go (j + 1) (depth - 1)
      else go (j + 1) depth
    in
    go pos 0
  in
  (* Declaration header starting at line [idx]: original
     lines joined until the body [{] or terminating [;] at
     paren/bracket/angle depth zero.  Returns (header text
     without the terminator, terminator char option). *)
  let decl_header idx =
    let buf = Buffer.create 256 in
    let paren = ref 0 in
    let bracket = ref 0 in
    let angle = ref 0 in
    let term = ref None in
    let j = ref idx in
    while !j < n && !term = None && !j < idx + 12 do
      let line = lines.(!j) in
      let orig = orig_lines.(!j) in
      let len = String.length line in
      let col = ref 0 in
      while !col < len && !term = None do
        let c = line.[!col] in
        (match c with
         | '(' -> incr paren
         | ')' -> decr paren
         | '[' -> incr bracket
         | ']' -> decr bracket
         | '<' -> incr angle
         | '>' ->
             if !col > 0 && line.[!col - 1] = '-' then ()
             else if !angle > 0 then decr angle
         | '{' when !paren = 0 && !bracket = 0 && !angle = 0 ->
             term := Some '{'
         | ';' when !paren = 0 && !bracket = 0 && !angle = 0 ->
             term := Some ';'
         | _ -> ());
        if !term = None then begin
          Buffer.add_char buf orig.[!col];
          incr col
        end
      done;
      if !term = None then begin
        Buffer.add_char buf ' ';
        incr j
      end
    done;
    (Buffer.contents buf, !term)
  in
  (* [where ...] clause of a header, at depth zero. *)
  let where_of_header header =
    let n = String.length header in
    let paren = ref 0 in
    let bracket = ref 0 in
    let angle = ref 0 in
    let found = ref None in
    let j = ref 0 in
    while !j < n && !found = None do
      let c = header.[!j] in
      (match c with
       | '(' -> incr paren
       | ')' -> decr paren
       | '[' -> incr bracket
       | ']' -> decr bracket
       | '<' -> incr angle
       | '>' ->
           if !j > 0 && header.[!j - 1] = '-' then ()
           else if !angle > 0 then decr angle
       | _ -> ());
      if
        !paren = 0 && !bracket = 0 && !angle = 0
        && !j + 6 <= n
        && String.sub header !j 6 = "where "
        && (!j = 0 || header.[!j - 1] = ' ')
      then found := Some !j;
      incr j
    done;
    match !found with
    | Some k -> Some (trim (String.sub header k (n - k)))
    | None -> None
  in
  (* Generic parameter list [<...>] right after position
     [pos] in [header] (skipping spaces), verbatim. *)
  let generics_after header pos =
    let n = String.length header in
    let rec skip j =
      if j < n && header.[j] = ' ' then skip (j + 1) else j
    in
    let j = skip pos in
    if j < n && header.[j] = '<' then
      match balanced_angle header j with
      | Some e -> Some (String.sub header j (e - j))
      | None -> None
    else None
  in
  (* Rattle types are all sized (?Sized is rejected there);
     strip the relaxation from captured bound text. *)
  let strip_sized_bound text =
    let rec replace_all s needle repl =
      let n = String.length s and m = String.length needle in
      let rec find pos =
        if pos + m > n then None
        else if String.sub s pos m = needle then Some pos
        else find (pos + 1)
      in
      match find 0 with
      | None -> s
      | Some k ->
          replace_all
            (String.sub s 0 k ^ repl
             ^ String.sub s (k + m) (n - k - m))
            needle repl
    in
    let t = replace_all text "+ ?Sized" "" in
    let t = replace_all t "?Sized +" "" in
    let t = replace_all t ": ?Sized" "" in
    let t = replace_all t "?Sized" "Sized" in
    trim t
  in
  (* Add a [Drop] bound to every type parameter in a
     captured generic list: Rust parameters drop by
     default, Rattle requires the bound explicitly. *)
  let add_drop_bounds generics =
    if generics = "" then generics
    else
      let inner =
        String.sub generics 1 (String.length generics - 2)
      in
      let params =
        List.map
          (fun p ->
             let p = trim p in
             if
               p = "" || p.[0] = '\''
               || starts_with p "const "
               || contains_sub p "Drop"
             then p
             else
               (* split default [T: Bound = Default] *)
               let base, default =
                 let rec find_eq pos depth =
                   if pos >= String.length p then None
                   else if p.[pos] = '<' then find_eq (pos + 1) (depth + 1)
                   else if p.[pos] = '>' then
                     find_eq (pos + 1) (depth - 1)
                   else if p.[pos] = '=' && depth = 0 then Some pos
                   else find_eq (pos + 1) depth
                 in
                 match find_eq 0 0 with
                 | Some k ->
                     ( trim (String.sub p 0 k),
                       " = "
                       ^ trim
                           (String.sub p (k + 1)
                              (String.length p - k - 1)) )
                 | None -> (p, "")
               in
               if contains_sub base ":" then base ^ " + Drop" ^ default
               else base ^ ": Drop" ^ default)
          (split_top_commas inner)
      in
      "<" ^ String.concat ", " params ^ ">"
  in
  (* [impl Trait] parameter/return types gain a Drop bound
     (Rust values drop by default; Rattle requires it). *)
  let impl_trait_drop text =
    let t = trim text in
    let t =
      if starts_with t "impl " && not (contains_sub t "Drop") then
        t ^ " + Drop"
      else t
    in
    (* [dyn Trait] gains [+ Drop] (Box<dyn Trait> drops in
       Rust by default; Rattle requires the bound) *)
    let rec go s =
      let n = String.length s in
      let rec find pos =
        if pos + 4 > n then None
        else if String.sub s pos 4 = "dyn " then Some pos
        else find (pos + 1)
      in
      match find 0 with
      | None -> s
      | Some pos ->
          let p = ref (pos + 4) in
          let rec path () =
            let _, stop = ident_at s !p in
            p := stop;
            if !p + 2 <= n && String.sub s !p 2 = "::" then begin
              p := !p + 2;
              path ()
            end
          in
          path ();
          if !p < n && s.[!p] = '<' then
            (match balanced_angle s !p with
             | Some e -> p := e
             | None -> ());
          let has_drop = ref false in
          let rec bounds () =
            let q = ref !p in
            while !q < n && s.[!q] = ' ' do
              incr q
            done;
            if !q < n && s.[!q] = '+' then begin
              q := !q + 1;
              while !q < n && s.[!q] = ' ' do
                incr q
              done;
              if !q < n && s.[!q] = '\'' then begin
                let _, stop = ident_at s (!q + 1) in
                p := stop
              end else begin
                p := !q;
                let start = !p in
                path ();
                if String.sub s start (!p - start) = "Drop" then
                  has_drop := true;
                if !p < n && s.[!p] = '<' then
                  match balanced_angle s !p with
                  | Some e -> p := e
                  | None -> ()
              end;
              bounds ()
            end
          in
          bounds ();
          if !has_drop then s
          else
            go
              (String.sub s 0 !p ^ " + Drop"
               ^ String.sub s !p (n - !p))
    in
    go t
  in
  (* Capture one declaration line's generic surface.
     [t] is the trimmed code line, [depth] its brace depth. *)
  let capture_decl ~line_no ~depth idx t =
    let vis, body = strip_vis t in
    let _ = vis in
    let header, term = decl_header idx in
    let register_where () =
      match where_of_header header with
      | Some w ->
          let w = strip_sized_bound w in
          let w =
            if w <> "" && w.[String.length w - 1] = ',' then
              trim (String.sub w 0 (String.length w - 1))
            else w
          in
          Hashtbl.replace reg.R2r_print.decl_where line_no w
      | None -> ()
    in
    let fn_name_pos =
      (* position just after [fn <name>] in the header *)
      let rec find_fn pos =
        if pos + 3 > String.length header then None
        else if String.sub header pos 3 = "fn " then
          let name, stop = ident_at header (pos + 3) in
          if name = "" then None else Some (name, stop)
        else find_fn (pos + 1)
      in
      find_fn 0
    in
    if
      starts_with body "fn " || starts_with body "const fn "
      || starts_with body "async fn " || starts_with body "unsafe fn "
    then begin
      (match fn_name_pos with
       | Some (_, stop) ->
           (match generics_after header stop with
            | Some g ->
                Hashtbl.replace reg.R2r_print.fn_generics line_no (add_drop_bounds (strip_sized_bound g))
            | None ->
                Hashtbl.replace reg.R2r_print.fn_generics line_no "")
       | None -> ());
      register_where ();
      (match term with
       | Some ';' -> Hashtbl.replace reg.R2r_print.fn_proto line_no ()
       | Some '{' -> Hashtbl.replace reg.R2r_print.fn_body line_no ()
       | _ -> ());
      (* mut parameters: [mut name: T] / [mut name] in the
         parameter list.  The parameter [(] is the first one
         after the fn name and its generic list -- a
         [Fn(args) -> ret] bound inside the generics carries
         its own parentheses (batch 6). *)
      (match
         let search_from =
           match fn_name_pos with
           | Some (_, stop) ->
               (match generics_after header stop with
                | Some g ->
                    let rec skip j =
                      if j < String.length header && header.[j] = ' '
                      then skip (j + 1)
                      else j
                    in
                    skip stop + String.length g
                | None -> stop)
           | None -> 0
         in
         String.index_from_opt header search_from '('
       with
       | Some open_paren ->
           let rec close j depth =
             if j >= String.length header then None
             else if header.[j] = '(' then close (j + 1) (depth + 1)
             else if header.[j] = ')' then
               if depth = 1 then Some j else close (j + 1) (depth - 1)
             else close (j + 1) depth
           in
           (match close open_paren 0 with
            | Some close_paren ->
                let params =
                  String.sub header (open_paren + 1)
                    (close_paren - open_paren - 1)
                in
                List.iter
                  (fun p ->
                     let p = trim p in
                     let p =
                       if starts_with p "mut " then begin
                         let name, _ = ident_at p 4 in
                         if name <> "" && name <> "self" then
                           Hashtbl.replace
                             reg.R2r_print.fn_mut_params
                             (line_no, name) ();
                         trim (String.sub p 4 (String.length p - 4))
                       end else p
                     in
                     (* simple [name: Type] parameter: register
                        the verbatim type text *)
                     let name, stop = ident_at p 0 in
                     if name <> "" && name <> "self" then begin
                       let rest =
                         trim
                           (String.sub p stop
                              (String.length p - stop))
                       in
                       if starts_with rest ":" then
                         Hashtbl.replace
                           reg.R2r_print.fn_param_types
                           (line_no, name)
                           (impl_trait_drop
                              (strip_sized_bound
                                 (trim
                                    (String.sub rest 1
                                       (String.length rest - 1)))))
                     end)
                  (split_top_commas params);
                (* verbatim return type: after the parameter
                   list, [-> Ret] up to the where clause *)
                let after_params =
                  String.sub header (close_paren + 1)
                    (String.length header - close_paren - 1)
                in
                let after_params =
                  (* cut at the top-level [where] keyword *)
                  let n = String.length after_params in
                  let rec find_where pos =
                    if pos + 7 > n then None
                    else if
                      String.sub after_params pos 7 = " where "
                      || String.sub after_params pos 6 = "where "
                         && pos = 0
                    then Some pos
                    else find_where (pos + 1)
                  in
                  match find_where 0 with
                  | Some k -> trim (String.sub after_params 0 k)
                  | None -> trim after_params
                in
                if starts_with after_params "->" then
                  Hashtbl.replace reg.R2r_print.fn_ret line_no
                    (impl_trait_drop
                       (strip_sized_bound
                          (trim
                             (String.sub after_params 2
                                (String.length after_params - 2)))))
            | None -> ())
       | None -> ())
    end else if
      starts_with body "struct " || starts_with body "enum "
      || starts_with body "trait " || starts_with body "union "
    then begin
      let kw_len =
        if starts_with body "struct " then 7
        else if starts_with body "enum " then 5
        else if starts_with body "trait " then 6
        else 6
      in
      let name, _ = ident_at body kw_len in
      (* generics in the header: after the type name *)
      let rec find_name pos =
        if pos + String.length name > String.length header then None
        else if String.sub header pos (String.length name) = name
        then Some (pos + String.length name)
        else find_name (pos + 1)
      in
      (match find_name 0 with
       | Some stop ->
           (match generics_after header stop with
            | Some g ->
                Hashtbl.replace reg.R2r_print.type_generics name (add_drop_bounds (strip_sized_bound g))
            | None -> ())
       | None -> ());
      register_where ();
      if starts_with body "trait " then
        current_trait := Some (name, depth);
      if starts_with body "struct " then begin
        if term = Some ';' && not (contains_sub header "(") then
          Hashtbl.replace reg.R2r_print.unit_structs name ();
        (* tuple struct field visibility:
           struct S(pub T, pub(crate) U); *)
        match String.index_opt header '(' with
        | Some open_paren when term = Some ';' ->
            let rec close j depth =
              if j >= String.length header then None
              else if header.[j] = '(' then close (j + 1) (depth + 1)
              else if header.[j] = ')' then
                if depth = 1 then Some j else close (j + 1) (depth - 1)
              else close (j + 1) depth
            in
            (match close open_paren 0 with
             | Some close_paren ->
                 let fields =
                   String.sub header (open_paren + 1)
                     (close_paren - open_paren - 1)
                 in
                 List.iteri
                   (fun fi f ->
                      let fvis, _ = strip_vis (trim f) in
                      match fvis with
                      | Some v ->
                          register_field name (string_of_int fi) v
                      | None -> ())
                   (split_top_commas fields)
             | None -> ())
        | _ -> ()
      end
    end else if (starts_with body "impl " || starts_with body "impl<") then begin
      (* impl[<generics>] [Trait for] Target [where ...] *)
      let after_impl =
        let rec find pos =
          if pos + 4 > String.length header then 0
          else if String.sub header pos 4 = "impl" then pos + 4
          else find (pos + 1)
        in
        find 0
      in
      let generics, rest_start =
        match generics_after header after_impl with
        | Some g ->
            let rec skip j =
              if j < String.length header && header.[j] = ' '
              then skip (j + 1)
              else j
            in
            let j = skip after_impl in
            (Some (add_drop_bounds (strip_sized_bound g)), j + String.length g)
        | None -> (None, after_impl)
      in
      let rest =
        trim
          (String.sub header rest_start
             (String.length header - rest_start))
      in
      (* strip where clause from rest *)
      let rest =
        match where_of_header rest with
        | Some w ->
            let k = String.length rest - String.length w in
            trim (String.sub rest 0 k)
        | None -> rest
      in
      register_where ();
      (* split at top-level [ for ] *)
      let split_for =
        let n = String.length rest in
        let angle = ref 0 in
        let paren = ref 0 in
        let bracket = ref 0 in
        let found = ref None in
        let j = ref 0 in
        while !j + 5 <= n && !found = None do
          let c = rest.[!j] in
          (match c with
           | '(' -> incr paren
           | ')' -> decr paren
           | '[' -> incr bracket
           | ']' -> decr bracket
           | '<' -> incr angle
           | '>' ->
               if !j > 0 && rest.[!j - 1] = '-' then ()
               else if !angle > 0 then decr angle
           | _ -> ());
          if
            !angle = 0 && !paren = 0 && !bracket = 0
            && String.sub rest !j 5 = " for "
          then found := Some !j;
          incr j
        done;
        !found
      in
      let trait_opt, target =
        match split_for with
        | Some k ->
            ( Some (trim (String.sub rest 0 k)),
              trim (String.sub rest (k + 5) (String.length rest - k - 5)) )
        | None -> (None, rest)
      in
      if target <> "" then
        Hashtbl.replace reg.R2r_print.impl_head line_no
          (generics, trait_opt, target)
    end else if starts_with body "type " && depth >= 1 then begin
      (* associated type declaration inside a trait *)
      let name, _ = ident_at body 5 in
      match !current_trait with
      | Some (tname, _) ->
          Hashtbl.replace reg.R2r_print.assoc_types (tname, name)
            (trim orig_lines.(idx))
      | None -> ()
    end;
    if starts_with body "let " then begin
      (* let [mut] name: Type = ... : verbatim type text *)
      let rest = trim (String.sub body 4 (String.length body - 4)) in
      let rest =
        if starts_with rest "mut " then
          trim (String.sub rest 4 (String.length rest - 4))
        else rest
      in
      let name, stop = ident_at rest 0 in
      if name <> "" then begin
        let after =
          trim (String.sub rest stop (String.length rest - stop))
        in
        if starts_with after ":" then begin
          let ty_text =
            trim (String.sub after 1 (String.length after - 1))
          in
          (* cut at top-level [=] *)
          let rec find_eq pos depth =
            if pos >= String.length ty_text then None
            else
              match ty_text.[pos] with
              | '(' | '[' | '<' -> find_eq (pos + 1) (depth + 1)
              | ')' | ']' -> find_eq (pos + 1) (depth - 1)
              | '>' ->
                  if pos > 0 && ty_text.[pos - 1] = '-' then
                    find_eq (pos + 1) depth
                  else find_eq (pos + 1) (depth - 1)
              | '=' when depth = 0 -> Some pos
              | ';' when depth = 0 -> Some pos
              | _ -> find_eq (pos + 1) depth
          in
          match find_eq 0 0 with
          | Some k ->
              Hashtbl.replace reg.R2r_print.let_types
                (line_no, name)
                (impl_trait_drop
                   (strip_sized_bound
                      (trim (String.sub ty_text 0 k))))
          | None -> ()
        end
      end
    end;
    (* trait scope ends at its closing brace *)
    (match !current_trait with
     | Some (_, tdepth) when depth = tdepth + 1 && t = "}" ->
         current_trait := None
     | _ -> ())
  in
  (* [?Sized] -> [Sized] for the parser (verbatim generics
     re-emit [?Sized]); impl-Trait types with bindings or
     Fn shapes -> placeholder type names.  One kept line. *)
  let rewrite_impl_trait ~line_no idx =
    let code_line = lines.(idx) in
    let orig = orig_lines.(idx) in
    (* ?Sized relaxation *)
    let rec relax pos =
      if pos + 6 <= String.length code_line then
        if String.sub code_line pos 6 = "?Sized" then begin
          blank_cols idx pos (pos + 1);
          note "%s:%d: ?Sized relaxed to Sized for the parser (verbatim generics re-emit ?Sized)"
            filename line_no;
          relax (pos + 6)
        end else relax (pos + 1)
    in
    relax 0;
    (* impl Trait in type position: preceded by [:], [->],
       [&], [(] or [,] (parameter/return/field), not a decl *)
    let edits = ref [] in
    let len = String.length code_line in
    let rec scan pos =
      if pos + 5 <= len then begin
        if
          String.sub code_line pos 5 = "impl "
          && (pos = 0
              || (let c = code_line.[pos - 1] in
                  c = ':' || c = '>' || c = '&' || c = '('
                  || c = ',' || c = ' '))
          && not (starts_with (trim code_line) "impl")
        then begin
          (* capture trait path *)
          let start = pos in
          let p = ref (pos + 5) in
          let rec path () =
            let _, stop = ident_at code_line !p in
            p := stop;
            if
              !p + 2 <= len
              && String.sub code_line !p 2 = "::"
            then begin
              p := !p + 2;
              path ()
            end
          in
          path ();
          let trait_name =
            let text = String.sub code_line (pos + 5) (!p - pos - 5) in
            match String.rindex_opt text ':' with
            | Some k ->
                String.sub text (k + 1) (String.length text - k - 1)
            | None -> text
          in
          let is_fn_trait =
            List.mem trait_name [ "Fn"; "FnMut"; "FnOnce" ]
          in
          (* Fn traits: (args) [-> ret]; others: [<args>] *)
          if is_fn_trait then begin
            if !p < len && code_line.[!p] = '(' then begin
              let rec close j depth =
                if j >= len then None
                else if code_line.[j] = '(' then
                  close (j + 1) (depth + 1)
                else if code_line.[j] = ')' then
                  if depth = 1 then Some (j + 1)
                  else close (j + 1) (depth - 1)
                else close (j + 1) depth
              in
              match close !p 0 with
              | Some e ->
                  p := e;
                  (* optional -> ret type until top-level
                     [,] [)] [{] [+] [;] *)
                  let q = ref !p in
                  while !q < len && code_line.[!q] = ' ' do
                    incr q
                  done;
                  if
                    !q + 2 <= len
                    && String.sub code_line !q 2 = "->"
                  then begin
                    q := !q + 2;
                    let depth = ref 0 in
                    let stop = ref false in
                    while !q < len && not !stop do
                      let c = code_line.[!q] in
                      (match c with
                       | '(' | '[' | '<' -> incr depth
                       | ')' | ']' ->
                           if !depth = 0 then stop := true
                           else decr depth
                       | '>' ->
                           if !q > 0 && code_line.[!q - 1] = '-'
                           then ()
                           else if !depth > 0 then decr depth
                       | ',' | '{' | ';' | '+' when !depth = 0 ->
                           stop := true
                       | _ -> ());
                      if not !stop then incr q
                    done;
                    p := !q
                  end
              | None ->
                  error line_no
                    "multi-line impl Fn type is not supported (one line)"
            end
          end else if !p < len && code_line.[!p] = '<' then begin
            match balanced_angle code_line !p with
            | Some e -> p := e
            | None ->
                error line_no
                  "multi-line impl Trait type is not supported (one line)"
          end;
          (* + bounds *)
          let rec bounds () =
            let q = ref !p in
            while !q < len && code_line.[!q] = ' ' do
              incr q
            done;
            if !q < len && code_line.[!q] = '+' then begin
              q := !q + 1;
              while !q < len && code_line.[!q] = ' ' do
                incr q
              done;
              if !q < len && code_line.[!q] = '\'' then begin
                (* lifetime bound *)
                let _, stop = ident_at code_line (!q + 1) in
                p := stop
              end else begin
                p := !q;
                path ();
                if !p < len && code_line.[!p] = '<' then
                  match balanced_angle code_line !p with
                  | Some e -> p := e
                  | None ->
                      error line_no
                        "multi-line impl Trait bound is not supported (one line)"
              end;
              bounds ()
            end
          in
          bounds ();
          (* only placeholder-rewrite when the parser cannot
             take it verbatim: Fn shapes, associated bindings
             [<...=...>] or extra bounds.  Plain [impl Trait]
             parses to __BtDyn_ and prints back as impl. *)
          let text = trim (String.sub orig start (!p - start)) in
          if
            is_fn_trait || contains_sub text "=" || contains_sub text "+"
            || contains_sub text "<"
          then begin
            incr impl_trait_counter;
            let placeholder =
              Printf.sprintf "__R2rImplTrait%d" !impl_trait_counter
            in
            Hashtbl.replace reg.R2r_print.impl_trait_types
              placeholder text;
            note "%s:%d: %s registered as placeholder type %s for verbatim re-emit"
              filename line_no text placeholder;
            edits := (start, !p, placeholder) :: !edits
          end;
          scan !p
        end else scan (pos + 1)
      end
    in
    scan 0;
    List.iter
      (fun (a, b, text) ->
         let s = cleaned.(idx) in
         cleaned.(idx) <-
           String.sub s 0 a ^ text
           ^ String.sub s b (String.length s - b))
      !edits
  in
  (* ---- batch 5: whole-text post-pass on the cleaned
     source ----

     Transforms the line loop cannot do (multi-line patterns)
     or that are token-shaped: numeric [_suffix] literals,
     [select] reserved-word rename, serial rayon method
     mapping, closure ref-tuple / duplicate-[_] parameters,
     tuple/struct pattern [..] rest expansion, and
     [usize]/[isize]/[_] type-position placeholder recovery.
     Scans [blank_noncode cleaned] so strings/comments never
     match; edits apply right-to-left on [cleaned] itself.
     Line count is preserved; columns after an edit on the
     same line may shift (spans stay line-accurate). *)
  (* struct/enum-variant field names + tuple arities declared
     in this file, for pattern [..] expansion *)
  let decl_fields : (string, string list) Hashtbl.t =
    Hashtbl.create 32
  in
  let decl_arity : (string, int) Hashtbl.t = Hashtbl.create 16 in
  let ambiguous_fields : (string, unit) Hashtbl.t =
    Hashtbl.create 8
  in
  let register_fields name fields =
    match Hashtbl.find_opt decl_fields name with
    | Some prev when prev <> fields ->
        Hashtbl.replace ambiguous_fields name ();
        Hashtbl.remove decl_fields name
    | _ ->
        if not (Hashtbl.mem ambiguous_fields name) then
          Hashtbl.replace decl_fields name fields
  in
  let brace_match s pos =
    (* pos at '{'; returns index of matching '}' *)
    let n = String.length s in
    let rec go j depth =
      if j >= n then None
      else if s.[j] = '{' then go (j + 1) (depth + 1)
      else if s.[j] = '}' then
        if depth = 1 then Some j else go (j + 1) (depth - 1)
      else go (j + 1) depth
    in
    go pos 0
  in
  let paren_match s pos =
    let n = String.length s in
    let rec go j depth =
      if j >= n then None
      else if s.[j] = '(' then go (j + 1) (depth + 1)
      else if s.[j] = ')' then
        if depth = 1 then Some j else go (j + 1) (depth - 1)
      else go (j + 1) depth
    in
    go pos 0
  in
  let field_names_of body =
    List.filter_map
      (fun elem ->
         let elem = trim elem in
         if elem = "" then None
         else
           (* field name: last identifier before the first
              top-level [:] (skipping visibility/attributes) *)
           let rec find_colon j depth =
             if j >= String.length elem then None
             else
               match elem.[j] with
               | '(' | '[' | '<' -> find_colon (j + 1) (depth + 1)
               | ')' | ']' -> find_colon (j + 1) (depth - 1)
               | '>' ->
                   if j > 0 && elem.[j - 1] = '-' then
                     find_colon (j + 1) depth
                   else find_colon (j + 1) (depth - 1)
               | ':' when depth = 0
                          && not
                               (j + 1 < String.length elem
                                && elem.[j + 1] = ':') ->
                   Some j
               | _ -> find_colon (j + 1) depth
           in
           match find_colon 0 0 with
           | Some k ->
               let left = String.sub elem 0 k in
               (* last identifier in [left] *)
               let rec last_ident j acc =
                 if j >= String.length left then acc
                 else if is_ident_char left.[j] then
                   let name, stop = ident_at left j in
                   last_ident stop (Some name)
                 else last_ident (j + 1) acc
               in
               last_ident 0 None
           | None -> None)
      (split_top_commas body)
  in
  (* split at top-level commas counting braces too (enum
     variant bodies contain commas) *)
  let split_top_commas_brace s =
    let n = String.length s in
    let rec go i depth start acc =
      if i >= n then
        List.rev (trim (String.sub s start (n - start)) :: acc)
      else
        match s.[i] with
        | '(' | '[' | '<' | '{' -> go (i + 1) (depth + 1) start acc
        | '>' when i > 0 && s.[i - 1] = '-' ->
            go (i + 1) depth start acc
        | ')' | ']' | '>' | '}' -> go (i + 1) (depth - 1) start acc
        | ',' when depth = 0 ->
            go (i + 1) depth (i + 1)
              (trim (String.sub s start (i - start)) :: acc)
        | _ -> go (i + 1) depth start acc
    in
    if trim s = "" then [] else go 0 0 0 []
  in
  let collect_decl_fields () =
    let s = code in
    let n = String.length s in
    let rec scan pos =
      if pos < n then begin
        if
          is_ident_char s.[pos]
          && (pos = 0 || not (is_ident_char s.[pos - 1]))
        then begin
          let word, stop = ident_at s pos in
          if word = "struct" || word = "enum" then begin
            let name, name_stop = ident_at s stop in
            if name <> "" then begin
              (* find body brace / tuple paren / semicolon,
                 skipping generics and where clauses *)
              let rec find j =
                if j >= n then None
                else
                  match s.[j] with
                  | '{' -> Some (`Brace j)
                  | '(' -> Some (`Paren j)
                  | ';' -> Some `Semi
                  | _ -> find (j + 1)
              in
              (match find name_stop with
               | Some (`Brace j) ->
                   (match brace_match s j with
                    | Some k ->
                        let body =
                          String.sub s (j + 1) (k - j - 1)
                        in
                        if word = "struct" then
                          register_fields name
                            (field_names_of body)
                        else
                          List.iter
                            (fun elem ->
                               let elem = trim elem in
                               let vname, vstop = ident_at elem 0 in
                               if vname <> "" then begin
                                 let rest =
                                   trim
                                     (String.sub elem vstop
                                        (String.length elem - vstop))
                                 in
                                 if starts_with rest "{" then begin
                                   let inner =
                                     String.sub rest 1
                                       (String.length rest - 2)
                                   in
                                   register_fields vname
                                     (field_names_of inner);
                                   register_fields
                                     (name ^ "::" ^ vname)
                                     (field_names_of inner)
                                 end else if starts_with rest "("
                                 then begin
                                   let inner =
                                     String.sub rest 1
                                       (String.length rest - 2)
                                   in
                                   let arity =
                                     List.length
                                       (List.filter
                                          (fun e -> trim e <> "")
                                          (split_top_commas inner))
                                   in
                                   Hashtbl.replace decl_arity
                                     vname arity
                                 end
                               end)
                            (split_top_commas_brace body);
                        scan (k + 1)
                    | None -> scan stop)
               | Some (`Paren j) when word = "struct" ->
                   (match paren_match s j with
                    | Some k ->
                        let inner =
                          String.sub s (j + 1) (k - j - 1)
                        in
                        let arity =
                          List.length
                            (List.filter
                               (fun e -> trim e <> "")
                               (split_top_commas inner))
                        in
                        Hashtbl.replace decl_arity name arity;
                        scan (k + 1)
                    | None -> scan stop)
               | _ -> scan stop)
            end else scan stop
          end else scan stop
        end else scan (pos + 1)
      end
    in
    scan 0
  in
  collect_decl_fields ();
  (* tuple-pattern destructure lines (printer [.0] vs [[0]]) *)
  Array.iteri
    (fun idx line ->
       let t = trim line in
       let tuple_pat =
         starts_with t "let (" || starts_with t "let mut ("
         || starts_with t "for (" || contains_sub line "|("
         || contains_sub line "|&("
         || contains_sub line "|&&("
         || contains_sub line "Some(("
         || contains_sub line "Ok(("
         || contains_sub line "Err(("
         || (starts_with t "("
             && (contains_sub line ") =>"
                 || contains_sub line ") if"
                 || contains_sub line ") ="))
       in
       let array_pat =
         starts_with t "let [" || starts_with t "let mut ["
         || starts_with t "for [" || contains_sub line "Some(["
         || (starts_with t "[" && contains_sub line "] =>")
       in
       if tuple_pat && not array_pat then
         Hashtbl.replace reg.R2r_print.tuple_destr_lines
           (idx + 1) ())
    lines;
  let placeholder_usize = ref false in
  let placeholder_isize = ref false in
  let placeholder_infer = ref false in
  let post_pass (cleaned : string) : string =
    let s = blank_noncode cleaned in
    let n = String.length s in
    let edits = ref [] in
    let counts : (string, int * int) Hashtbl.t =
      Hashtbl.create 16
    in
    let line_starts =
      let acc = ref [ 0 ] in
      String.iteri
        (fun i c -> if c = '\n' then acc := (i + 1) :: !acc)
        s;
      Array.of_list (List.rev !acc)
    in
    let line_of pos =
      let rec go lo hi =
        if lo + 1 >= hi then lo + 1
        else
          let mid = (lo + hi) / 2 in
          if line_starts.(mid) <= pos then go mid hi
          else go lo mid
      in
      go 0 (Array.length line_starts)
    in
    let add kind a b replacement =
      edits := (a, b, replacement) :: !edits;
      let line = line_of a in
      match Hashtbl.find_opt counts kind with
      | Some (c, first) ->
          Hashtbl.replace counts kind (c + 1, first)
      | None -> Hashtbl.replace counts kind (1, line)
    in
    let is_digit c = c >= '0' && c <= '9' in
    let suffixes =
      [ "usize"; "isize"; "u128"; "i128"; "f32"; "f64"; "u64";
        "i64"; "u32"; "i32"; "u16"; "i16"; "u8"; "i8" ]
    in
    let suffix_at pos =
      (* suffix word at [pos] with ident boundary after *)
      List.fold_left
        (fun acc suf ->
           match acc with
           | Some _ -> acc
           | None ->
               let m = String.length suf in
               if
                 pos + m <= n
                 && String.sub s pos m = suf
                 && (pos + m >= n
                     || not (is_ident_char s.[pos + m]))
               then Some (suf, pos + m)
               else None)
        None suffixes
    in
    (* 1. numeric [_suffix] literals: [1.0_f32] -> [1.0f32] *)
    let rec scan_num i =
      if i < n then begin
        if
          is_digit s.[i]
          && (i = 0
              || (not (is_ident_char s.[i - 1]))
                 && s.[i - 1] <> '.')
        then begin
          let j = ref i in
          (* digits with underscores only between digits, so
             [28_u32] stops before the [_suffix] *)
          let consume pred =
            while
              !j < n
              && (pred s.[!j]
                  || (s.[!j] = '_' && !j + 1 < n
                      && pred s.[!j + 1]))
            do
              incr j
            done
          in
          if
            s.[i] = '0' && i + 1 < n
            && (s.[i + 1] = 'x' || s.[i + 1] = 'X')
          then begin
            j := i + 2;
            consume (fun c ->
                is_digit c || (c >= 'a' && c <= 'f')
                || (c >= 'A' && c <= 'F'))
          end else if
            s.[i] = '0' && i + 1 < n
            && (s.[i + 1] = 'b' || s.[i + 1] = 'o')
          then begin
            j := i + 2;
            consume is_digit
          end else begin
            consume is_digit;
            if
              !j + 1 < n && s.[!j] = '.' && is_digit s.[!j + 1]
            then begin
              incr j;
              consume is_digit
            end;
            if
              !j < n && (s.[!j] = 'e' || s.[!j] = 'E')
              && !j + 1 < n
              && (is_digit s.[!j + 1]
                  || ((s.[!j + 1] = '-' || s.[!j + 1] = '+')
                      && !j + 2 < n && is_digit s.[!j + 2]))
            then begin
              incr j;
              if s.[!j] = '-' || s.[!j] = '+' then incr j;
              consume is_digit
            end
          end;
          (* underscore directly before a suffix *)
          (if !j < n && s.[!j] = '_' then
             match suffix_at (!j + 1) with
             | Some (suf, e) ->
                 add "numeric _suffix literal" i e
                   (String.sub s i (!j - i) ^ suf)
             | None -> ());
          scan_num (max (!j) (i + 1))
        end else scan_num (i + 1)
      end
    in
    scan_num 0;
    (* 2. [select] reserved word; 3. serial rayon methods *)
    let replace_all kind needle replacement =
      let m = String.length needle in
      let rec go pos =
        if pos + m <= n then
          if String.sub s pos m = needle then begin
            add kind pos (pos + m) replacement;
            go (pos + m)
          end else go (pos + 1)
      in
      go 0
    in
    replace_all "select rename" "::select(" "::__r2r_select(";
    replace_all "select rename" ".select(" ".__r2r_select(";
    replace_all "rayon serial method" ".into_par_iter()"
      ".into_iter()";
    replace_all "rayon serial method" ".par_iter_mut()"
      ".iter_mut()";
    replace_all "rayon serial method" ".par_iter()" ".iter()";
    replace_all "rayon serial method" ".find_map_first("
      ".find_map(";
    List.iter
      (fun m ->
         if contains_sub s ("." ^ m ^ "(") then
           error 1
             "rayon method .%s(...) is not in the serial shim surface (par_iter/par_iter_mut/into_par_iter/find_map_first only)"
             m)
      [ "par_chunks"; "par_chunks_mut"; "par_windows";
        "par_sort"; "par_sort_unstable"; "par_extend";
        "par_bridge"; "par_drain" ];
    (* 4. closure ref-tuple parameter: [|&(a, b)|] -> [|(a, b)|]
       (the parameter type stays the inferred [&(A, B)]; the
       parser destructure then binds the components) *)
    replace_all "closure ref-tuple parameter" "|&(" "|(";
    (* 5. duplicate [_] closure parameters *)
    let unused_counter = ref 0 in
    let rec scan_closure i =
      if i < n then begin
        if
          s.[i] = '|'
          && (i + 1 >= n || s.[i + 1] <> '|')
          && (i = 0 || s.[i - 1] <> '|')
        then begin
          let prev =
            let rec back j =
              if j < 0 then None
              else if s.[j] = ' ' || s.[j] = '\t' then back (j - 1)
              else Some s.[j]
            in
            back (i - 1)
          in
          let prev_ok =
            match prev with
            | Some ('(' | ',' | '=' | '[' | '{' | ';' | ':') ->
                true
            | _ ->
                (* [move |..|] / [return |..|] *)
                i >= 5 && String.sub s (i - 5) 5 = "move "
                || i >= 7 && String.sub s (i - 7) 7 = "return "
          in
          if prev_ok then begin
            match String.index_from_opt s (i + 1) '|' with
            | Some close
              when not (contains_sub (String.sub s i (close - i)) "\n")
                   && not
                        (contains_sub
                           (String.sub s i (close - i)) "$") ->
                let params_text =
                  String.sub s (i + 1) (close - i - 1)
                in
                let params = split_top_commas params_text in
                if List.length params > 1 then begin
                  let seen_underscore = ref false in
                  let offset = ref (i + 1) in
                  List.iter
                    (fun p ->
                       let p_trim = trim p in
                       let lead =
                         String.length p
                         - String.length
                             (let rec strip j =
                                if
                                  j < String.length p
                                  && (p.[j] = ' ' || p.[j] = '\t')
                                then strip (j + 1)
                                else String.sub p j
                                       (String.length p - j)
                              in
                              strip 0)
                       in
                       if p_trim = "_" then begin
                         if !seen_underscore then begin
                           incr unused_counter;
                           add "duplicate _ closure parameter"
                             (!offset + lead)
                             (!offset + lead + 1)
                             (Printf.sprintf "__r2r_unused%d"
                                !unused_counter)
                         end;
                         seen_underscore := true
                       end;
                       offset := !offset + String.length p + 1)
                    params
                end;
                scan_closure (close + 1)
            | _ -> scan_closure (i + 1)
          end else scan_closure (i + 1)
        end else scan_closure (i + 1)
      end
    in
    scan_closure 0;
    (* 6. struct/enum pattern [..] rest expansion, and tuple
       variant/struct pattern rest by known arity *)
    let rec scan_pattern i =
      if i < n then begin
        if
          is_ident_char s.[i]
          && (i = 0 || not (is_ident_char s.[i - 1]))
        then begin
          let name, stop = ident_at s i in
          let after =
            let rec skip j =
              if j < n && (s.[j] = ' ' || s.[j] = '\t') then
                skip (j + 1)
              else j
            in
            skip stop
          in
          (* qualified [Enum::Variant] key disambiguates
             same-named variants of different enums *)
          let fields_key =
            if i >= 2 && String.sub s (i - 2) 2 = "::" then begin
              let rec word_start k =
                if k >= 0 && is_ident_char s.[k] then
                  word_start (k - 1)
                else k + 1
              in
              let ws = word_start (i - 3) in
              if ws < i - 2 then
                let enum_name =
                  String.sub s ws (i - 2 - ws)
                in
                let qualified = enum_name ^ "::" ^ name in
                if Hashtbl.mem decl_fields qualified then
                  qualified
                else name
              else name
            end else name
          in
          if
            after < n && s.[after] = '{'
            && Hashtbl.mem decl_fields fields_key
          then begin
            match brace_match s after with
            | Some close ->
                let body =
                  String.sub s (after + 1) (close - after - 1)
                in
                let elems = split_top_commas body in
                if
                  List.exists (fun e -> trim e = "..") elems
                then begin
                  let fields =
                    Hashtbl.find decl_fields fields_key
                  in
                  let named =
                    List.filter_map
                      (fun e ->
                         let e = trim e in
                         if e = ".." || e = "" then None
                         else
                           let head =
                             match String.index_opt e ':' with
                             | Some k -> String.sub e 0 k
                             | None -> e
                           in
                           let head =
                             match String.index_opt head '@' with
                             | Some k -> String.sub head 0 k
                             | None -> head
                           in
                           let rec last_ident j acc =
                             if j >= String.length head then acc
                             else if is_ident_char head.[j] then
                               let nm, st = ident_at head j in
                               last_ident st (Some nm)
                             else last_ident (j + 1) acc
                           in
                           last_ident 0 None)
                      elems
                  in
                  if
                    List.for_all
                      (fun f -> List.mem f fields) named
                  then begin
                    let remaining =
                      List.filter
                        (fun f -> not (List.mem f named)) fields
                    in
                    (* locate the [..] element span *)
                    let rec find_rest pos =
                      if pos + 2 <= close then
                        if String.sub s pos 2 = ".." then
                          Some pos
                        else find_rest (pos + 1)
                      else None
                    in
                    (match find_rest (after + 1) with
                     | Some rp ->
                         if remaining = [] then begin
                           (* drop [, ..] *)
                           let rec back j =
                             if j > after && s.[j] = ' ' then
                               back (j - 1)
                             else j
                           in
                           let comma = back (rp - 1) in
                           if s.[comma] = ',' then
                             add "struct pattern .. expansion"
                               comma (rp + 2) ""
                           else
                             add "struct pattern .. expansion" rp
                               (rp + 2) ""
                         end else
                           add "struct pattern .. expansion" rp
                             (rp + 2)
                             (String.concat ", "
                                (List.map
                                   (fun f -> f ^ ": _")
                                   remaining))
                     | None -> ())
                  end
                end;
                scan_pattern (after + 1)
            | None -> scan_pattern stop
          end else if
            after < n && s.[after] = '('
            && Hashtbl.mem decl_arity name
          then begin
            match paren_match s after with
            | Some close ->
                let body =
                  String.sub s (after + 1) (close - after - 1)
                in
                let elems =
                  List.filter
                    (fun e -> trim e <> "")
                    (split_top_commas body)
                in
                if
                  List.exists (fun e -> trim e = "..") elems
                then begin
                  let arity = Hashtbl.find decl_arity name in
                  let named_count =
                    List.length
                      (List.filter
                         (fun e -> trim e <> "..") elems)
                  in
                  let fill = arity - named_count in
                  if fill >= 1 then begin
                    let rec find_rest pos =
                      if pos + 2 <= close then
                        if String.sub s pos 2 = ".." then
                          Some pos
                        else find_rest (pos + 1)
                      else None
                    in
                    match find_rest (after + 1) with
                    | Some rp ->
                        add "tuple variant pattern .. expansion"
                          rp (rp + 2)
                          (String.concat ", "
                             (List.init fill (fun _ -> "_")))
                    | None -> ()
                  end
                end;
                scan_pattern (after + 1)
            | None -> scan_pattern stop
          end else scan_pattern stop
        end else scan_pattern (i + 1)
      end
    in
    scan_pattern 0;
    (* 7. remaining tuple-pattern trailing rest: [(a, ..)]
       binds the listed components only, which is exactly
       what [(a, _)] desugars to *)
    replace_all "tuple pattern .. rest" ", ..)" ", _)";
    (* 7b. [Ok::<T, E>(] / [Err::<T, E>(] turbofish ctors:
       placeholder call, printer restores the written text *)
    let rec scan_turbo_ctor i =
      if i < n then begin
        if
          is_ident_char s.[i]
          && (i = 0 || not (is_ident_char s.[i - 1]))
          && (i = 0 || s.[i - 1] <> '.')
        then begin
          let word, stop = ident_at s i in
          if
            (word = "Ok" || word = "Err" || word = "None")
            && stop + 2 < n
            && String.sub s stop 3 = "::<"
          then begin
            match balanced_angle s (stop + 2) with
            | Some e ->
                let after =
                  let rec skip j =
                    if j < n && (s.[j] = ' ' || s.[j] = '\t')
                    then skip (j + 1)
                    else j
                  in
                  skip e
                in
                if after < n && s.[after] = '(' || word = "None" then begin
                  let text = String.sub cleaned i (e - i) in
                  let line = line_of i in
                  let queue =
                    match
                      Hashtbl.find_opt
                        reg.R2r_print.turbo_ctor_lines line
                    with
                    | Some q -> q
                    | None ->
                        let q = ref [] in
                        Hashtbl.replace
                          reg.R2r_print.turbo_ctor_lines line q;
                        q
                  in
                  queue := !queue @ [ text ];
                  add "Ok/Err/None turbofish ctor" i e
                    (if word = "Ok" then "__r2r_ok"
                     else if word = "Err" then "__r2r_err"
                     else "__r2r_turbo_none()");
                  scan_turbo_ctor e
                end else scan_turbo_ctor stop
            | None -> scan_turbo_ctor stop
          end else scan_turbo_ctor stop
        end else scan_turbo_ctor (i + 1)
      end
    in
    scan_turbo_ctor 0;
    (* 8. [usize]/[isize]/[_] type-position placeholders *)
    let rec scan_usize i =
      if i < n then begin
        if
          is_ident_char s.[i]
          && (i = 0 || not (is_ident_char s.[i - 1]))
        then begin
          let word, stop = ident_at s i in
          if word = "usize" || word = "isize" then begin
            let prev_ok =
              i = 0 || (s.[i - 1] <> '.' && s.[i - 1] <> ':')
            in
            let assoc =
              stop + 1 < n && s.[stop] = ':' && s.[stop + 1] = ':'
            in
            let field_name =
              let rec skip j =
                if j < n && (s.[j] = ' ' || s.[j] = '\t') then
                  skip (j + 1)
                else j
              in
              let j = skip stop in
              j < n && s.[j] = ':'
              && not (j + 1 < n && s.[j + 1] = ':')
            in
            let fn_name =
              i >= 3 && String.sub s (i - 3) 3 = "fn "
            in
            if prev_ok && not assoc && not field_name
               && not fn_name
            then begin
              if word = "usize" then placeholder_usize := true
              else placeholder_isize := true;
              add
                (word ^ " type position")
                i stop
                (if word = "usize" then "__R2rUsize"
                 else "__R2rIsize")
            end;
            scan_usize stop
          end else scan_usize stop
        end else scan_usize (i + 1)
      end
    in
    scan_usize 0;
    let infer_patterns = [ ("<_>", 1); ("<_,", 1); (", _>", 2) ] in
    List.iter
      (fun (needle, off) ->
         let m = String.length needle in
         let rec go pos =
           if pos + m <= n then
             if String.sub s pos m = needle then begin
               placeholder_infer := true;
               add "type _ inference position" (pos + off)
                 (pos + off + 1) "__R2rInfer";
               go (pos + m)
             end else go (pos + 1)
         in
         go 0)
      infer_patterns;
    (* 9. tuple literals [(a, b)]: register per line for the
       printer (the AST records them as array literals).
       A parenthesized group with a top-level comma counts
       unless context says pattern/type/call-args: preceded
       by an identifier (call), [:] (annotation), [<]/[>]
       (generic/return type), [let]/[for] (pattern), or
       followed by [=>]/[if]/[|]/[=] (pattern), or every
       element is type-shaped. *)
    let type_shaped elem =
      let e = trim elem in
      if e = "" then true
      else if
        List.mem e
          [ "i8"; "i16"; "i32"; "i64"; "i128"; "isize"; "u8";
            "u16"; "u32"; "u64"; "u128"; "usize"; "f32"; "f64";
            "bool"; "char"; "str"; "()" ]
      then true
      else if e.[0] = '&' || e.[0] = '[' then true
      else
        let name, stop = ident_at e 0 in
        name <> ""
        && name.[0] >= 'A' && name.[0] <= 'Z'
        && (stop >= String.length e
            || (let rest =
                  trim
                    (String.sub e stop (String.length e - stop))
                in
                starts_with rest "<" || starts_with rest "::"))
    in
    let rec scan_tuple_lit i =
      if i < n then begin
        if s.[i] = '(' then begin
          (match paren_match s i with
           | Some close ->
               let body = String.sub s (i + 1) (close - i - 1) in
               let elems =
                 List.filter
                   (fun e -> trim e <> "")
                   (split_top_commas body)
               in
               if List.length elems >= 2 then begin
                 let prev =
                   let rec back j =
                     if j < 0 then None
                     else if s.[j] = ' ' || s.[j] = '\t'
                             || s.[j] = '\n'
                     then back (j - 1)
                     else Some j
                   in
                   back (i - 1)
                 in
                 let prev_ok =
                   match prev with
                   | None -> false
                   | Some j ->
                       if is_ident_char s.[j] then begin
                         let rec word_start k =
                           if k >= 0 && is_ident_char s.[k] then
                             word_start (k - 1)
                           else k + 1
                         in
                         let ws = word_start j in
                         let word =
                           String.sub s ws (j - ws + 1)
                         in
                         List.mem word
                           [ "return"; "match"; "if"; "while" ]
                       end else
                         not
                           (List.mem s.[j] [ ':'; '<'; '>'; '.' ])
                 in
                 let after =
                   let rec skip j =
                     if j < n
                        && (s.[j] = ' ' || s.[j] = '\t'
                            || s.[j] = '\n')
                     then skip (j + 1)
                     else j
                   in
                   skip (close + 1)
                 in
                 let after_ok =
                   if after >= n then true
                   else if
                     after + 1 < n
                     && String.sub s after 2 = "=>"
                   then false
                   else if s.[after] = '|' then false
                   else if
                     s.[after] = '='
                     && not
                          (after + 1 < n && s.[after + 1] = '=')
                   then false
                   else
                     let word, _ = ident_at s after in
                     word <> "if"
                 in
                 if
                   prev_ok && after_ok
                   && not (List.for_all type_shaped elems)
                 then begin
                   let line = line_of i in
                   let count =
                     match
                       Hashtbl.find_opt
                         reg.R2r_print.tuple_lit_lines line
                     with
                     | Some c -> c
                     | None -> 0
                   in
                   Hashtbl.replace reg.R2r_print.tuple_lit_lines
                     line (count + 1)
                 end
               end
           | None -> ());
          scan_tuple_lit (i + 1)
        end else scan_tuple_lit (i + 1)
      end
    in
    scan_tuple_lit 0;
    (* ---- batch 6: generic/assoc calls, let-else, closure
       parameter patterns, compound assignment expressions.
       All edits are small spans/insertions so inner edits in
       the surrounding expression survive; deletions that
       span lines re-emit the newlines they removed. ---- *)
    let skip_ws_from j =
      let rec go k =
        if k < n && (s.[k] = ' ' || s.[k] = '\t' || s.[k] = '\n')
        then go (k + 1)
        else k
      in
      go j
    in
    let prev_non_ws i =
      let rec go k =
        if k < 0 then None
        else if s.[k] = ' ' || s.[k] = '\t' || s.[k] = '\n' then
          go (k - 1)
        else Some k
      in
      go (i - 1)
    in
    let newlines_between a b =
      let count = ref 0 in
      for k = a to b - 1 do
        if s.[k] = '\n' then incr count
      done;
      String.make !count '\n'
    in
    let word_at i =
      if i < n && is_ident_char s.[i] then ident_at s i
      else ("", i)
    in
    let is_word_start i =
      i < n && is_ident_char s.[i]
      && (i = 0 || not (is_ident_char s.[i - 1]))
    in
    (* const names declared in this file ([const X: ..] and
       [const X: usize] generic parameters): a turbofish /
       generic argument naming one is a const argument *)
    let const_names : (string, unit) Hashtbl.t = Hashtbl.create 32 in
    let rec collect_const_names i =
      if i < n then begin
        if is_word_start i then begin
          let word, stop = word_at i in
          if word = "const" then begin
            let j = skip_ws_from stop in
            let name, name_stop = word_at j in
            let k = skip_ws_from name_stop in
            if name <> "" && name <> "fn" && k < n && s.[k] = ':'
               && not (k + 1 < n && s.[k + 1] = ':')
            then Hashtbl.replace const_names name ()
          end;
          collect_const_names stop
        end else collect_const_names (i + 1)
      end
    in
    collect_const_names 0;
    let is_const_arg text =
      let t = trim text in
      t = "true" || t = "false"
      || (t <> ""
          && t.[0] >= '0' && t.[0] <= '9'
          && String.for_all
               (fun c -> is_ident_char c || c = '.') t)
      || Hashtbl.mem const_names t
    in
    let const_placeholder_counter = ref 0 in
    let const_placeholder_of_text : (string, string) Hashtbl.t =
      Hashtbl.create 16
    in
    let const_placeholder text =
      let t = trim text in
      match Hashtbl.find_opt const_placeholder_of_text t with
      | Some name -> name
      | None ->
          incr const_placeholder_counter;
          let name =
            Printf.sprintf "__R2rConst%d" !const_placeholder_counter
          in
          Hashtbl.replace const_placeholder_of_text t name;
          Hashtbl.replace reg.R2r_print.const_turbo name t;
          name
    in
    (* 10. anonymous lifetime [<'_>] / [<'_, T>] / [<T, '_>]
       / [&'_ T]: the parser rejects [Formatter<'_>]; the
       verbatim parameter/return/generic capture re-emits
       the written type, so the cleaned source drops it *)
    let rec scan_anon_lifetime i =
      if i + 1 < n then begin
        if
          s.[i] = '\'' && s.[i + 1] = '_'
          && (i + 2 >= n || not (is_ident_char s.[i + 2]))
        then begin
          let prev = prev_non_ws i in
          let next = skip_ws_from (i + 2) in
          (match prev with
           | Some p when s.[p] = '<' && next < n && s.[next] = '>' ->
               add "anonymous lifetime" p (next + 1) ""
           | Some _ when next < n && s.[next] = ',' ->
               add "anonymous lifetime" i (next + 1) ""
           | Some p when s.[p] = ',' && next < n && s.[next] = '>' ->
               add "anonymous lifetime" p (i + 2) ""
           | Some p when s.[p] = '&' ->
               add "anonymous lifetime" i next
                 (newlines_between i next)
           | _ -> ());
          scan_anon_lifetime (i + 2)
        end else scan_anon_lifetime (i + 1)
      end
    in
    scan_anon_lifetime 0;
    (* 11. [Fn(args) -> ret] bound sugar in generic parameter
       lists ([F: Fn(Vec3) -> SdfSample], [G: Fn(Vec2) -> f32]
       + further bounds): the parser takes trait paths only
       there; verbatim generics/where capture re-emits the
       written bound, so the cleaned source keeps bare [Fn].
       [impl Fn(..)] / [dyn Fn(..)] are type positions and
       stay (placeholder / parser surface). *)
    let rec scan_fn_bound i =
      if i < n then begin
        if is_word_start i then begin
          let word, stop = word_at i in
          if List.mem word [ "Fn"; "FnMut"; "FnOnce" ] then begin
            let bound_pos =
              match prev_non_ws i with
              | Some p ->
                  s.[p] = '+'
                  || (s.[p] = ':'
                      && not (p > 0 && s.[p - 1] = ':'))
              | None -> false
            in
            let open_paren = skip_ws_from stop in
            if bound_pos && open_paren < n && s.[open_paren] = '('
            then begin
              match paren_match s open_paren with
              | Some close ->
                  let after = skip_ws_from (close + 1) in
                  let stop_at =
                    if
                      after + 1 < n
                      && String.sub s after 2 = "->"
                    then begin
                      let rec scan_ret j depth =
                        if j >= n then j
                        else
                          match s.[j] with
                          | '(' | '[' | '<' ->
                              scan_ret (j + 1) (depth + 1)
                          | ')' | ']' ->
                              if depth = 0 then j
                              else scan_ret (j + 1) (depth - 1)
                          | '>' ->
                              if j > 0 && s.[j - 1] = '-' then
                                scan_ret (j + 1) depth
                              else if depth = 0 then j
                              else scan_ret (j + 1) (depth - 1)
                          | ',' | '+' | '{' | ';' when depth = 0 -> j
                          | _ -> scan_ret (j + 1) depth
                      in
                      scan_ret (after + 2) 0
                    end else close + 1
                  in
                  add "Fn bound sugar" open_paren stop_at
                    (newlines_between open_paren stop_at);
                  scan_fn_bound stop_at
              | None -> scan_fn_bound stop
            end else scan_fn_bound stop
          end else scan_fn_bound stop
        end else scan_fn_bound (i + 1)
      end
    in
    scan_fn_bound 0;
    (* 12. [impl<..> Target where .. {]: the parser expects
       [{] after the impl target; capture_decl registered
       the where clause verbatim for the printer *)
    let rec scan_impl_where i =
      if i < n then begin
        if is_word_start i then begin
          let word, stop = word_at i in
          let line_start =
            match prev_non_ws i with
            | None -> true
            | Some p -> s.[p] = '}' || s.[p] = ';' || s.[p] = '{'
          in
          if word = "impl" && line_start then begin
            let rec scan_header j paren bracket angle where_at =
              if j >= n then ()
              else
                match s.[j] with
                | '(' -> scan_header (j + 1) (paren + 1) bracket angle where_at
                | ')' -> scan_header (j + 1) (paren - 1) bracket angle where_at
                | '[' -> scan_header (j + 1) paren (bracket + 1) angle where_at
                | ']' -> scan_header (j + 1) paren (bracket - 1) angle where_at
                | '<' -> scan_header (j + 1) paren bracket (angle + 1) where_at
                | '>' ->
                    if j > 0 && s.[j - 1] = '-' then
                      scan_header (j + 1) paren bracket angle where_at
                    else
                      scan_header (j + 1) paren bracket
                        (max 0 (angle - 1)) where_at
                | '{' when paren = 0 && bracket = 0 && angle = 0 ->
                    (match where_at with
                     | Some w ->
                         add "impl where clause" w j
                           (newlines_between w j ^ " ")
                     | None -> ())
                | ';' when paren = 0 && bracket = 0 && angle = 0 -> ()
                | _ ->
                    let where_at =
                      if
                        where_at = None && paren = 0 && bracket = 0
                        && angle = 0 && is_word_start j
                        && fst (word_at j) = "where"
                      then Some j
                      else where_at
                    in
                    scan_header (j + 1) paren bracket angle where_at
            in
            scan_header stop 0 0 0 None;
            scan_impl_where stop
          end else scan_impl_where stop
        end else scan_impl_where (i + 1)
      end
    in
    scan_impl_where 0;
    (* closure parameter list starting at [i] (a [|]):
       returns the closing [|] index when this is a closure
       in expression position *)
    let closure_close i =
      let prev_ok =
        match prev_non_ws i with
        | Some p ->
            List.mem s.[p] [ '('; ','; '='; '['; '{'; ';'; ':'; '>' ]
            || (let word, _ =
                  let rec word_start k =
                    if k >= 0 && is_ident_char s.[k] then
                      word_start (k - 1)
                    else k + 1
                  in
                  let ws = word_start p in
                  (String.sub s ws (p - ws + 1), p)
                in
                List.mem word [ "move"; "return" ])
        | None -> false
      in
      if not prev_ok then None
      else if i + 1 < n && s.[i + 1] = '|' then Some (i + 1)
      else
        match String.index_from_opt s (i + 1) '|' with
        | Some close
          when not
                 (contains_sub (String.sub s i (close - i)) "\n\n")
               && not (contains_sub (String.sub s i (close - i)) "$")
               && not (contains_sub (String.sub s i (close - i)) ";") ->
            Some close
        | _ -> None
    in
    (* 13. closure return type [|| -> T { .. }]: annotation
       only; Rattle infers it from the body *)
    let rec scan_closure_ret i =
      if i < n then begin
        if s.[i] = '|' && (i = 0 || s.[i - 1] <> '|') then begin
          match closure_close i with
          | Some close ->
              let after = skip_ws_from (close + 1) in
              if after + 1 < n && String.sub s after 2 = "->" then begin
                let rec scan_ty j depth =
                  if j >= n then None
                  else
                    match s.[j] with
                    | '(' | '[' | '<' -> scan_ty (j + 1) (depth + 1)
                    | ')' | ']' ->
                        if depth = 0 then None
                        else scan_ty (j + 1) (depth - 1)
                    | '>' ->
                        if j > 0 && s.[j - 1] = '-' then
                          scan_ty (j + 1) depth
                        else scan_ty (j + 1) (max 0 (depth - 1))
                    | '{' when depth = 0 -> Some j
                    | ';' | ',' when depth = 0 -> None
                    | _ -> scan_ty (j + 1) depth
                in
                (match scan_ty (after + 2) 0 with
                 | Some brace ->
                     let text =
                       trim
                         (String.sub cleaned (close + 1)
                            (brace - close - 1))
                     in
                     let line = line_of i in
                     let queue =
                       match
                         Hashtbl.find_opt
                           reg.R2r_print.closure_ret_lines line
                       with
                       | Some q -> q
                       | None ->
                           let q = ref [] in
                           Hashtbl.replace
                             reg.R2r_print.closure_ret_lines line q;
                           q
                     in
                     queue := !queue @ [ text ];
                     add "closure return type" (close + 1) brace
                       (newlines_between (close + 1) brace ^ " ")
                 | None -> ());
                scan_closure_ret (close + 1)
              end else scan_closure_ret (close + 1)
          | None -> scan_closure_ret (i + 1)
        end else scan_closure_ret (i + 1)
      end
    in
    scan_closure_ret 0;
    (* 14. const turbofish arguments ([walk::<true>],
       [springs::<LANES>], [Fbm2Batch::<4>::default]):
       placeholder type per const argument, printer restores *)
    let split_args_with_offsets inner base =
      let m = String.length inner in
      let rec go j depth start acc =
        if j >= m then
          List.rev ((base + start, base + m) :: acc)
        else
          match inner.[j] with
          | '(' | '[' | '<' | '{' -> go (j + 1) (depth + 1) start acc
          | ')' | ']' | '>' | '}' -> go (j + 1) (depth - 1) start acc
          | ',' when depth = 0 ->
              go (j + 1) depth (j + 1) ((base + start, base + j) :: acc)
          | _ -> go (j + 1) depth start acc
      in
      if trim inner = "" then [] else go 0 0 0 []
    in
    let rec scan_const_turbo i =
      if i + 2 < n then begin
        if
          s.[i] = ':' && s.[i + 1] = ':' && s.[i + 2] = '<'
          && not (i + 3 < n && s.[i + 3] = '<')
        then begin
          match balanced_angle s (i + 2) with
          | Some e ->
              let after = skip_ws_from e in
              let call_pos =
                after < n
                && (s.[after] = '('
                    || (after + 1 < n
                        && String.sub s after 2 = "::"))
              in
              if call_pos then begin
                let inner =
                  String.sub s (i + 3) (e - i - 4)
                in
                List.iter
                  (fun (a, b) ->
                     let text = String.sub cleaned a (b - a) in
                     if is_const_arg text then begin
                       let lead =
                         let rec go k =
                           if k < b && (s.[k] = ' ' || s.[k] = '\t')
                           then go (k + 1)
                           else k
                         in
                         go a
                       in
                       let trail =
                         let rec go k =
                           if k > lead && (s.[k - 1] = ' ' || s.[k - 1] = '\t')
                           then go (k - 1)
                           else k
                         in
                         go b
                       in
                       add "const turbofish argument" lead trail
                         (const_placeholder text)
                     end)
                  (split_args_with_offsets inner (i + 3))
              end;
              scan_const_turbo e
          | None -> scan_const_turbo (i + 2)
        end else scan_const_turbo (i + 1)
      end
    in
    scan_const_turbo 0;
    (* 15. qualified path [<Type>::method] /
       [<[T]>::method] / [<T as Trait>::method]: a slice
       method as a function value becomes a closure, other
       qualifiers drop the angle brackets *)
    let rec scan_qualified i =
      if i < n then begin
        if s.[i] = '<' then begin
          let prev_ok =
            match prev_non_ws i with
            | Some p ->
                (List.mem s.[p] [ '('; ','; '='; '['; ';'; '{' ]
                 || (s.[p] = ':'
                     && not (p > 0 && s.[p - 1] = ':')))
                || (is_ident_char s.[p]
                    && (let rec word_start k =
                          if k >= 0 && is_ident_char s.[k] then
                            word_start (k - 1)
                          else k + 1
                        in
                        let ws = word_start p in
                        List.mem
                          (String.sub s ws (p - ws + 1))
                          [ "return"; "match"; "if"; "while" ]))
            | None -> false
          in
          if prev_ok then begin
            match balanced_angle s i with
            | Some e ->
                let after = skip_ws_from e in
                if
                  after + 1 < n
                  && String.sub s after 2 = "::"
                then begin
                  let mstart = skip_ws_from (after + 2) in
                  let mname, mstop = word_at mstart in
                  if mname <> "" then begin
                    let inner =
                      trim (String.sub cleaned (i + 1) (e - i - 2))
                    in
                    let call_at = skip_ws_from mstop in
                    let is_call =
                      call_at < n && s.[call_at] = '('
                    in
                    if starts_with inner "[" then begin
                      if is_call then begin
                        match paren_match s call_at with
                        | Some close ->
                            let arg =
                              String.sub cleaned (call_at + 1)
                                (close - call_at - 1)
                            in
                            add "qualified slice method call" i
                              (close + 1)
                              (Printf.sprintf "(%s).%s()" (trim arg)
                                 mname)
                        | None -> ()
                      end else
                        add "qualified slice method value" i mstop
                          (Printf.sprintf "|__r2r_q| __r2r_q.%s()"
                             mname)
                    end else if contains_sub inner " as " then begin
                      let ty =
                        trim
                          (String.sub inner 0
                             (let rec find_as j =
                                if j + 4 > String.length inner then j
                                else if
                                  String.sub inner j 4 = " as "
                                then j
                                else find_as (j + 1)
                              in
                              find_as 0))
                      in
                      add "qualified trait path" i (after + 2)
                        (ty ^ "::")
                    end else begin
                      (* [<Vec<i32>>::] -> [Vec::<i32>::] *)
                      let ty =
                        match String.index_opt inner '<' with
                        | Some k ->
                            String.sub inner 0 k ^ "::<"
                            ^ String.sub inner (k + 1)
                                (String.length inner - k - 1)
                        | None -> inner
                      in
                      add "qualified path" i (after + 2) (ty ^ "::")
                    end;
                    scan_qualified mstop
                  end else scan_qualified (i + 1)
                end else scan_qualified (i + 1)
            | None -> scan_qualified (i + 1)
          end else scan_qualified (i + 1)
        end else scan_qualified (i + 1)
      end
    in
    scan_qualified 0;
    (* 16. closure parameter patterns: [|&&s|], [|&&(a, b)|],
       [|&[a, b]|], [|&&p: &&V|] -- strip reference layers
       the parser cannot take.  A [&&name] parameter renames
       to a temp and binds [let name = **temp;] at the body
       head (the printed parameter type stays [&&T], so the
       body must see the dereferenced value). *)
    let closure_ref_counter = ref 0 in
    let rec scan_closure_pat i =
      if i < n then begin
        if s.[i] = '|' && (i = 0 || s.[i - 1] <> '|') then begin
          match closure_close i with
          | Some close when close > i + 1 ->
              let params_text =
                String.sub s (i + 1) (close - i - 1)
              in
              let renames = ref [] in
              List.iter
                (fun (a, b) ->
                   let p = skip_ws_from a in
                   if p < b && s.[p] = '&' then begin
                     let q = skip_ws_from (p + 1) in
                     let q =
                       if
                         q + 3 <= b
                         && String.sub s q 3 = "mut"
                         && (q + 3 >= n
                             || not (is_ident_char s.[q + 3]))
                       then skip_ws_from (q + 3)
                       else q
                     in
                     if q < b && (s.[q] = '[' || s.[q] = '(') then
                       add "closure ref-pattern parameter" p q
                         (newlines_between p q)
                     else if q < b && s.[q] = '&' then begin
                       let r = skip_ws_from (q + 1) in
                       if r < b && (s.[r] = '[' || s.[r] = '(')
                       then
                         add "closure ref-pattern parameter" p r
                           (newlines_between p r)
                       else begin
                         let name, name_stop = word_at r in
                         if name <> "" && name <> "mut" then begin
                           incr closure_ref_counter;
                           let temp =
                             Printf.sprintf "__r2r_ref%d"
                               !closure_ref_counter
                           in
                           add "closure ref-pattern parameter" p
                             name_stop temp;
                           renames := (name, temp) :: !renames
                         end else
                           add "closure ref-pattern parameter" p
                             (p + 1) ""
                       end
                     end
                   end)
                (split_args_with_offsets params_text (i + 1));
              (match !renames with
               | [] -> ()
               | _ ->
                   let lets =
                     String.concat " "
                       (List.map
                          (fun (name, temp) ->
                             Printf.sprintf "let %s = **%s;" name temp)
                          (List.rev !renames))
                   in
                   let body = skip_ws_from (close + 1) in
                   if body < n && s.[body] = '{' then
                     add "closure ref-pattern parameter" (body + 1)
                       (body + 1) (" " ^ lets)
                   else if body < n && s.[body] <> '|' then begin
                     let rec body_end j depth =
                       if j >= n then j
                       else
                         match s.[j] with
                         | '(' | '[' | '{' ->
                             body_end (j + 1) (depth + 1)
                         | ')' | ']' | '}' ->
                             if depth = 0 then j
                             else body_end (j + 1) (depth - 1)
                         | ',' | ';' when depth = 0 -> j
                         | _ -> body_end (j + 1) depth
                     in
                     let e = body_end body 0 in
                     let e =
                       let rec back k =
                         if
                           k > body
                           && (s.[k - 1] = ' ' || s.[k - 1] = '\t'
                               || s.[k - 1] = '\n')
                         then back (k - 1)
                         else k
                       in
                       back e
                     in
                     add "closure ref-pattern parameter" body body
                       ("{ " ^ lets ^ " ");
                     add "closure ref-pattern parameter" e e " }"
                   end);
              scan_closure_pat (close + 1)
          | _ -> scan_closure_pat (i + 1)
        end else scan_closure_pat (i + 1)
      end
    in
    scan_closure_pat 0;
    (* 17. assignment as a closure body / match arm
       expression ([|v| *v *= scale], [|c| c.z = 0.0],
       [Some(false) => f *= f]): assignment is statement-only
       for the parser, so wrap it in a block *)
    let assign_op_at j =
      let ops =
        [ "<<="; ">>="; "+="; "-="; "*="; "/="; "%="; "&=";
          "|="; "^=" ]
      in
      match
        List.find_opt
          (fun op ->
             j + String.length op <= n
             && String.sub s j (String.length op) = op)
          ops
      with
      | Some op -> Some (j + String.length op)
      | None ->
          if
            j < n && s.[j] = '='
            && not (j + 1 < n && (s.[j + 1] = '=' || s.[j + 1] = '>'))
          then Some (j + 1)
          else None
    in
    let try_assign_wrap pos =
      let lhs = skip_ws_from pos in
      let p = ref lhs in
      if !p < n && s.[!p] = '*' then p := skip_ws_from (!p + 1);
      let name, stop = word_at !p in
      if name = "" then ()
      else begin
        p := stop;
        let rec place () =
          let q = skip_ws_from !p in
          if q < n && s.[q] = '.' then begin
            let r = skip_ws_from (q + 1) in
            if r < n && s.[r] >= '0' && s.[r] <= '9' then begin
              p := r + 1;
              place ()
            end else begin
              let fname, fstop = word_at r in
              if fname <> "" then begin
                p := fstop;
                place ()
              end
            end
          end else if q < n && s.[q] = '[' then begin
            let rec bracket_match j depth =
              if j >= n then None
              else if s.[j] = '[' then bracket_match (j + 1) (depth + 1)
              else if s.[j] = ']' then
                if depth = 1 then Some j
                else bracket_match (j + 1) (depth - 1)
              else bracket_match (j + 1) depth
            in
            match bracket_match q 0 with
            | Some close ->
                p := close + 1;
                place ()
            | None -> ()
          end
        in
        place ();
        let op_at = skip_ws_from !p in
        match assign_op_at op_at with
        | None -> ()
        | Some rhs ->
            let rec rhs_end j depth =
              if j >= n then j
              else
                match s.[j] with
                | '(' | '[' | '{' -> rhs_end (j + 1) (depth + 1)
                | ')' | ']' | '}' ->
                    if depth = 0 then j
                    else rhs_end (j + 1) (depth - 1)
                | ',' | ';' when depth = 0 -> j
                | _ -> rhs_end (j + 1) depth
            in
            let e = rhs_end rhs 0 in
            let e =
              let rec back k =
                if k > rhs && (s.[k - 1] = ' ' || s.[k - 1] = '\t')
                then back (k - 1)
                else k
              in
              back e
            in
            add "assignment expression block" lhs lhs "{ ";
            add "assignment expression block" e e "; }"
      end
    in
    let rec scan_assign_expr i =
      if i < n then begin
        if s.[i] = '|' && (i = 0 || s.[i - 1] <> '|') then begin
          (match closure_close i with
           | Some close -> try_assign_wrap (close + 1)
           | None -> ());
          scan_assign_expr (i + 1)
        end else if
          s.[i] = '=' && i + 1 < n && s.[i + 1] = '>'
        then begin
          try_assign_wrap (i + 2);
          scan_assign_expr (i + 2)
        end else scan_assign_expr (i + 1)
      end
    in
    scan_assign_expr 0;
    (* 18. let patterns: refutable let without else
       ([let Ok(()) = expr;] with an infallible error type,
       [let Some(v) = expr;]), let-else with a panicking
       else block, [let &S { .. } = expr;] and or-patterns
       ([let (A(v) | B(v)) = expr;]) *)
    let pattern_binders pat =
      let m = String.length pat in
      let seen = ref [] in
      let rec go j =
        if j < m then begin
          if
            is_ident_char pat.[j]
            && (j = 0 || not (is_ident_char pat.[j - 1]))
            && not (pat.[j] >= '0' && pat.[j] <= '9')
          then begin
            let name, stop = ident_at pat j in
            let prev =
              let rec back k =
                if k < 0 then None
                else if pat.[k] = ' ' || pat.[k] = '\t' then
                  back (k - 1)
                else Some pat.[k]
              in
              back (j - 1)
            in
            let next =
              let rec fwd k =
                if k < m && (pat.[k] = ' ' || pat.[k] = '\t') then
                  fwd (k + 1)
                else k
              in
              fwd stop
            in
            let binder =
              name <> "_" && name <> "mut" && name <> "ref"
              && name <> "box"
              && (name.[0] < 'A' || name.[0] > 'Z')
              && prev <> Some '.'
              && not
                   (next + 1 < m
                    && String.sub pat next 2 = "::")
              && not (next < m && (pat.[next] = '(' || pat.[next] = '{'))
              && not
                   (next < m && pat.[next] = ':'
                    && not
                         (next + 1 < m && pat.[next + 1] = ':'))
            in
            if binder && not (List.mem name !seen) then
              seen := !seen @ [ name ];
            go stop
          end else go (j + 1)
        end
      in
      go 0;
      !seen
    in
    let let_counter = ref 0 in
    let rec scan_let_pat i =
      if i < n then begin
        if is_word_start i && fst (word_at i) = "let" then begin
          let _, let_stop = word_at i in
          let pstart0 = skip_ws_from let_stop in
          let mut_kw, pstart =
            let word, stop = word_at pstart0 in
            if word = "mut" then (true, skip_ws_from stop)
            else (false, pstart0)
          in
          let _ = mut_kw in
          (* [let &S { .. }] / [let &mut S { .. }] *)
          if pstart < n && s.[pstart] = '&' then begin
            let q = skip_ws_from (pstart + 1) in
            let q =
              let word, stop = word_at q in
              if word = "mut" then skip_ws_from stop else q
            in
            let name, name_stop = word_at q in
            let after = skip_ws_from name_stop in
            if
              name <> "" && after < n
              && (s.[after] = '{' || s.[after] = '(')
            then
              add "let ref-pattern" pstart q
                (newlines_between pstart q)
          end;
          (* pattern span up to the top-level [=] *)
          let rec find_eq j paren bracket brace =
            if j >= n then None
            else
              match s.[j] with
              | '(' -> find_eq (j + 1) (paren + 1) bracket brace
              | ')' -> find_eq (j + 1) (paren - 1) bracket brace
              | '[' -> find_eq (j + 1) paren (bracket + 1) brace
              | ']' -> find_eq (j + 1) paren (bracket - 1) brace
              | '{' -> find_eq (j + 1) paren bracket (brace + 1)
              | '}' ->
                  if brace = 0 then None
                  else find_eq (j + 1) paren bracket (brace - 1)
              | ';' when paren = 0 && bracket = 0 && brace = 0 ->
                  None
              | '='
                when paren = 0 && bracket = 0 && brace = 0
                     && not
                          (j + 1 < n
                           && (s.[j + 1] = '=' || s.[j + 1] = '>')) ->
                  Some j
              | _ -> find_eq (j + 1) paren bracket brace
          in
          (match find_eq pstart 0 0 0 with
           | None -> ()
           | Some eq ->
               let pat =
                 trim (String.sub cleaned pstart (eq - pstart))
               in
               (* statement scan: top-level [else] / [;] *)
               let expr_start = skip_ws_from (eq + 1) in
               let expr_word, _ = word_at expr_start in
               let rec scan_stmt j paren bracket brace else_at =
                 if j >= n then (None, else_at)
                 else
                   match s.[j] with
                   | '(' -> scan_stmt (j + 1) (paren + 1) bracket brace else_at
                   | ')' -> scan_stmt (j + 1) (paren - 1) bracket brace else_at
                   | '[' -> scan_stmt (j + 1) paren (bracket + 1) brace else_at
                   | ']' -> scan_stmt (j + 1) paren (bracket - 1) brace else_at
                   | '{' -> scan_stmt (j + 1) paren bracket (brace + 1) else_at
                   | '}' ->
                       if brace = 0 then (None, else_at)
                       else scan_stmt (j + 1) paren bracket (brace - 1) else_at
                   | ';' when paren = 0 && bracket = 0 && brace = 0 ->
                       (Some j, else_at)
                   | _ ->
                       let else_at =
                         if
                           else_at = None && paren = 0 && bracket = 0
                           && brace = 0 && is_word_start j
                           && fst (word_at j) = "else"
                           && expr_word <> "if" && expr_word <> "match"
                         then Some j
                         else else_at
                       in
                       scan_stmt (j + 1) paren bracket brace else_at
               in
               let terminator, else_at = scan_stmt (eq + 1) 0 0 0 None in
               (match terminator with
                | None -> ()
                | Some semi ->
                    let or_pattern =
                      starts_with pat "("
                      && (match paren_match s pstart with
                          | Some close ->
                              trim
                                (String.sub cleaned (close + 1)
                                   (eq - close - 1))
                              = ""
                              && contains_sub
                                   (String.sub s (pstart + 1)
                                      (close - pstart - 1))
                                   "|"
                          | None -> false)
                    in
                    if or_pattern && else_at = None then begin
                      let close =
                        match paren_match s pstart with
                        | Some c -> c
                        | None -> eq
                      in
                      let inner =
                        String.sub cleaned (pstart + 1)
                          (close - pstart - 1)
                      in
                      (* split alternatives at top-level [|] *)
                      let alts =
                        let m = String.length inner in
                        let rec go j depth start acc =
                          if j >= m then
                            List.rev
                              (trim (String.sub inner start (m - start))
                               :: acc)
                          else
                            match inner.[j] with
                            | '(' | '[' | '{' ->
                                go (j + 1) (depth + 1) start acc
                            | ')' | ']' | '}' ->
                                go (j + 1) (depth - 1) start acc
                            | '|' when depth = 0 ->
                                go (j + 1) depth (j + 1)
                                  (trim
                                     (String.sub inner start
                                        (j - start))
                                   :: acc)
                            | _ -> go (j + 1) depth start acc
                        in
                        go 0 0 0 []
                      in
                      let binders =
                        match alts with
                        | first :: _ -> pattern_binders first
                        | [] -> []
                      in
                      let bind_text =
                        match binders with
                        | [] -> "__r2r_le"
                        | [ one ] -> one
                        | many ->
                            "(" ^ String.concat ", " many ^ ")"
                      in
                      let arm_value =
                        match binders with
                        | [] -> "()"
                        | [ one ] -> one
                        | many ->
                            "(" ^ String.concat ", " many ^ ")"
                      in
                      add "let or-pattern" i (eq + 1)
                        (Printf.sprintf "let %s = match" bind_text);
                      add "let or-pattern" semi semi
                        (Printf.sprintf " { %s }"
                           (String.concat ", "
                              (List.map
                                 (fun alt ->
                                    Printf.sprintf "%s => %s" alt
                                      arm_value)
                                 alts)))
                    end else
                      match else_at with
                      | Some else_pos ->
                          let brace = skip_ws_from (else_pos + 4) in
                          if brace < n && s.[brace] = '{' then begin
                            match brace_match s brace with
                            | Some close ->
                                let else_body =
                                  String.sub s (brace + 1)
                                    (close - brace - 1)
                                in
                                let panics =
                                  List.exists
                                    (contains_sub else_body)
                                    [ "panic!"; "unreachable!";
                                      "todo!"; "unimplemented!";
                                      "__r2r_panic";
                                      "__r2r_unreachable";
                                      "__r2r_todo";
                                      "__r2r_unimplemented" ]
                                in
                                let diverges =
                                  List.exists
                                    (fun w ->
                                       contains_sub else_body
                                         (" " ^ w ^ " ")
                                       || contains_sub else_body
                                            (" " ^ w ^ ";")
                                       || contains_sub else_body
                                            (" " ^ w ^ " }"))
                                    [ "return"; "break"; "continue" ]
                                in
                                if panics && not diverges then begin
                                  let binders = pattern_binders pat in
                                  incr let_counter;
                                  let bind_text =
                                    match binders with
                                    | [] ->
                                        Printf.sprintf "__r2r_le%d"
                                          !let_counter
                                    | [ one ] -> one
                                    | many ->
                                        "("
                                        ^ String.concat ", " many
                                        ^ ")"
                                  in
                                  let arm_value =
                                    match binders with
                                    | [] -> "()"
                                    | [ one ] -> one
                                    | many ->
                                        "("
                                        ^ String.concat ", " many
                                        ^ ")"
                                  in
                                  add "let-else panic else" i (eq + 1)
                                    (Printf.sprintf "let %s = match"
                                       bind_text);
                                  add "let-else panic else" else_pos
                                    (brace + 1)
                                    (Printf.sprintf
                                       "{ %s => %s, _ => {"
                                       pat arm_value);
                                  add "let-else panic else" semi semi
                                    " }"
                                end
                            | None -> ()
                          end
                      | None ->
                          (* refutable ctor let without else *)
                          let ctor =
                            List.find_opt
                              (fun c -> starts_with pat (c ^ "("))
                              [ "Ok"; "Err"; "Some" ]
                          in
                          (match ctor with
                           | Some c
                             when String.length pat > 0
                                  && pat.[String.length pat - 1] = ')' ->
                               let inner =
                                 trim
                                   (String.sub pat
                                      (String.length c + 1)
                                      (String.length pat
                                       - String.length c - 2))
                               in
                               let unwrap_name =
                                 if c = "Err" then "unwrap_err"
                                 else "unwrap"
                               in
                               let inner =
                                 (* [let Some(&(a, b)) = ..]: strip
                                    the reference layer off a
                                    tuple/array/struct inner
                                    pattern; a bare [&name] keeps
                                    the loud parser error *)
                                 if
                                   String.length inner > 1
                                   && inner.[0] = '&'
                                 then begin
                                   let rest =
                                     trim
                                       (String.sub inner 1
                                          (String.length inner - 1))
                                   in
                                   let rest =
                                     if starts_with rest "mut " then
                                       trim
                                         (String.sub rest 4
                                            (String.length rest - 4))
                                     else rest
                                   in
                                   if
                                     rest <> ""
                                     && (rest.[0] = '(' || rest.[0] = '['
                                         || (rest.[0] >= 'A'
                                             && rest.[0] <= 'Z'))
                                   then rest
                                   else inner
                                 end else inner
                               in
                               if inner = "()" || inner = "_" then begin
                                 add "let ctor pattern no else" i
                                   (eq + 1) "";
                                 add "let ctor pattern no else" semi
                                   semi ("." ^ unwrap_name ^ "()")
                               end else if
                                 not (contains_sub inner "@")
                                 && not (starts_with inner "&")
                               then begin
                                 add "let ctor pattern no else" i
                                   (eq + 1)
                                   (Printf.sprintf "let %s =" inner);
                                 add "let ctor pattern no else" semi
                                   semi ("." ^ unwrap_name ^ "()")
                               end
                           | _ ->
                               if pat = "None" then begin
                                 add "let ctor pattern no else" i
                                   (eq + 1) "assert!((";
                                 add "let ctor pattern no else" semi
                                   semi ").is_none())"
                               end)));
          scan_let_pat let_stop
        end else scan_let_pat (i + 1)
      end
    in
    scan_let_pat 0;
    (* ---- batch 7: self-reference use, array length const
       expressions, Box<dyn multi-bound>, const generic
       type arguments ---- *)
    (* 19. [symplect3d::] path in type/expression position
       (bin-side self-reference): map the crate name to the
       module path root [crate::] *)
    let rec scan_self_crate i =
      if i < n then begin
        if is_word_start i && fst (word_at i) = "symplect3d" then begin
          let _, stop = word_at i in
          let prev_ok =
            match prev_non_ws i with
            | Some p -> s.[p] <> '.' && s.[p] <> ':'
            | None -> true
          in
          if
            prev_ok && stop + 1 < n
            && String.sub s stop 2 = "::"
          then
            add "self-reference crate path" i stop "crate";
          scan_self_crate stop
        end else scan_self_crate (i + 1)
      end
    in
    scan_self_crate 0;
    (* 20. array length const expressions / cross-module
       consts ([0; 3 * BLOCK], [[u32; N]], [f64; DEGREE + 1],
       [points; OCTAVES]): sentinel literal near the parser
       limit (0..8192), printer restores the expression.
       [vec![x; n]] keeps its expression (the parser desugars
       it to a resize loop). *)
    let array_sentinel = ref 8192 in
    let next_sentinel () =
      let rec go v =
        if contains_sub s ("; " ^ string_of_int v ^ "]")
           || contains_sub s (";" ^ string_of_int v ^ "]")
        then go (v - 1)
        else v
      in
      let v = go !array_sentinel in
      array_sentinel := v - 1;
      v
    in
    let bracket_match_from pos =
      let rec go j depth =
        if j >= n then None
        else if s.[j] = '[' then go (j + 1) (depth + 1)
        else if s.[j] = ']' then
          if depth = 1 then Some j else go (j + 1) (depth - 1)
        else go (j + 1) depth
      in
      go pos 0
    in
    let rec scan_array_len i =
      if i < n then begin
        if s.[i] = '[' then begin
          (match bracket_match_from i with
           | Some close ->
               let vec_macro =
                 match prev_non_ws i with
                 | Some p when s.[p] = '!' ->
                     let rec word_start k =
                       if k >= 0 && is_ident_char s.[k] then
                         word_start (k - 1)
                       else k + 1
                     in
                     (match prev_non_ws p with
                      | Some q ->
                          let ws = word_start q in
                          String.sub s ws (q - ws + 1) = "vec"
                      | None -> false)
                 | _ -> false
               in
               if not vec_macro then begin
                 let rec find_semi j paren bracket brace =
                   if j >= close then None
                   else
                     match s.[j] with
                     | '(' -> find_semi (j + 1) (paren + 1) bracket brace
                     | ')' -> find_semi (j + 1) (paren - 1) bracket brace
                     | '[' -> find_semi (j + 1) paren (bracket + 1) brace
                     | ']' -> find_semi (j + 1) paren (bracket - 1) brace
                     | '{' -> find_semi (j + 1) paren bracket (brace + 1)
                     | '}' -> find_semi (j + 1) paren bracket (brace - 1)
                     | ';' when paren = 0 && bracket = 0 && brace = 0 ->
                         Some j
                     | _ -> find_semi (j + 1) paren bracket brace
                 in
                 match find_semi (i + 1) 0 0 0 with
                 | Some semi ->
                     let len_start = skip_ws_from (semi + 1) in
                     let len_end =
                       let rec back k =
                         if
                           k > len_start
                           && (s.[k - 1] = ' ' || s.[k - 1] = '\t'
                               || s.[k - 1] = '\n')
                         then back (k - 1)
                         else k
                       in
                       back close
                     in
                     let len_text =
                       trim
                         (String.sub cleaned len_start
                            (len_end - len_start))
                     in
                     let plain_literal =
                       len_text <> ""
                       && String.for_all
                            (fun c ->
                               (c >= '0' && c <= '9') || c = '_')
                            len_text
                     in
                     if len_text <> "" && not plain_literal then begin
                       let sentinel = next_sentinel () in
                       Hashtbl.replace reg.R2r_print.array_len_expr
                         sentinel len_text;
                       add "array length const expression" len_start
                         len_end
                         (string_of_int sentinel
                          ^ newlines_between len_start len_end)
                     end
                 | None -> ()
               end
           | None -> ());
          scan_array_len (i + 1)
        end else scan_array_len (i + 1)
      end
    in
    scan_array_len 0;
    (* 21. [Box<dyn A + B>] / [&dyn A + Send] /
       [&(dyn Error + 'static)] / [dyn Fn(..) -> T + Send]:
       the parser takes a single dyn trait; a multi-bound
       (or Fn-shaped / associated-binding) dyn type becomes
       a placeholder type with the verbatim text (+ Drop)
       registered for the printer *)
    let dyn_counter = ref 0 in
    let capture_trait_shape j =
      (* path [<args>] / [(args) [-> ret]] starting at [j];
         returns end position *)
      let rec path p =
        let _, stop = word_at p in
        if stop + 1 < n && String.sub s stop 2 = "::" then
          path (skip_ws_from (stop + 2))
        else stop
      in
      let p = path j in
      let p = skip_ws_from p in
      if p < n && s.[p] = '<' then
        match balanced_angle s p with
        | Some e -> e
        | None -> p
      else if p < n && s.[p] = '(' then
        match paren_match s p with
        | Some close ->
            let after = skip_ws_from (close + 1) in
            if after + 1 < n && String.sub s after 2 = "->" then begin
              let rec scan_ret k depth =
                if k >= n then k
                else
                  match s.[k] with
                  | '(' | '[' | '<' -> scan_ret (k + 1) (depth + 1)
                  | ')' | ']' ->
                      if depth = 0 then k
                      else scan_ret (k + 1) (depth - 1)
                  | '>' ->
                      if k > 0 && s.[k - 1] = '-' then
                        scan_ret (k + 1) depth
                      else if depth = 0 then k
                      else scan_ret (k + 1) (depth - 1)
                  | ',' | '+' | '{' | ';' | '=' | '|' when depth = 0 -> k
                  | _ -> scan_ret (k + 1) depth
              in
              scan_ret (after + 2) 0
            end else close + 1
        | None -> p
      else p
    in
    let rec scan_dyn i =
      if i < n then begin
        if is_word_start i && fst (word_at i) = "dyn" then begin
          let _, dyn_stop = word_at i in
          let trait_start = skip_ws_from dyn_stop in
          let first_end = capture_trait_shape trait_start in
          let rec bounds p count =
            let q = skip_ws_from p in
            if q < n && s.[q] = '+' then begin
              let r = skip_ws_from (q + 1) in
              if r < n && s.[r] = '\'' then begin
                let _, stop = ident_at s (r + 1) in
                bounds stop (count + 1)
              end else if r < n && s.[r] = '?' then
                bounds (capture_trait_shape (r + 1)) (count + 1)
              else bounds (capture_trait_shape r) (count + 1)
            end else (p, count)
          in
          let stop, bound_count = bounds first_end 0 in
          let text = trim (String.sub cleaned i (stop - i)) in
          let needs_placeholder =
            bound_count > 0
            || contains_sub text "("
            || contains_sub text "="
          in
          if needs_placeholder && first_end > trait_start then begin
            incr dyn_counter;
            let placeholder =
              Printf.sprintf "__R2rImplTraitDyn%d" !dyn_counter
            in
            Hashtbl.replace reg.R2r_print.impl_trait_types
              placeholder (impl_trait_drop text);
            add "dyn multi-bound type" i stop placeholder
          end;
          scan_dyn stop
        end else scan_dyn (i + 1)
      end
    in
    scan_dyn 0;
    (* 22. const generic type arguments ([Fbm3Batch<4>],
       [Fbm2Table<3, 65536>], [Slow<N>]): placeholder type
       per const argument in type position, printer
       restores (same registry as const turbofish) *)
    let rec scan_const_type_arg i =
      if i < n then begin
        if is_word_start i then begin
          let word, stop = word_at i in
          if
            word <> "" && word.[0] >= 'A' && word.[0] <= 'Z'
            && stop < n && s.[stop] = '<'
            && not (stop + 1 < n && s.[stop + 1] = '<')
          then begin
            match balanced_angle s stop with
            | Some e ->
                let inner = String.sub s (stop + 1) (e - stop - 2) in
                List.iter
                  (fun (a, b) ->
                     let text = String.sub cleaned a (b - a) in
                     if is_const_arg text then begin
                       let lead = skip_ws_from a in
                       let trail =
                         let rec back k =
                           if
                             k > lead
                             && (s.[k - 1] = ' ' || s.[k - 1] = '\t')
                           then back (k - 1)
                           else k
                         in
                         back b
                       in
                       add "const generic type argument" lead trail
                         (const_placeholder text)
                     end)
                  (split_args_with_offsets inner (stop + 1));
                scan_const_type_arg (stop + 1)
            | None -> scan_const_type_arg stop
          end else scan_const_type_arg stop
        end else scan_const_type_arg (i + 1)
      end
    in
    scan_const_type_arg 0;
    (* apply edits right-to-left; overlapping edits keep the
       outermost span (e.g. an Ok::<_, E> turbofish rewrite
       contains a type-[_] placeholder edit) *)
    let sorted =
      let by_start =
        List.sort
          (fun (a, b, _) (c, d, _) ->
             if a <> c then compare a c else compare d b)
          !edits
      in
      let kept = ref [] in
      let last_end = ref (-1) in
      List.iter
        (fun ((a, b, _) as edit) ->
           if a >= !last_end then begin
             kept := edit :: !kept;
             last_end := b
           end)
        by_start;
      List.sort (fun (a, _, _) (b, _, _) -> compare b a) !kept
    in
    let result = ref cleaned in
    let limit = ref (n + 1) in
    List.iter
      (fun (a, b, replacement) ->
         if b <= !limit then begin
           result :=
             String.sub !result 0 a ^ replacement
             ^ String.sub !result b
                 (String.length !result - b);
           limit := a
         end else
           note
             "%s:%d: overlapping batch-5 rewrite skipped at column %d"
             filename (line_of a) a)
      sorted;
    Hashtbl.iter
      (fun kind (count, first_line) ->
         note "%s:%d: %s x%d (batch 5-7 mapping; first occurrence here)"
           filename first_line kind count)
      counts;
    !result
  in
  let i = ref 0 in
  while !i < n do
    let line_no = !i + 1 in
    let code_line = lines.(!i) in
    let t = trim code_line in
    let depth = depth_at.(!i) in
    if starts_with t "#![" then begin
      (* inner attribute: cfg_attr / lint only *)
      let orig_t = trim orig_lines.(!i) in
      let inner =
        match String.rindex_opt orig_t ']' with
        | Some j -> String.sub orig_t 3 (j - 3)
        | None -> error line_no "unterminated inner attribute"
      in
      (match classify_attr ~line:line_no inner with
       | `Cfg_attr (cond, attr) ->
           let v = eval_cfg ~filename ~line:line_no cond in
           note "%s:%d: #![cfg_attr(%s, %s)] evaluated to %b (inner lint/doc attr %s)"
             filename line_no cond attr v
             (if v then "applies, stripped as lint/doc only"
              else "does not apply");
           cleaned.(!i) <- ""
       | `Strip why ->
           note "%s:%d: inner attribute stripped (%s): %s" filename
             line_no why orig_t;
           cleaned.(!i) <- ""
       | `Reemit a ->
           note "%s:%d: inner attribute stripped (lint/doc only): %s"
             filename line_no a;
           cleaned.(!i) <- ""
       | `Cfg _ | `Derive _ ->
           error line_no "unsupported inner attribute: %s" orig_t);
      incr i
    end else if starts_with t "#[" then begin
      let orig_t = trim orig_lines.(!i) in
      let inner =
        (* up to the matching ] (trailing comment allowed) *)
        let rec find j depth =
          if j >= String.length orig_t then None
          else if orig_t.[j] = '[' then find (j + 1) (depth + 1)
          else if orig_t.[j] = ']' then
            if depth = 1 then Some j else find (j + 1) (depth - 1)
          else find (j + 1) depth
        in
        match find 1 0 with
        | Some j -> String.sub orig_t 2 (j - 2)
        | None ->
            error line_no
              "multi-line attribute is not supported (one attribute per line): %s"
              orig_t
      in
      let rec handle inner =
        match classify_attr ~line:line_no inner with
        | `Cfg expr ->
            let v = eval_cfg ~filename ~line:line_no expr in
            cleaned.(!i) <- "";
            if v then begin
              note "%s:%d: cfg(%s) is true (default features, unix/x86_64, release); item kept"
                filename line_no (trim expr);
              incr i
            end else begin
              (* pending attrs on the stripped item go with it *)
              pending_derive := [];
              pending_attrs := [];
              let next = strip_item (!i + 1) in
              note "%s:%d: cfg(%s) is false (default features, unix/x86_64, release); item stripped (%d lines)"
                filename line_no (trim expr) (next - !i - 1);
              i := next
            end
        | `Cfg_attr (cond, attr) ->
            let v = eval_cfg ~filename ~line:line_no cond in
            if v then begin
              note "%s:%d: cfg_attr(%s, %s) applies" filename line_no
                cond attr;
              handle attr
            end else begin
              note "%s:%d: cfg_attr(%s, %s) does not apply; attribute stripped"
                filename line_no cond attr;
              cleaned.(!i) <- "";
              incr i
            end
        | `Derive names ->
            pending_derive := !pending_derive @ names;
            cleaned.(!i) <- "";
            note "%s:%d: derive(%s) registered for re-emit" filename
              line_no (String.concat ", " names);
            incr i
        | `Reemit text ->
            pending_attrs := !pending_attrs @ [ text ];
            cleaned.(!i) <- "";
            note "%s:%d: attribute registered for re-emit: %s" filename
              line_no text;
            incr i
        | `Strip why ->
            note "%s:%d: attribute stripped (%s): #[%s]" filename
              line_no why (trim inner);
            cleaned.(!i) <- "";
            incr i
      in
      handle inner
    end else if t = "" then begin
      (* blank/comment/doc line: pending attrs survive *)
      incr i
    end else if starts_with t "thread_local!" then begin
      (* thread_local! { static X: T = const { ... }; }:
         Rattle implements it natively; extract verbatim and
         hoist to module level (fn-local statics keep their
         name; a duplicate name in one file is loud). *)
      attach_pending ~line_no t;
      let start_depth = depth in
      let j = ref !i in
      let seen_brace = ref false in
      while
        !j < n
        && not (!seen_brace && depth_at.(!j) <= start_depth)
      do
        if count_char lines.(!j) '{' > 0 then seen_brace := true;
        incr j
      done;
      let text =
        String.concat "\n"
          (List.map
             (fun k -> orig_lines.(k))
             (let rec range a b =
                if a >= b then [] else a :: range (a + 1) b
              in
              range !i !j))
      in
      (* duplicate static name check *)
      let rec check_names pos =
        if pos + 7 <= String.length text then
          if String.sub text pos 7 = "static " then begin
            let name, stop = ident_at text (pos + 7) in
            if List.mem name !thread_local_names then
              error line_no
                "duplicate thread_local static %s in one file (hoisting would collide)"
                name;
            thread_local_names := name :: !thread_local_names;
            check_names stop
          end else check_names (pos + 1)
      in
      check_names 0;
      reg.R2r_print.macro_items :=
        !(reg.R2r_print.macro_items) @ [ trim text ];
      for k = !i to !j - 1 do
        cleaned.(k) <- ""
      done;
      note "%s:%d: thread_local! block extracted verbatim, hoisted to module level (%d lines)"
        filename line_no (!j - !i);
      i := !j
    end else begin
      attach_pending ~line_no t;
      transform_macros ~line_no !i;
      rewrite_vis_const ~line_no ~depth !i;
      capture_decl ~line_no ~depth !i t;
      rewrite_impl_trait ~line_no !i;
      let vis, body = strip_vis t in
      let const_decl_name =
        if
          starts_with body "const "
          && not (starts_with body "const fn ")
        then fst (ident_at body 6)
        else ""
      in
      if depth = 0 && starts_with body "use " then begin
        let used_name, _ = ident_at body 4 in
        if List.mem used_name local_macros then begin
          note "%s:%d: use of file-local macro %s stripped (calls expand in the parser; cross-file uses get the injected definition)"
            filename line_no used_name;
          cleaned.(!i) <- ""
        end else
          map_use ~filename ~line:line_no ~local_mods orig_lines.(!i) reg;
        incr i
      end else if depth = 0 && starts_with body "mod " then begin
        if contains_sub t "{" then begin
          (* inline [mod name { ... }]: extract the block;
             the driver converts the inner source recursively
             and re-wraps it (Rattle supports inline modules
             natively, the SLA parser does not) *)
          let name, _ = ident_at body 4 in
          if name = "" then
            error line_no "inline mod without a name: %s" t;
          let j = ref !i in
          let seen_brace = ref false in
          while
            !j < n
            && not (!seen_brace && depth_at.(!j) <= depth)
          do
            if count_char lines.(!j) '{' > 0 then
              seen_brace := true;
            incr j
          done;
          let seg_lines =
            let rec range a b =
              if a >= b then [] else a :: range (a + 1) b
            in
            range !i !j
          in
          let seg_orig =
            String.concat "\n"
              (List.map (fun k -> orig_lines.(k)) seg_lines)
          in
          let seg_code =
            String.concat "\n"
              (List.map (fun k -> lines.(k)) seg_lines)
          in
          let open_brace =
            match String.index_opt seg_code '{' with
            | Some p -> p
            | None ->
                error line_no "inline mod %s without a body" name
          in
          let close_brace =
            match brace_match seg_code open_brace with
            | Some p -> p
            | None ->
                error line_no "inline mod %s body not closed" name
          in
          let tail =
            trim
              (String.sub seg_code (close_brace + 1)
                 (String.length seg_code - close_brace - 1))
          in
          if tail <> "" then
            error line_no
              "inline mod %s with trailing code after its body is not supported: %s"
              name tail;
          let inner =
            String.sub seg_orig (open_brace + 1)
              (close_brace - open_brace - 1)
          in
          let vis_text =
            match vis with Some v -> v | None -> ""
          in
          reg.R2r_print.inline_mods :=
            !(reg.R2r_print.inline_mods)
            @ [ (vis_text, name, inner, line_no) ];
          for k = !i to !j - 1 do
            cleaned.(k) <- ""
          done;
          note "%s:%d: inline mod %s extracted for recursive conversion (%d lines)"
            filename line_no name (!j - !i);
          i := !j
        end else begin
          reg.R2r_print.mod_decls :=
            !(reg.R2r_print.mod_decls) @ [ trim orig_lines.(!i) ];
          incr i
        end
      end else if
        depth = 0 && const_decl_name <> ""
        && List.mem const_decl_name verbatim_consts
      then begin
        (* const the parser cannot const-evaluate (assoc-call
           / aggregate initializer): capture verbatim,
           placeholder-declare for the parser, printer
           re-emits the written declaration *)
        let brace = ref 0 in
        let paren = ref 0 in
        let bracket = ref 0 in
        let j = ref !i in
        let finished = ref false in
        while !j < n && not !finished do
          let line = lines.(!j) in
          String.iter
            (fun c ->
               match c with
               | '{' -> incr brace
               | '}' -> decr brace
               | '(' -> incr paren
               | ')' -> decr paren
               | '[' -> incr bracket
               | ']' -> decr bracket
               | ';'
                 when !brace = 0 && !paren = 0 && !bracket = 0 ->
                   finished := true
               | _ -> ())
            line;
          if not !finished then incr j
        done;
        if not !finished then
          error line_no "unterminated const %s declaration"
            const_decl_name;
        let text =
          trim
            (String.concat "\n"
               (List.map
                  (fun k -> orig_lines.(k))
                  (let rec range a b =
                     if a > b then [] else a :: range (a + 1) b
                   in
                   range !i !j)))
        in
        Hashtbl.replace reg.R2r_print.const_verbatim
          const_decl_name text;
        cleaned.(!i) <-
          (match vis with Some _ -> "pub " | None -> "")
          ^ "const " ^ const_decl_name ^ ": i64 = 0;";
        for k = !i + 1 to !j do
          cleaned.(k) <- ""
        done;
        note "%s:%d: const %s is not parser const-evaluable; captured verbatim for re-emit"
          filename line_no const_decl_name;
        i := !j + 1
      end else begin
        if
          starts_with body "struct " || starts_with body "enum "
          || starts_with body "const " || starts_with body "type "
          || starts_with body "trait " || starts_with body "static "
        then begin
          let kw =
            if starts_with body "struct " then "struct "
            else if starts_with body "enum " then "enum "
            else if starts_with body "const " then "const "
            else if starts_with body "trait " then "trait "
            else if starts_with body "static " then "static "
            else "type "
          in
          let name, _ = ident_at body (String.length kw) in
          (match vis with
           | Some "pub" ->
               if depth = 0 then
                 Hashtbl.replace reg.R2r_print.pub_names name ()
           | Some v -> Hashtbl.replace reg.R2r_print.vis_names name v
           | None -> ());
          if starts_with body "struct " then begin
            current_struct := Some (name, depth);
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
                  if fname <> "" && starts_with rest ":" then
                    register_field name fname "pub";
                  scan_pub (pos + 4)
                end else scan_pub (pos + 1)
            in
            scan_pub 0;
            (* same-line restricted-vis fields:
               struct S { pub(super) x: i32 } *)
            let rec scan_vis_field pos =
              if pos + 4 <= String.length t then
                if String.sub t pos 4 = "pub(" then begin
                  match String.index_from_opt t pos ')' with
                  | Some j ->
                      let vis = String.sub t pos (j - pos + 1) in
                      let fname, fend = ident_at t (j + 1) in
                      let rest =
                        if fend < String.length t then
                          trim (String.sub t fend (String.length t - fend))
                        else ""
                      in
                      if fname <> "" && starts_with rest ":" then
                        register_field name fname vis;
                      scan_vis_field (j + 1)
                  | None -> ()
                end else scan_vis_field (pos + 1)
            in
            scan_vis_field 0
          end
        end;
        if depth = 0 && starts_with body "impl" then begin
          (* impl [Trait for] Type: register trait heads; the
             AST impl_decl only carries the type name *)
          let ibody = trim (String.sub body 4 (String.length body - 4)) in
          let ibody =
            if starts_with ibody "<" then
              let rec skip d j =
                if j >= String.length ibody then j
                else if ibody.[j] = '<' then skip (d + 1) (j + 1)
                else if ibody.[j] = '>' then
                  if d = 1 then j + 1 else skip (d - 1) (j + 1)
                else skip d (j + 1)
              in
              let k = skip 0 0 in
              trim (String.sub ibody k (String.length ibody - k))
            else ibody
          in
          (match
             let rec find_for j =
               if j + 5 <= String.length ibody
                  && String.sub ibody j 5 = " for "
               then Some j
               else if j < String.length ibody then find_for (j + 1)
               else None
             in
             find_for 0
           with
           | Some j ->
               let trait_path = trim (String.sub ibody 0 j) in
               let type_part =
                 trim
                   (String.sub ibody (j + 5)
                      (String.length ibody - j - 5))
               in
               let type_name, _ = ident_at type_part 0 in
               reg.R2r_print.trait_impls :=
                 !(reg.R2r_print.trait_impls)
                 @ [ (type_name, trait_path) ];
               note "%s:%d: impl %s for %s registered (AST carries type only)"
                 filename line_no trait_path type_name
           | None -> ())
        end;
        (* struct field pub registration *)
        (match !current_struct with
         | Some (sname, sdepth)
           when depth = sdepth + 1 && starts_with t "pub " ->
             let fname, fend = ident_at t 4 in
             let rest =
               if fend < String.length t then
                 trim (String.sub t fend (String.length t - fend))
               else ""
             in
             if fname <> "" && starts_with rest ":" then
               register_field sname fname "pub"
         | _ -> ());
         (match !current_struct with
         | Some (_, sdepth) when depth = sdepth && t = "}" ->
             current_struct := None
         | _ -> ());
        incr i
      end
    end
  done;
  if !pending_derive <> [] || !pending_attrs <> [] then
    error n "attribute(s) at end of file with no following item";
  let cleaned = String.concat "\n" (Array.to_list cleaned) in
  let cleaned = post_pass cleaned in
  let cleaned =
    let placeholders =
      Hashtbl.fold
        (fun name _ acc -> ("struct " ^ name ^ "; ") :: acc)
        reg.R2r_print.impl_trait_types []
    in
    let placeholders =
      Hashtbl.fold
        (fun name _ acc -> ("struct " ^ name ^ "; ") :: acc)
        reg.R2r_print.const_turbo placeholders
    in
    let placeholders =
      (if !placeholder_usize then [ "struct __R2rUsize; " ]
       else [])
      @ (if !placeholder_isize then [ "struct __R2rIsize; " ]
         else [])
      @ (if !placeholder_infer then [ "struct __R2rInfer; " ]
         else [])
      @ placeholders
    in
    String.concat "" placeholders ^ cleaned
  in
  let cleaned =
    if uses_any_macro then begin
      note "%s: any! used but not defined in this file; injected the symplect3d math::any definition (x86_64 form: mask.any()) for parser expansion"
        filename;
      "macro_rules! any { ($mask:expr) => {{ let mask = $mask; mask.any() }}; } "
      ^ cleaned
    end else cleaned
  in
  { cleaned; registry = reg }

(* [const 'X' is not const-evaluable in the slabob subset]
   parse errors name the const; retry with that const
   captured verbatim (batch 5).  Bounded; every other parse
   error is loud immediately. *)
let const_retry_name msg =
  let marker = "const '" in
  let rec find pos =
    if pos + String.length marker > String.length msg then None
    else if String.sub msg pos (String.length marker) = marker
    then
      let start = pos + String.length marker in
      match String.index_from_opt msg start '\'' with
      | Some stop ->
          if
            contains_sub msg "is not const-evaluable"
          then Some (String.sub msg start (stop - start))
          else None
      | None -> None
    else find (pos + 1)
  in
  find 0

let rec convert_depth ~filename ~depth src =
  if depth > 8 then
    raise
      (Convert_error
         (Printf.sprintf
            "%s: inline mod nesting deeper than 8 levels"
            filename));
  let rec attempt verbatim_consts tries =
    let { cleaned; registry } =
      prescan ~filename ~verbatim_consts src
    in
    Sla_error.set_filename filename;
    Sla_error.reset_warnings ();
    Sla_error.set_rattle_compat true;
    match
      (try
         Ok (Sla_parser.parse_source ("@rattle_compat; " ^ cleaned))
       with Sla_error.Error (span, msg) -> Error (span, msg))
    with
    | Error (span, msg) ->
        (match const_retry_name msg with
         | Some name
           when tries < 64
                && not (List.mem name verbatim_consts) ->
             attempt (name :: verbatim_consts) (tries + 1)
         | _ ->
             raise
               (Convert_error
                  (Printf.sprintf "%s:%d:%d: parse: %s" filename
                     span.line span.col msg)))
    | Ok prog ->
        let warnings =
          List.map
            (fun (span, msg) ->
               Printf.sprintf "%s:%d:%d: parser warning: %s"
                 filename span.Sla_error.line span.col msg)
            (Sla_error.warnings ())
        in
        (* inline modules: convert inner source recursively
           and wrap; appended to macro_items so they print
           before the outer declarations *)
        let inner_notes = ref [] in
        List.iter
          (fun (vis, name, inner, line) ->
             let inner_result =
               convert_depth
                 ~filename:(filename ^ "::" ^ name)
                 ~depth:(depth + 1) inner
             in
             inner_notes := !inner_notes @ inner_result.notes;
             let body =
               let lines = split_lines inner_result.output in
               let lines =
                 match lines with
                 | first :: rest
                   when starts_with first "// Generated by" ->
                     rest
                 | _ -> lines
               in
               String.concat "\n"
                 (List.map
                    (fun l -> if l = "" then l else "    " ^ l)
                    lines)
             in
             registry.R2r_print.macro_items :=
               !(registry.R2r_print.macro_items)
               @ [ Printf.sprintf "%s%smod %s {\n%s\n}"
                     vis
                     (if vis = "" then "" else " ")
                     name body ];
             registry.R2r_print.notes :=
               !(registry.R2r_print.notes)
               @ [ Printf.sprintf
                     "%s:%d: inline mod %s converted recursively and re-wrapped"
                     filename line name ])
          !(registry.R2r_print.inline_mods);
        let output =
          try R2r_print.print_program registry prog
          with R2r_print.Unsupported (span, msg) ->
            raise
              (Convert_error
                 (Printf.sprintf "%s:%d:%d: unsupported: %s"
                    filename span.Sla_error.line span.col msg))
        in
        { output;
          notes =
            !(registry.R2r_print.notes) @ !inner_notes
            @ warnings }
  in
  attempt [] 0

let convert ~filename src = convert_depth ~filename ~depth:0 src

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
