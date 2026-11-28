`timescale 1ns/1ps
// System-level testbench: loads a quantized LLR vector + expected codeword,
// runs the decoder, reports convergence / iterations / cycles / bit errors.
// Override files with:  vvp sim/tb_top.vvp +LLR=<file> +EXP=<file>
module tb_ldpc_decoder_top;
    localparam DWIDTH = 8;
    localparam N      = 648;
    reg clk, rst_n, start;
    reg signed [DWIDTH-1:0] channel_llr [0:N-1];
    wire ready, converged;
    wire [3:0] iters_used;
    wire decoded_bits [0:N-1];
    reg [1023:0] llr_file, exp_file;

        wire [(DWIDTH-1+1)*((N-1)+1)-1:0] adapt_dut_channel_llr;
    genvar gen_adapt_dut_channel_llr;
    generate for (gen_adapt_dut_channel_llr=0; gen_adapt_dut_channel_llr<(N-1)+1; gen_adapt_dut_channel_llr=gen_adapt_dut_channel_llr+1) begin : bridge_adapt_dut_channel_llr
        assign adapt_dut_channel_llr[gen_adapt_dut_channel_llr*(DWIDTH-1+1) +: (DWIDTH-1+1)] = channel_llr[gen_adapt_dut_channel_llr];
    end endgenerate
    wire [1*((N-1)+1)-1:0] adapt_dut_decoded_bits;
    genvar gen_adapt_dut_decoded_bits;
    generate for (gen_adapt_dut_decoded_bits=0; gen_adapt_dut_decoded_bits<(N-1)+1; gen_adapt_dut_decoded_bits=gen_adapt_dut_decoded_bits+1) begin : bridge_adapt_dut_decoded_bits
        assign decoded_bits[gen_adapt_dut_decoded_bits] = adapt_dut_decoded_bits[gen_adapt_dut_decoded_bits*1 +: 1];
    end endgenerate
ldpc_decoder_top dut (.clk(clk), .rst_n(rst_n), .start(start), .channel_llr_flat(adapt_dut_channel_llr),
        .ready(ready), .converged(converged), .iters_used(iters_used), .decoded_bits_flat(adapt_dut_decoded_bits));

    initial clk = 0;
    always #5 clk = ~clk;

    integer fd, code, i, errors, tmp, cycles;
    reg expected [0:N-1];

    initial begin
        if (!$value$plusargs("LLR=%s", llr_file)) llr_file = "sim/tb_llr_in.txt";
        if (!$value$plusargs("EXP=%s", exp_file)) exp_file = "sim/tb_expected_bits.txt";
        fd = $fopen(llr_file, "r");
        if (fd == 0) begin $display("ERROR: cannot open %0s", llr_file); $finish; end
        for (i = 0; i < N; i = i + 1) begin code = $fscanf(fd, "%d", tmp); channel_llr[i] = tmp; end
        $fclose(fd);
        fd = $fopen(exp_file, "r");
        if (fd == 0) begin $display("ERROR: cannot open %0s", exp_file); $finish; end
        for (i = 0; i < N; i = i + 1) begin code = $fscanf(fd, "%d", tmp); expected[i] = tmp[0]; end
        $fclose(fd);

        rst_n = 0; start = 0;
        #22 rst_n = 1;
        #20 start = 1;
        #10 start = 0;
        cycles = 0;
        while (!ready && cycles < 200000) begin @(posedge clk); cycles = cycles + 1; end
        if (!ready) begin $display("FAIL: timeout, ready never asserted"); $finish; end

        errors = 0;
        for (i = 0; i < N; i = i + 1) if (decoded_bits[i] !== expected[i]) errors = errors + 1;
        $display("converged=%0d iterations=%0d cycles=%0d bit_errors_vs_expected=%0d",
                  converged, iters_used, cycles, errors);
        if (errors == 0 && converged) $display("PASS"); else $display("FAIL");
        $finish;
    end
endmodule
