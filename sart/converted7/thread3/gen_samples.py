#!/usr/bin/env python3
"""Generate self-written differential samples for round7 thread3.
Each sample prints status codes / contents via a shared prelude so
gate.py can byte-compare stdout+stderr+rc against the OCaml oracle.
"""
import pathlib

B = pathlib.Path(__file__).parent
S = B / "samples"

PRELUDE = r'''
@extern sa_print_bytes(&msg: ptr, len: u64) -> void
@extern sa_fmt_i64(v: i64, base: i64) -> u64
@extern sa_fmt_buffer_data(h: u64) -> ptr
@extern sa_fmt_buffer_len(h: u64) -> u64
@extern sa_fmt_buffer_free(h: u64) -> i64
@const SP = utf8:" "
@const NL = utf8:"\n"
@pi(v: i64) -> void:
L_ENTRY:
    h = call @sa_fmt_i64(v, 10)
    !v
    p = call @sa_fmt_buffer_data(h)
    n = call @sa_fmt_buffer_len(h)
    call @sa_print_bytes(&p, n)
    !p
    !n
    call @sa_print_bytes(&SP, 1)
    r = call @sa_fmt_buffer_free(h)
    !r
    !h
    return
@pn() -> void:
L_ENTRY:
    call @sa_print_bytes(&NL, 1)
    return
@ps(&p: ptr, len: u64) -> void:
L_ENTRY:
    call @sa_print_bytes(&p, len)
    !p
    !len
    call @sa_print_bytes(&SP, 1)
    return
'''

def w(name, body):
    (S / name).write_text(body)
    print(name, body.count("\n"))

# ---------- fs_basic ----------
w("fs_basic.sa", r'''
// self-written round7: fs write/read/copy/rename/metadata/link/dir
@extern sa_fs_write_file(&p: ptr, plen: u64, &d: ptr, dlen: u64) -> i64
@extern sa_fs_read_file(&p: ptr, plen: u64, maxb: u64) -> u64!
@extern sa_fs_read_to_string(&p: ptr, plen: u64, maxb: u64) -> u64!
@extern sa_fs_read_buffer_data(h: u64) -> ptr
@extern sa_fs_read_buffer_len(h: u64) -> u64
@extern sa_fs_read_buffer_free(h: u64) -> i64
@extern sa_fs_write_file_base64(&p: ptr, plen: u64, &d: ptr, dlen: u64) -> i64
@extern sa_fs_read_file_base64(&p: ptr, plen: u64, maxb: u64) -> u64!
@extern sys_write_file(&p: ptr, plen: u64, &d: ptr, dlen: u64) -> i64
@extern sys_read_file(&p: ptr, plen: u64, &out: ptr) -> ptr
@extern sa_std_fs_exists(&p: ptr, plen: u64) -> i64
@extern sa_std_fs_try_exists(&p: ptr, plen: u64, &out: ptr) -> i64
@extern sa_std_fs_len(&p: ptr, plen: u64, &out: ptr) -> i64
@extern sa_std_fs_read_file(&p: ptr, plen: u64, maxb: u64, &out: ptr) -> i64
@extern sa_last_errno() -> i64
@extern sa_fs_copy_file(&a: ptr, alen: u64, &b: ptr, blen: u64) -> i64
@extern sa_fs_rename(&a: ptr, alen: u64, &b: ptr, blen: u64) -> i64
@extern sa_fs_remove_file(&p: ptr, plen: u64) -> i64
@extern sa_std_fs_remove(&p: ptr, plen: u64) -> i64
@extern sa_fs_metadata(&p: ptr, plen: u64) -> u64!
@extern sa_fs_metadata_is_file(h: u64) -> i64
@extern sa_fs_metadata_is_directory(h: u64) -> i64
@extern sa_fs_metadata_is_symlink(h: u64) -> i64
@extern sa_fs_metadata_len(h: u64) -> i64
@extern sa_fs_metadata_mode(h: u64) -> i64
@extern sa_fs_metadata_free(h: u64) -> i64
@extern sa_fs_metadata_modified_ms(h: u64) -> i64
@extern sa_fs_set_times_ms(&p: ptr, plen: u64, a: i64, m: i64) -> i64
@extern sa_fs_set_permissions(&p: ptr, plen: u64, mode: i64) -> i64
@extern sa_fs_hard_link(&a: ptr, alen: u64, &b: ptr, blen: u64) -> i64
@extern sa_fs_symlink(&a: ptr, alen: u64, &b: ptr, blen: u64) -> i64
@extern sa_std_fs_read_link(&p: ptr, plen: u64, &out: ptr) -> i64
@extern sa_std_fs_canonicalize(&p: ptr, plen: u64, &out: ptr) -> i64
@extern sa_fs_dir_buffer_data(h: u64) -> ptr
@extern sa_fs_dir_buffer_len(h: u64) -> u64
@extern sa_fs_dir_buffer_free(h: u64) -> i64
@extern sa_fs_make_dir(&p: ptr, plen: u64) -> i64
@extern sa_fs_create_dir(&p: ptr, plen: u64) -> i64
@extern sa_fs_create_dir_mode(&p: ptr, plen: u64, mode: i64) -> i64
@extern sa_fs_make_dir_mode(&p: ptr, plen: u64, mode: i64) -> i64
@extern sa_fs_mkdir_p(&p: ptr, plen: u64) -> i64
@extern sa_fs_remove_dir(&p: ptr, plen: u64) -> i64
@extern sa_fs_remove_dir_all(&p: ptr, plen: u64) -> i64
@extern sa_fs_remove_path(&p: ptr, plen: u64) -> i64
@extern sa_fs_mkfifo(&p: ptr, plen: u64, mode: i64) -> i64
@extern sa_fs_metadata_is_fifo(h: u64) -> i64
@extern sa_fs_watch_create(&out: ptr) -> i64
@extern sa_fs_watch_add(h: u64) -> i64
@extern sa_fs_watch_poll(h: u64) -> i64
@extern sa_fs_watch_next(h: u64) -> i64
@extern sa_fs_watch_remove(h: u64) -> i64
@extern sa_fs_watch_close(h: u64) -> i64
@extern sa_fs_chroot(&p: ptr, plen: u64) -> i64
@extern sa_std_process_user_id() -> i64
@extern sa_std_process_group_id() -> i64
@extern sa_fs_chown(&p: ptr, plen: u64, uid: i64, gid: i64, hu: i64, hg: i64) -> i64
@extern sa_fs_lchown(&p: ptr, plen: u64, uid: i64, gid: i64, hu: i64, hg: i64) -> i64
@extern sa_fs_read_file_view(&p: ptr, plen: u64, maxb: u64, &op: ptr, &ol: ptr) -> i64
@const P1 = utf8:"work/a.txt"
@const P2 = utf8:"work/b.txt"
@const P3 = utf8:"work/c.txt"
@const PL = utf8:"work/link.txt"
@const PH = utf8:"work/hard.txt"
@const PD = utf8:"work/d1/d2"
@const PD1 = utf8:"work/d1"
@const PE = utf8:"work/e1"
@const PF = utf8:"work/fifo1"
@const PM = utf8:"work/missing.txt"
@const DATA = utf8:"hello fs"
@const B64 = utf8:"aGVsbG8="
@main() -> i32!:
L_ENTRY:
    r = call @sa_fs_make_dir(&PD, 9)
    call @pi(r)
    r = call @sa_fs_write_file(&P1, 10, &DATA, 8)
    call @pi(r)
    hr = call @sa_fs_read_file(&P1, 10, 100)
    h = ? hr
    p = call @sa_fs_read_buffer_data(h)
    n = call @sa_fs_read_buffer_len(h)
    call @ps(&p, n)
    r = call @sa_fs_read_buffer_free(h)
    call @pi(r)
    !h
    hr = call @sa_fs_read_to_string(&P1, 10, 3)
    h = ? hr
    n = call @sa_fs_read_buffer_len(h)
    call @pi(n)
    r = call @sa_fs_read_buffer_free(h)
    !r
    !h
    r = call @sa_fs_write_file_base64(&P2, 10, &B64, 8)
    call @pi(r)
    hr = call @sa_fs_read_file_base64(&P2, 10, 100)
    h = ? hr
    p = call @sa_fs_read_buffer_data(h)
    n = call @sa_fs_read_buffer_len(h)
    call @ps(&p, n)
    r = call @sa_fs_read_buffer_free(h)
    !r
    !h
    r = call @sys_write_file(&P3, 10, &DATA, 8)
    call @pi(r)
    slot = alloc 8
    store slot+0, 0 as u64
    sp = call @sys_read_file(&P3, 10, &slot)
    sn = load slot+0 as u64
    call @ps(&sp, sn)
    !sp
    r = call @sa_std_fs_exists(&P1, 10)
    call @pi(r)
    r = call @sa_std_fs_exists(&PM, 16)
    call @pi(r)
    r = call @sa_std_fs_try_exists(&P1, 10, &slot)
    call @pi(r)
    v = load slot+0 as u64
    call @pi(v)
    r = call @sa_std_fs_len(&P1, 10, &slot)
    call @pi(r)
    v = load slot+0 as u64
    call @pi(v)
    r = call @sa_std_fs_read_file(&PM, 16, 100, &slot)
    call @pi(r)
    e = call @sa_last_errno()
    call @pi(e)
    r = call @sa_fs_copy_file(&P1, 10, &P2, 10)
    call @pi(r)
    r = call @sa_fs_rename(&P2, 10, &P3, 10)
    call @pi(r)
    r = call @sa_fs_set_times_ms(&P1, 10, 1700000000000, 1700000001000)
    call @pi(r)
    r = call @sa_fs_set_permissions(&P1, 10, 420)
    call @pi(r)
    hr = call @sa_fs_metadata(&P1, 10)
    mh = ? hr
    v = call @sa_fs_metadata_is_file(mh)
    call @pi(v)
    v = call @sa_fs_metadata_is_directory(mh)
    call @pi(v)
    v = call @sa_fs_metadata_len(mh)
    call @pi(v)
    v = call @sa_fs_metadata_mode(mh)
    call @pi(v)
    v = call @sa_fs_metadata_modified_ms(mh)
    call @pi(v)
    r = call @sa_fs_metadata_free(mh)
    call @pi(r)
    !mh
    r = call @sa_fs_hard_link(&P1, 10, &PH, 13)
    call @pi(r)
    r = call @sa_fs_symlink(&P1, 10, &PL, 13)
    call @pi(r)
    hr = call @sa_fs_metadata(&PL, 13)
    mh = ? hr
    v = call @sa_fs_metadata_is_symlink(mh)
    call @pi(v)
    r = call @sa_fs_metadata_free(mh)
    !r
    !mh
    r = call @sa_std_fs_read_link(&PL, 13, &slot)
    call @pi(r)
    lh = load slot+0 as u64
    p = call @sa_fs_dir_buffer_data(lh)
    n = call @sa_fs_dir_buffer_len(lh)
    call @ps(&p, n)
    r = call @sa_fs_dir_buffer_free(lh)
    !r
    !lh
    r = call @sa_std_fs_canonicalize(&P1, 10, &slot)
    call @pi(r)
    lh = load slot+0 as u64
    n = call @sa_fs_dir_buffer_len(lh)
    call @pi(n)
    r = call @sa_fs_dir_buffer_free(lh)
    !r
    !lh
    uid = call @sa_std_process_user_id()
    gid = call @sa_std_process_group_id()
    r = call @sa_fs_chown(&P1, 10, uid, gid, 1, 1)
    call @pi(r)
    r = call @sa_fs_lchown(&PL, 13, uid, gid, 1, 0)
    call @pi(r)
    !uid
    !gid
    slot2 = alloc 8
    store slot2+0, 0 as u64
    r = call @sa_fs_read_file_view(&P1, 10, 100, &slot, &slot2)
    call @pi(r)
    vp = load slot+0 as ptr
    vn = load slot2+0 as u64
    call @ps(&vp, vn)
    !vp
    !slot2
    r = call @sa_fs_create_dir(&PE, 7)
    call @pi(r)
    r = call @sa_fs_create_dir(&PE, 7)
    call @pi(r)
    r = call @sa_fs_remove_dir(&PE, 7)
    call @pi(r)
    r = call @sa_fs_create_dir_mode(&PE, 7, 493)
    call @pi(r)
    r = call @sa_fs_remove_dir(&PE, 7)
    !r
    r = call @sa_fs_make_dir_mode(&PD, 9, 493)
    call @pi(r)
    r = call @sa_fs_mkdir_p(&PD, 9)
    call @pi(r)
    r = call @sa_fs_mkfifo(&PF, 10, 420)
    call @pi(r)
    hr = call @sa_fs_metadata(&PF, 10)
    mh = ? hr
    v = call @sa_fs_metadata_is_fifo(mh)
    call @pi(v)
    r = call @sa_fs_metadata_free(mh)
    !r
    !mh
    r = call @sa_fs_watch_create(&slot)
    call @pi(r)
    v = load slot+0 as u64
    call @pi(v)
    r = call @sa_fs_watch_add(0)
    call @pi(r)
    r = call @sa_fs_watch_poll(0)
    call @pi(r)
    r = call @sa_fs_watch_next(0)
    call @pi(r)
    r = call @sa_fs_watch_remove(0)
    call @pi(r)
    r = call @sa_fs_watch_close(0)
    call @pi(r)
    r = call @sa_fs_chroot(&PM, 16)
    call @pi(r)
    r = call @sa_fs_remove_file(&PH, 13)
    call @pi(r)
    r = call @sa_std_fs_remove(&PL, 13)
    call @pi(r)
    r = call @sa_fs_remove_path(&PD1, 7)
    call @pi(r)
    r = call @sa_fs_remove_dir_all(&PD1, 7)
    call @pi(r)
    !slot
    call @pn()
    return 0
''' + PRELUDE)

