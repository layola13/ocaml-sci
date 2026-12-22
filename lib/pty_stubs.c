/* sa_pty interpreter helpers.
 *
 * OCaml's Unix module has no ioctl binding, and a PTY cannot be
 * opened without one: a fresh /dev/ptmx slave is locked until
 * TIOCSPTLCK, its number comes from TIOCGPTN, the window size is
 * TIOCGWINSZ/TIOCSWINSZ, and the child's controlling terminal is
 * TIOCSCTTY.  These stubs are the minimal ioctl/poll surface the
 * interpreter needs; all policy and bookkeeping stays in OCaml.
 * The ASM backend does the same work with raw syscalls.
 *
 * Convention: 0 (or a non-negative value) on success, -errno on
 * failure.  File descriptors arrive as Unix.file_descr, which is
 * an int on Unix platforms.
 */

#include <errno.h>
#include <poll.h>
#include <sys/ioctl.h>
#include <termios.h>

#include <caml/mlvalues.h>

#ifndef TIOCGPTN
#define TIOCGPTN 0x80045430
#endif
#ifndef TIOCSPTLCK
#define TIOCSPTLCK 0x40045431
#endif

/* ioctl(fd, request, (int)arg) */
CAMLprim value sa_pty_ioctl_int(value fd, value request, value arg)
{
  int rc = ioctl(Int_val(fd), (unsigned long)Long_val(request),
                 Int_val(arg));
  if (rc < 0)
    return Val_int(-errno);
  return Val_int(0);
}

/* ioctl(fd, request, &(int)arg) -- TIOCSPTLCK takes an int*. */
CAMLprim value sa_pty_ioctl_ptr_int(value fd, value request, value arg)
{
  int v = Int_val(arg);
  int rc = ioctl(Int_val(fd), (unsigned long)Long_val(request), &v);
  if (rc < 0)
    return Val_int(-errno);
  return Val_int(0);
}

/* TIOCGPTN: the pts number for a ptmx master. */
CAMLprim value sa_pty_pts_number(value fd)
{
  unsigned int n = 0;
  if (ioctl(Int_val(fd), TIOCGPTN, &n) < 0)
    return Val_int(-errno);
  return Val_int((int)n);
}

/* TIOCGWINSZ packed as cols | (rows << 16). */
CAMLprim value sa_pty_winsize_get(value fd)
{
  struct winsize ws;
  if (ioctl(Int_val(fd), TIOCGWINSZ, &ws) < 0)
    return Val_int(-errno);
  return Val_int((int)ws.ws_col | ((int)ws.ws_row << 16));
}

/* TIOCSWINSZ with zero pixel dimensions, as openpty/winsize do. */
CAMLprim value sa_pty_winsize_set(value fd, value cols, value rows)
{
  struct winsize ws;
  ws.ws_col = (unsigned short)Int_val(cols);
  ws.ws_row = (unsigned short)Int_val(rows);
  ws.ws_xpixel = 0;
  ws.ws_ypixel = 0;
  if (ioctl(Int_val(fd), TIOCSWINSZ, &ws) < 0)
    return Val_int(-errno);
  return Val_int(0);
}

/* poll(2) for readability on the master, mapped to the sa_pty
 * event bits: 1 readable (POLLIN), 2 hangup/error (POLLHUP|POLLERR).
 * Unix.select cannot distinguish hangup from readable data. */
CAMLprim value sa_pty_poll(value fd, value timeout_ms)
{
  struct pollfd pfd;
  int rc;
  pfd.fd = Int_val(fd);
  pfd.events = POLLIN;
  pfd.revents = 0;
  rc = poll(&pfd, 1, Int_val(timeout_ms));
  if (rc < 0)
    return Val_int(-errno);
  {
    int events = 0;
    if (pfd.revents & POLLIN)
      events |= 1;
    if (pfd.revents & (POLLHUP | POLLERR))
      events |= 2;
    return Val_int(events);
  }
}

/* sa_std_net_interface_addresses_json interpreter helper: getifaddrs
 * snapshot as JSON text (empty string on failure). Schema matches
 * sa_std/net/net_info.sai. */
#include <arpa/inet.h>
#include <ifaddrs.h>
#include <net/if.h>
#include <netinet/in.h>
#include <stdio.h>
#include <string.h>
#include <sys/socket.h>

#include <caml/alloc.h>
#include <caml/memory.h>

CAMLprim value sa_ifaddrs_json(value unit)
{
  CAMLparam1(unit);
  struct ifaddrs *list = NULL;
  char buf[16384];
  size_t used = 0;
  int first = 1;
  (void)unit;
  if (getifaddrs(&list) != 0)
    CAMLreturn(caml_copy_string(""));
  used += (size_t)snprintf(buf + used, sizeof(buf) - used, "[");
  for (struct ifaddrs *ifa = list; ifa; ifa = ifa->ifa_next) {
    if (!ifa->ifa_addr)
      continue;
    int fam = ifa->ifa_addr->sa_family;
    if (fam != AF_INET && fam != AF_INET6)
      continue;
    char addr[INET6_ADDRSTRLEN] = "";
    char mask[INET6_ADDRSTRLEN] = "";
    char bcast[INET6_ADDRSTRLEN] = "";
    int prefix = 0;
    unsigned scope = 0;
    const unsigned char *mp = NULL;
    size_t mlen = 0;
    if (fam == AF_INET) {
      struct sockaddr_in *sin = (struct sockaddr_in *)ifa->ifa_addr;
      inet_ntop(fam, &sin->sin_addr, addr, sizeof(addr));
      if (ifa->ifa_netmask) {
        struct sockaddr_in *m = (struct sockaddr_in *)ifa->ifa_netmask;
        inet_ntop(fam, &m->sin_addr, mask, sizeof(mask));
        mp = (const unsigned char *)&m->sin_addr;
        mlen = 4;
      }
      if ((ifa->ifa_flags & IFF_BROADCAST) && ifa->ifa_broadaddr) {
        struct sockaddr_in *b = (struct sockaddr_in *)ifa->ifa_broadaddr;
        inet_ntop(fam, &b->sin_addr, bcast, sizeof(bcast));
      }
    } else {
      struct sockaddr_in6 *sin = (struct sockaddr_in6 *)ifa->ifa_addr;
      inet_ntop(fam, &sin->sin6_addr, addr, sizeof(addr));
      scope = sin->sin6_scope_id;
      if (ifa->ifa_netmask) {
        struct sockaddr_in6 *m = (struct sockaddr_in6 *)ifa->ifa_netmask;
        inet_ntop(fam, &m->sin6_addr, mask, sizeof(mask));
        mp = (const unsigned char *)&m->sin6_addr;
        mlen = 16;
      }
    }
    if (mp) {
      for (size_t i = 0; i < mlen; i++) {
        unsigned char c = mp[i];
        while (c) { prefix += c & 1; c >>= 1; }
      }
    }
    if (used + 512 >= sizeof(buf))
      break;
    used += (size_t)snprintf(
        buf + used, sizeof(buf) - used,
        "%s{\"name\":\"%s\",\"family\":%d,\"address\":\"%s\","
        "\"netmask\":\"%s\",\"prefix_len\":%d,\"broadcast\":%s%s%s,"
        "\"scope_id\":%u}",
        first ? "" : ",", ifa->ifa_name, fam, addr, mask, prefix,
        bcast[0] ? "\"" : "null", bcast, bcast[0] ? "\"" : "", scope);
    first = 0;
  }
  if (used + 2 < sizeof(buf))
    used += (size_t)snprintf(buf + used, sizeof(buf) - used, "]");
  freeifaddrs(list);
  CAMLreturn(caml_copy_string(buf));
}

