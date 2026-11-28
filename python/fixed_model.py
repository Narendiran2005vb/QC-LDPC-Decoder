from pathlib import Path
PROJECT_ROOT = Path(__file__).resolve().parents[1]
"""
Bit-accurate model of ldpc_decoder_top.v (layered min-sum, 8-bit, single-lane order)
vectorized over many frames, plus a floating-point layered reference.

Why vectorizing per base row is exact: the 27 check nodes inside one base row touch
27 DIFFERENT bits per lane (circulant = permutation), so processing them together gives
the same result as the RTL processing them one per clock.
"""
import numpy as np

Z, BR, BC = 27, 12, 24
N, M = BC * Z, BR * Z
PROTO = np.loadtxt(f"{PROJECT_ROOT}/matrix/protoH_648_12.txt", dtype=int)

# per base row: lane address matrix (dr, 27) = j*27 + (z + s) mod 27
ROW_IDX = []
for r in range(BR):
    lanes = [(j, s) for j, s in enumerate(PROTO[r]) if s >= 0]
    idx = np.array([[j * Z + ((z + s) % Z) for z in range(Z)] for j, s in lanes])
    ROW_IDX.append(idx)

# dense H for the parity check
H = np.zeros((M, N), dtype=np.int32)
for r in range(BR):
    for k in range(ROW_IDX[r].shape[0]):
        for z in range(Z):
            H[r * Z + z, ROW_IDX[r][k, z]] = 1


def decode_batch(llr, max_iter=10, fixed=True, msg_max=31, alpha=1.0, sat=127, alpha_shift=False):
    """
    llr: (N, F) array. For fixed=True it must hold integers (already quantized).
    alpha_shift=True -> alpha=0.75 implemented exactly as the RTL: m - (m >> 2).
    Returns decoded bits (N, F), iterations used (F,), converged (F,).
    """
    F = llr.shape[1]
    app = llr.astype(np.int64 if fixed else np.float64).copy()
    ctv = [np.zeros((ROW_IDX[r].shape[0], Z, F), dtype=app.dtype) for r in range(BR)]
    out = np.zeros((N, F), dtype=np.uint8)
    iters = np.full(F, max_iter)
    conv = np.zeros(F, dtype=bool)
    done = np.zeros(F, dtype=bool)

    for it in range(1, max_iter + 1):
        for r in range(BR):
            idx = ROW_IDX[r]
            a = app[idx]                                   # (dr, 27, F)
            vtc = a - ctv[r]
            if fixed:
                vtc = np.clip(vtc, -sat, sat)
            mag = np.abs(vtc)
            neg = vtc < 0
            gx = np.bitwise_xor.reduce(neg, axis=0)        # XOR of all signs, (27, F)
            amin = np.argmin(mag, axis=0)                  # first minimal lane
            srt = np.sort(mag, axis=0)
            m1, m2 = srt[0], srt[1]
            lane = np.arange(idx.shape[0])[:, None, None]
            m = np.where(lane == amin[None], m2[None], m1[None])
            if fixed and alpha_shift:
                m = m - (m >> 2)
            elif not fixed:
                m = m * alpha
            s_neg = gx[None] ^ neg                         # sign excluding self
            new = np.where(s_neg, -m, m)
            if fixed:
                new = np.clip(new, -msg_max, msg_max)
            upd = vtc + new
            if fixed:
                upd = np.clip(upd, -sat, sat)
            app[idx] = upd
            ctv[r] = new
        hard = (app <= 0).astype(np.int32)
        ok = ((H @ hard) % 2 == 0).all(axis=0)             # all 324 parity checks hold
        newly = ok & ~done
        out[:, newly] = hard[:, newly]
        iters[newly] = it
        conv |= newly
        done |= newly
        if done.all():
            break
    rest = ~done
    out[:, rest] = (app[:, rest] <= 0)
    return out, iters, conv


# ---------- code-word generation + channel ----------
def gf2_nullspace(Hm):
    A = Hm.astype(np.uint8) % 2
    rows, cols = A.shape
    piv, r = [], 0
    for c in range(cols):
        if r >= rows:
            break
        nz = np.nonzero(A[r:, c])[0]
        if nz.size == 0:
            continue
        p = r + nz[0]
        A[[r, p]] = A[[p, r]]
        rowsel = np.nonzero(A[:, c])[0]
        for i in rowsel:
            if i != r:
                A[i] ^= A[r]
        piv.append(c)
        r += 1
    free = [c for c in range(cols) if c not in piv]
    basis = np.zeros((len(free), cols), dtype=np.uint8)
    for t, f in enumerate(free):
        basis[t, f] = 1
        for i, pc in enumerate(piv):
            if A[i, f]:
                basis[t, pc] = 1
    return basis


def make_frames(F, esn0_db, rng, basis):
    """Random codewords, BPSK (0->+1), AWGN at Es/N0; returns (cw (N,F), llr (N,F))."""
    msg = rng.integers(0, 2, size=(F, basis.shape[0]), dtype=np.uint8)
    cw = ((msg.astype(np.int32) @ basis.astype(np.int32)) % 2).T.astype(np.uint8)
    snr = 10 ** (esn0_db / 10.0)
    sigma2 = 1.0 / (2.0 * snr)
    rx = (1.0 - 2.0 * cw) + rng.normal(0, np.sqrt(sigma2), size=cw.shape)
    llr = 2.0 * rx / sigma2
    return cw, llr


def quantize(llr, scale, inbits=6):
    lim = 2 ** (inbits - 1) - 1                            # symmetric +-31 for 6 bits
    return np.clip(np.round(llr * scale), -lim, lim).astype(np.int64)
