# Cadence Genus synthesis of the pipelined LDPC decoder core.
# Supply the external cell library directory with GENUS_LIB_DIR.
set project_root [file dirname [file normalize [info script]]]
if {![info exists ::env(GENUS_LIB_DIR)]} {
    error "Set GENUS_LIB_DIR to the directory containing fast_vdd1v0_basicCells.lib"
}
set_attribute lib_search_path $::env(GENUS_LIB_DIR)
set_attribute hdl_search_path [file join $project_root rtl]
set_attribute library fast_vdd1v0_basicCells.lib

# This hierarchy uses exactly these two RTL modules. The Vivado board-only
# modules (including demo_rom and the FPGA MMCM wrapper) are not part of it.
read_hdl -sv {pipe_cnu.sv ldpc_pipe_core.sv}
elaborate ldpc_pipe_core

# 143 MHz = 6.993 ns. The original script's 10000 period implies ps units.
define_clock -period 6993 -name clk [get_ports clk]
external_delay -input 0 -clock clk [all_inputs]
external_delay -output 0 -clock clk [all_outputs]

set_attribute dft_scan_map_mode false /

syn_generic -effort medium
syn_map
syn_opt
gui_show
report_timing
report_area
report_power
gui_report_timing
gui_show

write_hdl > netlist.v
write_sdc > constraint.sdc