/* if_nametoindex for IPv6 scope zones; 0 = no such interface. */
#include <net/if.h>
#include <caml/memory.h>
CAMLprim value sa_if_nametoindex(value name) {
  CAMLparam1(name);
  unsigned idx = if_nametoindex(String_val(name));
  CAMLreturn(Val_int((int)idx));
}

/* if_nametoindex for the libc-direct interp mirror
 * (inventory161): same call as sa_if_nametoindex above
 * but with the modelled errno preset installed, so the
 * errno shapes are glibc's own (success leaves errno
 * untouched, failure is ENODEV).  Returns the pair
 * (index, errno_after). */
CAMLprim value sa_if_nametoindex_errno(value name, value preset) {
  CAMLparam2(name, preset);
  CAMLlocal1(res);
  unsigned idx;
  int e;
  errno = Int_val(preset);
  idx = if_nametoindex(String_val(name));
  e = errno;
  res = caml_alloc_tuple(2);
  Store_field(res, 0, Val_int((int)idx));
  Store_field(res, 1, Val_int(e));
  CAMLreturn(res);
}

/* inet_addr for the libc-direct interp mirror
 * (inventory162): the parse runs through glibc with the
 * modelled errno preset installed, so the inet_aton
 * grammar (abbreviated, hex and octal forms, trailing
 * whitespace) and the errno shapes are glibc's own
 * (errno untouched on success and on failure alike).
 * Returns the pair (address bits zero-extended,
 * errno_after); failure is INADDR_NONE 0xffffffff. */
CAMLprim value sa_inet_addr_errno(value name, value preset) {
  CAMLparam2(name, preset);
  CAMLlocal1(res);
  unsigned int addr;
  int e;
  errno = Int_val(preset);
  addr = (unsigned int)inet_addr(String_val(name));
  e = errno;
  res = caml_alloc_tuple(2);
  Store_field(res, 0, caml_copy_int64((int64_t)addr));
  Store_field(res, 1, Val_int(e));
  CAMLreturn(res);
}

/* inet_ntop for the libc-direct interp mirror
 * (inventory163): the format runs through glibc with
 * the modelled errno preset installed, so the IPv4 /
 * IPv6 text shapes (zero compression, v4-mapped form)
 * and the errno shapes are glibc's own (untouched on
 * success, ENOSPC when size is short, EAFNOSUPPORT for
 * an unknown family, dst untouched on every failure).
 * src carries the raw address bytes (4 or 16; empty for
 * an unknown family, which glibc rejects without
 * reading src).  size is the socklen_t value already
 * truncated to 32 bits; it is capped at the local
 * buffer because no result exceeds 46 bytes, so any
 * size past that succeeds exactly as glibc's does.
 * Returns (Some text | None, errno_after). */
CAMLprim value sa_inet_ntop_errno(value af, value src,
                                  value size, value preset) {
  CAMLparam4(af, src, size, preset);
  CAMLlocal2(res, opt);
  char dst[64];
  int64_t sz = Int64_val(size);
  socklen_t eff = sz > 64 ? 64 : (socklen_t)sz;
  const char *r;
  int e;
  errno = Int_val(preset);
  r = inet_ntop(Int_val(af), String_val(src), dst, eff);
  e = errno;
  if (r == NULL) {
    opt = Val_int(0);
  } else {
    opt = caml_alloc(1, 0);
    Store_field(opt, 0, caml_copy_string(r));
  }
  res = caml_alloc_tuple(2);
  Store_field(res, 0, opt);
  Store_field(res, 1, Val_int(e));
  CAMLreturn(res);
}

/* nanosleep for the libc-direct interp mirror
 * (inventory164): the sleep runs through glibc with the
 * modelled errno preset installed, so the validation and
 * errno shapes are glibc's own (measured glibc 2.39:
 * success 0 with errno and rem untouched, tv_nsec out of
 * 0..999999999 or tv_sec negative -1/EINVAL with rem
 * untouched, signal interruption -1/EINTR with rem the
 * remaining time even under SA_RESTART).  The request
 * arrives as its two i64 fields (the 16-byte timespec);
 * want_rem says whether the caller passed a rem pointer
 * at all, and the returned rem fields keep the sentinel
 * unless glibc wrote them.  A NULL/wild request never
 * reaches here: the OCaml arm mirrors glibc's -1/EFAULT
 * for it directly.  Returns (rc, errno_after, rem_sec,
 * rem_nsec). */
#include <time.h>
CAMLprim value sa_nanosleep_errno(value sec, value nsec,
                                  value want_rem, value preset) {
  CAMLparam4(sec, nsec, want_rem, preset);
  CAMLlocal3(res, rsec, rnsec);
  struct timespec req, rem;
  int rc, e;
  req.tv_sec = (time_t)Int64_val(sec);
  req.tv_nsec = (long)Int64_val(nsec);
  rem.tv_sec = -777;
  rem.tv_nsec = -888;
  errno = Int_val(preset);
  rc = nanosleep(&req, Int_val(want_rem) ? &rem : NULL);
  e = errno;
  rsec = caml_copy_int64((int64_t)rem.tv_sec);
  rnsec = caml_copy_int64((int64_t)rem.tv_nsec);
  res = caml_alloc_tuple(4);
  Store_field(res, 0, Val_int(rc));
  Store_field(res, 1, Val_int(e));
  Store_field(res, 2, rsec);
  Store_field(res, 3, rnsec);
  CAMLreturn(res);
}

/* poll for the libc-direct interp mirror (inventory167):
 * Unix.select cannot distinguish POLLHUP/POLLERR from
 * readable data, so the wait runs through glibc poll
 * itself with the modelled errno preset installed and
 * the kernel/glibc keep their own readiness, revents
 * and errno shapes (measured glibc 2.39: ready count
 * with revents cleared-then-set per entry, negative fd
 * entries ignored with revents 0, an unopened fd reports
 * POLLNVAL, POLLERR/POLLHUP/POLLNVAL reported regardless
 * of the events mask, errno untouched on success and on
 * timeout, EINTR -1/4 with revents cleared, nfds past
 * RLIMIT_NOFILE -1/EINVAL with the array untouched).
 * image is the caller's nfds pollfd entries verbatim
 * (8 bytes each: fd i32, events i16, revents i16; empty
 * for nfds 0, handed to poll as NULL); the returned
 * image is the same buffer after the call, so an
 * untouched-on-EINVAL array writes back identically and
 * a cleared-on-EINTR one writes back cleared.  A NULL
 * or wild fds with nfds > 0 never reaches here: the
 * OCaml arm raises its loud trap for it.  Returns
 * (rc, errno_after, image_out). */
