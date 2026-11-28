#!/bin/sh
# Run from the project root:  sh sim/run_regression.sh
# Needs: iverilog (Icarus Verilog), python3+numpy only to regenerate vectors.
set -e
echo "== unit tests =="
iverilog -g2012 -o sim/tb_cnu.vvp  rtl/check_node_unit.sv tb/tb_check_node_unit.v && vvp sim/tb_cnu.vvp  | grep -E "PASS|FAIL"
iverilog -g2012 -o sim/tb_vtc.vvp  rtl/vtc_calc.sv        tb/tb_vtc_calc.v        && vvp sim/tb_vtc.vvp  | grep -E "PASS|FAIL"
iverilog -g2012 -o sim/tb_addr.vvp rtl/check_matrix_rom.sv rtl/addr_shifter.sv tb/tb_addr_gen.v && vvp sim/tb_addr.vvp | grep -E "PASS|FAIL"
echo "== full decoder, 6 non-zero-codeword vectors (run in parallel) =="
iverilog -g2012 -o sim/tb_top.vvp rtl/check_matrix_rom.sv rtl/addr_shifter.sv rtl/app_memory.sv rtl/ctv_memory.sv rtl/vtc_calc.sv rtl/check_node_unit.sv rtl/ldpc_decoder_top.sv tb/tb_ldpc_decoder_top.v
for i in 0 1 2 3 4 5; do
  ( vvp sim/tb_top.vvp +LLR=sim/vec_${i}_llr.txt +EXP=sim/vec_${i}_exp.txt > sim/out_$i.txt ) &
done
wait
for i in 0 1 2 3 4 5; do echo "vec $i: $(grep -E 'converged' sim/out_$i.txt) $(grep -E 'PASS|FAIL' sim/out_$i.txt | tail -1)"; done
