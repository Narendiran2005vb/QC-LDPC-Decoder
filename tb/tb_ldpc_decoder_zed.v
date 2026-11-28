`timescale 1ns/1ps
// Multi-frame testbench for ldpc_decoder_par. Reads NF frames from sim/par_llr.txt (648 ints per
// frame) and sim/par_exp.txt (648 bits per frame); prints one result line per frame:
//   F <index> <iterations> <converged> <bit_errors>      and a summary at the end.
// Override: +LLR=<file> +EXP=<file> +NF=<frames>
module tb_ldpc_decoder_zed;
    localparam DW = 8, N = 648;
    reg clk = 0, rst_n = 0, start = 0;
    reg  [N*DW-1:0] channel_flat;
    wire ready, converged;
    wire [3:0] iters_used;
    wire [N-1:0] decoded_bits;
    ldpc_decoder_zed dut (.clk(clk), .rst_n(rst_n), .start(start), .channel_flat(channel_flat),
        .ready(ready), .converged(converged), .iters_used(iters_used), .decoded_bits(decoded_bits));
    always #5 clk = ~clk;

    reg [1023:0] llr_file, exp_file;
    integer nf, f, i, fd_l, fd_e, code, tmp, errors, cycles, tot_err, bad_frames, tot_iters, conv_frames, last_cycles;
    reg [N-1:0] expected;
    initial begin
        if (!$value$plusargs("LLR=%s", llr_file)) llr_file = "sim/par_llr.txt";
        if (!$value$plusargs("EXP=%s", exp_file)) exp_file = "sim/par_exp.txt";
        if (!$value$plusargs("NF=%d", nf)) nf = 1;
        fd_l = $fopen(llr_file, "r"); fd_e = $fopen(exp_file, "r");
        if (fd_l == 0 || fd_e == 0) begin $display("ERROR: cannot open vector files"); $finish; end
        tot_err = 0; bad_frames = 0; tot_iters = 0; conv_frames = 0;
        for (f = 0; f < nf; f = f + 1) begin
            for (i = 0; i < N; i = i + 1) begin
                code = $fscanf(fd_l, "%d", tmp); channel_flat[i*DW +: DW] = tmp[DW-1:0];
                code = $fscanf(fd_e, "%d", tmp); expected[i] = tmp[0];
            end
            rst_n = 0; repeat (3) @(posedge clk); rst_n = 1; @(posedge clk);
            start = 1; @(posedge clk); start = 0;
            cycles = 0;
            while (!ready && cycles < 3000) begin @(posedge clk); cycles = cycles + 1; end
            if (!ready) begin $display("FAIL: timeout on frame %0d", f); $finish; end
            errors = 0;
            for (i = 0; i < N; i = i + 1) if (decoded_bits[i] !== expected[i]) errors = errors + 1;
            $display("F %0d %0d %0d %0d", f, iters_used, converged, errors);
            tot_err = tot_err + errors; if (errors != 0) bad_frames = bad_frames + 1;
            tot_iters = tot_iters + iters_used; conv_frames = conv_frames + converged;
            last_cycles = cycles;
        end
        $display("SUMMARY frames=%0d frame_errors=%0d bit_errors=%0d converged=%0d avg_iters=%0d.%02d last_frame_cycles=%0d",
                 nf, bad_frames, tot_err, conv_frames, tot_iters / nf, (tot_iters * 100 / nf) % 100, last_cycles);
        $finish;
    end
endmodule