CAMLprim value sa_poll_errno(value image, value timeout,
                             value preset) {
  CAMLparam3(image, timeout, preset);
  CAMLlocal2(res, out);
  size_t len = caml_string_length(image);
  nfds_t nfds = (nfds_t)(len / 8);
  struct pollfd *fds = NULL;
  int rc, e;
  if (len > 0) {
    fds = malloc(len);
    if (!fds) {
      res = caml_alloc_tuple(3);
      Store_field(res, 0, Val_int(-1));
      Store_field(res, 1, Val_int(ENOMEM));
      Store_field(res, 2, image);
      CAMLreturn(res);
    }
    memcpy(fds, String_val(image), len);
  }
  errno = Int_val(preset);
  rc = poll(fds, nfds, Int_val(timeout));
  e = errno;
  out = caml_alloc_string(len);
  if (len > 0)
    memcpy((char *)String_val(out), fds, len);
  free(fds);
  res = caml_alloc_tuple(3);
  Store_field(res, 0, Val_int(rc));
  Store_field(res, 1, Val_int(e));
  Store_field(res, 2, out);
  CAMLreturn(res);
}

/* CLOCK_MONOTONIC ns for sa_time_instant_ns. */
#include <time.h>
#include <stdint.h>
CAMLprim value sa_monotonic_ns(value unit) {
  CAMLparam1(unit);
  struct timespec ts;
  clock_gettime(CLOCK_MONOTONIC, &ts);
  int64_t ns = (int64_t)ts.tv_sec * 1000000000LL + ts.tv_nsec;
  CAMLreturn(caml_copy_int64(ns));
}

/* setsockopt for the libc-direct interp mirror (inventory123):
 * OCaml's Unix module only has typed setsockopt variants for a
 * fixed option set, so the generic (level, opt, optval, optlen)
 * form goes through this stub and the kernel keeps its own
 * validation order and errno.  The optval bytes arrive as an
 * OCaml string holding the first min(optlen, 65536) bytes; the
 * buffer handed to the kernel is zero-filled to
 * max(string length, min(optlen, 65536)) so a kernel copy of
 * its option struct never reads past the allocation, while the
 * original optlen is passed through unchanged (measured: the
 * kernel reads only the bytes its option needs, so optlen
 * INT_MAX with a 4-byte value succeeds).  Convention as above:
 * 0 on success, -errno on failure. */
#include <stdlib.h>
CAMLprim value sa_setsockopt_bytes(value fd, value level, value opt,
                                   value bytes, value len)
{
  int optlen = Int_val(len);
  size_t have = caml_string_length(bytes);
  size_t cap = have;
  char *buf;
  int rc;
  if (optlen > 0 && (size_t)optlen > cap)
    cap = (size_t)optlen < 65536 ? (size_t)optlen : 65536;
  if (cap < 1)
    cap = 1;
  buf = calloc(1, cap);
  if (!buf)
    return Val_int(-ENOMEM);
  memcpy(buf, String_val(bytes), have);
  rc = setsockopt(Int_val(fd), Int_val(level), Int_val(opt), buf,
                  (socklen_t)optlen);
  if (rc < 0) {
    int e = errno;
    free(buf);
    return Val_int(-e);
  }
  free(buf);
  return Val_int(0);
}

/* NULL optval form: the kernel's own order decides between
 * EFAULT, EINVAL (short/negative optlen) and ENOPROTOOPT
 * (unknown level), measured on glibc 2.39. */
CAMLprim value sa_setsockopt_null(value fd, value level, value opt,
                                  value len)
{
  int rc = setsockopt(Int_val(fd), Int_val(level), Int_val(opt),
                      NULL, (socklen_t)Int_val(len));
  if (rc < 0)
    return Val_int(-errno);
  return Val_int(0);
}

/* getsockopt for the libc-direct interp mirror (inventory159):
 * the generic (level, opt, optval, optlen) form goes through
 * this stub and the kernel keeps its own validation order and
 * errno (Unix has only typed variants for a fixed option set).
 * The optval buffer is zero-filled to min(cap, 65536) and the
 * optlen handed to the kernel is min(cap, 65536) for a
 * non-negative cap, so an option value past 64KiB would come
 * back truncated with len_out 65536 (registered; no stock
 * option is that large, measured shapes are 4/8/16 bytes); a
 * negative cap passes through unchanged so the kernel's own
 * EINVAL for a sign-bit length stands (measured).  Returns
 * (rc, bytes, len_out): 0, the len_out option bytes and
 * len_out on success, -errno, "" and 0 on failure (the kernel
 * leaves optval and *optlen untouched on failure, measured). */
CAMLprim value sa_getsockopt_bytes(value fd, value level, value opt,
                                   value capv)
{
  CAMLparam4(fd, level, opt, capv);
  CAMLlocal2(res, str);
  int cap = Int_val(capv);
  socklen_t len = cap < 0 ? (socklen_t)cap
                          : (socklen_t)(cap < 65536 ? cap : 65536);
  size_t bufsz = cap <= 0 ? 1 : (size_t)len;
  char *buf = calloc(1, bufsz);
  int rc;
  if (!buf) {
    res = caml_alloc_tuple(3);
    Store_field(res, 0, Val_int(-ENOMEM));
    Store_field(res, 1, caml_copy_string(""));
    Store_field(res, 2, Val_int(0));
    CAMLreturn(res);
  }
  rc = getsockopt(Int_val(fd), Int_val(level), Int_val(opt), buf,
                  &len);
  if (rc < 0) {
    int e = errno;
    free(buf);
    res = caml_alloc_tuple(3);
    Store_field(res, 0, Val_int(-e));
    Store_field(res, 1, caml_copy_string(""));
    Store_field(res, 2, Val_int(0));
    CAMLreturn(res);
  }
  str = caml_alloc_string(len);
  memcpy((char *)String_val(str), buf, len);
  free(buf);
  res = caml_alloc_tuple(3);
  Store_field(res, 0, Val_int(0));
  Store_field(res, 1, str);
  Store_field(res, 2, Val_int((int)len));
  CAMLreturn(res);
}

/* NULL optval form: the kernel's own order decides between
 * EOPNOTSUPP (unknown level), EINVAL (sign-bit optlen),
 * ENOPROTOOPT (unknown SOL_SOCKET opt) and EFAULT (NULL
 * optval with a positive cap); a zero cap succeeds,
 * measured on glibc 2.39.  Convention: 0 or -errno. */
CAMLprim value sa_getsockopt_null(value fd, value level, value opt,
                                  value capv)
{
  socklen_t len = (socklen_t)Int_val(capv);
  int rc = getsockopt(Int_val(fd), Int_val(level), Int_val(opt),
                      NULL, &len);
  if (rc < 0)
    return Val_int(-errno);
  return Val_int(0);
}

/* NULL optlen form: the kernel validates the level before
 * dereferencing optlen (unknown level EOPNOTSUPP ahead of
 * the EFAULT, measured), so the NULL goes to the kernel
 * itself; the optval is a dummy buffer or NULL as the
 * caller spelled it.  Convention: 0 or -errno. */
CAMLprim value sa_getsockopt_nulllen(value fd, value level, value opt,
                                     value val_is_null)
{
  char dummy[4] = {0, 0, 0, 0};
  int rc = getsockopt(Int_val(fd), Int_val(level), Int_val(opt),
                      Int_val(val_is_null) ? NULL : dummy, NULL);
  if (rc < 0)
    return Val_int(-errno);
  return Val_int(0);
}

