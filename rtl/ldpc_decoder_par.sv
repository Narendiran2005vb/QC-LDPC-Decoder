// ldpc_decoder_par.v -- z = 27-way parallel layered min-sum QC-LDPC decoder (paper Fig. 1).
// One BASE-MATRIX ROW per clock: all 27 check nodes of that row run simultaneously.
//   check_matrix_rom -> block indices + shifts of the row's (up to 8) circulants
//   app_block_memory -> read the row's blocks (8 ports)
//   rot_left (x8)    -> rotate each block left by its shift so core g sees the bit it needs
//   core_array       -> 27 x { VTC, min/submin CNU, alpha, clamp, APP update }
//   rot_left (x8)    -> inverse rotation, then write blocks back
// Per iteration: 12 clocks PROCESS + 12 clocks CHECK (parity of each base row's 27 checks).
// Same arithmetic and schedule as the serial decoder, so results match it bit for bit.
module ldpc_decoder_par #(
    parameter DW        = 8,
    parameter N         = 648,
    parameter Z         = 27,
    parameter NB        = 24,
    parameter BR        = 12,
    parameter MAX_DR    = 8,
    parameter MAX_ITER  = 10,
    parameter MSG_MAX   = 31,
    parameter ALPHA_SEL = 1
) (
    input  wire              clk,
    input  wire              rst_n,
    input  wire              start,
    input  wire [N*DW-1:0]   channel_flat,   // LLR n at bits [n*DW +: DW], two's complement
    output reg               ready,
    output reg               converged,
    output reg  [3:0]        iters_used,
    output reg  [N-1:0]      decoded_bits
);
    localparam S_IDLE = 3'd0, S_LOAD = 3'd1, S_PROCESS = 3'd2, S_CHECK = 3'd3, S_DONE = 3'd4;
    reg [2:0] state;
    reg [3:0] row_cnt, iter_cnt;
    reg       unsatisfied;

    // ---- which circulants does this base row use? ----
    wire [3:0] row_weight;
    wire [4:0] col_idx   [0:MAX_DR-1];
    wire [4:0] shift_val [0:MAX_DR-1];
    check_matrix_rom #(.MAX_DR(MAX_DR)) rom (
        .m_base(row_cnt), .row_weight(row_weight), .col_idx(col_idx), .shift_val(shift_val));

    // ---- memories ----
    reg  app_load_en, ctv_clear_en;
    reg  app_wr_en [0:MAX_DR-1];
    wire [Z*DW-1:0] app_rd_vec [0:MAX_DR-1];
    wire [Z*DW-1:0] app_wr_vec [0:MAX_DR-1];
    wire [Z*DW-1:0] ctv_rd_vec [0:MAX_DR-1];
    wire [Z*DW-1:0] ctv_wr_vec [0:MAX_DR-1];
    wire [N*DW-1:0] app_flat;

    app_block_memory #(.DW(DW), .Z(Z), .NB(NB), .N(N)) app_mem (
        .clk(clk), .load_en(app_load_en), .load_flat(channel_flat),
        .rd_blk(col_idx), .rd_vec(app_rd_vec),
        .wr_blk(col_idx), .wr_en(app_wr_en), .wr_vec(app_wr_vec), .app_flat(app_flat));

    ctv_row_memory #(.DW(DW), .Z(Z), .BR(BR), .MAX_DR(MAX_DR)) ctv_mem (
        .clk(clk), .clear_en(ctv_clear_en), .row(row_cnt), .wr_en(state == S_PROCESS),
        .wr_vec(ctv_wr_vec), .rd_vec(ctv_rd_vec));

    // ---- rotators, core array ----
    wire [Z*DW-1:0] app_rot      [0:MAX_DR-1];
    wire [Z*DW-1:0] app_new_lane [0:MAX_DR-1];
    wire [4:0]      inv_sh       [0:MAX_DR-1];
    wire [MAX_DR*Z*DW-1:0] app_in_flat, ctv_old_flat, ctv_new_flat, app_new_flat;

    genvar k;
    generate
        for (k = 0; k < MAX_DR; k = k + 1) begin : lane
            assign inv_sh[k] = (shift_val[k] == 5'd0) ? 5'd0 : (5'd27 - shift_val[k]);
            rot_left #(.Z(Z), .W(DW)) rot_rd (.din(app_rd_vec[k]),    .sh(shift_val[k]), .dout(app_rot[k]));
            rot_left #(.Z(Z), .W(DW)) rot_wr (.din(app_new_lane[k]),  .sh(inv_sh[k]),    .dout(app_wr_vec[k]));
            assign app_in_flat [k*Z*DW +: Z*DW] = app_rot[k];
            assign ctv_old_flat[k*Z*DW +: Z*DW] = ctv_rd_vec[k];
            assign ctv_wr_vec[k]                = ctv_new_flat[k*Z*DW +: Z*DW];
            assign app_new_lane[k]              = app_new_flat[k*Z*DW +: Z*DW];
        end
    endgenerate

    core_array #(.DW(DW), .Z(Z), .MAX_DR(MAX_DR), .MSG_MAX(MSG_MAX), .ALPHA_SEL(ALPHA_SEL)) cores (
        .app_flat(app_in_flat), .ctv_old_flat(ctv_old_flat), .row_weight(row_weight),
        .ctv_new_flat(ctv_new_flat), .app_new_flat(app_new_flat));

    integer wi;
    always @(*)
        for (wi = 0; wi < MAX_DR; wi = wi + 1)
            app_wr_en[wi] = (state == S_PROCESS) && (wi < row_weight);

    // ---- parity of the 27 checks of this base row, from the hard decisions ----
    reg [Z-1:0] syn;
    integer sz, sk;
    always @(*)
        for (sz = 0; sz < Z; sz = sz + 1) begin
            syn[sz] = 1'b0;
            for (sk = 0; sk < MAX_DR; sk = sk + 1)
                if (sk < row_weight)
                    syn[sz] = syn[sz] ^ ($signed(app_rot[sk][sz*DW +: DW]) <= 0);
        end
    wire row_ok = (syn == {Z{1'b0}});

    wire [N-1:0] hard_full;
    genvar hn;
    generate
        for (hn = 0; hn < N; hn = hn + 1) begin : hd
            assign hard_full[hn] = ($signed(app_flat[hn*DW +: DW]) <= 0);
        end
    endgenerate

    // ---- control FSM ----
    wire last_row = (row_cnt == BR - 1);
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= S_IDLE; row_cnt <= 0; iter_cnt <= 0; unsatisfied <= 1'b0;
            ready <= 1'b0; converged <= 1'b0; app_load_en <= 1'b0; ctv_clear_en <= 1'b0;
        end else begin
            app_load_en <= 1'b0; ctv_clear_en <= 1'b0;
            case (state)
                S_IDLE: begin
                    ready <= 1'b0;
                    if (start) begin
                        app_load_en <= 1'b1; ctv_clear_en <= 1'b1;
                        row_cnt <= 0; iter_cnt <= 0; unsatisfied <= 1'b0;
                        state <= S_LOAD;
                    end
                end
                S_LOAD: state <= S_PROCESS;
                S_PROCESS: begin
                    if (last_row) begin row_cnt <= 0; unsatisfied <= 1'b0; state <= S_CHECK; end
                    else row_cnt <= row_cnt + 1;
                end
                S_CHECK: begin
                    if (!row_ok) unsatisfied <= 1'b1;
                    if (last_row) begin
                        if (!unsatisfied && row_ok) begin
                            iters_used <= iter_cnt + 1; converged <= 1'b1;
                            decoded_bits <= hard_full; state <= S_DONE;
                        end else if (iter_cnt == MAX_ITER - 1) begin
                            iters_used <= iter_cnt + 1; converged <= 1'b0;
                            decoded_bits <= hard_full; state <= S_DONE;
                        end else begin
                            iter_cnt <= iter_cnt + 1; row_cnt <= 0; state <= S_PROCESS;
                        end
                    end else row_cnt <= row_cnt + 1;
                end
                S_DONE: ready <= 1'b1;
                default: state <= S_IDLE;
            endcase
        end
    end
endmodule
