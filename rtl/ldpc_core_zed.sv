
module ldpc_core_zed #(
    parameter DW = 8, parameter N = 648, parameter Z = 27, parameter NB = 24, parameter BR = 12,
    parameter MAX_DR = 8, parameter MAX_ITER = 10, parameter MSG_MAX = 31, parameter ALPHA_SEL = 1
) (
    input  wire              clk,
    input  wire              rst_n,
    // load one block (27 LLRs, element t at bits [t*DW +: DW]) per clock while idle
    input  wire              ld_en,
    input  wire [4:0]        ld_blk,
    input  wire [Z*DW-1:0]   ld_data,
    input  wire              start,          
    output reg               ready,
    output reg               converged,
    output reg  [3:0]        iters_used,
    // read back the hard decisions of one block (valid after ready, until the next load)
    input  wire [4:0]        out_blk,
    output reg  [Z-1:0]      out_bits
);
    localparam S_IDLE = 3'd0, S_LOAD = 3'd1, S_PROCESS = 3'd2, S_CHECK = 3'd3, S_DONE = 3'd4;
    localparam W = Z*DW;                       // one block / one lane vector
    reg [2:0] state;
    reg [3:0] row_cnt, iter_cnt;
    reg       unsatisfied;

    reg [W-1:0] app_blk [0:NB-1];              // APP memory: 24 blocks of 27 values
    reg [W-1:0] ctv_ring [0:BR*MAX_DR-1];      // CTV ring: entry i*8+k, i = 0 is the row being processed
    wire [N*DW-1:0] app_flat;
    genvar g;
    generate for (g = 0; g < NB; g = g + 1) begin : flat
        assign app_flat[g*W +: W] = app_blk[g];
    end endgenerate

    
    reg [W-1:0] rd_lane [0:MAX_DR-1];
    reg [3:0]   row_weight;
    integer q;
    always @(*) begin
        for (q = 0; q < MAX_DR; q = q + 1) rd_lane[q] = {W{1'b0}};
        row_weight = 4'd0;
        case (row_cnt)
            4'd0: begin row_weight = 4'd7;
                rd_lane[0] = app_blk[0];   // block 0, rotate left 0
                rd_lane[1] = app_blk[4];   // block 4, rotate left 0
                rd_lane[2] = app_blk[5];   // block 5, rotate left 0
                rd_lane[3] = app_blk[8];   // block 8, rotate left 0
                rd_lane[4] = app_blk[11];   // block 11, rotate left 0
                rd_lane[5] = {app_blk[12][7:0], app_blk[12][215:8]};   // block 12, rotate left 1
                rd_lane[6] = app_blk[13];   // block 13, rotate left 0
            end
            4'd1: begin row_weight = 4'd8;
                rd_lane[0] = {app_blk[0][175:0], app_blk[0][215:176]};   // block 0, rotate left 22
                rd_lane[1] = app_blk[1];   // block 1, rotate left 0
                rd_lane[2] = {app_blk[4][135:0], app_blk[4][215:136]};   // block 4, rotate left 17
                rd_lane[3] = app_blk[6];   // block 6, rotate left 0
                rd_lane[4] = app_blk[7];   // block 7, rotate left 0
                rd_lane[5] = {app_blk[8][95:0], app_blk[8][215:96]};   // block 8, rotate left 12
                rd_lane[6] = app_blk[13];   // block 13, rotate left 0
                rd_lane[7] = app_blk[14];   // block 14, rotate left 0
            end
            4'd2: begin row_weight = 4'd7;
                rd_lane[0] = {app_blk[0][47:0], app_blk[0][215:48]};   // block 0, rotate left 6
                rd_lane[1] = app_blk[2];   // block 2, rotate left 0
                rd_lane[2] = {app_blk[4][79:0], app_blk[4][215:80]};   // block 4, rotate left 10
                rd_lane[3] = {app_blk[8][191:0], app_blk[8][215:192]};   // block 8, rotate left 24
                rd_lane[4] = app_blk[10];   // block 10, rotate left 0
                rd_lane[5] = app_blk[14];   // block 14, rotate left 0
                rd_lane[6] = app_blk[15];   // block 15, rotate left 0
            end
            4'd3: begin row_weight = 4'd7;
                rd_lane[0] = {app_blk[0][15:0], app_blk[0][215:16]};   // block 0, rotate left 2
                rd_lane[1] = app_blk[3];   // block 3, rotate left 0
                rd_lane[2] = {app_blk[4][159:0], app_blk[4][215:160]};   // block 4, rotate left 20
                rd_lane[3] = {app_blk[8][199:0], app_blk[8][215:200]};   // block 8, rotate left 25
                rd_lane[4] = app_blk[9];   // block 9, rotate left 0
                rd_lane[5] = app_blk[15];   // block 15, rotate left 0
                rd_lane[6] = app_blk[16];   // block 16, rotate left 0
            end
            4'd4: begin row_weight = 4'd7;
                rd_lane[0] = {app_blk[0][183:0], app_blk[0][215:184]};   // block 0, rotate left 23
                rd_lane[1] = {app_blk[4][23:0], app_blk[4][215:24]};   // block 4, rotate left 3
                rd_lane[2] = app_blk[8];   // block 8, rotate left 0
                rd_lane[3] = {app_blk[10][71:0], app_blk[10][215:72]};   // block 10, rotate left 9
                rd_lane[4] = {app_blk[11][87:0], app_blk[11][215:88]};   // block 11, rotate left 11
                rd_lane[5] = app_blk[16];   // block 16, rotate left 0
                rd_lane[6] = app_blk[17];   // block 17, rotate left 0
            end
            4'd5: begin row_weight = 4'd8;
                rd_lane[0] = {app_blk[0][191:0], app_blk[0][215:192]};   // block 0, rotate left 24
                rd_lane[1] = {app_blk[2][183:0], app_blk[2][215:184]};   // block 2, rotate left 23
                rd_lane[2] = {app_blk[3][7:0], app_blk[3][215:8]};   // block 3, rotate left 1
                rd_lane[3] = {app_blk[4][135:0], app_blk[4][215:136]};   // block 4, rotate left 17
                rd_lane[4] = {app_blk[6][23:0], app_blk[6][215:24]};   // block 6, rotate left 3
                rd_lane[5] = {app_blk[8][79:0], app_blk[8][215:80]};   // block 8, rotate left 10
                rd_lane[6] = app_blk[17];   // block 17, rotate left 0
                rd_lane[7] = app_blk[18];   // block 18, rotate left 0
            end
            4'd6: begin row_weight = 4'd7;
                rd_lane[0] = {app_blk[0][199:0], app_blk[0][215:200]};   // block 0, rotate left 25
                rd_lane[1] = {app_blk[4][63:0], app_blk[4][215:64]};   // block 4, rotate left 8
                rd_lane[2] = {app_blk[8][55:0], app_blk[8][215:56]};   // block 8, rotate left 7
                rd_lane[3] = {app_blk[9][143:0], app_blk[9][215:144]};   // block 9, rotate left 18
                rd_lane[4] = app_blk[12];   // block 12, rotate left 0
                rd_lane[5] = app_blk[18];   // block 18, rotate left 0
                rd_lane[6] = app_blk[19];   // block 19, rotate left 0
            end
            4'd7: begin row_weight = 4'd7;
                rd_lane[0] = {app_blk[0][103:0], app_blk[0][215:104]};   // block 0, rotate left 13
                rd_lane[1] = {app_blk[1][191:0], app_blk[1][215:192]};   // block 1, rotate left 24
                rd_lane[2] = app_blk[4];   // block 4, rotate left 0
                rd_lane[3] = {app_blk[6][63:0], app_blk[6][215:64]};   // block 6, rotate left 8
                rd_lane[4] = {app_blk[8][47:0], app_blk[8][215:48]};   // block 8, rotate left 6
                rd_lane[5] = app_blk[19];   // block 19, rotate left 0
                rd_lane[6] = app_blk[20];   // block 20, rotate left 0
            end
            4'd8: begin row_weight = 4'd8;
                rd_lane[0] = {app_blk[0][55:0], app_blk[0][215:56]};   // block 0, rotate left 7
                rd_lane[1] = {app_blk[1][159:0], app_blk[1][215:160]};   // block 1, rotate left 20
                rd_lane[2] = {app_blk[3][127:0], app_blk[3][215:128]};   // block 3, rotate left 16
                rd_lane[3] = {app_blk[4][175:0], app_blk[4][215:176]};   // block 4, rotate left 22
                rd_lane[4] = {app_blk[5][79:0], app_blk[5][215:80]};   // block 5, rotate left 10
                rd_lane[5] = {app_blk[8][183:0], app_blk[8][215:184]};   // block 8, rotate left 23
                rd_lane[6] = app_blk[20];   // block 20, rotate left 0
                rd_lane[7] = app_blk[21];   // block 21, rotate left 0
            end
            4'd9: begin row_weight = 4'd7;
                rd_lane[0] = {app_blk[0][87:0], app_blk[0][215:88]};   // block 0, rotate left 11
                rd_lane[1] = {app_blk[4][151:0], app_blk[4][215:152]};   // block 4, rotate left 19
                rd_lane[2] = {app_blk[8][103:0], app_blk[8][215:104]};   // block 8, rotate left 13
                rd_lane[3] = {app_blk[10][23:0], app_blk[10][215:24]};   // block 10, rotate left 3
                rd_lane[4] = {app_blk[11][135:0], app_blk[11][215:136]};   // block 11, rotate left 17
                rd_lane[5] = app_blk[21];   // block 21, rotate left 0
                rd_lane[6] = app_blk[22];   // block 22, rotate left 0
            end
            4'd10: begin row_weight = 4'd8;
                rd_lane[0] = {app_blk[0][199:0], app_blk[0][215:200]};   // block 0, rotate left 25
                rd_lane[1] = {app_blk[2][63:0], app_blk[2][215:64]};   // block 2, rotate left 8
                rd_lane[2] = {app_blk[4][183:0], app_blk[4][215:184]};   // block 4, rotate left 23
                rd_lane[3] = {app_blk[5][143:0], app_blk[5][215:144]};   // block 5, rotate left 18
                rd_lane[4] = {app_blk[7][111:0], app_blk[7][215:112]};   // block 7, rotate left 14
                rd_lane[5] = {app_blk[8][71:0], app_blk[8][215:72]};   // block 8, rotate left 9
                rd_lane[6] = app_blk[22];   // block 22, rotate left 0
                rd_lane[7] = app_blk[23];   // block 23, rotate left 0
            end
            4'd11: begin row_weight = 4'd7;
                rd_lane[0] = {app_blk[0][23:0], app_blk[0][215:24]};   // block 0, rotate left 3
                rd_lane[1] = {app_blk[4][127:0], app_blk[4][215:128]};   // block 4, rotate left 16
                rd_lane[2] = {app_blk[7][15:0], app_blk[7][215:16]};   // block 7, rotate left 2
                rd_lane[3] = {app_blk[8][199:0], app_blk[8][215:200]};   // block 8, rotate left 25
                rd_lane[4] = {app_blk[9][39:0], app_blk[9][215:40]};   // block 9, rotate left 5
                rd_lane[5] = {app_blk[12][7:0], app_blk[12][215:8]};   // block 12, rotate left 1
                rd_lane[6] = app_blk[23];   // block 23, rotate left 0
            end
            default: ;
        endcase
    end

    // ---------------- 27 cores ----------------
    wire [MAX_DR*W-1:0] app_in_flat, ctv_old_flat, ctv_new_flat, app_new_flat;
    genvar k;
    generate for (k = 0; k < MAX_DR; k = k + 1) begin : lane
        assign app_in_flat [k*W +: W] = rd_lane[k];
        assign ctv_old_flat[k*W +: W] = ctv_ring[k];          // head of the ring = this row's old CTVs
    end endgenerate
    core_array #(.DW(DW), .Z(Z), .MAX_DR(MAX_DR), .MSG_MAX(MSG_MAX), .ALPHA_SEL(ALPHA_SEL)) cores (
        .app_flat(app_in_flat), .ctv_old_flat(ctv_old_flat), .row_weight(row_weight),
        .ctv_new_flat(ctv_new_flat), .app_new_flat(app_new_flat));

    wire [W-1:0] app_new_lane_0 = app_new_flat[0 +: 216], app_new_lane_1 = app_new_flat[216 +: 216], app_new_lane_2 = app_new_flat[432 +: 216], app_new_lane_3 = app_new_flat[648 +: 216], app_new_lane_4 = app_new_flat[864 +: 216], app_new_lane_5 = app_new_flat[1080 +: 216], app_new_lane_6 = app_new_flat[1296 +: 216], app_new_lane_7 = app_new_flat[1512 +: 216];

    // ---------------- generated write network: which lane writes which block in which row ----------------
    reg [W-1:0] wr_val [0:NB-1];
    reg         wr_en  [0:NB-1];
    integer b;
    always @(*) begin
        for (b = 0; b < NB; b = b + 1) begin wr_val[b] = {W{1'b0}}; wr_en[b] = 1'b0; end
        case (row_cnt)
            4'd0: begin
                wr_en[0] = 1'b1; wr_val[0] = app_new_lane_0;   // lane 0, inverse rotation (rotate left 0)
                wr_en[4] = 1'b1; wr_val[4] = app_new_lane_1;   // lane 1, inverse rotation (rotate left 0)
                wr_en[5] = 1'b1; wr_val[5] = app_new_lane_2;   // lane 2, inverse rotation (rotate left 0)
                wr_en[8] = 1'b1; wr_val[8] = app_new_lane_3;   // lane 3, inverse rotation (rotate left 0)
                wr_en[11] = 1'b1; wr_val[11] = app_new_lane_4;   // lane 4, inverse rotation (rotate left 0)
                wr_en[12] = 1'b1; wr_val[12] = {app_new_lane_5[207:0], app_new_lane_5[215:208]};   // lane 5, inverse rotation (rotate left 26)
                wr_en[13] = 1'b1; wr_val[13] = app_new_lane_6;   // lane 6, inverse rotation (rotate left 0)
            end
            4'd1: begin
                wr_en[0] = 1'b1; wr_val[0] = {app_new_lane_0[39:0], app_new_lane_0[215:40]};   // lane 0, inverse rotation (rotate left 5)
                wr_en[1] = 1'b1; wr_val[1] = app_new_lane_1;   // lane 1, inverse rotation (rotate left 0)
                wr_en[4] = 1'b1; wr_val[4] = {app_new_lane_2[79:0], app_new_lane_2[215:80]};   // lane 2, inverse rotation (rotate left 10)
                wr_en[6] = 1'b1; wr_val[6] = app_new_lane_3;   // lane 3, inverse rotation (rotate left 0)
                wr_en[7] = 1'b1; wr_val[7] = app_new_lane_4;   // lane 4, inverse rotation (rotate left 0)
                wr_en[8] = 1'b1; wr_val[8] = {app_new_lane_5[119:0], app_new_lane_5[215:120]};   // lane 5, inverse rotation (rotate left 15)
                wr_en[13] = 1'b1; wr_val[13] = app_new_lane_6;   // lane 6, inverse rotation (rotate left 0)
                wr_en[14] = 1'b1; wr_val[14] = app_new_lane_7;   // lane 7, inverse rotation (rotate left 0)
            end
            4'd2: begin
                wr_en[0] = 1'b1; wr_val[0] = {app_new_lane_0[167:0], app_new_lane_0[215:168]};   // lane 0, inverse rotation (rotate left 21)
                wr_en[2] = 1'b1; wr_val[2] = app_new_lane_1;   // lane 1, inverse rotation (rotate left 0)
                wr_en[4] = 1'b1; wr_val[4] = {app_new_lane_2[135:0], app_new_lane_2[215:136]};   // lane 2, inverse rotation (rotate left 17)
                wr_en[8] = 1'b1; wr_val[8] = {app_new_lane_3[23:0], app_new_lane_3[215:24]};   // lane 3, inverse rotation (rotate left 3)
                wr_en[10] = 1'b1; wr_val[10] = app_new_lane_4;   // lane 4, inverse rotation (rotate left 0)
                wr_en[14] = 1'b1; wr_val[14] = app_new_lane_5;   // lane 5, inverse rotation (rotate left 0)
                wr_en[15] = 1'b1; wr_val[15] = app_new_lane_6;   // lane 6, inverse rotation (rotate left 0)
            end
            4'd3: begin
                wr_en[0] = 1'b1; wr_val[0] = {app_new_lane_0[199:0], app_new_lane_0[215:200]};   // lane 0, inverse rotation (rotate left 25)
                wr_en[3] = 1'b1; wr_val[3] = app_new_lane_1;   // lane 1, inverse rotation (rotate left 0)
                wr_en[4] = 1'b1; wr_val[4] = {app_new_lane_2[55:0], app_new_lane_2[215:56]};   // lane 2, inverse rotation (rotate left 7)
                wr_en[8] = 1'b1; wr_val[8] = {app_new_lane_3[15:0], app_new_lane_3[215:16]};   // lane 3, inverse rotation (rotate left 2)
                wr_en[9] = 1'b1; wr_val[9] = app_new_lane_4;   // lane 4, inverse rotation (rotate left 0)
                wr_en[15] = 1'b1; wr_val[15] = app_new_lane_5;   // lane 5, inverse rotation (rotate left 0)
                wr_en[16] = 1'b1; wr_val[16] = app_new_lane_6;   // lane 6, inverse rotation (rotate left 0)
            end
            4'd4: begin
                wr_en[0] = 1'b1; wr_val[0] = {app_new_lane_0[31:0], app_new_lane_0[215:32]};   // lane 0, inverse rotation (rotate left 4)
                wr_en[4] = 1'b1; wr_val[4] = {app_new_lane_1[191:0], app_new_lane_1[215:192]};   // lane 1, inverse rotation (rotate left 24)
                wr_en[8] = 1'b1; wr_val[8] = app_new_lane_2;   // lane 2, inverse rotation (rotate left 0)
                wr_en[10] = 1'b1; wr_val[10] = {app_new_lane_3[143:0], app_new_lane_3[215:144]};   // lane 3, inverse rotation (rotate left 18)
                wr_en[11] = 1'b1; wr_val[11] = {app_new_lane_4[127:0], app_new_lane_4[215:128]};   // lane 4, inverse rotation (rotate left 16)
                wr_en[16] = 1'b1; wr_val[16] = app_new_lane_5;   // lane 5, inverse rotation (rotate left 0)
                wr_en[17] = 1'b1; wr_val[17] = app_new_lane_6;   // lane 6, inverse rotation (rotate left 0)
            end
            4'd5: begin
                wr_en[0] = 1'b1; wr_val[0] = {app_new_lane_0[23:0], app_new_lane_0[215:24]};   // lane 0, inverse rotation (rotate left 3)
                wr_en[2] = 1'b1; wr_val[2] = {app_new_lane_1[31:0], app_new_lane_1[215:32]};   // lane 1, inverse rotation (rotate left 4)
                wr_en[3] = 1'b1; wr_val[3] = {app_new_lane_2[207:0], app_new_lane_2[215:208]};   // lane 2, inverse rotation (rotate left 26)
                wr_en[4] = 1'b1; wr_val[4] = {app_new_lane_3[79:0], app_new_lane_3[215:80]};   // lane 3, inverse rotation (rotate left 10)
                wr_en[6] = 1'b1; wr_val[6] = {app_new_lane_4[191:0], app_new_lane_4[215:192]};   // lane 4, inverse rotation (rotate left 24)
                wr_en[8] = 1'b1; wr_val[8] = {app_new_lane_5[135:0], app_new_lane_5[215:136]};   // lane 5, inverse rotation (rotate left 17)
                wr_en[17] = 1'b1; wr_val[17] = app_new_lane_6;   // lane 6, inverse rotation (rotate left 0)
                wr_en[18] = 1'b1; wr_val[18] = app_new_lane_7;   // lane 7, inverse rotation (rotate left 0)
            end
            4'd6: begin
                wr_en[0] = 1'b1; wr_val[0] = {app_new_lane_0[15:0], app_new_lane_0[215:16]};   // lane 0, inverse rotation (rotate left 2)
                wr_en[4] = 1'b1; wr_val[4] = {app_new_lane_1[151:0], app_new_lane_1[215:152]};   // lane 1, inverse rotation (rotate left 19)
                wr_en[8] = 1'b1; wr_val[8] = {app_new_lane_2[159:0], app_new_lane_2[215:160]};   // lane 2, inverse rotation (rotate left 20)
                wr_en[9] = 1'b1; wr_val[9] = {app_new_lane_3[71:0], app_new_lane_3[215:72]};   // lane 3, inverse rotation (rotate left 9)
                wr_en[12] = 1'b1; wr_val[12] = app_new_lane_4;   // lane 4, inverse rotation (rotate left 0)
                wr_en[18] = 1'b1; wr_val[18] = app_new_lane_5;   // lane 5, inverse rotation (rotate left 0)
                wr_en[19] = 1'b1; wr_val[19] = app_new_lane_6;   // lane 6, inverse rotation (rotate left 0)
            end
            4'd7: begin
                wr_en[0] = 1'b1; wr_val[0] = {app_new_lane_0[111:0], app_new_lane_0[215:112]};   // lane 0, inverse rotation (rotate left 14)
                wr_en[1] = 1'b1; wr_val[1] = {app_new_lane_1[23:0], app_new_lane_1[215:24]};   // lane 1, inverse rotation (rotate left 3)
                wr_en[4] = 1'b1; wr_val[4] = app_new_lane_2;   // lane 2, inverse rotation (rotate left 0)
                wr_en[6] = 1'b1; wr_val[6] = {app_new_lane_3[151:0], app_new_lane_3[215:152]};   // lane 3, inverse rotation (rotate left 19)
                wr_en[8] = 1'b1; wr_val[8] = {app_new_lane_4[167:0], app_new_lane_4[215:168]};   // lane 4, inverse rotation (rotate left 21)
                wr_en[19] = 1'b1; wr_val[19] = app_new_lane_5;   // lane 5, inverse rotation (rotate left 0)
                wr_en[20] = 1'b1; wr_val[20] = app_new_lane_6;   // lane 6, inverse rotation (rotate left 0)
            end
            4'd8: begin
                wr_en[0] = 1'b1; wr_val[0] = {app_new_lane_0[159:0], app_new_lane_0[215:160]};   // lane 0, inverse rotation (rotate left 20)
                wr_en[1] = 1'b1; wr_val[1] = {app_new_lane_1[55:0], app_new_lane_1[215:56]};   // lane 1, inverse rotation (rotate left 7)
                wr_en[3] = 1'b1; wr_val[3] = {app_new_lane_2[87:0], app_new_lane_2[215:88]};   // lane 2, inverse rotation (rotate left 11)
                wr_en[4] = 1'b1; wr_val[4] = {app_new_lane_3[39:0], app_new_lane_3[215:40]};   // lane 3, inverse rotation (rotate left 5)
                wr_en[5] = 1'b1; wr_val[5] = {app_new_lane_4[135:0], app_new_lane_4[215:136]};   // lane 4, inverse rotation (rotate left 17)
                wr_en[8] = 1'b1; wr_val[8] = {app_new_lane_5[31:0], app_new_lane_5[215:32]};   // lane 5, inverse rotation (rotate left 4)
                wr_en[20] = 1'b1; wr_val[20] = app_new_lane_6;   // lane 6, inverse rotation (rotate left 0)
                wr_en[21] = 1'b1; wr_val[21] = app_new_lane_7;   // lane 7, inverse rotation (rotate left 0)
            end
            4'd9: begin
                wr_en[0] = 1'b1; wr_val[0] = {app_new_lane_0[127:0], app_new_lane_0[215:128]};   // lane 0, inverse rotation (rotate left 16)
                wr_en[4] = 1'b1; wr_val[4] = {app_new_lane_1[63:0], app_new_lane_1[215:64]};   // lane 1, inverse rotation (rotate left 8)
                wr_en[8] = 1'b1; wr_val[8] = {app_new_lane_2[111:0], app_new_lane_2[215:112]};   // lane 2, inverse rotation (rotate left 14)
                wr_en[10] = 1'b1; wr_val[10] = {app_new_lane_3[191:0], app_new_lane_3[215:192]};   // lane 3, inverse rotation (rotate left 24)
                wr_en[11] = 1'b1; wr_val[11] = {app_new_lane_4[79:0], app_new_lane_4[215:80]};   // lane 4, inverse rotation (rotate left 10)
                wr_en[21] = 1'b1; wr_val[21] = app_new_lane_5;   // lane 5, inverse rotation (rotate left 0)
                wr_en[22] = 1'b1; wr_val[22] = app_new_lane_6;   // lane 6, inverse rotation (rotate left 0)
            end
            4'd10: begin
                wr_en[0] = 1'b1; wr_val[0] = {app_new_lane_0[15:0], app_new_lane_0[215:16]};   // lane 0, inverse rotation (rotate left 2)
                wr_en[2] = 1'b1; wr_val[2] = {app_new_lane_1[151:0], app_new_lane_1[215:152]};   // lane 1, inverse rotation (rotate left 19)
                wr_en[4] = 1'b1; wr_val[4] = {app_new_lane_2[31:0], app_new_lane_2[215:32]};   // lane 2, inverse rotation (rotate left 4)
                wr_en[5] = 1'b1; wr_val[5] = {app_new_lane_3[71:0], app_new_lane_3[215:72]};   // lane 3, inverse rotation (rotate left 9)
                wr_en[7] = 1'b1; wr_val[7] = {app_new_lane_4[103:0], app_new_lane_4[215:104]};   // lane 4, inverse rotation (rotate left 13)
                wr_en[8] = 1'b1; wr_val[8] = {app_new_lane_5[143:0], app_new_lane_5[215:144]};   // lane 5, inverse rotation (rotate left 18)
                wr_en[22] = 1'b1; wr_val[22] = app_new_lane_6;   // lane 6, inverse rotation (rotate left 0)
                wr_en[23] = 1'b1; wr_val[23] = app_new_lane_7;   // lane 7, inverse rotation (rotate left 0)
            end
            4'd11: begin
                wr_en[0] = 1'b1; wr_val[0] = {app_new_lane_0[191:0], app_new_lane_0[215:192]};   // lane 0, inverse rotation (rotate left 24)
                wr_en[4] = 1'b1; wr_val[4] = {app_new_lane_1[87:0], app_new_lane_1[215:88]};   // lane 1, inverse rotation (rotate left 11)
                wr_en[7] = 1'b1; wr_val[7] = {app_new_lane_2[199:0], app_new_lane_2[215:200]};   // lane 2, inverse rotation (rotate left 25)
                wr_en[8] = 1'b1; wr_val[8] = {app_new_lane_3[15:0], app_new_lane_3[215:16]};   // lane 3, inverse rotation (rotate left 2)
                wr_en[9] = 1'b1; wr_val[9] = {app_new_lane_4[175:0], app_new_lane_4[215:176]};   // lane 4, inverse rotation (rotate left 22)
                wr_en[12] = 1'b1; wr_val[12] = {app_new_lane_5[207:0], app_new_lane_5[215:208]};   // lane 5, inverse rotation (rotate left 26)
                wr_en[23] = 1'b1; wr_val[23] = app_new_lane_6;   // lane 6, inverse rotation (rotate left 0)
            end
            default: ;
        endcase
    end

    // ---------------- memories ----------------
    integer i, bb;
    always @(posedge clk) begin
        if (ld_en) begin
            if (ld_blk < NB) app_blk[ld_blk] <= ld_data;
        end else if (state == S_PROCESS) begin
            for (bb = 0; bb < NB; bb = bb + 1) if (wr_en[bb]) app_blk[bb] <= wr_val[bb];
        end
        // The ring has NO reset (so it can map to shift-register LUTs). It is flushed with zeros during the
        // 12 clocks of S_LOAD instead, which gives r_mn = 0 at the start of every frame, exactly as required.
        if (state == S_PROCESS || state == S_LOAD) begin
            for (i = 0; i < (BR-1)*MAX_DR; i = i + 1) ctv_ring[i] <= ctv_ring[i + MAX_DR];
            for (i = 0; i < MAX_DR; i = i + 1)
                ctv_ring[(BR-1)*MAX_DR + i] <= (state == S_LOAD) ? {W{1'b0}} : ctv_new_flat[i*W +: W];
        end
    end

    // ---------------- parity of this row's 27 checks (from the same rotated reads) ----------------
    reg [Z-1:0] syn;
    integer sz, sk;
    always @(*)
        for (sz = 0; sz < Z; sz = sz + 1) begin
            syn[sz] = 1'b0;
            for (sk = 0; sk < MAX_DR; sk = sk + 1)
                if (sk < row_weight) syn[sz] = syn[sz] ^ ($signed(rd_lane[sk][sz*DW +: DW]) <= 0);
        end
    wire row_ok = (syn == {Z{1'b0}});
    integer oz;
    always @(*) begin
        out_bits = {Z{1'b0}};
        if (out_blk < NB)
            for (oz = 0; oz < Z; oz = oz + 1) out_bits[oz] = ($signed(app_blk[out_blk][oz*DW +: DW]) <= 0);
    end
    wire [N-1:0] hard_full;
    genvar hn;
    generate for (hn = 0; hn < N; hn = hn + 1) begin : hd
        assign hard_full[hn] = ($signed(app_flat[hn*DW +: DW]) <= 0);
    end endgenerate

    // ---------------- control FSM (identical to ldpc_decoder_par) ----------------
    wire last_row = (row_cnt == BR - 1);
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= S_IDLE; row_cnt <= 0; iter_cnt <= 0; unsatisfied <= 1'b0;
            ready <= 1'b0; converged <= 1'b0;
        end else begin
            case (state)
                S_IDLE: begin
                    ready <= 1'b0;
                    if (start) begin
                        row_cnt <= 0; iter_cnt <= 0; unsatisfied <= 1'b0; state <= S_LOAD;
                    end
                end
                S_LOAD: begin    // 12 clocks: flush the CTV ring with zeros
                    if (last_row) begin row_cnt <= 0; state <= S_PROCESS; end
                    else row_cnt <= row_cnt + 1;
                end
                S_PROCESS: begin
                    if (last_row) begin row_cnt <= 0; unsatisfied <= 1'b0; state <= S_CHECK; end
                    else row_cnt <= row_cnt + 1;
                end
                S_CHECK: begin
                    if (!row_ok) unsatisfied <= 1'b1;
                    if (last_row) begin
                        if (!unsatisfied && row_ok) begin
                            iters_used <= iter_cnt + 1; converged <= 1'b1; state <= S_DONE;
                        end else if (iter_cnt == MAX_ITER - 1) begin
                            iters_used <= iter_cnt + 1; converged <= 1'b0; state <= S_DONE;
                        end else begin iter_cnt <= iter_cnt + 1; row_cnt <= 0; state <= S_PROCESS; end
                    end else row_cnt <= row_cnt + 1;
                end
                S_DONE: begin ready <= 1'b1; if (!start) state <= S_IDLE; end
                default: state <= S_IDLE;
            endcase
        end
    end
endmodule
