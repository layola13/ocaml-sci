(* Small string/list helpers shared by the pipeline stages. *)

(* Tail-recursive list traversals for whole-file-scale lists.
   OCaml 4.14 Stdlib List.map/mapi/filter/filter_map/concat_map/map2
   and (@) recurse once per element, so a ~180k-line .sa overflows
   the default 8MiB stack in the flattener (komodo report 60702).
   These preserve element order and left-to-right evaluation. *)
let map f xs = List.rev (List.rev_map f xs)

(* unit 142: traversals at top level (was a [go] closure
   capturing [f]/[p] allocated on every call) *)
let rec mapi_loop f i acc = function
  | [] -> List.rev acc
  | x :: r -> mapi_loop f (i + 1) (f i x :: acc) r

let mapi f xs = mapi_loop f 0 [] xs

let rec filter_loop p acc = function
  | [] -> List.rev acc
  | x :: r -> filter_loop p (if p x then x :: acc else acc) r

let filter p xs = filter_loop p [] xs

let rec filter_map_loop f acc = function
  | [] -> List.rev acc
  | x :: r ->
      (match f x with
       | Some y -> filter_map_loop f (y :: acc) r
       | None -> filter_map_loop f acc r)

let filter_map f xs = filter_map_loop f [] xs

let rec concat_map_loop f acc = function
  | [] -> List.rev acc
  | x :: r -> concat_map_loop f (List.rev_append (f x) acc) r

let concat_map f xs = concat_map_loop f [] xs

let rec map2_loop f acc xs ys =
  match (xs, ys) with
  | [], [] -> List.rev acc
  | x :: xr, y :: yr -> map2_loop f (f x y :: acc) xr yr
  | _ -> invalid_arg "Util.map2"

let map2 f xs ys = map2_loop f [] xs ys

let append xs ys = List.rev_append (List.rev xs) ys

let concat xss = concat_map (fun xs -> xs) xss

(* unit 95: allocation-free prefix/suffix/contains (was String.sub);
   unit 136: scan helpers at top level (was a fresh [go] closure
   allocated on every call) *)
let rec prefix_eq s prefix n i =
  i >= n
  || (String.unsafe_get s i = String.unsafe_get prefix i
      && prefix_eq s prefix n (i + 1))

let starts_with s prefix =
  let n = String.length prefix in
  String.length s >= n && prefix_eq s prefix n 0

let rec suffix_eq s suffix off m i =
  i >= m
  || (String.unsafe_get s (off + i) = String.unsafe_get suffix i
      && suffix_eq s suffix off m (i + 1))

let ends_with s suffix =
  let n = String.length s and m = String.length suffix in
  n >= m && suffix_eq s suffix (n - m) m 0

(* unit 142: state-passing scans (was two refs per call) *)
let rec soc_loop sep s n start i acc =
  if i >= n then List.rev (String.sub s start (n - start) :: acc)
  else if String.unsafe_get s i = sep then
    soc_loop sep s n (i + 1) (i + 1) (String.sub s start (i - start) :: acc)
  else soc_loop sep s n start (i + 1) acc

let split_on_char sep s = soc_loop sep s (String.length s) 0 0 []

(* First space/tab/CR-delimited field, as [split_ws] head, without
   splitting the rest (unit 97). *)
(* unit 167: sep byte table (fw set verbatim: space/tab/CR;
   was three bounds-checked compares per byte in split_ws /
   first_word) *)
let fw_sep =
  Array.init 256 (fun i ->
      match Char.chr i with
      | ' ' | '\t' | '\r' -> true
      | _ -> false)

let rec fw_skip_ws s n i =
  if i < n
     && Array.unsafe_get fw_sep
          (Char.code (String.unsafe_get s i))
  then fw_skip_ws s n (i + 1) else i

let rec fw_scan s n i =
  if i < n
     && not
          (Array.unsafe_get fw_sep
             (Char.code (String.unsafe_get s i)))
  then fw_scan s n (i + 1) else i

let first_word s =
  let n = String.length s in
  let start = fw_skip_ws s n 0 in
  let i = fw_scan s n start in
  if start = 0 && i = n then s else String.sub s start (i - start)

(* Split on runs of space/tab/CR, dropping empty fields.
   unit 95: index-based; unit 142: state-passing over the fw
   scans (was two refs + nested while loops per call). *)
