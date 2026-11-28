`timescale 1ns/1ps

module tb_vtc_calc;

    localparam DWIDTH = 8;
    localparam MAX_DR = 8;
    localparam signed [DWIDTH-1:0] MAXV = {1'b0, {(DWIDTH-1){1'b1}}}; //  127
    localparam signed [DWIDTH-1:0] MINV = {1'b1, {(DWIDTH-1){1'b0}}}; // -128

    reg  signed [DWIDTH-1:0] app_in [0:MAX_DR-1];
    reg  signed [DWIDTH-1:0] ctv_in [0:MAX_DR-1];
    wire signed [DWIDTH-1:0] vtc_out[0:MAX_DR-1];
    reg  signed [DWIDTH-1:0] ref_out[0:MAX_DR-1];

    integer i, t, errors, tests;
    integer diff;

        wire [(DWIDTH-1+1)*((MAX_DR-1)+1)-1:0] adapt_dut_app_in;
    genvar gen_adapt_dut_app_in;
    generate for (gen_adapt_dut_app_in=0; gen_adapt_dut_app_in<(MAX_DR-1)+1; gen_adapt_dut_app_in=gen_adapt_dut_app_in+1) begin : bridge_adapt_dut_app_in
        assign adapt_dut_app_in[gen_adapt_dut_app_in*(DWIDTH-1+1) +: (DWIDTH-1+1)] = app_in[gen_adapt_dut_app_in];
    end endgenerate
    wire [(DWIDTH-1+1)*((MAX_DR-1)+1)-1:0] adapt_dut_ctv_in;
    genvar gen_adapt_dut_ctv_in;
    generate for (gen_adapt_dut_ctv_in=0; gen_adapt_dut_ctv_in<(MAX_DR-1)+1; gen_adapt_dut_ctv_in=gen_adapt_dut_ctv_in+1) begin : bridge_adapt_dut_ctv_in
        assign adapt_dut_ctv_in[gen_adapt_dut_ctv_in*(DWIDTH-1+1) +: (DWIDTH-1+1)] = ctv_in[gen_adapt_dut_ctv_in];
    end endgenerate
    wire [(DWIDTH-1+1)*((MAX_DR-1)+1)-1:0] adapt_dut_vtc_out;
    genvar gen_adapt_dut_vtc_out;
    generate for (gen_adapt_dut_vtc_out=0; gen_adapt_dut_vtc_out<(MAX_DR-1)+1; gen_adapt_dut_vtc_out=gen_adapt_dut_vtc_out+1) begin : bridge_adapt_dut_vtc_out
        assign vtc_out[gen_adapt_dut_vtc_out] = adapt_dut_vtc_out[gen_adapt_dut_vtc_out*(DWIDTH-1+1) +: (DWIDTH-1+1)];
    end endgenerate
vtc_calc #(.DWIDTH(DWIDTH), .MAX_DR(MAX_DR)) dut (
        .app_in_flat(adapt_dut_app_in),
        .ctv_in_flat(adapt_dut_ctv_in),
        .vtc_out_flat(adapt_dut_vtc_out)
    );

    task compute_reference;
        integer n;
        begin
            for (n = 0; n < MAX_DR; n = n + 1) begin
                diff = app_in[n] - ctv_in[n]; // plain 32-bit Verilog integer math, no wraparound
                if (diff > MAXV) ref_out[n] = MAXV;
                else if (diff < -MAXV) ref_out[n] = -MAXV;
                else ref_out[n] = diff[DWIDTH-1:0];
            end
        end
    endtask

    task run_case(input integer verbose);
        integer n;
        begin
            tests = tests + 1;
            #1;
            compute_reference;
            #1;
            for (n = 0; n < MAX_DR; n = n + 1) begin
                if (vtc_out[n] !== ref_out[n]) begin
                    errors = errors + 1;
                    $display("MISMATCH test=%0d lane=%0d app=%0d ctv=%0d dut=%0d ref=%0d",
                              tests, n, app_in[n], ctv_in[n], vtc_out[n], ref_out[n]);
                end
            end
            if (verbose) begin
                $write("  app:"); for (n=0;n<MAX_DR;n=n+1) $write(" %0d", app_in[n]);
                $write(" | ctv:"); for (n=0;n<MAX_DR;n=n+1) $write(" %0d", ctv_in[n]);
                $write(" | vtc:"); for (n=0;n<MAX_DR;n=n+1) $write(" %0d", vtc_out[n]);
                $display("");
            end
        end
    endtask

    initial begin
        errors = 0; tests = 0;

        // Directed: normal in-range subtraction
        for (i=0;i<8;i=i+1) begin app_in[i] = 10 + i; ctv_in[i] = -5 + i; end
        run_case(1);

        // Directed: saturate positive (app=127, ctv=-128 -> would be 255, clamp to 127)
        for (i=0;i<8;i=i+1) begin app_in[i] = MAXV; ctv_in[i] = MINV; end
        run_case(1);

        // Directed: saturate negative (app=-128, ctv=127 -> would be -255, clamp to -127, symmetric)
        for (i=0;i<8;i=i+1) begin app_in[i] = MINV; ctv_in[i] = MAXV; end
        run_case(1);

        // Directed: all zeros
        for (i=0;i<8;i=i+1) begin app_in[i] = 0; ctv_in[i] = 0; end
        run_case(1);

        // Random regression, 1000 cases across the full signed range
        for (t = 0; t < 1000; t = t + 1) begin
            for (i = 0; i < 8; i = i + 1) begin
                app_in[i] = $random % 128;
                ctv_in[i] = $random % 128;
            end
            run_case(0);
        end

        if (errors == 0)
            $display("\nPASS: all %0d tests matched the reference model.", tests);
        else
            $display("\nFAIL: %0d/%0d tests had mismatches.", errors, tests);

        $finish;
    end

endmodule
