p = "lib/interp.ml"
s = open(p).read()
i = s.index('  | "sa_http_websocket_read_v2" ->')
j = s.index('  | "sa_http_client_resp_status" ->')
new = '''  | "sa_http_websocket_read_v2" ->
      let h = Int64.to_int (to_int64 (need 0)) in
      (match Hashtbl.find_opt it.http_ws h with
       | None -> VInt 5L
       | Some (fd, buf) ->
           if
             to_int64 (need 2) = 0L || to_int64 (need 3) = 0L
             || to_int64 (need 4) = 0L
           then VInt 5L
           else begin
             mem_store it (need 2) U8 (VInt 0L);
             mem_store it (need 3) Ptr (VInt 0L);
             mem_store it (need 4) U64 (VInt 0L);
             let st = ws2_state_of it h in
             let max_len64 = to_int64 (need 1) in
             let limit =
               if max_len64 = 0L then 16777216
               else Int64.to_int (min max_len64 16777216L)
             in
             let deliver op data =
               mem_store it (need 2) U8 (VInt (Int64.of_int op));
               mem_store it (need 3) Ptr (intern_text it data);
               mem_store it (need 4) U64
                 (VInt (Int64.of_int (String.length data)));
               VInt 0L
             in
             let consume n =
               buf := String.sub !buf n (String.length !buf - n)
             in
             let invalid () =
               ws2_mark_closed st fd;
               VInt 5L
             in
             let too_large () =
               ws2_mark_closed st fd;
               VInt 4L
             in
             let rec loop () =
               let avail = String.length !buf in
               if avail < 2 then fill ()
               else begin
                 let b0 = Char.code !buf.[0] in
                 let b1 = Char.code !buf.[1] in
                 let fin = b0 land 0x80 <> 0 in
                 let op = b0 land 0x0F in
                 let plen0 = b1 land 0x7F in
                 let hdr_len, plen_opt =
                   if plen0 < 126 then (2, Some plen0)
                   else if plen0 = 126 then
                     if avail < 4 then (4, None)
                     else
                       ( 4,
                         Some
                           ((Char.code !buf.[2] lsl 8)
                            lor Char.code !buf.[3]) )
                   else if avail < 10 then (10, None)
                   else begin
                     let raw = ref 0L in
                     for k = 0 to 7 do
                       raw :=
                         Int64.logor (Int64.shift_left !raw 8)
                           (Int64.of_int (Char.code !buf.[2 + k]))
                     done;
                     ( 10,
                       if !raw < 0L then Some (-1)
                       else Some (Int64.to_int !raw) )
                   end
                 in
                 match plen_opt with
                 | None -> fill ()
                 | Some plen ->
                     if b0 land 0x70 <> 0 then invalid ()
                     else if b1 land 0x80 <> 0 then invalid ()
                     else if plen < 0 then invalid ()
                     else if plen0 = 126 && plen < 126 then invalid ()
                     else if plen0 = 127 && plen < 65536 then invalid ()
                     else if op >= 8 && (not fin || plen > 125) then
                       invalid ()
                     else if
                       op <> 0 && op <> 1 && op <> 2 && op <> 8
                       && op <> 9 && op <> 10
                     then invalid ()
                     else if plen > limit then too_large ()
                     else if avail < hdr_len + plen then fill ()
                     else begin
                       let payload = String.sub !buf hdr_len plen in
                       let flen = hdr_len + plen in
                       if op = 9 then begin
                         consume flen;
                         if st.ws2_closed || st.ws2_close_sent then
                           VInt 2L
                         else
                           try
                             ws2_send_frame fd 10 payload;
                             loop ()
                           with _ ->
                             ws2_mark_closed st fd;
                             VInt 6L
                       end
                       else if op = 10 then begin
                         consume flen;
                         loop ()
                       end
                       else if op = 8 then begin
                         let close_ok =
                           if plen = 1 then false
                           else if plen = 0 then true
                           else begin
                             let code =
                               (Char.code payload.[0] lsl 8)
                               lor Char.code payload.[1]
                             in
                             let code_ok =
                               (code >= 1000 && code <= 1014
                                && code <> 1004 && code <> 1005
                                && code <> 1006)
                               || (code >= 3000 && code <= 4999)
                             in
                             code_ok
                             && utf8_validate_strict
                                  (String.sub payload 2 (plen - 2))
                           end
                         in
                         if not close_ok then invalid ()
                         else begin
                           if not st.ws2_close_sent then begin
                             (try ws2_send_frame fd 8 payload
                              with _ -> ());
                             st.ws2_close_sent <- true
                           end;
                           consume flen;
                           ws2_mark_closed st fd;
                           VInt 2L
                         end
                       end
                       else if op = 1 || op = 2 then begin
                         if st.ws2_frag_op <> 0 then invalid ()
                         else if fin then begin
                           if op = 1 && not (utf8_validate_strict payload)
                           then VInt 5L
                           else begin
                             consume flen;
                             deliver op payload
                           end
                         end
                         else begin
                           st.ws2_frag_op <- op;
                           st.ws2_frag <- payload;
                           consume flen;
                           loop ()
                         end
                       end
                       else begin
                         if st.ws2_frag_op = 0 then invalid ()
                         else if String.length st.ws2_frag + plen > limit
                         then too_large ()
                         else if fin then begin
                           let data = st.ws2_frag ^ payload in
                           if
                             st.ws2_frag_op = 1
                             && not (utf8_validate_strict data)
                           then VInt 5L
                           else begin
                             let fop = st.ws2_frag_op in
                             st.ws2_frag_op <- 0;
                             st.ws2_frag <- "";
                             consume flen;
                             deliver fop data
                           end
                         end
                         else begin
                           st.ws2_frag <- st.ws2_frag ^ payload;
                           consume flen;
                           loop ()
                         end
                       end
                     end
               end
             and fill () =
               let status, _ev = ws2_poll_core st fd buf 1 0 in
               if status = 2 then VInt 2L
               else if status = 1 then VInt 1L
               else
                 try
                   let chunk = fd.wt_recv () in
                   if chunk = "" then begin
                     ws2_mark_closed st fd;
                     VInt 2L
                   end
                   else begin
                     buf := !buf ^ chunk;
                     loop ()
                   end
                 with _ ->
                   ws2_mark_closed st fd;
                   VInt 6L
             in
             loop ()
           end)
  | "sa_http_websocket_poll_v2" ->
      if to_int64 (need 3) = 0L then VInt 5L
      else begin
        mem_store it (need 3) U32 (VInt 0L);
        let h = Int64.to_int (to_int64 (need 0)) in
        match Hashtbl.find_opt it.http_ws h with
        | None -> VInt 5L
        | Some (fd, buf) ->
            let interests64 = Int64.logand (to_int64 (need 1)) 0xFFFFFFFFL in
            let interests = Int64.to_int interests64 in
            if interests = 0 || interests land 3 <> interests then VInt 5L
            else begin
              let timeout64 = Int64.logand (to_int64 (need 2)) 0xFFFFFFFFL in
              let timeout_ms =
                if timeout64 > 2147483647L then 2147483647
                else Int64.to_int timeout64
              in
              let st = ws2_state_of it h in
              try
                let status, events =
                  ws2_poll_core st fd buf interests timeout_ms
                in
                mem_store it (need 3) U32 (VInt (Int64.of_int events));
                VInt (Int64.of_int status)
              with _ -> VInt 6L
            end
      end
  | "sa_http_websocket_write_v2" ->
      if to_int64 (need 4) = 0L then VInt 5L
      else begin
        mem_store it (need 4) U64 (VInt 0L);
        let h = Int64.to_int (to_int64 (need 0)) in
        match Hashtbl.find_opt it.http_ws h with
        | None -> VInt 5L
        | Some (fd, _) ->
            let opcode = Int64.to_int (to_int64 (need 1)) land 0xFF in
            let plen64 = to_int64 (need 3) in
            if plen64 > 0L && to_int64 (need 2) = 0L then VInt 5L
            else if opcode <> 1 && opcode <> 2 && opcode <> 9 && opcode <> 10
            then VInt 5L
            else if (opcode = 9 || opcode = 10) && plen64 > 125L then
              VInt 4L
            else begin
              let st = ws2_state_of it h in
              let payload_opt =
                if plen64 = 0L then Some ""
                else if plen64 > 16777216L then None
                else Some (bytes_of_ptr it (need 2) (Int64.to_int plen64))
              in
              match payload_opt with
              | Some payload
                when opcode = 1 && not (utf8_validate_strict payload) ->
                  VInt 5L
              | _ ->
                  if st.ws2_closed || st.ws2_close_sent then VInt 2L
                  else if plen64 > 16777216L then VInt 4L
                  else
                    match payload_opt with
                    | None -> VInt 4L
                    | Some payload ->
                        (try
                           ws2_send_frame fd opcode payload;
                           mem_store it (need 4) U64
                             (VInt (Int64.of_int (String.length payload)));
                           VInt 0L
                         with _ ->
                           ws2_mark_closed st fd;
                           VInt 6L)
            end
      end
  | "sa_http_websocket_close_v2" ->
      let h = Int64.to_int (to_int64 (need 0)) in
      (match Hashtbl.find_opt it.http_ws h with
       | None -> VInt 5L
       | Some (fd, _) ->
           let code = Int64.to_int (to_int64 (need 1)) land 0xFFFF in
           let rlen64 = to_int64 (need 3) in
           if rlen64 > 0L && to_int64 (need 2) = 0L then VInt 5L
           else if rlen64 > 123L then VInt 4L
           else if
             not
               ((code >= 1000 && code <= 1014 && code <> 1004
                 && code <> 1005 && code <> 1006)
                || (code >= 3000 && code <= 4999))
           then VInt 5L
           else begin
             let reason =
               if rlen64 = 0L then ""
               else bytes_of_ptr it (need 2) (Int64.to_int rlen64)
             in
             if not (utf8_validate_strict reason) then VInt 5L
             else begin
               let st = ws2_state_of it h in
               if st.ws2_closed || st.ws2_close_sent then VInt 2L
               else
                 try
                   let payload =
                     String.init (2 + String.length reason) (fun i ->
                       if i = 0 then Char.chr ((code lsr 8) land 0xFF)
                       else if i = 1 then Char.chr (code land 0xFF)
                       else reason.[i - 2])
                   in
                   ws2_send_frame fd 8 payload;
                   st.ws2_close_sent <- true;
                   VInt 0L
                 with _ ->
                   ws2_mark_closed st fd;
                   VInt 6L
             end
           end)
  | "sa_http_websocket_free_v2" ->
      let h = Int64.to_int (to_int64 (need 0)) in
      (match Hashtbl.find_opt it.http_ws h with
       | None -> VInt 5L
       | Some (fd, _) ->
           Hashtbl.remove it.http_ws h;
           Hashtbl.remove it.http_ws2 h;
           fd.wt_close ();
           VInt 0L)
'''
s = s[:i] + new + s[j:]
open(p, "w").write(s)
print("v2 ops rewritten")
