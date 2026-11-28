from pathlib import Path
PROJECT_ROOT = Path(__file__).resolve().parents[1]
"""
Golden reference model for the IEEE 802.11n rate-1/2, N=648, Z=27 QC-LDPC code.

- Builds the full (324 x 648) H matrix from the 12x24 base/prototype matrix
  by circular-shifting 27x27 identity submatrices (shift = -1 means all-zero block).
- Implements a floating point min-sum decoder mirroring the paper's equations
  (2)-(4), used purely as ground truth (fixed-point behavior is NOT modeled here).
- Generates test vectors: for several noise levels, produces channel LLRs and
  the expected decoded codeword + iteration count, saved as text files the
  Verilog testbench can $readmemh / $readmemb.

Uses the standard LDPC-verification shortcut: since min-sum decoding is
linear/symmetric for the all-zero codeword, we transmit the all-zero
codeword (BPSK: 0 -> +1) through an AWGN channel. This is a valid codeword
for ANY linear code (all rows of H sum to 0), so it fully exercises the
decoder datapath without needing a systematic encoder yet.
"""
import numpy as np

Z = 27
BASE_ROWS = 12
BASE_COLS = 24
N = BASE_COLS * Z   # 648
M = BASE_ROWS * Z   # 324 (rank-deficient by construction rules, actual rank may be < 324)


def load_proto(path):
    proto = []
    with open(path) as f:
        for line in f:
            line = line.strip()
            if not line:
                continue
            proto.append([int(x) for x in line.split()])
    proto = np.array(proto, dtype=int)
    assert proto.shape == (BASE_ROWS, BASE_COLS), proto.shape
    return proto


def build_H(proto, z=Z):
    H = np.zeros((BASE_ROWS * z, BASE_COLS * z), dtype=np.uint8)
    I = np.eye(z, dtype=np.uint8)
    for i in range(BASE_ROWS):
        for j in range(BASE_COLS):
            shift = proto[i, j]
            if shift >= 0:
                # right circular shift of identity by `shift` columns
                block = np.roll(I, shift, axis=1)
                H[i*z:(i+1)*z, j*z:(j+1)*z] = block
    return H


def build_adjacency(H):
    """Return, for each check node m, the list of variable node indices N(m),
    and for each variable node n, the list of check node indices M(n)."""
    M_, N_ = H.shape
    Nm = [np.nonzero(H[m, :])[0] for m in range(M_)]
    Mn = [np.nonzero(H[:, n])[0] for n in range(N_)]
    return Nm, Mn


def min_sum_decode(llr_channel, Nm, Mn, max_iter=10, alpha=1.0):
    """
    llr_channel: p_n, length-N array (paper eq. 1 convention: positive => bit 0 likely)
    Returns (decoded_bits, iterations_used, converged)
    """
    M_ = len(Nm)
    N_ = len(Mn)
    r = [np.zeros(len(Nm[m])) for m in range(M_)]  # r_mn per check, ordered as Nm[m]
    # index lookup: for check m, position of variable n within Nm[m]
    pos_in_row = [dict((n, idx) for idx, n in enumerate(Nm[m])) for m in range(M_)]

    p = llr_channel.copy()

    for it in range(1, max_iter + 1):
        # --- Variable-to-check messages q_mn, eq. (2) ---
        # First compute full APP (eq. 3): Lambda_n = p_n + sum over all m in M(n) of r_mn
        Lambda = p.copy()
        for n in range(N_):
            for m in Mn[n]:
                Lambda[n] += r[m][pos_in_row[m][n]]

        # Hard decision + parity check (paper convention: x_n=0 if Lambda_n>0)
        x = (Lambda <= 0).astype(np.uint8)
        # parity check Hx = 0 (mod 2)
        satisfied = True
        for m in range(M_):
            s = 0
            for n in Nm[m]:
                s ^= int(x[n])
            if s != 0:
                satisfied = False
                break
        if satisfied:
            return x, it - 1, True  # converged before this iteration's CTV update

        # q_mn = Lambda_n - r_mn  (equivalent to eq. 2's sum-excluding-m form)
        q = [np.zeros(len(Nm[m])) for m in range(M_)]
        for m in range(M_):
            for idx, n in enumerate(Nm[m]):
                q[m][idx] = Lambda[n] - r[m][idx]

        # --- Check-to-variable messages r_mn, eq. (4) ---
        new_r = [np.zeros(len(Nm[m])) for m in range(M_)]
        for m in range(M_):
            qm = q[m]
            signs = np.sign(qm)
            signs[signs == 0] = 1
            abs_q = np.abs(qm)
            for idx in range(len(qm)):
                other_abs = np.delete(abs_q, idx)
                other_sign = np.delete(signs, idx)
                min_val = other_abs.min()
                sign_prod = np.prod(other_sign)
                new_r[m][idx] = sign_prod * alpha * min_val
        r = new_r

    # max iterations reached: final hard decision
    Lambda = p.copy()
    for n in range(N_):
        for m in Mn[n]:
            Lambda[n] += r[m][pos_in_row[m][n]]
    x = (Lambda <= 0).astype(np.uint8)
    return x, max_iter, False


