from pathlib import Path
PROJECT_ROOT = Path(__file__).resolve().parents[1]
"""Generate multi-frame vectors for tb_ldpc_decoder_par plus the bit-accurate model's prediction.
Usage: python3 python/gen_par_frames.py 40@-1.5 40@-1.0 20@-0.5   (count@Es/N0_dB, ...)
Writes sim/par_llr.txt, sim/par_exp.txt (one frame after another) and sim/par_model.txt
(lines 'F idx iterations converged bit_errors', same format the testbench prints)."""
import sys, numpy as np
sys.path.insert(0, f"{PROJECT_ROOT}/python")
from fixed_model import *
basis = np.load(f"{PROJECT_ROOT}/sim/nullspace.npy")
rng = np.random.default_rng(2024)
CW, Q = [], []
for spec in sys.argv[1:]:
    n, snr = spec.split("@")
    cw, llr = make_frames(int(n), float(snr), rng, basis)
    CW.append(cw); Q.append(quantize(llr, 3))
cw = np.concatenate(CW, axis=1); q = np.concatenate(Q, axis=1)
b, it, cv = decode_batch(q, fixed=True, msg_max=31, alpha_shift=True)
err = (b != cw).sum(axis=0)
np.savetxt(f"{PROJECT_ROOT}/sim/par_llr.txt", q.T.reshape(-1), fmt="%d")
np.savetxt(f"{PROJECT_ROOT}/sim/par_exp.txt", cw.T.reshape(-1), fmt="%d")
with open(f"{PROJECT_ROOT}/sim/par_model.txt", "w") as f:
    for i in range(cw.shape[1]):
        f.write(f"F {i} {it[i]} {int(cv[i])} {err[i]}\n")
print("frames:", cw.shape[1], " model: frame errors =", int((err > 0).sum()), " bit errors =", int(err.sum()),
      " not converged =", int((~cv).sum()))