# ---------- fs_file ----------
w("fs_file.sa", r'''
// self-written round7: file handles, std_fs file ops, fd family
@extern sa_fs_file_create(&p: ptr, plen: u64) -> i64
@extern sa_fs_file_open(&p: ptr, plen: u64, flags: i64) -> i64
@extern sa_fs_file_write(h: u64, &d: ptr, dlen: u64) -> i64
@extern sa_fs_file_write_all(h: u64, &d: ptr, dlen: u64) -> i64
@extern sa_fs_file_read(h: u64, &b: ptr, cap: u64) -> i64
@extern sa_fs_file_read_exact(h: u64, &b: ptr, len: u64) -> i64
@extern sa_fs_file_seek(h: u64, whence: i64, off: i64) -> i64
@extern sa_fs_file_truncate(h: u64, size: i64) -> i64
@extern sa_fs_file_sync(h: u64) -> i64
@extern sa_fs_file_sync_data(h: u64) -> i64
@extern sa_fs_file_flush(h: u64) -> i64
@extern sa_fs_file_close(h: u64) -> i64
@extern sa_fs_fchown(h: u64, uid: i64, gid: i64, hu: i64, hg: i64) -> i64
@extern sa_std_process_user_id() -> i64
@extern sa_std_process_group_id() -> i64
@extern sa_std_fs_open_read(&p: ptr, plen: u64, &out: ptr) -> i64
@extern sa_std_fs_open_write(&p: ptr, plen: u64, trunc: i64, &out: ptr) -> i64
@extern sa_std_fs_open_options(&p: ptr, plen: u64, flags: i64, cmode: i64, custom: i64, &out: ptr) -> i64
@extern sa_std_fs_open_create_excl(&p: ptr, plen: u64, &out: ptr) -> i64
@extern sa_std_fs_file_read(h: u64, &b: ptr, cap: u64, &out: ptr) -> i64
@extern sa_std_fs_file_read_at(h: u64, &b: ptr, cap: u64, off: i64, &out: ptr) -> i64
@extern sa_std_fs_file_read_exact_at(h: u64, &b: ptr, len: u64, off: i64) -> i64
@extern sa_std_fs_file_write(h: u64, &d: ptr, dlen: u64, &out: ptr) -> i64
@extern sa_std_fs_file_write_at(h: u64, &d: ptr, dlen: u64, off: i64, &out: ptr) -> i64
@extern sa_std_fs_file_write_all_at(h: u64, &d: ptr, dlen: u64, off: i64) -> i64
@extern sa_std_fs_file_seek(h: u64, whence: i64, off: i64, &out: ptr) -> i64
@extern sa_std_fs_file_from_raw_fd(fd: i64, &out: ptr) -> i64
@extern sa_std_fd_as_raw(h: u64, &out: ptr) -> i64
@extern sa_std_fd_into_raw(h: u64, &out: ptr) -> i64
@extern sa_std_fd_dup(h: u64, &out: ptr) -> i64
@extern sa_std_fd_dup_raw(fd: i64, &out: ptr) -> i64
@extern sa_std_fd_from_raw(fd: i64, &out: ptr) -> i64
@extern sa_std_fd_close_raw(fd: i64) -> i64
@extern sa_std_fd_is_terminal(h: u64, &out: ptr) -> i64
@extern sa_std_read(h: u64, &b: ptr, cap: u64, &out: ptr) -> i64
@extern sa_std_close(h: u64) -> i64
@extern sa_fd_write(fd: i64, &d: ptr, dlen: u64) -> i64
@extern sa_fd_read(fd: i64, &b: ptr, cap: u64) -> i64
@extern sa_fd_close(fd: i64) -> i64
@extern sa_last_errno() -> i64
@const P1 = utf8:"work/f.txt"
@const P2 = utf8:"work/g.txt"
@const DATA = utf8:"0123456789"
@const XY = utf8:"XY"
@main() -> i32:
L_ENTRY:
    buf = alloc 64
    slot = alloc 8
    store slot+0, 0 as u64
    r = call @sa_fs_file_create(&P1, 10)
    call @pi(r)
    h = call @sa_fs_file_open(&P1, 10, 3)
    ok = sge h, 1000000
    call @pi(ok)
    r = call @sa_fs_file_write(h, &DATA, 10)
    call @pi(r)
    r = call @sa_fs_file_write_all(h, &XY, 2)
    call @pi(r)
    r = call @sa_fs_file_seek(h, 0, 2)
    call @pi(r)
    r = call @sa_fs_file_read(h, &buf, 4)
    call @pi(r)
    call @ps(&buf, 4)
    r = call @sa_fs_file_read_exact(h, &buf, 3)
    call @pi(r)
    call @ps(&buf, 3)
    r = call @sa_fs_file_seek(h, 9, 0)
    call @pi(r)
    uid = call @sa_std_process_user_id()
    gid = call @sa_std_process_group_id()
    r = call @sa_fs_fchown(h, uid, gid, 1, 1)
    call @pi(r)
    !uid
    !gid
    r = call @sa_fs_file_sync(h)
    call @pi(r)
    r = call @sa_fs_file_sync_data(h)
    call @pi(r)
    r = call @sa_fs_file_flush(h)
    call @pi(r)
    r = call @sa_fs_file_flush(999)
    call @pi(r)
    r = call @sa_std_fs_file_seek(h, 1, 0, &slot)
    call @pi(r)
    v = load slot+0 as u64
    call @pi(v)
    r = call @sa_std_fs_file_read_at(h, &buf, 3, 0, &slot)
    call @pi(r)
    v = load slot+0 as u64
    call @pi(v)
    call @ps(&buf, 3)
    r = call @sa_std_fs_file_read_exact_at(h, &buf, 2, 10)
    call @pi(r)
    call @ps(&buf, 2)
    r = call @sa_std_fs_file_write_at(h, &XY, 2, 0, &slot)
    call @pi(r)
    v = load slot+0 as u64
    call @pi(v)
    r = call @sa_std_fs_file_write_all_at(h, &XY, 2, 12)
    call @pi(r)
    r = call @sa_fs_file_truncate(h, 5)
    call @pi(r)
    r = call @sa_std_fd_is_terminal(h, &slot)
    call @pi(r)
    v = load slot+0 as u64
    call @pi(v)
    r = call @sa_std_fd_as_raw(h, &slot)
    call @pi(r)
    raw = load slot+0 as i32
    ok = sge raw, 3
    call @pi(ok)
    n = call @sa_fd_write(raw, &XY, 2)
    call @pi(n)
    r = call @sa_fs_file_seek(h, 0, 0)
    !r
    n = call @sa_fd_read(raw, &buf, 5)
    call @pi(n)
    call @ps(&buf, 5)
    r = call @sa_std_fd_dup(h, &slot)
    call @pi(r)
    h2 = load slot+0 as u64
    r = call @sa_std_close(h2)
    call @pi(r)
    !h2
    r = call @sa_std_fd_dup_raw(raw, &slot)
    call @pi(r)
    h2 = load slot+0 as u64
    r = call @sa_fs_file_close(h2)
    call @pi(r)
    !h2
    r = call @sa_fs_file_close(h)
    call @pi(r)
    r = call @sa_fs_file_close(h)
    call @pi(r)
    !h
    r = call @sa_std_fs_open_read(&P1, 10, &slot)
    call @pi(r)
    h = load slot+0 as u64
    r = call @sa_std_fs_file_read(h, &buf, 5, &slot)
    call @pi(r)
    v = load slot+0 as u64
    call @pi(v)
    call @ps(&buf, 5)
    r = call @sa_std_read(h, &buf, 5, &slot)
    call @pi(r)
    v = load slot+0 as u64
    call @pi(v)
    r = call @sa_std_close(h)
    call @pi(r)
    !h
    r = call @sa_std_close(2)
    call @pi(r)
    r = call @sa_std_close(999)
    call @pi(r)
    r = call @sa_std_fs_open_write(&P2, 10, 1, &slot)
    call @pi(r)
    h = load slot+0 as u64
    r = call @sa_std_fs_file_write(h, &DATA, 4, &slot)
    call @pi(r)
    v = load slot+0 as u64
    call @pi(v)
    r = call @sa_std_fd_into_raw(h, &slot)
    call @pi(r)
    raw = load slot+0 as i32
    r = call @sa_std_fs_file_from_raw_fd(raw, &slot)
    call @pi(r)
    h = load slot+0 as u64
    r = call @sa_fs_file_close(h)
    call @pi(r)
    !h
    r = call @sa_std_fd_from_raw(-1, &slot)
    call @pi(r)
    r = call @sa_std_fd_close_raw(-1)
    call @pi(r)
    r = call @sa_std_fs_open_options(&P2, 10, 1, 420, 0, &slot)
    call @pi(r)
    h = load slot+0 as u64
    r = call @sa_fs_file_close(h)
    !r
    !h
    r = call @sa_std_fs_open_create_excl(&P2, 10, &slot)
    call @pi(r)
    e = call @sa_last_errno()
    call @pi(e)
    n = call @sa_fd_write(9999, &XY, 2)
    call @pi(n)
    e = call @sa_last_errno()
    call @pi(e)
    n = call @sa_fd_read(9999, &buf, 2)
    call @pi(n)
    r = call @sa_fd_close(9999)
    call @pi(r)
    !raw
    !ok
    !buf
    !slot
    call @pn()
    return 0
''' + PRELUDE)

