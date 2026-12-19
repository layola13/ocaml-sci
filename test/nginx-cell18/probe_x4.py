#!/usr/bin/env python3
# Segment X round-4: pin the 100-continue rule.
import socket, sys, json, time
sys.path.insert(0, ".")
from probe_x3 import summarize, delayed, req

results = []
results.append(delayed("exp_get404_delayed",
                       req(b"GET", b"/nope.txt", b"Expect: 100-continue\r\n"), b""))
results.append(delayed("exp_head_delayed",
                       req(b"HEAD", b"/hello.txt", b"Expect: 100-continue\r\n"), b""))
results.append(delayed("exp_get_cl_delayed",
                       req(b"GET", b"/hello.txt", b"Content-Length: 3\r\nExpect: 100-continue\r\n"), b"abc"))
results.append(delayed("exp_post404_delayed",
                       req(b"POST", b"/nope.txt", b"Content-Length: 3\r\nExpect: 100-continue\r\n"), b"abc"))
results.append(delayed("exp_get301_delayed",
                       req(b"GET", b"/sub", b"Expect: 100-continue\r\n"), b""))
results.append(delayed("exp_foo_delayed",
                       req(b"FOO", b"/hello.txt", b"Content-Length: 3\r\nExpect: 100-continue\r\n"), b"abc"))
results.append(delayed("exp_get_range_delayed",
                       req(b"GET", b"/hello.txt", b"Range: bytes=0-2\r\nExpect: 100-continue\r\n"), b""))
results.append(delayed("exp_get_chunked_delayed",
                       req(b"GET", b"/hello.txt", b"Transfer-Encoding: chunked\r\nExpect: 100-continue\r\n"),
                       b"3\r\nabc\r\n0\r\n\r\n"))
results.append(summarize("exp_get_cl_full",
                         req(b"GET", b"/hello.txt", b"Content-Length: 3\r\nExpect: 100-continue\r\n", b"HTTP/1.1", b"abc")))
results.append(summarize("exp_head_full",
                         req(b"HEAD", b"/hello.txt", b"Expect: 100-continue\r\n")))

json.dump(results, open(sys.argv[2], "w"), indent=1)
print("wrote", sys.argv[2], len(results))
for r in results:
    print(r["name"], [h["status"] for h in r["heads"]], "interim=", repr(r.get("interim", ""))[:40])
