import bench_cell8 as B, subprocess, sys
p = B.start_server("ours")
try:
    r = subprocess.run([sys.executable, "probe_gtdiff8.py"], capture_output=True, text=True, timeout=300)
    print(r.stdout, end="")
    print(r.stderr, end="", file=sys.stderr)
    print("GTDIFF8_RC", r.returncode)
finally:
    B.stop_server(p)
