#!/usr/bin/env python3
"""Generate definition-graph sample data for duck-db storage/lookup trial.

Three scales (relay 85319):
  small :  1,000 defs /   3,000 edges / section avg 1KB
  medium: 10,000 defs /  40,000 edges / section avg 2KB
  large : 32,000 defs / 130,000 edges / section avg 3KB
Edge kinds: call / inline (20%) / const_ref.
Each def: hash, name, sig_hash. Section: pseudo-random bytes (seeded, reproducible).
Output per scale: defs.tsv, edges.tsv, sections.bin + sections.idx.tsv (offset,len,sha256)
"""
import hashlib, os, random, sys

SCALES = {
    "small":  (1000, 3000, 1024),
    "medium": (10000, 40000, 2048),
    "large":  (32000, 130000, 3072),
}
OUT = os.path.dirname(os.path.abspath(__file__))

def gen(scale, ndefs, nedges, avg):
    rng = random.Random(f"defgraph-{scale}-v1")
    d = os.path.join(OUT, scale)
    os.makedirs(d, exist_ok=True)
    names = [f"def_{i:06d}" for i in range(ndefs)]
    # defs.tsv: def_id \t name \t hash \t sig_hash
    with open(os.path.join(d, "defs.tsv"), "w") as f:
        f.write("def_id\tname\thash\tsig_hash\n")
        for i, name in enumerate(names):
            h = hashlib.sha256(f"{scale}:{name}:body".encode()).hexdigest()
            s = hashlib.sha256(f"{scale}:{name}:sig".encode()).hexdigest()
            f.write(f"{i}\t{name}\t{h}\t{s}\n")
    # edges.tsv: src_id \t dst_id \t kind  (kind: call|inline|const_ref; inline = 20%)
    n_inline = nedges // 5
    n_const = nedges // 5
    n_call = nedges - n_inline - n_const
    kinds = ["inline"] * n_inline + ["const_ref"] * n_const + ["call"] * n_call
    rng.shuffle(kinds)
    seen = set()
    with open(os.path.join(d, "edges.tsv"), "w") as f:
        f.write("src_id\tdst_id\tkind\n")
        written = 0
        while written < nedges:
            src = rng.randrange(ndefs)
            dst = rng.randrange(ndefs)
            if src == dst:
                continue
            key = (src, dst, kinds[written])
            if key in seen:
                continue
            seen.add(key)
            f.write(f"{src}\t{dst}\t{kinds[written]}\n")
            written += 1
    # sections: pseudo-random bytes, size ~ avg +/- 50%
    total = 0
    with open(os.path.join(d, "sections.bin"), "wb") as fb, \
         open(os.path.join(d, "sections.idx.tsv"), "w") as fi:
        fi.write("def_id\toffset\tlen\tsha256\n")
        for i in range(ndefs):
            size = max(64, int(avg * rng.uniform(0.5, 1.5)))
            data = rng.randbytes(size)
            fi.write(f"{i}\t{total}\t{size}\t{hashlib.sha256(data).hexdigest()}\n")
            fb.write(data)
            total += size
    print(f"{scale}: defs={ndefs} edges={nedges} inline={n_inline} const_ref={n_const} call={n_call} sections_bytes={total} avg_section={total//ndefs}")

if __name__ == "__main__":
    for scale, (n, e, a) in SCALES.items():
        gen(scale, n, e, a)