/* tcsetattr for the libc-direct interp mirror (inventory126):
 * the termios bytes arrive as an OCaml string holding the
 * 60-byte Linux/glibc x86-64 struct termios image (c_iflag/
 * c_oflag/c_cflag/c_lflag at 0/4/8/12, c_line at 16, c_cc[32]
 * at 17, c_ispeed/c_ospeed at 52/56, measured); they are
 * copied into a zero-filled host struct termios, truncated or
 * zero-padded to the host sizeof, and handed to tcsetattr so
 * the kernel keeps its own validation and errno.  The action
 * was already range-checked in OCaml (glibc validates it
 * before dereferencing the termios pointer, measured), and a
 * NULL/wild termios pointer never reaches here (glibc
 * segfaults on it; the interpreter raises loudly instead).
 * Convention as above: 0 on success, -errno on failure. */
CAMLprim value sa_tcsetattr_bytes(value fd, value action, value bytes)
{
  struct termios t;
  size_t have = caml_string_length(bytes);
  int rc;
  memset(&t, 0, sizeof t);
  if (have > sizeof t)
    have = sizeof t;
  memcpy(&t, String_val(bytes), have);
  rc = tcsetattr(Int_val(fd), Int_val(action), &t);
  if (rc < 0)
    return Val_int(-errno);
  return Val_int(0);
}

/* tcgetattr for the libc-direct interp mirror (inventory132):
 * the host struct termios image is read into a zero-filled
 * host struct and returned as a 60-byte OCaml string
 * (truncated or zero-padded to 60, the Linux/glibc x86-64
 * sizeof, measured), so the kernel keeps its own validation
 * and errno; Unix.tcgetattr's terminal_io record would drop
 * fields the image carries.  glibc validates the fd before
 * dereferencing the termios pointer (measured: NULL with a
 * bad fd is -1/EBADF, NULL with /dev/null -1/ENOTTY, NULL
 * with a tty segfaults), so the call runs here first and a
 * NULL/wild pointer is judged in OCaml only on success,
 * where it raises loudly.  glibc writes bytes 0..48 and
 * 52..59 and leaves the padding at 49..51 untouched
 * (measured); OCaml mirrors that split on the write-back.
 * Returns (rc, image): 0 and the image on success, -errno
 * and "" on failure. */
CAMLprim value sa_tcgetattr_bytes(value fd)
{
  CAMLparam1(fd);
  CAMLlocal2(res, str);
  struct termios t;
  size_t have = sizeof t;
  int rc;
  memset(&t, 0, sizeof t);
  rc = tcgetattr(Int_val(fd), &t);
  if (rc < 0) {
    res = caml_alloc_tuple(2);
    Store_field(res, 0, Val_int(-errno));
    Store_field(res, 1, caml_copy_string(""));
    CAMLreturn(res);
  }
  if (have > 60)
    have = 60;
  str = caml_alloc_string(60);
  memset((char *)String_val(str), 0, 60);
  memcpy((char *)String_val(str), &t, have);
  res = caml_alloc_tuple(2);
  Store_field(res, 0, Val_int(0));
  Store_field(res, 1, str);
  CAMLreturn(res);
}

/* realpath for the libc-direct interp mirror (inventory128):
 * OCaml's Unix module has no realpath binding, so the
 * canonicalisation goes through this stub and glibc keeps its
 * own resolution, check order and errno.  The caller's errno
 * preset arrives as an argument and is installed before the
 * call, because glibc leaks its internal readlink EINVAL into
 * errno on most successful shapes (measured: plain paths
 * return with errno 22, only component-free shapes like "/"
 * and "." keep the preset).  The resolved buffer is a host
 * PATH_MAX stack buffer prefilled with a NUL first byte, so a
 * failure that writes nothing (loop, empty, through-file,
 * measured) is told apart from one that writes the partial
 * canonical prefix NUL-terminated (missing/dangling,
 * measured).  Returns (ok, errno_after, buf_contents): on
 * success the full canonical path, on failure the partial
 * prefix or "" when glibc wrote nothing.  A NULL path never
 * reaches here (glibc returns NULL/EINVAL, mirrored in
 * OCaml); a wild resolved pointer never reaches here either
 * (glibc writes through it; the interpreter traps loudly). */
#include <limits.h>
#include <string.h>
CAMLprim value sa_realpath(value path, value preset)
{
  CAMLparam2(path, preset);
  CAMLlocal2(res, str);
  char buf[PATH_MAX];
  char *r;
  int e;
  buf[0] = '\0';
  errno = Int_val(preset);
  r = realpath(String_val(path), buf);
  e = errno;
  str = caml_copy_string(buf);
  res = caml_alloc_tuple(3);
  Store_field(res, 0, Val_int(r != NULL));
  Store_field(res, 1, Val_int(e));
  Store_field(res, 2, str);
  CAMLreturn(res);
}

/* utimes for the libc-direct interp mirror (inventory134):
 * Unix.utimes takes float seconds, which cannot carry the
 * microsecond field exactly at large tv_sec, and it has no
 * EINVAL shape for an out-of-range tv_usec; so the raw
 * 32-byte struct timeval[2] image (tv_sec/tv_usec i64 pairs
 * on Linux/glibc x86-64) goes through this stub and glibc
 * keeps its own validation order and errno (measured: the
 * path is judged before tv_usec -- a missing path with a
 * bad tv_usec is ENOENT, not EINVAL).  An empty image is
 * the NULL times pointer (set both to now).  A NULL path
 * never reaches here (glibc returns -1/EFAULT; the
 * interpreter's file_cstr traps loudly first, the
 * link/stat/access shape).  Returns 0 or -errno. */
#include <sys/time.h>
CAMLprim value sa_utimes(value path, value image)
{
  struct timeval tv[2];
  const struct timeval *tvp = NULL;
  int rc;
  if (caml_string_length(image) >= sizeof tv) {
    memcpy(tv, String_val(image), sizeof tv);
    tvp = tv;
  }
  rc = utimes(String_val(path), tvp);
  if (rc < 0)
    return Val_int(-errno);
  return Val_int(0);
}

/* gethostbyname for the libc-direct interp mirror
 * (inventory139): Unix.gethostbyname wraps the same NSS
 * lookup but raises Not_found and cannot report what the
 * call did to errno -- measured glibc 2.39 shapes: a
 * numeric (inet_aton) name, valid or invalid, leaves errno
 * untouched; a name resolved or refused through NSS
 * leaves errno 0.  So the lookup itself runs here with
 * the caller's errno preset installed, and the hostent
 * contents are copied out before the next call can
 * overwrite glibc's static storage.  Returns (found,
 * errno_after, h_name, aliases, h_addrtype, h_length,
 * addrs): aliases joined with NUL bytes ("" when none),
 * addrs the raw h_length-byte addresses concatenated.
 * h_errno is not modelled (no SA surface reaches it).
 * A NULL name never reaches here (glibc segfaults,
 * measured; the interpreter's file_cstr traps loudly). */
