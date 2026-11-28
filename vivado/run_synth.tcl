# Out-of-context synthesis (and optionally place & route) for resource and timing numbers.
#   cd ldpc_decoder
#   vivado -mode batch -source vivado/run_synth.tcl -tclargs zed            ;# synthesis only (zed | par | serial)
#   vivado -mode batch -source vivado/run_synth.tcl -tclargs zed impl       ;# + opt/place/route
# Why out-of-context: the decoder's ports are huge (648 x 8-bit channel LLR bus = 5184 inputs), far more than
# the package has pins. OOC mode synthesizes the core without I/O buffers, which is what we want for Fmax/area.
# Reports are written to  vivado/reports_<design>/ : util_*.rpt, timing_*.rpt, (clock_util_*.rpt)
set root [file normalize [file join [file dirname [info script]] ..]]
source [file join $root vivado common.tcl]
set which [expr {[llength $argv] > 0 ? [lindex $argv 0] : "zed"}]
set impl  [expr {[llength $argv] > 1 && [lindex $argv 1] eq "impl"}]
set out [file join $root vivado reports_$which]
file mkdir $out

#read_verilog -sv [rtl_files $which $root]
set rtl_dir [file join $root rtl]

set sv_files [glob -nocomplain -directory $rtl_dir *.sv]

if {[llength $sv_files] == 0} {
    error "No SystemVerilog (.sv) files found in $rtl_dir"
}

read_verilog -sv $sv_files
read_xdc [file join $root vivado clk.xdc]

set part [part_for $which]
synth_design -top [design_top $which] -part $part -mode out_of_context
write_checkpoint -force [file join $out ${which}_synth.dcp]
report_utilization    -file [file join $out util_synth.rpt]
report_timing_summary -delay_type max -max_paths 5 -file [file join $out timing_synth.rpt]
puts "== synthesis reports written to $out =="

if {$impl} {
    opt_design
    place_design
    route_design
    write_checkpoint -force [file join $out ${which}_routed.dcp]
    report_utilization    -file [file join $out util_impl.rpt]
    report_timing_summary -delay_type max -max_paths 5 -file [file join $out timing_impl.rpt]
    report_power          -file [file join $out power_impl.rpt]
    puts "== implementation reports written to $out =="
}