let rec sw_loop s n i acc =
  let start = fw_skip_ws s n i in
  if start >= n then List.rev acc
  else begin
    let j = fw_scan s n start in
    sw_loop s n j (String.sub s start (j - start) :: acc)
  end

let split_ws s = sw_loop s (String.length s) 0 []

(* unit 142: top-level scans (was nested go/eq closures
   allocated on every call) *)
let rec ct_eq s sub i m j =
  j >= m
  || (String.unsafe_get s (i + j) = String.unsafe_get sub j
      && ct_eq s sub i m (j + 1))

let rec ct_go s sub n m i =
  if i + m > n then false
  else if ct_eq s sub i m 0 then true
  else ct_go s sub n m (i + 1)

let contains s sub =
  let n = String.length s and m = String.length sub in
  if m = 0 then true else ct_go s sub n m 0

(* Split [s] at the first occurrence of [sep] (a single char that is
   not inside double quotes); returns (before, Some after) or (s, None). *)
(* unit 142: state-passing scan (was two refs + a go closure
   per call; branch order verbatim) *)
let rec soq_loop s sep n i in_q esc =
  if i >= n then (s, None)
  else begin
    let c = String.unsafe_get s i in
    if esc then soq_loop s sep n (i + 1) in_q false
    else if c = '\\' && in_q then soq_loop s sep n (i + 1) in_q true
    else if c = '"' then soq_loop s sep n (i + 1) (not in_q) esc
    else if c = sep && not in_q then
      (String.sub s 0 i, Some (String.sub s (i + 1) (n - i - 1)))
    else soq_loop s sep n (i + 1) in_q esc
  end

let split_once_outside_quotes s sep =
  soq_loop s sep (String.length s) 0 false false

(* Split on [sep] at paren depth 0 and outside quotes (for call args
   and parameter lists; nominal types contain parens). *)
(* unit 142: state-passing scan (was five refs per call;
   branch order / state transitions verbatim) *)
let rec stl_loop s sep n start i depth in_q esc acc =
  if i >= n then List.rev (String.sub s start (n - start) :: acc)
  else begin
    let c = String.unsafe_get s i in
    if esc then stl_loop s sep n start (i + 1) depth in_q false acc
    else if c = '\\' && in_q then
      stl_loop s sep n start (i + 1) depth in_q true acc
    else if c = '"' then
      stl_loop s sep n start (i + 1) depth (not in_q) esc acc
    else if in_q then stl_loop s sep n start (i + 1) depth in_q esc acc
    else
      (match c with
       | '(' -> stl_loop s sep n start (i + 1) (depth + 1) in_q esc acc
       | ')' -> stl_loop s sep n start (i + 1) (depth - 1) in_q esc acc
       | _ when c = sep && depth = 0 ->
           stl_loop s sep n (i + 1) (i + 1) depth in_q esc
             (String.sub s start (i - start) :: acc)
       | _ -> stl_loop s sep n start (i + 1) depth in_q esc acc)
  end

let split_top_level s sep =
  stl_loop s sep (String.length s) 0 0 0 false false []

(* unit 142: state-passing scan (was two refs + a go closure
   per gated call; branch order verbatim) *)
let rec sc_loop line n i in_q esc =
  if i >= n then line
  else begin
    let c = String.unsafe_get line i in
    if esc then sc_loop line n (i + 1) in_q false
    else if c = '\\' && in_q then sc_loop line n (i + 1) in_q true
    else if c = '"' then sc_loop line n (i + 1) (not in_q) esc
    else if not in_q && c = '/' && i + 1 < n
            && String.unsafe_get line (i + 1) = '/' then
      String.sub line 0 i
    else sc_loop line n (i + 1) in_q esc
  end

