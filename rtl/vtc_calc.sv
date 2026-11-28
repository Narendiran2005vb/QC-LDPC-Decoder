// vtc_calc.v
// Implements the VTC calculation block (paper eq. 5): VTC_n = APP_n - CTV_n
// for n = 1..d_r (the variable nodes connected to the check-node row
// currently being processed).
//
// This is the "single-lane" version: it handles one check-node row's worth
// of connections (up to MAX_DR variable nodes) per call, matching
// check_node_unit.v. Unused lanes (row weight < MAX_DR) are don't-care on
// the output; the caller should not consume them (mirrors how
// check_node_unit.v's unused lanes are padded with MAX_POS on the input
// side instead, since VTC lanes here are genuine per-row connections, not
// padding).
//
// Saturating subtraction is used to keep results within the fixed-point
// range DWIDTH allows, since APP values accumulate contributions from
// multiple check nodes over several iterations and can grow in magnitude.

module vtc_calc #(
    parameter DWIDTH = 8,
    parameter MAX_DR = 8
) (
    input  wire signed [DWIDTH-1:0] app_in [0:MAX_DR-1],
    input  wire signed [DWIDTH-1:0] ctv_in [0:MAX_DR-1],
    output reg  signed [DWIDTH-1:0] vtc_out[0:MAX_DR-1]
);

    localparam signed [DWIDTH:0] SAT_MAX = {2'b00, {(DWIDTH-1){1'b1}}}; //  2^(DWIDTH-1)-1, extra bit for headroom
    localparam signed [DWIDTH:0] SAT_MIN = -SAT_MAX;   // symmetric: -127..+127, so |VTC| always fits DWIDTH-1 bits

    integer i;
    reg signed [DWIDTH:0] diff_wide; // one extra bit so the subtraction itself cannot overflow
    reg pos_sat, neg_sat;

    // Saturate to the symmetric range -(2^(W-1)-1) .. +(2^(W-1)-1), detected from the top bits only:
    //   diff > MAX  <=>  sign bit 0 and bit W-1 set;   diff < -MAX  <=>  sign bit 1 and (bit W-1 clear or low bits all zero)
    always @(*) begin
        for (i = 0; i < MAX_DR; i = i + 1) begin
            diff_wide = $signed({app_in[i][DWIDTH-1], app_in[i]}) - $signed({ctv_in[i][DWIDTH-1], ctv_in[i]});
            pos_sat = ~diff_wide[DWIDTH] &  diff_wide[DWIDTH-1];
            neg_sat =  diff_wide[DWIDTH] & (~diff_wide[DWIDTH-1] | (diff_wide[DWIDTH-2:0] == {(DWIDTH-1){1'b0}}));
            if (pos_sat)      vtc_out[i] = SAT_MAX[DWIDTH-1:0];
            else if (neg_sat) vtc_out[i] = SAT_MIN[DWIDTH-1:0];
            else              vtc_out[i] = diff_wide[DWIDTH-1:0];
        end
    end

endmodule
