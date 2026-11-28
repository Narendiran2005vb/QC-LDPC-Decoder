#!/bin/sh
# Generated ZedBoard decoder vs bit-accurate model.  Run from the project root:  sh sim/run_regression_zed.sh [frames-spec...]
# Regenerates rtl/ldpc_decoder_zed.sv from the matrix first, so the generator and the RTL cannot drift apart.
set -e
SPEC=${*:-"2@-1.5 2@0.5"}
python3 python/gen_zed_top.py
python3 python/gen_par_frames.py $SPEC
NF=$(wc -l < sim/par_model.txt)
iverilog -g2012 -o sim/tb_zed.vvp rtl/vtc_calc.sv rtl/check_node_unit.sv rtl/lane_core.sv rtl/core_array.sv rtl/ldpc_decoder_zed.sv tb/tb_ldpc_decoder_zed.v
vvp sim/tb_zed.vvp +NF=$NF > sim/zed_out.txt
grep SUMMARY sim/zed_out.txt
grep "^F" sim/zed_out.txt > sim/zed_rtl.txt
if diff sim/zed_rtl.txt sim/par_model.txt > /dev/null; then echo "PASS: ZED RTL == model on all $NF frames"; else echo "FAIL:"; diff sim/zed_rtl.txt sim/par_model.txt; fi