let strip_comment line =
  if String.index_opt line '/' = None then line
  else
  (* [#def] values and string literals may contain //; scan aware of quotes. *)
  sc_loop line (String.length line) 0 false false

(* String.trim semantics, but returns [s] itself when nothing to trim
   (the common case for already-trimmed pipeline text).
   unit 136: top-level ws predicate + recursive scans (was an
   [is_ws] closure and two refs allocated on every call; trim is
   called several times per classified line). *)
(* unit 167: ws byte table (trim_is_ws set verbatim; was a
   cross-module match call + bounds check per end byte, and
   trim runs several times per classified line) *)
let trim_ws =
  Array.init 256 (fun i ->
      match Char.chr i with
      | ' ' | '\012' | '\n' | '\r' | '\t' -> true
      | _ -> false)

let rec trim_lo s n i =
  if i < n
     && Array.unsafe_get trim_ws
          (Char.code (String.unsafe_get s i))
  then trim_lo s n (i + 1) else i

let rec trim_hi s i j =
  if j > i
     && Array.unsafe_get trim_ws
          (Char.code (String.unsafe_get s j))
  then trim_hi s i (j - 1) else j

let trim s =
  let n = String.length s in
  let i = trim_lo s n 0 in
  if i = n then if n = 0 then s else ""
  else begin
    let j = trim_hi s i (n - 1) in
    if i = 0 && j = n - 1 then s else String.sub s i (j - i + 1)
  end

(* unit 142: top-level scans (was a go closure per call) *)
let rec drop_loop n xs =
  if n <= 0 then xs
  else match xs with [] -> [] | _ :: r -> drop_loop (n - 1) r

let drop n xs = drop_loop n xs

let rec take_loop n acc xs =
  if n <= 0 then List.rev acc
  else match xs with
    | [] -> List.rev acc
    | x :: r -> take_loop (n - 1) (x :: acc) r

let take n xs = take_loop n [] xs

(* unit 167: ident byte tables (sets verbatim; was range
   compares per byte in ident_rest / cross-module callers) *)
let ident_start_tab =
  Array.init 256 (fun i ->
      let c = Char.chr i in
      (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || c = '_')

let ident_char_tab =
  Array.init 256 (fun i ->
      let c = Char.chr i in
      (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || c = '_'
      || (c >= '0' && c <= '9'))

let is_ident_start c =
  Array.unsafe_get ident_start_tab (Char.code c)

let is_ident_char c =
  Array.unsafe_get ident_char_tab (Char.code c)

let rec ident_rest s n i =
  i >= n
  || (Array.unsafe_get ident_char_tab
        (Char.code (String.unsafe_get s i))
      && ident_rest s n (i + 1))

let is_ident s =
  let n = String.length s in
  n > 0
  && Array.unsafe_get ident_start_tab
       (Char.code (String.unsafe_get s 0))
  && ident_rest s n 1

(* issue7 #20: cap whole-file reads of compiler inputs so a huge .sa
   (or include/.sab) cannot OOM the compiler before any other budget
   applies.  Default 64 MiB (largest corpus .sa is ~1.7 MB);
   SA_MAX_SOURCE_BYTES overrides with a positive byte count. *)
let max_source_bytes () =
  match Sys.getenv_opt "SA_MAX_SOURCE_BYTES" with
  | Some s ->
      (match int_of_string_opt (String.trim s) with
       | Some n when n > 0 -> n
       | _ -> 64 * 1024 * 1024)
  | None -> 64 * 1024 * 1024

(* unit 97: direct Unix read (open+fstat+read loop) -- measurably
   cheaper than channel open/length/really_input per file.  Same cap
   and Sys_error message as read_channel_capped; open failures raise
   Unix.Unix_error for the caller to map. *)
let read_path_capped path =
  let fd = Unix.openfile path [ Unix.O_RDONLY ] 0 in
  let len =
    try (Unix.fstat fd).Unix.st_size
    with e -> (try Unix.close fd with _ -> ()); raise e
  in
  let cap = max_source_bytes () in
  if len > cap then begin
    (try Unix.close fd with _ -> ());
    raise
      (Sys_error
         (Printf.sprintf
            "'%s' is %d bytes, over the %d-byte source cap (SA_MAX_SOURCE_BYTES)"
            path len cap))
  end;
  let b = Bytes.create len in
  let rec go off =
    if off < len then begin
      let r = Unix.read fd b off (len - off) in
      if r = 0 then raise End_of_file else go (off + r)
    end
  in
  (try go 0 with e -> (try Unix.close fd with _ -> ()); raise e);
  Unix.close fd;
  Bytes.unsafe_to_string b

let read_channel_capped ic path =
  let len = in_channel_length ic in
  let cap = max_source_bytes () in
  if len > cap then
    raise
      (Sys_error
         (Printf.sprintf
            "'%s' is %d bytes, over the %d-byte source cap (SA_MAX_SOURCE_BYTES)"
            path len cap));
  really_input_string ic len
