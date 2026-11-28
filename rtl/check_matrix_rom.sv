// check_matrix_rom.v
// Auto-generated from matrix/protoH_648_12.txt (IEEE 802.11n rate-1/2,
// N=648, Z=27 base matrix). Stores, per base-matrix row, the nonzero
// entries as (column index, cyclic shift) pairs -- the paper's
// vals/pos/elementSize compressed storage scheme (Section III-B).
//
// row_weight = elementSize for that row (number of nonzero entries)
// col_idx[k] = pos: which of the 24 base-matrix columns, for the k-th
//              nonzero entry
// shift_val[k] = vals: the circulant shift amount for that entry

module check_matrix_rom #(
    parameter MAX_DR = 8
) (
    input  wire [3:0]  m_base,        // base-matrix row index, 0..11
    output reg  [3:0]  row_weight,
    output reg  [4:0]  col_idx   [0:MAX_DR-1], // 0..23, 5 bits
    output reg  [4:0]  shift_val [0:MAX_DR-1]  // 0..26, 5 bits
);

    integer i;

    always @(*) begin
        // defaults (don't-care lanes)
        for (i = 0; i < MAX_DR; i = i + 1) begin
            col_idx[i]   = 5'd0;
            shift_val[i] = 5'd0;
        end
        case (m_base)
            4'd0: begin
                row_weight = 4'd7;
                col_idx[0] = 5'd0; shift_val[0] = 5'd0;
                col_idx[1] = 5'd4; shift_val[1] = 5'd0;
                col_idx[2] = 5'd5; shift_val[2] = 5'd0;
                col_idx[3] = 5'd8; shift_val[3] = 5'd0;
                col_idx[4] = 5'd11; shift_val[4] = 5'd0;
                col_idx[5] = 5'd12; shift_val[5] = 5'd1;
                col_idx[6] = 5'd13; shift_val[6] = 5'd0;
            end
            4'd1: begin
                row_weight = 4'd8;
                col_idx[0] = 5'd0; shift_val[0] = 5'd22;
                col_idx[1] = 5'd1; shift_val[1] = 5'd0;
                col_idx[2] = 5'd4; shift_val[2] = 5'd17;
                col_idx[3] = 5'd6; shift_val[3] = 5'd0;
                col_idx[4] = 5'd7; shift_val[4] = 5'd0;
                col_idx[5] = 5'd8; shift_val[5] = 5'd12;
                col_idx[6] = 5'd13; shift_val[6] = 5'd0;
                col_idx[7] = 5'd14; shift_val[7] = 5'd0;
            end
            4'd2: begin
                row_weight = 4'd7;
                col_idx[0] = 5'd0; shift_val[0] = 5'd6;
                col_idx[1] = 5'd2; shift_val[1] = 5'd0;
                col_idx[2] = 5'd4; shift_val[2] = 5'd10;
                col_idx[3] = 5'd8; shift_val[3] = 5'd24;
                col_idx[4] = 5'd10; shift_val[4] = 5'd0;
                col_idx[5] = 5'd14; shift_val[5] = 5'd0;
                col_idx[6] = 5'd15; shift_val[6] = 5'd0;
            end
            4'd3: begin
                row_weight = 4'd7;
                col_idx[0] = 5'd0; shift_val[0] = 5'd2;
                col_idx[1] = 5'd3; shift_val[1] = 5'd0;
                col_idx[2] = 5'd4; shift_val[2] = 5'd20;
                col_idx[3] = 5'd8; shift_val[3] = 5'd25;
                col_idx[4] = 5'd9; shift_val[4] = 5'd0;
                col_idx[5] = 5'd15; shift_val[5] = 5'd0;
                col_idx[6] = 5'd16; shift_val[6] = 5'd0;
            end
            4'd4: begin
                row_weight = 4'd7;
                col_idx[0] = 5'd0; shift_val[0] = 5'd23;
                col_idx[1] = 5'd4; shift_val[1] = 5'd3;
                col_idx[2] = 5'd8; shift_val[2] = 5'd0;
                col_idx[3] = 5'd10; shift_val[3] = 5'd9;
                col_idx[4] = 5'd11; shift_val[4] = 5'd11;
                col_idx[5] = 5'd16; shift_val[5] = 5'd0;
                col_idx[6] = 5'd17; shift_val[6] = 5'd0;
            end
            4'd5: begin
                row_weight = 4'd8;
                col_idx[0] = 5'd0; shift_val[0] = 5'd24;
                col_idx[1] = 5'd2; shift_val[1] = 5'd23;
                col_idx[2] = 5'd3; shift_val[2] = 5'd1;
                col_idx[3] = 5'd4; shift_val[3] = 5'd17;
                col_idx[4] = 5'd6; shift_val[4] = 5'd3;
                col_idx[5] = 5'd8; shift_val[5] = 5'd10;
                col_idx[6] = 5'd17; shift_val[6] = 5'd0;
                col_idx[7] = 5'd18; shift_val[7] = 5'd0;
            end
            4'd6: begin
                row_weight = 4'd7;
                col_idx[0] = 5'd0; shift_val[0] = 5'd25;
                col_idx[1] = 5'd4; shift_val[1] = 5'd8;
                col_idx[2] = 5'd8; shift_val[2] = 5'd7;
                col_idx[3] = 5'd9; shift_val[3] = 5'd18;
                col_idx[4] = 5'd12; shift_val[4] = 5'd0;
                col_idx[5] = 5'd18; shift_val[5] = 5'd0;
                col_idx[6] = 5'd19; shift_val[6] = 5'd0;
            end
            4'd7: begin
                row_weight = 4'd7;
                col_idx[0] = 5'd0; shift_val[0] = 5'd13;
                col_idx[1] = 5'd1; shift_val[1] = 5'd24;
                col_idx[2] = 5'd4; shift_val[2] = 5'd0;
                col_idx[3] = 5'd6; shift_val[3] = 5'd8;
                col_idx[4] = 5'd8; shift_val[4] = 5'd6;
                col_idx[5] = 5'd19; shift_val[5] = 5'd0;
                col_idx[6] = 5'd20; shift_val[6] = 5'd0;
            end
            4'd8: begin
                row_weight = 4'd8;
                col_idx[0] = 5'd0; shift_val[0] = 5'd7;
                col_idx[1] = 5'd1; shift_val[1] = 5'd20;
                col_idx[2] = 5'd3; shift_val[2] = 5'd16;
                col_idx[3] = 5'd4; shift_val[3] = 5'd22;
                col_idx[4] = 5'd5; shift_val[4] = 5'd10;
                col_idx[5] = 5'd8; shift_val[5] = 5'd23;
                col_idx[6] = 5'd20; shift_val[6] = 5'd0;
                col_idx[7] = 5'd21; shift_val[7] = 5'd0;
            end
            4'd9: begin
                row_weight = 4'd7;
                col_idx[0] = 5'd0; shift_val[0] = 5'd11;
                col_idx[1] = 5'd4; shift_val[1] = 5'd19;
                col_idx[2] = 5'd8; shift_val[2] = 5'd13;
                col_idx[3] = 5'd10; shift_val[3] = 5'd3;
                col_idx[4] = 5'd11; shift_val[4] = 5'd17;
                col_idx[5] = 5'd21; shift_val[5] = 5'd0;
                col_idx[6] = 5'd22; shift_val[6] = 5'd0;
            end
            4'd10: begin
                row_weight = 4'd8;
                col_idx[0] = 5'd0; shift_val[0] = 5'd25;
                col_idx[1] = 5'd2; shift_val[1] = 5'd8;
                col_idx[2] = 5'd4; shift_val[2] = 5'd23;
                col_idx[3] = 5'd5; shift_val[3] = 5'd18;
                col_idx[4] = 5'd7; shift_val[4] = 5'd14;
                col_idx[5] = 5'd8; shift_val[5] = 5'd9;
                col_idx[6] = 5'd22; shift_val[6] = 5'd0;
                col_idx[7] = 5'd23; shift_val[7] = 5'd0;
            end
            4'd11: begin
                row_weight = 4'd7;
                col_idx[0] = 5'd0; shift_val[0] = 5'd3;
                col_idx[1] = 5'd4; shift_val[1] = 5'd16;
                col_idx[2] = 5'd7; shift_val[2] = 5'd2;
                col_idx[3] = 5'd8; shift_val[3] = 5'd25;
                col_idx[4] = 5'd9; shift_val[4] = 5'd5;
                col_idx[5] = 5'd12; shift_val[5] = 5'd1;
                col_idx[6] = 5'd23; shift_val[6] = 5'd0;
            end
            default: begin
                row_weight = 4'd0;
            end
        endcase
    end

endmodule
