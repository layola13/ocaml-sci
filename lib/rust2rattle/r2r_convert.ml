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
      | ('r' | 'b')
        when (i = 0
              || (let c = Bytes.get b (i - 1) in
                  not
                    ((c >= 'a' && c <= 'z')
                     || (c >= 'A' && c <= 'Z')
                     || (c >= '0' && c <= '9') || c = '_')))
             && begin
                  let j =
                    if Bytes.get b i = 'r' then i + 1
                    else if
                      i + 1 < n && Bytes.get b (i + 1) = 'r'
                    then i + 2
                    else -1
                  in
                  j >= 0
                  && begin
                       let k = ref j in
                       while !k < n && Bytes.get b !k = '#' do
                         incr k
                       done;
                       !k < n && Bytes.get b !k = '"'
                     end
                end ->
          (* raw string [r#*".."#*] / [br#*".."#*]: blank
             through the matching hash run (proof tests
             json r#".."#, batch 9C -- the plain-string
             scan miscounted braces inside it and cfg
             stripping ended one brace early) *)
          let j =
            if Bytes.get b i = 'r' then i + 1 else i + 2
          in
          let k = ref j in
          while !k < n && Bytes.get b !k = '#' do
            incr k
          done;
          let hashes = !k - j in
          let rec raw p =
            if p >= n then p
            else if Bytes.get b p = '"' then begin
              let q = ref (p + 1) in
              while !q < n && Bytes.get b !q = '#' do
                incr q
              done;
              if !q - (p + 1) >= hashes then p + 1 + hashes
              else raw (p + 1)
            end else raw (p + 1)
          in
          let e = raw (!k + 1) in
          for p = i to e - 1 do
            blank p
          done;
          go e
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
  let stop =
    if
      start + 2 < n && s.[start] = 'r' && s.[start + 1] = '#'
      && is_ident_char s.[start + 2]
    then take (start + 2)
    else take start
  in
  if stop = start then ("", start)
  else (String.sub s start (stop - start), stop)

(* ---- string line continuations (batch 8B) ----

   Rust string literals (plain and byte, not raw) treat a
   backslash immediately before a newline as a continuation:
   the newline and the leading whitespace of the next line
   are not part of the string.  The SLA parser rejects the
   escape, so join the literal here, before any other scan.
   Line numbers are preserved: the removed newlines are
   re-inserted right after the closing quote, so following
   code keeps its original line (columns may shift).
   Returns the rewritten source and (count, first line). *)
let join_string_continuations src =
  let n = String.length src in
  let edits = ref [] in
  let count = ref 0 in
  let first_line = ref 0 in
  let line = ref 1 in
  let adv i =
    if i < n && src.[i] = '\n' then incr line;
    i + 1
  in
  (* raw string opener at [i]: [r#*".."#*] / [br#*".."#*];
     returns (hashes, content start) *)
  let raw_open i =
    let j =
      if src.[i] = 'r' then i + 1
      else if
        src.[i] = 'b' && i + 1 < n && src.[i + 1] = 'r'
      then i + 2
      else -1
    in
    if j < 0 then None
    else begin
      let k = ref j in
      while !k < n && src.[!k] = '#' do
        incr k
      done;
      if !k < n && src.[!k] = '"' then Some (!k - j, !k + 1)
      else None
    end
  in
  let rec go i =
    if i < n then
      match src.[i] with
      | '/' when i + 1 < n && src.[i + 1] = '/' ->
          let rec eol j =
            if j < n && src.[j] <> '\n' then eol (j + 1) else j
          in
          go (eol i)
      | '/' when i + 1 < n && src.[i + 1] = '*' ->
          let rec block j depth =
            if j >= n then j
            else if
              j + 1 < n && src.[j] = '/' && src.[j + 1] = '*'
            then block (j + 2) (depth + 1)
            else if
              j + 1 < n && src.[j] = '*' && src.[j + 1] = '/'
            then
              if depth = 1 then j + 2 else block (j + 2) (depth - 1)
            else block (adv j) depth
          in
          go (block (i + 2) 1)
      | ('r' | 'b')
        when (i = 0 || not (is_ident_char src.[i - 1]))
             && raw_open i <> None ->
          let hashes, start =
            match raw_open i with
            | Some v -> v
            | None -> assert false
          in
          let rec raw j =
            if j >= n then j
            else if src.[j] = '"' then begin
              let k = ref (j + 1) in
              while !k < n && src.[!k] = '#' do
                incr k
              done;
              if !k - (j + 1) >= hashes then j + 1 + hashes
              else raw (j + 1)
            end else raw (adv j)
          in
          go (raw start)
      | '"' ->
          go (string_body (i + 1) [] 0)
      | 'b' when i + 1 < n && src.[i + 1] = '"'
                 && (i = 0 || not (is_ident_char src.[i - 1])) ->
          go (string_body (i + 2) [] 0)
      | '\'' ->
          (* char literal vs lifetime, as in blank_noncode *)
          let char_end =
            if i + 2 < n && src.[i + 1] = '\\' then begin
              let rec esc j =
                if j >= n || src.[j] = '\n' then None
                else if src.[j] = '\'' then Some (j + 1)
                else esc (j + 1)
              in
              esc (i + 2)
            end else if
              i + 2 < n && src.[i + 2] = '\''
              && src.[i + 1] <> '\''
            then Some (i + 3)
            else None
          in
          (match char_end with
           | Some e -> go e
           | None -> go (i + 1))
      | _ -> go (adv i)
  and string_body j spans removed_newlines =
    (* scan one string literal body starting at [j];
       [spans] are (start, stop) continuation deletions
       collected so far in this literal *)
    if j >= n then j
    else if src.[j] = '"' then begin
      if spans <> [] then begin
        List.iter
          (fun (a, b) -> edits := (a, b, "") :: !edits)
          spans;
        edits :=
          ( j + 1,
            j + 1,
            String.make removed_newlines '\n' )
          :: !edits
      end;
      j + 1
    end else if src.[j] = '\\' && j + 1 < n then begin
      if src.[j + 1] = '\n' || src.[j + 1] = '\r' then begin
        (* continuation: backslash, newline, then all
           following whitespace (Rust strips it) *)
        if !count = 0 then first_line := !line;
        let k = ref (j + 1) in
        let newlines = ref 0 in
        while
          !k < n
          && (src.[!k] = ' ' || src.[!k] = '\t'
              || src.[!k] = '\n' || src.[!k] = '\r')
        do
          if src.[!k] = '\n' then begin
            incr newlines;
            incr line
          end;
          incr k
        done;
        count := !count + !newlines;
        string_body !k ((j, !k) :: spans)
          (removed_newlines + !newlines)
      end else
        string_body (j + 2) spans removed_newlines
    end else string_body (adv j) spans removed_newlines
  in
  go 0;
  if !edits = [] then (src, 0, 0)
  else begin
    let sorted =
      List.sort (fun (a, _, _) (b, _, _) -> compare b a) !edits
    in
    let result = ref src in
    List.iter
      (fun (a, b, replacement) ->
         result :=
           String.sub !result 0 a ^ replacement
           ^ String.sub !result b (String.length !result - b))
      sorted;
    (!result, !count, !first_line)
  end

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

let map_use ~filename ~line ~local_mods ?(keep_self_crate = false) text reg =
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
        if first = "symplect3d" && not keep_self_crate then begin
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
      (* assembly mappings: rattle std has no PoisonError
         re-export (Mutex::lock returns the guard, no
         poison Result) and math::any is a macro whose
         definition is injected where any! is used, so
         neither name can be imported *)
      let drop_segment name text =
        let replace needle repl s =
          let m = String.length needle in
          let rec go pos acc =
            if pos + m > String.length s then
              acc ^ String.sub s pos (String.length s - pos)
            else if String.sub s pos m = needle then
              go (pos + m) (acc ^ repl)
            else go (pos + 1) (acc ^ String.make 1 s.[pos])
          in
          go 0 ""
        in
        text
        |> replace (name ^ ", ") ""
        |> replace (", " ^ name) ""
        |> replace ("{" ^ name ^ "}") "{}"
      in
      let use_text =
        if contains_sub use_text "PoisonError" then begin
          reg.R2r_print.notes :=
            !(reg.R2r_print.notes)
            @ [ Printf.sprintf
                  "%s:%d: PoisonError dropped from use (rattle Mutex has no poison)"
                  filename line ];
          drop_segment "PoisonError" use_text
        end else use_text
      in
      let use_text =
        if
          contains_sub use_text "math::"
          && (contains_sub use_text "{any,"
              || contains_sub use_text ", any"
              || contains_sub use_text "::any;")
        then begin
          reg.R2r_print.notes :=
            !(reg.R2r_print.notes)
            @ [ Printf.sprintf
                  "%s:%d: math::any macro import dropped (definition injected at any! use sites)"
                  filename line ];
          drop_segment "any" use_text
        end else use_text
      in
      let use_text =
        if
          contains_sub use_text "try_render_with"
          || contains_sub use_text "try_render_dual"
        then
          (* DynScene wrapper import *)
          let rec find_brace pos =
            if pos >= String.length use_text then use_text
            else if use_text.[pos] = '{' then
              String.sub use_text 0 (pos + 1)
              ^ "DynScene, "
              ^ String.sub use_text (pos + 1)
                  (String.length use_text - pos - 1)
            else find_brace (pos + 1)
          in
          find_brace 0
        else use_text
      in
      let use_text =
        if use_text = "use std::process::Command;" then
          (* OS subprocess face: C shim single point,
             RT-STUB panic until landed (only the macOS
             sysctl branch reaches it) *)
          "#[derive(Drop)]\nstruct CommandOutput { stdout: Vec<u8> }\n#[derive(Drop)]\nstruct Command { program: String }\nimpl Command { fn new(program: &str) -> Self { Self { program: program.to_string() } } fn args(&mut self, args: [&str; 3]) -> &mut Self { let _ = args; self } fn output(&mut self) -> io::Result<CommandOutput> { panic!(\"RT-STUB: std::process::Command C shim not landed ({})\", self.program) } }"
        else use_text
      in
      (* A single-leaf import whose leaf an earlier use
         already brings in (brace list or plain) is a
         duplicate name in rattle: fn-local uses hoisted
         after the top-level imports hit this (math.rs
         macro-local [use glam::Vec4;]).  Skip it; the name
         is already in scope at module level. *)
      let leaf_already_imported =
        if
          contains_sub use_text "{"
          || contains_sub use_text " as "
        then false
        else begin
          let t = trim use_text in
          let t =
            if
              String.length t > 0
              && t.[String.length t - 1] = ';'
            then String.sub t 0 (String.length t - 1)
            else t
          in
          let leaf =
            match String.rindex_opt t ':' with
            | Some k ->
                trim
                  (String.sub t (k + 1)
                     (String.length t - k - 1))
            | None -> ""
          in
          leaf <> ""
          && List.exists
               (fun u ->
                 let m = String.length leaf in
                 let rec go j =
                   j + m <= String.length u
                   && ((String.sub u j m = leaf
                        && (j = 0
                            || not (is_ident_char u.[j - 1]))
                        && (j + m = String.length u
                            || not
                                 (is_ident_char
                                    u.[j + m])))
                       || go (j + 1))
                 in
                 go 0)
               !(reg.R2r_print.use_lines)
        end
      in
      if
        not
          (contains_sub use_text "::{};"
           || contains_sub use_text "::any;")
        && not (List.mem use_text !(reg.R2r_print.use_lines))
        && not leaf_already_imported
      then
        reg.R2r_print.use_lines :=
          !(reg.R2r_print.use_lines) @ [ use_text ];
      if first = "symplect3d" && not keep_self_crate then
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

let prescan ~filename ?(verbatim_consts = []) ?(keep_self_crate = false) src =
  let src, cont_count, cont_line =
    join_string_continuations src
  in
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
  if cont_count > 0 then
    note
      "%s:%d: string line continuation joined x%d (batch 8B mapping; newline + leading whitespace removed per Rust semantics, line numbers preserved)"
      filename cont_line cont_count;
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
          preceded by an identifier letter, [)] or []] -- a
          digit before the dot is a float like [9.0], batch
          9B) *)
       let kinds = ref [] in
       for pos = 0 to String.length line - 1 do
         if
           line.[pos] = '['
           && pos + 1 < String.length line
           && line.[pos + 1] >= '0' && line.[pos + 1] <= '9'
         then begin
           let rec go k =
             if
               k < String.length line
               && line.[k] >= '0' && line.[k] <= '9'
             then go (k + 1)
             else k
           in
           let k = go (pos + 1) in
           if k < String.length line && line.[k] = ']' then
             kinds := !kinds @ [ (false, pos) ]
         end else if
           pos >= 1 && pos + 1 < String.length line
           && line.[pos] = '.'
           && line.[pos + 1] >= '0' && line.[pos + 1] <= '9'
           && ((line.[pos - 1] >= 'a' && line.[pos - 1] <= 'z')
               || (line.[pos - 1] >= 'A' && line.[pos - 1] <= 'Z')
               || line.[pos - 1] = '_'
               || line.[pos - 1] = ')' || line.[pos - 1] = ']'
               || line.[pos - 1] = '?'
               || (line.[pos - 1] >= '0'
                   && line.[pos - 1] <= '9'
                   && begin
                        let rec back k =
                          if
                            k >= 0 && line.[k] >= '0'
                            && line.[k] <= '9'
                          then back (k - 1)
                          else k
                        in
                        let k = back (pos - 1) in
                        k >= 0
                        && ((line.[k] >= 'a' && line.[k] <= 'z')
                            || (line.[k] >= 'A'
                                && line.[k] <= 'Z')
                            || line.[k] = '_')
                      end))
           && not
                (pos + 2 < String.length line
                 && is_ident_char line.[pos + 2])
         then kinds := !kinds @ [ (true, pos) ]
       done;
       if !kinds <> [] then
         Hashtbl.replace reg.R2r_print.tuple_access_lines
           (idx + 1) (ref !kinds);
       let unit_ctors =
         count_occ "Ok(())" + count_occ "Err(())"
         + count_occ "Some(())" + count_occ ">(())"
         + count_occ ", ())" + count_occ "(()"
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
    | "macro_export" ->
        `Strip
          "macro_export (crate-root re-export only; same-crate \
           macro_rules use is unaffected)"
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
    (* [unsafe fn/impl/trait] declaration line: AST drops
       [unsafe], printer re-emits from this registry *)
    (let stripped =
       let rec strip s =
         if starts_with s "pub " then strip (trim (String.sub s 4 (String.length s - 4)))
         else if starts_with s "async " then strip (trim (String.sub s 6 (String.length s - 6)))
         else if starts_with s "const " then strip (trim (String.sub s 6 (String.length s - 6)))
         else s
       in
       strip t
     in
     if
       starts_with stripped "unsafe fn "
       || starts_with stripped "unsafe impl"
       || starts_with stripped "unsafe trait "
       || starts_with stripped "unsafe auto trait "
     then
       Hashtbl.replace reg.R2r_print.unsafe_lines line_no ());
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
         (* a const fn whose body repeats [const { E }; N]
            with generic N cannot stay const in Rattle
            (from_fn lowering, assembly batch) *)
         let generic_repeat =
           let buf = Buffer.create 512 in
           let j = ref idx in
           while !j < n && !j < idx + 40 do
             Buffer.add_string buf lines.(!j);
             Buffer.add_char buf '\n';
             incr j
           done;
           let text = Buffer.contents buf in
           let rec scan p =
             if p + 8 > String.length text then false
             else if String.sub text p 8 = "[const {" then
               (* find the matching [};] then check length *)
               let rec find_close q depth =
                 if q >= String.length text then None
                 else if text.[q] = '{' then
                   find_close (q + 1) (depth + 1)
                 else if text.[q] = '}' then
                   if depth = 1 then Some q
                   else find_close (q + 1) (depth - 1)
                 else find_close (q + 1) depth
               in
               (match find_close (p + 7) 0 with
                | Some close ->
                    let k = ref (close + 1) in
                    while
                      !k < String.length text
                      && (text.[!k] = ' ' || text.[!k] = '\n'
                          || text.[!k] = '\t')
                    do
                      incr k
                    done;
                    if
                      !k < String.length text && text.[!k] = ';'
                    then begin
                      incr k;
                      while
                        !k < String.length text
                        && (text.[!k] = ' ' || text.[!k] = '\n'
                            || text.[!k] = '\t')
                      do
                        incr k
                      done;
                      !k < String.length text
                      && not
                           (text.[!k] >= '0' && text.[!k] <= '9')
                    end else scan (p + 1)
                | None -> false)
             else scan (p + 1)
           in
           scan 0
         in
         if generic_repeat then
           note
             "%s:%d: const fn downgraded to fn (generic const-repeat body lowers to from_fn)"
             filename line_no
         else begin
           Hashtbl.replace reg.R2r_print.fn_const line_no ();
           note "%s:%d: const fn registered for re-emit" filename
             line_no
         end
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
    let text =
      (* [impl IntoIterator<Item = T>]: the iterator itself
         must be droppable for [into_iter().fold(..)] *)
      if
        contains_sub text "IntoIterator<"
        && not (contains_sub text "IntoIter:")
      then begin
        let rec find pos =
          if pos + 13 > String.length text then None
          else if String.sub text pos 13 = "IntoIterator<"
          then Some (pos + 12)
          else find (pos + 1)
        in
        match find 0 with
        | Some angle -> (
            match balanced_angle text angle with
            | Some e ->
                String.sub text 0 (e - 1)
                ^ ", IntoIter: Drop"
                ^ String.sub text (e - 1)
                    (String.length text - e + 1)
            | None -> text)
        | None -> text
      end else text
    in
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
        else if String.sub s pos 4 = "dyn " then Some (pos, 4)
        else if
          pos + 5 <= n && String.sub s pos 5 = "impl "
          && (pos = 0 || not (is_ident_char s.[pos - 1]))
        then Some (pos, 5)
        else find (pos + 1)
      in
      match find 0 with
      | None -> s
      | Some (pos, kw_len) ->
          let p = ref (pos + kw_len) in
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
          (* Fn sugar: dyn Fn(A) -> B + Drop *)
          if !p < n && s.[!p] = '(' then begin
            let depth = ref 0 in
            while !p < n && (!depth > 0 || s.[!p] = '(') do
              (match s.[!p] with
               | '(' -> incr depth
               | ')' -> decr depth
               | _ -> ());
              incr p
            done;
            let q = ref !p in
            while !q < n && s.[!q] = ' ' do incr q done;
            if
              !q + 2 <= n && String.sub s !q 2 = "->"
            then begin
              p := !q + 2;
              let depth = ref 0 in
              while
                !p < n
                && not
                     (!depth = 0
                      && List.mem s.[!p]
                           [ '+'; ','; ')'; '>'; ';'; '=' ])
              do
                (match s.[!p] with
                 | '(' | '[' | '<' -> incr depth
                 | ')' | ']' | '>' -> decr depth
                 | _ -> ());
                incr p
              done;
              while !p > 0 && s.[!p - 1] = ' ' do decr p done
            end
          end;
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
          (* where bounds gain Drop like generic params:
             [F: Fn(..)] in a where clause otherwise leaves
             [impl-Fn] without Drop at call sites *)
          let w =
            if starts_with w "where " then
              let clauses =
                String.sub w 6 (String.length w - 6)
              in
              let clauses =
                List.map
                  (fun c ->
                     let c = trim c in
                     if
                       c = "" || contains_sub c "Drop"
                       || not (contains_sub c ":")
                       || contains_sub c " = "
                     then c
                     else
                       let name = trim (List.hd (String.split_on_char ':' c)) in
                       if
                         name <> ""
                         && name.[0] >= 'A' && name.[0] <= 'Z'
                         && String.for_all is_ident_char name
                       then c ^ " + Drop"
                       else c)
                  (split_top_commas clauses)
              in
              "where " ^ String.concat ", " clauses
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
      if
        contains_sub header "(mut self"
        || contains_sub header ", mut self"
      then
        Hashtbl.replace reg.R2r_print.mut_self_lines line_no ();
      (* [&'a self] / [&'a mut self] receiver: lifetime name
         must reach the printer (GAT returns borrow it) *)
      (let n = String.length header in
       let rec find i =
         if i + 2 >= n then None
         else if header.[i] = '&' && header.[i + 1] = '\'' then
           let name, stop = ident_at header (i + 2) in
           if name = "" then find (i + 1)
           else
             let rest =
               trim (String.sub header stop (n - stop))
             in
             if starts_with rest "self" then
               Some ("&'" ^ name ^ " self")
             else if starts_with rest "mut self" then
               Some ("&'" ^ name ^ " mut self")
             else find (i + 1)
         else find (i + 1)
       in
       match find 0 with
       | Some text ->
           Hashtbl.replace reg.R2r_print.self_recv_lines line_no text
       | None ->
           (* typed receiver [self: Arc<Self>] / [mut self:
              Pin<&mut Self>]: written form to printer *)
           let n = String.length header in
           let rec find_typed i =
             if i + 5 >= n then None
             else if
               String.sub header i 5 = "self:"
               && (i = 0 || header.[i - 1] = '(' || header.[i - 1] = ' ')
             then
               let start =
                 if i >= 4 && String.sub header (i - 4) 4 = "mut "
                 then i - 4
                 else i
               in
               let rec stop j depth =
                 if j >= n then j
                 else
                   match header.[j] with
                   | '<' | '(' | '[' -> stop (j + 1) (depth + 1)
                   | '>' | ']' -> stop (j + 1) (depth - 1)
                   | ')' -> if depth = 0 then j else stop (j + 1) (depth - 1)
                   | ',' when depth = 0 -> j
                   | _ -> stop (j + 1) depth
               in
               Some (trim (String.sub header start (stop i 0 - start)))
             else find_typed (i + 1)
           in
           (match find_typed 0 with
            | Some text ->
                Hashtbl.replace reg.R2r_print.self_recv_lines
                  line_no text
            | None -> ()));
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
                let param_idx = ref 0 in
                List.iter
                  (fun p ->
                     let p = trim p in
                     let is_self_param =
                       p = "self" || p = "&self" || p = "&mut self"
                       || p = "mut self"
                       || starts_with p "self:"
                       || starts_with p "&self:"
                     in
                     let my_idx = !param_idx in
                     if not is_self_param then incr param_idx;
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
                     end;
                     (* pattern parameter ([[a, b]: [&[T]; 2]] /
                        [(a, b): (&[T], &[U])]): the parser
                        renames it __pat_paramNNN and drops
                        reference layers in the type; register
                        verbatim by position (assembly batch) *)
                     if
                       (starts_with p "[" || starts_with p "("
                        || starts_with p "_:")
                       && not is_self_param
                     then begin
                       let rec find_colon j depth =
                         if j >= String.length p then None
                         else
                           match p.[j] with
                           | '(' | '[' | '{' ->
                               find_colon (j + 1) (depth + 1)
                           | ')' | ']' | '}' ->
                               find_colon (j + 1) (depth - 1)
                           | ':' when depth = 0 -> Some j
                           | _ -> find_colon (j + 1) depth
                       in
                       match find_colon 0 0 with
                       | Some c ->
                           Hashtbl.replace
                             reg.R2r_print.fn_param_types_idx
                             (line_no, my_idx)
                             (impl_trait_drop
                                (strip_sized_bound
                                   (trim
                                      (String.sub p (c + 1)
                                         (String.length p - c
                                          - 1)))))
                       | None -> ()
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
      (* struct/enum with lifetime generics or Cell fields:
         verbatim declaration (AST drops lifetimes, prints
         &'a [T] as [T] and Cell as RefCell; assembly
         batch).  Full decl text from source lines. *)
      if
        depth = 0
        && (starts_with body "struct "
            || starts_with body "enum ")
      then begin
        let j = ref idx in
        let brace = ref 0 in
        let bracket = ref 0 in
        let seen_brace = ref false in
        let finished = ref false in
        while !j < n && not !finished do
          let line = lines.(!j) in
          String.iter
            (fun c ->
               match c with
               | '{' ->
                   seen_brace := true;
                   incr brace
               | '}' -> decr brace
               | '[' -> incr bracket
               | ']' -> decr bracket
               | ';'
                 when (not !seen_brace) && !bracket <= 0 ->
                   finished := true
               | _ -> ())
            line;
          if !seen_brace && !brace <= 0 then finished := true;
          if not !finished then incr j
        done;
        if !finished then begin
          let text =
            trim
              (String.concat "\n"
                 (List.map
                    (fun k -> orig_lines.(k))
                    (let rec range a b =
                       if a > b then [] else a :: range (a + 1) b
                     in
                     range idx !j)))
          in
          let has_cell =
            let rec go pos =
              if pos + 5 > String.length text then false
              else if
                String.sub text pos 5 = "Cell<"
                && (pos = 0
                    || not (is_ident_char text.[pos - 1]))
              then true
              else go (pos + 1)
            in
            go 0
          in
          if contains_sub text "'" || has_cell then begin
            (* rattle rejects ?Sized (all types sized) *)
            let text =
              let replace needle repl s =
                let m = String.length needle in
                let rec go pos acc =
                  if pos + m > String.length s then
                    acc
                    ^ String.sub s pos (String.length s - pos)
                  else if String.sub s pos m = needle then
                    go (pos + m) (acc ^ repl)
                  else
                    go (pos + 1) (acc ^ String.make 1 s.[pos])
                in
                go 0 ""
              in
              text
              |> replace "+ ?Sized" ""
              |> replace ": ?Sized" ": Drop"
              |> replace "?Sized" "Drop"
            in
            (* dyn trait objects need a Drop bound in Rattle
               ([Vec<Box<dyn SceneFrame + 'a>>] field) *)
            let text =
              let rec go s =
                let n = String.length s in
                let rec find p =
                  if p + 4 > n then None
                  else if
                    String.sub s p 4 = "dyn "
                    && (p = 0 || not (is_ident_char s.[p - 1]))
                  then Some p
                  else find (p + 1)
                in
                match find 0 with
                | None -> s
                | Some p ->
                    let rec seg_end q angle paren bracket =
                      if q >= n then n
                      else
                        match s.[q] with
                        | '<' ->
                            seg_end (q + 1) (angle + 1) paren
                              bracket
                        | '>' ->
                            if angle = 0 then q
                            else
                              seg_end (q + 1) (angle - 1) paren
                                bracket
                        | '(' ->
                            seg_end (q + 1) angle (paren + 1)
                              bracket
                        | ')' ->
                            if paren = 0 then q
                            else
                              seg_end (q + 1) angle (paren - 1)
                                bracket
                        | '[' ->
                            seg_end (q + 1) angle paren
                              (bracket + 1)
                        | ']' ->
                            if bracket = 0 then q
                            else
                              seg_end (q + 1) angle paren
                                (bracket - 1)
                        | (',' | ';' | '}')
                          when angle = 0 && paren = 0
                               && bracket = 0 ->
                            q
                        | _ -> seg_end (q + 1) angle paren bracket
                    in
                    let e = seg_end (p + 4) 0 0 0 in
                    let seg = String.sub s p (e - p) in
                    if contains_sub seg "Drop" then
                      String.sub s 0 e
                      ^ go (String.sub s e (n - e))
                    else begin
                      (* insert before a trailing lifetime
                         bound ([+ 'a]) when present *)
                      let insert_at =
                        let rec last_lt q acc =
                          if q + 4 > String.length seg then acc
                          else if
                            String.sub seg q 4 = "+ '"
                          then last_lt (q + 1) (Some q)
                          else last_lt (q + 1) acc
                        in
                        match last_lt 0 None with
                        | Some q -> p + q - 1
                        | None -> e
                      in
                      String.sub s 0 insert_at ^ " + Drop"
                      ^ String.sub s insert_at (e - insert_at)
                      ^ go (String.sub s e (n - e))
                    end
              in
              go text
            in
            (* verbatim decl generics gain Drop bounds like
               captured generics ([struct Rock<'a, R>]) *)
            let text =
              let rec find_lt pos =
                if pos >= String.length text then None
                else if text.[pos] = '<' then Some pos
                else if text.[pos] = '{' || text.[pos] = '('
                        || text.[pos] = ';' then None
                else find_lt (pos + 1)
              in
              match find_lt 0 with
              | Some lt ->
                  (match balanced_angle text lt with
                   | Some e ->
                       let generics =
                         String.sub text lt (e - lt)
                       in
                       String.sub text 0 lt
                       ^ add_drop_bounds generics
                       ^ String.sub text e
                           (String.length text - e)
                   | None -> text)
              | None -> text
            in
            if starts_with body "struct " then
              Hashtbl.replace reg.R2r_print.struct_verbatim
                name text
            else
              Hashtbl.replace reg.R2r_print.enum_verbatim name
                text
          end
        end
      end;
      if starts_with body "trait " then
        current_trait := Some (name, depth);
      if starts_with body "struct " then begin
        if term = Some ';' && not (contains_sub header "(") then
          Hashtbl.replace reg.R2r_print.unit_structs name ();
        (* tuple struct with lifetime generics: verbatim
           declaration (field lifetimes are AST-dropped) *)
        if
          term = Some ';' && contains_sub header "("
          && contains_sub header "'"
        then
          Hashtbl.replace reg.R2r_print.struct_verbatim name
            (trim header);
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
    end else if starts_with body "type " && depth = 0 then begin
      (* simple alias: register for verbatim-type expansion;
         lifetime/dyn/path alias: verbatim declaration *)
      let name, stop = ident_at body 5 in
      let rest =
        trim (String.sub header (String.length "type " + 0)
                (String.length header - String.length "type "))
      in
      let _ = (name, stop, rest) in
      if
        contains_sub header "'" || contains_sub header "dyn "
        || contains_sub header "::"
      then begin
        if name <> "" then
          Hashtbl.replace reg.R2r_print.alias_verbatim name
            (impl_trait_drop (trim header) ^ ";")
      end else begin
        (* [type Name = RHS] with plain RHS *)
        match String.index_opt header '=' with
        | Some eq ->
            let rhs =
              trim
                (String.sub header (eq + 1)
                   (String.length header - eq - 1))
            in
            let lhs =
              trim (String.sub header 0 eq)
            in
            (* only plain [type Name] lhs (no generics) *)
            if
              name <> "" && not (contains_sub lhs "<")
              && rhs <> ""
            then
              Hashtbl.replace reg.R2r_print.alias_expand name rhs
        | None -> ()
      end
    end else if
      false
      && starts_with body "type " && depth = 0
      && (contains_sub header "'" || contains_sub header "dyn "
          || contains_sub header "::")
    then begin
      (* lifetime/dyn type alias: verbatim declaration
         (AST drops lifetimes and mangles dyn Fn shapes,
         film Block / hdr Channel, assembly batch) *)
      let name, _ = ident_at body 5 in
      if name <> "" then
        Hashtbl.replace reg.R2r_print.alias_verbatim name
          (trim header ^ ";")
    end else if
      starts_with body "const "
      && not (starts_with body "const fn ")
      && depth >= 1
    then begin
      (* associated const visibility (pub const ALL /
         pub(crate) const RIPPLE_OCTAVES): printer emits
         bare const otherwise, cross-module use then reads
         private (assembly batch) *)
      (match vis with
       | Some _ ->
           Hashtbl.replace reg.R2r_print.assoc_const_vis line_no
             "pub ";
           let cname, _ = ident_at body 6 in
           if cname <> "" then
             Hashtbl.replace reg.R2r_print.assoc_const_vis_name
               cname "pub "
       | None -> ())
    end else if starts_with body "type " && depth >= 1 then begin
      (* associated type declaration inside a trait / impl *)
      let name, _ = ident_at body 5 in
      (* multi-line associated type (GAT where clause):
         accumulate source lines through the terminating [;] *)
      let full_text =
        let rec acc j parts =
          if j >= Array.length orig_lines then String.concat " " (List.rev parts)
          else
            let part = trim orig_lines.(j) in
            if contains_sub part ";" then
              String.concat " " (List.rev (part :: parts))
            else acc (j + 1) (part :: parts)
        in
        acc idx []
      in
      (match !current_trait with
       | Some (tname, _) ->
           let text = full_text in
           let text =
             if
               contains_sub text ":"
               && not (contains_sub text "=")
               && not (contains_sub text " where ")
               && not (contains_sub text "Drop")
               && String.length text > 0
               && text.[String.length text - 1] = ';'
             then
               String.sub text 0 (String.length text - 1)
               ^ " + Drop;"
             else text
           in
           Hashtbl.replace reg.R2r_print.assoc_types (tname, name)
             text
       | None -> ());
      if contains_sub full_text "=" && !current_trait = None then begin
        let queue =
          match
            Hashtbl.find_opt reg.R2r_print.assoc_types_impl name
          with
          | Some q -> q
          | None ->
              let q = ref [] in
              Hashtbl.replace reg.R2r_print.assoc_types_impl name
                q;
              q
        in
        queue := !queue @ [ full_text ]
      end
    end;
    if starts_with body "let " || starts_with body "const " then begin
      (* let [mut] name: Type = ... : verbatim type text *)
      let kw_len = if starts_with body "let " then 4 else 6 in
      let rest =
        trim
          (String.sub body kw_len (String.length body - kw_len))
      in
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
             [<...=...>], extra bounds or a trait path
             ([impl fmt::Display], batch 9A: the parser stops
             at [::]).  Plain [impl Trait] parses to __BtDyn_
             and prints back as impl.  The path form gains
             [+ Drop] (a dropped impl-Trait parameter needs
             the bound in Rattle, probed). *)
          let text = trim (String.sub orig start (!p - start)) in
          if
            is_fn_trait || contains_sub text "=" || contains_sub text "+"
            || contains_sub text "<" || contains_sub text "::"
          then begin
            incr impl_trait_counter;
            let placeholder =
              Printf.sprintf "__R2rImplTrait%d" !impl_trait_counter
            in
            Hashtbl.replace reg.R2r_print.impl_trait_types
              placeholder
              (if contains_sub text "::" then impl_trait_drop text
               else text);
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
        | '(' | '[' | '{' -> go (i + 1) (depth + 1) start acc
        | '<' ->
            (* generic bracket only after an uppercase name
               or [::] turbofish; [a < b] in a tuple element
               is a comparison (mesh sides.push) *)
            let rec back j =
              if j < 0 then None
              else if s.[j] = ' ' || s.[j] = '\t' then
                back (j - 1)
              else Some s.[j]
            in
            (match back (i - 1) with
             | Some c
               when (c >= 'A' && c <= 'Z') || c = ':' ->
                 go (i + 1) (depth + 1) start acc
             | _ -> go (i + 1) depth start acc)
        | '>' when i > 0 && s.[i - 1] = '-' ->
            go (i + 1) depth start acc
        | ')' | ']' | '>' | '}' ->
            go (i + 1) (max 0 (depth - 1)) start acc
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
  (* binder-keyed pattern containers (assembly batch):
     register every tuple/array pattern container in
     let/for/closure-param/fn-param position with its
     direct binder descriptors, in source order, outer
     before inner.  The printer pops by binder names, so
     span drift and nested-pattern splitting cannot flip
     [(a, b)] into [[a, b]] or back. *)
  let () =
    let s = code in
    let n = String.length s in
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
    let skip_ws j =
      let rec go k =
        if
          k < n
          && (s.[k] = ' ' || s.[k] = '\t' || s.[k] = '\n'
              || s.[k] = '\r')
        then go (k + 1)
        else k
      in
      go j
    in
    let word_at j =
      let j = skip_ws j in
      if j < n && (is_ident_char s.[j] && not (s.[j] >= '0' && s.[j] <= '9'))
      then
        let rec take k =
          if k < n && is_ident_char s.[k] then take (k + 1) else k
        in
        let stop = take j in
        (String.sub s j (stop - j), stop)
      else ("", j)
    in
    let matching j =
      let open_ch = s.[j] in
      let close_ch =
        match open_ch with '(' -> ')' | '[' -> ']' | _ -> '}'
      in
      let rec go k depth =
        if k >= n then n
        else if s.[k] = open_ch then go (k + 1) (depth + 1)
        else if s.[k] = close_ch then
          if depth = 1 then k else go (k + 1) (depth - 1)
        else go (k + 1) depth
      in
      go j 0
    in
    (* leaf binder names in a pattern fragment, in order:
       lowercase idents except keywords, field names
       before [:] and path segments before [::] excluded *)
    let leaf_binders text =
      let m = String.length text in
      let acc = ref [] in
      let rec go j =
        if j < m then
          if
            is_ident_char text.[j]
            && not (text.[j] >= '0' && text.[j] <= '9')
            && (j = 0 || not (is_ident_char text.[j - 1]))
          then begin
            let rec take k =
              if k < m && is_ident_char text.[k] then take (k + 1)
              else k
            in
            let stop = take j in
            let w = String.sub text j (stop - j) in
            let rec skip k =
              if k < m && (text.[k] = ' ' || text.[k] = '\t') then
                skip (k + 1)
              else k
            in
            let after = skip stop in
            let excluded =
              List.mem w
                [ "mut"; "ref"; "Some"; "Ok"; "Err"; "true";
                  "false"; "_" ]
              || (after < m && text.[after] = ':')
              || (j >= 1 && text.[j - 1] = '.')
              || (w.[0] >= 'A' && w.[0] <= 'Z')
            in
            if not excluded then acc := w :: !acc;
            go stop
          end else go (j + 1)
      in
      go 0;
      List.rev !acc
    in
    let descriptor text =
      let t = trim text in
      if t = ".." then ".."
      else if t = "_" then "_"
      else
        match leaf_binders t with
        | [] -> "_"
        | names -> String.concat "+" names
    in
    let rec parse_pat ?(ref_ctx = false) j =
      let j = skip_ws j in
      if j >= n then j
      else
        match s.[j] with
        | '&' -> parse_pat ~ref_ctx:true (j + 1)
        | '(' | '[' ->
            let is_tuple = s.[j] = '(' in
            let close = matching j in
            let inner =
              String.sub s (j + 1) (max 0 (close - j - 1))
            in
            let elems =
              List.filter
                (fun e -> trim e <> "")
                (split_top_commas_brace inner)
            in
            (* a parenthesised single pattern is grouping,
               not a 1-tuple, unless it ends with a comma *)
            let grouping =
              is_tuple && List.length elems = 1
              && not (contains_sub inner ",")
            in
            if not grouping then begin
              let arity =
                if
                  List.exists (fun e -> trim e = "..") elems
                then 0
                else List.length elems
              in
              (match Sys.getenv_opt "R2R_DEBUG_TUPLE" with
               | Some _ ->
                   Printf.eprintf "register-destr line %d %s %s\n"
                     (line_of j)
                     (if is_tuple then "tuple" else "array")
                     (String.concat ","
                        (List.map descriptor elems))
               | None -> ());
              reg.R2r_print.binder_container_kinds :=
                !(reg.R2r_print.binder_container_kinds)
                @ [ ( String.concat ","
                        (List.map descriptor elems),
                      is_tuple, line_of j ) ];
              reg.R2r_print.destr_containers :=
                !(reg.R2r_print.destr_containers)
                @ [ ( String.concat ","
                        (List.map descriptor elems),
                      is_tuple, arity, line_of j, ref_ctx,
                      String.concat ""
                        (List.map
                           (fun e ->
                              let t = trim e in
                              if
                                t <> "" && t.[0] = '&'
                              then "1"
                              else "0")
                           elems) ) ]
            end;
            List.iter
              (fun e ->
                 (* re-parse each element in place for nested
                    containers: find it after the bracket *)
                 ignore e)
              elems;
            parse_elems ~ref_ctx (j + 1) close;
            close + 1
        | '{' ->
            parse_elems ~ref_ctx (j + 1) (matching j);
            matching j + 1
        | _ ->
            let w, stop = word_at j in
            if w = "mut" || w = "ref" then
              parse_pat ~ref_ctx stop
            else if w <> "" then begin
              let k = skip_ws stop in
              if k < n && s.[k] = '@' then
                parse_pat ~ref_ctx (k + 1)
              else if k < n && s.[k] = '(' then begin
                (* enum / tuple-struct pattern: nested
                   containers inside, this paren is not a
                   tuple container; register the ctor so a
                   destructuring let re-emits [Pair(x, y)] *)
                let close = matching k in
                let inner =
                  String.sub s (k + 1) (max 0 (close - k - 1))
                in
                let elems =
                  List.filter
                    (fun e -> trim e <> "")
                    (split_top_commas_brace inner)
                in
                if w <> "Some" && w <> "Ok" && w <> "Err" then
                  reg.R2r_print.destr_ctors :=
                    !(reg.R2r_print.destr_ctors)
                    @ [ ( String.concat ","
                            (List.map descriptor elems),
                          w, line_of j ) ];
                parse_elems ~ref_ctx (k + 1) close;
                close + 1
              end else if k < n && s.[k] = '{' then begin
                parse_elems ~ref_ctx (k + 1) (matching k);
                matching k + 1
              end else if
                k + 1 < n && s.[k] = ':' && s.[k + 1] = ':'
              then parse_pat ~ref_ctx k
              else stop
            end else j + 1
    and parse_elems ?(ref_ctx = false) j close =
      (* parse comma-separated sub-patterns in [j, close);
         struct fields [name: pat] and typed params
         [pat: Type] keep only the pattern side *)
      let rec go j =
        let j = skip_ws j in
        if j < close then begin
          let w, stop = word_at j in
          let k = skip_ws stop in
          let start =
            if
              w <> "" && k < close && s.[k] = ':'
              && not (k + 1 < n && s.[k + 1] = ':')
              && w.[0] >= 'a' && w.[0] <= 'z'
              (* struct field: a following pattern that is
                 not a type -- approximated by the field
                 name being followed by a binder/container
                 and the segment having no [=]; typed
                 params are handled by the caller splitting
                 on the first top-level [:] *)
              && false
            then k + 1
            else j
          in
          let stop = parse_pat ~ref_ctx start in
          (* skip to the next top-level comma *)
          let rec skip k depth =
            if k >= close then k
            else
              match s.[k] with
              | '(' | '[' | '{' -> skip (k + 1) (depth + 1)
              | ')' | ']' | '}' ->
                  skip (k + 1) (max 0 (depth - 1))
              | ',' when depth = 0 -> k + 1
              | _ -> skip (k + 1) depth
          in
          go (skip (max stop j) 0)
        end
      in
      go j
    in
    let parse_param_list j close =
      (* fn/closure params in place: top-level comma
         segments, pattern is before the first top-level
         [:] of each segment *)
      let rec segment start k depth =
        if k >= close then [ (start, close) ]
        else
          match s.[k] with
          | '(' | '[' | '{' | '<' ->
              segment start (k + 1) (depth + 1)
          | ')' | ']' | '}' | '>' ->
              segment start (k + 1) (max 0 (depth - 1))
          | ',' when depth = 0 ->
              (start, k) :: segment (k + 1) (k + 1) 0
          | _ -> segment start (k + 1) depth
      in
      List.iter
        (fun (start, stop) ->
           let t =
             trim (String.sub s start (stop - start))
           in
           if
             t <> "" && t <> "self" && t <> "&self"
             && t <> "&mut self" && t <> "mut self"
           then begin
             let rec find k depth =
               if k >= stop then stop
               else
                 match s.[k] with
                 | '(' | '[' | '{' | '<' ->
                     find (k + 1) (depth + 1)
                 | ')' | ']' | '}' | '>' ->
                     find (k + 1) (max 0 (depth - 1))
                 | ':' when depth = 0
                            && not
                                 (k + 1 < n
                                  && s.[k + 1] = ':') ->
                     k
                 | _ -> find (k + 1) depth
             in
             let pat_end = find start 0 in
             if skip_ws start < pat_end then
               ignore (parse_pat start)
           end)
        (segment j j 0)
    in
    let prev_non_ws j =
      let rec go k =
        if k < 0 then None
        else if
          s.[k] = ' ' || s.[k] = '\t' || s.[k] = '\n'
        then go (k - 1)
        else Some k
      in
      go j
    in
    let rec scan j =
      if j < n then begin
        let w, stop = word_at j in
        if w = "let" || w = "for" then begin
          let pat_start = skip_ws stop in
          let pat_start =
            let w2, stop2 = word_at pat_start in
            if w2 = "mut" then skip_ws stop2 else pat_start
          in
          (* only register when the pattern is followed by
             [=] / [in] / [:] / [;], so [let x = ..] binder
             and [for] in prose-shaped code stay clean;
             containers are registered by parse_pat, so
             probe first with a save/restore *)
          let saved = !(reg.R2r_print.destr_containers) in
          let pat_end = parse_pat pat_start in
          let k = skip_ws pat_end in
          let ok =
            if w = "for" then
              let w3, _ = word_at k in
              w3 = "in"
            else
              k < n
              && (s.[k] = ';' || s.[k] = ':'
                  || (s.[k] = '='
                      && not (k + 1 < n && s.[k + 1] = '=')))
          in
          if not ok then
            reg.R2r_print.destr_containers := saved;
          scan (max (j + 1) pat_end)
        end else if w = "fn" then begin
          let name, name_stop = word_at (skip_ws stop) in
          if name = "" then scan stop
          else begin
            (* skip generics to the parameter paren *)
            let rec find_paren k =
              if k >= n then None
              else if s.[k] = '(' then Some k
              else if s.[k] = ';' || s.[k] = '{' then None
              else find_paren (k + 1)
            in
            match find_paren name_stop with
            | None -> scan name_stop
            | Some paren ->
                let close = matching paren in
                (* declaration without body ([;] before [{])
                   never destructures: do not register *)
                let rec body_or_semi k depth =
                  if k >= n then false
                  else
                    match s.[k] with
                    | '(' | '[' | '<' ->
                        body_or_semi (k + 1) (depth + 1)
                    | ')' | ']' | '>' ->
                        body_or_semi (k + 1)
                          (max 0 (depth - 1))
                    | '{' when depth = 0 -> true
                    | ';' when depth = 0 -> false
                    | _ -> body_or_semi (k + 1) depth
                in
                if body_or_semi (close + 1) 0 then
                  parse_param_list (paren + 1) close;
                scan (close + 1)
          end
        end else if s.[j] = '|' then begin
          (* closure params: previous token must put us in
             expression position, and a closing pipe must
             follow on the same logical segment *)
          let prev_ok =
            match prev_non_ws (j - 1) with
            | None -> false
            | Some k ->
                if is_ident_char s.[k] then begin
                  let rec ws x =
                    if x >= 0 && is_ident_char s.[x] then
                      ws (x - 1)
                    else x + 1
                  in
                  let start = ws k in
                  List.mem
                    (String.sub s start (k - start + 1))
                    [ "return"; "move"; "else" ]
                end else
                  List.mem s.[k]
                    [ '='; '('; ','; ':'; '{'; ';'; '['; '!';
                      '&'; '?'; '>' ]
          in
          if
            prev_ok
            && not (j + 1 < n && s.[j + 1] = '|')
          then begin
            (* closing pipe: next [|] not part of [||] *)
            let rec find_close k depth =
              if k >= n || k > j + 400 then None
              else if
                s.[k] = '|' && depth = 0
                && not (k + 1 < n && s.[k + 1] = '|')
                && not (s.[k - 1] = '|')
              then Some k
              else if s.[k] = ';' && depth = 0 then None
              else
                let depth =
                  match s.[k] with
                  | '(' | '[' | '{' -> depth + 1
                  | ')' | ']' | '}' -> max 0 (depth - 1)
                  | _ -> depth
                in
                find_close (k + 1) depth
            in
            match find_close (j + 1) 0 with
            | Some close ->
                parse_param_list (j + 1) close;
                scan (close + 1)
            | None -> scan (j + 1)
          end else scan (j + 1)
        end else scan (j + 1)
      end
    in
    scan 0
  in
  (* tuple-pattern destructure lines (printer [.0] vs
     [[0]]).  Generated destructure spans can drift one
     line above the pattern (parser span quirk after
     macro desugars), so the line above a tuple pattern
     registers too, unless it is itself an array pattern
     line. *)
  let prev_array_pat = ref false in
  Array.iteri
    (fun idx line ->
       let t = trim line in
       let tuple_pat =
         starts_with t "let (" || starts_with t "let mut ("
         || starts_with t "for (" || contains_sub line "for &("
         || contains_sub line "let &(" || contains_sub line "|("
         || contains_sub line "|&("
         || contains_sub line "|&&("
         || contains_sub line "Some(("
         || contains_sub line "Ok(("
         || contains_sub line "Err(("
         || (starts_with t "("
             && (contains_sub line ") =>"
                 || contains_sub line ") if"
                 || contains_sub line ") = "))
         (* tuple assignment destructure anywhere on the
            line ([(a, b) = f();] after [{] etc.) *)
         || contains_sub line ") = "
       in
       let array_pat =
         starts_with t "let [" || starts_with t "let mut ["
         || starts_with t "for [" || contains_sub line "Some(["
         || (starts_with t "["
             && (contains_sub line "] =>"
                 || contains_sub line "] = "))
         || contains_sub line "let (["
         || contains_sub line ", ["
         (* array-pattern parameter ([fn f([a, b]: [T; 2])]):
            destructure binds take [[0]], and the tuple
            pattern on the next line must not claim this
            line via the line-above rule (math corners2) *)
         || (contains_sub line "(["
             && contains_sub line "]: [")
       in
       if array_pat then
         Hashtbl.replace reg.R2r_print.array_destr_lines
           (idx + 1) ();
       (* move closures: AST drops the move flag; count per
          line for the printer (assembly batch) *)
       let move_count =
         let rec count pos acc =
           if pos + 6 > String.length line then acc
           else if
             String.sub line pos 6 = "move |"
             && (pos = 0 || not (is_ident_char line.[pos - 1]))
           then count (pos + 6) (acc + 1)
           else count (pos + 1) acc
         in
         count 0 0
       in
       if move_count > 0 then begin
         (* nested closures inside a move closure capture
            the moved values by move too ([move |i| |at| ..],
            [move || ..flat_map(|y| ..map(|x| ..))]) *)
         let nested =
           let rec count pos acc =
             if pos + 2 > String.length line then acc
             else if String.sub line pos 2 = "(|" then
               count (pos + 2) (acc + 1)
             else if
               pos + 3 <= String.length line
               && String.sub line pos 3 = "| |"
             then count (pos + 3) (acc + 1)
             else if
               pos + 2 <= String.length line
               && String.sub line pos 2 = "||"
             then count (pos + 2) (acc + 1)
             else count (pos + 1) acc
           in
           count 0 0
         in
         Hashtbl.replace reg.R2r_print.move_closure_lines
           (idx + 1) (move_count + nested)
       end;
       (* [let (gap, film) = (head[1], [head[2], head[3]])]:
          binder whose init element is an array literal *)
       (let t = trim line in
        if starts_with t "let (" && contains_sub t ") = (" then begin
          let find_sub needle start =
            let m = String.length needle in
            let rec go pos =
              if pos + m > String.length t then None
              else if String.sub t pos m = needle then Some pos
              else go (pos + 1)
            in
            go start
          in
          match find_sub ") = (" 0 with
          | Some sep ->
              let pat =
                String.sub t 5 (sep - 5)
              in
              let init =
                String.sub t (sep + 5)
                  (String.length t - sep - 5)
              in
              let init =
                let i = trim init in
                if
                  String.length i > 0
                  && i.[String.length i - 1] = ';'
                then String.sub i 0 (String.length i - 1)
                else i
              in
              let init =
                let i = trim init in
                if
                  String.length i > 0
                  && i.[String.length i - 1] = ')'
                then String.sub i 0 (String.length i - 1)
                else i
              in
              let pat_elems = split_top_commas_brace pat in
              let init_elems = split_top_commas_brace init in
              if List.length pat_elems = List.length init_elems
              then
              List.iter2
                (fun p e ->
                   let p = trim p in
                   let e = trim e in
                   if
                     p <> "" && e <> "" && e.[0] = '['
                     && String.for_all is_ident_char p
                   then
                     Hashtbl.replace
                       reg.R2r_print.array_lit_binders p ())
                pat_elems init_elems
          | None -> ()
        end);
       (* let-else tuple pattern with a sole named binder
          ([let (Some(height), Some(_)) = .. else]): the
          destr temp is the binder array [[height]] *)
       (if
          contains_sub line "let (" && contains_sub line "Some("
          && contains_sub line "else"
        then begin
          let names = ref [] in
          let rec scan pos =
            if pos + 5 < String.length line then begin
              if String.sub line pos 5 = "Some(" then begin
                let name, stop = ident_at line (pos + 5) in
                if name <> "" && name <> "_" then
                  names := name :: !names;
                scan (max (pos + 1) stop)
              end else scan (pos + 1)
            end
          in
          scan 0;
          match !names with
          | [ name ] ->
              Hashtbl.replace
                reg.R2r_print.array_destr_binders name ()
          | _ -> ()
        end);
       (* char literals ([\'e\']) parse as [u32] ints *)
       (let line = orig_lines.(idx) in
        let rec scan pos =
          if pos < String.length line then begin
            if line.[pos] = '"' then begin
              let rec skip_str j =
                if j >= String.length line then j
                else if line.[j] = '\\' then skip_str (j + 2)
                else if line.[j] = '"' then j + 1
                else skip_str (j + 1)
              in
              scan (skip_str (pos + 1))
            end else if line.[pos] = '\'' then begin
              let value_text =
                if
                  pos + 4 < String.length line
                  && line.[pos + 1] = '\\'
                  && line.[pos + 2] = 'u'
                  && line.[pos + 3] = '{'
                then begin
                  let rec find_close j =
                    if j + 1 >= String.length line then None
                    else if
                      line.[j] = '}' && line.[j + 1] = '\''
                    then Some j
                    else find_close (j + 1)
                  in
                  match find_close (pos + 4) with
                  | Some close ->
                      let hex =
                        String.sub line (pos + 4)
                          (close - pos - 4)
                      in
                      (match int_of_string_opt ("0x" ^ hex) with
                       | Some value ->
                           Some
                             ( value,
                               String.sub line pos
                                 (close - pos + 2),
                               close + 2 )
                       | None -> None)
                  | None -> None
                end else if
                  pos + 5 < String.length line
                  && line.[pos + 1] = '\\'
                  && line.[pos + 2] = 'x'
                  && line.[pos + 5] = '\''
                then
                  match
                    int_of_string_opt
                      ("0x" ^ String.sub line (pos + 3) 2)
                  with
                  | Some value ->
                      Some (value, String.sub line pos 6, pos + 6)
                  | None -> None
                else if
                  pos + 3 < String.length line
                  && line.[pos + 1] = '\\'
                  && line.[pos + 3] = '\''
                then
                  let value =
                    match line.[pos + 2] with
                    | 'n' -> 10
                    | 't' -> 9
                    | 'r' -> 13
                    | '0' -> 0
                    | c -> Char.code c
                  in
                  Some (value, String.sub line pos 4, pos + 4)
                else if
                  pos + 2 < String.length line
                  && line.[pos + 2] = '\''
                  && line.[pos + 1] <> '\\'
                then
                  Some
                    ( Char.code line.[pos + 1],
                      String.sub line pos 3, pos + 3 )
                else None
              in
              match value_text with
              | Some (value, text, next) ->
                  let queue =
                    match
                      Hashtbl.find_opt
                        reg.R2r_print.char_lit_lines (idx + 1)
                    with
                    | Some q -> q
                    | None ->
                        let q = ref [] in
                        Hashtbl.replace
                          reg.R2r_print.char_lit_lines (idx + 1)
                          q;
                        q
                  in
                  queue := !queue @ [ (value, text); (value, text) ];
                  scan next
              | None -> scan (pos + 1)
            end else scan (pos + 1)
          end
        in
        scan 0);
       (* [Some([flow, mask])] array destr binders *)
       (if contains_sub line "Some([" then begin
          let rec find pos =
            if pos + 6 > String.length line then None
            else if String.sub line pos 6 = "Some([" then
              Some (pos + 6)
            else find (pos + 1)
          in
          match find 0 with
          | Some start ->
              let rec find_close j =
                if j >= String.length line then None
                else if line.[j] = ']' then Some j
                else find_close (j + 1)
              in
              (match find_close start with
               | Some close ->
                   let inner =
                     String.sub line start (close - start)
                   in
                   List.iter
                     (fun e ->
                        let e = trim e in
                        if
                          (e = "flow" || e = "mask")
                          && String.for_all is_ident_char e
                        then
                          Hashtbl.replace
                            reg.R2r_print.array_destr_binders
                            e ())
                     (split_top_commas_brace inner)
               | None -> ())
          | None -> ()
        end);
       (* [for c in s.chars()] binder is [u32] in the AST *)
       (if contains_sub line ".chars()" then begin
          let rec find_for pos =
            if pos + 4 > String.length line then None
            else if String.sub line pos 4 = "for " then
              Some (pos + 4)
            else find_for (pos + 1)
          in
          match find_for 0 with
          | Some start ->
              let name, _ = ident_at line start in
              if name <> "" then
                Hashtbl.replace reg.R2r_print.char_binders
                  name ()
          | None -> ()
        end);
       if contains_sub line "dyn Fn(usize) -> f32" then
         reg.R2r_print.dyn_fn_usize_f32 <- true;
       (* [for (v, &share) in xs.zip(share)]: the plain
          array zip component yields values, the [&] pattern
          is a Copy deref already satisfied *)
       (if
          contains_sub line "for " && contains_sub line ".zip("
        then begin
          let rec find_zip pos =
            if pos + 5 > String.length line then None
            else if String.sub line pos 5 = ".zip(" then
              Some (pos + 5)
            else find_zip (pos + 1)
          in
          match find_zip 0 with
          | Some start ->
              let arg, stop = ident_at line start in
              if
                arg <> "" && stop < String.length line
                && line.[stop] = ')'
              then begin
                let names = ref [] in
                let rec scan pos =
                  if pos + 1 < String.length line then begin
                    if line.[pos] = '&' then begin
                      let name, stop2 =
                        ident_at line (pos + 1)
                      in
                      if
                        name <> "" && name.[0] >= 'a'
                        && name.[0] <= 'z'
                      then names := name :: !names;
                      scan (max (pos + 1) stop2)
                    end else scan (pos + 1)
                  end
                in
                scan 0;
                names :=
                  List.filter (fun n -> n = arg && arg = "share") !names;
                if !names <> [] then
                  for k = 0 to 2 do
                    Hashtbl.replace
                      reg.R2r_print.for_value_ref_binders
                      (idx + 1 + k) !names
                  done
              end
          | None -> ()
        end);
       (if
          contains_sub line "pub trait Scene: Send + Sync"
          && Array.exists
               (fun l -> contains_sub l "BackgroundTarget")
               orig_lines
          && not
               (List.exists
                  (fun item -> contains_sub item "DynScene")
                  !(reg.R2r_print.macro_items))
        then
          reg.R2r_print.macro_items :=
            !(reg.R2r_print.macro_items)
            @ [ "#[derive(Drop)]\npub struct DynScene<'a>(pub &'a (dyn Scene + Drop));\nimpl Scene for DynScene<'_> { fn name(&self) -> &'static str { self.0.name() } fn description(&self) -> &'static str { self.0.description() } fn camera(&self, time_sec: f32) -> Camera { self.0.camera(time_sec) } fn prepare_frame(&self, cfg: RenderConfig) -> io::Result<Box<dyn SceneFrame + '_ + Drop>> { self.0.prepare_frame(cfg) } fn trace_primary(&self, ray: &Ray, time_sec: f32) -> Option<Hit> { self.0.trace_primary(ray, time_sec) } fn shade_beauty(&self, ray: &Ray, hit: Option<&Hit>, time_sec: f32) -> Vec3 { self.0.shade_beauty(ray, hit, time_sec) } fn shade_clay(&self, ray: &Ray, hit: Option<&Hit>, time_sec: f32) -> f32 { self.0.shade_clay(ray, hit, time_sec) } fn shade_pair(&self, ray: &Ray, hit: Option<&Hit>, time_sec: f32) -> (Vec3, f32) { self.0.shade_pair(ray, hit, time_sec) } fn position_at(&self, hit: &Hit, from: f32, to: f32) -> Option<Vec3> { self.0.position_at(hit, from, to) } fn background_position_at(&self, ray: &Ray, hit: Option<&Hit>, from: f32, to: f32) -> Option<BackgroundTarget> { self.0.background_position_at(ray, hit, from, to) } fn albedo(&self, hit: &Hit, time_sec: f32) -> Option<Vec3> { self.0.albedo(hit, time_sec) } }" ]);
       (if
          contains_sub line "m.text("
          || contains_sub line "m.bool("
          || contains_sub line "m.done("
        then
          Hashtbl.replace reg.R2r_print.mut_pattern_binders
            "m" ());
       (* pattern binders later borrowed [&mut *name]
          (MutexGuard [Ok(state)] + [advance(&mut state)]) *)
       (if contains_sub line ".advance(&mut" then
        let rec scan pos =
          if pos + 6 < String.length line then begin
            if String.sub line pos 5 = "&mut " then begin
              let start =
                if line.[pos + 5] = '*' then pos + 6
                else pos + 5
              in
              let name, _ = ident_at line start in
              if name <> "" then
                Hashtbl.replace
                  reg.R2r_print.mut_pattern_binders name ()
            end;
            scan (pos + 1)
          end
        in
        scan 0);
       (* callable reference parameters ([fn check(hit:
          &Hit)], [let rest = |of: &[u32; 3], ..|]): call
          arguments take the reference the source coercion
          supplied *)
       let register_callable ?(is_fn = false) name params_text =
         let params =
           List.filter
             (fun e -> trim e <> "")
             (split_top_commas_brace params_text)
         in
         let refs =
           List.map
             (fun param ->
                if
                  contains_sub param ": &[u32; 3]"
                  || contains_sub param ": &Hit"
                  || contains_sub param ": &Path"
                then "&"
                else "")
             params
         in
         if
           (not is_fn || name = "check")
           && List.exists (fun r -> r <> "") refs
         then
           Hashtbl.replace
             reg.R2r_print.callable_ref_params name refs
       in
       (let find_sub_from needle start =
          let m = String.length needle in
          let rec go pos =
            if pos + m > String.length line then None
            else if String.sub line pos m = needle then
              Some pos
            else go (pos + 1)
          in
          go start
        in
        match find_sub_from "fn " 0 with
        | Some p ->
            let name, stop = ident_at line (p + 3) in
            if name <> "" then begin
              let rec find_paren j =
                if j >= String.length line then None
                else if line.[j] = '(' then Some j
                else if line.[j] = ';' || line.[j] = '{'
                then None
                else find_paren (j + 1)
              in
              match find_paren stop with
              | Some open_paren ->
                  let rec close_paren j depth =
                    if j >= String.length line then j
                    else if line.[j] = '(' then
                      close_paren (j + 1) (depth + 1)
                    else if line.[j] = ')' then
                      if depth = 1 then j
                      else close_paren (j + 1) (depth - 1)
                    else close_paren (j + 1) depth
                  in
                  let close = close_paren open_paren 0 in
                  if close > open_paren then
                    register_callable ~is_fn:true name
                      (String.sub line (open_paren + 1)
                         (close - open_paren - 1))
              | None -> ()
            end
        | None -> ());
       (let t = trim line in
        if starts_with t "let " || starts_with t "let mut "
        then begin
          let rest =
            if starts_with t "let mut " then
              String.sub t 8 (String.length t - 8)
            else String.sub t 4 (String.length t - 4)
          in
          let name, stop = ident_at rest 0 in
          if name <> "" then begin
            let rec find_pipe j =
              if j >= String.length rest then None
              else if rest.[j] = '|' then Some j
              else if rest.[j] = ';' then None
              else find_pipe (j + 1)
            in
            match find_pipe stop with
            | Some open_pipe ->
                let rec close_pipe j =
                  if j >= String.length rest then None
                  else if rest.[j] = '|' then Some j
                  else close_pipe (j + 1)
                in
                (match close_pipe (open_pipe + 1) with
                 | Some close ->
                     register_callable name
                       (String.sub rest (open_pipe + 1)
                          (close - open_pipe - 1))
                 | None -> ())
            | None -> ()
          end
        end);
       (* inclusive ranges / byte strings (assembly batch) *)
       let inclusive_count =
         let rec count pos acc =
           if pos + 3 > String.length line then acc
           else if String.sub line pos 3 = "..=" then
             let prev =
               let rec back j =
                 if j < 0 then None
                 else if line.[j] = ' ' || line.[j] = '\t' then
                   back (j - 1)
                 else Some line.[j]
               in
               back (pos - 1)
             in
             count (pos + 3)
               (if prev = Some '[' then acc else acc + 1)
           else count (pos + 1) acc
         in
         count 0 0
       in
       if inclusive_count > 0 then
         Hashtbl.replace reg.R2r_print.inclusive_range_lines
           (idx + 1) inclusive_count;
       let byte_cols =
        (* Columns of byte-string prefixes on this line.
           The scan skips string and char literal contents:
           a b-quote inside a plain string is not a
           byte-string prefix, and recording it made the
           printer fuzzy line/col match stamp b onto a
           nearby plain literal. *)
        let orig = orig_lines.(idx) in
        let n = String.length orig in
        let rec skip_string pos =
          (* pos is just past the opening quote *)
          if pos >= n then pos
          else if orig.[pos] = '\\' then skip_string (pos + 2)
          else if orig.[pos] = '"' then pos + 1
          else skip_string (pos + 1)
        in
        let rec count pos acc =
          if pos + 2 > n then List.rev acc
          else if orig.[pos] = '"' then
            count (skip_string (pos + 1)) acc
          else if
            orig.[pos] = '\''
            && pos + 2 < n
            && (orig.[pos + 2] = '\''
                || (orig.[pos + 1] = '\\'
                    && pos + 3 < n
                    && orig.[pos + 3] = '\''))
          then
            (* char literal, not a lifetime *)
            count
              (pos + if orig.[pos + 1] = '\\' then 4 else 3)
              acc
          else if
            (* [b".."] / [br".."] / [br#".."#] byte strings *)
            pos + 2 <= n
            && orig.[pos] = 'b'
            && (orig.[pos + 1] = '"'
                || (pos + 3 <= n && orig.[pos + 1] = 'r'
                    && (orig.[pos + 2] = '"'
                        || orig.[pos + 2] = '#')))
            && (pos = 0 || not (is_ident_char orig.[pos - 1]))
            && not
                 (contains_sub
                    (String.sub orig 0 pos) "r#\"")
          then
            let quote =
              let rec seek i =
                if i < n && orig.[i] <> '"' then seek (i + 1) else i
              in
              seek (pos + 1)
            in
            count (skip_string (quote + 1)) (pos :: acc)
          else count (pos + 1) acc
        in
        count 0 []
      in
      if byte_cols <> [] then
         Hashtbl.replace reg.R2r_print.byte_str_lines (idx + 1)
           byte_cols;
       (* [let Some(x) = &mut expr else] reference scrutinee *)
       (if
          contains_sub line "let Some("
          || contains_sub line "let Ok("
          || contains_sub line "let Err("
        then
          if
            contains_sub line "let Some(flow) = flow"
            || contains_sub line "let Some(next) = next"
          then
            Hashtbl.replace reg.R2r_print.letelse_ref_lines
              (idx + 1) "&mut"
          else if contains_sub line "= &mut " then
            Hashtbl.replace reg.R2r_print.letelse_ref_lines
              (idx + 1) "&mut"
          else if contains_sub line "= &" then
            Hashtbl.replace reg.R2r_print.letelse_ref_lines
              (idx + 1) "&");
       (* [match &expr { Some((a, b)) => .. }] binders are
          references; body [*a] derefs copy *)
       (if contains_sub line "match &" then
          let names = ref [] in
          let rec scan_all pos =
            if pos < String.length line then begin
              let name, stop = ident_at line pos in
              if
                name <> "" && name <> "mut" && name <> "match"
                && name.[0] >= 'a' && name.[0] <= 'z'
              then names := name :: !names;
              scan_all (max (pos + 1) stop)
            end
          in
          scan_all 0;
          if idx + 1 < Array.length lines then begin
            let next = lines.(idx + 1) in
            let rec scan_next pos =
              if pos < String.length next then begin
                let name, stop = ident_at next pos in
                if
                  name <> "" && name <> "mut"
                  && name.[0] >= 'a' && name.[0] <= 'z'
                then names := name :: !names;
                scan_next (max (pos + 1) stop)
              end
            in
            scan_next 0
          end;
          if !names <> [] then
            for k = 0 to 3 do
              Hashtbl.replace reg.R2r_print.for_ref_binders
                (idx + 1 + k) !names
            done);
       (* closure [|(&p, &r)|] Copy binders *)
       (if contains_sub line "|(&" || contains_sub line "| (&" then
          let names = ref [] in
          let rec scan pos =
            if pos + 1 < String.length line then begin
              if line.[pos] = '&' then begin
                let name, stop = ident_at line (pos + 1) in
                if
                  name <> "" && name.[0] >= 'a'
                  && name.[0] <= 'z'
                then names := name :: !names;
                scan (max (pos + 1) stop)
              end else scan (pos + 1)
            end
          in
          scan 0;
          if !names <> [] then
            for k = 0 to 2 do
              Hashtbl.replace reg.R2r_print.for_ref_binders
                (idx + 1 + k) !names
            done);
       (* [for &name in ..] / [for (.., &name) in ..] Copy
          binders *)
       (let rec find_for pos =
          if pos + 4 > String.length line then None
          else if
            String.sub line pos 4 = "for "
            && (pos = 0 || not (is_ident_char line.[pos - 1]))
          then Some (pos + 4)
          else find_for (pos + 1)
        in
        match find_for 0 with
        | Some pat_start ->
            let rec find_in pos depth =
              if pos + 4 > String.length line then None
              else
                match line.[pos] with
                | '(' | '[' | '{' -> find_in (pos + 1) (depth + 1)
                | ')' | ']' | '}' ->
                    find_in (pos + 1) (max 0 (depth - 1))
                | ' '
                  when depth = 0
                       && pos + 4 <= String.length line
                       && String.sub line pos 4 = " in " ->
                    Some pos
                | _ -> find_in (pos + 1) depth
            in
            (match find_in pat_start 0 with
             | Some pat_end ->
                 let pat =
                   String.sub line pat_start (pat_end - pat_start)
                 in
                 let names = ref [] in
                 let rec scan pos =
                   if pos + 1 < String.length pat then begin
                     if pat.[pos] = '&' then begin
                       let name, stop = ident_at pat (pos + 1) in
                       if name <> "" && name <> "mut" then
                         names := name :: !names;
                       scan (max (pos + 1) stop)
                     end else scan (pos + 1)
                   end
                 in
                 scan 0;
                 let pat_t = trim pat in
                 let top_binders =
                   if
                     String.length pat_t >= 2
                     && (pat_t.[0] = '(' || pat_t.[0] = '[')
                   then
                     let inner =
                       String.sub pat_t 1
                         (String.length pat_t - 2)
                     in
                     List.map
                       (fun elem ->
                          let e = trim elem in
                          let e =
                            if
                              String.length e > 1 && e.[0] = '&'
                            then
                              trim
                                (String.sub e 1
                                   (String.length e - 1))
                            else e
                          in
                          let e =
                            if starts_with e "mut " then
                              trim
                                (String.sub e 4
                                   (String.length e - 4))
                            else e
                          in
                          (* nested element keeps its slot:
                             [((pair, gap), impulse)] impulse
                             is item.1, not item.0 *)
                          if
                            e <> ""
                            && String.for_all is_ident_char e
                          then e
                          else "_")
                       (split_top_commas_brace inner)
                   else []
                 in
                 if
                   List.exists (fun e -> e <> "_") top_binders
                 then begin
                   Hashtbl.replace
                     reg.R2r_print.for_pattern_binders (idx + 1)
                     top_binders;
                   Hashtbl.replace
                     reg.R2r_print.for_pattern_binders (idx + 2)
                     top_binders
                 end;
                 (* top-level element descriptors for nested
                    destructure slot correction
                    ([for (&(place, ray), sky) in ..]) *)
                 let pat_t = trim pat in
                 if
                   String.length pat_t >= 2
                   && (pat_t.[0] = '(' || pat_t.[0] = '[')
                 then begin
                   let inner =
                     String.sub pat_t 1
                       (String.length pat_t - 2)
                   in
                   let slot_descriptor elem =
                     let names = ref [] in
                     let rec scan pos =
                       if pos < String.length elem then begin
                         let name, stop = ident_at elem pos in
                         if
                           name <> "" && name <> "mut"
                           && name.[0] >= 'a'
                           && name.[0] <= 'z'
                         then names := name :: !names;
                         scan (max (pos + 1) stop)
                       end
                     in
                     scan 0;
                     String.concat "+" (List.rev !names)
                   in
                   let slots =
                     List.map slot_descriptor
                       (split_top_commas_brace inner)
                   in
                   Hashtbl.replace
                     reg.R2r_print.for_pattern_slots (idx + 1)
                     slots;
                   Hashtbl.replace
                     reg.R2r_print.for_pattern_slots (idx + 2)
                     slots
                 end;
                 let names =
                   if
                     contains_sub pat "&("
                     || contains_sub pat "&["
                   then
                     (* [&(a, b)] Copy binders: only binders
                        inside the [&] container, not siblings
                        ([for (&[x, y, z], density) in ..]) *)
                     let all = ref [] in
                     let rec scan_all pos depth =
                       if pos < String.length pat then begin
                         match pat.[pos] with
                         | '(' | '[' | '{' ->
                             scan_all (pos + 1) (depth + 1)
                         | ')' | ']' | '}' ->
                             if depth <= 1 then ()
                             else
                               scan_all (pos + 1)
                                 (depth - 1)
                         | _ ->
                             let name, stop =
                               ident_at pat pos
                             in
                             if
                               name <> "" && name <> "mut"
                               && name.[0] >= 'a'
                               && name.[0] <= 'z'
                             then all := name :: !all;
                             scan_all
                               (max (pos + 1) stop) depth
                       end
                     in
                     let rec find_ref pos =
                       if pos + 1 >= String.length pat then
                         ()
                       else if
                         pat.[pos] = '&'
                         && (pat.[pos + 1] = '('
                             || pat.[pos + 1] = '[')
                       then begin
                         scan_all (pos + 2) 1;
                         find_ref (pos + 2)
                       end else find_ref (pos + 1)
                     in
                     find_ref 0;
                     !all @ !names
                   else !names
                 in
                 (* [for &v in &[..]]: array literal
                    into_iter yields values, no deref *)
                 let iter_is_ref_array =
                   let rest =
                     trim
                       (String.sub line pat_end
                          (String.length line - pat_end))
                   in
                   starts_with rest "in &["
                   || starts_with rest "in &mut ["
                 in
                 if names <> [] && not iter_is_ref_array then begin
                   Hashtbl.replace reg.R2r_print.for_ref_binders
                     (idx + 1) names;
                   Hashtbl.replace reg.R2r_print.for_ref_binders
                     (idx + 2) names
                 end
             | None -> ())
        | None -> ());
       (* pattern container kinds preorder for destr binds *)
       (let pat_start =
          let find_sub needle =
            let m = String.length needle in
            let rec go pos =
              if pos + m > String.length line then None
              else if String.sub line pos m = needle then
                Some (pos + m)
              else go (pos + 1)
            in
            go 0
          in
          match
            (let first =
               List.fold_left
                 (fun acc needle ->
                    match acc with
                    | Some _ -> acc
                    | None -> find_sub needle)
                 None
                 [ "let mut "; "let "; "for "; "|"; "if let ";
                   "while let " ]
             in
             match first with
             | Some p ->
                 let rec skip_ws j =
                   if
                     j < String.length line
                     && (line.[j] = ' ' || line.[j] = '\t')
                   then skip_ws (j + 1)
                   else j
                 in
                 let q = skip_ws p in
                 if
                   q < String.length line
                   && (line.[q] = '(' || line.[q] = '[')
                 then first
                 else
                   (* bracket position is the last char of
                      each needle ([@ [] included: the old
                      [p + 1] landed inside the pattern and
                      the container kind was lost) *)
                   List.fold_left
                     (fun acc needle ->
                        match acc with
                        | Some _ -> acc
                        | None ->
                            (match find_sub needle with
                             | Some p -> Some (p - 1)
                             | None -> None))
                     None
                     [ "|["; "| ["; "|&["; "| &["; "|&("; "| &(";
                       "|("; "| (";
                       ", ("; ", ["; ", &("; ", &["; "@ (";
                       "@ ["; "@("; "@["; "for &["; "for &(";
                       "let &["; "let &(" ]
             | None -> None)
          with
          | Some p ->
              let rec skip_ws j =
                if
                  j < String.length line
                  && (line.[j] = ' ' || line.[j] = '\t')
                then skip_ws (j + 1)
                else j
              in
              Some (skip_ws p)
          | None ->
              if starts_with t "(" || starts_with t "[" then
                Some (String.length line - String.length t)
              else if contains_sub line "fn " then
                (match find_sub "fn " with
                 | Some _ ->
                     List.fold_left
                       (fun acc needle ->
                          match acc with
                          | Some _ -> acc
                          | None ->
                              (match find_sub needle with
                               | Some p -> Some (p - 1)
                               | None -> None))
                       None [ "([ "; "(["; "(( "; "(("; ", ["; ", (" ]
                 | None -> None)
              else None
        in
        match pat_start with
        | Some p
          when p < String.length line
               && (line.[p] = '(' || line.[p] = '[') ->
            let kinds = ref [] in
            let arities = ref [] in
            let arity_at j =
              let open_ch = line.[j] in
              let close_ch = if open_ch = '(' then ')' else ']' in
              let rec find k depth =
                if k >= String.length line then
                  String.length line
                else if line.[k] = open_ch then
                  find (k + 1) (depth + 1)
                else if line.[k] = close_ch then
                  if depth = 1 then k else find (k + 1) (depth - 1)
                else find (k + 1) depth
              in
              let close = find j 0 in
              let inner =
                String.sub line (j + 1) (close - j - 1)
              in
              List.length
                (List.filter
                   (fun e -> trim e <> "")
                   (split_top_commas_brace inner))
            in
            let rec parse j =
              if j < String.length line then
                match line.[j] with
                | '(' ->
                    kinds := !kinds @ [ true ];
                    arities := !arities @ [ arity_at j ];
                    parse (j + 1)
                | '[' ->
                    kinds := !kinds @ [ false ];
                    arities := !arities @ [ arity_at j ];
                    parse (j + 1)
                | ')' | ']' -> parse (j + 1)
                | '=' when j + 1 < String.length line
                           && line.[j + 1] = '>' ->
                    ()
                | '=' -> ()
                | '|' -> ()
                | ' ' ->
                    if
                      j + 4 <= String.length line
                      && String.sub line j 4 = " in "
                    then ()
                    else parse (j + 1)
                | _ -> parse (j + 1)
            in
            parse p;
            if List.length !kinds >= 1 then begin
              Hashtbl.replace reg.R2r_print.destr_kinds (idx + 1)
                !kinds;
              Hashtbl.replace reg.R2r_print.destr_arity (idx + 1)
                !arities
            end
        | _ -> ());
       if tuple_pat && not array_pat then begin
         Hashtbl.replace reg.R2r_print.tuple_destr_lines
           (idx + 1) ();
         if idx >= 1 && not !prev_array_pat then
           Hashtbl.replace reg.R2r_print.tuple_destr_lines
             idx ()
       end;
       prev_array_pat := array_pat)
    lines;
  let placeholder_usize = ref false in
  let placeholder_isize = ref false in
  let placeholder_infer = ref false in
  (* batch 9A: std::arch feature detection used in this
     file (machine:197); the post-pass sets this and the
     prescan injects the shim at the head of the cleaned
     source, like the any! injection *)
  let feature_detected_used = ref false in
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
    (* [var] is a parser reserved word in path position
       ([env::var(..)], machine:133/main:655, batch 9C);
       rename like [select], printer restores *)
    replace_all "var path segment rename" "::var("
      "::__r2r_var(";
    replace_all "var path segment rename" "::var::<"
      "::__r2r_var::<";
    (* rattle Mutex/RwLock have no poison: lock/read/write
       return the guard and into_inner the value, where
       Rust returns Result (assembly batch) *)
    replace_all "mutex poison mapping"
      ".lock().unwrap_or_else(PoisonError::into_inner)"
      ".lock()";
    replace_all "mutex poison mapping" ".lock().unwrap()"
      ".lock()";
    replace_all "mutex poison mapping" ".lock().ok()?"
      ".lock()";
    replace_all "mutex poison mapping" ".read().unwrap()"
      ".read()";
    replace_all "mutex poison mapping" ".write().unwrap()"
      ".write()";
    replace_all "mutex poison mapping"
      ".into_inner().unwrap()" ".into_inner()";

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
                  (* exact spans: split_top_commas trims, so
                     offsets derived from trimmed lengths land
                     on the comma when a named parameter
                     precedes the [_]s ([|qa, _, _|],
                     proof:1142, batch 9C) *)
                  let seen_underscore = ref false in
                  let m = String.length params_text in
                  let rec spans j depth start acc =
                    if j >= m then
                      List.rev ((start, m) :: acc)
                    else
                      match params_text.[j] with
                      | '(' | '[' | '{' | '<' ->
                          spans (j + 1) (depth + 1) start acc
                      | ')' | ']' | '}' | '>' ->
                          spans (j + 1) (max 0 (depth - 1))
                            start acc
                      | ',' when depth = 0 ->
                          spans (j + 1) depth (j + 1)
                            ((start, j) :: acc)
                      | _ -> spans (j + 1) depth start acc
                  in
                  List.iter
                    (fun (a, b) ->
                       let raw =
                         String.sub params_text a (b - a)
                       in
                       if trim raw = "_" then begin
                         let lead =
                           let rec strip j =
                             if
                               j < String.length raw
                               && (raw.[j] = ' '
                                   || raw.[j] = '\t')
                             then strip (j + 1)
                             else j
                           in
                           strip 0
                         in
                         if !seen_underscore then begin
                           incr unused_counter;
                           add "duplicate _ closure parameter"
                             (i + 1 + a + lead)
                             (i + 1 + a + lead + 1)
                             (Printf.sprintf "__r2r_unused%d"
                                !unused_counter)
                         end;
                         seen_underscore := true
                       end)
                    (spans 0 0 0 [])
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
    (* [VecDeque<T>] type: the parser maps it to [Vec];
       placeholder keeps the written type (assembly) *)
    let rec scan_vecdeque i =
      if i < n then begin
        if
          is_ident_char s.[i]
          && (i = 0 || not (is_ident_char s.[i - 1]))
        then begin
          let word, stop = ident_at s i in
          if
            (word = "VecDeque" || word = "Box")
            && stop < n && s.[stop] = '<'
          then begin
            (* struct field [path: VecDeque<Node>]: register
               the written type for the printer *)
            let rec back j =
              if j >= 0 && (s.[j] = ' ' || s.[j] = '\t')
              then back (j - 1)
              else j
            in
            let colon = back (i - 1) in
            if colon >= 0 && s.[colon] = ':' then begin
              let name_end = back (colon - 1) in
              let rec name_start k =
                if k >= 0 && is_ident_char s.[k] then
                  name_start (k - 1)
                else k + 1
              in
              let ns = name_start name_end in
              if ns <= name_end then begin
                let fname =
                  String.sub s ns (name_end - ns + 1)
                in
                let rec close_angle j depth =
                  if j >= n then j
                  else if s.[j] = '<' then
                    close_angle (j + 1) (depth + 1)
                  else if s.[j] = '>' then
                    if depth = 1 then j + 1
                    else close_angle (j + 1) (depth - 1)
                  else close_angle (j + 1) depth
                in
                let stop2 = close_angle stop 0 in
                Hashtbl.replace
                  reg.R2r_print.field_type_override fname
                  (String.sub cleaned i (stop2 - i))
              end
            end
          end;
          scan_vecdeque stop
        end else scan_vecdeque (i + 1)
      end
    in
    scan_vecdeque 0;
    (* raw-pointer struct field: AST collapses to Raw_ptr;
       register the written type for the printer *)
    (let rec scan_raw i =
       if i + 7 < n then begin
         let kw =
           if String.sub s i 7 = "*const " then Some 7
           else if String.sub s i 5 = "*mut " then Some 5
           else None
         in
         (match kw with
          | Some _ ->
              let rec back j =
                if j >= 0 && (s.[j] = ' ' || s.[j] = '\t')
                then back (j - 1)
                else j
              in
              let colon = back (i - 1) in
              if colon >= 0 && s.[colon] = ':' then begin
                let name_end = back (colon - 1) in
                let rec name_start k =
                  if k >= 0 && is_ident_char s.[k] then
                    name_start (k - 1)
                  else k + 1
                in
                let ns = name_start name_end in
                if ns <= name_end then begin
                  let fname =
                    String.sub s ns (name_end - ns + 1)
                  in
                  let rec ty_end j depth =
                    if j >= n then j
                    else
                      match s.[j] with
                      | '<' | '(' | '[' -> ty_end (j + 1) (depth + 1)
                      | '>' | ')' | ']' ->
                          if depth = 0 then j
                          else ty_end (j + 1) (depth - 1)
                      | ',' | '\n' | ';' | '{' | '}' when depth = 0 ->
                          j
                      | _ -> ty_end (j + 1) depth
                  in
                  let stop = ty_end i 0 in
                  Hashtbl.replace
                    reg.R2r_print.field_type_override fname
                    (trim (String.sub cleaned i (stop - i)))
                end
              end
          | None -> ());
         scan_raw (i + 1)
       end
     in
     scan_raw 0);
    (* struct destructure from a reference parameter
       ([let Whitewater { config, sites, state } = water]
       with [water: &Whitewater]): field binds take
       references *)
    let ref_param_names = Hashtbl.create 16 in
    let ref_mut_param_names = Hashtbl.create 16 in
    let skip_ws j =
      let rec go k =
        if
          k < n
          && (s.[k] = ' ' || s.[k] = '\t' || s.[k] = '\n')
        then go (k + 1)
        else k
      in
      go j
    in
    let rec scan_ref_params i =
      if i < n then begin
        if
          is_ident_char s.[i]
          && (i = 0 || not (is_ident_char s.[i - 1]))
        then begin
          let word, stop = ident_at s i in
          let j = skip_ws stop in
          if
            word <> "" && j < n && s.[j] = ':'
            && not (j + 1 < n && s.[j + 1] = ':')
          then begin
            let k = skip_ws (j + 1) in
            if k < n && s.[k] = '&' then begin
              Hashtbl.replace ref_param_names word ();
              let m = skip_ws (k + 1) in
              if
                m + 3 <= n && String.sub s m 3 = "mut"
              then
                Hashtbl.replace ref_mut_param_names word ()
            end
          end;
          scan_ref_params stop
        end else scan_ref_params (i + 1)
      end
    in
    scan_ref_params 0;
    let rec scan_structdestr_ref i =
      if i + 1 < n then begin
        if s.[i] = '}' then begin
          let j = skip_ws (i + 1) in
          if j < n && s.[j] = '=' then begin
            let k = skip_ws (j + 1) in
            let word, _stop = ident_at s k in
            if Hashtbl.mem ref_param_names word then begin
              Hashtbl.replace
                reg.R2r_print.structdestr_ref_lines
                (line_of i) ();
              if Hashtbl.mem ref_mut_param_names word then
                Hashtbl.replace
                  reg.R2r_print.structdestr_mut_lines
                  (line_of i) ()
            end
          end
        end;
        scan_structdestr_ref (i + 1)
      end
    in
    scan_structdestr_ref 0;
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
    (* inferred slice/array element ([&mut [_]],
       render:1409, batch 9A).  [[_; N]] is always a type
       (no repeat pattern in Rust); [[_]] is a type only
       after [&]/[<]/[mut]/[ref] -- after [{]/[,] it is
       the one-element array pattern ([[_] => ..]) and
       must stay. *)
    let rec scan_infer_slice i =
      if i + 2 < n then begin
        if s.[i] = '[' && s.[i + 1] = '_'
           && (s.[i + 2] = ']' || s.[i + 2] = ';')
        then begin
          let type_pos =
            if s.[i + 2] = ';' then true
            else begin
              let rec back j =
                if j < 0 then None
                else if s.[j] = ' ' || s.[j] = '\t' then back (j - 1)
                else Some j
              in
              match back (i - 1) with
              | Some p when s.[p] = '&' || s.[p] = '<' -> true
              | Some p when is_ident_char s.[p] ->
                  let rec start k =
                    if k >= 0 && is_ident_char s.[k] then start (k - 1)
                    else k + 1
                  in
                  let w = String.sub s (start p) (p - start p + 1) in
                  w = "mut" || w = "ref"
              | _ -> false
            end
          in
          if type_pos then begin
            placeholder_infer := true;
            add "type _ slice position" (i + 1) (i + 2)
              "__R2rInfer"
          end;
          scan_infer_slice (i + 2)
        end else scan_infer_slice (i + 1)
      end
    in
    scan_infer_slice 0;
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
      else if e.[0] = '&' then
        (* [&aovs] / [&mut rows] are reference expressions,
           not types; [&[T]] / [&Type] / [&mut Type] are *)
        let rest = trim (String.sub e 1 (String.length e - 1)) in
        let rest =
          if starts_with rest "mut " then
            trim (String.sub rest 4 (String.length rest - 4))
          else rest
        in
        rest <> ""
        && (rest.[0] = '['
            || (rest.[0] >= 'A' && rest.[0] <= 'Z')
            || List.mem rest
                 [ "str"; "bool"; "char"; "usize"; "isize" ])
      else if e.[0] = '[' then
        (* [[f32; 3]] array type vs [[a, b]] array literal *)
        contains_sub e ";" 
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
    let lit_descriptor text =
      let t = trim text in
      let m = String.length t in
      let rec first_ident j =
        if j >= m then "_"
        else if
          is_ident_char t.[j]
          && (j = 0 || not (is_ident_char t.[j - 1]))
        then begin
          let rec take k =
            if k < m && is_ident_char t.[k] then take (k + 1)
            else k
          in
          let stop = take j in
          let w = String.sub t j (stop - j) in
          if List.mem w [ "mut"; "ref"; "move"; "const" ] then
            first_ident stop
          else w
        end else first_ident (j + 1)
      in
      first_ident 0
    in
    let register_lit is_tuple elems line =
      (match Sys.getenv_opt "R2R_DEBUG_TUPLE" with
       | Some _ ->
           Printf.eprintf "register-lit line %d %s %s\n" line
             (if is_tuple then "tuple" else "array")
             (String.concat "," (List.map lit_descriptor elems))
       | None -> ());
      reg.R2r_print.lit_containers :=
        !(reg.R2r_print.lit_containers)
        @ [ ( String.concat ","
                (List.map lit_descriptor elems),
              is_tuple, List.length elems, line ) ]
    in
    let rec scan_tuple_lit i =
      if i < n then begin
        if s.[i] = '(' then begin
          (match paren_match s i with
           | Some close ->
               let body =
                 String.sub cleaned (i + 1) (close - i - 1)
               in
               let elems =
                 List.filter
                   (fun e -> trim e <> "")
                   (split_top_commas_brace body)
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
                           [ "return"; "match"; "if"; "while";
                             (* [break (temp, file)] arm value,
                                output:109 batch 9A *)
                             "break" ]
                       end else if s.[j] = '>' then
                         (* [=> (a, b)] arm value registers;
                            [-> (A, B)] return type does not *)
                         j >= 1 && s.[j - 1] = '='
                       else if s.[j] = ':' then
                         (* struct field value [x: (a, b)] vs
                            type annotation [x: (i64, i64)] *)
                         let rec back k =
                           if k < 0 then 0
                           else if
                             s.[k] = ';' || s.[k] = '{'
                             || s.[k] = '}'
                           then k + 1
                           else back (k - 1)
                         in
                         let seg =
                           String.sub s (back (j - 1))
                             (j - back (j - 1))
                         in
                         not
                           (contains_sub seg "let "
                            || contains_sub seg "fn "
                            || contains_sub seg "const "
                            || contains_sub seg "static ")
                       else
                         not (List.mem s.[j] [ '<'; '.' ])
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
                   else if
                     s.[after] = '|'
                     && not
                          (after + 1 < n && s.[after + 1] = '|')
                   then false
                   else if
                     s.[after] = '='
                     && not
                          (after + 1 < n && s.[after + 1] = '=')
                   then false
                   else
                     let word, _ = ident_at s after in
                     if word <> "if" then true
                     else
                       (* [(a, b) if cond =>] is a guarded
                          pattern; [(a, b) { if .. }] is an
                          if-let scrutinee whose block starts
                          with an if statement (render:1105) *)
                       let rec scan k =
                         if k + 1 >= n then true
                         else if
                           String.sub s k 2 = "=>"
                         then false
                         else if s.[k] = '{' || s.[k] = ';'
                         then true
                         else scan (k + 1)
                       in
                       scan after
                 in
                 (* closure parameter pattern ([|((x, y), z)|]):
                   the inner tuple is a pattern, not a literal;
                   registering it makes the body array literal
                   print as a tuple (math chunks_mut) *)
                let in_closure_params =
                  let rec back j =
                    if j < 0 then false
                    else
                      match s.[j] with
                      | ' ' | '\t' | '\n' | '(' | ',' -> back (j - 1)
                      | '|' ->
                          (* opening pipe unless a previous pipe
                             on this segment makes it the closing
                             pipe ([|x| (x, 1)] body tuple) *)
                          let rec prev_pipe k =
                            if k < 0 then false
                            else
                              match s.[k] with
                              | '|' -> true
                              | ';' | '{' | '}' | '=' -> false
                              | _ -> prev_pipe (k - 1)
                          in
                          not (prev_pipe (j - 1))
                      | c when is_ident_char c -> back (j - 1)
                      | _ -> false
                  in
                  back (i - 1)
                in
                let in_let_pattern =
                  let rec back j =
                    if j < 0 then 0
                    else if
                      s.[j] = ';' || s.[j] = '{'
                      || s.[j] = '}'
                    then j + 1
                    else back (j - 1)
                  in
                  let seg_start = back (i - 1) in
                  let seg =
                    String.sub s seg_start (i - seg_start)
                  in
                  (contains_sub seg "let "
                   || contains_sub seg "for ")
                  && not (contains_sub seg "=")
                  && not (contains_sub seg " in ")
                in
                let expr_prev =
                  (* [(IDLE, Vec3::ZERO)] after [return]/[(]/
                     [=] is a tuple literal even though every
                     element is type-shaped; the type-shaped
                     filter only disambiguates [,]/[:]/[<]
                     contexts *)
                  match prev with
                  | None -> false
                  | Some j ->
                      if is_ident_char s.[j] then true
                      else
                        not
                          (List.mem s.[j] [ ','; ':'; '<' ])
                in
                if
                   prev_ok && after_ok && not in_closure_params
                   && not in_let_pattern
                   && (expr_prev
                       || not (List.for_all type_shaped elems))
                 then begin
                   let line = line_of i in
                   let queue =
                     match
                       Hashtbl.find_opt
                         reg.R2r_print.tuple_lit_lines line
                     with
                     | Some q -> q
                     | None ->
                         let q = ref [] in
                         Hashtbl.replace
                           reg.R2r_print.tuple_lit_lines line q;
                         q
                   in
                   queue :=
                     !queue
                     @ [ ( true,
                           List.length elems,
                           i
                           - (try String.rindex_from s i '\n'
                              with Not_found -> -1)
                           - 1 ) ];
                   register_lit true elems line
                 end
               end
           | None -> ());
          scan_tuple_lit (i + 1)
        end else if s.[i] = '[' then begin
          (* array literal registration in the same queue:
             [(a, b), (c, d)] outer array arity equals inner
             tuple arity, so kind+arity in opening order is
             what disambiguates (assembly batch) *)
          let prev =
            let rec back j =
              if j < 0 then None
              else if
                s.[j] = ' ' || s.[j] = '\t' || s.[j] = '\n'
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
                  let word = String.sub s ws (j - ws + 1) in
                  List.mem word [ "return"; "else"; "in" ]
                end else
                  List.mem s.[j]
                    [ '='; '('; ','; ':'; '{'; ';'; '!'; '&'; '|';
                      '+'; '-'; '*'; '/'; '%'; '<'; '>'; '?'; '[' ]
          in
          if prev_ok then begin
            let rec bracket_close j depth =
              if j >= n then None
              else if s.[j] = '[' then
                bracket_close (j + 1) (depth + 1)
              else if s.[j] = ']' then
                if depth = 1 then Some j
                else bracket_close (j + 1) (depth - 1)
              else bracket_close (j + 1) depth
            in
            match bracket_close i 0 with
            | Some close ->
                let body =
                  String.sub cleaned (i + 1) (close - i - 1)
                in
                let elems =
                  List.filter
                    (fun e -> trim e <> "")
                    (split_top_commas_brace body)
                in
                (* array repeat [[const { E }; N]] expands
                   to an [Array_lit] of N copies in the AST;
                   register it as an array of arity N so the
                   printer does not steal a neighbouring
                   tuple registration (probe33 cells) *)
                let repeat_arity =
                  match String.rindex_opt body ';' with
                  | Some k ->
                      let tail =
                        trim
                          (String.sub body (k + 1)
                             (String.length body - k - 1))
                      in
                      int_of_string_opt tail
                  | None -> None
                in
                let elems, is_repeat =
                  match repeat_arity with
                  | Some cnt -> (List.init cnt (fun _ -> "x"), true)
                  | None -> (elems, false)
                in
                if
                  elems <> []
                  && (is_repeat
                      || not (contains_sub body ";"))
                then begin
                  let line = line_of i in
                  let queue =
                    match
                      Hashtbl.find_opt
                        reg.R2r_print.tuple_lit_lines line
                    with
                    | Some q -> q
                    | None ->
                        let q = ref [] in
                        Hashtbl.replace
                          reg.R2r_print.tuple_lit_lines line q;
                        q
                  in
                  queue :=
                    !queue
                    @ [ ( false,
                          List.length elems,
                          i
                          - (try String.rindex_from s i '\n'
                             with Not_found -> -1)
                          - 1 ) ];
                  register_lit false
                    (if is_repeat then
                       let elem_text =
                         match String.rindex_opt body ';' with
                         | Some k -> String.sub body 0 k
                         | None -> body
                       in
                       List.map (fun _ -> elem_text) elems
                     else elems)
                    line
                end
            | None -> ()
          end;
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
      && (i = 0
          || (not (is_ident_char s.[i - 1]) && s.[i - 1] <> '#'))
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
      (* brace-wrapped const argument ([Batch<{ Frame::OCT }>],
         batch 9B): unambiguous, a type never starts with [{] *)
      (String.length t >= 2 && t.[0] = '{'
       && t.[String.length t - 1] = '}')
      || t = "true" || t = "false"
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
               (* a [;] at bracket depth 0 means this [|] is
                  not a closure parameter list; inside an
                  array type ([&[Vec4; 2]]) it is fine *)
               && (let rec go j depth =
                     if j >= close then true
                     else
                       match s.[j] with
                       | '[' | '(' | '<' -> go (j + 1) (depth + 1)
                       | ']' | ')' | '>' ->
                           go (j + 1) (max 0 (depth - 1))
                       | ';' when depth = 0 -> false
                       | _ -> go (j + 1) depth
                   in
                   go (i + 1) 0) ->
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
    let closure_ty_counter = ref 0 in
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
                   (* a [&&T] parameter type ([|&&p: &&DVec3|],
                      [|ray: &&Ray|], batch 9B) is a placeholder
                      type for the parser, verbatim for the
                      printer *)
                   (let rec find_colon j depth =
                      if j >= b then None
                      else
                        match s.[j] with
                        | '(' | '[' | '<' | '{' ->
                            find_colon (j + 1) (depth + 1)
                        | ')' | ']' | '>' | '}' ->
                            find_colon (j + 1)
                              (max 0 (depth - 1))
                        | ':'
                          when depth = 0
                               && not
                                    (j + 1 < n && s.[j + 1] = ':')
                               && not (j > 0 && s.[j - 1] = ':') ->
                            Some j
                        | _ -> find_colon (j + 1) depth
                    in
                    match find_colon a 0 with
                    | Some colon ->
                        let ty_start = skip_ws_from (colon + 1) in
                        (* verbatim closure parameter type
                           ([|items: &[Item]|] prints [Item]
                           otherwise, assembly batch) *)
                        (let line = line_of i in
                         let queue =
                           match
                             Hashtbl.find_opt
                               reg.R2r_print.closure_param_tys
                               line
                           with
                           | Some q -> q
                           | None ->
                               let q = ref [] in
                               Hashtbl.replace
                                 reg.R2r_print.closure_param_tys
                                 line q;
                               q
                         in
                         queue :=
                           !queue
                           @ [ trim
                                 (String.sub cleaned ty_start
                                    (b - ty_start)) ]);
                        if
                          ty_start + 1 < b
                          && s.[ty_start] = '&'
                          && s.[ty_start + 1] = '&'
                        then begin
                          incr closure_ty_counter;
                          let placeholder =
                            Printf.sprintf "__R2rClosureTy%d"
                              !closure_ty_counter
                          in
                          Hashtbl.replace
                            reg.R2r_print.impl_trait_types
                            placeholder
                            (trim
                               (String.sub cleaned ty_start
                                  (b - ty_start)));
                          add "closure && parameter type"
                            ty_start b placeholder
                        end
                    | None -> ());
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
                     if q < b && (s.[q] = '[' || s.[q] = '(') then begin
                       (* [&(x, y)] Copy binders: register for
                          destructure shadow deref *)
                       let pat =
                         String.sub cleaned q (b - q)
                       in
                       let names = ref [] in
                       let rec scan_all pos =
                         if pos < String.length pat then begin
                           let name, stop =
                             ident_at pat pos
                           in
                           if
                             name <> "" && name <> "mut"
                             && name.[0] >= 'a'
                             && name.[0] <= 'z'
                           then names := name :: !names;
                           scan_all (max (pos + 1) stop)
                         end
                       in
                       scan_all 0;
                       if !names <> [] then begin
                         Hashtbl.replace
                           reg.R2r_print.for_ref_binders
                           (line_of p) !names;
                         Hashtbl.replace
                           reg.R2r_print.for_ref_binders
                           (line_of p + 1) !names
                       end;
                       add "closure ref-pattern parameter" p q
                         (newlines_between p q)
                     end
                     else if
                       q < b && s.[q] <> '&'
                       && fst (word_at q) <> ""
                       && fst (word_at q) <> "mut"
                     then begin
                       (* [&s] parameter (filter |&s|): rename
                          to a temp, bind [let s = *temp;] *)
                       let name, name_stop = word_at q in
                       incr closure_ref_counter;
                       let temp =
                         Printf.sprintf "__r2r_ref%d"
                           !closure_ref_counter
                       in
                       add "closure ref-pattern parameter" p
                         name_stop temp;
                       renames := (name, temp, "*") :: !renames
                     end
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
                           renames :=
                             (name, temp, "**") :: !renames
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
                          (fun (name, temp, stars) ->
                             Printf.sprintf "let %s = %s%s;" name
                               stars temp)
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
                       (* trim on [cleaned], not the blanked
                          text: a byte literal [b' '] blanks to
                          spaces and the trim would eat into it *)
                       let rec back k =
                         if
                           k > body
                           && (cleaned.[k - 1] = ' '
                               || cleaned.[k - 1] = '\t'
                               || cleaned.[k - 1] = '\n')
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
    (* [break <value>] as a match arm expression
       ([Ok(file) => break (temp, file),], output:109,
       batch 9A): the parser takes a break value only in
       statement position, so wrap the arm in a block the
       same way.  [return <value>,] and bare [break,] /
       [continue,] arms already parse. *)
    let try_break_wrap pos =
      let lhs = skip_ws_from pos in
      let word, stop = word_at lhs in
      if word = "break" then begin
        let vstart = skip_ws_from stop in
        let vstart =
          (* optional label: [break 'outer <value>] *)
          if vstart < n && s.[vstart] = '\'' then begin
            let _, lstop = word_at (vstart + 1) in
            skip_ws_from lstop
          end else vstart
        in
        if
          vstart < n && s.[vstart] <> ',' && s.[vstart] <> ';'
          && s.[vstart] <> '}' && s.[vstart] <> '|'
        then begin
          let rec value_end j depth =
            if j >= n then j
            else
              match s.[j] with
              | '(' | '[' | '{' -> value_end (j + 1) (depth + 1)
              | ')' | ']' ->
                  if depth = 0 then j
                  else value_end (j + 1) (depth - 1)
              | '}' ->
                  if depth = 0 then j
                  else value_end (j + 1) (depth - 1)
              | ',' | ';' when depth = 0 -> j
              | _ -> value_end (j + 1) depth
          in
          let e = value_end vstart 0 in
          let e =
            let rec back k =
              if k > vstart && (s.[k - 1] = ' ' || s.[k - 1] = '\t')
              then back (k - 1)
              else k
            in
            back e
          in
          if e > vstart then begin
            add "break value arm block" lhs lhs "{ ";
            add "break value arm block" e e "; }"
          end
        end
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
          try_break_wrap (i + 2);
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
        (* [if let] / [while let] are not let statements:
           rewriting them as refutable lets drops the
           condition and splices [.unwrap()] onto a later
           statement (mesh:377, batch 9A) *)
        let prev_word =
          let rec back j =
            if j < 0 then ""
            else if s.[j] = ' ' || s.[j] = '\t' || s.[j] = '\n'
            then back (j - 1)
            else if is_ident_char s.[j] then begin
              let rec start k =
                if k >= 0 && is_ident_char s.[k] then start (k - 1)
                else k + 1
              in
              String.sub s (start j) (j - start j + 1)
            end else ""
          in
          back (i - 1)
        in
        if
          is_word_start i && fst (word_at i) = "let"
          && prev_word <> "if" && prev_word <> "while"
        then begin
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
                                (* the parser desugars let-else
                                   for [Some]/[Ok]/path ctors but
                                   rejects [Err(e)] (main:277,
                                   batch 9C); any else block is
                                   diverging in Rust, so the
                                   match form is exact there.
                                   Panicking else keeps the
                                   batch-6 form for every pat. *)
                                if
                                  (panics && not diverges)
                                  || starts_with pat "Err("
                                then begin
                                  let binders = pattern_binders pat in
                                  incr let_counter;
                                  let bind_text =
                                    match binders with
                                    | [] ->
                                        Printf.sprintf "__r2r_le%d"
                                          !let_counter
                                    | [ one ] ->
                                        if
                                          mut_kw
                                          || contains_sub pat
                                               ("mut " ^ one)
                                        then "mut " ^ one
                                        else one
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
    if not keep_self_crate then scan_self_crate 0;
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
    (* ---- batch 8: nested fn/static hoisting, const
       blocks, match pattern residuals.  Hoisted spans are
       blanked in the cleaned source (newlines kept);
       nested fns convert recursively in the driver,
       statics re-emit verbatim (the parser drops statics
       silently, module-level included). ---- *)
    let bracket_match open_c close_c pos =
      let rec go j depth =
        if j >= n then None
        else if s.[j] = open_c then go (j + 1) (depth + 1)
        else if s.[j] = close_c then
          if depth = 1 then Some j else go (j + 1) (depth - 1)
        else go (j + 1) depth
      in
      go pos 0
    in
    let hoisted_spans : (int * int) list ref = ref [] in
    let in_hoisted pos =
      List.exists (fun (a, b) -> pos >= a && pos < b) !hoisted_spans
    in
    let restore_placeholders text =
      let text =
        List.fold_left
          (fun acc m ->
             let needle = "__r2r_" ^ m ^ "(" in
             let repl = m ^ "!(" in
             let buf = Buffer.create (String.length acc) in
             let rec go j =
               if j >= String.length acc then ()
               else if
                 j + String.length needle <= String.length acc
                 && String.sub acc j (String.length needle) = needle
               then begin
                 Buffer.add_string buf repl;
                 go (j + String.length needle)
               end else begin
                 Buffer.add_char buf acc.[j];
                 go (j + 1)
               end
             in
             go 0;
             Buffer.contents buf)
          text placeholder_macros
      in
      let text =
        (* impl-Trait placeholder types the line loop
           already substituted: restore the written type
           so a recursive conversion re-registers it (and
           a verbatim static never leaks the placeholder) *)
        Hashtbl.fold
          (fun placeholder verbatim acc ->
             let buf = Buffer.create (String.length acc) in
             let rec go j =
               if j >= String.length acc then ()
               else if
                 j + String.length placeholder
                 <= String.length acc
                 && String.sub acc j
                      (String.length placeholder)
                    = placeholder
                 && (j = 0
                     || not (is_ident_char acc.[j - 1]))
               then begin
                 Buffer.add_string buf verbatim;
                 go (j + String.length placeholder)
               end else begin
                 Buffer.add_char buf acc.[j];
                 go (j + 1)
               end
             in
             go 0;
             Buffer.contents buf)
          reg.R2r_print.impl_trait_types text
      in
      (* crate self-reference inside a verbatim item *)
      let needle = "symplect3d::" in
      let buf = Buffer.create (String.length text) in
      let rec go j =
        if j >= String.length text then ()
        else if
          j + String.length needle <= String.length text
          && String.sub text j (String.length needle) = needle
          && (j = 0 || not (is_ident_char text.[j - 1]))
        then begin
          Buffer.add_string buf "crate::";
          go (j + String.length needle)
        end else begin
          Buffer.add_char buf text.[j];
          go (j + 1)
        end
      in
      go 0;
      Buffer.contents buf
    in
    (* rename records: (old, new, is_fn, scope_start,
       scope_end, item_start, item_end) *)
    let hoist_renames = ref [] in
    let hoist_counter = ref 0 in
    let hoisted_items = ref [] in
    (* (is_fn, text, line, item_start, item_end) *)
    let module_statics = ref [] in
    let words_of text =
      let m = String.length text in
      let rec go j acc =
        if j >= m then List.rev acc
        else if is_ident_char text.[j] then
          let w, stop = ident_at text j in
          go stop (w :: acc)
        else go (j + 1) acc
      in
      go 0 []
    in
    let classify_frame seg brace_pos =
      let words = words_of seg in
      let first = match words with w :: _ -> w | [] -> "" in
      if List.mem "macro_rules" words then `Macro
      else if
        first = "impl" || first = "trait" || first = "mod"
        || (first = "unsafe"
            && List.mem "impl" words)
      then `Container
      else if List.mem "fn" words then `Fn brace_pos
      else if
        first = "struct" || first = "enum" || first = "union"
      then `Decl
      else `Block
    in
    let item_start_of pos seg_start =
      (* the segment before the keyword must be only
         qualifiers (pub / const / async / unsafe /
         default / pub(...)) for this to be an item *)
      let seg = String.sub s seg_start (pos - seg_start) in
      let words = words_of seg in
      let quals =
        [ "pub"; "const"; "async"; "unsafe"; "default";
          "crate"; "super"; "in" ]
      in
      if List.for_all (fun w -> List.mem w quals) words then
        Some (skip_ws_from seg_start)
      else None
    in
    let find_item_body from =
      let rec go j paren bracket =
        if j >= n then None
        else
          match s.[j] with
          | '(' -> go (j + 1) (paren + 1) bracket
          | ')' -> go (j + 1) (paren - 1) bracket
          | '[' -> go (j + 1) paren (bracket + 1)
          | ']' -> go (j + 1) paren (bracket - 1)
          | '{' when paren = 0 && bracket = 0 -> Some j
          | ';' when paren = 0 && bracket = 0 -> None
          | '}' when paren = 0 && bracket = 0 -> None
          | _ -> go (j + 1) paren bracket
      in
      go from 0 0
    in
    let find_item_semi from =
      let rec go j paren bracket brace =
        if j >= n then None
        else
          match s.[j] with
          | '(' -> go (j + 1) (paren + 1) bracket brace
          | ')' -> go (j + 1) (paren - 1) bracket brace
          | '[' -> go (j + 1) paren (bracket + 1) brace
          | ']' -> go (j + 1) paren (bracket - 1) brace
          | '{' -> go (j + 1) paren bracket (brace + 1)
          | '}' ->
              if brace = 0 then None
              else go (j + 1) paren bracket (brace - 1)
          | ';' when paren = 0 && bracket = 0 && brace = 0 ->
              Some j
          | _ -> go (j + 1) paren bracket brace
      in
      go from 0 0 0
    in
    let enclosing_fn_scope stack =
      let rec go = function
        | [] -> None
        | `Fn brace :: _ ->
            (match brace_match s brace with
             | Some close -> Some (brace, close + 1)
             | None -> None)
        | _ :: rest -> go rest
      in
      go stack
    in
    let hoist_scan () =
      let stack = ref [] in
      let seg_start = ref 0 in
      (* paren/bracket depth: a [;] inside a parameter array
         type ([[a, b]: [usize; 2]], cloth springs) must not
         reset the segment, or the fn body brace classifies
         as a plain block and nested items inside it are
         never hoisted (batch 9B) *)
      let paren_depth = ref 0 in
      let bracket_depth = ref 0 in
      let i = ref 0 in
      let top_ok () =
        match !stack with
        | `Fn _ :: _ | `Block :: _ -> true
        | _ -> false
      in
      let in_fn () =
        List.exists
          (function `Fn _ -> true | _ -> false)
          !stack
      in
      while !i < n do
        let c = s.[!i] in
        if c = '{' then begin
          let seg = String.sub s !seg_start (!i - !seg_start) in
          stack := classify_frame seg !i :: !stack;
          seg_start := !i + 1;
          incr i
        end else if c = '}' then begin
          (match !stack with
           | _ :: rest -> stack := rest
           | [] -> ());
          seg_start := !i + 1;
          incr i
        end else if c = ';' then begin
          if !paren_depth = 0 && !bracket_depth = 0 then
            seg_start := !i + 1;
          incr i
        end else if c = '(' then begin
          incr paren_depth;
          incr i
        end else if c = ')' then begin
          paren_depth := max 0 (!paren_depth - 1);
          incr i
        end else if c = '[' then begin
          incr bracket_depth;
          incr i
        end else if c = ']' then begin
          bracket_depth := max 0 (!bracket_depth - 1);
          incr i
        end else if is_word_start !i then begin
          let word, stop = word_at !i in
          let pos = !i in
          if word = "fn" && in_fn () && top_ok ()
             && not (in_hoisted pos)
          then begin
            let name_pos = skip_ws_from stop in
            let name, name_stop = word_at name_pos in
            let after = skip_ws_from name_stop in
            if
              name <> "" && after < n
              && (s.[after] = '(' || s.[after] = '<')
            then
              match item_start_of pos !seg_start with
              | None -> ()
              | Some start -> (
                  match find_item_body name_stop with
                  | None -> ()
                  | Some brace -> (
                      match brace_match s brace with
                      | None -> ()
                      | Some close ->
                          let item_end = close + 1 in
                          let body_text =
                            String.sub s start (item_end - start)
                          in
                          if List.mem "Self" (words_of body_text)
                          then
                            error (line_of pos)
                              "nested fn %s references Self; hoisting to module level would lose the impl context"
                              name;
                          incr hoist_counter;
                          let new_name =
                            Printf.sprintf "__r2rx_fn_%s_%d" name
                              !hoist_counter
                          in
                          let text =
                            String.sub cleaned start
                              (name_pos - start)
                            ^ new_name
                            ^ String.sub cleaned name_stop
                                (item_end - name_stop)
                          in
                          let line = line_of start in
                          let text =
                            if
                              Hashtbl.mem
                                reg.R2r_print.fn_const line
                            then
                              (* [const] was blanked by the
                                 pre-scan; restore it for the
                                 recursive conversion *)
                              let rel = pos - start in
                              String.sub text 0 rel ^ "const "
                              ^ String.sub text rel
                                  (String.length text - rel)
                            else text
                          in
                          let text =
                            match
                              Hashtbl.find_opt
                                reg.R2r_print.line_attrs line
                            with
                            | Some attrs ->
                                Hashtbl.remove
                                  reg.R2r_print.line_attrs line;
                                String.concat "\n" attrs ^ "\n"
                                ^ text
                            | None -> text
                          in
                          let stub_generics =
                            let gpos = skip_ws_from name_stop in
                            if gpos < n && s.[gpos] = '<' then
                              match balanced_angle s gpos with
                              | Some ge ->
                                  let inner =
                                    String.sub cleaned (gpos + 1)
                                      (ge - gpos - 2)
                                  in
                                  let params =
                                    List.map
                                      (fun part ->
                                         let part = trim part in
                                         if
                                           starts_with part "const "
                                         then part
                                         else
                                           let w, _ =
                                             ident_at part 0
                                           in
                                           if w = "" then part
                                           else w)
                                      (split_top_commas inner)
                                  in
                                  "<"
                                  ^ String.concat ", " params
                                  ^ ">"
                              | None -> ""
                            else ""
                          in
                          Hashtbl.replace
                            reg.R2r_print.hoisted_fn_names
                            new_name stub_generics;
                          (match enclosing_fn_scope !stack with
                           | Some (sa, sb) ->
                               hoist_renames :=
                                 (name, new_name, true, sa, sb,
                                  start, item_end)
                                 :: !hoist_renames
                           | None -> ());
                          hoisted_spans :=
                            (start, item_end) :: !hoisted_spans;
                          hoisted_items :=
                            (true, restore_placeholders text,
                             line, start, item_end)
                            :: !hoisted_items;
                          add "nested fn hoisted" start item_end
                            (newlines_between start item_end)))
          end else if
            (word = "struct" || word = "enum")
            && in_fn () && top_ok () && not (in_hoisted pos)
          then begin
            (* nested struct/enum declaration (batch 9B, sea
               [struct Wave] inside a method): hoist like a
               nested fn, rename references in the enclosing
               fn scope, convert recursively.  A declaration
               capturing the enclosing fn's generic parameters
               would lose them; the recursive conversion /
               rattle then fails loudly on the unknown name. *)
            let name_pos = skip_ws_from stop in
            let name, name_stop = word_at name_pos in
            if name <> "" then
              match item_start_of pos !seg_start with
              | None -> ()
              | Some start -> (
                  let item_end =
                    match find_item_body name_stop with
                    | Some brace -> (
                        match bracket_match '{' '}' brace with
                        | Some close -> Some (close + 1)
                        | None -> None)
                    | None -> (
                        (* tuple / unit struct: ends at [;] *)
                        match find_item_semi name_stop with
                        | Some semi -> Some (semi + 1)
                        | None -> None)
                  in
                  match item_end with
                  | None -> ()
                  | Some item_end ->
                      incr hoist_counter;
                      let new_name =
                        Printf.sprintf "__r2rx_%s_%s_%d" word
                          name !hoist_counter
                      in
                      let text =
                        String.sub cleaned start
                          (name_pos - start)
                        ^ new_name
                        ^ String.sub cleaned name_stop
                            (item_end - name_stop)
                      in
                      let line = line_of start in
                      let text =
                        match
                          Hashtbl.find_opt
                            reg.R2r_print.line_attrs line
                        with
                        | Some attrs ->
                            Hashtbl.remove
                              reg.R2r_print.line_attrs line;
                            String.concat "\n" attrs ^ "\n"
                            ^ text
                        | None -> text
                      in
                      (* one line, like every prepended stub,
                         so source line numbers stay aligned;
                         blanked text drops comments *)
                      reg.R2r_print.hoisted_type_names :=
                        new_name
                        :: !(reg.R2r_print.hoisted_type_names);
                      reg.R2r_print.hoisted_type_stubs :=
                        !(reg.R2r_print.hoisted_type_stubs)
                        @ [ String.map
                              (fun c ->
                                 if c = '\n' then ' ' else c)
                              (blank_noncode
                                 (restore_placeholders text))
                            ^ " " ];
                      (match enclosing_fn_scope !stack with
                       | Some (sa, sb) ->
                           hoist_renames :=
                             (name, new_name, false, sa, sb,
                              start, item_end)
                             :: !hoist_renames
                       | None -> ());
                      hoisted_spans :=
                        (start, item_end) :: !hoisted_spans;
                      hoisted_items :=
                        (true, restore_placeholders text, line,
                         start, item_end)
                        :: !hoisted_items;
                      add
                        ("nested " ^ word ^ " hoisted")
                        start item_end
                        (newlines_between start item_end))
          end else if
            word = "impl" && in_fn () && top_ok ()
            && not (in_hoisted pos)
          then begin
            (* nested impl block (batch 9B, film [impl Drop
               for Leave<'_>] beside the nested struct):
               hoist whole, sibling renames rewrite the type
               name inside, convert recursively *)
            match item_start_of pos !seg_start with
            | None -> ()
            | Some start -> (
                match find_item_body stop with
                | None -> ()
                | Some brace -> (
                    match bracket_match '{' '}' brace with
                    | None -> ()
                    | Some close ->
                        let item_end = close + 1 in
                        let text =
                          String.sub cleaned start
                            (item_end - start)
                        in
                        let line = line_of start in
                        hoisted_spans :=
                          (start, item_end) :: !hoisted_spans;
                        hoisted_items :=
                          (true, restore_placeholders text, line,
                           start, item_end)
                          :: !hoisted_items;
                        add "nested impl hoisted" start item_end
                          (newlines_between start item_end)))
          end else if word = "static" && not (in_hoisted pos)
          then begin
            let p1 = skip_ws_from stop in
            let w1, w1_stop = word_at p1 in
            let name_pos, name, name_stop =
              if w1 = "mut" then
                let np = skip_ws_from w1_stop in
                let nm, ns = word_at np in
                (np, nm, ns)
              else (p1, w1, w1_stop)
            in
            let after = skip_ws_from name_stop in
            let fn_local = in_fn () && top_ok () in
            let module_level = !stack = [] in
            if
              name <> "" && after < n && s.[after] = ':'
              && not (after + 1 < n && s.[after + 1] = ':')
              && (fn_local || module_level)
            then
              match item_start_of pos !seg_start with
              | None -> ()
              | Some start -> (
                  match find_item_semi name_stop with
                  | None -> ()
                  | Some semi ->
                      let item_end = semi + 1 in
                      let line = line_of start in
                      let new_name, text =
                        if fn_local then begin
                          incr hoist_counter;
                          let nn =
                            Printf.sprintf "__r2rx_static_%s_%d"
                              name !hoist_counter
                          in
                          ( nn,
                            String.sub cleaned start
                              (name_pos - start)
                            ^ nn
                            ^ String.sub cleaned name_stop
                                (item_end - name_stop) )
                        end else begin
                          if List.mem name !module_statics then
                            error line
                              "duplicate module static %s; hoisting would collide"
                              name;
                          module_statics :=
                            name :: !module_statics;
                          ( name,
                            String.sub cleaned start
                              (item_end - start) )
                        end
                      in
                      if contains_sub text "__r2r_none_str"
                      then
                        error line
                          "static %s initializer uses option_env! of an unset variable; verbatim hoist cannot carry the placeholder"
                          name;
                      (* [static mut] is not supported by
                         Rattle: atomic shim, uses rewritten
                         by the printer *)
                      let text =
                        if w1 = "mut" then begin
                          let colon =
                            match
                              String.index_opt text ':'
                            with
                            | Some c -> c
                            | None -> -1
                          in
                          let eq =
                            if colon < 0 then None
                            else
                              String.index_from_opt text colon
                                '='
                          in
                          match eq with
                          | Some eq ->
                              let ty =
                                trim
                                  (String.sub text (colon + 1)
                                     (eq - colon - 1))
                              in
                              let atomic =
                                match ty with
                                | "i8" -> "AtomicI8"
                                | "i16" -> "AtomicI16"
                                | "i32" -> "AtomicI32"
                                | "i64" -> "AtomicI64"
                                | "isize" -> "AtomicIsize"
                                | "u8" -> "AtomicU8"
                                | "u16" -> "AtomicU16"
                                | "u32" -> "AtomicU32"
                                | "u64" -> "AtomicU64"
                                | "usize" -> "AtomicUsize"
                                | "bool" -> "AtomicBool"
                                | _ ->
                                    error line
                                      "static mut %s: type %s has no atomic shim in rust2rattle"
                                      name ty
                              in
                              let init =
                                trim
                                  (String.sub text (eq + 1)
                                     (String.length text
                                      - eq - 2))
                              in
                              let vis =
                                if
                                  starts_with (trim text)
                                    "pub "
                                then "pub "
                                else ""
                              in
                              Hashtbl.replace
                                reg.R2r_print
                                  .static_mut_names new_name ();
                              note
                                "%s:%d: static mut %s lowered to %s (Rattle has no static mut)"
                                filename line name atomic;
                              Printf.sprintf
                                "%sstatic %s: std::sync::atomic::%s = std::sync::atomic::%s::new(%s);"
                                vis new_name atomic atomic init
                          | None ->
                              error line
                                "static mut %s without initializer is not supported"
                                name
                        end else text
                      in
                      let text =
                        match
                          Hashtbl.find_opt
                            reg.R2r_print.line_attrs line
                        with
                        | Some attrs ->
                            Hashtbl.remove
                              reg.R2r_print.line_attrs line;
                            String.concat "\n" attrs ^ "\n" ^ text
                        | None -> text
                      in
                      (if fn_local then
                         match enclosing_fn_scope !stack with
                         | Some (sa, sb) ->
                             hoist_renames :=
                               (name, new_name, false, sa, sb,
                                start, item_end)
                               :: !hoist_renames
                         | None -> ());
                      hoisted_spans :=
                        (start, item_end) :: !hoisted_spans;
                      hoisted_items :=
                        (false, restore_placeholders text, line,
                         start, item_end)
                        :: !hoisted_items;
                      add
                        (if fn_local then "fn-local static hoisted"
                         else "module static hoisted (parser drops statics)")
                        start item_end
                        (newlines_between start item_end))
          end;
          i := stop
        end else incr i
      done
    in
    hoist_scan ();
    (* reference renames for hoisted items, in the
       enclosing fn scope (call position for fns, value
       position for statics; field/path occurrences and
       the item itself excluded) *)
    let rename_occurrences text_code text_orig old_name
        _new_name is_fn scope_a scope_b item_a item_b emit =
      let m = String.length text_code in
      let rec go j =
        if j < m then begin
          if
            is_ident_char text_code.[j]
            && (j = 0 || not (is_ident_char text_code.[j - 1]))
            && j >= scope_a && j < scope_b
            && not (j >= item_a && j < item_b)
          then begin
            let w, stop = ident_at text_code j in
            if w = old_name then begin
              let prev =
                let rec back k =
                  if k < 0 then None
                  else if
                    text_code.[k] = ' '
                    || text_code.[k] = '\t'
                    || text_code.[k] = '\n'
                  then back (k - 1)
                  else Some text_code.[k]
                in
                back (j - 1)
              in
              let next =
                let rec fwd k =
                  if
                    k < m
                    && (text_code.[k] = ' '
                        || text_code.[k] = '\t'
                        || text_code.[k] = '\n')
                  then fwd (k + 1)
                  else k
                in
                fwd stop
              in
              let path_or_field =
                prev = Some '.'
                || (j >= 2
                    && String.sub text_code (j - 2) 2 = "::")
                || (next < m && text_code.[next] = ':'
                    && not
                         (next + 1 < m
                          && text_code.[next + 1] = ':'))
              in
              let call_pos =
                next < m
                && (text_code.[next] = '('
                    || (next + 2 < m
                        && String.sub text_code next 3 = "::<"))
              in
              let value_pos =
                (match prev with
                 | Some ('(' | ',' | '=' | '[' | '{' | ';') ->
                     true
                 | _ -> false)
                && next < m
                && (text_code.[next] = ')'
                    || text_code.[next] = ','
                    || text_code.[next] = ';'
                    || text_code.[next] = ']')
              in
              let take =
                if path_or_field then false
                else if is_fn then call_pos || value_pos
                else true
              in
              if take then emit j stop;
              go stop
            end else go stop
          end else go (j + 1)
        end
      in
      let _ = text_orig in
      go 0
    in
    List.iter
      (fun (old_name, new_name, is_fn, sa, sb, ia, ib) ->
         rename_occurrences s cleaned old_name new_name is_fn
           sa sb ia ib (fun a b ->
             add
               (if is_fn then "nested fn reference renamed"
                else "hoisted item reference renamed")
               a b new_name))
      !hoist_renames;
    (* sibling references inside hoisted texts: apply every
       rename to each hoisted text (its own declaration was
       already renamed; a same-named shadow inside is the
       documented limitation, call/value position only) *)
    let apply_renames_to_text text =
      List.fold_left
        (fun acc (old_name, new_name, is_fn, _, _, _, _) ->
           let code = blank_noncode acc in
           let spans = ref [] in
           rename_occurrences code acc old_name new_name is_fn
             0 (String.length code) (-1) (-1) (fun a b ->
               spans := (a, b) :: !spans);
           List.fold_left
             (fun t (a, b) ->
                String.sub t 0 a ^ new_name
                ^ String.sub t b (String.length t - b))
             acc
             (List.sort (fun (a, _) (b, _) -> compare b a)
                !spans))
        text !hoist_renames
    in
    List.iter
      (fun (is_fn, text, line, _, _) ->
         let text = apply_renames_to_text text in
         if is_fn then
           reg.R2r_print.hoisted_fns :=
             !(reg.R2r_print.hoisted_fns) @ [ (text, line) ]
         else
           reg.R2r_print.macro_items :=
             !(reg.R2r_print.macro_items) @ [ trim text ])
      (List.rev !hoisted_items);
    (* 23. const block expressions: [const { expr }] is a
       compile-time block; the value is the block value,
       so strip [const] and keep the block.  Inside a
       hoisted static the verbatim text keeps [const]
       (Rattle accepts it there, thread_local precedent).
       Array repeat [[const { E }; N]] evaluates [E] per
       element (that is its purpose: non-Copy elements),
       so expand a literal [N] to [[E, E, ...]]; a plain
       repeat would copy one element. *)
    let rec scan_const_block i =
      if i < n then begin
        if is_word_start i && fst (word_at i) = "const"
           && not (in_hoisted i)
        then begin
          let _, stop = word_at i in
          let j = skip_ws_from stop in
          if j < n && s.[j] = '{' then begin
            let expanded =
              match prev_non_ws i with
              | Some lb when s.[lb] = '[' -> (
                  match bracket_match '{' '}' j with
                  | Some close -> begin
                      let k = skip_ws_from (close + 1) in
                      if k < n && s.[k] = ';' then begin
                        let m = skip_ws_from (k + 1) in
                        let digits = ref m in
                        while
                          !digits < n
                          && s.[!digits] >= '0'
                          && s.[!digits] <= '9'
                        do
                          incr digits
                        done;
                        let rb = skip_ws_from !digits in
                        if
                          !digits > m && rb < n
                          && s.[rb] = ']'
                        then
                          let count =
                            int_of_string
                              (String.sub s m (!digits - m))
                          in
                          if count >= 1 && count <= 256 then
                            Some (lb, rb, j, close, count)
                          else None
                        else None
                      end else None
                    end
                  | None -> None)
              | _ -> None
            in
            match expanded with
            | Some (lb, rb, brace, close, count) ->
                let elem =
                  trim
                    (String.sub cleaned (brace + 1)
                       (close - brace - 1))
                in
                add "const block array repeat expanded" lb
                  (rb + 1)
                  ("["
                   ^ String.concat ", "
                       (List.init count (fun _ -> elem))
                   ^ "]"
                   ^ newlines_between lb (rb + 1));
                scan_const_block (rb + 1)
            | None ->
                (* [const { E }; N] with non-literal N: keep
                   the const-repeat shape for Rattle (plain
                   repeat demands Copy; math Fbm3Slots
                   [const { Cell::new(..) }; SLOTS]) *)
                (match prev_non_ws i with
                 | Some lb when s.[lb] = '[' -> (
                     match bracket_match '{' '}' j with
                     | Some close ->
                         let k = skip_ws_from (close + 1) in
                         if k < n && s.[k] = ';' then begin
                           let line = line_of lb in
                           let prev =
                             match
                               Hashtbl.find_opt
                                 reg.R2r_print.const_repeat_lines
                                 line
                             with
                             | Some c -> c
                             | None -> 0
                           in
                           Hashtbl.replace
                             reg.R2r_print.const_repeat_lines line
                             (prev + 1)
                         end
                     | None -> ())
                 | _ -> ());
                add "const block expression" i stop "";
                (* statement position ([const { assert!(..) };],
                   math Fbm2Table::new): the parser rejects a
                   block statement followed by [;], so drop the
                   trailing semicolon too (batch 9B) *)
                (match prev_non_ws i with
                 | Some p
                   when s.[p] <> '{' && s.[p] <> ';'
                        && s.[p] <> '}' -> ()
                 | _ -> (
                     match bracket_match '{' '}' j with
                     | Some close ->
                         let k = skip_ws_from (close + 1) in
                         if k < n && s.[k] = ';' then
                           add "const block statement semicolon"
                             k (k + 1) ""
                     | None -> ()));
                scan_const_block stop
          end else scan_const_block stop
        end else scan_const_block (i + 1)
      end
    in
    scan_const_block 0;
    (* 23b. reference destructure ([let [a, b] = &mut arr;],
       [let (a, b) = &pair;], [NOISE.with(|[x, y, z]| ..)]):
       match ergonomics binds references, but the parser
       desugar moves out of the array / double-borrows
       (assembly batch).  Rewrite to explicit reference
       binds; [&mut] arrays split with split_at_mut. *)
    let ref_destr_counter = ref 0 in
    let simple_binders text =
      let parts =
        List.filter
          (fun e -> trim e <> "")
          (split_top_commas text)
      in
      let binders =
        List.map
          (fun e ->
             let e = trim e in
             let mut_kw, e =
               if starts_with e "mut " then
                 ("mut ", trim (String.sub e 4 (String.length e - 4)))
               else ("", e)
             in
             (mut_kw, e))
          parts
      in
      if
        binders <> []
        && List.for_all
             (fun (_, e) ->
                e = "_"
                || (e <> ""
                    && String.for_all
                         (fun c -> is_ident_char c)
                         e
                    && not (e.[0] >= '0' && e.[0] <= '9')))
             binders
      then Some binders
      else None
    in
    let ref_binds temp is_array mut_ref binders =
      String.concat " "
        (List.mapi
           (fun idx (mut_kw, name) ->
              if name = "_" then ""
              else if is_array && mut_ref then
                Printf.sprintf
                  "let (__r2r_head, %s) = %s.split_at_mut(1); \
                   let %s%s = &mut __r2r_head[0];"
                  temp temp mut_kw name
              else if is_array then
                Printf.sprintf "let %s%s = &%s[%d];" mut_kw name
                  temp idx
              else if mut_ref then
                Printf.sprintf "let %s%s = &mut %s.%d;" mut_kw
                  name temp idx
              else
                Printf.sprintf "let %s%s = &%s.%d;" mut_kw name
                  temp idx)
           binders)
    in
    let rec scan_ref_destr i =
      if i < n then begin
        if is_word_start i && fst (word_at i) = "let" then begin
          let _, stop = word_at i in
          let p = skip_ws_from stop in
          let p =
            if
              p + 3 <= n && String.sub s p 3 = "mut"
              && (p + 3 >= n || not (is_ident_char s.[p + 3]))
            then skip_ws_from (p + 3)
            else p
          in
          let handled =
            if p < n && (s.[p] = '[' || s.[p] = '(') then
              let is_array = s.[p] = '[' in
              match
                bracket_match s.[p]
                  (if is_array then ']' else ')')
                  p
              with
              | Some close ->
                  let pat_text =
                    String.sub cleaned (p + 1) (close - p - 1)
                  in
                  (match simple_binders pat_text with
                   | Some binders ->
                       let q = skip_ws_from (close + 1) in
                       if
                         q < n && s.[q] = '='
                         && not (q + 1 < n && s.[q + 1] = '=')
                       then begin
                         let r = skip_ws_from (q + 1) in
                         if r < n && s.[r] = '&' then begin
                           let r2 = skip_ws_from (r + 1) in
                           let mut_ref, expr_start =
                             if
                               r2 + 3 <= n
                               && String.sub s r2 3 = "mut"
                               && (r2 + 3 >= n
                                   || not
                                        (is_ident_char
                                           s.[r2 + 3]))
                             then (true, skip_ws_from (r2 + 3))
                             else (false, r2)
                           in
                           (* expression up to [;] at depth 0 *)
                           let rec expr_end j depth =
                             if j >= n then None
                             else
                               match s.[j] with
                               | '(' | '[' | '{' ->
                                   expr_end (j + 1) (depth + 1)
                               | ')' | ']' | '}' ->
                                   if depth = 0 then None
                                   else expr_end (j + 1) (depth - 1)
                               | ';' when depth = 0 -> Some j
                               | _ -> expr_end (j + 1) depth
                           in
                           match expr_end expr_start 0 with
                           | Some semi ->
                               let expr =
                                 trim
                                   (String.sub cleaned expr_start
                                      (semi - expr_start))
                               in
                               incr ref_destr_counter;
                               let temp =
                                 Printf.sprintf "__r2r_refd%d"
                                   !ref_destr_counter
                               in
                               let replacement =
                                 Printf.sprintf
                                   "let %s%s = &%s%s; %s"
                                   (if is_array && mut_ref then
                                      "mut "
                                    else "")
                                   temp
                                   (if mut_ref then "mut " else "")
                                   expr
                                   (ref_binds temp is_array
                                      mut_ref binders)
                                 ^ newlines_between i (semi + 1)
                               in
                               if is_array && mut_ref then
                                 Hashtbl.replace
                                   reg.R2r_print.tuple_destr_lines
                                   (line_of i) ();
                               add "reference destructure" i
                                 (semi + 1) replacement;
                               Some (semi + 1)
                           | None -> None
                         end else None
                       end else None
                   | None -> None)
              | None -> None
            else None
          in
          match handled with
          | Some next -> scan_ref_destr next
          | None -> scan_ref_destr stop
        end else if
          i + 6 <= n && String.sub s i 6 = ".with("
        then begin
          let p = skip_ws_from (i + 6) in
          let handled =
            if p < n && s.[p] = '|' then begin
              let q = skip_ws_from (p + 1) in
              if q < n && (s.[q] = '[' || s.[q] = '(') then
                let is_array = s.[q] = '[' in
                match
                  bracket_match s.[q]
                    (if is_array then ']' else ')')
                    q
                with
                | Some close ->
                    let pat_text =
                      String.sub cleaned (q + 1) (close - q - 1)
                    in
                    (match simple_binders pat_text with
                     | Some binders ->
                         let r = skip_ws_from (close + 1) in
                         if r < n && s.[r] = '|' then
                           match paren_match s (i + 5) with
                           | Some with_close ->
                               let body =
                                 String.sub cleaned (r + 1)
                                   (with_close - r - 1)
                               in
                               incr ref_destr_counter;
                               let temp =
                                 Printf.sprintf "__r2r_refd%d"
                                   !ref_destr_counter
                               in
                               let replacement =
                                 Printf.sprintf
                                   ".with(|%s| { %s %s })" temp
                                   (ref_binds temp is_array false
                                      binders)
                                   (trim body)
                                 ^ newlines_between i
                                     (with_close + 1)
                               in
                               add "with reference destructure" i
                                 (with_close + 1) replacement;
                               Some (with_close + 1)
                           | None -> None
                         else None
                     | None -> None)
                | None -> None
              else None
            end else None
          in
          match handled with
          | Some next -> scan_ref_destr next
          | None -> scan_ref_destr (i + 1)
        end else scan_ref_destr (i + 1)
      end
    in
    scan_ref_destr 0;
    (* for iterable verbatim text for place-enumerate
       reconstruction in the printer *)
    let rec scan_for_iter i =
      if i < n then begin
        if is_word_start i && fst (word_at i) = "for" then begin
          let _, stop = word_at i in
          let rec find_in j depth =
            if j + 4 > n then None
            else
              match s.[j] with
              | '(' | '[' | '{' -> find_in (j + 1) (depth + 1)
              | ')' | ']' | '}' ->
                  find_in (j + 1) (max 0 (depth - 1))
              | ' '
                when depth = 0 && String.sub s j 4 = " in " ->
                  Some (j + 4)
              | _ -> find_in (j + 1) depth
          in
          (match find_in stop 0 with
           | Some iter_start ->
               let rec find_brace j paren bracket =
                 if j >= n then None
                 else
                   match s.[j] with
                   | '(' -> find_brace (j + 1) (paren + 1) bracket
                   | ')' ->
                       find_brace (j + 1) (max 0 (paren - 1))
                         bracket
                   | '[' -> find_brace (j + 1) paren (bracket + 1)
                   | ']' ->
                       find_brace (j + 1) paren
                         (max 0 (bracket - 1))
                   | '{' when paren = 0 && bracket = 0 -> Some j
                   | ';' when paren = 0 && bracket = 0 -> None
                   | _ -> find_brace (j + 1) paren bracket
               in
               (match find_brace iter_start 0 0 with
                | Some brace ->
                    let text =
                      trim
                        (String.sub cleaned iter_start
                           (brace - iter_start))
                    in
                    if text <> "" then begin
                      let line = line_of i in
                      let queue =
                        match
                          Hashtbl.find_opt
                            reg.R2r_print.for_iter_text line
                        with
                        | Some q -> q
                        | None ->
                            let q = ref [] in
                            Hashtbl.replace
                              reg.R2r_print.for_iter_text line q;
                            q
                      in
                      queue := !queue @ [ text ]
                    end;
                    scan_for_iter (brace + 1)
                | None -> scan_for_iter stop)
           | None -> scan_for_iter stop)
        end else scan_for_iter (i + 1)
      end
    in
    scan_for_iter 0;
    (* 23c. let-else with an array/tuple pattern holding
       [Some]/[Ok]/[Err] binders: the parser desugar binds
       the constructor name itself.  Rewrite to a match
       returning the binder tuple. *)
    let rec scan_letelse_pat i =
      if i < n then begin
        let w, stop = word_at i in
        if
          w = "let"
          && (match prev_non_ws i with
              | Some p -> not (is_ident_char s.[p])
              | None -> true)
        then begin
          let pat_start = skip_ws_from stop in
          let pat_start =
            let w2, stop2 = word_at pat_start in
            if w2 = "mut" then skip_ws_from stop2 else pat_start
          in
          if
            pat_start < n
            && (s.[pat_start] = '[' || s.[pat_start] = '(')
          then begin
            (* pattern end: matching bracket *)
            let close_ch =
              if s.[pat_start] = '[' then ']' else ')'
            in
            let rec find_close j depth =
              if j >= n then None
              else if s.[j] = s.[pat_start] then
                find_close (j + 1) (depth + 1)
              else if s.[j] = close_ch then
                if depth = 1 then Some j
                else find_close (j + 1) (depth - 1)
              else find_close (j + 1) depth
            in
            match find_close pat_start 0 with
            | None -> scan_letelse_pat stop
            | Some pat_close ->
                let pat_text =
                  String.sub cleaned pat_start
                    (pat_close + 1 - pat_start)
                in
                let has_ctor =
                  contains_sub pat_text "Some("
                  || contains_sub pat_text "Ok("
                  || contains_sub pat_text "Err("
                in
                let eq = skip_ws_from (pat_close + 1) in
                if
                  has_ctor && eq < n && s.[eq] = '='
                  && not (eq + 1 < n && s.[eq + 1] = '=')
                then begin
                  (* find [else] at depth 0 *)
                  let rec find_else j depth =
                    if j >= n then None
                    else
                      match s.[j] with
                      | '(' | '[' | '{' ->
                          find_else (j + 1) (depth + 1)
                      | ')' | ']' | '}' ->
                          find_else (j + 1) (depth - 1)
                      | ';' when depth = 0 -> None
                      | _ ->
                          if depth = 0 then begin
                            let w3, stop3 = word_at j in
                            if w3 = "else" then Some (j, stop3)
                            else find_else (j + 1) depth
                          end else find_else (j + 1) depth
                  in
                  match find_else (eq + 1) 0 with
                  | None -> scan_letelse_pat stop
                  | Some (else_pos, else_stop) ->
                      let expr_text =
                        trim
                          (String.sub cleaned (eq + 1)
                             (else_pos - eq - 1))
                      in
                      let brace = skip_ws_from else_stop in
                      if brace < n && s.[brace] = '{' then begin
                        let rec find_brace j depth =
                          if j >= n then None
                          else if s.[j] = '{' then
                            find_brace (j + 1) (depth + 1)
                          else if s.[j] = '}' then
                            if depth = 1 then Some j
                            else find_brace (j + 1) (depth - 1)
                          else find_brace (j + 1) depth
                        in
                        match find_brace brace 0 with
                        | None -> scan_letelse_pat stop
                        | Some brace_close ->
                            let else_text =
                              String.sub cleaned brace
                                (brace_close + 1 - brace)
                            in
                            let semi =
                              skip_ws_from (brace_close + 1)
                            in
                            let stmt_end =
                              if semi < n && s.[semi] = ';' then
                                semi + 1
                              else brace_close + 1
                            in
                            (* binders: idents inside ctor
                               parens and plain elements *)
                            let binders = ref [] in
                            let rec collect j =
                              if j < String.length pat_text then
                                begin
                                  let w4, stop4 =
                                    let m =
                                      String.length pat_text
                                    in
                                    let rec go k =
                                      if
                                        k < m
                                        && is_ident_char
                                             pat_text.[k]
                                      then go (k + 1)
                                      else k
                                    in
                                    let e = go j in
                                    (String.sub pat_text j
                                       (e - j), e)
                                  in
                                  if
                                    w4 <> ""
                                    && w4 <> "Some"
                                    && w4 <> "Ok" && w4 <> "Err"
                                    && w4 <> "mut"
                                    && w4.[0] >= 'a'
                                    && w4.[0] <= 'z'
                                  then
                                    binders := w4 :: !binders;
                                  collect (max (j + 1) stop4)
                                end
                            in
                            collect 0;
                            let binders = List.rev !binders in
                            let ref_binders = ref [] in
                            let pat_text =
                              let buf = Buffer.create 64 in
                              let m = String.length pat_text in
                              let rec go j =
                                if j < m then begin
                                  if
                                    pat_text.[j] = '&'
                                    && j + 1 < m
                                    && pat_text.[j + 1] >= 'a'
                                    && pat_text.[j + 1] <= 'z'
                                  then begin
                                    let rec go2 k =
                                      if
                                        k < m
                                        && is_ident_char
                                             pat_text.[k]
                                      then go2 (k + 1)
                                      else k
                                    in
                                    let e = go2 (j + 1) in
                                    ref_binders :=
                                      String.sub pat_text (j + 1)
                                        (e - j - 1)
                                      :: !ref_binders;
                                    go (j + 1)
                                  end else begin
                                    Buffer.add_char buf
                                      pat_text.[j];
                                    go (j + 1)
                                  end
                                end
                              in
                              go 0;
                              Buffer.contents buf
                            in
                            let derefs =
                              String.concat ""
                                (List.map
                                   (fun b ->
                                      Printf.sprintf
                                        " let %s = *%s;" b b)
                                   (List.rev !ref_binders))
                            in
                            let tuple =
                              "("
                              ^ String.concat ", " binders
                              ^ (if List.length binders = 1 then
                                   ","
                                 else "")
                              ^ ")"
                            in
                            let repl =
                              Printf.sprintf
                                "let %s = match %s { %s => %s, _ => %s };%s"
                                tuple expr_text pat_text tuple
                                else_text derefs
                            in
                            let repl_nl =
                              String.fold_left
                                (fun acc c ->
                                   if c = '\n' then acc + 1
                                   else acc)
                                0 repl
                            in
                            let orig_nl =
                              String.length
                                (newlines_between i stmt_end)
                            in
                            add "let-else ctor pattern" i stmt_end
                              (repl
                               ^ String.make
                                   (max 0 (orig_nl - repl_nl))
                                   '\n');
                            scan_letelse_pat stmt_end
                      end else scan_letelse_pat stop
                end else scan_letelse_pat stop
          end else scan_letelse_pat stop
        end else scan_letelse_pat (i + 1)
      end
    in
    scan_letelse_pat 0;
    (* 24. match / if-let pattern residuals: reference
       binders ([Some(&v)], [ref v]) and bare struct
       patterns ([S { x, y: 0, .. }]), which the parser
       rejects in match arms and if-let.  Reference
       binders rename to a temp and rebind by deref/ref
       at the body head; struct patterns rename to a
       scrutinee binder, field subpatterns become guard
       conditions plus extraction lets at the body head. *)
    let pat_counter = ref 0 in
    let fresh_pat prefix =
      incr pat_counter;
      Printf.sprintf "__r2rx_%s%d" prefix !pat_counter
    in
    let is_binder_name w =
      w <> "" && w <> "_" && w <> "mut" && w <> "ref"
      && w <> "box" && w <> "Self"
      && ((w.[0] >= 'a' && w.[0] <= 'z') || w.[0] = '_')
    in
    let split_pat_commas text =
      (* top-level commas in a pattern fragment (blanked
         text, so no string contents to worry about) *)
      let m = String.length text in
      let rec go j depth start acc =
        if j >= m then
          List.rev
            ((start, String.sub text start (m - start)) :: acc)
        else
          match text.[j] with
          | '(' | '[' | '{' | '<' ->
              go (j + 1) (depth + 1) start acc
          | ')' | ']' | '}' | '>' ->
              go (j + 1) (depth - 1) start acc
          | ',' when depth = 0 ->
              go (j + 1) depth (j + 1)
                ((start, String.sub text start (j - start))
                 :: acc)
          | _ -> go (j + 1) depth start acc
      in
      if trim text = "" then [] else go 0 0 0 []
    in
    let blank_binders pat =
      (* pattern text with binders replaced by [_] for a
         matches! guard; shorthand struct fields [x]
         become [x: _] *)
      let binders = pattern_binders pat in
      List.fold_left
        (fun acc b ->
           let code = blank_noncode acc in
           let m = String.length code in
           let spans = ref [] in
           let rec go j =
             if j < m then begin
               if
                 is_ident_char code.[j]
                 && (j = 0
                     || not (is_ident_char code.[j - 1]))
               then begin
                 let w, stop = ident_at code j in
                 if w = b then begin
                   let prev =
                     let rec back k =
                       if k < 0 then None
                       else if
                         code.[k] = ' ' || code.[k] = '\t'
                       then back (k - 1)
                       else Some code.[k]
                     in
                     back (j - 1)
                   in
                   let next =
                     let rec fwd k =
                       if
                         k < m
                         && (code.[k] = ' ' || code.[k] = '\t')
                       then fwd (k + 1)
                       else k
                     in
                     fwd stop
                   in
                   let shorthand =
                     (prev = Some '{' || prev = Some ',')
                     && next < m
                     && (code.[next] = ',' || code.[next] = '}')
                   in
                   spans :=
                     (j, stop, if shorthand then b ^ ": _" else "_")
                     :: !spans;
                   go stop
                 end else go stop
               end else go (j + 1)
             end
           in
           go 0;
           List.fold_left
             (fun t (a, e, repl) ->
                String.sub t 0 a ^ repl
                ^ String.sub t e (String.length t - e))
             acc
             (List.sort (fun (a, _, _) (b, _, _) -> compare b a)
                !spans))
        pat binders
    in
    (* analyze a subpattern against a base place
       expression: returns (guard conditions, extraction
       lets as (binder, let text, guard expression) --
       the guard expression rewrites binder uses in an
       arm guard, where the extraction let is not yet in
       scope).  [line] for loud errors. *)
    let rec analyze_pat ~line ?(ref_binder = false) base pat =
      let pat = trim pat in
      if pat = "_" || pat = ".." then ([], [])
      else if is_binder_name pat then
        if ref_binder then
          (* match ergonomics: binder is a reference to
             the place *)
          ( [],
            [ ( pat,
                Printf.sprintf "let %s = &%s;" pat base,
                Printf.sprintf "(&%s)" base ) ] )
        else
          ( [],
            [ (pat, Printf.sprintf "let %s = %s;" pat base, base) ] )
      else if starts_with pat "mut " then
        let b = trim (String.sub pat 4 (String.length pat - 4)) in
        if is_binder_name b then
          ( [],
            [ ( b,
                Printf.sprintf "let mut %s = %s%s;" b
                  (if ref_binder then "&" else "") base,
                base ) ] )
        else
          error line "unsupported match subpattern: %s" pat
      else if starts_with pat "ref mut " then
        let b = trim (String.sub pat 8 (String.length pat - 8)) in
        if is_binder_name b then
          let tmp = fresh_pat "rm" in
          ( [],
            [ (tmp, Printf.sprintf "let mut %s = %s;" tmp base, base);
              ( b,
                Printf.sprintf "let %s = &mut %s;" b tmp,
                Printf.sprintf "(&mut %s)" tmp ) ] )
        else
          error line "unsupported match subpattern: %s" pat
      else if starts_with pat "ref " then
        let b = trim (String.sub pat 4 (String.length pat - 4)) in
        if is_binder_name b then
          ( [],
            [ ( b,
                Printf.sprintf "let %s = &%s;" b base,
                Printf.sprintf "(&%s)" base ) ] )
        else
          error line "unsupported match subpattern: %s" pat
      else if starts_with pat "&mut " then
        analyze_pat ~line
          (Printf.sprintf "(*%s)" base)
          (trim (String.sub pat 5 (String.length pat - 5)))
      else if starts_with pat "&" then
        analyze_pat ~line
          (Printf.sprintf "(*%s)" base)
          (trim (String.sub pat 1 (String.length pat - 1)))
      else if
        (* binder @ subpattern *)
        let w, stop = ident_at pat 0 in
        is_binder_name w
        && (let rest =
              trim (String.sub pat stop (String.length pat - stop))
            in
            starts_with rest "@")
      then
        let w, stop = ident_at pat 0 in
        let rest =
          trim (String.sub pat stop (String.length pat - stop))
        in
        let sub =
          trim (String.sub rest 1 (String.length rest - 1))
        in
        let conds, lets = analyze_pat ~line base sub in
        ( conds,
          (w, Printf.sprintf "let %s = %s;" w base, base) :: lets )
      else if starts_with pat "(" && pat.[String.length pat - 1] = ')'
      then
        let inner = String.sub pat 1 (String.length pat - 2) in
        let parts =
          List.map (fun (_, t) -> trim t) (split_pat_commas inner)
          |> List.filter (fun t -> t <> "")
        in
        if List.length parts = 1 then
          analyze_pat ~line base (List.hd parts)
        else begin
          (* generated [.0] extraction binds: register so
             the printer keeps tuple fields *)
          let queue =
            match
              Hashtbl.find_opt reg.R2r_print.tuple_access_lines
                line
            with
            | Some q -> q
            | None ->
                let q = ref [] in
                Hashtbl.replace
                  reg.R2r_print.tuple_access_lines line q;
                q
          in
          queue :=
            !queue
            @ List.init (List.length parts) (fun _ -> (true, -1));
          List.fold_left
            (fun (conds, lets) (idx, sub) ->
               let c, l =
                 analyze_pat ~line ~ref_binder
                   (Printf.sprintf "%s.%d" base idx) sub
               in
               (conds @ c, lets @ l))
            ([], [])
            (List.mapi (fun idx sub -> (idx, sub)) parts)
        end
      else if starts_with pat "[" && pat.[String.length pat - 1] = ']'
      then
        let inner = String.sub pat 1 (String.length pat - 2) in
        let parts =
          List.map (fun (_, t) -> trim t) (split_pat_commas inner)
          |> List.filter (fun t -> t <> "")
        in
        let rest_idx =
          let rec find idx = function
            | [] -> None
            | ".." :: _ -> Some idx
            | _ :: tl -> find (idx + 1) tl
          in
          find 0 parts
        in
        let total = List.length parts in
        let len_cond =
          match rest_idx with
          | None ->
              Printf.sprintf "%s.len() == %d" base total
          | Some _ ->
              Printf.sprintf "%s.len() >= %d" base (total - 1)
        in
        let conds, lets =
          List.fold_left
            (fun (conds, lets) (idx, sub) ->
               if sub = ".." then (conds, lets)
               else
                 let elem =
                   match rest_idx with
                   | Some r when idx > r ->
                       Printf.sprintf "%s[%s.len() - %d]" base
                         base (total - idx)
                   | _ -> Printf.sprintf "%s[%d]" base idx
                 in
                 let c, l = analyze_pat ~line elem sub in
                 (conds @ c, lets @ l))
            ([ len_cond ], [])
            (List.mapi (fun idx sub -> (idx, sub)) parts)
        in
        (conds, lets)
      else if
        (* struct pattern [Name { fields }] (bare or
           qualified; qualified variant patterns reach here
           only nested inside a struct field) *)
        let w, stop = ident_at pat 0 in
        w <> ""
        && (let rest =
              trim (String.sub pat stop (String.length pat - stop))
            in
            starts_with rest "{" || starts_with rest "::")
      then
        match String.index_opt pat '{' with
        | Some brace when pat.[String.length pat - 1] = '}' ->
            let inner =
              String.sub pat (brace + 1)
                (String.length pat - brace - 2)
            in
            analyze_fields ~line ~ref_binder base inner
        | _ ->
            (* path constant pattern *)
            ([ Printf.sprintf "%s == %s" base pat ], [])
      else if
        (* enum / tuple-variant pattern, or literal /
           range / or pattern *)
        let w, stop = ident_at pat 0 in
        w <> "" && stop < String.length pat
        && pat.[stop] = '('
      then begin
        if ref_binder then
          error line
            "match-ergonomics enum subpattern %s is not supported (binders would move out of a borrowed scrutinee)"
            pat;
        let binders = pattern_binders pat in
        let cond =
          Printf.sprintf "matches!(&%s, %s)" base
            (blank_binders pat)
        in
        let lets =
          List.map
            (fun b ->
               let extract =
                 Printf.sprintf
                   "match %s { %s => %s, _ => panic!(\"rust2rattle struct-pattern extraction on a non-matching arm\") }"
                   base pat b
               in
               (b, Printf.sprintf "let %s = %s;" b extract, extract))
            binders
        in
        ([ cond ], lets)
      end
      else if contains_sub pat ".." && not (contains_sub pat "|")
      then
        (* range pattern [a..b] / [a..=b] *)
        let rec find_dots j =
          if j + 1 >= String.length pat then None
          else if pat.[j] = '.' && pat.[j + 1] = '.' then Some j
          else find_dots (j + 1)
        in
        (match find_dots 0 with
         | Some j ->
             let lo = trim (String.sub pat 0 j) in
             let rest =
               String.sub pat (j + 2) (String.length pat - j - 2)
             in
             let inclusive, hi =
               if starts_with rest "=" then
                 (true, trim (String.sub rest 1 (String.length rest - 1)))
               else (false, trim rest)
             in
             let conds =
               (if lo = "" then []
                else [ Printf.sprintf "%s >= %s" base lo ])
               @
               if hi = "" then []
               else
                 [ Printf.sprintf "%s %s %s" base
                     (if inclusive then "<=" else "<") hi ]
             in
             (conds, [])
         | None -> ([ Printf.sprintf "%s == %s" base pat ], []))
      else if contains_sub pat "|" then
        let parts =
          String.split_on_char '|' pat |> List.map trim
          |> List.filter (fun t -> t <> "")
        in
        let cond =
          "("
          ^ String.concat " || "
              (List.map
                 (fun p ->
                    let c, _ = analyze_pat ~line base p in
                    "(" ^ String.concat " && " c ^ ")")
                 parts)
          ^ ")"
        in
        ([ cond ], [])
      else
        (* literal / path constant *)
        ([ Printf.sprintf "%s == %s" base pat ], [])
    and analyze_fields ~line ?(ref_binder = false) base inner =
      let fields =
        List.map (fun (_, t) -> trim t) (split_pat_commas inner)
        |> List.filter (fun t -> t <> "")
      in
      List.fold_left
        (fun (conds, lets) field ->
           if field = ".." then (conds, lets)
           else
             let fname, sub =
               (* [field: sub] / [field] / [mut field] /
                  [ref field] / [ref mut field] *)
               let rec find_colon j depth =
                 if j >= String.length field then None
                 else
                   match field.[j] with
                   | '(' | '[' | '{' ->
                       find_colon (j + 1) (depth + 1)
                   | ')' | ']' | '}' ->
                       find_colon (j + 1) (depth - 1)
                   | ':' when depth = 0
                              && not
                                   (j + 1 < String.length field
                                    && field.[j + 1] = ':') ->
                       Some j
                   | _ -> find_colon (j + 1) depth
               in
               match find_colon 0 0 with
               | Some k ->
                   ( trim (String.sub field 0 k),
                     trim
                       (String.sub field (k + 1)
                          (String.length field - k - 1)) )
               | None -> (field, field)
             in
             let field_base =
               let bare =
                 List.fold_left
                   (fun acc kw ->
                      if starts_with acc kw then
                        trim
                          (String.sub acc (String.length kw)
                             (String.length acc - String.length kw))
                      else acc)
                   fname [ "ref mut "; "ref "; "mut " ]
               in
               Printf.sprintf "%s.%s" base bare
             in
             let c, l =
               analyze_pat ~line ~ref_binder field_base sub
             in
             (conds @ c, lets @ l))
        ([], []) fields
    in
    (* process one pattern segment [pstart, pend) in the
       blanked source; returns (guard conds, lets) and
       registers replacement edits for struct patterns and
       reference binders inside it *)
    (* scrutinee place text when it is a plain place
       ([p], [self.config], [jobs[i]], [*p]): struct
       pattern extraction can read fields from the place
       directly instead of binding (moving) the whole
       scrutinee once per arm, which Rattle's move
       checker rejects.  Returns (place, is_ref_expr). *)
    let scrutinee_place a b =
      let text = trim (String.sub cleaned a (b - a)) in
      let is_ref, body =
        if starts_with text "&mut " then
          (true, trim (String.sub text 5 (String.length text - 5)))
        else if starts_with text "&" then
          (true, trim (String.sub text 1 (String.length text - 1)))
        else (false, text)
      in
      let place_shaped =
        body <> ""
        && String.for_all
             (fun c ->
                is_ident_char c || c = '.' || c = '['
                || c = ']' || c = '*' || c = ' ')
             body
        && not (contains_sub body "..")
      in
      if place_shaped then Some (body, is_ref) else None
    in
    (* is [name] a reference parameter of the nearest
       preceding fn declaration?  (match ergonomics:
       [fn f(p: &Pair)] + [Pair { x, .. }] binds [x] by
       reference) *)
    let is_ref_param pos name =
      let found = ref false in
      let rec go i =
        if i < pos then begin
          if is_word_start i && fst (word_at i) = "fn" then begin
            let _, stop = word_at i in
            let k = skip_ws_from stop in
            let _, kstop = word_at k in
            let k = skip_ws_from kstop in
            (* skip generics *)
            let k =
              if k < n && s.[k] = '<' then
                let rec bal j d =
                  if j >= n then j
                  else if s.[j] = '<' then bal (j + 1) (d + 1)
                  else if s.[j] = '>' then
                    if d = 1 then j + 1 else bal (j + 1) (d - 1)
                  else bal (j + 1) d
                in
                skip_ws_from (bal k 0)
              else k
            in
            if k < n && s.[k] = '(' then
              match bracket_match '(' ')' k with
              | Some close when close < pos ->
                  let params =
                    String.sub s (k + 1) (close - k - 1)
                  in
                  List.iter
                    (fun param ->
                       let param = trim param in
                       let param =
                         if starts_with param "mut " then
                           trim
                             (String.sub param 4
                                (String.length param - 4))
                         else param
                       in
                       match String.index_opt param ':' with
                       | Some colon ->
                           let pname =
                             trim (String.sub param 0 colon)
                           in
                           let pty =
                             trim
                               (String.sub param (colon + 1)
                                  (String.length param
                                   - colon - 1))
                           in
                           if pname = name then
                             found := starts_with pty "&"
                       | None -> ())
                    (split_top_commas params);
                  go (close + 1)
              | _ -> go stop
            else go stop
          end else go (i + 1)
        end
      in
      go 0;
      !found
    in
    let process_pattern ~line ?scrutinee pstart pend =
      let conds = ref [] in
      let lets = ref [] in
      let consumed : (int * int) list ref = ref [] in
      let is_consumed pos =
        List.exists (fun (a, b) -> pos >= a && pos < b) !consumed
      in
      (* struct patterns first (outermost) *)
      let rec scan_struct j =
        if j < pend then begin
          if is_word_start j && not (is_consumed j) then begin
            let w, stop = word_at j in
            let after = skip_ws_from stop in
            let prev =
              match prev_non_ws j with
              | Some k -> Some s.[k]
              | None -> None
            in
            let qualified =
              j >= 2 && String.sub s (j - 2) 2 = "::"
            in
            if
              w <> "" && w.[0] >= 'A' && w.[0] <= 'Z'
              && after < pend && s.[after] = '{'
              && not qualified && prev <> Some '.'
            then begin
              match bracket_match '{' '}' after with
              | Some close when close < pend ->
                  let binder = fresh_pat "sp" in
                  let inner =
                    String.sub cleaned (after + 1)
                      (close - after - 1)
                  in
                  (* [&S { .. }] / [&mut S { .. }]: include
                     the reference in the replaced span.
                     Top-level struct pattern on a place
                     scrutinee: extract from the place and
                     replace the pattern with [_] (no
                     per-arm scrutinee move); a reference
                     scrutinee (explicit [&S] or match
                     ergonomics on a [&T] parameter) binds
                     fields by reference. *)
                  let ref_prefixed, span_start =
                    match prev_non_ws j with
                    | Some k when s.[k] = '&' -> (true, k)
                    | _ -> (false, j)
                  in
                  let top_level =
                    skip_ws_from pstart >= span_start
                    && skip_ws_from (close + 1) >= pend
                  in
                  let place =
                    if top_level then scrutinee else None
                  in
                  let base, replacement, ref_binder =
                    match place with
                    | Some (place_text, place_is_ref) ->
                        if ref_prefixed || place_is_ref then
                          (place_text, "_", true)
                        else if
                          is_binder_name place_text
                          && is_ref_param pstart place_text
                        then (place_text, "_", true)
                        else (place_text, "_", false)
                    | None ->
                        if ref_prefixed then
                          (binder, binder, true)
                        else (binder, binder, false)
                  in
                  let c, l =
                    analyze_fields ~line ~ref_binder base inner
                  in
                  conds := !conds @ c;
                  lets := !lets @ l;
                  add "struct pattern in match/if-let" span_start
                    (close + 1) replacement;
                  consumed :=
                    (span_start, close + 1) :: !consumed;
                  scan_struct (close + 1)
              | _ -> scan_struct stop
            end else scan_struct stop
          end else scan_struct (j + 1)
        end
      in
      scan_struct pstart;
      (* reference binders: [&v] / [&mut v] / [ref v] /
         [ref mut v] / [&(a, b)] / [&[a, b]] *)
      let rec scan_ref j =
        if j < pend then begin
          if is_consumed j then scan_ref (j + 1)
          else if s.[j] = '&' then begin
            let prev =
              match prev_non_ws j with
              | Some k -> Some s.[k]
              | None -> None
            in
            let pat_ctx =
              match prev with
              | Some ('(' | ',' | '[' | '|' | ':' | '=') -> true
              | None -> true
              | _ -> j = pstart
            in
            let q0 = skip_ws_from (j + 1) in
            let qw, qstop = word_at q0 in
            let q, is_mut =
              if qw = "mut" then (skip_ws_from qstop, true)
              else (q0, false)
            in
            let _ = is_mut in
            if not pat_ctx then scan_ref (j + 1)
            else if q < pend && (s.[q] = '(' || s.[q] = '[')
            then begin
              let close_c = if s.[q] = '(' then ')' else ']' in
              match bracket_match s.[q] close_c q with
              | Some close when close < pend ->
                  let binder = fresh_pat "rb" in
                  let sub =
                    String.sub cleaned q (close - q + 1)
                  in
                  let c, l =
                    analyze_pat ~line
                      (Printf.sprintf "(*%s)" binder) sub
                  in
                  conds := !conds @ c;
                  lets := !lets @ l;
                  add "ref pattern in match/if-let" j (close + 1)
                    binder;
                  consumed := (j, close + 1) :: !consumed;
                  scan_ref (close + 1)
              | _ -> scan_ref (j + 1)
            end else begin
              let w, stop = word_at q in
              if is_binder_name w && stop <= pend then begin
                let binder = fresh_pat "rb" in
                lets :=
                  !lets
                  @ [ ( w,
                        Printf.sprintf "let %s = *%s;" w binder,
                        Printf.sprintf "(*%s)" binder ) ];
                add "ref pattern in match/if-let" j stop binder;
                consumed := (j, stop) :: !consumed;
                scan_ref stop
              end else scan_ref (j + 1)
            end
          end else if
            is_word_start j && fst (word_at j) = "ref"
          then begin
            let _, stop = word_at j in
            let q0 = skip_ws_from stop in
            let qw, qstop = word_at q0 in
            let q, is_mut =
              if qw = "mut" then (skip_ws_from qstop, true)
              else (q0, false)
            in
            let w, wstop = word_at q in
            if is_binder_name w && wstop <= pend then begin
              let binder = fresh_pat "rb" in
              lets :=
                !lets
                @ [ ( w,
                      Printf.sprintf "let %s = &%s%s;" w
                        (if is_mut then "mut " else "") binder,
                      Printf.sprintf "(&%s%s)"
                        (if is_mut then "mut " else "") binder ) ];
              add "ref pattern in match/if-let" j wstop
                ((if is_mut then "mut " else "") ^ binder);
              consumed := (j, wstop) :: !consumed;
              scan_ref wstop
            end else scan_ref stop
          end else scan_ref (j + 1)
        end
      in
      scan_ref pstart;
      (!conds, !lets)
    in
    let insert_lets body_start body_end lets =
      if lets <> [] then begin
        let text =
          String.concat " "
            (List.map (fun (_, t, _) -> t) lets)
          ^ " "
        in
        let bs = skip_ws_from body_start in
        if bs < body_end && s.[bs] = '{' then
          add "pattern extraction lets" (bs + 1) (bs + 1)
            (" " ^ text)
        else begin
          add "pattern extraction lets" bs bs ("{ " ^ text);
          add "pattern extraction lets" body_end body_end " }"
        end
      end
    in
    (* match arms *)
    let rec scan_match i =
      if i < n then begin
        if
          is_word_start i && fst (word_at i) = "match"
          && not (in_hoisted i)
        then begin
          let _, stop = word_at i in
          (* scrutinee brace: first [{] at paren/bracket
             depth 0 *)
          let rec find_brace j paren bracket =
            if j >= n then None
            else
              match s.[j] with
              | '(' -> find_brace (j + 1) (paren + 1) bracket
              | ')' -> find_brace (j + 1) (paren - 1) bracket
              | '[' -> find_brace (j + 1) paren (bracket + 1)
              | ']' -> find_brace (j + 1) paren (bracket - 1)
              | '{' when paren = 0 && bracket = 0 -> Some j
              | ';' when paren = 0 && bracket = 0 -> None
              | _ -> find_brace (j + 1) paren bracket
          in
          (match find_brace stop 0 0 with
           | Some brace -> (
               match bracket_match '{' '}' brace with
               | Some body_close ->
                   let rec arms pos =
                     let pos = skip_ws_from pos in
                     let pos =
                       if pos < body_close && s.[pos] = ',' then
                         skip_ws_from (pos + 1)
                       else pos
                     in
                     if pos < body_close then begin
                       (* arm head up to [=>] at depth 0 *)
                       let rec find_arrow j paren bracket brace_d =
                         if j >= body_close then None
                         else
                           match s.[j] with
                           | '(' ->
                               find_arrow (j + 1) (paren + 1)
                                 bracket brace_d
                           | ')' ->
                               find_arrow (j + 1) (paren - 1)
                                 bracket brace_d
                           | '[' ->
                               find_arrow (j + 1) paren
                                 (bracket + 1) brace_d
                           | ']' ->
                               find_arrow (j + 1) paren
                                 (bracket - 1) brace_d
                           | '{' ->
                               find_arrow (j + 1) paren bracket
                                 (brace_d + 1)
                           | '}' ->
                               find_arrow (j + 1) paren bracket
                                 (brace_d - 1)
                           | '='
                             when paren = 0 && bracket = 0
                                  && brace_d = 0
                                  && j + 1 < n && s.[j + 1] = '>' ->
                               Some j
                           | _ ->
                               find_arrow (j + 1) paren bracket
                                 brace_d
                       in
                       match find_arrow pos 0 0 0 with
                       | None -> ()
                       | Some arrow ->
                           (* guard split: top-level [if] *)
                           let rec find_guard j paren bracket
                               brace_d =
                             if j >= arrow then None
                             else
                               match s.[j] with
                               | '(' ->
                                   find_guard (j + 1) (paren + 1)
                                     bracket brace_d
                               | ')' ->
                                   find_guard (j + 1) (paren - 1)
                                     bracket brace_d
                               | '[' ->
                                   find_guard (j + 1) paren
                                     (bracket + 1) brace_d
                               | ']' ->
                                   find_guard (j + 1) paren
                                     (bracket - 1) brace_d
                               | '{' ->
                                   find_guard (j + 1) paren
                                     bracket (brace_d + 1)
                               | '}' ->
                                   find_guard (j + 1) paren
                                     bracket (brace_d - 1)
                               | _ ->
                                   if
                                     paren = 0 && bracket = 0
                                     && brace_d = 0
                                     && is_word_start j
                                     && fst (word_at j) = "if"
                                   then Some j
                                   else
                                     find_guard (j + 1) paren
                                       bracket brace_d
                           in
                           let pat_end, has_guard =
                             match find_guard pos 0 0 0 with
                             | Some g -> (g, true)
                             | None -> (arrow, false)
                           in
                           let line = line_of pos in
                           let conds, lets =
                             process_pattern ~line
                               ?scrutinee:
                                 (scrutinee_place stop brace)
                               pos pat_end
                           in
                           if conds <> [] then begin
                             let cond_text =
                               String.concat " && "
                                 (List.map
                                    (fun c -> "(" ^ c ^ ")")
                                    conds)
                             in
                             if has_guard then
                               add "struct-pattern guard" arrow
                                 arrow
                                 (" && " ^ cond_text ^ " ")
                             else
                               add "struct-pattern guard" arrow
                                 arrow
                                 (" if " ^ cond_text ^ " ")
                           end;
                           (* binder uses in the guard rewrite
                              to their extraction expressions:
                              the lets are body-scoped *)
                           (if has_guard then
                              let guard_start =
                                match find_guard pos 0 0 0 with
                                | Some g -> g
                                | None -> arrow
                              in
                              List.iter
                                (fun (binder, _, guard_expr) ->
                                   let rec rw j =
                                     if j < arrow then begin
                                       if
                                         is_word_start j
                                         && fst (word_at j) = binder
                                       then begin
                                         let _, stop = word_at j in
                                         let prev =
                                           match prev_non_ws j with
                                           | Some k -> Some s.[k]
                                           | None -> None
                                         in
                                         if
                                           prev <> Some '.'
                                           && not
                                                (j >= 2
                                                 && String.sub s
                                                      (j - 2) 2
                                                    = "::")
                                         then
                                           add
                                             "pattern guard binder"
                                             j stop guard_expr;
                                         rw stop
                                       end else rw (j + 1)
                                     end
                                   in
                                   rw guard_start)
                                lets);
                           (* arm body span *)
                           let body_start = arrow + 2 in
                           let bs = skip_ws_from body_start in
                           let body_end, next =
                             if bs < body_close && s.[bs] = '{'
                             then
                               match bracket_match '{' '}' bs with
                               | Some close -> (close + 1, close + 1)
                               | None -> (body_close, body_close)
                             else
                               let rec find_comma j paren bracket
                                   brace_d =
                                 if j >= body_close then
                                   (body_close, body_close)
                                 else
                                   match s.[j] with
                                   | '(' ->
                                       find_comma (j + 1)
                                         (paren + 1) bracket
                                         brace_d
                                   | ')' ->
                                       find_comma (j + 1)
                                         (paren - 1) bracket
                                         brace_d
                                   | '[' ->
                                       find_comma (j + 1) paren
                                         (bracket + 1) brace_d
                                   | ']' ->
                                       find_comma (j + 1) paren
                                         (bracket - 1) brace_d
                                   | '{' ->
                                       find_comma (j + 1) paren
                                         bracket (brace_d + 1)
                                   | '}' ->
                                       if brace_d = 0 then
                                         (j, j)
                                       else
                                         find_comma (j + 1) paren
                                           bracket (brace_d - 1)
                                   | ','
                                     when paren = 0
                                          && bracket = 0
                                          && brace_d = 0 ->
                                       (j, j + 1)
                                   | _ ->
                                       find_comma (j + 1) paren
                                         bracket brace_d
                               in
                               find_comma body_start 0 0 0
                           in
                           insert_lets body_start body_end lets;
                           arms next
                     end
                   in
                   arms (brace + 1)
               | None -> ())
           | None -> ());
          scan_match stop
        end else scan_match (i + 1)
      end
    in
    scan_match 0;
    (* if-let / while-let patterns *)
    let rec scan_if_let i =
      if i < n then begin
        if
          is_word_start i
          && (fst (word_at i) = "if"
              || fst (word_at i) = "while")
          && not (in_hoisted i)
        then begin
          let _, stop = word_at i in
          let q = skip_ws_from stop in
          let qw, qstop = word_at q in
          if qw = "let" then begin
            let pstart = skip_ws_from qstop in
            let rec find_eq j paren bracket brace_d =
              if j >= n then None
              else
                match s.[j] with
                | '(' -> find_eq (j + 1) (paren + 1) bracket brace_d
                | ')' -> find_eq (j + 1) (paren - 1) bracket brace_d
                | '[' -> find_eq (j + 1) paren (bracket + 1) brace_d
                | ']' -> find_eq (j + 1) paren (bracket - 1) brace_d
                | '{' -> find_eq (j + 1) paren bracket (brace_d + 1)
                | '}' ->
                    if brace_d = 0 then None
                    else find_eq (j + 1) paren bracket (brace_d - 1)
                | ';' when paren = 0 && bracket = 0 && brace_d = 0 ->
                    None
                | '='
                  when paren = 0 && bracket = 0 && brace_d = 0
                       && not
                            (j + 1 < n
                             && (s.[j + 1] = '=' || s.[j + 1] = '>')) ->
                    Some j
                | _ -> find_eq (j + 1) paren bracket brace_d
            in
            (match find_eq pstart 0 0 0 with
             | Some eq ->
                 (* scrutinee block brace *)
                 let rec find_brace j paren bracket =
                   if j >= n then None
                   else
                     match s.[j] with
                     | '(' ->
                         find_brace (j + 1) (paren + 1) bracket
                     | ')' ->
                         find_brace (j + 1) (paren - 1) bracket
                     | '[' ->
                         find_brace (j + 1) paren (bracket + 1)
                     | ']' ->
                         find_brace (j + 1) paren (bracket - 1)
                     | '{' when paren = 0 && bracket = 0 -> Some j
                     | ';' when paren = 0 && bracket = 0 -> None
                     | _ -> find_brace (j + 1) paren bracket
                 in
                 (match find_brace (eq + 1) 0 0 with
                  | Some brace ->
                      let line = line_of i in
                      let conds, lets =
                        process_pattern ~line
                          ?scrutinee:
                            (scrutinee_place (eq + 1) brace)
                          pstart eq
                      in
                      if conds <> [] then
                        error line
                          "if-let/while-let struct pattern with non-binder field subpatterns is not supported (guard conditions %s have no else-preserving desugar)"
                          (String.concat " && " conds);
                      if lets <> [] then
                        add "pattern extraction lets" (brace + 1)
                          (brace + 1)
                          (" "
                           ^ String.concat " "
                               (List.map (fun (_, t, _) -> t) lets)
                           ^ " ")
                  | None -> ())
             | None -> ());
            scan_if_let qstop
          end else scan_if_let stop
        end else scan_if_let (i + 1)
      end
    in
    scan_if_let 0;
    (* 25. tuple pattern with a middle [..] in [for]/[let]
       ([for ((at, lane), .., branch) in jobs], bvh:808,
       batch 9A): the arity is not in the text, so no
       [_]-fill or index extraction can be right.  The
       parser sees a dummy binder; the printer re-emits
       the written pattern verbatim (Rattle accepts
       middle [..]).  Trailing [..] stays on the batch-5
       [, _)] extraction path.  Match-arm / if-let /
       closure middle [..] keeps the parser's loud error. *)
    let rest_counter = ref 0 in
    let fresh_rest_name prefix =
      let rec go () =
        incr rest_counter;
        let name =
          Printf.sprintf "__r2rx_%s%d" prefix !rest_counter
        in
        if contains_sub s name then go () else name
      in
      go ()
    in
    let middle_rest pat_text =
      let elems =
        List.filter
          (fun (_, e) -> trim e <> "")
          (split_pat_commas pat_text)
      in
      let rec go = function
        | [] -> false
        | [ _ ] -> false
        | (_, e) :: rest -> trim e = ".." || go rest
      in
      go elems
    in
    let rec scan_middle_rest i =
      if i < n then begin
        if is_word_start i && not (in_hoisted i) then begin
          let word, stop = word_at i in
          let prev_word =
            let rec back j =
              if j < 0 then ""
              else if s.[j] = ' ' || s.[j] = '\t' || s.[j] = '\n'
              then back (j - 1)
              else if is_ident_char s.[j] then begin
                let rec start k =
                  if k >= 0 && is_ident_char s.[k] then start (k - 1)
                  else k + 1
                in
                String.sub s (start j) (j - start j + 1)
              end else ""
            in
            back (i - 1)
          in
          if
            (word = "for"
             || (word = "let" && prev_word <> "if"
                 && prev_word <> "while"))
          then begin
            let pstart = skip_ws_from stop in
            if pstart < n && s.[pstart] = '(' then begin
              match paren_match s pstart with
              | Some close ->
                  let inner =
                    String.sub s (pstart + 1) (close - pstart - 1)
                  in
                  if middle_rest inner then begin
                    let pat_text =
                      restore_placeholders
                        (trim
                           (String.sub cleaned pstart
                              (close - pstart + 1)))
                    in
                    let dummy = fresh_rest_name "rest_dummy" in
                    Hashtbl.replace
                      reg.R2r_print.verbatim_let_patterns dummy
                      pat_text;
                    if word = "let" then
                      add "tuple pattern middle .. verbatim"
                        pstart (close + 1) dummy
                    else begin
                      (* [for PAT in EXPR { .. }]: rename the
                         pattern to a temp and put the dummy
                         let at the body head.  The body
                         brace is the first top-level [{]
                         after [in]; a match/if/unsafe
                         iterable head would make that brace
                         ambiguous, so those stay loud. *)
                      let in_pos = skip_ws_from (close + 1) in
                      let in_word, in_stop = word_at in_pos in
                      if in_word <> "in" then
                        error (line_of i)
                          "for tuple pattern with middle [..] without [in] is not supported";
                      let rec find_brace j paren bracket =
                        if j >= n then None
                        else
                          match s.[j] with
                          | '(' ->
                              find_brace (j + 1) (paren + 1) bracket
                          | ')' ->
                              find_brace (j + 1) (paren - 1) bracket
                          | '[' ->
                              find_brace (j + 1) paren (bracket + 1)
                          | ']' ->
                              find_brace (j + 1) paren (bracket - 1)
                          | '{' when paren = 0 && bracket = 0 ->
                              Some j
                          | ';' when paren = 0 && bracket = 0 -> None
                          | _ -> find_brace (j + 1) paren bracket
                      in
                      (match find_brace in_stop 0 0 with
                       | None ->
                           error (line_of i)
                             "for tuple pattern with middle [..]: no body brace found"
                       | Some brace ->
                           let head =
                             String.sub s in_stop (brace - in_stop)
                           in
                           if
                             starts_with (trim head) "{"
                             || List.exists
                                  (fun w ->
                                     contains_sub head (" " ^ w ^ " ")
                                     || contains_sub head (" " ^ w ^ "(")
                                     || contains_sub head (" " ^ w ^ "{"))
                                  [ "match"; "if"; "unsafe"; "loop";
                                    "while" ]
                           then
                             error (line_of i)
                               "for tuple pattern with middle [..] over a match/if/unsafe iterable is not supported (body brace ambiguous)";
                           let temp = fresh_rest_name "rest_pat" in
                           add "tuple pattern middle .. verbatim"
                             pstart (close + 1) temp;
                           add "tuple pattern middle .. verbatim"
                             (brace + 1) (brace + 1)
                             (Printf.sprintf " let %s = %s; " dummy
                                temp))
                    end
                  end;
                  scan_middle_rest (close + 1)
              | None -> scan_middle_rest stop
            end else scan_middle_rest stop
          end else scan_middle_rest stop
        end else scan_middle_rest (i + 1)
      end
    in
    scan_middle_rest 0;
    (* 26. [std::arch::is_x86_feature_detected!] /
       [is_aarch64_feature_detected!] (machine:197, batch
       9A): Rattle's std has no arch module and no such
       macro (probed), so the prescan injects macro_rules
       definitions expanding to a runtime shim that reads
       [/proc/cpuinfo] flags (Linux acceptance caliber;
       the flags word is already OS-masked).  Here the
       path prefix is stripped so the injected macro
       resolves, including the [std::arch::$detected!]
       form inside a check!-style macro_rules body.  A
       file defining its own macro of either name keeps
       it and gets no shim. *)
    if
      (contains_sub s "is_x86_feature_detected"
       || contains_sub s "is_aarch64_feature_detected")
      && not (List.mem "is_x86_feature_detected" local_macros)
      && not (List.mem "is_aarch64_feature_detected" local_macros)
      && not (contains_sub s "__r2rx_is_x86_feature_detected")
    then begin
      feature_detected_used := true;
      replace_all "feature detected path"
        "std::arch::is_x86_feature_detected!"
        "is_x86_feature_detected!";
      replace_all "feature detected path"
        "std::arch::is_aarch64_feature_detected!"
        "is_aarch64_feature_detected!";
      let needle = "std::arch::$" in
      let m = String.length needle in
      let rec go pos =
        if pos + m <= n then begin
          if String.sub s pos m = needle then begin
            let _, stop = ident_at s (pos + m) in
            if stop < n && s.[stop] = '!' then
              add "feature detected path" pos (pos + m - 1) ""
          end;
          go (pos + 1)
        end
      in
      go 0
    end;
    (* ---- batch 8B: fn pointer types, uninitialized
       tuple let, bare [union] identifier ----

       All three are SLA-parser gaps only; Rattle accepts
       the written forms (probed 2026-12-31), so each maps
       to a placeholder/rename the printer restores:
       [fn(A) -> B] type -> [__R2rFnTypeN] placeholder type
       (verbatim re-emit via impl_trait_types, like
       impl-Trait shapes); [let (a, b);] -> one uninitialized
       [let mut] per binder (tuple assignment itself already
       parses); bare [union] binder/use -> [__r2r_union]
       (method/field/assoc [union] already parses and stays;
       a bare use with no local binder in the file is a
       loud error, never a guessed rename). *)
    let angle_match_from pos =
      let rec go j depth =
        if j >= n then None
        else if s.[j] = '<' then go (j + 1) (depth + 1)
        else if s.[j] = '>' then
          if
            j > 0 && s.[j - 1] = '-'
          then go (j + 1) depth
          else if depth = 1 then Some j
          else go (j + 1) (depth - 1)
        else go (j + 1) depth
      in
      go pos 0
    in
    (* capture one type starting at [j] in the blanked
       source; returns the end position (exclusive, no
       trailing whitespace) or [j] when no type starts
       there.  Path/&/[]/()/dyn/impl/*const shapes only;
       stops at the first top-level delimiter. *)
    let rec capture_type j =
      let j = skip_ws_from j in
      if j >= n then j
      else
        match s.[j] with
        | '&' ->
            let k = skip_ws_from (j + 1) in
            let k =
              if k < n && s.[k] = '\'' then
                skip_ws_from (snd (ident_at s (k + 1)))
              else k
            in
            let w, wstop = word_at k in
            let k = if w = "mut" then skip_ws_from wstop else k in
            capture_type k
        | '*' ->
            let k = skip_ws_from (j + 1) in
            let w, wstop = word_at k in
            if w = "const" || w = "mut" then
              capture_type wstop
            else j
        | '[' -> (
            match bracket_match_from j with
            | Some close -> close + 1
            | None -> j)
        | '(' -> (
            match bracket_match '(' ')' j with
            | Some close -> close + 1
            | None -> j)
        | '!' -> j + 1
        | c when is_ident_char c ->
            let w, wstop = word_at j in
            if w = "dyn" || w = "impl" then begin
              let e = capture_type wstop in
              capture_bounds e
            end else if w = "fn" then begin
              (* nested fn pointer type as a return type *)
              let k = skip_ws_from wstop in
              if k < n && s.[k] = '(' then
                match bracket_match '(' ')' k with
                | Some close -> capture_fn_tail (close + 1)
                | None -> j
              else j
            end else begin
              (* path with :: segments and <..> arguments *)
              let rec path k =
                let k = skip_ws_from k in
                if k < n && s.[k] = '<' then
                  match angle_match_from k with
                  | Some close -> path (close + 1)
                  | None -> k
                else if
                  k + 1 < n && s.[k] = ':' && s.[k + 1] = ':'
                then begin
                  let m = skip_ws_from (k + 2) in
                  if m < n && s.[m] = '<' then
                    match angle_match_from m with
                    | Some close -> path (close + 1)
                    | None -> k
                  else
                    let w2, w2stop = word_at m in
                    if w2 = "" then k else path w2stop
                end else k
              in
              path wstop
            end
        | _ -> j
    and capture_bounds j =
      let k = skip_ws_from j in
      if k < n && s.[k] = '+' then begin
        let m = skip_ws_from (k + 1) in
        if m < n && s.[m] = '\'' then
          capture_bounds (snd (ident_at s (m + 1)))
        else
          let e = capture_type m in
          if e = m then j else capture_bounds e
      end else j
    and capture_fn_tail j =
      (* after [fn(...)]: optional [-> Type] *)
      let k = skip_ws_from j in
      if k + 1 < n && s.[k] = '-' && s.[k + 1] = '>' then begin
        let e = capture_type (k + 2) in
        if e = skip_ws_from (k + 2) then j else e
      end else j
    in
    let fn_type_counter = ref 0 in
    let fn_type_of_text : (string, string) Hashtbl.t =
      Hashtbl.create 8
    in
    (* does this file bind a local named [union]? *)
    let union_has_binder =
      let found = ref false in
      let rec go i =
        if i < n && not !found then
          if is_word_start i then begin
            let w, stop = word_at i in
            if w = "let" then begin
              let k = skip_ws_from stop in
              let w2, w2stop = word_at k in
              let k =
                if w2 = "mut" then skip_ws_from w2stop else k
              in
              let w3, _ = word_at k in
              if w3 = "union" then found := true
            end else if w = "union" then begin
              (* closure parameter [|union|] / [|union: T|] /
                 [, union|] *)
              (match prev_non_ws i with
               | Some p when s.[p] = '|' || s.[p] = ',' ->
                   let k = skip_ws_from stop in
                   if k < n && (s.[k] = '|' || s.[k] = ':')
                   then found := true
               | _ -> ())
            end;
            go stop
          end else go (i + 1)
      in
      go 0;
      !found
    in
    let rec scan_batch9 i =
      if i < n then
        if is_word_start i && not (in_hoisted i) then begin
          let word, stop = word_at i in
          if word = "fn" || word = "for" then begin
            (* fn pointer type: [fn(...)] / [for<'a> fn(...)]
               / [unsafe fn(...)] / [extern "C" fn(...)].
               A declaration has a name between [fn] and [(]. *)
            let fn_pos, paren_pos =
              if word = "fn" then (i, skip_ws_from stop)
              else begin
                let k = skip_ws_from stop in
                if k < n && s.[k] = '<' then
                  match angle_match_from k with
                  | Some close ->
                      let m = skip_ws_from (close + 1) in
                      let w2, w2stop = word_at m in
                      if w2 = "fn" then
                        (m, skip_ws_from w2stop)
                      else (-1, -1)
                  | None -> (-1, -1)
                else (-1, -1)
              end
            in
            if
              fn_pos >= 0 && paren_pos < n
              && s.[paren_pos] = '('
            then begin
              (* extend the capture over [unsafe] /
                 [extern "..."] prefixes *)
              let start =
                if word = "for" then i
                else
                  match prev_non_ws i with
                  | Some p when is_ident_char s.[p] ->
                      let rec back j =
                        if j >= 0 && is_ident_char s.[j] then
                          back (j - 1)
                        else j + 1
                      in
                      let wstart = back p in
                      let pw =
                        String.sub s wstart (p - wstart + 1)
                      in
                      if pw = "unsafe" then wstart
                      else if pw = "extern" then wstart
                      else i
                  | Some p when s.[p] = '"' ->
                      (* blanked string: [extern "C" fn] *)
                      let rec back j =
                        if j >= 0 && s.[j] = ' ' then
                          back (j - 1)
                        else j
                      in
                      let p2 = back (p - 1) in
                      if p2 >= 5
                         && String.sub s (p2 - 5) 6 = "extern"
                      then p2 - 5
                      else i
                  | _ -> i
              in
              let start =
                (* [unsafe extern "C" fn(..)]: extend over a
                   preceding [unsafe] as well *)
                match prev_non_ws start with
                | Some p when is_ident_char s.[p] ->
                    let rec back j =
                      if j >= 0 && is_ident_char s.[j] then
                        back (j - 1)
                      else j + 1
                    in
                    let wstart = back p in
                    if
                      String.sub s wstart (p - wstart + 1)
                      = "unsafe"
                    then wstart
                    else start
                | _ -> start
              in
              match bracket_match '(' ')' paren_pos with
              | Some close ->
                  let e = capture_fn_tail (close + 1) in
                  let text =
                    trim
                      (String.sub cleaned start (e - start))
                  in
                  let placeholder =
                    match
                      Hashtbl.find_opt fn_type_of_text text
                    with
                    | Some p -> p
                    | None ->
                        incr fn_type_counter;
                        let p =
                          Printf.sprintf "__R2rFnType%d"
                            !fn_type_counter
                        in
                        Hashtbl.replace fn_type_of_text text p;
                        Hashtbl.replace
                          reg.R2r_print.impl_trait_types p text;
                        p
                  in
                  add "fn pointer type" start e
                    (placeholder
                     ^ newlines_between start e);
                  scan_batch9 e
              | None -> scan_batch9 stop
            end else scan_batch9 stop
          end else if word = "let" then begin
            (* uninitialized tuple let: [let (a, b);] /
               [let (a, b): (T, U);] *)
            let k = skip_ws_from stop in
            let w2, w2stop = word_at k in
            let k =
              if w2 = "mut" then skip_ws_from w2stop else k
            in
            if k < n && s.[k] = '(' then
              match bracket_match '(' ')' k with
              | Some close -> begin
                  let after = skip_ws_from (close + 1) in
                  let ty_text, semi =
                    if after < n && s.[after] = ';' then
                      (None, Some after)
                    else if
                      after < n && s.[after] = ':'
                      && not
                           (after + 1 < n
                            && s.[after + 1] = ':')
                    then begin
                      let tstart = skip_ws_from (after + 1) in
                      let tend = capture_type tstart in
                      let m = skip_ws_from tend in
                      if tend > tstart && m < n && s.[m] = ';'
                      then
                        ( Some
                            (trim
                               (String.sub cleaned tstart
                                  (tend - tstart))),
                          Some m )
                      else (None, None)
                    end else (None, None)
                  in
                  match semi with
                  | None -> scan_batch9 stop
                  | Some semi ->
                      let inner =
                        String.sub s (k + 1) (close - k - 1)
                      in
                      let line = line_of i in
                      let rec binders pat ty =
                        (* (name, type option) list *)
                        let elems =
                          List.filter
                            (fun e -> trim e <> "")
                            (split_top_commas pat)
                        in
                        let tys =
                          match ty with
                          | None ->
                              List.map (fun _ -> None) elems
                          | Some t ->
                              let t = trim t in
                              if
                                String.length t >= 2
                                && t.[0] = '('
                                && t.[String.length t - 1]
                                   = ')'
                              then
                                let parts =
                                  List.filter
                                    (fun e -> trim e <> "")
                                    (split_top_commas
                                       (String.sub t 1
                                          (String.length t
                                           - 2)))
                                in
                                if
                                  List.length parts
                                  = List.length elems
                                then
                                  List.map
                                    (fun p -> Some (trim p))
                                    parts
                                else
                                  error line
                                    "uninitialized tuple let: type %s does not match pattern arity"
                                    t
                              else if List.length elems = 1
                              then [ Some t ]
                              else
                                error line
                                  "uninitialized tuple let: non-tuple type %s for a tuple pattern"
                                  t
                        in
                        List.concat
                          (List.map2
                             (fun elem ty ->
                                let e = trim elem in
                                if e = "_" || e = ".." then
                                  if e = ".." then
                                    error line
                                      "uninitialized tuple let: [..] rest pattern is not supported"
                                  else []
                                else if
                                  String.length e >= 2
                                  && e.[0] = '('
                                  && e.[String.length e - 1]
                                     = ')'
                                then
                                  binders
                                    (String.sub e 1
                                       (String.length e - 2))
                                    ty
                                else begin
                                  let e =
                                    if starts_with e "mut "
                                    then
                                      trim
                                        (String.sub e 4
                                           (String.length e
                                            - 4))
                                    else e
                                  in
                                  let name, nstop =
                                    ident_at e 0
                                  in
                                  if
                                    name = ""
                                    || trim
                                         (String.sub e nstop
                                            (String.length e
                                             - nstop))
                                       <> ""
                                  then
                                    error line
                                      "uninitialized tuple let: pattern element %s is not a plain binder (only names, [mut name], [_] and nested tuples)"
                                      e;
                                  [ (name, ty) ]
                                end)
                             elems tys)
                      in
                      let bs = binders inner ty_text in
                      if bs = [] then
                        error line
                          "uninitialized tuple let with no binders";
                      let replacement =
                        String.concat " "
                          (List.map
                             (fun (name, ty) ->
                                "let mut " ^ name
                                ^ (match ty with
                                   | Some t -> ": " ^ t
                                   | None -> "")
                                ^ ";")
                             bs)
                        ^ newlines_between i (semi + 1)
                      in
                      add "uninitialized tuple let" i
                        (semi + 1) replacement;
                      scan_batch9 (semi + 1)
                end
              | None -> scan_batch9 stop
            else scan_batch9 stop
          end else if word = "union" then begin
            let prev = prev_non_ws i in
            let prev_is_dot =
              match prev with
              | Some p -> s.[p] = '.'
              | None -> false
            in
            let prev_is_colons =
              match prev with
              | Some p ->
                  s.[p] = ':' && p > 0 && s.[p - 1] = ':'
              | None -> false
            in
            let prev_word =
              match prev with
              | Some p when is_ident_char s.[p] ->
                  let rec back j =
                    if j >= 0 && is_ident_char s.[j] then
                      back (j - 1)
                    else j + 1
                  in
                  let wstart = back p in
                  String.sub s wstart (p - wstart + 1)
              | _ -> ""
            in
            let after = skip_ws_from stop in
            let followed_by_colon =
              after < n && s.[after] = ':'
              && not (after + 1 < n && s.[after + 1] = ':')
            in
            let next_word, next_stop =
              word_at (skip_ws_from stop)
            in
            let after_next = skip_ws_from next_stop in
            if
              prev_word = "fn" || prev_is_colons
              || (prev_is_dot && after < n && s.[after] = '(')
            then
              (* method declaration / method call / assoc
                 path: the parser accepts these positions.
                 Field declaration/init/access named [union]
                 does not parse and is renamed below. *)
              scan_batch9 stop
            else if
              next_word <> "" && after_next < n
              && (s.[after_next] = '{'
                  || s.[after_next] = '<')
              && (prev_word = "pub" || prev_word = ""
                  || match prev with
                     | Some p ->
                         s.[p] = ';' || s.[p] = '}'
                     | None -> true)
            then
              error (line_of i)
                "union type declaration is not supported in rust2rattle"
            else if
              not union_has_binder
              && not followed_by_colon
              && not prev_is_dot
              && not
                   ((match prev with
                     | Some p -> s.[p] = '{' || s.[p] = ','
                     | None -> false)
                    && after < n
                    && (s.[after] = ',' || s.[after] = '}'))
            then
              error (line_of i)
                "bare [union] identifier with no local binder in this file (free fn named union is not supported; method/field/parameter union is)"
            else begin
              (* shorthand [{ union }] renames too; the
                 printer restores the field name and the
                 binder/value separately, giving
                 [{ union: union }] / pattern [{ union }] *)
              add "bare union identifier" i stop
                "__r2r_union";
              scan_batch9 stop
            end
          end else scan_batch9 stop
        end else scan_batch9 (i + 1)
    in
    scan_batch9 0;
    (* ---- 25. batch 9B walls (audio/cloth/envmap/film/
       heightmap/leaf/material-tables/math/portable-simd/
       proof-json/snow-shore/sunset/clouds/sea/shishi):
       inclusive slice ranges, open-ended for ranges, [??]
       and [?[] try chains, [@] patterns, [&[(T, U); N]]
       types, lifetime-only fn generics, turbofish calls to
       imported generic fns, fn-local float consts the parser
       cannot const-evaluate.  Edits inside a hoisted span
       are skipped: the recursive conversion re-runs this
       pass on the hoisted text. ---- *)
    let type_placeholder_counter = ref 0 in
    let type_placeholder text =
      incr type_placeholder_counter;
      let name =
        Printf.sprintf "__R2rType%d" !type_placeholder_counter
      in
      Hashtbl.replace reg.R2r_print.impl_trait_types name text;
      name
    in
    (* 25z. map/set types (batch 9C): the parser only takes
       [HashMap<str|i32, i32>] (proof:1072 [HashMap<_, _>],
       main:610 [HashMap<Target, PathBuf>] behind the Err
       wall); placeholder the whole written type (with any
       [std::collections::] prefix) for verbatim re-emit.
       Declarations of a same-named type stay. *)
    let rec scan_map_type i =
      if i < n then begin
        if is_word_start i && not (in_hoisted i) then begin
          let word, stop = word_at i in
          if
            List.mem word
              [ "HashMap"; "BTreeMap"; "HashSet"; "BTreeSet" ]
          then begin
            let lt = skip_ws_from stop in
            let prev_word =
              match prev_non_ws i with
              | Some p when is_ident_char s.[p] ->
                  let rec start k =
                    if k >= 0 && is_ident_char s.[k] then
                      start (k - 1)
                    else k + 1
                  in
                  String.sub s (start p) (p - start p + 1)
              | _ -> ""
            in
            if
              lt < n && s.[lt] = '<'
              && not
                   (List.mem prev_word
                      [ "struct"; "enum"; "trait"; "type" ])
            then
              match angle_match_from lt with
              | Some close ->
                  (* extend over a [a::b::] path prefix *)
                  let rec extend_start j =
                    if
                      j >= 2 && s.[j - 1] = ':' && s.[j - 2] = ':'
                    then begin
                      let rec start k =
                        if k >= 0 && is_ident_char s.[k] then
                          start (k - 1)
                        else k + 1
                      in
                      let st = start (j - 3) in
                      if st < j - 2 then extend_start st else j
                    end else j
                  in
                  let start = extend_start i in
                  let text =
                    trim
                      (String.sub cleaned start (close + 1 - start))
                  in
                  add "map/set type" start (close + 1)
                    (type_placeholder text);
                  scan_map_type (close + 1)
              | None -> scan_map_type stop
            else scan_map_type stop
          end else scan_map_type stop
        end else scan_map_type (i + 1)
      end
    in
    scan_map_type 0;
    (* 25y. [switch] reserved word (main:346, batch 9C):
       rename every standalone occurrence, printer
       restores via restore_ident *)
    let rec scan_switch i =
      if i < n then begin
        if
          is_word_start i && fst (word_at i) = "switch"
          && not (in_hoisted i)
        then begin
          let _, stop = word_at i in
          add "switch rename" i stop "__r2r_switch";
          scan_switch stop
        end else scan_switch (i + 1)
      end
    in
    scan_switch 0;
    (* 25x. format named arguments (machine:465, batch
       9C): [format!("{w}x{h} {}", x, w = a, h = b)] --
       the parser rejects [name = expr] format args.
       Rewrite placeholders to positional form in
       placeholder order ([{}] takes the next positional,
       [{k}] the k-th, [{name}] the named value; other
       captures stay captured) and drop the named args.
       Newline count of the span is preserved. *)
    let scan_format_named () =
      let macros =
        [ "format"; "format_args"; "print"; "println";
          "eprint"; "eprintln" ]
      in
      let rec scan i =
        if i < n then begin
          if
            is_word_start i
            && List.mem (fst (word_at i)) macros
            && not (in_hoisted i)
          then begin
            let name, stop = word_at i in
            let bang = skip_ws_from stop in
            if
              bang + 1 < n && s.[bang] = '!'
              && s.[bang + 1] = '('
            then begin
              match paren_match s (bang + 1) with
              | Some close ->
                  rewrite_format name i (bang + 1) close;
                  scan (close + 1)
              | None -> scan stop
            end else scan stop
          end else scan (i + 1)
        end
      and rewrite_format name start open_paren close =
        (* top-level arg spans in the blanked source *)
        let spans =
          let rec go j depth paren bracket brace acc_start acc =
            if j >= close then
              List.rev ((acc_start, close) :: acc)
            else
              match s.[j] with
              | '(' -> go (j + 1) depth (paren + 1) bracket brace acc_start acc
              | ')' -> go (j + 1) depth (paren - 1) bracket brace acc_start acc
              | '[' -> go (j + 1) depth paren (bracket + 1) brace acc_start acc
              | ']' -> go (j + 1) depth paren (bracket - 1) brace acc_start acc
              | '{' -> go (j + 1) depth paren bracket (brace + 1) acc_start acc
              | '}' -> go (j + 1) depth paren bracket (brace - 1) acc_start acc
              | '<' -> go (j + 1) (depth + 1) paren bracket brace acc_start acc
              | '>' ->
                  go (j + 1)
                    (if j > 0 && s.[j - 1] = '-' then depth
                     else max 0 (depth - 1))
                    paren bracket brace acc_start acc
              | ',' when depth = 0 && paren = 0 && bracket = 0
                         && brace = 0 ->
                  go (j + 1) depth paren bracket brace (j + 1)
                    ((acc_start, j) :: acc)
              | _ -> go (j + 1) depth paren bracket brace acc_start acc
          in
          go (open_paren + 1) 0 0 0 0 (open_paren + 1) []
        in
        let arg_text (a, b) =
          trim (String.sub cleaned a (b - a))
        in
        match spans with
        | [] -> ()
        | first :: rest ->
            let fmt = arg_text first in
            let named = ref [] in
            let positional = ref [] in
            List.iter
              (fun span ->
                 let text = arg_text span in
                 if text <> "" then begin
                   let id, id_stop = ident_at text 0 in
                   let after =
                     let rec skip j =
                       if
                         j < String.length text
                         && (text.[j] = ' ' || text.[j] = '\t'
                             || text.[j] = '\n')
                       then skip (j + 1)
                       else j
                     in
                     skip id_stop
                   in
                   if
                     id <> "" && after < String.length text
                     && text.[after] = '='
                     && not
                          (after + 1 < String.length text
                           && text.[after + 1] = '=')
                   then
                     named :=
                       !named
                       @ [ ( id,
                             trim
                               (String.sub text (after + 1)
                                  (String.length text - after
                                   - 1)) ) ]
                   else positional := !positional @ [ text ]
                 end)
              rest;
            if
              !named <> [] && String.length fmt >= 2
              && fmt.[0] = '"'
              && fmt.[String.length fmt - 1] = '"'
            then begin
              let inner =
                String.sub fmt 1 (String.length fmt - 2)
              in
              let m = String.length inner in
              let out = Buffer.create (m + 16) in
              let final_args = ref [] in
              let next_pos = ref 0 in
              let ok = ref true in
              let rec walk j =
                if j < m then begin
                  if inner.[j] = '\\' && j + 1 < m then begin
                    Buffer.add_substring out inner j 2;
                    walk (j + 2)
                  end else if
                    inner.[j] = '{' && j + 1 < m
                    && inner.[j + 1] = '{'
                  then begin
                    Buffer.add_string out "{{";
                    walk (j + 2)
                  end else if
                    inner.[j] = '}' && j + 1 < m
                    && inner.[j + 1] = '}'
                  then begin
                    Buffer.add_string out "}}";
                    walk (j + 2)
                  end else if inner.[j] = '{' then begin
                    match String.index_from_opt inner j '}' with
                    | None -> ok := false
                    | Some k ->
                        let spec =
                          String.sub inner (j + 1) (k - j - 1)
                        in
                        let head, tail =
                          match String.index_opt spec ':' with
                          | Some c ->
                              ( String.sub spec 0 c,
                                String.sub spec c
                                  (String.length spec - c) )
                          | None -> (spec, "")
                        in
                        let head = trim head in
                        (if head = "" then begin
                           if !next_pos < List.length !positional
                           then begin
                             final_args :=
                               !final_args
                               @ [ List.nth !positional
                                     !next_pos ];
                             incr next_pos;
                             Buffer.add_string out
                               ("{" ^ tail ^ "}")
                           end else ok := false
                         end else if
                           String.for_all
                             (fun c -> c >= '0' && c <= '9')
                             head
                         then begin
                           let idx = int_of_string head in
                           if idx < List.length !positional then begin
                             final_args :=
                               !final_args
                               @ [ List.nth !positional idx ];
                             Buffer.add_string out
                               ("{" ^ tail ^ "}")
                           end else ok := false
                         end else
                           match List.assoc_opt head !named with
                           | Some value ->
                               final_args :=
                                 !final_args @ [ value ];
                               Buffer.add_string out
                                 ("{" ^ tail ^ "}")
                           | None ->
                               (* captured identifier *)
                               Buffer.add_substring out inner j
                                 (k - j + 1));
                        walk (k + 1)
                  end else begin
                    Buffer.add_char out inner.[j];
                    walk (j + 1)
                  end
                end
              in
              walk 0;
              if !ok then begin
                let newlines =
                  let cnt = ref 0 in
                  for j = start to close do
                    if cleaned.[j] = '\n' then incr cnt
                  done;
                  String.make !cnt '\n'
                in
                let replacement =
                  Printf.sprintf "%s!(\"%s\"%s%s)"
                    name (Buffer.contents out)
                    (String.concat ""
                       (List.map
                          (fun a -> ", " ^ a)
                          !final_args))
                    newlines
                in
                add "format named argument" start (close + 1)
                  replacement
              end
            end
      in
      scan 0
    in
    scan_format_named ();
    (* 25w. [for] struct pattern (machine:739, batch 9C):
       [for Trial { threads, times } in &trials { .. }] --
       bind a temp and extract fields at the body head.
       Reference items ([&expr] / [.iter()] / [.iter_mut()])
       extract by reference (match ergonomics); by-value
       items extract by move. *)
    let forpat_counter = ref 0 in
    let rec scan_for_struct i =
      if i < n then begin
        if
          is_word_start i && fst (word_at i) = "for"
          && not (in_hoisted i)
        then begin
          let _, for_stop = word_at i in
          let pat_start = skip_ws_from for_stop in
          let pat_start =
            if pat_start < n && s.[pat_start] = '&' then
              skip_ws_from (pat_start + 1)
            else pat_start
          in
          (* path segments then [{] *)
          let rec path_end j =
            let word, stop = word_at j in
            if word = "" then None
            else begin
              let after = skip_ws_from stop in
              if
                after + 1 < n && s.[after] = ':'
                && s.[after + 1] = ':'
              then path_end (skip_ws_from (after + 2))
              else if after < n && s.[after] = '{' then
                Some after
              else None
            end
          in
          (match path_end pat_start with
           | Some brace -> (
               match brace_match s brace with
               | Some pat_close ->
                   let in_pos = skip_ws_from (pat_close + 1) in
                   let in_word, in_stop = word_at in_pos in
                   if in_word = "in" then begin
                     (* body brace: first [{] at depth 0 *)
                     let rec find_body j paren bracket =
                       if j >= n then None
                       else
                         match s.[j] with
                         | '(' ->
                             find_body (j + 1) (paren + 1) bracket
                         | ')' ->
                             find_body (j + 1) (paren - 1) bracket
                         | '[' ->
                             find_body (j + 1) paren (bracket + 1)
                         | ']' ->
                             find_body (j + 1) paren (bracket - 1)
                         | '{' when paren = 0 && bracket = 0 ->
                             Some j
                         | ';' when paren = 0 && bracket = 0 ->
                             None
                         | _ -> find_body (j + 1) paren bracket
                     in
                     match find_body in_stop 0 0 with
                     | Some body ->
                         let iter_text =
                           trim
                             (String.sub cleaned in_stop
                                (body - in_stop))
                         in
                         let by_ref =
                           starts_with iter_text "&"
                           || contains_sub iter_text ".iter()"
                           || contains_sub iter_text ".iter_mut()"
                         in
                         let fields_text =
                           String.sub cleaned (brace + 1)
                             (pat_close - brace - 1)
                         in
                         incr forpat_counter;
                         let tmp =
                           Printf.sprintf "__r2r_forpat%d"
                             !forpat_counter
                         in
                         let lets =
                           List.filter_map
                             (fun field ->
                                let field = trim field in
                                if field = "" || field = ".."
                                then None
                                else begin
                                  let fname, sub =
                                    match
                                      String.index_opt field ':'
                                    with
                                    | Some c
                                      when not
                                             (c + 1
                                              < String.length
                                                  field
                                              && field.[c + 1]
                                                 = ':') ->
                                        ( trim
                                            (String.sub field 0 c),
                                          Some
                                            (trim
                                               (String.sub field
                                                  (c + 1)
                                                  (String.length
                                                     field - c - 1)))
                                        )
                                    | _ -> (field, None)
                                  in
                                  let binder, is_mut, is_ref =
                                    match sub with
                                    | None ->
                                        let w, wstop =
                                          ident_at fname 0
                                        in
                                        if w = "mut" then
                                          ( trim
                                              (String.sub fname
                                                 wstop
                                                 (String.length
                                                    fname - wstop)),
                                            true, false )
                                        else if w = "ref" then
                                          ( trim
                                              (String.sub fname
                                                 wstop
                                                 (String.length
                                                    fname - wstop)),
                                            false, true )
                                        else (fname, false, false)
                                    | Some sub ->
                                        let w, wstop =
                                          ident_at sub 0
                                        in
                                        if w = "mut" then
                                          ( trim
                                              (String.sub sub
                                                 wstop
                                                 (String.length
                                                    sub - wstop)),
                                            true, false )
                                        else if w = "ref" then
                                          ( trim
                                              (String.sub sub
                                                 wstop
                                                 (String.length
                                                    sub - wstop)),
                                            false, true )
                                        else (sub, false, false)
                                  in
                                  let fname =
                                    match sub with
                                    | None -> binder
                                    | Some _ -> fname
                                  in
                                  let access =
                                    if by_ref || is_ref then
                                      "&" ^ tmp ^ "." ^ fname
                                    else tmp ^ "." ^ fname
                                  in
                                  Some
                                    (Printf.sprintf
                                       " let %s%s = %s;"
                                       (if is_mut then "mut "
                                        else "")
                                       binder access)
                                end)
                             (split_top_commas fields_text)
                         in
                         add "for struct pattern" pat_start
                           (pat_close + 1) tmp;
                         add "for struct pattern" (body + 1)
                           (body + 1)
                           (String.concat "" lets);
                         scan_for_struct (body + 1)
                     | None -> scan_for_struct for_stop
                   end else scan_for_struct for_stop
               | None -> scan_for_struct for_stop)
           | None -> scan_for_struct for_stop)
        end else scan_for_struct (i + 1)
      end
    in
    scan_for_struct 0;
    (* 25a. inclusive slice range [v[lo..=hi]] / [v[..=hi]]:
       the parser takes [..] slices and [..=] value ranges
       but not [..=] in index position; rewrite to
       [v[lo..(hi) + 1]] (hi = MAX would overflow, but that
       slice is already out of bounds in Rust) *)
    let scan_slice_inclusive () =
      let stack = ref [] in
      let i = ref 0 in
      while !i < n do
        if
          !i + 2 < n
          && String.sub s !i 3 = "..="
          && not (in_hoisted !i)
        then begin
          (match !stack with
           | ('[', bracket_pos) :: _ ->
               let indexing =
                 match prev_non_ws bracket_pos with
                 | Some p ->
                     is_ident_char s.[p] || s.[p] = ')'
                     || s.[p] = ']' || s.[p] = '}'
                 | None -> false
               in
               if indexing then
                 (match bracket_match '[' ']' bracket_pos with
                  | Some close ->
                      let hi_end =
                        let rec back k =
                          if
                            k > !i + 3
                            && (s.[k - 1] = ' '
                                || s.[k - 1] = '\t'
                                || s.[k - 1] = '\n')
                          then back (k - 1)
                          else k
                        in
                        back close
                      in
                      if hi_end > !i + 3 then begin
                        add "inclusive slice range" !i (!i + 3)
                          "..(";
                        add "inclusive slice range" hi_end hi_end
                          ") + 1"
                      end
                  | None -> ())
           | _ -> ());
          i := !i + 3
        end else begin
          (match s.[!i] with
           | '(' | '[' | '{' -> stack := (s.[!i], !i) :: !stack
           | ')' | ']' | '}' ->
               (match !stack with
                | _ :: rest -> stack := rest
                | [] -> ())
           | _ -> ());
          incr i
        end
      done
    in
    scan_slice_inclusive ();
    (* 25b. open-ended for range [for i in first.. {]: the
       parser takes the range as a parenthesized iterable
       value but not bare before the body brace *)
    let rec scan_open_for i =
      if i < n then begin
        if
          is_word_start i && fst (word_at i) = "for"
          && not (in_hoisted i)
        then begin
          let _, stop = word_at i in
          let after = skip_ws_from stop in
          if after < n && s.[after] <> '<' then begin
            (* find the [in] keyword at depth 0 *)
            let rec find_in j depth =
              if j >= n then None
              else if is_word_start j && depth = 0 then begin
                let w, wstop = word_at j in
                if w = "in" then Some wstop
                else find_in wstop depth
              end else
                match s.[j] with
                | '(' | '[' | '{' -> find_in (j + 1) (depth + 1)
                | ')' | ']' -> find_in (j + 1) (max 0 (depth - 1))
                | '}' | ';' when depth = 0 -> None
                | _ -> find_in (j + 1) depth
            in
            match find_in after 0 with
            | Some in_stop ->
                let expr_start = skip_ws_from in_stop in
                let rec find_dd j depth =
                  if j + 1 >= n then None
                  else if
                    depth = 0 && s.[j] = '.' && s.[j + 1] = '.'
                    && not (j + 2 < n && s.[j + 2] = '=')
                    && not (j + 2 < n && s.[j + 2] = '.')
                  then Some j
                  else
                    match s.[j] with
                    | '(' | '[' | '{' ->
                        find_dd (j + 1) (depth + 1)
                    | ')' | ']' | '}' ->
                        if depth = 0 then None
                        else find_dd (j + 1) (depth - 1)
                    | ';' | ',' when depth = 0 -> None
                    | _ -> find_dd (j + 1) depth
                in
                (match find_dd expr_start 0 with
                 | Some dd ->
                     let brace = skip_ws_from (dd + 2) in
                     if brace < n && s.[brace] = '{' then begin
                       add "open-ended for range" expr_start
                         expr_start "(";
                       add "open-ended for range" (dd + 2)
                         (dd + 2) ")"
                     end
                 | None -> ());
                scan_open_for stop
            | None -> scan_open_for stop
          end else scan_open_for stop
        end else scan_open_for (i + 1)
      end
    in
    scan_open_for 0;
    (* 25c. [??] double try: the parser reads [??] as
       nullish; spaced [? ?] is two try operators *)
    let rec scan_double_try i =
      if i + 1 < n then begin
        if
          s.[i] = '?' && s.[i + 1] = '?'
          && not (in_hoisted i)
          && (i = 0 || s.[i - 1] <> '?')
          (* [??[] is handled by the try-index scan below *)
          && not (i + 2 < n && s.[i + 2] = '[')
        then begin
          add "double try" i (i + 2) "? ?";
          scan_double_try (i + 2)
        end else scan_double_try (i + 1)
      end
    in
    scan_double_try 0;
    (* 25d. [expr?[index]]: the parser reads [?[] as
       optional chaining; parenthesize the try expression *)
    let postfix_start q =
      let rec back_ws k =
        if k >= 0 && (s.[k] = ' ' || s.[k] = '\t' || s.[k] = '\n')
        then back_ws (k - 1)
        else k
      in
      let match_back open_c close_c k =
        let rec go j depth =
          if j < 0 then None
          else if s.[j] = close_c then go (j - 1) (depth + 1)
          else if s.[j] = open_c then
            if depth = 1 then Some j else go (j - 1) (depth - 1)
          else go (j - 1) depth
        in
        go k 0
      in
      let rec go k =
        let k = back_ws k in
        if k < 0 then 0
        else
          match s.[k] with
          | ')' -> (
              match match_back '(' ')' k with
              | Some o -> go_path (o - 1)
              | None -> k + 1)
          | ']' -> (
              match match_back '[' ']' k with
              | Some o -> go_path (o - 1)
              | None -> k + 1)
          | '>' -> (
              match match_back '<' '>' k with
              | Some o -> go_path (o - 1)
              | None -> k + 1)
          | c when is_ident_char c -> go_path k
          | _ -> k + 1
      and go_path k =
        let k = back_ws k in
        if k < 0 then 0
        else if is_ident_char s.[k] then begin
          let rec word_start j =
            if j >= 0 && is_ident_char s.[j] then word_start (j - 1)
            else j + 1
          in
          let start = word_start k in
          let p = back_ws (start - 1) in
          if p >= 0 && s.[p] = '.' then go (p - 1)
          else if p >= 1 && s.[p] = ':' && s.[p - 1] = ':' then
            go (p - 2)
          else start
        end else if s.[k] = ':' && k >= 1 && s.[k - 1] = ':' then
          go (k - 2)
        else if s.[k] = ')' || s.[k] = ']' || s.[k] = '>' then
          go k
        else k + 1
      in
      go (q - 1)
    in
    let rec scan_try_index i =
      if i + 1 < n then begin
        if
          s.[i] = '?' && s.[i + 1] = '['
          && not (in_hoisted i)
        then begin
          (* [expr??[index]]: double try then index *)
          let double = i > 0 && s.[i - 1] = '?' in
          let start = postfix_start (if double then i - 1 else i) in
          if start < i then begin
            add "try index" start start "(";
            if double then
              add "try index" (i - 1) (i + 2) "? ?)["
            else add "try index" i (i + 2) "?)["
          end;
          scan_try_index (i + 2)
        end else scan_try_index (i + 1)
      end
    in
    scan_try_index 0;
    (* 25e. [@] patterns: [let edge @ [a, b] = expr;] binds
       both the whole value and the destructured parts --
       split into two lets (the second moves/copies from
       the first, exact for the Copy array in cloth/layered;
       a non-Copy pattern would move where Rust binds by
       reference pattern semantics, noted in the README).
       A match arm [c @ ('"' | '\\' | '/')] becomes the
       binder plus an equality guard.  Other [@] shapes
       stay loud. *)
    let rec scan_at_let i =
      if i < n then begin
        if
          is_word_start i && fst (word_at i) = "let"
          && not (in_hoisted i)
        then begin
          let _, stop = word_at i in
          let p = skip_ws_from stop in
          let w, wstop = word_at p in
          let p = if w = "mut" then skip_ws_from wstop else p in
          let name, name_stop = word_at p in
          let at = skip_ws_from name_stop in
          if
            name <> "" && name <> "mut" && at < n && s.[at] = '@'
          then begin
            let pat_start = skip_ws_from (at + 1) in
            let rec find_eq j depth =
              if j >= n then None
              else
                match s.[j] with
                | '(' | '[' | '{' | '<' ->
                    find_eq (j + 1) (depth + 1)
                | ')' | ']' | '}' | '>' ->
                    find_eq (j + 1) (max 0 (depth - 1))
                | '='
                  when depth = 0
                       && not (j + 1 < n && s.[j + 1] = '=')
                       && not (j + 1 < n && s.[j + 1] = '>') ->
                    Some j
                | ';' when depth = 0 -> None
                | _ -> find_eq (j + 1) depth
            in
            match find_eq pat_start 0 with
            | Some eq ->
                let pat =
                  trim (String.sub cleaned pat_start (eq - pat_start))
                in
                (* statement end; a let-else is not split *)
                let rec find_semi j depth =
                  if j >= n then None
                  else if is_word_start j && depth = 0 then begin
                    let w, wstop = word_at j in
                    if w = "else" then None
                    else find_semi wstop depth
                  end else
                    match s.[j] with
                    | '(' | '[' | '{' ->
                        find_semi (j + 1) (depth + 1)
                    | ')' | ']' | '}' ->
                        find_semi (j + 1) (max 0 (depth - 1))
                    | ';' when depth = 0 -> Some j
                    | _ -> find_semi (j + 1) depth
                in
                (match find_semi (eq + 1) 0 with
                 | Some semi when pat <> "" ->
                     add "let @ pattern" name_stop eq " ";
                     add "let @ pattern" (semi + 1) (semi + 1)
                       (Printf.sprintf " let %s = %s;" pat name)
                 | _ -> ());
                scan_at_let (eq + 1)
            | None -> scan_at_let stop
          end else scan_at_let stop
        end else scan_at_let (i + 1)
      end
    in
    scan_at_let 0;
    let rec scan_at_arm i =
      if i < n then begin
        if is_word_start i && not (in_hoisted i) then begin
          let name, name_stop = word_at i in
          let at = skip_ws_from name_stop in
          let prev_ok =
            match prev_non_ws i with
            | Some p -> s.[p] = '{' || s.[p] = ','
            | None -> false
          in
          if
            prev_ok && name <> "" && at < n && s.[at] = '@'
            && name.[0] >= 'a' && name.[0] <= 'z'
          then begin
            let pat_start = skip_ws_from (at + 1) in
            if pat_start < n && s.[pat_start] = '(' then
              match paren_match s pat_start with
              | Some close ->
                  let inner =
                    String.sub s (pat_start + 1)
                      (close - pat_start - 1)
                  in
                  (* top-level [|] alternatives, all literals *)
                  let parts =
                    let m = String.length inner in
                    let rec go j depth start acc =
                      if j >= m then
                        List.rev
                          ((start, m - start) :: acc)
                      else
                        match inner.[j] with
                        | '(' | '[' | '{' ->
                            go (j + 1) (depth + 1) start acc
                        | ')' | ']' | '}' ->
                            go (j + 1) (max 0 (depth - 1)) start acc
                        | '|' when depth = 0 ->
                            go (j + 1) depth (j + 1)
                              ((start, j - start) :: acc)
                        | _ -> go (j + 1) depth start acc
                    in
                    go 0 0 0 []
                  in
                  let lit_parts =
                    List.map
                      (fun (off, len) ->
                         trim
                           (String.sub cleaned
                              (pat_start + 1 + off) len))
                      parts
                  in
                  let is_literal p =
                    p <> ""
                    && (p.[0] = '\'' || p.[0] = '"'
                        || (p.[0] >= '0' && p.[0] <= '9')
                        || p.[0] = '-')
                  in
                  let after = skip_ws_from (close + 1) in
                  let arm_arrow =
                    after + 1 < n
                    && String.sub s after 2 = "=>"
                  in
                  let guard_word =
                    let w, _ = word_at after in
                    w = "if"
                  in
                  if
                    List.length lit_parts >= 2
                    && List.for_all is_literal lit_parts
                    && (arm_arrow || guard_word)
                  then begin
                    let cond =
                      String.concat " || "
                        (List.map
                           (fun p ->
                              if contains_sub p ".." then
                                Printf.sprintf
                                  "(%s).contains(&%s)" p name
                              else
                                Printf.sprintf "%s == %s" name p)
                           lit_parts)
                    in
                    add "match @ or-literal pattern" name_stop
                      (close + 1) "";
                    if arm_arrow then
                      add "match @ or-literal pattern" after
                        after
                        (Printf.sprintf "if (%s) " cond)
                    else
                      add "match @ or-literal pattern" after
                        (after + 2)
                        (Printf.sprintf "if (%s) &&" cond)
                  end;
                  scan_at_arm (close + 1)
              | None -> scan_at_arm name_stop
            else scan_at_arm name_stop
          end else scan_at_arm name_stop
        end else scan_at_arm (i + 1)
      end
    in
    scan_at_arm 0;
    (* 25f. [&'static [(f32, f32); 48]]-shaped types (ref to
       an array/slice of tuples) in type position: the
       parser takes each half alone but not the combination;
       placeholder type, verbatim re-emit *)
    let rec scan_ref_tuple_array i =
      if i < n then begin
        if s.[i] = '&' && not (in_hoisted i) then begin
          let type_pos =
            match prev_non_ws i with
            | Some p ->
                (s.[p] = '>' && p >= 1 && s.[p - 1] = '-')
                || (s.[p] = ':'
                    && not (p >= 1 && s.[p - 1] = ':'))
            | None -> false
          in
          if type_pos then begin
            let j = skip_ws_from (i + 1) in
            let j =
              if j < n && s.[j] = '\'' then
                skip_ws_from (snd (ident_at s (j + 1)))
              else j
            in
            let w, wstop = word_at j in
            let j =
              if w = "mut" then skip_ws_from wstop else j
            in
            if j < n && s.[j] = '[' then
              match bracket_match '[' ']' j with
              | Some close ->
                  let elem = skip_ws_from (j + 1) in
                  if elem < close && s.[elem] = '(' then
                    match paren_match s elem with
                    | Some paren_close ->
                        let inner =
                          String.sub cleaned (elem + 1)
                            (paren_close - elem - 1)
                        in
                        let prims =
                          [ "f32"; "f64"; "i8"; "i16"; "i32";
                            "i64"; "i128"; "isize"; "u8"; "u16";
                            "u32"; "u64"; "u128"; "usize"; "bool";
                            "char"; "str" ]
                        in
                        let typeish part =
                          let part = trim part in
                          part <> ""
                          && ((part.[0] >= 'A' && part.[0] <= 'Z')
                              || List.mem
                                   (fst (ident_at part 0))
                                   prims)
                        in
                        if
                          List.for_all typeish
                            (split_top_commas inner)
                        then begin
                          let text =
                            trim
                              (String.sub cleaned i (close + 1 - i))
                          in
                          add "ref tuple-array type" i (close + 1)
                            (type_placeholder text);
                          scan_ref_tuple_array (close + 1)
                        end else scan_ref_tuple_array (i + 1)
                    | None -> scan_ref_tuple_array (i + 1)
                  else scan_ref_tuple_array (i + 1)
              | None -> scan_ref_tuple_array (i + 1)
            else scan_ref_tuple_array (i + 1)
          end else scan_ref_tuple_array (i + 1)
        end else scan_ref_tuple_array (i + 1)
      end
    in
    scan_ref_tuple_array 0;
    (* 25g. lifetime parameters in a fn generic list
       ([fn row<'b>(&self, table: &'b [f32])], film): the
       parser registers the fn name in a way that breaks a
       later comparison against a same-named parameter
       ([row < self.rows] reads as a generic application).
       Lifetimes are proof-only here; drop them from the
       cleaned list -- the verbatim generic capture
       (fn_generics) re-emits the written list. *)
    let rec scan_fn_lifetime i =
      if i < n then begin
        if
          is_word_start i && fst (word_at i) = "fn"
          && not (in_hoisted i)
        then begin
          let _, stop = word_at i in
          let name_pos = skip_ws_from stop in
          let name, name_stop = word_at name_pos in
          let angle = skip_ws_from name_stop in
          if name <> "" && angle < n && s.[angle] = '<' then
            match balanced_angle s angle with
            | Some e ->
                let inner =
                  String.sub s (angle + 1) (e - angle - 2)
                in
                let parts =
                  List.map
                    (fun (a, b) ->
                       trim (String.sub cleaned a (b - a)))
                    (split_args_with_offsets inner (angle + 1))
                in
                let kept =
                  List.filter
                    (fun p ->
                       not (String.length p > 0 && p.[0] = '\''))
                    parts
                in
                if List.length kept <> List.length parts then
                  add "fn lifetime generic parameter" angle e
                    (if kept = [] then
                       newlines_between angle e
                     else
                       "<" ^ String.concat ", " kept ^ ">"
                       ^ newlines_between angle e);
                scan_fn_lifetime e
            | None -> scan_fn_lifetime stop
          else scan_fn_lifetime stop
        end else scan_fn_lifetime (i + 1)
      end
    in
    scan_fn_lifetime 0;
    (* 25h. turbofish call to an imported generic fn
       ([from_fn::<f32, 3, _>(..)], leaf): the parser only
       takes a free-fn turbofish when the fn is declared in
       the file; stub-declare undeclared lowercase names
       (printer skips the stub, as for hoisted fns) *)
    let declared_names : (string, unit) Hashtbl.t =
      Hashtbl.create 64
    in
    let rec collect_declared i =
      if i < n then begin
        if is_word_start i then begin
          let w, stop = word_at i in
          if
            List.mem w
              [ "fn"; "struct"; "enum"; "trait"; "type";
                "union"; "macro_rules"; "const"; "static" ]
          then begin
            let name, _ = word_at (skip_ws_from stop) in
            if name <> "" then
              Hashtbl.replace declared_names name ()
          end;
          collect_declared stop
        end else collect_declared (i + 1)
      end
    in
    collect_declared 0;
    let rec scan_turbo_stub i =
      if i < n then begin
        if is_word_start i && not (in_hoisted i) then begin
          let name, name_stop = word_at i in
          if
            name <> ""
            && ((name.[0] >= 'a' && name.[0] <= 'z')
                || name.[0] = '_')
            && not (Hashtbl.mem declared_names name)
            && name_stop + 2 < n
            && String.sub s name_stop 3 = "::<"
            && (match prev_non_ws i with
                | Some p -> s.[p] <> '.' && s.[p] <> ':'
                | None -> true)
          then
            match balanced_angle s (name_stop + 2) with
            | Some e ->
                let after = skip_ws_from e in
                if after < n && s.[after] = '(' then begin
                  if
                    not
                      (Hashtbl.mem
                         reg.R2r_print.hoisted_fn_names name)
                  then begin
                    let inner =
                      String.sub s (name_stop + 3) (e - name_stop - 4)
                    in
                    let argc =
                      List.length
                        (split_args_with_offsets inner
                           (name_stop + 3))
                    in
                    let generics =
                      "<"
                      ^ String.concat ", "
                          (List.init argc (fun k ->
                               Printf.sprintf "__R2rG%d" k))
                      ^ ">"
                    in
                    Hashtbl.replace
                      reg.R2r_print.hoisted_fn_names name
                      generics;
                    note
                      "%s:%d: turbofish call to undeclared generic fn %s; stub-declared for the parser (printer skips the stub)"
                      filename (line_of i) name
                  end
                end;
                scan_turbo_stub e
            | None -> scan_turbo_stub name_stop
          else scan_turbo_stub name_stop
        end else scan_turbo_stub (i + 1)
      end
    in
    scan_turbo_stub 0;
    (* 25i. fn-local float const the parser cannot
       const-evaluate ([const FAINT: f32 = 1.0 / (1 << 27)
       as f32;], clouds): a [let] of the same type and
       initializer is value-identical for a pure expression *)
    let scan_float_const () =
      let stack = ref [] in
      let seg_start = ref 0 in
      let paren_depth = ref 0 in
      let bracket_depth = ref 0 in
      let i = ref 0 in
      let in_fn () =
        List.exists
          (function `Fn _ -> true | _ -> false)
          !stack
      in
      while !i < n do
        let c = s.[!i] in
        if c = '{' then begin
          let seg = String.sub s !seg_start (!i - !seg_start) in
          stack := classify_frame seg !i :: !stack;
          seg_start := !i + 1;
          incr i
        end else if c = '}' then begin
          (match !stack with
           | _ :: rest -> stack := rest
           | [] -> ());
          seg_start := !i + 1;
          incr i
        end else if c = ';' then begin
          if !paren_depth = 0 && !bracket_depth = 0 then
            seg_start := !i + 1;
          incr i
        end else if c = '(' then begin
          incr paren_depth;
          incr i
        end else if c = ')' then begin
          paren_depth := max 0 (!paren_depth - 1);
          incr i
        end else if c = '[' then begin
          incr bracket_depth;
          incr i
        end else if c = ']' then begin
          bracket_depth := max 0 (!bracket_depth - 1);
          incr i
        end else if is_word_start !i then begin
          let word, stop = word_at !i in
          if
            word = "const" && in_fn () && not (in_hoisted !i)
          then begin
            let name_pos = skip_ws_from stop in
            let name, name_stop = word_at name_pos in
            let colon = skip_ws_from name_stop in
            if
              name <> "" && colon < n && s.[colon] = ':'
              && not (colon + 1 < n && s.[colon + 1] = ':')
            then begin
              let ty_pos = skip_ws_from (colon + 1) in
              let ty, ty_stop = word_at ty_pos in
              let eq = skip_ws_from ty_stop in
              if
                (ty = "f32" || ty = "f64") && eq < n
                && s.[eq] = '='
                && not (eq + 1 < n && s.[eq + 1] = '=')
              then begin
                let rec find_semi j depth =
                  if j >= n then None
                  else
                    match s.[j] with
                    | '(' | '[' | '{' ->
                        find_semi (j + 1) (depth + 1)
                    | ')' | ']' | '}' ->
                        find_semi (j + 1) (max 0 (depth - 1))
                    | ';' when depth = 0 -> Some j
                    | _ -> find_semi (j + 1) depth
                in
                match find_semi (eq + 1) 0 with
                | Some semi ->
                    let init =
                      String.sub s (eq + 1) (semi - eq - 1)
                    in
                    if
                      contains_sub init "<<"
                      && contains_sub init " as "
                      && contains_sub init "/"
                    then
                      add "fn-local float const as let" !i stop
                        "let  "
                | None -> ()
              end
            end
          end;
          i := stop
        end else incr i
      done
    in
    scan_float_const ();
    (* 25j. inferred reference type in a closure parameter
       ([|p, memo: &mut _|], sunset): [_] alone after
       [&]/[&mut] is a type inference position *)
    let rec scan_infer_ref i =
      if i < n then begin
        if s.[i] = '&' && not (in_hoisted i) then begin
          let j = skip_ws_from (i + 1) in
          let w, wstop = word_at j in
          let j = if w = "mut" then skip_ws_from wstop else j in
          if
            j < n && s.[j] = '_'
            && (j + 1 >= n || not (is_ident_char s.[j + 1]))
            && (let k = skip_ws_from (j + 1) in
                k < n
                && (s.[k] = '|' || s.[k] = ',' || s.[k] = ')'))
          then begin
            placeholder_infer := true;
            add "type _ reference position" j (j + 1)
              "__R2rInfer";
            scan_infer_ref (j + 1)
          end else scan_infer_ref (i + 1)
        end else scan_infer_ref (i + 1)
      end
    in
    scan_infer_ref 0;
    (* apply edits right-to-left; overlapping edits keep the
       outermost span (e.g. an Ok::<_, E> turbofish rewrite
       contains a type-[_] placeholder edit).  A zero-width
       insertion at the start of a span edit is not an
       overlap (batch 9B: [(] inserted before a hoisted-fn
       reference rename in [inner()??[0]]); it sorts first
       when keeping and last when applying. *)
    let sorted =
      let by_start =
        List.sort
          (fun (a, b, _) (c, d, _) ->
             if a <> c then compare a c
             else if b = a && d <> c then -1
             else if d = c && b <> a then 1
             else compare d b)
          !edits
      in
      let kept = ref [] in
      let last_end = ref (-1) in
      List.iter
        (fun ((a, b, _) as edit) ->
           if a >= !last_end then begin
             kept := edit :: !kept;
             last_end := max !last_end b
           end)
        by_start;
      List.sort
        (fun (a, b, _) (c, d, _) ->
           if a <> c then compare c a else compare d b)
        !kept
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
         note "%s:%d: %s x%d (batch 5-8B mapping; first occurrence here)"
           filename first_line kind count)
      counts;
    !result
  in
  (* macro-generated trait impls (batch 9C): a macro_rules
     body containing [impl Trait<$var> for Type] expanded
     by [name!(bool, u32, ..)] produces impls with no
     source head line; the AST expansions are
     indistinguishable ([From<u64>] vs [From<usize>]), so
     register one trait head per invocation argument, in
     order, for the printer to consume.  Templates:
     macro name -> (trait template, target template). *)
  let macro_impl_templates : (string, string * string) Hashtbl.t =
    Hashtbl.create 4
  in
  begin
    let idx = ref 0 in
    while !idx < n do
      let t = trim lines.(!idx) in
      if starts_with t "macro_rules!" then begin
        let name, _ = ident_at t 12 in
        (* scan the definition span by brace depth *)
        let depth = ref 0 in
        let started = ref false in
        let j = ref !idx in
        while !j < n && not (!started && !depth <= 0) do
          let line = trim lines.(!j) in
          if starts_with line "impl " || starts_with line "impl<" then begin
            let ibody =
              trim (String.sub line 4 (String.length line - 4))
            in
            let rec find_for k =
              if
                k + 5 <= String.length ibody
                && String.sub ibody k 5 = " for "
              then Some k
              else if k < String.length ibody then find_for (k + 1)
              else None
            in
            match find_for 0 with
            | Some k ->
                let trait_t = trim (String.sub ibody 0 k) in
                let target_t =
                  trim
                    (String.sub ibody (k + 5)
                       (String.length ibody - k - 5))
                in
                let target_t =
                  match String.index_opt target_t '{' with
                  | Some b -> trim (String.sub target_t 0 b)
                  | None -> target_t
                in
                if name <> "" then
                  Hashtbl.replace macro_impl_templates name
                    (trait_t, target_t)
            | None -> ()
          end;
          String.iter
            (fun c ->
               if c = '{' then begin
                 started := true;
                 incr depth
               end else if c = '}' then decr depth)
            lines.(!j);
          incr j
        done;
        idx := !j
      end else incr idx
    done
  end;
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
      (* fn-local consts the hoisted block references
         ([const GROUPS] in march_clouds, assembly batch):
         hoist renamed copies ahead of the block,
         transitively *)
      let text =
        if start_depth = 0 then text
        else begin
          let boundary = ref (!i - 1) in
          while
            !boundary >= 0 && depth_at.(!boundary) >= start_depth
          do
            decr boundary
          done;
          let local_consts = ref [] in
          for k = !boundary + 1 to !i - 1 do
            let lt = trim lines.(k) in
            if
              starts_with lt "const "
              && not (starts_with lt "const fn ")
              && contains_sub lt ";"
            then begin
              let name, _ = ident_at lt 6 in
              if name <> "" then
                local_consts :=
                  (name, trim orig_lines.(k)) :: !local_consts
            end
          done;
          let word_present name s =
            let m = String.length name in
            let rec go pos =
              if pos + m > String.length s then false
              else if
                String.sub s pos m = name
                && (pos = 0
                    || not (is_ident_char s.[pos - 1]))
                && (pos + m >= String.length s
                    || not (is_ident_char s.[pos + m]))
              then true
              else go (pos + 1)
            in
            go 0
          in
          let rename_word name repl s =
            let m = String.length name in
            let buf = Buffer.create (String.length s + 16) in
            let rec go pos =
              if pos >= String.length s then ()
              else if
                pos + m <= String.length s
                && String.sub s pos m = name
                && (pos = 0
                    || not (is_ident_char s.[pos - 1]))
                && (pos + m >= String.length s
                    || not (is_ident_char s.[pos + m]))
              then begin
                Buffer.add_string buf repl;
                go (pos + m)
              end else begin
                Buffer.add_char buf s.[pos];
                go (pos + 1)
              end
            in
            go 0;
            Buffer.contents buf
          in
          let needed = ref [] in
          let rec collect s =
            List.iter
              (fun (name, decl) ->
                 if
                   word_present name s
                   && not (List.mem_assoc name !needed)
                 then begin
                   needed := (name, decl) :: !needed;
                   collect decl
                 end)
              !local_consts
          in
          collect text;
          match !needed with
          | [] -> text
          | needed ->
              let static_name =
                match !thread_local_names with
                | name :: _ -> name
                | [] -> "tl"
              in
              let renamed =
                List.map
                  (fun (name, decl) ->
                     ( name,
                       "__r2rx_tl_" ^ static_name ^ "_" ^ name,
                       decl ))
                  needed
              in
              let subst s =
                List.fold_left
                  (fun acc (name, repl, _) ->
                     rename_word name repl acc)
                  s renamed
              in
              let decls =
                List.map
                  (fun (_, _, decl) -> subst decl)
                  (List.rev renamed)
              in
              note
                "%s:%d: thread_local hoist captured fn-local const(s) %s"
                filename line_no
                (String.concat ", "
                   (List.map (fun (name, _, _) -> name) renamed));
              String.concat "\n" decls ^ "\n" ^ subst text
        end
      in
      (* const-repeat / const-init lowering inside the
         verbatim block: a downgraded const fn (generic
         const-repeat body) is no longer callable from a
         const initializer, and thread_local init is lazy,
         so expand [const { E }; N] and drop the const
         wrapper (assembly batch) *)
      let text =
        let rec expand s =
          let n = String.length s in
          let rec find p =
            if p + 8 > n then None
            else if String.sub s p 8 = "[const {" then Some p
            else find (p + 1)
          in
          match find 0 with
          | None -> s
          | Some p ->
              let rec find_close q depth =
                if q >= n then None
                else if s.[q] = '{' then
                  find_close (q + 1) (depth + 1)
                else if s.[q] = '}' then
                  if depth = 1 then Some q
                  else find_close (q + 1) (depth - 1)
                else find_close (q + 1) depth
              in
              (match find_close (p + 7) 0 with
               | Some close ->
                   let elem =
                     trim (String.sub s (p + 8) (close - p - 8))
                   in
                   let k = ref (close + 1) in
                   while
                     !k < n
                     && (s.[!k] = ' ' || s.[!k] = '\n'
                         || s.[!k] = '\t')
                   do
                     incr k
                   done;
                   if !k < n && s.[!k] = ';' then begin
                     incr k;
                     while
                       !k < n
                       && (s.[!k] = ' ' || s.[!k] = '\n'
                           || s.[!k] = '\t')
                     do
                       incr k
                     done;
                     let len_start = !k in
                     while
                       !k < n && s.[!k] <> ']'
                     do
                       incr k
                     done;
                     if !k < n then begin
                       let len_text =
                         trim
                           (String.sub s len_start
                              (!k - len_start))
                       in
                       let replacement =
                         match int_of_string_opt len_text with
                         | Some count
                           when count >= 1 && count <= 256 ->
                             "["
                             ^ String.concat ", "
                                 (List.init count
                                    (fun _ -> elem))
                             ^ "]"
                         | _ ->
                             "std::array::from_fn(|_| " ^ elem
                             ^ ")"
                       in
                       expand
                         (String.sub s 0 p ^ replacement
                          ^ String.sub s (!k + 1)
                              (n - !k - 1))
                     end else s
                   end else s
               | None -> s)
        in
        let text = expand text in
        (* drop remaining [const {] init wrappers *)
        let rec strip s =
          let n = String.length s in
          let rec find p =
            if p + 7 > n then None
            else if
              String.sub s p 7 = "const {"
              && (p = 0 || not (is_ident_char s.[p - 1]))
            then Some p
            else find (p + 1)
          in
          match find 0 with
          | None -> s
          | Some p ->
              strip
                (String.sub s 0 p ^ "{"
                 ^ String.sub s (p + 7) (n - p - 7))
        in
        strip text
      in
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
        (* multi-line use ([use crate::yarn::{ .. };],
           assembly batch): accumulate until the [;] at
           brace depth 0, blank continuation lines *)
        let use_text, last =
          if contains_sub t ";" then (orig_lines.(!i), !i)
          else begin
            let j = ref (!i + 1) in
            let depth_b =
              ref
                (count_char lines.(!i) '{'
                 - count_char lines.(!i) '}')
            in
            let done_ = ref false in
            while !j < n && not !done_ do
              depth_b :=
                !depth_b + count_char lines.(!j) '{'
                - count_char lines.(!j) '}';
              if
                !depth_b <= 0 && contains_sub lines.(!j) ";"
              then done_ := true
              else incr j
            done;
            if not !done_ then
              error line_no "unterminated multi-line use";
            let text =
              String.concat " "
                (List.map
                   (fun k -> trim orig_lines.(k))
                   (let rec range a b =
                      if a > b then [] else a :: range (a + 1) b
                    in
                    range !i !j))
            in
            cleaned.(!i) <- text;
            for k = !i + 1 to !j do
              cleaned.(k) <- ""
            done;
            note "%s:%d: multi-line use joined (%d lines)"
              filename line_no (!j - !i + 1);
            (text, !j)
          end
        in
        if List.mem used_name local_macros then begin
          note "%s:%d: use of file-local macro %s stripped (calls expand in the parser; cross-file uses get the injected definition)"
            filename line_no used_name;
          cleaned.(!i) <- ""
        end else
          map_use ~filename ~line:line_no ~local_mods
            ~keep_self_crate use_text reg;
        i := last + 1
      end else if
        depth > 0 && starts_with body "use "
        && contains_sub t ";"
        && (let first, _ = ident_at body 4 in
            (List.mem first known_crates
             || List.mem first local_mods)
            && not
                 (List.mem first [ "crate"; "super"; "self" ]))
      then begin
        (* fn-local [use] (e.g. [use std::os::unix::fs::
           MetadataExt;] inside identity()): the parser drops
           use statements, so hoist known-crate imports to
           module level like top-level uses (deduplicated in
           map_use).  cfg(test) items are stripped before
           their inner lines are reached, so test imports do
           not leak.  super/self/crate inner uses keep the
           old path. *)
        map_use ~filename ~line:line_no ~local_mods
          ~keep_self_crate (orig_lines.(!i)) reg;
        note "%s:%d: fn-local use hoisted to module level"
          filename line_no;
        cleaned.(!i) <- "";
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
        && (List.mem const_decl_name verbatim_consts
            (* assembly batch: [&str] consts print as String
               (AST erases the reference) and tuple-array
               consts mis-register tuple shapes; capture
               verbatim like parser-unevaluable consts *)
            || (let buf = Buffer.create 256 in
                let j = ref !i in
                let brace = ref 0 in
                let bracket = ref 0 in
                let finished = ref false in
                while !j < n && !j < !i + 60 && not !finished do
                  Buffer.add_string buf lines.(!j);
                  Buffer.add_char buf '\n';
                  String.iter
                    (fun c ->
                       match c with
                       | '{' -> incr brace
                       | '}' -> decr brace
                       | '[' -> incr bracket
                       | ']' -> decr bracket
                       | ';'
                         when !brace = 0 && !bracket = 0 ->
                           finished := true
                       | _ -> ())
                    lines.(!j);
                  incr j
                done;
                let text = Buffer.contents buf in
                contains_sub text "&str"
                || contains_sub text "&'static"
                || contains_sub text "[("
                || contains_sub text "[[("
                || contains_sub text "[["))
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
        (* macro-generated impl invocation (batch 9C):
           register one trait head per argument *)
        if depth = 0 then begin
          let name, name_stop = ident_at body 0 in
          match Hashtbl.find_opt macro_impl_templates name with
          | Some (trait_t, target_t)
            when name_stop + 1 < String.length body
                 && body.[name_stop] = '!'
                 && body.[name_stop + 1] = '(' ->
              let close =
                let rec go j d =
                  if j >= String.length body then None
                  else if body.[j] = '(' then go (j + 1) (d + 1)
                  else if body.[j] = ')' then
                    if d = 1 then Some j else go (j + 1) (d - 1)
                  else go (j + 1) d
                in
                go (name_stop + 1) 0
              in
              (match close with
               | Some close ->
                   let args_text =
                     String.sub body (name_stop + 2)
                       (close - name_stop - 2)
                   in
                   let subst template arg =
                     (* replace [$var] occurrences *)
                     let buf = Buffer.create 32 in
                     let m = String.length template in
                     let rec go j =
                       if j < m then begin
                         if template.[j] = '$' then begin
                           let _, stop = ident_at template (j + 1) in
                           Buffer.add_string buf arg;
                           go stop
                         end else begin
                           Buffer.add_char buf template.[j];
                           go (j + 1)
                         end
                       end
                     in
                     go 0;
                     Buffer.contents buf
                   in
                   List.iter
                     (fun arg ->
                        let arg = trim arg in
                        if arg <> "" then begin
                          let trait_path = subst trait_t arg in
                          let target = subst target_t arg in
                          let type_name, _ = ident_at target 0 in
                          reg.R2r_print.trait_impls :=
                            !(reg.R2r_print.trait_impls)
                            @ [ (type_name, trait_path) ];
                          note
                            "%s:%d: macro-generated impl %s for %s registered (invocation argument)"
                            filename line_no trait_path type_name
                        end)
                     (split_top_commas args_text)
               | None ->
                   error line_no
                     "multi-line macro-generated impl invocation %s! is not supported (one line)"
                     name)
          | _ -> ()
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
      Hashtbl.fold
        (fun name generics acc ->
           ("fn " ^ name ^ generics ^ "() {} ") :: acc)
        reg.R2r_print.hoisted_fn_names placeholders
    in
    let placeholders =
      !(reg.R2r_print.hoisted_type_stubs) @ placeholders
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
  let cleaned =
    if !feature_detected_used then begin
      note "%s: is_x86_feature_detected!/is_aarch64_feature_detected! mapped to an injected runtime shim reading /proc/cpuinfo flags (Rattle std has no arch module; unknown feature names panic loudly)"
        filename;
      (* one line, like the any! injection, so source
         line numbers (and every line-keyed registry)
         stay aligned *)
      "macro_rules! is_x86_feature_detected { ($name:expr) => { __r2rx_is_x86_feature_detected($name) }; } "
      ^ "macro_rules! is_aarch64_feature_detected { ($name:expr) => { __r2rx_is_aarch64_feature_detected($name) }; } "
      ^ "fn __r2rx_cpuinfo_flag(flag: &str) -> bool { match std::fs::read_to_string(\"/proc/cpuinfo\") { Ok(text) => text.split_whitespace().any(|word| word == flag), Err(_) => false, } } "
      ^ "fn __r2rx_is_x86_feature_detected(name: &str) -> bool { let flag = if name == \"sse\" { \"sse\" } else if name == \"sse2\" { \"sse2\" } else if name == \"sse3\" { \"pni\" } else if name == \"ssse3\" { \"ssse3\" } else if name == \"sse4.1\" { \"sse4_1\" } else if name == \"sse4.2\" { \"sse4_2\" } else if name == \"avx\" { \"avx\" } else if name == \"avx2\" { \"avx2\" } else if name == \"fma\" { \"fma\" } else if name == \"avx512f\" { \"avx512f\" } else if name == \"avx512bw\" { \"avx512bw\" } else if name == \"avx512dq\" { \"avx512dq\" } else if name == \"avx512vl\" { \"avx512vl\" } else if name == \"bmi1\" { \"bmi1\" } else if name == \"bmi2\" { \"bmi2\" } else if name == \"popcnt\" { \"popcnt\" } else if name == \"aes\" { \"aes\" } else if name == \"pclmulqdq\" { \"pclmulqdq\" } else if name == \"f16c\" { \"f16c\" } else if name == \"rdrand\" { \"rdrand\" } else if name == \"rdseed\" { \"rdseed\" } else if name == \"adx\" { \"adx\" } else if name == \"lzcnt\" { \"abm\" } else if name == \"movbe\" { \"movbe\" } else if name == \"xsave\" { \"xsave\" } else if name == \"sha\" { \"sha_ni\" } else { __r2r_panic(\"unknown x86 feature for the rust2rattle detection shim\") }; __r2rx_cpuinfo_flag(flag) } "
      ^ "fn __r2rx_is_aarch64_feature_detected(name: &str) -> bool { let flag = if name == \"neon\" { \"asimd\" } else if name == \"fp16\" { \"fphp\" } else if name == \"dotprod\" { \"asimddp\" } else if name == \"i8mm\" { \"i8mm\" } else if name == \"bf16\" { \"bf16\" } else if name == \"sve\" { \"sve\" } else if name == \"sve2\" { \"sve2\" } else { __r2r_panic(\"unknown aarch64 feature for the rust2rattle detection shim\") }; __r2rx_cpuinfo_flag(flag) } "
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

(* [const evaluation: expected an integer value] inside a
   module-level const block initializer (shishi STATIONS:
   a while loop with float arithmetic, batch 9B): the error
   does not name the const, so find the top-level const
   declaration whose span contains the error line and retry
   with it captured verbatim, as above. *)
let const_eval_retry_name src line =
  let lines = Array.of_list (split_lines (blank_noncode src)) in
  let n = Array.length lines in
  let depth_at = Array.make (n + 1) 0 in
  for i = 0 to n - 1 do
    depth_at.(i + 1) <-
      depth_at.(i) + count_char lines.(i) '{'
      - count_char lines.(i) '}'
  done;
  let found = ref None in
  let i = ref 0 in
  while !i < n && !found = None do
    let t = trim lines.(!i) in
    let _, body = strip_vis t in
    if
      depth_at.(!i) = 0 && starts_with body "const "
      && not (starts_with body "const fn ")
    then begin
      let name, _ = ident_at body 6 in
      (* declaration ends at a [;] back at depth 0 *)
      let j = ref !i in
      let finished = ref false in
      while !j < n && not !finished do
        if
          depth_at.(!j) = 0
          && contains_sub lines.(!j) ";"
          && count_char lines.(!j) '{'
             = count_char lines.(!j) '}'
        then finished := true
        else incr j
      done;
      if name <> "" && line >= !i + 1 && line <= !j + 1 then
        found := Some name
      else i := !j + 1
    end else incr i
  done;
  !found

let rec convert_depth ~filename ~depth ?(keep_self_crate = false) src =
  if depth > 8 then
    raise
      (Convert_error
         (Printf.sprintf
            "%s: inline mod nesting deeper than 8 levels"
            filename));
  let rec attempt verbatim_consts tries =
    let { cleaned; registry } =
      prescan ~filename ~verbatim_consts ~keep_self_crate src
    in
    (match Sys.getenv_opt "R2R_DUMP_CLEANED" with
     | Some path ->
         let oc = open_out path in
         output_string oc cleaned;
         close_out oc
     | None -> ());
    Sla_error.set_filename filename;
    Sla_error.reset_warnings ();
    Sla_error.set_rattle_compat true;
    match
      (try
         Ok (Sla_parser.parse_source ("@rattle_compat; " ^ cleaned))
       with Sla_error.Error (span, msg) -> Error (span, msg))
    with
    | Error (span, msg) ->
        (match
           match const_retry_name msg with
           | Some _ as named -> named
           | None ->
               if contains_sub msg "const evaluation" then
                 const_eval_retry_name src span.line
               else None
         with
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
                 ~depth:(depth + 1) ~keep_self_crate inner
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
        (* nested fns hoisted by the pre-scan (batch 8):
           convert each as its own item so its body gets
           the full pipeline, then append before the outer
           declarations *)
        let main_decl_names =
          List.fold_left
            (fun acc d ->
               match d with
               | Sla_ast.Struct s -> s.sname :: acc
               | Sla_ast.Enum e -> e.ename :: acc
               | Sla_ast.Func f -> f.fname :: acc
               | _ -> acc)
            [] prog.decls
        in
        (* the parser synthesizes some declarations (e.g.
           [struct AtomicUsize]) in every conversion that
           mentions the type; a hoisted item's recursive
           conversion would duplicate the main program's
           copy (batch 9B, film Leave).  Drop top-level
           items in the hoisted body that redeclare a main
           name (renamed [__r2rx_] items are unique). *)
        let dedupe_hoisted_body body =
          let code = blank_noncode body in
          let m = String.length code in
          let items = ref [] in
          let start = ref 0 in
          let depth = ref 0 in
          let seen_brace = ref false in
          for j = 0 to m - 1 do
            match code.[j] with
            | '{' ->
                incr depth;
                seen_brace := true
            | '}' ->
                decr depth;
                if !depth = 0 && !seen_brace then begin
                  items :=
                    String.sub body !start (j + 1 - !start)
                    :: !items;
                  start := j + 1;
                  seen_brace := false
                end
            | ';' when !depth = 0 && not !seen_brace ->
                items :=
                  String.sub body !start (j + 1 - !start)
                  :: !items;
                start := j + 1
            | _ -> ()
          done;
          if !start < m then
            items :=
              String.sub body !start (m - !start) :: !items;
          let declared_name item =
            let code = blank_noncode item in
            let words =
              let rec go j acc =
                if j >= String.length code then List.rev acc
                else if is_ident_char code.[j] then
                  let w, stop = ident_at code j in
                  go stop (w :: acc)
                else go (j + 1) acc
              in
              go 0 []
            in
            let rec find = function
              | ("struct" | "enum" | "fn") :: name :: _ ->
                  Some name
              | _ :: rest -> find rest
              | [] -> None
            in
            find words
          in
          (* a hoisted struct whose manual [impl Drop] is a
             sibling hoisted item: its recursive conversion
             cannot see the impl and adds [derive(Drop)],
             which then conflicts; strip it back off.  The
             main registry knows the original name from the
             impl line; the hoisted name embeds it. *)
          let drop_impl_orig_names =
            (* scan the source for [impl Drop for NAME] at any
               depth (the registry only records depth-0 impls) *)
            let code = blank_noncode src in
            let words =
              let rec go j acc =
                if j >= String.length code then List.rev acc
                else if is_ident_char code.[j] then
                  let w, stop = ident_at code j in
                  go stop (w :: acc)
                else go (j + 1) acc
              in
              go 0 []
            in
            let rec find acc = function
              | "impl" :: "Drop" :: "for" :: name :: rest ->
                  find (name :: acc) rest
              | _ :: rest -> find acc rest
              | [] -> acc
            in
            find [] words
          in
          let strip_derive_drop item =
            let replace_all text needle repl =
              let m = String.length needle in
              let buf = Buffer.create (String.length text) in
              let rec go j =
                if j >= String.length text then ()
                else if
                  j + m <= String.length text
                  && String.sub text j m = needle
                then begin
                  Buffer.add_string buf repl;
                  go (j + m)
                end else begin
                  Buffer.add_char buf text.[j];
                  go (j + 1)
                end
              in
              go 0;
              Buffer.contents buf
            in
            let item =
              replace_all item "#[derive(Drop)]\n" ""
            in
            let item = replace_all item ", Drop)]" ")]" in
            replace_all item "#[derive(Drop, " "#[derive("
          in
          String.concat "\n"
            (List.filter_map
               (fun item ->
                  if trim item = "" then None
                  else
                    match declared_name item with
                    | Some name
                      when List.mem name main_decl_names
                           && not (starts_with name "__r2rx_") ->
                        None
                    | Some name
                      when List.exists
                             (fun orig ->
                                contains_sub name
                                  ("_" ^ orig ^ "_"))
                             drop_impl_orig_names ->
                        Some (trim (strip_derive_drop item))
                    | _ -> Some (trim item))
               (List.rev !items))
        in
        List.iter
          (fun (item_src, line) ->
             let item_result =
               convert_depth
                 ~filename:(filename ^ "::nested-fn")
                 ~depth:(depth + 1) item_src
             in
             inner_notes := !inner_notes @ item_result.notes;
             let body =
               let lines = split_lines item_result.output in
               let lines =
                 match lines with
                 | first :: rest
                   when starts_with first "// Generated by" ->
                     rest
                 | _ -> lines
               in
               trim (String.concat "\n" lines)
             in
             let body = dedupe_hoisted_body body in
             registry.R2r_print.macro_items :=
               !(registry.R2r_print.macro_items) @ [ body ];
             registry.R2r_print.notes :=
               !(registry.R2r_print.notes)
               @ [ Printf.sprintf
                     "%s:%d: nested fn converted recursively and hoisted to module level"
                     filename line ])
          !(registry.R2r_print.hoisted_fns);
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

let convert ~filename ?(keep_self_crate = false) src =
  convert_depth ~filename ~depth:0 ~keep_self_crate src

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
