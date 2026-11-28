from pathlib import Path
PROJECT_ROOT = Path(__file__).resolve().parents[1]
"""BER / FER sweep: floating-point layered reference vs the bit-accurate 8-bit RTL model.
Usage: python3 python/ber_sweep.py <frames> <esn0_db> [<esn0_db> ...]
Appends one JSON line per SNR point to sim/ber_results.jsonl.  Eb/N0 = Es/N0 + 3.01 dB (rate 1/2)."""
import sys, json, time, numpy as np
sys.path.insert(0, f"{PROJECT_ROOT}/python")
from fixed_model import *

basis = np.load(f"{PROJECT_ROOT}/sim/nullspace.npy")
F = int(sys.argv[1])
CONFIGS = [  # name, scale, alpha mode
    ("float a=1.00",      None, "float1"),
    ("float a=0.75",      None, "float75"),
    ("8-bit s1 a=1.00",   1, "fx1"),
    ("8-bit s1 a=0.75",   1, "fx75"),
    ("8-bit s2 a=1.00",   2, "fx1"),
    ("8-bit s2 a=0.75",   2, "fx75"),
    ("8-bit s3 a=0.75",   3, "fx75"),
]
for esn0 in map(float, sys.argv[2:]):
    t0 = time.time()
    rng = np.random.default_rng(int(1000 + esn0 * 10))
    cw, llr = make_frames(F, esn0, rng, basis)
    row = {"esn0_db": esn0, "ebn0_db": round(esn0 + 3.0103, 2), "frames": F, "raw_ber": float((llr < 0).astype(np.uint8).__ne__(cw).mean()), "cfg": {}}
    for name, sc, mode in CONFIGS:
        if mode.startswith("float"):
            b, it, cv = decode_batch(llr, fixed=False, alpha=1.0 if mode == "float1" else 0.75)
        else:
            b, it, cv = decode_batch(quantize(llr, sc), fixed=True, msg_max=31, alpha_shift=(mode == "fx75"))
        e = (b != cw).sum(axis=0)
        row["cfg"][name] = {"ber": float(e.sum() / (F * N)), "fer": float((e > 0).mean()),
                            "avg_iter": float(it[cv].mean()) if cv.any() else None}
    print(json.dumps(row)); open(f"{PROJECT_ROOT}/sim/ber_results.jsonl", "a").write(json.dumps(row) + "\n")
    print(f"  ({time.time()-t0:.1f}s)", file=sys.stderr)
