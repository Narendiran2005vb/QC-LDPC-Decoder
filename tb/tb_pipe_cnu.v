`timescale 1ns/1ps
// pipe_cnu against the existing, verified arithmetic (lane_core): same inputs, results compared after the pipeline delay.
// One new vector every clock (so the pipeline is full), 20000 vectors, mixed ranges incl. ties and +-127 extremes, weight 7 and 8 rows.
module tb_pipe_cnu;
    reg clk = 0; always #5 clk = ~clk;
    reg  signed [7:0] a [0:7], c [0:7];
    reg  [3:0] rw;
    reg  [7:0] lv;
    wire signed [7:0] cn_ref [0:7], an_ref [0:7];
    reg  [8*8-1:0] a_flat, c_flat;
    // reference
        wire [(8-1+1)*((MAX_DR-1)+1)-1:0] adapt_refm_app_in;
    genvar gen_adapt_refm_app_in;
    generate for (gen_adapt_refm_app_in=0; gen_adapt_refm_app_in<(MAX_DR-1)+1; gen_adapt_refm_app_in=gen_adapt_refm_app_in+1) begin : bridge_adapt_refm_app_in
        assign adapt_refm_app_in[gen_adapt_refm_app_in*(8-1+1) +: (8-1+1)] = a[gen_adapt_refm_app_in];
    end endgenerate
    wire [(8-1+1)*((MAX_DR-1)+1)-1:0] adapt_refm_ctv_old;
    genvar gen_adapt_refm_ctv_old;
    generate for (gen_adapt_refm_ctv_old=0; gen_adapt_refm_ctv_old<(MAX_DR-1)+1; gen_adapt_refm_ctv_old=gen_adapt_refm_ctv_old+1) begin : bridge_adapt_refm_ctv_old
        assign adapt_refm_ctv_old[gen_adapt_refm_ctv_old*(8-1+1) +: (8-1+1)] = c[gen_adapt_refm_ctv_old];
    end endgenerate
    wire [(8-1+1)*((MAX_DR-1)+1)-1:0] adapt_refm_ctv_new_sat;
    genvar gen_adapt_refm_ctv_new_sat;
    generate for (gen_adapt_refm_ctv_new_sat=0; gen_adapt_refm_ctv_new_sat<(MAX_DR-1)+1; gen_adapt_refm_ctv_new_sat=gen_adapt_refm_ctv_new_sat+1) begin : bridge_adapt_refm_ctv_new_sat
        assign cn_ref[gen_adapt_refm_ctv_new_sat] = adapt_refm_ctv_new_sat[gen_adapt_refm_ctv_new_sat*(8-1+1) +: (8-1+1)];
    end endgenerate
    wire [(8-1+1)*((MAX_DR-1)+1)-1:0] adapt_refm_app_new;
    genvar gen_adapt_refm_app_new;
    generate for (gen_adapt_refm_app_new=0; gen_adapt_refm_app_new<(MAX_DR-1)+1; gen_adapt_refm_app_new=gen_adapt_refm_app_new+1) begin : bridge_adapt_refm_app_new
        assign an_ref[gen_adapt_refm_app_new] = adapt_refm_app_new[gen_adapt_refm_app_new*(8-1+1) +: (8-1+1)];
    end endgenerate
lane_core #(.DW(8), .MAX_DR(8), .MSG_MAX(31), .ALPHA_SEL(1)) refm (.app_in_flat(adapt_refm_app_in), .ctv_old_flat(adapt_refm_ctv_old), .row_weight(rw), .ctv_new_sat_flat(adapt_refm_ctv_new_sat), .app_new_flat(adapt_refm_app_new));
    // device under test fed through input registers (as the parent does)
    reg [8*8-1:0] a_r, c_r; reg [7:0] lv_r;
    wire par_r; wire [63:0] ctv_new_r; wire [55:0] delta_r;
    pipe_cnu #(.DW(8)) dut (.clk(clk), .zero(1'b0), .a_in(a_r), .c_in(c_r), .lv(lv_r), .par_r(par_r), .ctv_new_r(ctv_new_r), .delta_r(delta_r));
    // histories of the reference results
    reg [63:0] ref_c [0:63]; reg [55:0] ref_d [0:63]; reg ref_par [0:63];
    integer t, k, errors, mode, r, n;
    reg [63:0] tmpc; reg [55:0] tmpd; reg signed [8:0] dd; reg pp;
    initial begin
        errors = 0;
        for (t = 0; t < 20040; t = t + 1) begin
            mode = t % 4;
            rw = (t % 3 == 0) ? 7 : 8;
            for (k = 0; k < 8; k = k + 1) begin
                r = $random;
                case (mode)
                    0: begin a[k] = r % 120;        c[k] = ($random) % 32; end
                    1: begin a[k] = (r % 3);        c[k] = ($random) % 3;  end
                    2: begin a[k] = (r & 1) ? 127 : -127; c[k] = (r & 2) ? 31 : -31; end
                    3: begin a[k] = r % 60;         c[k] = ($random) % 31; end
                endcase
            end
            lv = (rw == 7) ? 8'h7F : 8'hFF;
            #1;                                    // reference settles
            tmpc = 0; tmpd = 0; pp = 0;
            for (k = 0; k < 8; k = k + 1) begin
                tmpc[k*8 +: 8] = cn_ref[k];
                dd = $signed({cn_ref[k][7], cn_ref[k]}) - $signed({c[k][7], c[k]});
                tmpd[k*7 +: 7] = dd[6:0];
                pp = pp ^ (lv[k] & (a[k] <= 0));
            end
            ref_c[t % 64] = tmpc; ref_d[t % 64] = tmpd; ref_par[t % 64] = pp;
            @(posedge clk);                         // vector t is captured into the input registers at this edge
            for (k = 0; k < 8; k = k + 1) begin a_r[k*8 +: 8] <= a[k]; c_r[k*8 +: 8] <= c[k]; end
            lv_r <= lv;
            // vector (t-11) results must be at the outputs now (a_r valid in cycle t+1; ctv_new valid t+10 after that, delta t+11)
            #2;
            n = t - 12;
            if (n >= 0) begin
                if (delta_r !== ref_d[n % 64]) begin errors = errors + 1; if (errors < 5) $display("DELTA mismatch vec %0d: dut=%h ref=%h", n, delta_r, ref_d[n % 64]); end
            end
            n = t - 11;
            if (n >= 0) begin
                if (ctv_new_r !== ref_c[n % 64]) begin errors = errors + 1; if (errors < 5) $display("CTV mismatch vec %0d: dut=%h ref=%h", n, ctv_new_r, ref_c[n % 64]); end
            end
            n = t - 2;
            if (n >= 0) begin
                if (par_r !== ref_par[n % 64]) begin errors = errors + 1; if (errors < 5) $display("PARITY mismatch vec %0d", n); end
            end
        end
        if (errors == 0) $display("PASS: pipe_cnu == lane_core arithmetic on 20000 vectors (ctv_new, delta, parity), full pipeline");
        else $display("FAIL: %0d mismatches", errors);
        $finish;
    end
endmodule