# ---------- fs_dir (read-only fixture) ----------
w("fs_dir.sa", r'''
// self-written round7: dir entries/json/metadata on gate fixture
@extern sa_fs_read_dir_entries(&p: ptr, plen: u64, maxe: u64) -> u64!
@extern sa_fs_dir_entries_len(h: u64) -> i64
@extern sa_fs_dir_entries_entry(h: u64, idx: u64, &op: ptr, &ol: ptr, &ok: ptr) -> i64
@extern sa_fs_dir_entries_bulk(h: u64, &out: ptr, cap: u64) -> i64
@extern sa_fs_dir_entries_free(h: u64) -> i64
@extern sa_std_fs_read_dir_entries(&p: ptr, plen: u64, maxe: u64, &out: ptr) -> i64
@extern sa_std_fs_dir_entries_get(h: u64, idx: u64, &out: ptr) -> i64
@extern sa_fs_dir_entry_name_ptr(h: u64) -> ptr
@extern sa_fs_dir_entry_name_len(h: u64) -> i64
@extern sa_fs_dir_entry_file_name_ptr(h: u64) -> ptr
@extern sa_fs_dir_entry_file_name_len(h: u64) -> i64
@extern sa_fs_dir_entry_kind(h: u64) -> i64
@extern sa_fs_dir_entry_ino(h: u64) -> i64
@extern sa_fs_dir_entry_free(h: u64) -> i64
@extern sa_fs_read_dir_json(&p: ptr, plen: u64, maxe: u64) -> u64!
@extern sa_std_fs_read_dir_json(&p: ptr, plen: u64, maxe: u64, &out: ptr) -> i64
@extern sa_fs_dir_buffer_data(h: u64) -> ptr
@extern sa_fs_dir_buffer_len(h: u64) -> u64
@extern sa_fs_dir_buffer_free(h: u64) -> i64
@extern sa_fs_metadata(&p: ptr, plen: u64) -> u64!
@extern sa_fs_metadata_json(&p: ptr, plen: u64) -> u64!
@extern sa_std_fs_metadata(&p: ptr, plen: u64, &out: ptr) -> i64
@extern sa_std_fs_metadata_json(&p: ptr, plen: u64, &out: ptr) -> i64
@extern sa_std_fs_metadata_free(h: u64) -> i64
@extern sa_fs_metadata_is_file(h: u64) -> i64
@extern sa_fs_metadata_is_directory(h: u64) -> i64
@extern sa_fs_metadata_is_symlink(h: u64) -> i64
@extern sa_fs_metadata_is_block_device(h: u64) -> i64
@extern sa_fs_metadata_is_char_device(h: u64) -> i64
@extern sa_fs_metadata_is_fifo(h: u64) -> i64
@extern sa_fs_metadata_is_socket(h: u64) -> i64
@extern sa_fs_metadata_len(h: u64) -> i64
@extern sa_fs_metadata_st_size(h: u64) -> i64
@extern sa_fs_metadata_mode(h: u64) -> i64
@extern sa_fs_metadata_st_mode(h: u64) -> i64
@extern sa_fs_metadata_uid(h: u64) -> i64
@extern sa_fs_metadata_st_uid(h: u64) -> i64
@extern sa_fs_metadata_gid(h: u64) -> i64
@extern sa_fs_metadata_st_gid(h: u64) -> i64
@extern sa_fs_metadata_ino(h: u64) -> i64
@extern sa_fs_metadata_st_ino(h: u64) -> i64
@extern sa_fs_metadata_dev(h: u64) -> i64
@extern sa_fs_metadata_st_dev(h: u64) -> i64
@extern sa_fs_metadata_nlink(h: u64) -> i64
@extern sa_fs_metadata_st_nlink(h: u64) -> i64
@extern sa_fs_metadata_rdev(h: u64) -> i64
@extern sa_fs_metadata_st_rdev(h: u64) -> i64
@extern sa_fs_metadata_blksize(h: u64) -> i64
@extern sa_fs_metadata_st_blksize(h: u64) -> i64
@extern sa_fs_metadata_blocks(h: u64) -> i64
@extern sa_fs_metadata_st_blocks(h: u64) -> i64
@extern sa_fs_metadata_modified_ms(h: u64) -> i64
@extern sa_fs_metadata_created_ms(h: u64) -> i64
@extern sa_fs_metadata_accessed_ms(h: u64) -> i64
@extern sa_fs_metadata_changed_ms(h: u64) -> i64
@extern sa_fs_metadata_st_atime(h: u64) -> i64
@extern sa_fs_metadata_st_atime_nsec(h: u64) -> i64
@extern sa_fs_metadata_st_mtime(h: u64) -> i64
@extern sa_fs_metadata_st_mtime_nsec(h: u64) -> i64
@extern sa_fs_metadata_st_ctime(h: u64) -> i64
@extern sa_fs_metadata_st_ctime_nsec(h: u64) -> i64
@extern sa_fs_metadata_free(h: u64) -> i64
@const PD = utf8:"fixture"
@const PF = utf8:"fixture/a.txt"
@main() -> i32!:
L_ENTRY:
    slot = alloc 8
    slot2 = alloc 8
    slot3 = alloc 8
    hr = call @sa_fs_read_dir_entries(&PD, 7, 100)
    h = ? hr
    n = call @sa_fs_dir_entries_len(h)
    call @pi(n)
    i = 0
    jmp L_LOOP
L_LOOP:
    done = sge i, n
    br done -> L_DONE, L_BODY
L_BODY:
    !done
    r = call @sa_fs_dir_entries_entry(h, i, &slot, &slot2, &slot3)
    call @pi(r)
    p = load slot+0 as ptr
    ln = load slot2+0 as u64
    call @ps(&p, ln)
    !p
    k = load slot3+0 as u32
    call @pi(k)
    i = add i, 1
    jmp L_LOOP
L_DONE:
    !done
    !i
    !n
    arr = alloc 64
    bn = call @sa_fs_dir_entries_bulk(h, &arr, 8)
    call @pi(bn)
    rec = load arr+0 as ptr
    isd = load rec+8 as u64
    call @pi(isd)
    kd = load rec+16 as i64
    call @pi(kd)
    strp = load rec+0 as ptr
    np = load strp+0 as ptr
    nl = load strp+8 as u64
    call @ps(&np, nl)
    !np
    !strp
    !rec
    !arr
    r = call @sa_fs_dir_entries_free(h)
    call @pi(r)
    !h
    r = call @sa_std_fs_read_dir_entries(&PD, 7, 2, &slot)
    call @pi(r)
    h = load slot+0 as u64
    n = call @sa_fs_dir_entries_len(h)
    call @pi(n)
    !n
    r = call @sa_std_fs_dir_entries_get(h, 0, &slot)
    call @pi(r)
    eh = load slot+0 as u64
    p = call @sa_fs_dir_entry_name_ptr(eh)
    ln = call @sa_fs_dir_entry_name_len(eh)
    call @ps(&p, ln)
    !p
    p = call @sa_fs_dir_entry_file_name_ptr(eh)
    ln = call @sa_fs_dir_entry_file_name_len(eh)
    call @ps(&p, ln)
    !p
    k = call @sa_fs_dir_entry_kind(eh)
    call @pi(k)
    ino = call @sa_fs_dir_entry_ino(eh)
    ok = sge ino, 1
    call @pi(ok)
    !ino
    r = call @sa_fs_dir_entry_free(eh)
    call @pi(r)
    !eh
    r = call @sa_std_fs_dir_entries_get(h, 99, &slot)
    call @pi(r)
    r = call @sa_fs_dir_entries_free(h)
    !r
    !h
    hr = call @sa_fs_read_dir_json(&PD, 7, 100)
    h = ? hr
    p = call @sa_fs_dir_buffer_data(h)
    ln = call @sa_fs_dir_buffer_len(h)
    call @ps(&p, ln)
    !p
    r = call @sa_fs_dir_buffer_free(h)
    !r
    !h
    r = call @sa_std_fs_read_dir_json(&PD, 7, 1, &slot)
    call @pi(r)
    h = load slot+0 as u64
    ln = call @sa_fs_dir_buffer_len(h)
    call @pi(ln)
    r = call @sa_fs_dir_buffer_free(h)
    !r
    !h
    hr = call @sa_fs_metadata(&PF, 13)
    mh = ? hr
    v = call @sa_fs_metadata_is_file(mh)
    call @pi(v)
    v = call @sa_fs_metadata_is_directory(mh)
    call @pi(v)
    v = call @sa_fs_metadata_is_symlink(mh)
    call @pi(v)
    v = call @sa_fs_metadata_is_block_device(mh)
    call @pi(v)
    v = call @sa_fs_metadata_is_char_device(mh)
    call @pi(v)
    v = call @sa_fs_metadata_is_fifo(mh)
    call @pi(v)
    v = call @sa_fs_metadata_is_socket(mh)
    call @pi(v)
    v = call @sa_fs_metadata_len(mh)
    call @pi(v)
    v = call @sa_fs_metadata_st_size(mh)
    call @pi(v)
    v = call @sa_fs_metadata_mode(mh)
    call @pi(v)
    v = call @sa_fs_metadata_st_mode(mh)
    call @pi(v)
    v = call @sa_fs_metadata_uid(mh)
    call @pi(v)
    v = call @sa_fs_metadata_st_uid(mh)
    call @pi(v)
    v = call @sa_fs_metadata_gid(mh)
    call @pi(v)
    v = call @sa_fs_metadata_st_gid(mh)
    call @pi(v)
    v = call @sa_fs_metadata_ino(mh)
    ok = sge v, 1
    call @pi(ok)
    v = call @sa_fs_metadata_st_ino(mh)
    ok = sge v, 1
    call @pi(ok)
    v = call @sa_fs_metadata_dev(mh)
    ok = sge v, 1
    call @pi(ok)
    v = call @sa_fs_metadata_st_dev(mh)
    ok = sge v, 1
    call @pi(ok)
    v = call @sa_fs_metadata_nlink(mh)
    call @pi(v)
    v = call @sa_fs_metadata_st_nlink(mh)
    call @pi(v)
    v = call @sa_fs_metadata_rdev(mh)
    call @pi(v)
    v = call @sa_fs_metadata_st_rdev(mh)
    call @pi(v)
    v = call @sa_fs_metadata_blksize(mh)
    call @pi(v)
    v = call @sa_fs_metadata_st_blksize(mh)
    call @pi(v)
    v = call @sa_fs_metadata_blocks(mh)
    call @pi(v)
    v = call @sa_fs_metadata_st_blocks(mh)
    call @pi(v)
    v = call @sa_fs_metadata_modified_ms(mh)
    call @pi(v)
    v = call @sa_fs_metadata_created_ms(mh)
    ok = sge v, 1
    call @pi(ok)
    v = call @sa_fs_metadata_accessed_ms(mh)
    ok = sge v, 1
    call @pi(ok)
    v = call @sa_fs_metadata_changed_ms(mh)
    ok = sge v, 1
    call @pi(ok)
    v = call @sa_fs_metadata_st_atime(mh)
    ok = sge v, 1
    call @pi(ok)
    v = call @sa_fs_metadata_st_atime_nsec(mh)
    ok = sge v, 0
    call @pi(ok)
    v = call @sa_fs_metadata_st_mtime(mh)
    call @pi(v)
    v = call @sa_fs_metadata_st_mtime_nsec(mh)
    call @pi(v)
    v = call @sa_fs_metadata_st_ctime(mh)
    ok = sge v, 1
    call @pi(ok)
    v = call @sa_fs_metadata_st_ctime_nsec(mh)
    ok = sge v, 0
    call @pi(ok)
    !v
    !ok
    r = call @sa_fs_metadata_free(mh)
    call @pi(r)
    !mh
    hr = call @sa_fs_metadata_json(&PF, 13)
    h = ? hr
    p = call @sa_fs_dir_buffer_data(h)
    ln = call @sa_fs_dir_buffer_len(h)
    call @ps(&p, ln)
    !p
    r = call @sa_fs_dir_buffer_free(h)
    !r
    !h
    r = call @sa_std_fs_metadata(&PF, 13, &slot)
    call @pi(r)
    mh = load slot+0 as u64
    r = call @sa_std_fs_metadata_free(mh)
    call @pi(r)
    !mh
    r = call @sa_std_fs_metadata_json(&PF, 13, &slot)
    call @pi(r)
    h = load slot+0 as u64
    ln = call @sa_fs_dir_buffer_len(h)
    call @pi(ln)
    r = call @sa_fs_dir_buffer_free(h)
    !r
    !h
    !slot
    !slot2
    !slot3
    call @pn()
    return 0
''' + PRELUDE)

