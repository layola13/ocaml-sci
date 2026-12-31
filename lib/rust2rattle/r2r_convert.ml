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
         parameter list *)
      (match String.index_opt header '(' with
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
        if contains_sub t "{" then
          error line_no
            "inline `mod name { ... }` not supported yet (use `mod name;` file modules)";
        reg.R2r_print.mod_decls :=
          !(reg.R2r_print.mod_decls) @ [ trim orig_lines.(!i) ];
        incr i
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
  let cleaned =
    let placeholders =
      Hashtbl.fold
        (fun name _ acc -> ("struct " ^ name ^ "; ") :: acc)
        reg.R2r_print.impl_trait_types []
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
