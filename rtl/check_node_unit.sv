// check_node_unit.v
// Min/submin calculation + sign insertion (paper Fig. 2 / Fig. 3), written as a TOURNAMENT TREE:
//   8 magnitudes -> 4 pairs -> 2 quads -> 1 octet, each node keeping (smallest, second smallest).
// Depth is 3 merge stages instead of the 17 chained comparisons a sequential min/min2 loop produces
// (measured in Vivado: that chain was 42 ns of a 65 ns critical path).
//
// For check node m the min-sum CTV for lane n is  r_n = (prod of the OTHER signs) * alpha * (min of the OTHER |q|):
//  - the lane whose magnitude equals min1 outputs min2, every other lane outputs min1. If min1 occurs twice,
//    min2 == min1 (second smallest counting multiplicity), so both lanes correctly output min1 -- no argmin
//    index is needed and tie-breaking cannot change the result;
//  - sign for lane n = (XOR of all signs) XOR (its own sign).
// Unused lanes (row weight < 8) must be driven with the maximum positive value by the caller.
// Written for MAX_DR = 8 (the maximum row weight of the 802.11n code).
module check_node_unit #(
    parameter DWIDTH    = 8,        // signed fixed-point width of VTC/CTV values
    parameter MAX_DR    = 8,        // must be 8
    parameter ALPHA_SEL = 0         // 0: alpha = 1 ; 1: alpha = 0.75 (m - (m >> 2), shift and subtract only)
) (
    input  wire                          alpha_en,     // unused, kept for interface compatibility
    input  wire signed [DWIDTH-1:0]      vtc_in  [0:MAX_DR-1],
    output reg  signed [DWIDTH-1:0]      ctv_out [0:MAX_DR-1]
);
    localparam MW = DWIDTH - 1;                          // magnitude width
    localparam [MW-1:0] MAXM = {MW{1'b1}};

    function [MW-1:0] fmin(input [MW-1:0] a, input [MW-1:0] b);
        fmin = (a < b) ? a : b;
    endfunction
    // second smallest of the union of two groups (m = group minimum, s = group second minimum)
    function [MW-1:0] fsec(input [MW-1:0] m1, input [MW-1:0] s1, input [MW-1:0] m2, input [MW-1:0] s2);
        fsec = (m1 <= m2) ? fmin(m2, s1) : fmin(m1, s2);
    endfunction

    reg  [MW-1:0] abs_val [0:7];
    reg           sign_bit[0:7];
    reg           global_xor;
    reg  [MW-1:0] a_m [0:3], a_s [0:3];                  // after stage 1 (pairs)
    reg  [MW-1:0] b_m [0:1], b_s [0:1];                  // after stage 2 (quads)
    reg  [MW-1:0] min1_val, min2_val, out1_val, out2_val, mag;
    integer i;

    always @(*) begin
        // ---- ABS: magnitude and sign of every lane ----
        global_xor = 1'b0;
        for (i = 0; i < 8; i = i + 1) begin
            sign_bit[i] = vtc_in[i][DWIDTH-1];
            abs_val[i]  = sign_bit[i] ? (~vtc_in[i][DWIDTH-2:0] + 1'b1) : vtc_in[i][DWIDTH-2:0];
            global_xor  = global_xor ^ sign_bit[i];
        end
        // ---- stage 1: pairs (a leaf's second minimum is "infinity", so the pair's second is simply the larger) ----
        for (i = 0; i < 4; i = i + 1) begin
            a_m[i] = fmin(abs_val[2*i], abs_val[2*i+1]);
            a_s[i] = (abs_val[2*i] <= abs_val[2*i+1]) ? abs_val[2*i+1] : abs_val[2*i];
        end
        // ---- stage 2: quads ----
        for (i = 0; i < 2; i = i + 1) begin
            b_m[i] = fmin(a_m[2*i], a_m[2*i+1]);
            b_s[i] = fsec(a_m[2*i], a_s[2*i], a_m[2*i+1], a_s[2*i+1]);
        end
        // ---- stage 3: all eight ----
        min1_val = fmin(b_m[0], b_m[1]);
        min2_val = fsec(b_m[0], b_s[0], b_m[1], b_s[1]);

        // ---- optional normalization, then sign insertion / output select ----
        out1_val = (ALPHA_SEL == 1) ? (min1_val - (min1_val >> 2)) : min1_val;
        out2_val = (ALPHA_SEL == 1) ? (min2_val - (min2_val >> 2)) : min2_val;
        for (i = 0; i < 8; i = i + 1) begin
            mag = (abs_val[i] == min1_val) ? out2_val : out1_val;
            ctv_out[i] = (global_xor ^ sign_bit[i]) ? -$signed({1'b0, mag}) : $signed({1'b0, mag});
        end
    end
endmodule