# ---------- env_io ----------
w("env_io.sa", r'''
// self-written round7: env family + io read/write/writev
@extern sa_env_set_var(&k: ptr, klen: u64, &v: ptr, vlen: u64) -> i64
@extern sa_env_get(&k: ptr, klen: u64) -> ptr
@extern sa_env_has(&k: ptr, klen: u64) -> i64
@extern sa_env_remove_var(&k: ptr, klen: u64) -> i64
@extern sa_unsetenv(&k: ptr, klen: u64) -> i64
@extern sa_env_temp_dir() -> ptr
@extern sa_env_current_exe() -> ptr
@extern sa_env_args_json() -> ptr
@extern sa_env_argc() -> i64
@extern sa_env_vars_json() -> ptr
@extern sa_env_split_paths_json(&p: ptr, plen: u64) -> ptr
@extern sa_env_join_paths_json(&p: ptr, plen: u64) -> ptr
@extern sa_env_xdg_data_home_dir() -> ptr
@extern sa_env_xdg_config_home_dir() -> ptr
@extern sa_env_xdg_state_home_dir() -> ptr
@extern sa_env_xdg_cache_home_dir() -> ptr
@extern sa_env_xdg_data_dirs() -> ptr
@extern sa_env_xdg_config_dirs() -> ptr
@extern sa_env_current_dir() -> ptr
@extern sa_env_set_current_dir(&p: ptr, plen: u64) -> i64
@extern sa_env_home_dir() -> ptr
@extern sa_io_stdin() -> i64
@extern sa_io_stdout() -> i64
@extern sa_io_stderr() -> i64
@extern sa_io_write(h: i64, &d: ptr, dlen: u64, &out: ptr) -> i64
@extern sa_io_write_all(h: i64, &d: ptr, dlen: u64) -> i64
@extern sa_io_read(h: i64, &b: ptr, cap: u64, &out: ptr) -> i64
@extern sa_io_read_exact(h: i64, &b: ptr, len: u64) -> i64
@extern sa_io_read_line(h: i64, maxb: u64, &out: ptr) -> i64
@extern sa_io_buffer_data(h: u64) -> ptr
@extern sa_io_buffer_len(h: u64) -> u64
@extern sa_io_buffer_free(h: u64) -> i64
@extern sa_io_close(h: i64) -> i64
@extern sa_io_flush(h: i64) -> i64
@extern sa_io_writev_all(h: i64, &arr: ptr, count: u64, stride: u64) -> i64
@extern sa_io_writev_pairs(h: i64, &base: ptr, blen: u64, &pairs: ptr, count: u64) -> i64
@const K1 = utf8:"SART_R7_KEY"
@const V1 = utf8:"value1"
@const KBAD = utf8:"A=B"
@const PATHS = utf8:"/a:/b::/c"
@const JARR = utf8:"[\"/x\", \"/y z\", \"a\\u0041\"]"
@const JBAD = utf8:"[1,2]"
@const FIX = utf8:"fixture"
@const MISS = utf8:"no-such-dir-xyz"
@const OUTW = utf8:"io-out"
@const ERRW = utf8:"io-err"
@const BASE = utf8:"abcdefghij"
@const AA = utf8:"AA"
@const BB = utf8:"BBB"
@main() -> i32:
L_ENTRY:
    slot = alloc 8
    buf = alloc 64
    r = call @sa_env_set_var(&K1, 11, &V1, 6)
    call @pi(r)
    d = call @sa_env_get(&K1, 11)
    ln = load d+0 as u64
    dp = ptr_add d, 16
    call @ps(&dp, ln)
    !dp
    !d
    r = call @sa_env_has(&K1, 11)
    call @pi(r)
    r = call @sa_env_set_var(&KBAD, 3, &V1, 6)
    call @pi(r)
    r = call @sa_env_has(&KBAD, 3)
    call @pi(r)
    d = call @sa_env_vars_json()
    ln = load d+0 as u64
    dp = ptr_add d, 16
    call @ps(&dp, ln)
    !dp
    !d
    r = call @sa_env_remove_var(&K1, 11)
    call @pi(r)
    r = call @sa_env_has(&K1, 11)
    call @pi(r)
    r = call @sa_unsetenv(&K1, 11)
    call @pi(r)
    d = call @sa_env_temp_dir()
    ln = load d+0 as u64
    dp = ptr_add d, 16
    call @ps(&dp, ln)
    !dp
    !d
    d = call @sa_env_current_exe()
    ln = load d+0 as u64
    ok = sge ln, 1
    call @pi(ok)
    !ln
    !d
    n = call @sa_env_argc()
    call @pi(n)
    d = call @sa_env_args_json()
    ln = load d+0 as u64
    ok = sge ln, 2
    call @pi(ok)
    !ln
    !d
    d = call @sa_env_split_paths_json(&PATHS, 9)
    ln = load d+0 as u64
    dp = ptr_add d, 16
    call @ps(&dp, ln)
    !dp
    !d
    d = call @sa_env_join_paths_json(&JARR, 25)
    ln = load d+0 as u64
    dp = ptr_add d, 16
    call @ps(&dp, ln)
    !dp
    !d
    d = call @sa_env_join_paths_json(&JBAD, 5)
    call @pi(d)
    d = call @sa_env_xdg_data_home_dir()
    ln = load d+0 as u64
    dp = ptr_add d, 16
    call @ps(&dp, ln)
    !dp
    !d
    d = call @sa_env_xdg_config_home_dir()
    ln = load d+0 as u64
    dp = ptr_add d, 16
    call @ps(&dp, ln)
    !dp
    !d
    d = call @sa_env_xdg_state_home_dir()
    ln = load d+0 as u64
    dp = ptr_add d, 16
    call @ps(&dp, ln)
    !dp
    !d
    d = call @sa_env_xdg_cache_home_dir()
    ln = load d+0 as u64
    dp = ptr_add d, 16
    call @ps(&dp, ln)
    !dp
    !d
    d = call @sa_env_xdg_data_dirs()
    ln = load d+0 as u64
    dp = ptr_add d, 16
    call @ps(&dp, ln)
    !dp
    !d
    d = call @sa_env_xdg_config_dirs()
    ln = load d+0 as u64
    dp = ptr_add d, 16
    call @ps(&dp, ln)
    !dp
    !d
    d = call @sa_env_home_dir()
    ln = load d+0 as u64
    dp = ptr_add d, 16
    call @ps(&dp, ln)
    !dp
    !d
    r = call @sa_env_set_current_dir(&FIX, 7)
    call @pi(r)
    d = call @sa_env_current_dir()
    ln = load d+0 as u64
    call @pi(ln)
    !ln
    !d
    r = call @sa_env_set_current_dir(&MISS, 15)
    call @pi(r)
    h = call @sa_io_stdin()
    call @pi(h)
    h = call @sa_io_stdout()
    call @pi(h)
    h = call @sa_io_stderr()
    call @pi(h)
    r = call @sa_io_write(2, &OUTW, 6, &slot)
    call @pi(r)
    v = load slot+0 as u64
    call @pi(v)
    r = call @sa_io_write_all(3, &ERRW, 6)
    call @pi(r)
    r = call @sa_io_write(9, &OUTW, 6, &slot)
    call @pi(r)
    arr = alloc 32
    store arr+0, &AA as ptr
    store arr+8, 2 as u64
    store arr+16, &BB as ptr
    store arr+24, 3 as u64
    r = call @sa_io_writev_all(2, &arr, 2, 16)
    call @pi(r)
    r = call @sa_io_writev_all(2, &arr, 2, 8)
    call @pi(r)
    !arr
    pairs = alloc 32
    store pairs+0, 0 as u64
    store pairs+8, 3 as u64
    store pairs+16, 5 as u64
    store pairs+24, 99 as u64
    r = call @sa_io_writev_pairs(2, &BASE, 10, &pairs, 2)
    call @pi(r)
    r = call @sa_io_writev_pairs(9, &BASE, 10, &pairs, 2)
    call @pi(r)
    !pairs
    r = call @sa_io_read(1, &buf, 5, &slot)
    call @pi(r)
    v = load slot+0 as u64
    call @pi(v)
    call @ps(&buf, v)
    r = call @sa_io_read_exact(1, &buf, 3)
    call @pi(r)
    call @ps(&buf, 3)
    r = call @sa_io_read_line(1, 100, &slot)
    call @pi(r)
    lh = load slot+0 as u64
    p = call @sa_io_buffer_data(lh)
    ln = call @sa_io_buffer_len(lh)
    call @ps(&p, ln)
    !p
    r = call @sa_io_buffer_free(lh)
    call @pi(r)
    !lh
    r = call @sa_io_read(2, &buf, 5, &slot)
    call @pi(r)
    r = call @sa_io_close(1)
    call @pi(r)
    r = call @sa_io_close(9)
    call @pi(r)
    r = call @sa_io_flush(2)
    call @pi(r)
    !ok
    !buf
    !slot
    call @pn()
    return 0
''' + PRELUDE)

