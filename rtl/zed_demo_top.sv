
module zed_demo_top #(
    parameter PIPE     = 1,         
    parameter USE_MMCM = 1,         
    parameter CLK_DIV  = 7,         // MMCM VCO is 1000 MHz: 5 -> 200 MHz (pipelined); use 40 -> 25 MHz with PIPE = 0
    parameter DEBOUNCE = 1000000    
) (
    input  wire       GCLK,         // 100 MHz, pin Y9
    input  wire       BTNC,
    input  wire       BTNR,
    input  wire [7:0] SW,
    output wire [7:0] LED
);
    // ---------------- clock ----------------
    wire clk, locked;
    generate
        if (USE_MMCM) begin : g_mmcm
            wire clkfb, clkfb_b, clk0, lk;
            MMCME2_BASE #(.BANDWIDTH("OPTIMIZED"), .DIVCLK_DIVIDE(1), .CLKFBOUT_MULT_F(10.0),
                          .CLKIN1_PERIOD(10.0), .CLKOUT0_DIVIDE_F(CLK_DIV)) mmcm (
                .CLKIN1(GCLK), .CLKFBIN(clkfb_b), .CLKFBOUT(clkfb), .CLKOUT0(clk0), .LOCKED(lk),
                .PWRDWN(1'b0), .RST(1'b0));
            BUFG bfb (.I(clkfb), .O(clkfb_b));
            BUFG bo  (.I(clk0),  .O(clk));
            assign locked = lk;
        end else begin : g_bypass
            assign clk = GCLK;
            assign locked = 1'b1;
        end
    endgenerate

    // reset: asserted by BTNR or until the clock is stable, released synchronously
    wire rst_raw_n = locked & ~BTNR;
    reg [1:0] rst_pipe = 2'b00;
    always @(posedge clk or negedge rst_raw_n)
        if (!rst_raw_n) rst_pipe <= 2'b00; else rst_pipe <= {rst_pipe[0], 1'b1};
    wire rst_n = rst_pipe[1];

    // ---------------- button debounce ----------------
    reg [1:0]  bsync = 2'b00;
    reg        bstate = 1'b0, bprev = 1'b0;
    reg [19:0] bcnt = 20'd0;
    always @(posedge clk) begin
        bsync <= {bsync[0], BTNC};
        if (bsync[1] == bstate) bcnt <= 20'd0;
        else if (bcnt == DEBOUNCE - 1) begin bstate <= bsync[1]; bcnt <= 20'd0; end
        else bcnt <= bcnt + 20'd1;
        bprev <= bstate;
    end
    wire press = bstate & ~bprev;

    // ---------------- ROM + decoder core ----------------
    reg  [7:0]   rom_addr = 8'd0;
    wire [215:0] llr_q;
    wire [26:0]  exp_q;
    demo_rom rom (.clk(clk), .addr(rom_addr), .llr_q(llr_q), .exp_q(exp_q));

    reg        ld_v1 = 0, ld_v2 = 0, ld_v3 = 0, start_r = 0;
    reg [4:0]  ld_i1 = 0, ld_i2 = 0, ld_i3 = 0, out_blk = 0;
    wire       ready, converged;
    wire [4:0] iters_used;
    wire [26:0] out_bits;
    generate
        if (PIPE) begin : g_pipe
            ldpc_pipe_core core (.clk(clk), .rst_n(rst_n), .ld_en(ld_v3), .ld_blk(ld_i3), .ld_data(llr_q),
                                 .start(start_r), .ready(ready), .converged(converged), .iters_used(iters_used),
                                 .out_blk(out_blk), .out_bits(out_bits));
        end else begin : g_layered
            wire [3:0] it4;
            wire [26:0] ob_raw;
            reg  [26:0] ob_q = 27'd0;
            ldpc_core_zed core (.clk(clk), .rst_n(rst_n), .ld_en(ld_v3), .ld_blk(ld_i3), .ld_data(llr_q),
                                .start(start_r), .ready(ready), .converged(converged), .iters_used(it4),
                                .out_blk(out_blk), .out_bits(ob_raw));
            always @(posedge clk) ob_q <= ob_raw;          // same latency as the pipelined core's registered read-back
            assign out_bits = ob_q;
            assign iters_used = {1'b0, it4};
        end
    endgenerate

    // ---------------- sequencer ----------------
    localparam W_IDLE = 2'd0, W_LOAD = 2'd1, W_RUN = 2'd2, W_SCAN = 2'd3;
    reg [1:0]  wst = W_IDLE;
    reg [5:0]  cnt = 6'd0;
    reg [7:0]  base = 8'd0;
    reg        done = 1'b0, conv_l = 1'b0, sc_v1 = 1'b0;
    reg [5:0]  scd = 6'd0;           // scd[i] is valid i+1 clocks after sc_v1
    reg [4:0]  iters_l = 5'd0;
    reg [9:0]  err_cnt = 10'd0;
    // Compare pipeline (every stage is shallow so the wrapper never limits the 200 MHz clock):
    //   ob_d = decoded block, exp_q = transmitted block (both valid 2 clocks after the address / block select)
    //   xr = XOR | c0..c4 = bit counts of 6-bit groups | sa, sb = pair sums | ssum = block error count | err_cnt += ssum
    reg [26:0] ob_d = 27'd0, xr = 27'd0;
    reg [2:0]  c0 = 3'd0, c1 = 3'd0, c2 = 3'd0, c3 = 3'd0;
    reg [1:0]  c4 = 2'd0;
    reg [3:0]  sa = 4'd0, sb = 4'd0;
    reg [1:0]  sc = 2'd0;
    reg [4:0]  ssum = 5'd0;

    function [2:0] pc6(input [5:0] v);                  // number of ones in 6 bits: one LUT6 per output bit
        integer i;
        begin pc6 = 3'd0; for (i = 0; i < 6; i = i + 1) pc6 = pc6 + {2'b00, v[i]}; end
    endfunction

    always @(posedge clk) begin
        // The ROM answers 2 clocks after the address (case-ROM register + output register), so both the load path and
        // the compare path are 3 stages deep: address at stage 1, ROM data valid when the stage-3 flag is set.
        ob_d  <= out_bits;                                  // registered read-back: block k arrives 2 clocks after out_blk, with exp_q
        ld_v2 <= ld_v1; ld_i2 <= ld_i1; ld_v3 <= ld_v2; ld_i3 <= ld_i2;
        scd <= {scd[4:0], sc_v1};
        xr  <= ob_d ^ exp_q;
        c0 <= pc6(xr[5:0]);   c1 <= pc6(xr[11:6]);  c2 <= pc6(xr[17:12]);  c3 <= pc6(xr[23:18]);
        c4 <= {1'b0, xr[24]} + {1'b0, xr[25]} + {1'b0, xr[26]};
        sa <= {1'b0, c0} + {1'b0, c1};  sb <= {1'b0, c2} + {1'b0, c3};  sc <= c4;
        ssum <= {1'b0, sa} + {1'b0, sb} + {3'b000, sc};
        if (scd[5]) err_cnt <= err_cnt + {5'b00000, ssum};
        if (!rst_n) begin
            wst <= W_IDLE; cnt <= 6'd0; done <= 1'b0; start_r <= 1'b0; ld_v1 <= 1'b0; sc_v1 <= 1'b0; err_cnt <= 10'd0;
        end else case (wst)
            W_IDLE: if (press) begin
                base <= {SW[2:0], 4'b0000} + {1'b0, SW[2:0], 3'b000};      // frame * 24
                done <= 1'b0; err_cnt <= 10'd0; cnt <= 6'd0; wst <= W_LOAD;
            end
            W_LOAD: begin                   // read 24 ROM words, write them into the core (2-cycle pipeline)
                if (cnt < 24) begin rom_addr <= base + {2'b00, cnt}; ld_v1 <= 1'b1; ld_i1 <= cnt[4:0]; end
                else ld_v1 <= 1'b0;
                cnt <= cnt + 6'd1;
                if (cnt == 26) begin start_r <= 1'b1; wst <= W_RUN; end
            end
            W_RUN: if (ready) begin         // decoding finished
                conv_l <= converged; iters_l <= iters_used; start_r <= 1'b0; cnt <= 6'd0; wst <= W_SCAN;
            end
            W_SCAN: begin                   // compare the decoded blocks with the transmitted codeword
                if (cnt < 24) begin out_blk <= cnt[4:0]; rom_addr <= base + {2'b00, cnt}; sc_v1 <= 1'b1; end
                else sc_v1 <= 1'b0;
                cnt <= cnt + 6'd1;
                if (cnt == 32) begin done <= 1'b1; wst <= W_IDLE; end
            end
        endcase
    end

    wire busy = (wst != W_IDLE);
    wire pass = done && (err_cnt == 10'd0);
    wire [7:0] err8 = (err_cnt > 10'd255) ? 8'd255 : err_cnt[7:0];
    wire [3:0] it4s = (iters_l > 5'd15) ? 4'd15 : iters_l[3:0];
    assign LED = SW[7] ? err8 : (SW[6] ? {3'b000, iters_l} : {busy, done, pass, conv_l, it4s});
endmodule
