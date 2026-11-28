`timescale 1ns/1ps
// Frame-by-frame testbench for ldpc_pipe_core: loads sim/pipe_llr.txt block by block, starts the decoder, reads the decisions
// back block by block and prints  F <idx> <iterations> <converged> <bit_errors>  (same format as sim/pipe_model.txt).
// +LLR=<file> +EXP=<file> +NF=<frames>
module tb_ldpc_pipe_core;
    localparam N = 648, Z = 27, NB = 24;
    reg clk = 0, rst_n = 0, ld_en = 0, start = 0;
    reg [4:0] ld_blk = 0, out_blk = 0;
    reg [Z*8-1:0] ld_data = 0;
    wire ready, converged; wire [4:0] iters_used; wire [Z-1:0] out_bits;
    ldpc_pipe_core dut (.clk(clk), .rst_n(rst_n), .ld_en(ld_en), .ld_blk(ld_blk), .ld_data(ld_data), .start(start),
                        .ready(ready), .converged(converged), .iters_used(iters_used), .out_blk(out_blk), .out_bits(out_bits));
    always #5 clk = ~clk;
    task tick; begin @(posedge clk); #1; end endtask       // inputs change 1 ns AFTER the edge: no race with the decoder
    reg [1023:0] llr_file, exp_file;
    integer nf, f, b, t, tmp, code, fd_l, fd_e, errors, cycles, tot_err, bad_frames, tot_iters, last_cycles;
    reg [7:0] llr [0:N-1];
    reg       expv [0:N-1];
    initial begin
        if (!$value$plusargs("LLR=%s", llr_file)) llr_file = "sim/pipe_llr.txt";
        if (!$value$plusargs("EXP=%s", exp_file)) exp_file = "sim/pipe_exp.txt";
        if (!$value$plusargs("NF=%d", nf)) nf = 1;
        fd_l = $fopen(llr_file, "r"); fd_e = $fopen(exp_file, "r");
        if (fd_l == 0 || fd_e == 0) begin $display("ERROR: cannot open vector files"); $finish; end
        tot_err = 0; bad_frames = 0; tot_iters = 0;
        for (f = 0; f < nf; f = f + 1) begin
            for (t = 0; t < N; t = t + 1) begin
                code = $fscanf(fd_l, "%d", tmp); llr[t] = tmp[7:0];
                code = $fscanf(fd_e, "%d", tmp); expv[t] = tmp[0];
            end
            rst_n = 0; repeat (3) tick; rst_n = 1; tick;
            for (b = 0; b < NB; b = b + 1) begin                       // load 24 blocks, one per clock
                for (t = 0; t < Z; t = t + 1) ld_data[t*8 +: 8] = llr[b*Z + t];
                ld_blk = b; ld_en = 1; tick;
            end
            ld_en = 0; tick;
            start = 1; cycles = 0;
            while (!ready && cycles < 20000) begin tick; cycles = cycles + 1; end
            if (!ready) begin $display("FAIL: timeout on frame %0d", f); $finish; end
            last_cycles = cycles;
            errors = 0;
            for (b = 0; b < NB; b = b + 1) begin
                out_blk = b; tick;                                     // out_bits is registered: valid one clock later
                for (t = 0; t < Z; t = t + 1) if (out_bits[t] !== expv[b*Z + t]) errors = errors + 1;
            end
            start = 0; repeat (4) tick;
            $display("F %0d %0d %0d %0d", f, iters_used, converged, errors);
            tot_err = tot_err + errors; if (errors != 0) bad_frames = bad_frames + 1; tot_iters = tot_iters + iters_used;
        end
        $display("SUMMARY frames=%0d frame_errors=%0d bit_errors=%0d avg_iters=%0d.%02d last_frame_cycles=%0d", nf, bad_frames, tot_err, tot_iters / nf, (tot_iters * 100 / nf) % 100, last_cycles);
        $finish;
    end
endmodule
