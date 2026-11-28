// // ctv_memory.v
// // Behavioral CTV memory: one signed value per (check node, lane), 324 x 8.
// // Cleared at start of decoding (r_mn initially zero), rewritten once per
// // check node per iteration. CTVs persist across iterations because eq. (2)
// // needs the previous iteration's contribution of the current check node.
// module ctv_memory #(
//     parameter DWIDTH = 8,
//     parameter NUM_CN = 324,
//     parameter MAX_DR = 8,
//     parameter CN_W   = 9
// ) (
//     input  wire                     clk,
//     input  wire                     clear_en,
//     input  wire [CN_W-1:0]          cn_addr,
//     input  wire                     wr_en,
//     input  wire signed [DWIDTH-1:0] wr_data [0:MAX_DR-1],
//     output reg  signed [DWIDTH-1:0] rd_data [0:MAX_DR-1]
// );
//     reg signed [DWIDTH-1:0] mem [0:NUM_CN-1][0:MAX_DR-1];
//     integer i, j;
//     always @(posedge clk) begin
//         if (clear_en) begin
//             for (i = 0; i < NUM_CN; i = i + 1)
//                 for (j = 0; j < MAX_DR; j = j + 1) mem[i][j] <= 0;
//         end else if (wr_en) begin
//             for (j = 0; j < MAX_DR; j = j + 1) mem[cn_addr][j] <= wr_data[j];
//         end
//     end
//     always @(*) begin
//         for (j = 0; j < MAX_DR; j = j + 1) rd_data[j] = mem[cn_addr][j];
//     end
// endmodule


// ctv_memory.v
// 27-bank CTV memory architecture
// Based on Section B: Storage of the parity-check matrix,
// the CTV node and the APP in memory.
//
// IEEE 802.11n QC-LDPC:
// N = 648
// Z = 27
// Base matrix = 12 x 24
// Number of parity-check rows = 324
//
// Memory organization:
// 27 banks
// Each bank: 12 rows x 8 lanes x 8 bits
//
// Address mapping:
// bank_index = cn_addr % Z
// row_index  = cn_addr / Z
//
// Existing module ports are preserved.

module ctv_memory #(
    parameter DWIDTH = 8,
    parameter NUM_CN = 324,
    parameter MAX_DR = 8,
    parameter CN_W   = 9,
    parameter Z      = 27
) (
    input  wire                     clk,
    input  wire                     clear_en,
    input  wire [CN_W-1:0]          cn_addr,
    input  wire                     wr_en,
    input  wire signed [DWIDTH-1:0] wr_data [0:MAX_DR-1],
    output reg  signed [DWIDTH-1:0] rd_data [0:MAX_DR-1]
);

    // Number of base-matrix parity-check rows
    localparam BASE_ROWS = NUM_CN / Z;

    // 27 independent CTV memory banks
    // Each bank contains BASE_ROWS x MAX_DR entries.
    reg signed [DWIDTH-1:0] mem
        [0:Z-1]
        [0:BASE_ROWS-1]
        [0:MAX_DR-1];

    // Decode check-node address into bank and row
    wire [CN_W-1:0] bank_index;
    wire [CN_W-1:0] row_index;

    assign bank_index = cn_addr % Z;
    assign row_index  = cn_addr / Z;

    integer i, j, k;

    // ------------------------------------------------
    // WRITE / CLEAR OPERATION
    // ------------------------------------------------

    always @(posedge clk) begin

        if (clear_en) begin

            // Clear all 27 banks
            for (i = 0; i < Z; i = i + 1) begin
                for (j = 0; j < BASE_ROWS; j = j + 1) begin
                    for (k = 0; k < MAX_DR; k = k + 1) begin
                        mem[i][j][k] <= 0;
                    end
                end
            end

        end

        else if (wr_en && (cn_addr < NUM_CN)) begin

            // Write all 8 CTV lanes into selected bank
            for (k = 0; k < MAX_DR; k = k + 1) begin
                mem[bank_index][row_index][k] <= wr_data[k];
            end

        end

    end

    // ------------------------------------------------
    // READ OPERATION
    // ------------------------------------------------

    always @(*) begin

        for (j = 0; j < MAX_DR; j = j + 1) begin

            if (cn_addr < NUM_CN)
                rd_data[j] = mem[bank_index][row_index][j];
            else
                rd_data[j] = 0;

        end

    end

endmodule

