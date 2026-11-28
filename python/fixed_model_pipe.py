"""Bit-accurate model of the PIPELINED decoder (flooding schedule with delta APP updates).

One iteration ("window"): every row reads the SAME APP snapshot S_w, computes VTC = sat(APP - CTV_old), the min-sum CTV
(alpha, clamp +-31), then the APP update is applied as a DELTA:  APP <- sat(APP + (CTV_new - CTV_old)),
rows applied in ascending order (the saturation makes the order matter, so it is part of the spec).
The hard decision / parity check is made on S_w at the start of window w (before that window's updates land):
  converged with iterations = w  if H*x(S_w) = 0;  after window MAX_ITER it stops, not converged, iterations = MAX_ITER.
Arithmetic is identical to fixed_model.py (same CNU, same saturation); only the schedule differs.
It does not depend on how many passes (NP) the RTL uses to cover the 27 checks of a row.
"""
import numpy as np
from fixed_model import ROW_IDX, H, BR, Z, N

def decode_batch_pipe(llr, max_iter=15, msg_max=31, sat=127, alpha_shift=True):
    F = llr.shape[1]
    app = llr.astype(np.int64).copy()
    ctv = [np.zeros((ROW_IDX[r].shape[0], Z, F), dtype=np.int64) for r in range(BR)]
    out = np.zeros((N, F), dtype=np.uint8)
    iters = np.full(F, max_iter)
    conv = np.zeros(F, dtype=bool)
    done = np.zeros(F, dtype=bool)
    for w in range(max_iter + 1):
        hard = (app <= 0).astype(np.int32)
        ok = ((H @ hard) % 2 == 0).all(axis=0)
        newly = ok & ~done
        out[:, newly] = hard[:, newly]; iters[newly] = w; conv |= newly; done |= newly
        if w == max_iter or done.all():
            rest = ~done
            out[:, rest] = hard[:, rest]
            break
        nxt = app.copy()
        for r in range(BR):
            idx = ROW_IDX[r]
            old = ctv[r]
            vtc = np.clip(app[idx] - old, -sat, sat)
            mag = np.abs(vtc); neg = vtc < 0
            gx = np.bitwise_xor.reduce(neg, axis=0)
            amin = np.argmin(mag, axis=0)
            srt = np.sort(mag, axis=0)
            m1, m2 = srt[0], srt[1]
            lane = np.arange(idx.shape[0])[:, None, None]
            m = np.where(lane == amin[None], m2[None], m1[None])
            if alpha_shift:
                m = m - (m >> 2)
            new = np.where(gx[None] ^ neg, -m, m)
            new = np.clip(new, -msg_max, msg_max)
            nxt[idx] = np.clip(nxt[idx] + (new - old), -sat, sat)
            ctv[r] = new
        app = nxt
    return out, iters, conv
