#!/bin/sh
# Board-level demo vs the bit-accurate model (all 8 stored frames; ~2.5 minutes in Icarus).
# Run from the project root:  sh sim/run_regression_demo.sh
set -e
python3 python/gen_zed_top.py
python3 python/gen_demo_rom.py > /dev/null
iverilog -g2012 -o sim/tb_demo.vvp rtl/demo_rom.sv rtl/zed_demo_top.sv rtl/ldpc_core_zed.sv rtl/vtc_calc.sv rtl/check_node_unit.sv rtl/lane_core.sv rtl/core_array.sv tb/tb_zed_demo.v
vvp sim/tb_demo.vvp +F0=0 +F1=7 | grep "^D" > sim/demo_rtl.txt
cat sim/demo_rtl.txt
if diff sim/demo_rtl.txt sim/demo_model.txt > /dev/null; then echo "PASS: board demo == model on all 8 frames"; else echo "FAIL:"; diff sim/demo_rtl.txt sim/demo_model.txt; fi
