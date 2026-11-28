#!/bin/sh
# Pipelined decoder regression. Run from the project root:  sh sim/run_regression_pipe.sh [NP]   (default NP = 2)
# 1. unit test of the pipelined check-node core against the verified arithmetic (20,000 streaming vectors)
# 2. regenerates rtl/ldpc_pipe_core.sv, runs 12 frames (hard, medium, easy, very easy) and compares, frame by frame,
#    iterations / converged / bit errors with the bit-accurate model (python/fixed_model_pipe.py)
set -e
NP=${1:-2}
iverilog -g2012 -o sim/tb_pipe_cnu.vvp rtl/vtc_calc.sv rtl/check_node_unit.sv rtl/lane_core.sv rtl/pipe_cnu.sv tb/tb_pipe_cnu.v
vvp sim/tb_pipe_cnu.vvp | grep -E "PASS|FAIL"
python3 python/gen_pipe_core.py $NP 20
python3 python/gen_pipe_frames.py 4@-2.0 3@-1.5 3@1.0 2@4.0 | cut -c1-120
NF=$(wc -l < sim/pipe_model.txt)
iverilog -g2012 -o sim/tb_pipe.vvp rtl/pipe_cnu.sv rtl/ldpc_pipe_core.sv tb/tb_ldpc_pipe_core.v
vvp sim/tb_pipe.vvp +NF=$NF > sim/pipe_out.txt
grep SUMMARY sim/pipe_out.txt
grep "^F" sim/pipe_out.txt > sim/pipe_rtl.txt
if diff sim/pipe_rtl.txt sim/pipe_model.txt > /dev/null; then echo "PASS: pipelined RTL (NP=$NP) == model on all $NF frames"; else echo "FAIL:"; diff sim/pipe_rtl.txt sim/pipe_model.txt; fi
