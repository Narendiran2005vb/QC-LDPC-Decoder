from pathlib import Path
PROJECT_ROOT = Path(__file__).resolve().parents[1]
"""Frames + bit-accurate-model prediction for the pipelined decoder.
Usage: python3 python/gen_pipe_frames.py 2@-1.5 1@0.5 ...   (count@Es/N0 dB)
Writes sim/pipe_llr.txt, sim/pipe_exp.txt (frame after frame) and sim/pipe_model.txt ('F idx iterations converged bit_errors')."""
import sys, numpy as np
sys.path.insert(0, f"{PROJECT_ROOT}/python")
from fixed_model import *
from fixed_model_pipe import decode_batch_pipe
MAXIT = 20
basis = np.load(f"{PROJECT_ROOT}/sim/nullspace.npy")
rng = np.random.default_rng(31415)
CW, Q = [], []
for spec in sys.argv[1:]:
    n, snr = spec.split("@")
    cw, llr = make_frames(int(n), float(snr), rng, basis); CW.append(cw); Q.append(quantize(llr, 3))
cw = np.concatenate(CW, axis=1); q = np.concatenate(Q, axis=1)
b, it, cv = decode_batch_pipe(q, max_iter=MAXIT)
err = (b != cw).sum(axis=0)
np.savetxt(f"{PROJECT_ROOT}/sim/pipe_llr.txt", q.T.reshape(-1), fmt="%d")
np.savetxt(f"{PROJECT_ROOT}/sim/pipe_exp.txt", cw.T.reshape(-1), fmt="%d")
with open(f"{PROJECT_ROOT}/sim/pipe_model.txt", "w") as f:
    for i in range(cw.shape[1]): f.write(f"F {i} {it[i]} {int(cv[i])} {err[i]}\n")
print("frames:", cw.shape[1], " model: iterations", it.tolist(), " converged", cv.astype(int).tolist(), " bit errors", err.tolist())
