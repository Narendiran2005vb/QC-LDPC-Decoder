"""Logic depth per register group from a Yosys-mapped (synth_xilinx) JSON netlist.
Depth = number of LUT / CARRY4 / MUXF cells on the longest path from a register output or input port to a register input
(LUT = 1, CARRY4 = 1 per 4 bits, MUXF7/F8 = 0.5 since they are the fast dedicated muxes). Registers and SRLs cut paths.
Usage: python3 python/ys_depth.py netlist.json top_module"""
import json, sys, re, collections
js = json.load(open(sys.argv[1])); top = sys.argv[2]
mod = js["modules"][top]
cells = mod["cells"]
SEQ = lambda t: not t.startswith(("LUT", "CARRY", "MUXF", "IBUF", "OBUF", "INV", "BUF"))   # registers, SRLs, sub-module instances cut paths
COST = lambda t: 0.5 if t.startswith("MUXF") else 1.0
OUTP = {"O", "Q", "CO", "Y", "DO", "O5", "O6"}
driver = {}                         # net bit -> (cell name, type)
for n, c in cells.items():
    outs = [p for p, d in c["port_directions"].items() if d == "output"]
    for p in outs:
        for b in c["connections"][p]:
            if isinstance(b, int): driver[b] = (n, c["type"])
memo = {}
def depth(bit):
    if not isinstance(bit, int): return 0.0
    if bit in memo: return memo[bit]
    memo[bit] = 0.0
    if bit not in driver: return 0.0
    n, t = driver[bit]
    if SEQ(t): memo[bit] = 0.0; return 0.0
    c = cells[n]
    d = 0.0
    for p, dirn in c["port_directions"].items():
        if dirn == "input":
            for b in c["connections"][p]:
                d = max(d, depth(b))
    memo[bit] = d + COST(t)
    return memo[bit]
sys.setrecursionlimit(100000)
groups = collections.defaultdict(float)
# register data inputs
netnames = {}
for name, nn in mod["netnames"].items():          # prefer a human name over a $auto$ one
    for i, b in enumerate(nn["bits"]):
        if isinstance(b, int) and (b not in netnames or (netnames[b].startswith("$") and not name.startswith("$"))):
            netnames[b] = name
for n, c in cells.items():
    if SEQ(c["type"]):
        for p, dirn in c["port_directions"].items():
            if dirn == "input" and p in ("D", "R", "S", "CE", "A", "WE") and p in c["connections"]:
                for b in c["connections"][p]:
                    if not isinstance(b, int): continue
                    # name of the register this belongs to: use the Q net name
                    q = c["connections"].get("Q", [None])[0]
                    nm = netnames.get(q, n)
                    nm = re.sub(r"\[\d+\]", "", nm); nm = re.sub(r"\$.*", "", nm) or n
                    groups[nm] = max(groups[nm], depth(b))
rows = sorted(groups.items(), key=lambda kv: -kv[1])
print("%-22s %s" % ("register group", "LUT/CARRY levels into it"))
for nm, d in rows[:int(sys.argv[3]) if len(sys.argv) > 3 else 25]:
    print("%-22s %.1f" % (nm, d))
