# ruili-sart seg41 DESIGN (2027-01-02)
serve SIGTERM/SIGINT clean-exit verify.
Base 983a5d88 seg40.
Method: ococ194-seg40 bin, isolated HOME,
serve 127.0.0.1 port0, wait listening,
GET / expect 200, send SIGTERM (and
separate runs SIGINT), time exit, rc.
Repeat x3 each. Exact PID only.
If not clean: strace signal path,
locate signal arm/provider contract,
fix if in scope. 478 spot 15 no regress.
