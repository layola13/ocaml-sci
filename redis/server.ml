(* Single-process select loop: every connection shares the one store, so a
   PUBLISH on one connection is pushed to idle subscribers on other
   connections immediately (cross-connection push), and plain commands see
   each other's writes.  (Fork-per-connection would give each client a
   private copy of the store and make push impossible.) *)

type client = {
  fd : Unix.file_descr;
  conn : Store.conn;
  mutable inbuf : string;
  mutable outbuf : string;
}

let serve port =
  Sys.set_signal Sys.sigpipe Sys.Signal_ignore;
  let sock = Unix.socket Unix.PF_INET Unix.SOCK_STREAM 0 in
  Unix.setsockopt sock Unix.SO_REUSEADDR true;
  Unix.bind sock (Unix.ADDR_INET (Unix.inet_addr_loopback, port));
  Unix.listen sock 128;
  Unix.set_nonblock sock;
  let clients : client list ref = ref [] in
  let close_client c =
    clients := List.filter (fun x -> x.fd <> c.fd) !clients;
    Store.close_conn c.conn;
    (try Unix.close c.fd with _ -> ())
  in
  (* Move every client's queued pub/sub messages into its outbuf. *)
  let drain_all () =
    List.iter
      (fun c ->
        List.iter
          (fun v -> c.outbuf <- c.outbuf ^ Resp.encode v)
          (Store.drain_conn c.conn))
      !clients
  in
  let flush c =
    if c.outbuf <> "" then
      try
        let b = Bytes.of_string c.outbuf in
        let n = Unix.write c.fd b 0 (Bytes.length b) in
        c.outbuf <- String.sub c.outbuf n (String.length c.outbuf - n)
      with
      | Unix.Unix_error (Unix.EAGAIN, _, _)
      | Unix.Unix_error (Unix.EWOULDBLOCK, _, _) ->
          ()
      | Unix.Unix_error _ -> close_client c
  in
  let run_commands c =
    let rec drain () =
      if c.inbuf = "" then ()
      else if c.inbuf.[0] = '*' then
        match Resp.parse c.inbuf with
        | Some (Resp.Array (Some xs), used) ->
            let args =
              List.filter_map
                (function Resp.Bulk (Some a) -> Some a | _ -> None)
                xs
            in
            (* CLIENT PAUSE: leave a held client's command buffered
               (not run, no reply) until expiry/UNPAUSE; the pausing
               client is exempt, so its UNPAUSE still gets through. *)
            if Store.command_held_conn c.conn args then ()
            else begin
            c.inbuf <- String.sub c.inbuf used (String.length c.inbuf - used);
            let reply = Store.exec_conn c.conn args in
            c.outbuf <- c.outbuf ^ Resp.encode reply;
            (* PUBLISH (or anything queueing messages) must reach subscribers
               on other connections now, not after their next command. *)
            drain_all ();
            drain ()
            end
        | _ -> () (* incomplete RESP array: wait for more bytes *)
      else
        (* Inline command: one plain-text line, e.g. PING or
           SET k "hello world".  Wait for the full line before running. *)
        match String.index_opt c.inbuf '\n' with
        | None -> ()
        | Some j ->
            let line = String.sub c.inbuf 0 j in
            let line =
              if line <> "" && line.[String.length line - 1] = '\r' then
                String.sub line 0 (String.length line - 1)
              else line
            in
            (match Resp.split_inline line with
             | Ok args when Store.command_held_conn c.conn args ->
                 () (* held by CLIENT PAUSE: keep line buffered *)
             | _ ->
                 c.inbuf <-
                   String.sub c.inbuf (j + 1)
                     (String.length c.inbuf - j - 1);
                 (match Resp.split_inline line with
                  | Ok [] -> () (* empty line: ignored, as in Redis *)
                  | Ok args ->
                      let reply = Store.exec_conn c.conn args in
                      c.outbuf <- c.outbuf ^ Resp.encode reply;
                      drain_all ()
                  | Result.Error e ->
                      c.outbuf <- c.outbuf ^ Resp.encode (Resp.Error e));
                 drain ())
    in
    drain ()
  in
  let buf = Bytes.create 65536 in
  while true do
    let read_fds = sock :: List.map (fun c -> c.fd) !clients in
    let write_fds =
      List.filter_map
        (fun c -> if c.outbuf <> "" then Some c.fd else None)
        !clients
    in
    (* Wake at ~10 Hz even when idle so the active-expiry cycle
       (DEBUG SET-ACTIVE-EXPIRE) runs, as Redis serverCron does. *)
    let timeout =
      if Store.clients_paused_active ()
         && List.exists (fun c -> c.inbuf <> "") !clients
      then 0.02 else 0.1 in
    let readable, _writable, _ =
      try Unix.select read_fds write_fds [] timeout
      with Unix.Unix_error (Unix.EINTR, _, _) -> ([], [], [])
    in
    if List.mem sock readable then begin
      try
        let fd, _ = Unix.accept sock in
        Unix.set_nonblock fd;
        let conn = Store.make_conn () in
        Store.set_conn_socket conn fd;
        clients := { fd; conn; inbuf = ""; outbuf = "" } :: !clients
      with Unix.Unix_error _ -> ()
    end;
    List.iter
      (fun c ->
        if List.mem c.fd readable then
          try
            let n = Unix.read c.fd buf 0 (Bytes.length buf) in
            if n = 0 then close_client c
            else begin
              c.inbuf <- c.inbuf ^ Bytes.sub_string buf 0 n;
              run_commands c
            end
          with
          | Unix.Unix_error (Unix.EAGAIN, _, _)
          | Unix.Unix_error (Unix.EWOULDBLOCK, _, _) ->
              ()
          | Unix.Unix_error _ -> close_client c)
      !clients;
    List.iter
      (fun c -> if c.inbuf <> "" then run_commands c)
      !clients;
    ignore (Store.active_expire_cycle ());
    drain_all ();
    (* Flush everyone: a publish may have queued output for clients that
       were not readable/writable at select time. *)
    List.iter flush !clients;
    (* DEBUG RESTART: replies are flushed above; after the grace
       delay, re-exec this executable with the original argv, as
       Redis restartServer does (same PID, fresh image).  Sockets
       are close-on-exec, so clients see the connection drop and the
       new image rebinds the port. *)
    (match Store.take_restart_request () with
     | Some grace_ms ->
       if grace_ms > 0 then Unix.sleepf (float_of_int grace_ms /. 1000.);
       Stdlib.flush stdout; Stdlib.flush stderr;
       (* Close every socket before exec, as Redis restartServer
          closes all fds above stderr: OCaml sockets are not
          close-on-exec, so without this the new image would inherit
          the listening socket (port still bound) and live client
          connections. *)
       List.iter (fun c -> try Unix.close c.fd with _ -> ()) !clients;
       (try Unix.close sock with _ -> ());
       (try Unix.execv Sys.executable_name Sys.argv
        with e ->
          prerr_endline ("DEBUG RESTART: exec failed: " ^ Printexc.to_string e);
          exit 1)
     | None -> ());
    (* CLIENT KILL: close killed connections after flushing replies. *)
    List.iter
      (fun c -> if Store.conn_killed c.conn then close_client c)
      !clients
  done
