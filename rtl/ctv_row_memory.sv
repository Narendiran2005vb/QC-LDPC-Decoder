// ctv_row_memory.v -- CTV storage for the parallel decoder: for each base row r and lane k one
// Z-wide word holding the 27 CTV messages of that (row, lane). 12 rows x 8 lanes = 96 words.
// Cleared at start (r_mn initially 0), rewritten once per base row per iteration.
module ctv_row_memory #(
    parameter DW     = 8,
    parameter Z      = 27,
    parameter BR     = 12,
    parameter MAX_DR = 8
) (
    input  wire            clk,
    input  wire            clear_en,
    input  wire [3:0]      row,
    input  wire            wr_en,
    input  wire [Z*DW-1:0] wr_vec [0:MAX_DR-1],
    output reg  [Z*DW-1:0] rd_vec [0:MAX_DR-1]
);
    reg [Z*DW-1:0] mem [0:BR*MAX_DR-1];
    integer i, k;

    always @(posedge clk) begin
        if (clear_en) begin
            for (i = 0; i < BR*MAX_DR; i = i + 1) mem[i] <= {Z*DW{1'b0}};
        end else if (wr_en) begin
            for (k = 0; k < MAX_DR; k = k + 1) mem[row*MAX_DR + k] <= wr_vec[k];
        end
    end

    always @(*)
        for (k = 0; k < MAX_DR; k = k + 1)
            rd_vec[k] = mem[row*MAX_DR + k];
endmodule