# ---------- proc ----------
# Signatures follow interp.ml need-indices exactly:
# run/spawn(argv,argc,out); *_cwd(argv,argc,cwd,clen,out);
# spawn_stream(argv,argc,outp,outo,oute);
# spawn_bidi(argv,argc,outp,outi,outo,oute);
# try_wait(h,ready,out); exec_capture(argv,argc,code,out,err);
# command_ext base: argv,argc,cwd,clen,has_cwd,arg0,alen,has_arg0,
# pgid,has_pgid,setsid, then variant tail, then out(s).
w("proc.sa", r"""
// self-written round7: process run/spawn/stream/bidi/capture/ext
@extern sa_std_process_run(&a: ptr, argc: u64, &out: ptr) -> i64
@extern sa_std_process_run_cwd(&a: ptr, argc: u64, &c: ptr, clen: u64, &out: ptr) -> i64
@extern sa_std_process_spawn(&a: ptr, argc: u64, &out: ptr) -> i64
@extern sa_std_process_spawn_cwd(&a: ptr, argc: u64, &c: ptr, clen: u64, &out: ptr) -> i64
@extern sa_std_process_spawn_stream(&a: ptr, argc: u64, &op: ptr, &oo: ptr, &oe: ptr) -> i64
@extern sa_std_process_spawn_stream_cwd(&a: ptr, argc: u64, &c: ptr, clen: u64, &op: ptr, &oo: ptr, &oe: ptr) -> i64
@extern sa_std_process_spawn_bidi(&a: ptr, argc: u64, &op: ptr, &oi: ptr, &oo: ptr, &oe: ptr) -> i64
@extern sa_std_process_spawn_bidi_cwd(&a: ptr, argc: u64, &c: ptr, clen: u64, &op: ptr, &oi: ptr, &oo: ptr, &oe: ptr) -> i64
@extern sa_std_process_child_id(h: u64, &out: ptr) -> i64
@extern sa_std_process_wait(h: u64, &out: ptr) -> i64
@extern sa_std_process_wait_raw(h: u64, &out: ptr) -> i64
@extern sa_std_process_try_wait(h: u64, &ready: ptr, &out: ptr) -> i64
@extern sa_std_process_try_wait_raw(h: u64, &ready: ptr, &out: ptr) -> i64
@extern sa_std_process_read_stdout(h: u64, &b: ptr, cap: u64, &out: ptr) -> i64
@extern sa_std_process_read_stderr(h: u64, &b: ptr, cap: u64, &out: ptr) -> i64
@extern sa_std_process_exec_capture(&a: ptr, argc: u64, &code: ptr, &oo: ptr, &oe: ptr) -> i64
@extern sa_std_process_exec_capture_cwd(&a: ptr, argc: u64, &c: ptr, clen: u64, &code: ptr, &oo: ptr, &oe: ptr) -> i64
@extern sa_fmt_buffer_data(h: u64) -> ptr
@extern sa_fmt_buffer_len(h: u64) -> u64
@extern sa_fmt_buffer_free(h: u64) -> i64
@extern sa_fs_file_write_all(h: u64, &d: ptr, dlen: u64) -> i64
@extern sa_fs_file_close(h: u64) -> i64
@extern sa_std_process_kill(h: u64) -> i64
@extern sa_std_process_send_signal(h: u64, sig: i64) -> i64
@extern sa_std_process_close(h: u64) -> i64
@extern sa_std_process_exit_status_code(st: i64) -> i64
@extern sa_std_process_exit_status_signal(st: i64) -> i64
@extern sa_std_process_exit_status_stopped_signal(st: i64) -> i64
@extern sa_std_process_exit_status_continued(st: i64) -> i64
@extern sa_std_process_exit_status_core_dumped(st: i64) -> i64
@extern sa_std_process_id() -> i64
@extern sa_std_process_parent_id() -> i64
@extern sa_std_process_user_id() -> i64
@extern sa_std_process_group_id() -> i64
@extern sa_std_process_run_command_ext(&a: ptr, argc: u64, &c: ptr, clen: u64, hc: i64, &z: ptr, zlen: u64, hz: i64, pgid: i64, hp: i64, setsid: i64, &out: ptr) -> i64
@extern sa_std_process_spawn_command_ext(&a: ptr, argc: u64, &c: ptr, clen: u64, hc: i64, &z: ptr, zlen: u64, hz: i64, pgid: i64, hp: i64, setsid: i64, &out: ptr) -> i64
@extern sa_std_process_spawn_stream_command_ext(&a: ptr, argc: u64, &c: ptr, clen: u64, hc: i64, &z: ptr, zlen: u64, hz: i64, pgid: i64, hp: i64, setsid: i64, &op: ptr, &oo: ptr, &oe: ptr) -> i64
@extern sa_std_process_run_command_ext_pidfd(&a: ptr, argc: u64, &c: ptr, clen: u64, hc: i64, &z: ptr, zlen: u64, hz: i64, pgid: i64, hp: i64, setsid: i64, cpfd: i64, &out: ptr) -> i64
@extern sa_std_process_spawn_command_ext_pidfd(&a: ptr, argc: u64, &c: ptr, clen: u64, hc: i64, &z: ptr, zlen: u64, hz: i64, pgid: i64, hp: i64, setsid: i64, cpfd: i64, &out: ptr) -> i64
@extern sa_std_process_spawn_stream_command_ext_pidfd(&a: ptr, argc: u64, &c: ptr, clen: u64, hc: i64, &z: ptr, zlen: u64, hz: i64, pgid: i64, hp: i64, setsid: i64, cpfd: i64, &op: ptr, &oo: ptr, &oe: ptr) -> i64
@extern sa_std_process_run_command_ext_uid_gid(&a: ptr, argc: u64, &c: ptr, clen: u64, hc: i64, &z: ptr, zlen: u64, hz: i64, pgid: i64, hp: i64, setsid: i64, uid: i64, hu: i64, gid: i64, hg: i64, &out: ptr) -> i64
@extern sa_std_process_spawn_command_ext_uid_gid(&a: ptr, argc: u64, &c: ptr, clen: u64, hc: i64, &z: ptr, zlen: u64, hz: i64, pgid: i64, hp: i64, setsid: i64, uid: i64, hu: i64, gid: i64, hg: i64, &out: ptr) -> i64
@extern sa_std_process_spawn_stream_command_ext_uid_gid(&a: ptr, argc: u64, &c: ptr, clen: u64, hc: i64, &z: ptr, zlen: u64, hz: i64, pgid: i64, hp: i64, setsid: i64, uid: i64, hu: i64, gid: i64, hg: i64, &op: ptr, &oo: ptr, &oe: ptr) -> i64
@extern sa_std_process_run_command_ext_groups(&a: ptr, argc: u64, &c: ptr, clen: u64, hc: i64, &z: ptr, zlen: u64, hz: i64, pgid: i64, hp: i64, setsid: i64, &g: ptr, glen: u64, hg: i64, &out: ptr) -> i64
@extern sa_std_process_spawn_command_ext_groups(&a: ptr, argc: u64, &c: ptr, clen: u64, hc: i64, &z: ptr, zlen: u64, hz: i64, pgid: i64, hp: i64, setsid: i64, &g: ptr, glen: u64, hg: i64, &out: ptr) -> i64
@extern sa_std_process_spawn_stream_command_ext_groups(&a: ptr, argc: u64, &c: ptr, clen: u64, hc: i64, &z: ptr, zlen: u64, hz: i64, pgid: i64, hp: i64, setsid: i64, &g: ptr, glen: u64, hg: i64, &op: ptr, &oo: ptr, &oe: ptr) -> i64
@extern sa_std_process_run_command_ext_chroot(&a: ptr, argc: u64, &c: ptr, clen: u64, hc: i64, &z: ptr, zlen: u64, hz: i64, pgid: i64, hp: i64, setsid: i64, &r: ptr, rlen: u64, hr: i64, &out: ptr) -> i64
@extern sa_std_process_spawn_command_ext_chroot(&a: ptr, argc: u64, &c: ptr, clen: u64, hc: i64, &z: ptr, zlen: u64, hz: i64, pgid: i64, hp: i64, setsid: i64, &r: ptr, rlen: u64, hr: i64, &out: ptr) -> i64
@extern sa_std_process_spawn_stream_command_ext_chroot(&a: ptr, argc: u64, &c: ptr, clen: u64, hc: i64, &z: ptr, zlen: u64, hz: i64, pgid: i64, hp: i64, setsid: i64, &r: ptr, rlen: u64, hr: i64, &op: ptr, &oo: ptr, &oe: ptr) -> i64
@extern sa_std_process_exec_command_ext(&a: ptr, argc: u64, &c: ptr, clen: u64, hc: i64, &z: ptr, zlen: u64, hz: i64, pgid: i64, hp: i64, setsid: i64, uid: i64, hu: i64, gid: i64, hg: i64, &g: ptr, glen: u64, hgr: i64, &r: ptr, rlen: u64, hr: i64) -> i64
@extern sa_std_pidfd_wait(h: u64, &out: ptr) -> i64
@extern sa_std_pidfd_wait_raw(h: u64, &out: ptr) -> i64
@extern sa_std_pidfd_try_wait(h: u64, &ready: ptr, &out: ptr) -> i64
@extern sa_std_pidfd_try_wait_raw(h: u64, &ready: ptr, &out: ptr) -> i64
@extern sa_std_pidfd_send_signal(h: u64, sig: i64) -> i64
@extern sa_std_pidfd_kill(h: u64) -> i64
@extern sa_std_process_pidfd(h: u64, &out: ptr) -> i64
@extern sa_std_process_into_pidfd(h: u64, &out: ptr) -> i64
@extern sa_std_process_kill_process_group(h: u64) -> i64
@extern sa_std_process_send_process_group_signal(h: u64, sig: i64) -> i64
@extern sa_last_errno() -> i64
@const ECHO = utf8:"/bin/echo"
@const HI = utf8:"hi"
@const TRUE = utf8:"/bin/true"
@const FALSE = utf8:"/bin/false"
@const CAT = utf8:"/bin/cat"
@const SH = utf8:"/bin/sh"
@const DASHC = utf8:"-c"
@const SHCMD = utf8:"echo out; echo err 1>&2; exit 3"
@const SLEEP = utf8:"/bin/sleep"
@const S5 = utf8:"5"
@const FIX = utf8:"fixture"
@const MISS = utf8:"/no-such-prog-xyz"
@const NOCHROOT = utf8:"/no-such-chroot-xyz"
@const MEOW = utf8:"meow"
@main() -> i32:
L_ENTRY:
    slot = alloc 8
    slot2 = alloc 8
    slot3 = alloc 8
    slot4 = alloc 8
    argv = alloc 48
    buf = alloc 128
    store argv+0, &TRUE as ptr
    store argv+8, 9 as u64
    store argv+16, &HI as ptr
    store argv+24, 2 as u64
    r = call @sa_std_process_run(&argv, 1, &slot)
    call @pi(r)
    ph = load slot+0 as u64
    r = call @sa_std_process_wait(ph, &slot)
    call @pi(r)
    v = load slot+0 as u64
    call @pi(v)
    !ph
    r = call @sa_std_process_run_cwd(&argv, 1, &FIX, 7, &slot)
    call @pi(r)
    ph = load slot+0 as u64
    r = call @sa_std_process_wait(ph, &slot)
    !r
    v = load slot+0 as u64
    call @pi(v)
    !ph
    r = call @sa_std_process_spawn(&argv, 1, &slot)
    call @pi(r)
    ph = load slot+0 as u64
    r = call @sa_std_process_child_id(ph, &slot)
    call @pi(r)
    v = load slot+0 as u32
    ok = sge v, 2
    call @pi(ok)
    r = call @sa_std_process_read_stdout(ph, &buf, 100, &slot)
    call @pi(r)
    r = call @sa_std_process_wait(ph, &slot)
    call @pi(r)
    v = load slot+0 as u64
    call @pi(v)
    r = call @sa_std_process_close(ph)
    call @pi(r)
    !ph
    r = call @sa_std_process_spawn_cwd(&argv, 1, &FIX, 7, &slot)
    call @pi(r)
    ph = load slot+0 as u64
    r = call @sa_std_process_wait_raw(ph, &slot)
    call @pi(r)
    v = load slot+0 as u64
    call @pi(v)
    !ph
    store argv+0, &ECHO as ptr
    r = call @sa_std_process_spawn_stream(&argv, 2, &slot, &slot2, &slot3)
    call @pi(r)
    ph = load slot+0 as u64
    oh = load slot2+0 as u64
    eh = load slot3+0 as u64
    r = call @sa_std_process_read_stdout(ph, &buf, 100, &slot)
    call @pi(r)
    ln = load slot+0 as u64
    call @pi(ln)
    call @ps(&buf, ln)
    r = call @sa_std_process_read_stderr(ph, &buf, 100, &slot)
    call @pi(r)
    ln = load slot+0 as u64
    call @pi(ln)
    r = call @sa_std_process_try_wait(ph, &slot, &slot2)
    call @pi(r)
    v = load slot+0 as u64
    ok = sge v, 0
    call @pi(ok)
    r = call @sa_std_process_wait(ph, &slot)
    call @pi(r)
    v = load slot+0 as u64
    call @pi(v)
    r = call @sa_std_process_try_wait_raw(ph, &slot, &slot2)
    call @pi(r)
    v = load slot+0 as u64
    call @pi(v)
    v = load slot2+0 as u64
    call @pi(v)
    !ph
    !oh
    !eh
    store argv+0, &CAT as ptr
    store argv+8, 8 as u64
    r = call @sa_std_process_spawn_bidi(&argv, 1, &slot, &slot2, &slot3, &slot4)
    call @pi(r)
    ph = load slot+0 as u64
    ih = load slot2+0 as u64
    oh = load slot3+0 as u64
    eh = load slot4+0 as u64
    r = call @sa_fs_file_write_all(ih, &MEOW, 4)
    call @pi(r)
    r = call @sa_fs_file_close(ih)
    call @pi(r)
    !ih
    r = call @sa_std_process_read_stdout(ph, &buf, 100, &slot)
    call @pi(r)
    ln = load slot+0 as u64
    call @pi(ln)
    call @ps(&buf, ln)
    r = call @sa_std_process_wait(ph, &slot)
    call @pi(r)
    v = load slot+0 as u64
    call @pi(v)
    !ph
    !oh
    !eh
    r = call @sa_std_process_spawn_bidi_cwd(&argv, 1, &FIX, 7, &slot, &slot2, &slot3, &slot4)
    call @pi(r)
    ph = load slot+0 as u64
    ih = load slot2+0 as u64
    r = call @sa_fs_file_close(ih)
    !r
    !ih
    r = call @sa_std_process_wait(ph, &slot)
    call @pi(r)
    v = load slot+0 as u64
    call @pi(v)
    !ph
    r = call @sa_std_process_spawn_stream_cwd(&argv, 1, &FIX, 7, &slot, &slot2, &slot3)
    call @pi(r)
    ph = load slot+0 as u64
    r = call @sa_std_process_kill(ph)
    call @pi(r)
    r = call @sa_std_process_close(ph)
    call @pi(r)
    !ph
    store argv+0, &SH as ptr
    store argv+8, 7 as u64
    store argv+16, &DASHC as ptr
    store argv+24, 2 as u64
    store argv+32, &SHCMD as ptr
    store argv+40, 30 as u64
    r = call @sa_std_process_exec_capture(&argv, 3, &slot, &slot2, &slot3)
    call @pi(r)
    v = load slot+0 as i32
    call @pi(v)
    fh = load slot2+0 as u64
    p = call @sa_fmt_buffer_data(fh)
    ln = call @sa_fmt_buffer_len(fh)
    call @ps(&p, ln)
    !p
    r = call @sa_fmt_buffer_free(fh)
    !r
    !fh
    fh = load slot3+0 as u64
    p = call @sa_fmt_buffer_data(fh)
    ln = call @sa_fmt_buffer_len(fh)
    call @ps(&p, ln)
    !p
    r = call @sa_fmt_buffer_free(fh)
    !r
    !fh
    r = call @sa_std_process_exec_capture_cwd(&argv, 3, &FIX, 7, &slot, &slot2, &slot3)
    call @pi(r)
    v = load slot+0 as i32
    call @pi(v)
    fh = load slot2+0 as u64
    r = call @sa_fmt_buffer_free(fh)
    !r
    !fh
    fh = load slot3+0 as u64
    r = call @sa_fmt_buffer_free(fh)
    !r
    !fh
    v = call @sa_std_process_exit_status_code(768)
    call @pi(v)
    v = call @sa_std_process_exit_status_code(9)
    call @pi(v)
    v = call @sa_std_process_exit_status_signal(9)
    call @pi(v)
    v = call @sa_std_process_exit_status_signal(768)
    call @pi(v)
    v = call @sa_std_process_exit_status_stopped_signal(4991)
    call @pi(v)
    v = call @sa_std_process_exit_status_continued(65535)
    call @pi(v)
    v = call @sa_std_process_exit_status_core_dumped(137)
    call @pi(v)
    v = call @sa_std_process_id()
    ok = sge v, 2
    call @pi(ok)
    v = call @sa_std_process_parent_id()
    ok = sge v, 1
    call @pi(ok)
    v = call @sa_std_process_user_id()
    call @pi(v)
    v = call @sa_std_process_group_id()
    call @pi(v)
    store argv+0, &TRUE as ptr
    store argv+8, 9 as u64
    r = call @sa_std_process_run_command_ext(&argv, 1, &FIX, 7, 1, &TRUE, 9, 1, 0, 0, 1, &slot)
    call @pi(r)
    ph = load slot+0 as u64
    r = call @sa_std_process_wait(ph, &slot)
    !r
    v = load slot+0 as u64
    call @pi(v)
    !ph
    r = call @sa_std_process_spawn_command_ext(&argv, 1, &FIX, 0, 0, &TRUE, 0, 0, 0, 0, 0, &slot)
    call @pi(r)
    ph = load slot+0 as u64
    r = call @sa_std_process_wait(ph, &slot)
    !r
    v = load slot+0 as u64
    call @pi(v)
    !ph
    r = call @sa_std_process_spawn_stream_command_ext(&argv, 1, &FIX, 0, 0, &TRUE, 0, 0, 0, 0, 0, &slot, &slot2, &slot3)
    call @pi(r)
    ph = load slot+0 as u64
    r = call @sa_std_process_wait(ph, &slot)
    !r
    v = load slot+0 as u64
    call @pi(v)
    !ph
    r = call @sa_std_process_run_command_ext_pidfd(&argv, 1, &FIX, 0, 0, &TRUE, 0, 0, 0, 0, 0, 1, &slot)
    call @pi(r)
    ph = load slot+0 as u64
    r = call @sa_std_process_wait(ph, &slot)
    !r
    v = load slot+0 as u64
    call @pi(v)
    !ph
    r = call @sa_std_process_spawn_command_ext_pidfd(&argv, 1, &FIX, 0, 0, &TRUE, 0, 0, 0, 0, 0, 1, &slot)
    call @pi(r)
    ph = load slot+0 as u64
    r = call @sa_std_process_pidfd(ph, &slot)
    call @pi(r)
    pf = load slot+0 as u64
    ok = sge pf, 3
    call @pi(ok)
    r = call @sa_std_pidfd_try_wait(pf, &slot, &slot2)
    call @pi(r)
    v = load slot+0 as u64
    ok = sge v, 0
    call @pi(ok)
    r = call @sa_std_pidfd_wait(pf, &slot)
    call @pi(r)
    v = load slot+0 as u64
    call @pi(v)
    !pf
    r = call @sa_std_process_wait(ph, &slot)
    call @pi(r)
    v = load slot+0 as u64
    call @pi(v)
    !ph
    r = call @sa_std_process_spawn_stream_command_ext_pidfd(&argv, 1, &FIX, 0, 0, &TRUE, 0, 0, 0, 0, 0, 1, &slot, &slot2, &slot3)
    call @pi(r)
    ph = load slot+0 as u64
    r = call @sa_std_process_into_pidfd(ph, &slot)
    call @pi(r)
    pf = load slot+0 as u64
    r = call @sa_std_pidfd_try_wait_raw(pf, &slot, &slot2)
    call @pi(r)
    v = load slot+0 as u64
    ok = sge v, 0
    call @pi(ok)
    r = call @sa_std_pidfd_wait_raw(pf, &slot)
    call @pi(r)
    v = load slot+0 as u64
    call @pi(v)
    !pf
    !ph
    uid = call @sa_std_process_user_id()
    gid = call @sa_std_process_group_id()
    r = call @sa_std_process_run_command_ext_uid_gid(&argv, 1, &FIX, 0, 0, &TRUE, 0, 0, 0, 0, 0, uid, 1, gid, 1, &slot)
    call @pi(r)
    ph = load slot+0 as u64
    r = call @sa_std_process_wait(ph, &slot)
    !r
    v = load slot+0 as u64
    call @pi(v)
    !ph
    r = call @sa_std_process_spawn_command_ext_uid_gid(&argv, 1, &FIX, 0, 0, &TRUE, 0, 0, 0, 0, 0, uid, 1, gid, 1, &slot)
    call @pi(r)
    ph = load slot+0 as u64
    r = call @sa_std_process_wait(ph, &slot)
    !r
    v = load slot+0 as u64
    call @pi(v)
    !ph
    r = call @sa_std_process_spawn_stream_command_ext_uid_gid(&argv, 1, &FIX, 0, 0, &TRUE, 0, 0, 0, 0, 0, uid, 1, gid, 1, &slot, &slot2, &slot3)
    call @pi(r)
    ph = load slot+0 as u64
    r = call @sa_std_process_wait(ph, &slot)
    !r
    v = load slot+0 as u64
    call @pi(v)
    !ph
    grp = alloc 8
    store grp+0, gid as u64
    r = call @sa_std_process_run_command_ext_groups(&argv, 1, &FIX, 0, 0, &TRUE, 0, 0, 0, 0, 0, &grp, 1, 1, &slot)
    call @pi(r)
    ph = load slot+0 as u64
    r = call @sa_std_process_wait(ph, &slot)
    !r
    v = load slot+0 as u64
    call @pi(v)
    !ph
    r = call @sa_std_process_spawn_command_ext_groups(&argv, 1, &FIX, 0, 0, &TRUE, 0, 0, 0, 0, 0, &grp, 1, 1, &slot)
    call @pi(r)
    ph = load slot+0 as u64
    r = call @sa_std_process_wait(ph, &slot)
    !r
    v = load slot+0 as u64
    call @pi(v)
    !ph
    r = call @sa_std_process_spawn_stream_command_ext_groups(&argv, 1, &FIX, 0, 0, &TRUE, 0, 0, 0, 0, 0, &grp, 1, 1, &slot, &slot2, &slot3)
    call @pi(r)
    ph = load slot+0 as u64
    r = call @sa_std_process_wait(ph, &slot)
    !r
    v = load slot+0 as u64
    call @pi(v)
    !ph
    !grp
    !uid
    !gid
    r = call @sa_std_process_run_command_ext_chroot(&argv, 1, &FIX, 0, 0, &TRUE, 0, 0, 0, 0, 0, &NOCHROOT, 19, 1, &slot)
    call @pi(r)
    r = call @sa_std_process_spawn_command_ext_chroot(&argv, 1, &FIX, 0, 0, &TRUE, 0, 0, 0, 0, 0, &NOCHROOT, 19, 1, &slot)
    call @pi(r)
    r = call @sa_std_process_spawn_stream_command_ext_chroot(&argv, 1, &FIX, 0, 0, &TRUE, 0, 0, 0, 0, 0, &NOCHROOT, 19, 1, &slot, &slot2, &slot3)
    call @pi(r)
    grp = alloc 8
    store grp+0, 0 as u64
    r = call @sa_std_process_exec_command_ext(&argv, 1, &FIX, 0, 0, &TRUE, 0, 0, 0, 0, 0, 0, 0, 0, 0, &grp, 0, 0, &NOCHROOT, 0, 0)
    call @pi(r)
    store argv+0, &FALSE as ptr
    store argv+8, 10 as u64
    r = call @sa_std_process_exec_command_ext(&argv, 1, &FIX, 0, 0, &FALSE, 0, 0, 0, 0, 0, 0, 0, 0, 0, &grp, 0, 0, &NOCHROOT, 0, 0)
    call @pi(r)
    store argv+0, &MISS as ptr
    store argv+8, 17 as u64
    r = call @sa_std_process_exec_command_ext(&argv, 1, &FIX, 0, 0, &MISS, 0, 0, 0, 0, 0, 0, 0, 0, 0, &grp, 0, 0, &NOCHROOT, 0, 0)
    call @pi(r)
    !grp
    r = call @sa_std_process_run(&argv, 1, &slot)
    call @pi(r)
    e = call @sa_last_errno()
    call @pi(e)
    !e
    store argv+0, &SLEEP as ptr
    store argv+8, 10 as u64
    store argv+16, &S5 as ptr
    store argv+24, 1 as u64
    r = call @sa_std_process_spawn(&argv, 2, &slot)
    call @pi(r)
    ph = load slot+0 as u64
    r = call @sa_std_process_send_signal(ph, 0)
    call @pi(r)
    r = call @sa_std_process_send_process_group_signal(ph, 0)
    call @pi(r)
    r = call @sa_std_process_kill(ph)
    call @pi(r)
    r = call @sa_std_process_kill_process_group(ph)
    call @pi(r)
    !ph
    r = call @sa_std_process_spawn(&argv, 2, &slot)
    call @pi(r)
    ph = load slot+0 as u64
    r = call @sa_std_process_pidfd(ph, &slot)
    call @pi(r)
    pf = load slot+0 as u64
    r = call @sa_std_pidfd_send_signal(pf, 0)
    call @pi(r)
    r = call @sa_std_pidfd_kill(pf)
    call @pi(r)
    !pf
    r = call @sa_std_process_wait(ph, &slot)
    call @pi(r)
    v = load slot+0 as u64
    call @pi(v)
    !ph
    !ok
    !buf
    !argv
    !slot
    !slot2
    !slot3
    !slot4
    call @pn()
    return 0
""" + PRELUDE)