def llr_from_bpsk_awgn(codeword_bits, snr_db, rng):
    """BPSK map: bit 0 -> +1, bit 1 -> -1. AWGN with given Es/N0 (SNR per coded bit)."""
    tx = 1.0 - 2.0 * codeword_bits.astype(float)
    snr_lin = 10 ** (snr_db / 10.0)
    noise_std = np.sqrt(1.0 / (2.0 * snr_lin))
    noise = rng.normal(0, noise_std, size=tx.shape)
    rx = tx + noise
    # LLR = log P(y|c=0)/P(y|c=1) = 2*rx/sigma^2  (positive => bit 0 more likely)
    llr = 2.0 * rx / (noise_std ** 2)
    return llr


if __name__ == "__main__":
    proto = load_proto(f"{PROJECT_ROOT}/matrix/protoH_648_12.txt")
    H = build_H(proto)
    Nm, Mn = build_adjacency(H)
    row_weights = sorted(set(len(x) for x in Nm))
    col_weights = sorted(set(len(x) for x in Mn))
    print(f"H shape: {H.shape}, row weights present: {row_weights}, col weights present: {col_weights}")

    rng = np.random.default_rng(42)
    all_zero = np.zeros(N, dtype=np.uint8)

    test_cases = []
    for snr_db in [1.0, 2.0, 3.0, 5.0]:
        for trial in range(3):
            llr = llr_from_bpsk_awgn(all_zero, snr_db, rng)
            decoded, iters, converged = min_sum_decode(llr, Nm, Mn, max_iter=10, alpha=1.0)
            n_err = int(np.sum(decoded != all_zero))
            test_cases.append((snr_db, trial, llr, decoded, iters, converged, n_err))
            print(f"SNR={snr_db} dB trial={trial}: iters={iters} converged={converged} bit_errors={n_err}")

    # Save one clean, easy case as the primary RTL testbench vector (high SNR -> should converge fast)
    llr = llr_from_bpsk_awgn(all_zero, 6.0, rng)
    decoded, iters, converged = min_sum_decode(llr, Nm, Mn, max_iter=10, alpha=1.0)
    print(f"\nPrimary TB vector: SNR=6dB, iters={iters}, converged={converged}, bit_errors={int(np.sum(decoded != all_zero))}")

    # Quantize LLR to signed fixed point (Q_int.Q_frac) for the RTL testbench, e.g. 6-bit signed, scale=4
    def quantize(llr_vals, width=6, frac_scale=4):
        q = np.round(llr_vals * frac_scale).astype(int)
        qmax = 2**(width-1) - 1
        qmin = -2**(width-1)
        q = np.clip(q, qmin, qmax)
        return q

    q_llr = quantize(llr, width=6, frac_scale=4)
    np.savetxt(f"{PROJECT_ROOT}/sim/tb_llr_in.txt", q_llr, fmt="%d")
    np.savetxt(f"{PROJECT_ROOT}/sim/tb_expected_bits.txt", decoded, fmt="%d")
    np.save(f"{PROJECT_ROOT}/sim/H_matrix.npy", H)
    print("Saved sim/tb_llr_in.txt, sim/tb_expected_bits.txt, sim/H_matrix.npy")
