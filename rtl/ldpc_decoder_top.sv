// ldpc_decoder_top.v
// Single-lane (one check node per clock) layered min-sum QC-LDPC decoder for the
// IEEE 802.11n rate-1/2, N=648, Z=27 code (paper Fig. 1 datapath, serialized).
//   check_matrix_rom + addr_shifter -> APP addresses touched by this check node
//   app_memory / ctv_memory         -> beliefs and persistent CTV messages
//   vtc_calc                        -> VTC = APP - CTV_old            (eq. 5)
//   check_node_unit                 -> CTV_new via min/submin         (eq. 4/6)
//   APP_new = VTC + CTV_new                                           (eq. 7)
// Per iteration: PROCESS sweep over all 324 check nodes (APP updated immediately,
// i.e. layered schedule), then CHECK sweep verifying H*x = 0 on the hard decision.
module ldpc_decoder_top #(
    parameter DWIDTH   = 8,
    parameter N        = 648,
    parameter NUM_CN   = 324,
    parameter Z        = 27,
    parameter MAX_DR   = 8,
    parameter ADDR_W   = 10,
    parameter CN_W     = 9,
    parameter MAX_ITER = 10,
    parameter MSG_MAX  = 31,    // CTV message clamp (+/-); APP keeps the full DWIDTH range
    parameter ALPHA_SEL = 1     // 0: alpha = 1, 1: alpha = 0.75 (normalized min-sum)
) (
    input  wire                      clk,
    input  wire                      rst_n,
    input  wire                      start,
    input  wire signed [DWIDTH-1:0]  channel_llr [0:N-1],
    output reg                       ready,
    output reg                       converged,
    output reg  [3:0]                iters_used,
    output reg                       decoded_bits [0:N-1]
);
    localparam S_IDLE=3'd0, S_LOAD=3'd1, S_PROCESS=3'd2, S_CHECK=3'd3, S_DONE=3'd4;
    reg [2:0]      state;
    reg [CN_W-1:0] cn_cnt;
    reg [3:0]      iter_cnt;
    reg            unsatisfied;

    wire [CN_W-1:0] cn_div = cn_cnt / Z;     // constant divisor -> cheap logic in synthesis
    wire [CN_W-1:0] cn_mod = cn_cnt % Z;
    wire [3:0] m_base_w   = cn_div[3:0];
    wire [4:0] z_offset_w = cn_mod[4:0];

    // ---- check matrix lookup + address resolution ----
    wire [3:0] row_weight;
    wire [4:0] col_idx   [0:MAX_DR-1];
    wire [4:0] shift_val [0:MAX_DR-1];
    wire [ADDR_W-1:0] addr       [0:MAX_DR-1];
    wire              addr_valid [0:MAX_DR-1];
    check_matrix_rom #(.MAX_DR(MAX_DR)) rom (
        .m_base(m_base_w), .row_weight(row_weight), .col_idx(col_idx), .shift_val(shift_val));
    addr_shifter #(.MAX_DR(MAX_DR), .Z(Z), .ADDR_W(ADDR_W)) shifter (
        .z_offset(z_offset_w), .row_weight(row_weight), .col_idx(col_idx),
        .shift_val(shift_val), .addr(addr), .addr_valid(addr_valid));

    // ---- datapath signals (declared before use) ----
    reg                      app_load_en, ctv_clear_en;
    wire                     ctv_wr_en = (state == S_PROCESS);
    wire signed [DWIDTH-1:0] app_rd_data [0:MAX_DR-1];
    reg  signed [DWIDTH-1:0] app_wr_data [0:MAX_DR-1];
    reg                      app_wr_en   [0:MAX_DR-1];
    wire signed [DWIDTH-1:0] app_full    [0:N-1];
    wire signed [DWIDTH-1:0] ctv_rd_data [0:MAX_DR-1];
    wire signed [DWIDTH-1:0] ctv_new     [0:MAX_DR-1];
    reg  signed [DWIDTH-1:0] ctv_sat     [0:MAX_DR-1];
    wire signed [DWIDTH-1:0] vtc_out     [0:MAX_DR-1];
    reg  signed [DWIDTH-1:0] vtc_masked  [0:MAX_DR-1];

    app_memory #(.DWIDTH(DWIDTH), .N(N), .ADDR_W(ADDR_W)) app_mem (
        .clk(clk), .load_en(app_load_en), .load_data(channel_llr),
        .wr_addr(addr), .wr_en(app_wr_en), .wr_data(app_wr_data),
        .rd_addr(addr), .rd_data(app_rd_data), .app_out(app_full));

    ctv_memory #(.DWIDTH(DWIDTH), .NUM_CN(NUM_CN), .MAX_DR(MAX_DR), .CN_W(CN_W)) ctv_mem (
        .clk(clk), .clear_en(ctv_clear_en), .cn_addr(cn_cnt),
        .wr_en(ctv_wr_en), .wr_data(ctv_sat), .rd_data(ctv_rd_data));

    vtc_calc #(.DWIDTH(DWIDTH), .MAX_DR(MAX_DR)) vtc_blk (
        .app_in(app_rd_data), .ctv_in(ctv_rd_data), .vtc_out(vtc_out));

    // Unused lanes (row weight < MAX_DR) are fed the max positive value so they
    // never win the min search or flip the sign XOR (paper, Sec. III-A).
    localparam signed [DWIDTH-1:0] PAD_VAL = {1'b0, {(DWIDTH-1){1'b1}}};
    integer mi;
    always @(*)
        for (mi = 0; mi < MAX_DR; mi = mi + 1)
            vtc_masked[mi] = (mi < row_weight) ? vtc_out[mi] : PAD_VAL;

    check_node_unit #(.DWIDTH(DWIDTH), .MAX_DR(MAX_DR), .ALPHA_SEL(ALPHA_SEL)) cnu (
        .alpha_en(1'b1), .vtc_in(vtc_masked), .ctv_out(ctv_new));

    // Clamp CTV messages to +/-MSG_MAX (narrower than the APP range).
    integer ci;
    always @(*)
        for (ci = 0; ci < MAX_DR; ci = ci + 1) begin
            if (ctv_new[ci] > MSG_MAX)       ctv_sat[ci] = MSG_MAX;
            else if (ctv_new[ci] < -MSG_MAX) ctv_sat[ci] = -MSG_MAX;
            else                             ctv_sat[ci] = ctv_new[ci];
        end

    // APP_new = VTC + CTV_new (eq. 7), saturating to the DWIDTH range
    localparam signed [DWIDTH:0] SAT_MAX = {2'b00, {(DWIDTH-1){1'b1}}};
    localparam signed [DWIDTH:0] SAT_MIN = -SAT_MAX;   // symmetric saturation (matches vtc_calc)
    integer gi;
    reg signed [DWIDTH:0] sum_wide [0:MAX_DR-1];
    always @(*)
        for (gi = 0; gi < MAX_DR; gi = gi + 1) begin
            sum_wide[gi] = $signed({vtc_out[gi][DWIDTH-1], vtc_out[gi]}) +
                           $signed({ctv_sat[gi][DWIDTH-1], ctv_sat[gi]});
            if (sum_wide[gi] > SAT_MAX)      app_wr_data[gi] = SAT_MAX[DWIDTH-1:0];
            else if (sum_wide[gi] < SAT_MIN) app_wr_data[gi] = SAT_MIN[DWIDTH-1:0];
            else                             app_wr_data[gi] = sum_wide[gi][DWIDTH-1:0];
            app_wr_en[gi] = (state == S_PROCESS) && (gi < row_weight);
        end

    // ---- hard decision + parity of the current check node (used in S_CHECK) ----
    reg hard_bit [0:N-1];
    integer hb;
    always @(*)
        for (hb = 0; hb < N; hb = hb + 1)
            hard_bit[hb] = (app_full[hb] <= 0) ? 1'b1 : 1'b0;

    reg parity_xor;
    integer pk;
    always @(*) begin
        parity_xor = 1'b0;
        for (pk = 0; pk < MAX_DR; pk = pk + 1)
            if (pk < row_weight) parity_xor = parity_xor ^ hard_bit[addr[pk]];
    end

    // ---- control FSM ----
    integer li;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= S_IDLE; cn_cnt <= 0; iter_cnt <= 0; unsatisfied <= 1'b0;
            ready <= 1'b0; converged <= 1'b0; app_load_en <= 1'b0; ctv_clear_en <= 1'b0;
        end else begin
            app_load_en <= 1'b0; ctv_clear_en <= 1'b0;
            case (state)
                S_IDLE: begin
                    ready <= 1'b0;
                    if (start) begin
                        app_load_en <= 1'b1; ctv_clear_en <= 1'b1;
                        cn_cnt <= 0; iter_cnt <= 0; unsatisfied <= 1'b0;
                        state <= S_LOAD;
                    end
                end
                S_LOAD: state <= S_PROCESS;   // let load/clear pulses land
                S_PROCESS: begin
                    if (cn_cnt == NUM_CN-1) begin
                        cn_cnt <= 0; unsatisfied <= 1'b0; state <= S_CHECK;
                    end else cn_cnt <= cn_cnt + 1;
                end
                S_CHECK: begin
                    if (parity_xor) unsatisfied <= 1'b1;
                    if (cn_cnt == NUM_CN-1) begin
                        if (!unsatisfied && !parity_xor) begin
                            iters_used <= iter_cnt + 1; converged <= 1'b1;
                            for (li = 0; li < N; li = li + 1) decoded_bits[li] <= hard_bit[li];
                            state <= S_DONE;
                        end else if (iter_cnt == MAX_ITER-1) begin
                            iters_used <= iter_cnt + 1; converged <= 1'b0;
                            for (li = 0; li < N; li = li + 1) decoded_bits[li] <= hard_bit[li];
                            state <= S_DONE;
                        end else begin
                            iter_cnt <= iter_cnt + 1; cn_cnt <= 0; state <= S_PROCESS;
                        end
                    end else cn_cnt <= cn_cnt + 1;
                end
                S_DONE: ready <= 1'b1;
                default: state <= S_IDLE;
            endcase
        end
    end
endmodule
