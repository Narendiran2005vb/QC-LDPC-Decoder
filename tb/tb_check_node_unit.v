`timescale 1ns/1ps

module tb_check_node_unit;

    localparam DWIDTH = 8;
    localparam MAX_DR = 8;
    localparam signed [DWIDTH-1:0] MAX_POS = {1'b0, {(DWIDTH-1){1'b1}}};

    reg  signed [DWIDTH-1:0] vtc_in  [0:MAX_DR-1];
    wire signed [DWIDTH-1:0] ctv_out [0:MAX_DR-1];
    reg  signed [DWIDTH-1:0] ref_out [0:MAX_DR-1];
    wire signed [DWIDTH-1:0] ctv_out75 [0:MAX_DR-1];   // alpha = 0.75 instance
    integer m75, e75;

    integer i, j, t, errors, tests;

        wire [(DWIDTH-1+1)*((MAX_DR-1)+1)-1:0] adapt_dut_vtc_in;
    genvar gen_adapt_dut_vtc_in;
    generate for (gen_adapt_dut_vtc_in=0; gen_adapt_dut_vtc_in<(MAX_DR-1)+1; gen_adapt_dut_vtc_in=gen_adapt_dut_vtc_in+1) begin : bridge_adapt_dut_vtc_in
        assign adapt_dut_vtc_in[gen_adapt_dut_vtc_in*(DWIDTH-1+1) +: (DWIDTH-1+1)] = vtc_in[gen_adapt_dut_vtc_in];
    end endgenerate
    wire [(DWIDTH-1+1)*((MAX_DR-1)+1)-1:0] adapt_dut_ctv_out;
    genvar gen_adapt_dut_ctv_out;
    generate for (gen_adapt_dut_ctv_out=0; gen_adapt_dut_ctv_out<(MAX_DR-1)+1; gen_adapt_dut_ctv_out=gen_adapt_dut_ctv_out+1) begin : bridge_adapt_dut_ctv_out
        assign ctv_out[gen_adapt_dut_ctv_out] = adapt_dut_ctv_out[gen_adapt_dut_ctv_out*(DWIDTH-1+1) +: (DWIDTH-1+1)];
    end endgenerate
check_node_unit #(.DWIDTH(DWIDTH), .MAX_DR(MAX_DR)) dut (
        .alpha_en(1'b1),
        .vtc_in_flat(adapt_dut_vtc_in),
        .ctv_out_flat(adapt_dut_ctv_out)
    );

        wire [(DWIDTH-1+1)*((MAX_DR-1)+1)-1:0] adapt_dut75_vtc_in;
    genvar gen_adapt_dut75_vtc_in;
    generate for (gen_adapt_dut75_vtc_in=0; gen_adapt_dut75_vtc_in<(MAX_DR-1)+1; gen_adapt_dut75_vtc_in=gen_adapt_dut75_vtc_in+1) begin : bridge_adapt_dut75_vtc_in
        assign adapt_dut75_vtc_in[gen_adapt_dut75_vtc_in*(DWIDTH-1+1) +: (DWIDTH-1+1)] = vtc_in[gen_adapt_dut75_vtc_in];
    end endgenerate
    wire [(DWIDTH-1+1)*((MAX_DR-1)+1)-1:0] adapt_dut75_ctv_out;
    genvar gen_adapt_dut75_ctv_out;
    generate for (gen_adapt_dut75_ctv_out=0; gen_adapt_dut75_ctv_out<(MAX_DR-1)+1; gen_adapt_dut75_ctv_out=gen_adapt_dut75_ctv_out+1) begin : bridge_adapt_dut75_ctv_out
        assign ctv_out75[gen_adapt_dut75_ctv_out] = adapt_dut75_ctv_out[gen_adapt_dut75_ctv_out*(DWIDTH-1+1) +: (DWIDTH-1+1)];
    end endgenerate
check_node_unit #(.DWIDTH(DWIDTH), .MAX_DR(MAX_DR), .ALPHA_SEL(1)) dut75 (
        .alpha_en(1'b1), .vtc_in_flat(adapt_dut75_vtc_in), .ctv_out_flat(adapt_dut75_ctv_out)
    );

    // Independent brute-force reference: for each n, r_n = (prod of signs of all
    // others) * min(|others|). O(n^2), intentionally NOT sharing code with the DUT.
    task compute_reference(input integer active_dr);
        integer n, k;
        reg signed [31:0] min_abs;
        reg sign_prod;
        reg signed [31:0] mag;
        begin
            for (n = 0; n < MAX_DR; n = n + 1) begin
                if (n >= active_dr) begin
                    ref_out[n] = 0; // don't-care lane, not checked
                end else begin
                    min_abs = {31{1'b1}}; // large
                    sign_prod = 1'b0;
                    for (k = 0; k < active_dr; k = k + 1) begin
                        if (k != n) begin
                            mag = vtc_in[k][DWIDTH-1] ? -vtc_in[k] : vtc_in[k];
                            if (mag < min_abs) min_abs = mag;
                            sign_prod = sign_prod ^ vtc_in[k][DWIDTH-1];
                        end
                    end
                    ref_out[n] = sign_prod ? -min_abs : min_abs;
                end
            end
        end
    endtask

    task run_case(input integer active_dr, input integer verbose);
        integer n;
        begin
            tests = tests + 1;
            #1;
            compute_reference(active_dr);
            #1;
            for (n = 0; n < active_dr; n = n + 1) begin
                // alpha = 0.75 reference: scale the reference magnitude, keep its sign
                m75 = (ref_out[n] < 0) ? -ref_out[n] : ref_out[n];
                m75 = m75 - (m75 >> 2);
                e75 = (ref_out[n] < 0) ? -m75 : m75;
                if (ctv_out75[n] !== e75) begin
                    errors = errors + 1;
                    $display("MISMATCH alpha=0.75 test=%0d lane=%0d dut=%0d ref=%0d", tests, n, ctv_out75[n], e75);
                end
                if (ctv_out[n] !== ref_out[n]) begin
                    errors = errors + 1;
                    $display("MISMATCH test=%0d dr=%0d lane=%0d dut=%0d ref=%0d",
                              tests, active_dr, n, ctv_out[n], ref_out[n]);
                end
            end
            if (verbose) begin
                $write("  vtc_in:"); for (n=0;n<active_dr;n=n+1) $write(" %0d", vtc_in[n]);
                $write(" | ctv_out:"); for (n=0;n<active_dr;n=n+1) $write(" %0d", ctv_out[n]);
                $display("");
            end
        end
    endtask

    initial begin
        errors = 0;
        tests = 0;

        // Directed case: row weight 8, matches the paper's Fig 2 example
        vtc_in[0]=8'sd5;  vtc_in[1]=-8'sd3; vtc_in[2]=8'sd7; vtc_in[3]=-8'sd1;
        vtc_in[4]=8'sd2;  vtc_in[5]=8'sd9;  vtc_in[6]=-8'sd4; vtc_in[7]=8'sd6;
        run_case(8, 1);

        // Directed case: row weight 7 (this code's matrix uses row weights 7 and 8)
        // unused lane 7 padded with MAX_POS per the paper's convention
        vtc_in[0]=-8'sd2; vtc_in[1]=8'sd10; vtc_in[2]=-8'sd6; vtc_in[3]=8'sd3;
        vtc_in[4]=8'sd1;  vtc_in[5]=-8'sd8; vtc_in[6]=8'sd4;  vtc_in[7]=MAX_POS;
        run_case(7, 1);

        // Directed case: two equal minima (tie-breaking must still be consistent)
        vtc_in[0]=8'sd3; vtc_in[1]=-8'sd3; vtc_in[2]=8'sd5; vtc_in[3]=8'sd5;
        vtc_in[4]=-8'sd1; vtc_in[5]=8'sd1; vtc_in[6]=8'sd2; vtc_in[7]=-8'sd2;
        run_case(8, 1);

        // Directed case: all zeros
        for (i=0;i<8;i=i+1) vtc_in[i] = 0;
        run_case(8, 1);

        // Random regression: 500 cases at row weight 8 and 7
        for (t = 0; t < 500; t = t + 1) begin
            for (i = 0; i < 8; i = i + 1)
                vtc_in[i] = $random % 64; // keep within +-63 to avoid -128 corner case issues
            run_case(8, 0);
        end
        for (t = 0; t < 500; t = t + 1) begin
            for (i = 0; i < 7; i = i + 1)
                vtc_in[i] = $random % 64;
            vtc_in[7] = MAX_POS;
            run_case(7, 0);
        end

        if (errors == 0)
            $display("\nPASS: all %0d tests matched the reference model.", tests);
        else
            $display("\nFAIL: %0d/%0d tests had mismatches.", errors, tests);

        $finish;
    end

endmodule
