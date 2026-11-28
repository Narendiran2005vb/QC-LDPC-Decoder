// app_memory.v
// Behavioral APP (a-posteriori LLR) memory: one signed value per variable node.
// Single-cycle write of up to 8 lanes (one check node's connections), combinational
// 8-lane read, plus a full-vector read port for the hard decision / parity check.
// Simple register-array model (not a BRAM inference template) per project choice.
module app_memory #(
    parameter DWIDTH = 8,
    parameter N      = 648,
    parameter ADDR_W = 10
) (
    input  wire                      clk,
    input  wire                      load_en,
    input  wire signed [DWIDTH-1:0]  load_data [0:N-1],
    input  wire [ADDR_W-1:0]         wr_addr  [0:7],
    input  wire                      wr_en    [0:7],
    input  wire signed [DWIDTH-1:0]  wr_data  [0:7],
    input  wire [ADDR_W-1:0]         rd_addr  [0:7],
    output reg  signed [DWIDTH-1:0]  rd_data  [0:7],
    output reg  signed [DWIDTH-1:0]  app_out  [0:N-1]
);
    reg signed [DWIDTH-1:0] mem [0:N-1];
    integer i;
    always @(posedge clk) begin
        if (load_en) begin
            for (i = 0; i < N; i = i + 1) mem[i] <= load_data[i];
        end else begin
            for (i = 0; i < 8; i = i + 1)
                if (wr_en[i]) mem[wr_addr[i]] <= wr_data[i];
        end
    end
    always @(*) begin
        for (i = 0; i < 8; i = i + 1) rd_data[i] = mem[rd_addr[i]];
        for (i = 0; i < N; i = i + 1) app_out[i] = mem[i];
    end
endmodule