#include <netdb.h>
#include <stdlib.h>
CAMLprim value sa_gethostbyname(value name, value preset)
{
  CAMLparam2(name, preset);
  CAMLlocal4(res, s_name, s_aliases, s_addrs);
  struct hostent *he;
  int e, i, nalias = 0, naddr = 0;
  size_t alias_len = 0, addr_len = 0;
  char *dst;
  errno = Int_val(preset);
  he = gethostbyname(String_val(name));
  e = errno;
  if (he == NULL) {
    res = caml_alloc_tuple(7);
    Store_field(res, 0, Val_int(0));
    Store_field(res, 1, Val_int(e));
    Store_field(res, 2, caml_copy_string(""));
    Store_field(res, 3, caml_copy_string(""));
    Store_field(res, 4, Val_int(0));
    Store_field(res, 5, Val_int(0));
    Store_field(res, 6, caml_copy_string(""));
    CAMLreturn(res);
  }
  while (he->h_aliases[nalias] != NULL) {
    alias_len += strlen(he->h_aliases[nalias]) + 1;
    nalias++;
  }
  while (he->h_addr_list[naddr] != NULL)
    naddr++;
  addr_len = (size_t)naddr * (size_t)he->h_length;
  s_name = caml_copy_string(he->h_name);
  s_aliases = caml_alloc_string(alias_len > 0 ? alias_len - 1 : 0);
  dst = (char *)String_val(s_aliases);
  for (i = 0; i < nalias; i++) {
    size_t len = strlen(he->h_aliases[i]);
    memcpy(dst, he->h_aliases[i], len);
    dst += len;
    if (i + 1 < nalias)
      *dst++ = '\0';
  }
  s_addrs = caml_alloc_string(addr_len);
  dst = (char *)String_val(s_addrs);
  for (i = 0; i < naddr; i++) {
    memcpy(dst, he->h_addr_list[i], (size_t)he->h_length);
    dst += he->h_length;
  }
  res = caml_alloc_tuple(7);
  Store_field(res, 0, Val_int(1));
  Store_field(res, 1, Val_int(e));
  Store_field(res, 2, s_name);
  Store_field(res, 3, s_aliases);
  Store_field(res, 4, Val_int(he->h_addrtype));
  Store_field(res, 5, Val_int(he->h_length));
  Store_field(res, 6, s_addrs);
  CAMLreturn(res);
}

/* gethostbyaddr for the libc-direct interp mirror
 * (inventory155): same shape as sa_gethostbyname above --
 * the lookup runs here with the caller's errno preset
 * installed and the hostent contents copied out before
 * the next call overwrites glibc's static storage (a
 * buffer distinct from gethostbyname's, measured).
 * Measured glibc 2.39 validation, judged before the
 * address is dereferenced (a NULL address with an
 * invalid combination returns NULL safely): valid is
 * (type 0, len 4), (type AF_INET, len >= 4) or
 * (type AF_INET6, len >= 16); anything else returns
 * NULL with errno EAFNOSUPPORT (97) and h_errno -1.
 * A NULL or negative-len address with a valid
 * combination segfaults in glibc (measured) and never
 * reaches here -- the interpreter traps loudly; a NULL
 * address with an invalid combination is passed through
 * as NULL so glibc's own validation shape surfaces.
 * Returns the same 7-tuple as sa_gethostbyname.
 * h_errno is not modelled (no SA surface reaches it). */
#include <sys/socket.h>
CAMLprim value sa_gethostbyaddr(value addr, value len, value type,
                                value nulladdr, value preset)
{
  CAMLparam5(addr, len, type, nulladdr, preset);
  CAMLlocal4(res, s_name, s_aliases, s_addrs);
  struct hostent *he;
  int e, i, nalias = 0, naddr = 0;
  size_t alias_len = 0, addr_len = 0;
  char *dst;
  errno = Int_val(preset);
  he = gethostbyaddr(
      Int_val(nulladdr) ? NULL : (const void *)String_val(addr),
      (socklen_t)Int_val(len), Int_val(type));
  e = errno;
  if (he == NULL) {
    res = caml_alloc_tuple(7);
    Store_field(res, 0, Val_int(0));
    Store_field(res, 1, Val_int(e));
    Store_field(res, 2, caml_copy_string(""));
    Store_field(res, 3, caml_copy_string(""));
    Store_field(res, 4, Val_int(0));
    Store_field(res, 5, Val_int(0));
    Store_field(res, 6, caml_copy_string(""));
    CAMLreturn(res);
  }
  while (he->h_aliases[nalias] != NULL) {
    alias_len += strlen(he->h_aliases[nalias]) + 1;
    nalias++;
  }
  while (he->h_addr_list[naddr] != NULL)
    naddr++;
  addr_len = (size_t)naddr * (size_t)he->h_length;
  s_name = caml_copy_string(he->h_name);
  s_aliases = caml_alloc_string(alias_len > 0 ? alias_len - 1 : 0);
  dst = (char *)String_val(s_aliases);
  for (i = 0; i < nalias; i++) {
    size_t alen = strlen(he->h_aliases[i]);
    memcpy(dst, he->h_aliases[i], alen);
    dst += alen;
    if (i + 1 < nalias)
      *dst++ = '\0';
  }
  s_addrs = caml_alloc_string(addr_len);
  dst = (char *)String_val(s_addrs);
  for (i = 0; i < naddr; i++) {
    memcpy(dst, he->h_addr_list[i], (size_t)he->h_length);
    dst += he->h_length;
  }
  res = caml_alloc_tuple(7);
  Store_field(res, 0, Val_int(1));
  Store_field(res, 1, Val_int(e));
  Store_field(res, 2, s_name);
  Store_field(res, 3, s_aliases);
  Store_field(res, 4, Val_int(he->h_addrtype));
  Store_field(res, 5, Val_int(he->h_length));
  Store_field(res, 6, s_addrs);
  CAMLreturn(res);
}

/* getifaddrs for the libc-direct interp mirror
 * (inventory156): the list is snapshotted here with the
 * caller's errno preset installed (measured glibc 2.39:
 * success returns 0 and leaves errno untouched; a NULL
 * ifap segfaults and never reaches here -- the
 * interpreter traps loudly) and freed with the true
 * freeifaddrs before returning, so no host list leaks
 * into the interpreter, which rebuilds the chain in its
 * own blocks and registers it for its freeifaddrs arm
 * (the inventory153 interface boundary).  struct ifaddrs
 * is 56 bytes (ifa_next 0, ifa_name 8, ifa_flags 16,
 * ifa_addr 24, ifa_netmask 32, ifa_broadaddr 40,
 * ifa_data 48, measured).  Returns (rc, errno_after,
 * encoded): encoded is a u32 entry count, then per entry
 * u32 name_len + name bytes, u32 flags, and four
 * i32-length-prefixed byte strings (addr, netmask,
 * broadaddr, data; length -1 for a NULL pointer).
 * Sockaddr bytes are copied at the family size
 * (AF_INET 16, AF_INET6 28, AF_PACKET 20, anything else
 * the 16-byte struct sockaddr base, registered);
 * ifa_data is copied at 96 bytes, the measured
 * struct rtnl_link_stats size glibc fills for
 * AF_PACKET entries (NULL for the other families here). */
static int sa_ifa_append(char **buf, size_t *len, size_t *cap,
                         const void *src, size_t n)
{
  if (*len + n > *cap) {
    size_t ncap = *cap ? *cap : 1024;
    char *nbuf;
    while (*len + n > ncap)
      ncap *= 2;
    nbuf = realloc(*buf, ncap);
    if (!nbuf)
      return -1;
    *buf = nbuf;
    *cap = ncap;
  }
  memcpy(*buf + *len, src, n);
  *len += n;
  return 0;
}