w("proc_abort.sa", r"""
// self-written round7: abort panic shape
@extern sa_std_process_abort() -> i64
@main() -> i32:
L_ENTRY:
    r = call @sa_std_process_abort()
    call @pi(r)
    return 0
""" + PRELUDE)

w("fallible_err.sa", r"""
// self-written round7: fallible error propagates as rc
@extern sa_fs_read_file(&p: ptr, plen: u64, maxb: u64) -> u64!
@const PM = utf8:"work/missing.txt"
@main() -> i32!:
L_ENTRY:
    hr = call @sa_fs_read_file(&PM, 16, 100)
    h = ? hr
    call @pi(h)
    return 0
""" + PRELUDE)

# ---------- unix ----------
w("unix.sa", r"""
// self-written round7: unix fork/exec/spawn/waitpid/pipe/stat/lockf
@extern sa_unix_fork() -> i64
@extern sa_unix_exit(code: i64) -> i64
@extern sa_unix_execve(&p: ptr, plen: u64, &a: ptr, argc: u64, &e: ptr, envc: u64) -> i64
@extern sa_unix_spawn(&p: ptr, plen: u64, &a: ptr, argc: u64, &e: ptr, envc: u64, &cfg: ptr) -> i64
@extern sa_unix_waitpid(pid: i64, &out: ptr, opts: i64) -> i64
@extern sa_unix_kill(pid: i64, sig: i64) -> i64
@extern sa_unix_setsid() -> i64
@extern sa_unix_setpgid(pid: i64, pgid: i64) -> i64
@extern sa_unix_getpgid(pid: i64) -> i64
@extern sa_unix_getsid(pid: i64) -> i64
@extern sa_unix_lockf(fd: i64, cmd: i64, len: i64) -> i64
@extern sa_pipe(&out: ptr, flags: i64) -> i64
@extern sa_dup2(oldfd: i64, newfd: i64, flags: i64) -> i64
@extern sa_fcntl(fd: i64, cmd: i64, arg: i64) -> i64
@extern sa_umask(mode: i64) -> i64
@extern sa_stat(&p: ptr, plen: u64, &out: ptr) -> i64
@extern sa_lstat(&p: ptr, plen: u64, &out: ptr) -> i64
@extern sa_fstat(fd: i64, &out: ptr) -> i64
@extern sa_access(&p: ptr, plen: u64, mode: i64) -> i64
@extern sa_chmod(&p: ptr, plen: u64, mode: i64) -> i64
@extern sa_fchmod(fd: i64, mode: i64) -> i64
@extern sa_fd_write(fd: i64, &d: ptr, dlen: u64) -> i64
@extern sa_fd_read(fd: i64, &b: ptr, cap: u64) -> i64
@extern sa_fd_close(fd: i64) -> i64
@extern sa_fs_file_open(&p: ptr, plen: u64, flags: i64) -> i64
@extern sa_fs_file_close(h: u64) -> i64
@extern sa_fs_write_file(&p: ptr, plen: u64, &d: ptr, dlen: u64) -> i64
@extern sa_std_fs_read_file(&p: ptr, plen: u64, maxb: u64, &out: ptr) -> i64
@extern sa_fmt_buffer_data(h: u64) -> ptr
@extern sa_fmt_buffer_len(h: u64) -> u64
@extern sa_fmt_buffer_free(h: u64) -> i64
@extern sa_std_process_id() -> i64
@extern sa_last_errno() -> i64
@const TRUE = utf8:"/bin/true"
@const TRUENAME = utf8:"true"
@const ECHO = utf8:"/bin/echo"
@const HI = utf8:"spawned"
@const MISS = utf8:"/no-such-prog-xyz"
@const PATHKV = utf8:"PATH=/usr/bin:/bin"
@const FOOKV = utf8:"FOO=bar"
@const P1 = utf8:"work/u.txt"
@const POUT = utf8:"work/out.txt"
@const DATA = utf8:"unixdata"
@const CHILD = utf8:"child"
@main() -> i32:
L_ENTRY:
    slot = alloc 8
    buf = alloc 256
    r = call @sa_fs_write_file(&P1, 10, &DATA, 8)
    call @pi(r)
    old = call @sa_umask(18)
    call @pi(old)
    r = call @sa_umask(old)
    call @pi(r)
    !old
    r = call @sa_access(&P1, 10, 0)
    call @pi(r)
    r = call @sa_access(&P1, 10, 4)
    call @pi(r)
    r = call @sa_chmod(&P1, 10, 384)
    call @pi(r)
    r = call @sa_stat(&P1, 10, &buf)
    call @pi(r)
    v = load buf+48 as i64
    call @pi(v)
    v = load buf+24 as u32
    m = and v, 61440
    call @pi(m)
    !m
    m = and v, 511
    call @pi(m)
    !m
    !v
    r = call @sa_lstat(&P1, 10, &buf)
    call @pi(r)
    v = load buf+48 as i64
    call @pi(v)
    !v
    h = call @sa_fs_file_open(&P1, 10, 1)
    raw = sub h, 1000000
    r = call @sa_fstat(raw, &buf)
    call @pi(r)
    v = load buf+48 as i64
    call @pi(v)
    !v
    r = call @sa_fchmod(raw, 420)
    call @pi(r)
    r = call @sa_unix_lockf(raw, 2, 0)
    call @pi(r)
    r = call @sa_unix_lockf(raw, 3, 0)
    call @pi(r)
    r = call @sa_unix_lockf(raw, 5, 0)
    call @pi(r)
    r = call @sa_unix_lockf(raw, 4, 0)
    call @pi(r)
    r = call @sa_unix_lockf(raw, 0, 0)
    call @pi(r)
    r = call @sa_unix_lockf(raw, 9, 0)
    call @pi(r)
    r = call @sa_fcntl(raw, 3, 0)
    ok = sge r, 0
    call @pi(ok)
    r = call @sa_fcntl(raw, 0, 10)
    ok = sge r, 10
    call @pi(ok)
    r = call @sa_fd_close(r)
    call @pi(r)
    r = call @sa_fcntl(raw, 99, 0)
    call @pi(r)
    r = call @sa_dup2(raw, raw, 524288)
    eqv = eq r, raw
    call @pi(eqv)
    !eqv
    r = call @sa_dup2(raw, raw, 7)
    call @pi(r)
    r = call @sa_fs_file_close(h)
    call @pi(r)
    !h
    !raw
    fds = alloc 8
    store fds+0, 0 as u64
    r = call @sa_pipe(&fds, 524288)
    call @pi(r)
    rfd = load fds+0 as i32
    wfd = load fds+4 as i32
    ok = sge rfd, 3
    call @pi(ok)
    n = call @sa_fd_write(wfd, &DATA, 8)
    call @pi(n)
    n = call @sa_fd_read(rfd, &buf, 8)
    call @pi(n)
    call @ps(&buf, 8)
    r = call @sa_fd_close(rfd)
    call @pi(r)
    r = call @sa_fd_close(wfd)
    call @pi(r)
    !rfd
    !wfd
    r = call @sa_pipe(&fds, 3)
    call @pi(r)
    v = load fds+0 as u32
    call @pi(v)
    !v
    !fds
    me = call @sa_std_process_id()
    r = call @sa_unix_getpgid(0)
    ok = sge r, 1
    call @pi(ok)
    r = call @sa_unix_getsid(0)
    ok = sge r, 1
    call @pi(ok)
    r = call @sa_unix_getpgid(999999)
    call @pi(r)
    r = call @sa_unix_kill(me, 0)
    call @pi(r)
    r = call @sa_unix_kill(999999, 0)
    call @pi(r)
    !me
    argv = alloc 32
    store argv+0, &TRUE as ptr
    store argv+8, 9 as u64
    envp = alloc 32
    store envp+0, &PATHKV as ptr
    store envp+8, 18 as u64
    store envp+16, &FOOKV as ptr
    store envp+24, 7 as u64
    cfg = alloc 64
    memset cfg, 0, 64
    store cfg+0, -1 as i32
    store cfg+4, -1 as i32
    store cfg+8, -1 as i32
    pid = call @sa_unix_spawn(&TRUE, 9, &argv, 1, &envp, 2, &cfg)
    ok = sge pid, 2
    call @pi(ok)
    r = call @sa_unix_waitpid(pid, &slot, 0)
    eqv = eq r, pid
    call @pi(eqv)
    !eqv
    st = load slot+0 as i32
    call @pi(st)
    !st
    !pid
    store cfg+12, 8 as u32
    pid = call @sa_unix_spawn(&TRUENAME, 4, &argv, 1, &envp, 2, &cfg)
    ok = sge pid, 2
    call @pi(ok)
    r = call @sa_unix_waitpid(pid, &slot, 0)
    !r
    st = load slot+0 as i32
    call @pi(st)
    !st
    !pid
    store cfg+12, 0 as u32
    r = call @sa_unix_spawn(&MISS, 17, &argv, 1, &envp, 2, &cfg)
    call @pi(r)
    e = call @sa_last_errno()
    call @pi(e)
    !e
    store cfg+12, 16 as u32
    pid = call @sa_unix_spawn(&MISS, 17, &argv, 1, &envp, 2, &cfg)
    ok = sge pid, 2
    call @pi(ok)
    r = call @sa_unix_waitpid(pid, &slot, 0)
    !r
    st = load slot+0 as i32
    call @pi(st)
    !st
    !pid
    store cfg+12, 0 as u32
    h = call @sa_fs_file_open(&POUT, 12, 7)
    raw = sub h, 1000000
    store cfg+4, raw as i32
    store argv+0, &ECHO as ptr
    store argv+8, 9 as u64
    store argv+16, &HI as ptr
    store argv+24, 7 as u64
    pid = call @sa_unix_spawn(&ECHO, 9, &argv, 2, &envp, 2, &cfg)
    ok = sge pid, 2
    call @pi(ok)
    r = call @sa_unix_waitpid(pid, &slot, 0)
    !r
    st = load slot+0 as i32
    call @pi(st)
    !st
    !pid
    r = call @sa_fs_file_close(h)
    call @pi(r)
    !h
    !raw
    r = call @sa_std_fs_read_file(&POUT, 12, 100, &slot)
    call @pi(r)
    fh = load slot+0 as u64
    p = call @sa_fmt_buffer_data(fh)
    ln = call @sa_fmt_buffer_len(fh)
    call @ps(&p, ln)
    !p
    r = call @sa_fmt_buffer_free(fh)
    !r
    !fh
    store cfg+4, -1 as i32
    store cfg+36, 1 as u32
    r = call @sa_unix_spawn(&TRUE, 9, &argv, 1, &envp, 2, &cfg)
    call @pi(r)
    store cfg+36, 0 as u32
    pid = call @sa_unix_fork()
    ischild = eq pid, 0
    br ischild -> L_CHILD, L_PARENT
L_CHILD:
    !ischild
    !pid
    call @ps(&CHILD, 5)
    r = call @sa_unix_setsid()
    ok = sge r, 2
    call @pi(ok)
    call @pn()
    r = call @sa_unix_exit(7)
    !r
    return 99
L_PARENT:
    !ischild
    r = call @sa_unix_waitpid(pid, &slot, 0)
    eqv = eq r, pid
    call @pi(eqv)
    !eqv
    !pid
    st = load slot+0 as i32
    call @pi(st)
    !st
    r = call @sa_unix_setpgid(0, 0)
    call @pi(r)
    pid = call @sa_unix_fork()
    ischild = eq pid, 0
    br ischild -> L_CHILD2, L_PARENT2
L_CHILD2:
    !ischild
    !pid
    store argv+0, &TRUE as ptr
    store argv+8, 9 as u64
    r = call @sa_unix_execve(&TRUE, 9, &argv, 1, &envp, 2)
    call @pi(r)
    call @pn()
    r = call @sa_unix_exit(5)
    !r
    return 99
L_PARENT2:
    !ischild
    r = call @sa_unix_waitpid(pid, &slot, 0)
    !r
    !pid
    st = load slot+0 as i32
    call @pi(st)
    !st
    pid = call @sa_unix_fork()
    ischild = eq pid, 0
    br ischild -> L_CHILD3, L_PARENT3
L_CHILD3:
    !ischild
    !pid
    r = call @sa_unix_execve(&MISS, 17, &argv, 1, &envp, 2)
    call @pi(r)
    call @pn()
    r = call @sa_unix_exit(6)
    !r
    return 99
L_PARENT3:
    !ischild
    r = call @sa_unix_waitpid(pid, &slot, 0)
    !r
    !pid
    st = load slot+0 as i32
    call @pi(st)
    !st
    r = call @sa_unix_waitpid(-1, &slot, 1)
    call @pi(r)
    r = call @sa_unix_waitpid(0, &slot, 99)
    call @pi(r)
    !ok
    !argv
    !envp
    !cfg
    !buf
    !slot
    call @pn()
    return 0
""" + PRELUDE)

