#!/bin/sh
# Parallel (z = 27) decoder regression. Run from the project root:  sh sim/run_regression_par.sh [frames-spec...]
# Default: 2 hard frames (Es/N0 -1.5 dB) + 2 easy frames (+0.5 dB). Compares the RTL, frame by frame, with the
# bit-accurate Python model (iterations, converged flag, bit errors must be identical).
# NOTE: Icarus needs ~140 ms per clock for 27 cores, so keep frame counts small (a 10-iteration frame ~ 35 s).
set -e
SPEC=${*:-"2@-1.5 2@0.5"}
echo "== barrel shifter unit test =="
iverilog -g2012 -o sim/tb_rot.vvp rtl/rot_left.sv tb/tb_rot_left.v && vvp sim/tb_rot.vvp | grep -E "PASS|FAIL"
echo "== parallel decoder vs bit-accurate model =="
python3 python/gen_par_frames.py $SPEC
NF=$(wc -l < sim/par_model.txt)
iverilog -g2012 -o sim/tb_par.vvp rtl/check_matrix_rom.sv rtl/rot_left.sv rtl/app_block_memory.sv rtl/ctv_row_memory.sv \
  rtl/vtc_calc.sv rtl/check_node_unit.sv rtl/lane_core.sv rtl/core_array.sv rtl/ldpc_decoder_par.sv tb/tb_ldpc_decoder_par.v
vvp sim/tb_par.vvp +NF=$NF > sim/par_out.txt
grep SUMMARY sim/par_out.txt
grep "^F" sim/par_out.txt > sim/par_rtl.txt
if diff sim/par_rtl.txt sim/par_model.txt > /dev/null; then echo "PASS: RTL == model on all $NF frames"; else echo "FAIL: RTL and model differ:"; diff sim/par_rtl.txt sim/par_model.txt; fi