static int sa_ifa_u32(char **buf, size_t *len, size_t *cap,
                      unsigned int v)
{
  unsigned char b[4];
  b[0] = (unsigned char)(v & 0xff);
  b[1] = (unsigned char)((v >> 8) & 0xff);
  b[2] = (unsigned char)((v >> 16) & 0xff);
  b[3] = (unsigned char)((v >> 24) & 0xff);
  return sa_ifa_append(buf, len, cap, b, 4);
}

static int sa_ifa_bytes(char **buf, size_t *len, size_t *cap,
                        const void *src, int n)
{
  if (sa_ifa_u32(buf, len, cap, (unsigned int)n) < 0)
    return -1;
  if (n > 0)
    return sa_ifa_append(buf, len, cap, src, (size_t)n);
  return 0;
}

static int sa_ifa_sockaddr_len(const struct sockaddr *sa)
{
  if (!sa)
    return -1;
  switch (sa->sa_family) {
  case AF_INET: return 16;
  case AF_INET6: return 28;
  case AF_PACKET: return 20;
  default: return 16;
  }
}

CAMLprim value sa_getifaddrs(value preset)
{
  CAMLparam1(preset);
  CAMLlocal2(res, s_enc);
  struct ifaddrs *list = NULL, *ifa;
  char *buf = NULL;
  size_t len = 0, cap = 0;
  unsigned int count = 0;
  int rc, e, bad = 0;
  errno = Int_val(preset);
  rc = getifaddrs(&list);
  e = errno;
  if (rc != 0) {
    res = caml_alloc_tuple(3);
    Store_field(res, 0, Val_int(rc));
    Store_field(res, 1, Val_int(e));
    Store_field(res, 2, caml_copy_string(""));
    CAMLreturn(res);
  }
  for (ifa = list; ifa; ifa = ifa->ifa_next)
    count++;
  bad |= sa_ifa_u32(&buf, &len, &cap, count) < 0;
  for (ifa = list; ifa && !bad; ifa = ifa->ifa_next) {
    size_t nlen = strlen(ifa->ifa_name);
    bad |= sa_ifa_u32(&buf, &len, &cap, (unsigned int)nlen) < 0;
    bad |= sa_ifa_append(&buf, &len, &cap, ifa->ifa_name, nlen) < 0;
    bad |= sa_ifa_u32(&buf, &len, &cap, ifa->ifa_flags) < 0;
    bad |= sa_ifa_bytes(&buf, &len, &cap, ifa->ifa_addr,
                        sa_ifa_sockaddr_len(ifa->ifa_addr)) < 0;
    bad |= sa_ifa_bytes(&buf, &len, &cap, ifa->ifa_netmask,
                        sa_ifa_sockaddr_len(ifa->ifa_netmask)) < 0;
    bad |= sa_ifa_bytes(&buf, &len, &cap, ifa->ifa_broadaddr,
                        sa_ifa_sockaddr_len(ifa->ifa_broadaddr)) < 0;
    bad |= sa_ifa_bytes(&buf, &len, &cap, ifa->ifa_data,
                        ifa->ifa_data ? 96 : -1) < 0;
  }
  freeifaddrs(list);
  if (bad) {
    free(buf);
    res = caml_alloc_tuple(3);
    Store_field(res, 0, Val_int(-1));
    Store_field(res, 1, Val_int(ENOMEM));
    Store_field(res, 2, caml_copy_string(""));
    CAMLreturn(res);
  }
  s_enc = caml_alloc_string(len);
  memcpy((char *)String_val(s_enc), buf, len);
  free(buf);
  res = caml_alloc_tuple(3);
  Store_field(res, 0, Val_int(0));
  Store_field(res, 1, Val_int(e));
  Store_field(res, 2, s_enc);
  CAMLreturn(res);
}

/* recv for the libc-direct interp mirror (inventory141):
 * Unix.recv accepts only MSG_OOB/MSG_PEEK/MSG_DONTROUTE, so
 * MSG_DONTWAIT/MSG_WAITALL/MSG_TRUNC and the exact flag
 * validation order (measured glibc 2.39: unknown flag bits
 * and MSG_MORE/MSG_NOSIGNAL/MSG_CONFIRM are ignored,
 * MSG_OOB fails EINVAL on stream and EOPNOTSUPP on dgram,
 * the fd is judged before the flags) cannot be mirrored
 * through it.  The call itself runs here into a host
 * buffer of the length the interpreter capped at the
 * destination block remainder (the read shape), with the
 * caller's errno preset installed; a NULL SA buffer is
 * passed through as NULL so the kernel's own EFAULT (data
 * pending) / EAGAIN (empty, MSG_DONTWAIT) / 0 (len 0)
 * shapes surface exactly, data preserved on EFAULT
 * (measured).  Returns (n, errno_after, data): n is the
 * raw recv return (a dgram MSG_TRUNC length past the
 * buffer included), data the min(n, len) bytes copied.
 * A wild SA buffer never reaches here (the interpreter
 * traps loudly, the read shape). */
CAMLprim value sa_recv(value fd, value len, value flags,
                       value nullbuf, value preset)
{
  CAMLparam5(fd, len, flags, nullbuf, preset);
  CAMLlocal2(res, data);
  size_t want = (size_t)Int64_val(len);
  char *buf = NULL;
  ssize_t r;
  int e;
  size_t copied = 0;
  if (!Int_val(nullbuf)) {
    buf = malloc(want > 0 ? want : 1);
    if (buf == NULL) {
      res = caml_alloc_tuple(3);
      Store_field(res, 0, caml_copy_int64(-1));
      Store_field(res, 1, Val_int(ENOMEM));
      Store_field(res, 2, caml_copy_string(""));
      CAMLreturn(res);
    }
  }
  errno = Int_val(preset);
  r = recv(Int_val(fd), buf, want, Int_val(flags));
  e = errno;
  if (r > 0 && buf != NULL)
    copied = (size_t)r < want ? (size_t)r : want;
  data = caml_alloc_string(copied);
  if (copied > 0)
    memcpy((char *)String_val(data), buf, copied);
  free(buf);
  res = caml_alloc_tuple(3);
  Store_field(res, 0, caml_copy_int64((int64_t)r));
  Store_field(res, 1, Val_int(e));
  Store_field(res, 2, data);
  CAMLreturn(res);
}

/* send for the libc-direct interp mirror (inventory170):
 * Unix.send accepts only MSG_OOB/MSG_DONTROUTE, so
 * MSG_NOSIGNAL/MSG_DONTWAIT/MSG_MORE and the exact flag
 * shapes (measured glibc 2.39: unknown flag bits and
 * MSG_PEEK/MSG_WAITALL/MSG_TRUNC/MSG_CONFIRM/MSG_EOR are
 * ignored on stream; MSG_OOB sends the last byte urgent
 * on stream and fails EOPNOTSUPP on dgram and at len 0
 * on a unix stream; the fd is judged before the flags)
 * cannot be mirrored through it.  The call itself runs
 * here over a host copy of the source bytes the
 * interpreter capped at the source block remainder (the
 * write shape), with the caller's errno preset
 * installed; a NULL SA buffer is passed through as NULL
 * with the uncapped length so the kernel's own EFAULT
 * (len > 0) / 0 (len 0) / EOPNOTSUPP (len 0 MSG_OOB on
 * unix stream) shapes surface exactly (measured).
 * Returns (n, errno_after): n is the raw send return.
 * SIGPIPE keeps the host disposition: the interpreter
 * process ignores it by default (the write shape), so a
 * broken peer surfaces -1/EPIPE here where a C program
 * with the default disposition dies (measured exit
 * 141), registered.  A wild SA buffer never reaches
 * here (the interpreter traps loudly, the write
 * shape). */
