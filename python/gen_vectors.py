from pathlib import Path
PROJECT_ROOT = Path(__file__).resolve().parents[1]
"""Random NON-ZERO codeword test vectors (GF(2) nullspace of H) through BPSK/AWGN.
Writes sim/vec_<i>_llr.txt (scale 3 = default, matches alpha=0.75 design), _llr_s1, _llr_s2,
and sim/vec_<i>_exp.txt (true codeword). Prints floating-point golden decoder results."""
import numpy as np, sys
sys.path.insert(0, f"{PROJECT_ROOT}/python")
from golden_model import build_adjacency, min_sum_decode, llr_from_bpsk_awgn
H = np.load(f"{PROJECT_ROOT}/sim/H_matrix.npy").astype(np.uint8)

def gf2_nullspace(H):
    A = H.copy() % 2; rows, cols = A.shape; pivots = []; r = 0
    for c in range(cols):
        if r >= rows: break
        p = next((i for i in range(r, rows) if A[i, c]), None)
        if p is None: continue
        A[[r, p]] = A[[p, r]]
        for i in range(rows):
            if i != r and A[i, c]: A[i] ^= A[r]
        pivots.append(c); r += 1
    basis = []
    for f in [c for c in range(cols) if c not in pivots]:
        v = np.zeros(cols, dtype=np.uint8); v[f] = 1
        for i, pc in enumerate(pivots):
            if A[i, f]: v[pc] = 1
        basis.append(v)
    return np.array(basis)

basis = gf2_nullspace(H)
print("code dimension K =", basis.shape[0])
rng = np.random.default_rng(7)
Nm, Mn = build_adjacency(H)
def quantize(llr, scale, width=6):
    return np.clip(np.round(llr * scale).astype(int), -2**(width-1), 2**(width-1)-1)

for snr, idx in [(3.0, 0), (2.0, 1), (1.5, 2), (1.0, 3), (1.0, 4), (2.0, 5)]:
    cw = (rng.integers(0, 2, size=basis.shape[0], dtype=np.uint8) @ basis) % 2
    assert not ((H @ cw) % 2).any()
    llr = llr_from_bpsk_awgn(cw.astype(np.uint8), snr, rng)
    dec, it, conv = min_sum_decode(llr, Nm, Mn, max_iter=10)
    raw = int(((llr < 0).astype(np.uint8) != cw).sum())
    print(f"vec {idx}: SNR={snr} dB, raw channel errors={raw}, golden iters={it}, converged={conv}, errors={int((dec!=cw).sum())}")
    for tag, sc in [("", 3), ("_s1", 1), ("_s2", 2)]:
        np.savetxt(f"{PROJECT_ROOT}/sim/vec_{idx}_llr{tag}.txt", quantize(llr, sc), fmt="%d")
    np.savetxt(f"{PROJECT_ROOT}/sim/vec_{idx}_exp.txt", cw, fmt="%d")
