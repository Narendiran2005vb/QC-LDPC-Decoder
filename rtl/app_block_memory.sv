// app_block_memory.v -- APP memory organised as NB = N/Z blocks, each block one Z-wide word
// (paper Fig. 1: "BRAM APP, K = N/z blocks"). Block j holds APP[j*Z + t], t = 0..Z-1, with
// element t at bits [t*DW +: DW]. Eight read ports and eight write ports serve the (up to) eight
// blocks one base-matrix row touches. Behavioral register array, as agreed for this stage.
module app_block_memory #(
    parameter DW = 8,
    parameter Z  = 27,
    parameter NB = 24,
    parameter N  = 648
) (
    input  wire                clk,
    input  wire                load_en,
    input  wire [N*DW-1:0]     load_flat,
    input  wire [4:0]          rd_blk [0:7],
    output reg  [Z*DW-1:0]     rd_vec [0:7],
    input  wire [4:0]          wr_blk [0:7],
    input  wire                wr_en  [0:7],
    input  wire [Z*DW-1:0]     wr_vec [0:7],
    output wire [N*DW-1:0]     app_flat
);
    reg [Z*DW-1:0] mem [0:NB-1];
    integer i;

    always @(posedge clk) begin
        if (load_en) begin
            for (i = 0; i < NB; i = i + 1)
                mem[i] <= load_flat[i*Z*DW +: Z*DW];
        end else begin
            for (i = 0; i < 8; i = i + 1)
                if (wr_en[i]) mem[wr_blk[i]] <= wr_vec[i];
        end
    end

    always @(*)
        for (i = 0; i < 8; i = i + 1)
            rd_vec[i] = mem[rd_blk[i]];

    genvar g;
    generate
        for (g = 0; g < NB; g = g + 1) begin : flat
            assign app_flat[g*Z*DW +: Z*DW] = mem[g];
        end
    endgenerate
endmodule