CAMLprim value sa_send(value fd, value data, value len,
                       value flags, value nullbuf,
                       value preset)
{
  CAMLparam5(fd, data, len, flags, nullbuf);
  CAMLxparam1(preset);
  CAMLlocal1(res);
  size_t want = (size_t)Int64_val(len);
  const char *buf = NULL;
  ssize_t r;
  int e;
  if (!Int_val(nullbuf))
    buf = String_val(data);
  errno = Int_val(preset);
  r = send(Int_val(fd), buf, want, Int_val(flags));
  e = errno;
  res = caml_alloc_tuple(2);
  Store_field(res, 0, caml_copy_int64((int64_t)r));
  Store_field(res, 1, Val_int(e));
  CAMLreturn(res);
}

CAMLprim value sa_send_bytecode(value *argv, int argn)
{
  (void)argn;
  return sa_send(argv[0], argv[1], argv[2], argv[3], argv[4],
                 argv[5]);
}

/* sendto for the libc-direct interp mirror (inventory171):
 * the send shape plus a destination.  The call runs here
 * over host copies of the source bytes (capped at the
 * source block remainder, the write shape) and of the
 * destination sockaddr image, with the caller's errno
 * preset installed, so the kernel keeps its own
 * validation order and errno (measured glibc 2.39: bad
 * fd EBADF before buffer and destination, /dev/null and
 * pipe ENOTSOCK; a NULL buffer at len > 0 EFAULT before
 * the destination is judged; addrlen 0/2/8, negative or
 * above 128 EINVAL on a dgram, a family mismatch EINVAL
 * on unix and EAFNOSUPPORT on inet for an unknown
 * family; a connected stream ignores a NULL destination
 * at any addrlen and a non-NULL one at addrlen 0 but
 * fails EISCONN at addrlen >= 1, EINVAL above 128; an
 * unconnected inet stream fails EPIPE with or without a
 * destination, an unconnected unix stream EOPNOTSUPP
 * with one; a NULL destination on an unconnected dgram
 * is EDESTADDRREQ on inet and ENOTCONN on unix).
 * destmode: 0 the dest string holds the addrlen-byte
 * sockaddr image (1..128 bytes, zero-grown by the
 * interpreter past the block end, the bind shape); 1 a
 * NULL destination passed through with the addrlen
 * verbatim; 2 a dummy non-NULL host pointer with the
 * addrlen verbatim (addrlen 0, negative or above 128,
 * where the kernel judges the length without reading
 * the destination, measured -- a wild SA destination
 * at those lengths never reaches here).  A NULL SA
 * buffer is passed through as NULL with the uncapped
 * length, as in sa_send.  Returns (n, errno_after).
 * SIGPIPE keeps the host disposition, as in sa_send,
 * registered.  Note the sandbox shape measured on this
 * host: an unconnected inet dgram sendto to a loopback
 * destination fails EPERM here (the dtls comment's
 * sandbox), while a connected one sends; the stub
 * surfaces whatever the kernel does. */
CAMLprim value sa_sendto(value fd, value data, value len,
                         value flags, value nullbuf,
                         value dest, value addrlen,
                         value destmode, value preset)
{
  CAMLparam5(fd, data, len, flags, nullbuf);
  CAMLxparam4(dest, addrlen, destmode, preset);
  CAMLlocal1(res);
  static const char dummy = 0;
  size_t want = (size_t)Int64_val(len);
  const char *buf = NULL;
  const struct sockaddr *daddr = NULL;
  ssize_t r;
  int e;
  if (!Int_val(nullbuf))
    buf = String_val(data);
  if (Int_val(destmode) == 0)
    daddr = (const struct sockaddr *)String_val(dest);
  else if (Int_val(destmode) == 2)
    daddr = (const struct sockaddr *)&dummy;
  errno = Int_val(preset);
  r = sendto(Int_val(fd), buf, want, Int_val(flags), daddr,
             (socklen_t)Int_val(addrlen));
  e = errno;
  res = caml_alloc_tuple(2);
  Store_field(res, 0, caml_copy_int64((int64_t)r));
  Store_field(res, 1, Val_int(e));
  CAMLreturn(res);
}

CAMLprim value sa_sendto_bytecode(value *argv, int argn)
{
  (void)argn;
  return sa_sendto(argv[0], argv[1], argv[2], argv[3],
                   argv[4], argv[5], argv[6], argv[7],
                   argv[8]);
}

/* setgroups for the libc-direct interp mirror
 * (inventory173): OCaml's Unix.setgroups takes an int
 * array and cannot express the NULL-list or
 * out-of-range-size shapes, so the call runs here over a
 * host copy of the gid list image with the caller's
 * errno preset installed and the kernel keeps its own
 * validation order and errno (measured glibc 2.39: an
 * unprivileged caller fails EPERM before any argument
 * is judged; privileged, a size truncating to a
 * negative int or above NGROUPS_MAX 65536 fails EINVAL
 * before the list is read, a NULL or wild list at a
 * valid positive size fails EFAULT, a list holding the
 * invalid gid 4294967295 or an unmapped gid fails
 * EINVAL; size 0 clears the supplementary groups and
 * never reads the list; success sorts the groups,
 * duplicates kept).  The size arrives verbatim as the
 * SA i64 so the glibc wrapper's own truncation to int
 * is exact (2^32+1 sets one group, measured).
 * listmode: 0 the list string holds the size*4-byte
 * gid image (zero-grown by the interpreter past the
 * block end, the bind shape); 1 a NULL list passed
 * through with the size verbatim (NULL at a valid size
 * is the kernel's EFAULT shape; at size 0 or an
 * invalid size the kernel judges privilege and size
 * without reading the list, measured, so a wild SA
 * list at those sizes never reaches here).  Returns
 * (rc, errno_after).  The group change is real, as in
 * the C end; the pin only ever succeeds inside a fork
 * child. */
#include <grp.h>
#include <unistd.h>
CAMLprim value sa_setgroups(value size, value list,
                            value listmode, value preset)
{
  CAMLparam4(size, list, listmode, preset);
  CAMLlocal1(res);
  const gid_t *groups = NULL;
  int r;
  int e;
  if (!Int_val(listmode))
    groups = (const gid_t *)String_val(list);
  errno = Int_val(preset);
  r = setgroups((size_t)Int64_val(size), groups);
  e = errno;
  res = caml_alloc_tuple(2);
  Store_field(res, 0, caml_copy_int64((int64_t)r));
  Store_field(res, 1, Val_int(e));
  CAMLreturn(res);
}

