# Behavioral simulation in Vivado XSIM.
#   cd ldpc_decoder
#   vivado -mode batch -source vivado/run_sim.tcl -tclargs zed       ;# generated parallel decoder for the ZedBoard (default)
#   vivado -mode batch -source vivado/run_sim.tcl -tclargs pipe 4      ;# pipelined decoder, F <idx> <iters> <conv> <bit_errors> per frame
#   vivado -mode batch -source vivado/run_sim.tcl -tclargs board      ;# the board demo (prints D <frame> <iters> <conv> <pass> <errors>)
#   vivado -mode batch -source vivado/run_sim.tcl -tclargs par|serial  ;# generic parallel / serial decoder
# Optional 2nd arg = number of frames (parallel only), e.g. -tclargs par 4
# Results: the testbench prints one line per frame ("F idx iterations converged bit_errors") and a SUMMARY line;
# they appear in the console and in  vivado/proj_sim_<design>/ldpc_sim.sim/sim_1/behav/xsim/simulate.log
set root [file normalize [file join [file dirname [info script]] ..]]
source [file join $root vivado common.tcl]
set which [expr {[llength $argv] > 0 ? [lindex $argv 0] : "zed"}]
set nf    [expr {[llength $argv] > 1 ? [lindex $argv 1] : 4}]

set proj_dir [file join $root vivado proj_sim_$which]
set part [part_for $which]
create_project -force ldpc_sim $proj_dir -part $part

set files [rtl_files $which $root]
add_files -norecurse $files
set tb [file join $root tb [design_tb $which].v]
add_files -fileset sim_1 -norecurse $tb
# The RTL uses SystemVerilog features (unpacked-array ports), so every file must be compiled as SystemVerilog.
set_property file_type SystemVerilog [get_files -of_objects [get_filesets sources_1]]
set_property file_type SystemVerilog [get_files -of_objects [get_filesets sim_1]]
set_property top [design_top $which] [get_filesets sources_1]
set_property top [design_tb  $which] [get_filesets sim_1]
update_compile_order -fileset sources_1

# Absolute paths for the vector files (xsim runs in its own sub-directory, so relative paths would not resolve)
if {$which eq "pipe"} {
    # python3 python/gen_pipe_frames.py 4@-1.5 4@0.5   writes sim/pipe_llr.txt, pipe_exp.txt, pipe_model.txt
    set more "-testplusarg LLR=[file join $root sim pipe_llr.txt] -testplusarg EXP=[file join $root sim pipe_exp.txt] -testplusarg NF=$nf"
} elseif {$which eq "board"} {
    set more ""   ;# the stored test frames are inside demo_rom; the testbench presses the button itself
} elseif {$which ne "serial"} {
    # generate frames + model prediction if they are not there yet:  python3 python/gen_par_frames.py 2@-1.5 2@0.5
    set more "-testplusarg LLR=[file join $root sim par_llr.txt] -testplusarg EXP=[file join $root sim par_exp.txt] -testplusarg NF=$nf"
} else {
    set more "-testplusarg LLR=[file join $root sim vec_1_llr.txt] -testplusarg EXP=[file join $root sim vec_1_exp.txt]"
}
set_property -name {xsim.simulate.xsim.more_options} -value $more -objects [get_filesets sim_1]

launch_simulation
run all
close_sim
puts "Simulation finished. See the lines starting with F / SUMMARY above or in simulate.log"
