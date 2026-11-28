# Full ZedBoard flow: synthesis, implementation, bitstream.   Run from the project root (ldpc_decoder/):
#   vivado -mode batch -source vivado/build_board.tcl
# Output: vivado/proj_board/zed_demo.runs/impl_1/zed_demo_top.bit and reports in vivado/reports_board/.
# The decoder clock is 200 MHz (MMCM, CLK_DIV = 5 in rtl/zed_demo_top.sv). If timing fails after implementation (WNS < 0),
# lower it: CLK_DIV = 6 (166 MHz), 7 (143 MHz), 8 (125 MHz) ... and rerun. Read WNS in reports_board/timing_impl.rpt.
set root [file normalize [file join [file dirname [info script]] ..]]
set mods [list demo_rom ldpc_pipe_core pipe_cnu ldpc_core_zed vtc_calc check_node_unit lane_core core_array zed_demo_top]
set proj_dir [file join $root vivado proj_board]
set out [file join $root vivado reports_board]
file mkdir $out
create_project -force zed_demo $proj_dir -part xc7z020clg484-1
foreach m $mods {
    set f [file join $root rtl ${m}.sv]
    if {![file exists $f]} { error "missing RTL file: $f" }
    add_files -norecurse $f
}
set_property file_type SystemVerilog [get_files -of_objects [get_filesets sources_1]]
add_files -fileset constrs_1 -norecurse [file join $root vivado zed_demo.xdc]
set_property top zed_demo_top [current_fileset]
update_compile_order -fileset sources_1

launch_runs synth_1 -jobs 4
wait_on_run synth_1
open_run synth_1
report_utilization    -file [file join $out util_synth.rpt]
report_utilization    -hierarchical -file [file join $out util_hier_synth.rpt]
report_timing_summary -delay_type max -max_paths 5 -file [file join $out timing_synth.rpt]

launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1
open_run impl_1
report_utilization    -file [file join $out util_impl.rpt]
report_timing_summary -delay_type max -max_paths 5 -file [file join $out timing_impl.rpt]
report_power          -file [file join $out power_impl.rpt]
puts "Done. Bitstream: [file join $proj_dir zed_demo.runs impl_1 zed_demo_top.bit]"