/* fcntl for the libc-direct mirror (inventory142): OCaml's
 * Unix module has no fcntl binding, so the variadic call runs
 * here with the caller's errno preset installed and the
 * kernel keeps its own validation order and errno (measured
 * glibc 2.39: bad fd EBADF judged before an unknown cmd's
 * EINVAL; F_SETFD keeps only FD_CLOEXEC; F_SETFL cannot
 * change the access mode; F_DUPFD/F_DUPFD_CLOEXEC return
 * the lowest free fd at or above the argument, EINVAL
 * below 0 or at/above the fd limit; lock conflicts report
 * EAGAIN and F_GETLK fills the holder's pid).  The third
 * argument arrives by shape, decided by the interpreter
 * from the cmd: mode 0 an integer (passed as long, the
 * kernel truncates where the cmd reads an int), mode 1 a
 * 32-byte struct flock image, mode 2 a NULL pointer (the
 * kernel's EFAULT shape), mode 3 an 8-byte struct
 * f_owner_ex image, mode 4 an 8-byte rw-hint image.
 * Pointer images are copied in and back out.  Returns
 * (rc, errno_after, image_out): rc the raw fcntl return,
 * image_out the pointer image after the call ("" for the
 * integer and NULL shapes).  A wild SA pointer never
 * reaches here (the interpreter traps loudly). */
#include <fcntl.h>
CAMLprim value sa_fcntl(value fd, value cmd, value arg,
                        value image, value mode, value preset)
{
  CAMLparam5(fd, cmd, arg, image, mode);
  CAMLxparam1(preset);
  CAMLlocal2(res, out);
  char buf[32];
  size_t n = 0;
  int rc, e;
  switch (Int_val(mode)) {
  case 1: n = 32; break;
  case 3: case 4: n = 8; break;
  default: n = 0; break;
  }
  if (n > 0) {
    size_t have = caml_string_length(image);
    memset(buf, 0, sizeof buf);
    memcpy(buf, String_val(image), have < n ? have : n);
  }
  errno = Int_val(preset);
  switch (Int_val(mode)) {
  case 1: case 3: case 4:
    rc = fcntl(Int_val(fd), Int_val(cmd), (void *)buf);
    break;
  case 2:
    rc = fcntl(Int_val(fd), Int_val(cmd), (void *)NULL);
    break;
  default:
    rc = fcntl(Int_val(fd), Int_val(cmd), (long)Int64_val(arg));
    break;
  }
  e = errno;
  out = caml_alloc_string(n);
  if (n > 0)
    memcpy((char *)String_val(out), buf, n);
  res = caml_alloc_tuple(3);
  Store_field(res, 0, Val_int(rc));
  Store_field(res, 1, Val_int(e));
  Store_field(res, 2, out);
  CAMLreturn(res);
}

/* Bytecode entry point for sa_fcntl (more than five
 * arguments). */
CAMLprim value sa_fcntl_bytecode(value *argv, int argn)
{
  (void)argn;
  return sa_fcntl(argv[0], argv[1], argv[2], argv[3], argv[4],
                  argv[5]);
}

/* ioctl for the libc-direct mirror (inventory143): OCaml's
 * Unix module has no ioctl binding, so the variadic call runs
 * here with the caller's errno preset installed and the
 * kernel keeps its own validation order and errno (measured
 * glibc 2.39: bad fd EBADF judged before an unknown
 * request's ENOTTY; FIONREAD/FIONBIO take an int pointer,
 * TIOCGWINSZ/TIOCSWINSZ an 8-byte struct winsize,
 * TCGETS/TCSETS a 60-byte struct termios, FIOCLEX/FIONCLEX
 * no argument; a NULL pointer argument is EFAULT; request
 * high bits past 32 are ignored by the kernel).  The third
 * argument arrives by shape, decided by the interpreter
 * from the request: mode 0 an integer (passed as long),
 * mode 1 a pointer image whose width is the image length
 * (at most 60 bytes), mode 2 a NULL pointer (the kernel's
 * EFAULT shape).  Pointer images are copied in and back
 * out.  Returns (rc, errno_after, image_out): rc the raw
 * ioctl return, image_out the pointer image after the call
 * ("" for the integer and NULL shapes).  A wild SA pointer
 * never reaches here (the interpreter traps loudly). */
CAMLprim value sa_ioctl(value fd, value request, value arg,
                        value image, value mode, value preset)
{
  CAMLparam5(fd, request, arg, image, mode);
  CAMLxparam1(preset);
  CAMLlocal2(res, out);
  char buf[60];
  size_t n = 0;
  int rc, e;
  if (Int_val(mode) == 1) {
    size_t have = caml_string_length(image);
    n = have < sizeof buf ? have : sizeof buf;
    memset(buf, 0, sizeof buf);
    memcpy(buf, String_val(image), n);
  }
  errno = Int_val(preset);
  switch (Int_val(mode)) {
  case 1:
    rc = ioctl(Int_val(fd),
               (unsigned long)Int64_val(request), (void *)buf);
    break;
  case 2:
    rc = ioctl(Int_val(fd),
               (unsigned long)Int64_val(request), (void *)NULL);
    break;
  default:
    rc = ioctl(Int_val(fd),
               (unsigned long)Int64_val(request),
               (long)Int64_val(arg));
    break;
  }
  e = errno;
  out = caml_alloc_string(n);
  if (n > 0)
    memcpy((char *)String_val(out), buf, n);
  res = caml_alloc_tuple(3);
  Store_field(res, 0, Val_int(rc));
  Store_field(res, 1, Val_int(e));
  Store_field(res, 2, out);
  CAMLreturn(res);
}

/* Bytecode entry point for sa_ioctl (more than five
 * arguments). */
CAMLprim value sa_ioctl_bytecode(value *argv, int argn)
{
  (void)argn;
  return sa_ioctl(argv[0], argv[1], argv[2], argv[3], argv[4],
                  argv[5]);
}

/* clock_gettime for the libc-direct interp mirror
 * (inventory150): OCaml's Unix module has no clock_gettime
 * binding, so the call runs here with the caller's errno
 * preset installed and glibc/kernel keep their own clock-id
 * validation and errno (measured glibc 2.39: ids 0..7 and
 * 11 succeed, the dynamic CPU-clock ids -2/-3/-4 succeed,
 * 8/9/10/12 and other out-of-range ids fail EINVAL, and
 * ids 16..20 fail ENODEV; success leaves errno untouched
 * and a failure leaves the timespec untouched).  The host
 * buffer is judged first: an invalid id with a NULL SA
 * timespec returns -1/EINVAL exactly as glibc (measured),
 * while a valid id with NULL/wild segfaults in glibc and
 * is judged loudly in OCaml only on success here.  Returns
 * (rc, errno_after, tv_sec, tv_nsec), the last two the
 * 16-byte Linux/glibc x86-64 struct timespec fields
 * (tv_sec at 0, tv_nsec at 8, measured). */
CAMLprim value sa_clock_gettime(value id, value preset)
{
  CAMLparam2(id, preset);
  CAMLlocal3(res, sec, nsec);
  struct timespec ts;
  int rc, e;
  ts.tv_sec = -777;
  ts.tv_nsec = -888;
  errno = Int_val(preset);
  rc = clock_gettime((clockid_t)Int_val(id), &ts);
  e = errno;
  sec = caml_copy_int64((int64_t)ts.tv_sec);
  nsec = caml_copy_int64((int64_t)ts.tv_nsec);
  res = caml_alloc_tuple(4);
  Store_field(res, 0, Val_int(rc));
  Store_field(res, 1, Val_int(e));
  Store_field(res, 2, sec);
  Store_field(res, 3, nsec);
  CAMLreturn(res);
}