# ---------- errors ----------
w("errors.sa", r"""
// self-written round7: bad handle / bad path error codes
@extern sa_fs_file_read(h: u64, &b: ptr, cap: u64) -> i64
@extern sa_fs_file_write(h: u64, &d: ptr, dlen: u64) -> i64
@extern sa_fs_file_seek(h: u64, w: i64, off: i64) -> i64
@extern sa_fs_file_close(h: u64) -> i64
@extern sa_fs_metadata_len(h: u64) -> i64
@extern sa_fs_metadata_free(h: u64) -> i64
@extern sa_fs_dir_entries_len(h: u64) -> i64
@extern sa_fs_dir_entries_free(h: u64) -> i64
@extern sa_fs_read_buffer_len(h: u64) -> u64
@extern sa_fs_read_buffer_free(h: u64) -> i64
@extern sa_fs_dir_buffer_len(h: u64) -> u64
@extern sa_fs_dir_buffer_free(h: u64) -> i64
@extern sa_io_buffer_len(h: u64) -> u64
@extern sa_io_buffer_free(h: u64) -> i64
@extern sa_std_fs_open_read(&p: ptr, plen: u64, &out: ptr) -> i64
@extern sa_std_process_wait(h: u64, &out: ptr) -> i64
@extern sa_std_process_kill(h: u64) -> i64
@extern sa_std_process_close(h: u64) -> i64
@extern sa_std_process_child_id(h: u64, &out: ptr) -> i64
@extern sa_std_pidfd_wait(h: u64, &out: ptr) -> i64
@extern sa_std_pidfd_wait_raw(h: u64, &out: ptr) -> i64
@extern sa_std_pidfd_try_wait(h: u64, &ready: ptr, &out: ptr) -> i64
@extern sa_std_pidfd_kill(h: u64) -> i64
@extern sa_env_set_var(&k: ptr, klen: u64, &v: ptr, vlen: u64) -> i64
@extern sa_env_get(&k: ptr, klen: u64) -> ptr
@extern sa_io_read(h: i64, &b: ptr, cap: u64, &out: ptr) -> i64
@extern sa_io_write(h: i64, &d: ptr, dlen: u64, &out: ptr) -> i64
@extern sa_fs_remove_file(&p: ptr, plen: u64) -> i64
@extern sa_fs_rename(&a: ptr, alen: u64, &b: ptr, blen: u64) -> i64
@extern sa_fs_copy_file(&a: ptr, alen: u64, &b: ptr, blen: u64) -> i64
@extern sa_last_errno() -> i64
@const PM = utf8:"work/missing.txt"
@const EMPTY = utf8:""
@const DATA = utf8:"x"
@main() -> i32:
L_ENTRY:
    buf = alloc 64
    slot = alloc 8
    r = call @sa_fs_file_read(999, &buf, 4)
    call @pi(r)
    r = call @sa_fs_file_write(999, &DATA, 1)
    call @pi(r)
    r = call @sa_fs_file_seek(999, 0, 0)
    call @pi(r)
    r = call @sa_fs_file_close(999)
    call @pi(r)
    r = call @sa_fs_metadata_len(999)
    call @pi(r)
    r = call @sa_fs_metadata_free(999)
    call @pi(r)
    r = call @sa_fs_dir_entries_len(999)
    call @pi(r)
    r = call @sa_fs_dir_entries_free(999)
    call @pi(r)
    r = call @sa_fs_read_buffer_len(999)
    call @pi(r)
    r = call @sa_fs_read_buffer_free(999)
    call @pi(r)
    r = call @sa_fs_dir_buffer_len(999)
    call @pi(r)
    r = call @sa_fs_dir_buffer_free(999)
    call @pi(r)
    r = call @sa_io_buffer_len(999)
    call @pi(r)
    r = call @sa_io_buffer_free(999)
    call @pi(r)
    r = call @sa_std_fs_open_read(&PM, 16, &slot)
    call @pi(r)
    e = call @sa_last_errno()
    call @pi(e)
    r = call @sa_std_process_wait(999, &slot)
    call @pi(r)
    r = call @sa_std_process_kill(999)
    call @pi(r)
    r = call @sa_std_process_close(999)
    call @pi(r)
    r = call @sa_std_process_child_id(999, &slot)
    call @pi(r)
    r = call @sa_std_pidfd_wait(999, &slot)
    call @pi(r)
    r = call @sa_std_pidfd_wait_raw(999, &slot)
    call @pi(r)
    r = call @sa_std_pidfd_try_wait(999, &slot, &buf)
    call @pi(r)
    r = call @sa_std_pidfd_kill(999)
    call @pi(r)
    r = call @sa_env_set_var(&EMPTY, 0, &DATA, 1)
    call @pi(r)
    d = call @sa_env_get(&EMPTY, 0)
    call @pi(d)
    r = call @sa_io_read(9, &buf, 4, &slot)
    call @pi(r)
    r = call @sa_io_write(9, &DATA, 1, &slot)
    call @pi(r)
    r = call @sa_fs_remove_file(&PM, 16)
    call @pi(r)
    r = call @sa_fs_rename(&PM, 16, &PM, 16)
    call @pi(r)
    r = call @sa_fs_copy_file(&PM, 16, &PM, 16)
    call @pi(r)
    !e
    !buf
    !slot
    call @pn()
    return 0
""" + PRELUDE)

print("done")
