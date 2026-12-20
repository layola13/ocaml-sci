type value = Simple of string | Error of string | Int of int64 | Bulk of string option | Array of value list option | Multi of value list | Push of value list | NoReply | Double of float | Boolean of bool | BigNumber of string | Verbatim of string | Map of (value * value) list | Set of value list | Attrib of (value * value) list * value | Null
let rec encode = function
 | NoReply -> ""
 | Simple s -> "+"^s^"\r\n" | Error s -> "-"^s^"\r\n"
 | Int n -> ":"^Int64.to_string n^"\r\n"
 | Bulk None -> "$-1\r\n" | Bulk (Some s) -> "$"^string_of_int (String.length s)^"\r\n"^s^"\r\n"
 | Push xs -> ">"^string_of_int (List.length xs)^"\r\n"^String.concat "" (List.map encode xs)
 | Multi xs -> String.concat "" (List.map encode xs)
 | Array None -> "*-1\r\n"
 | Array (Some xs) -> "*"^string_of_int (List.length xs)^"\r\n"^String.concat "" (List.map encode xs)
 | Double f -> ","^(if f = infinity then "inf" else if f = neg_infinity then "-inf" else if f <> f then "nan" else Printf.sprintf "%.17g" f)^"\r\n"
 | Boolean b -> if b then "#t\r\n" else "#f\r\n"
 | BigNumber n -> "("^n^"\r\n"
 | Verbatim s -> let body = "txt:"^s in "="^string_of_int (String.length body)^"\r\n"^body^"\r\n"
 | Map kvs -> "%"^string_of_int (List.length kvs)^"\r\n"^String.concat "" (List.map (fun (k,v) -> encode k ^ encode v) kvs)
 | Set xs -> "~"^string_of_int (List.length xs)^"\r\n"^String.concat "" (List.map encode xs)
 | Attrib (kvs, v) -> "|"^string_of_int (List.length kvs)^"\r\n"^String.concat "" (List.map (fun (k,x) -> encode k ^ encode x) kvs) ^ encode v
 | Null -> "_\r\n"
let parse s =
 let n=String.length s in
 let line i = match String.index_from_opt s i '\n' with
   | Some j when j>i && s.[j-1]='\r' -> Some (String.sub s i (j-i-1), j+1) | _ -> None in
 let rec go i = if i>=n then None else match s.[i] with
  | '+' -> (match line (i+1) with Some (v,j)->Some(Simple v,j)|None->None)
  | '-' -> (match line (i+1) with Some (v,j)->Some(Error v,j)|None->None)
  | ':' -> (match line (i+1) with Some (v,j)->(try Some(Int (Int64.of_string v),j) with _->None)|None->None)
  | '$' -> (match line (i+1) with Some (v,j)->(match int_of_string_opt v with
      | Some (-1)->Some(Bulk None,j)
      | Some len when len>=0 && j+len+2<=n && s.[j+len]='\r' && s.[j+len+1]='\n' -> Some(Bulk (Some (String.sub s j len)), j+len+2)
      | _->None)|None->None)
  | '*' -> (match line (i+1) with Some (v,j)->(match int_of_string_opt v with
      | Some (-1)->Some(Array None,j)
      | Some cnt when cnt>=0 ->
        let rec items k pos acc = if k=0 then Some(List.rev acc,pos) else
          match go pos with Some(x,p)->items (k-1) p (x::acc)|None->None in
        (match items cnt j [] with Some(xs,p)->Some(Array(Some xs),p)|None->None)
      | _->None)|None->None)
  | _ -> None in
 go 0

(* Inline command splitting, following Redis sdssplitargs: whitespace
   separated tokens; double quotes support the usual backslash and hex
   escapes (any other escaped char is literal); single quotes support an
   escaped single quote only.  A quote inside an unquoted token, junk right after a closing
   quote, or an unterminated quote is a protocol error. *)
let split_inline s =
  let n = String.length s in
  let is_space c = c = ' ' || c = '\t' || c = '\r' || c = '\n' in
  let hex c =
    if c >= '0' && c <= '9' then Some (Char.code c - Char.code '0')
    else if c >= 'a' && c <= 'f' then Some (10 + Char.code c - Char.code 'a')
    else if c >= 'A' && c <= 'F' then Some (10 + Char.code c - Char.code 'A')
    else None
  in
  let err = Result.Error "ERR Protocol error: unbalanced quotes in request" in
  let rec tokens i acc =
    let i = ref i in
    while !i < n && is_space s.[!i] do incr i done;
    if !i >= n then Ok (List.rev acc)
    else if s.[!i] = '"' then begin
      incr i;
      let buf = Buffer.create 16 and closed = ref false in
      while not !closed && !i < n do
        match s.[!i] with
        | '"' -> closed := true; incr i
        | '\\' when !i + 1 < n ->
            (match s.[!i + 1] with
             | 'x' when !i + 3 < n ->
                 (match hex s.[!i + 2], hex s.[!i + 3] with
                  | Some hi, Some lo ->
                      Buffer.add_char buf (Char.chr (hi * 16 + lo)); i := !i + 4
                  | _ -> Buffer.add_char buf 'x'; i := !i + 2)
             | 'n' -> Buffer.add_char buf '\n'; i := !i + 2
             | 'r' -> Buffer.add_char buf '\r'; i := !i + 2
             | 't' -> Buffer.add_char buf '\t'; i := !i + 2
             | 'a' -> Buffer.add_char buf '\007'; i := !i + 2
             | 'b' -> Buffer.add_char buf '\008'; i := !i + 2
             | c -> Buffer.add_char buf c; i := !i + 2)
        | c -> Buffer.add_char buf c; incr i
      done;
      if not !closed || (!i < n && not (is_space s.[!i])) then err
      else tokens !i (Buffer.contents buf :: acc)
    end
    else if s.[!i] = '\'' then begin
      incr i;
      let buf = Buffer.create 16 and closed = ref false in
      while not !closed && !i < n do
        match s.[!i] with
        | '\'' -> closed := true; incr i
        | '\\' when !i + 1 < n && s.[!i + 1] = '\'' ->
            Buffer.add_char buf '\''; i := !i + 2
        | c -> Buffer.add_char buf c; incr i
      done;
      if not !closed || (!i < n && not (is_space s.[!i])) then err
      else tokens !i (Buffer.contents buf :: acc)
    end
    else begin
      let start = !i and bad = ref false in
      while !i < n && not (is_space s.[!i]) do
        if s.[!i] = '"' || s.[!i] = '\'' then bad := true;
        incr i
      done;
      if !bad then err
      else tokens !i (String.sub s start (!i - start) :: acc)
    end
  in
  tokens 0 []
