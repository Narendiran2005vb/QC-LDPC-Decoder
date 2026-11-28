// lane_core.v -- ONE check-node core: everything the serial decoder did per clock, as a block.
//   VTC = APP - CTV_old (eq. 5) -> mask unused lanes -> min/submin CNU (+alpha) -> clamp CTV
//   -> APP_new = VTC + CTV_new (eq. 7). The parallel decoder instantiates Z = 27 of these.
module lane_core #(
    parameter DW        = 8,
    parameter MAX_DR    = 8,
    parameter MSG_MAX   = 31,
    parameter ALPHA_SEL = 1
) (
    input  wire signed [DW-1:0] app_in  [0:MAX_DR-1],
    input  wire signed [DW-1:0] ctv_old [0:MAX_DR-1],
    input  wire        [3:0]    row_weight,
    output reg  signed [DW-1:0] ctv_new_sat [0:MAX_DR-1],
    output reg  signed [DW-1:0] app_new     [0:MAX_DR-1]
);
    localparam signed [DW-1:0] PAD_VAL = {1'b0, {(DW-1){1'b1}}};
    localparam signed [DW:0]   SAT_MAX = {2'b00, {(DW-1){1'b1}}};
    localparam signed [DW:0]   SAT_MIN = -SAT_MAX;

    wire signed [DW-1:0] vtc_out [0:MAX_DR-1];
    reg  signed [DW-1:0] vtc_masked [0:MAX_DR-1];
    wire signed [DW-1:0] ctv_new [0:MAX_DR-1];
    reg  signed [DW:0]   sum_wide;
    integer i;

    vtc_calc #(.DWIDTH(DW), .MAX_DR(MAX_DR)) vtc_blk (
        .app_in(app_in), .ctv_in(ctv_old), .vtc_out(vtc_out));

    always @(*)
        for (i = 0; i < MAX_DR; i = i + 1)
            vtc_masked[i] = (i < row_weight) ? vtc_out[i] : PAD_VAL;

    check_node_unit #(.DWIDTH(DW), .MAX_DR(MAX_DR), .ALPHA_SEL(ALPHA_SEL)) cnu (
        .alpha_en(1'b1), .vtc_in(vtc_masked), .ctv_out(ctv_new));

    always @(*)
        for (i = 0; i < MAX_DR; i = i + 1) begin
            if (ctv_new[i] > MSG_MAX)       ctv_new_sat[i] = MSG_MAX;
            else if (ctv_new[i] < -MSG_MAX) ctv_new_sat[i] = -MSG_MAX;
            else                            ctv_new_sat[i] = ctv_new[i];
            sum_wide = $signed({vtc_out[i][DW-1], vtc_out[i]}) +
                       $signed({ctv_new_sat[i][DW-1], ctv_new_sat[i]});
            // symmetric saturation from the top bits (same rule as vtc_calc)
            if (~sum_wide[DW] & sum_wide[DW-1])
                app_new[i] = SAT_MAX[DW-1:0];
            else if (sum_wide[DW] & (~sum_wide[DW-1] | (sum_wide[DW-2:0] == {(DW-1){1'b0}})))
                app_new[i] = SAT_MIN[DW-1:0];
            else
                app_new[i] = sum_wide[DW-1:0];
        end
endmodule
