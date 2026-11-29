# Shared helpers -- sourced by run_sim.tcl and run_synth.tcl
# Designs: "zed"    = generated z=27 parallel decoder with the matrix compiled into the wiring (fits the ZedBoard)
#          "pipe"   = ldpc_pipe_core: the PIPELINED decoder (flooding + delta updates), target 170-220 MHz
#          "board"  = zed_demo_top: ROM of test frames + loader + checker + LEDs (the design that goes on the board)
#          "par"    = generic z=27 parallel decoder (barrel shifters, wide memory muxes; too big for the Z-7020)
#          "serial" = one check node per clock
proc part_for {which} { expr {$which eq "par" ? "xc7z020clg484-1" : "xc7z020clg484-1"} }  ;# ZedBoard = XC7Z020-1CLG484C

proc rtl_files {which root} {
    switch $which {
        zed     { set mods [list vtc_calc check_node_unit lane_core core_array ldpc_decoder_zed] }
        pipe    { set mods [list pipe_cnu ldpc_pipe_core] }
        board   { set mods [list demo_rom ldpc_pipe_core pipe_cnu ldpc_core_zed vtc_calc check_node_unit lane_core core_array zed_demo_top] }
        par     { set mods [list check_matrix_rom vtc_calc check_node_unit rot_left app_block_memory ctv_row_memory lane_core core_array ldpc_decoder_par] }
        serial  { set mods [list check_matrix_rom vtc_calc check_node_unit addr_shifter app_memory ctv_memory ldpc_decoder_top] }
        default { error "unknown design '$which' (use zed, par or serial)" }
    }
    set out {}
    foreach m $mods {
        set f [file join $root rtl ${m}.sv]
        if {![file exists $f]} { error "missing RTL file: $f" }
        lappend out $f
    }
    return $out
}
proc design_top {which} { switch $which { zed {return ldpc_decoder_zed} pipe {return ldpc_pipe_core} board {return zed_demo_top} par {return ldpc_decoder_par} default {return ldpc_decoder_top} } }
proc design_tb  {which} { switch $which { zed {return tb_ldpc_decoder_zed} pipe {return tb_ldpc_pipe_core} board {return tb_zed_demo} par {return tb_ldpc_decoder_par} default {return tb_ldpc_decoder_top} } }
