// addr_shifter.v
// Resolves raw (column, shift) pairs from check_matrix_rom into final APP
// memory addresses, for the check node currently being processed.
//
// Each base-matrix entry (col j, shift s) expands to a ZxZ circulant block:
// a Z-size identity matrix shifted right by s columns. Within that block,
// check-node row "z_offset" (0..Z-1) has its single 1 at local column
// (z_offset + s) mod Z. The corresponding GLOBAL variable-node address is:
//
//     addr = j*Z + ((z_offset + s) mod Z)
//
// This module is intentionally the single point where that modular
// arithmetic happens, kept separate from check_matrix_rom (which just
// stores the base-matrix table) -- in the future z=27-way parallel version,
// this is the block that becomes a real barrel shifter operating on a
// Z-wide APP vector instead of producing one scalar address per lane.

module addr_shifter #(
    parameter MAX_DR = 8,
    parameter Z      = 27,
    parameter ZBITS  = 5,   // ceil(log2(27)) = 5
    parameter ADDR_W = 10   // ceil(log2(648)) = 10
) (
    input  wire [ZBITS-1:0] z_offset,              // 0..26: which check node within the base row
    input  wire [3:0]       row_weight,
    input  wire [4:0]       col_idx   [0:MAX_DR-1],
    input  wire [4:0]       shift_val [0:MAX_DR-1],
    output reg  [ADDR_W-1:0] addr     [0:MAX_DR-1],
    output reg               addr_valid[0:MAX_DR-1]
);

    integer k;
    reg [ADDR_W-1:0] local_col; // z_offset + shift_val can reach 26+26 = 52 before the mod

    always @(*) begin
        for (k = 0; k < MAX_DR; k = k + 1) begin
            // defaults first, so every path assigns every signal (no latches)
            local_col     = {ADDR_W{1'b0}};
            addr[k]       = {ADDR_W{1'b0}};
            addr_valid[k] = 1'b0;
            if (k < row_weight) begin
                local_col = {{(ADDR_W-5){1'b0}}, z_offset} + {{(ADDR_W-5){1'b0}}, shift_val[k]};
                if (local_col >= Z)
                    local_col = local_col - Z;
                addr[k]       = col_idx[k] * Z + local_col;
                addr_valid[k] = 1'b1;
            end
        end
    end

endmodule
