`timescale 1ns/1ps

module tb_addr_gen;

    localparam MAX_DR = 8;
    localparam Z      = 27;
    localparam ADDR_W = 10;

    reg  [3:0] m_base;
    reg  [4:0] z_offset;

    wire [3:0] row_weight;
    wire [4:0] col_idx   [0:MAX_DR-1];
    wire [4:0] shift_val [0:MAX_DR-1];
    wire [ADDR_W-1:0] addr      [0:MAX_DR-1];
    wire              addr_valid[0:MAX_DR-1];

        wire [(4+1)*((MAX_DR-1)+1)-1:0] adapt_rom_col_idx;
    genvar gen_adapt_rom_col_idx;
    generate for (gen_adapt_rom_col_idx=0; gen_adapt_rom_col_idx<(MAX_DR-1)+1; gen_adapt_rom_col_idx=gen_adapt_rom_col_idx+1) begin : bridge_adapt_rom_col_idx
        assign col_idx[gen_adapt_rom_col_idx] = adapt_rom_col_idx[gen_adapt_rom_col_idx*(4+1) +: (4+1)];
    end endgenerate
    wire [(4+1)*((MAX_DR-1)+1)-1:0] adapt_rom_shift_val;
    genvar gen_adapt_rom_shift_val;
    generate for (gen_adapt_rom_shift_val=0; gen_adapt_rom_shift_val<(MAX_DR-1)+1; gen_adapt_rom_shift_val=gen_adapt_rom_shift_val+1) begin : bridge_adapt_rom_shift_val
        assign shift_val[gen_adapt_rom_shift_val] = adapt_rom_shift_val[gen_adapt_rom_shift_val*(4+1) +: (4+1)];
    end endgenerate
check_matrix_rom #(.MAX_DR(MAX_DR)) rom (
        .m_base(m_base), .row_weight(row_weight),
        .col_idx_flat(adapt_rom_col_idx), .shift_val_flat(adapt_rom_shift_val)
    );

        wire [(4+1)*((MAX_DR-1)+1)-1:0] adapt_shifter_col_idx;
    genvar gen_adapt_shifter_col_idx;
    generate for (gen_adapt_shifter_col_idx=0; gen_adapt_shifter_col_idx<(MAX_DR-1)+1; gen_adapt_shifter_col_idx=gen_adapt_shifter_col_idx+1) begin : bridge_adapt_shifter_col_idx
        assign adapt_shifter_col_idx[gen_adapt_shifter_col_idx*(4+1) +: (4+1)] = col_idx[gen_adapt_shifter_col_idx];
    end endgenerate
    wire [(4+1)*((MAX_DR-1)+1)-1:0] adapt_shifter_shift_val;
    genvar gen_adapt_shifter_shift_val;
    generate for (gen_adapt_shifter_shift_val=0; gen_adapt_shifter_shift_val<(MAX_DR-1)+1; gen_adapt_shifter_shift_val=gen_adapt_shifter_shift_val+1) begin : bridge_adapt_shifter_shift_val
        assign adapt_shifter_shift_val[gen_adapt_shifter_shift_val*(4+1) +: (4+1)] = shift_val[gen_adapt_shifter_shift_val];
    end endgenerate
    wire [(ADDR_W-1+1)*((MAX_DR-1)+1)-1:0] adapt_shifter_addr;
    genvar gen_adapt_shifter_addr;
    generate for (gen_adapt_shifter_addr=0; gen_adapt_shifter_addr<(MAX_DR-1)+1; gen_adapt_shifter_addr=gen_adapt_shifter_addr+1) begin : bridge_adapt_shifter_addr
        assign addr[gen_adapt_shifter_addr] = adapt_shifter_addr[gen_adapt_shifter_addr*(ADDR_W-1+1) +: (ADDR_W-1+1)];
    end endgenerate
    wire [1*((MAX_DR-1)+1)-1:0] adapt_shifter_addr_valid;
    genvar gen_adapt_shifter_addr_valid;
    generate for (gen_adapt_shifter_addr_valid=0; gen_adapt_shifter_addr_valid<(MAX_DR-1)+1; gen_adapt_shifter_addr_valid=gen_adapt_shifter_addr_valid+1) begin : bridge_adapt_shifter_addr_valid
        assign addr_valid[gen_adapt_shifter_addr_valid] = adapt_shifter_addr_valid[gen_adapt_shifter_addr_valid*1 +: 1];
    end endgenerate
addr_shifter #(.MAX_DR(MAX_DR), .Z(Z), .ADDR_W(ADDR_W)) shifter (
        .z_offset(z_offset), .row_weight(row_weight),
        .col_idx_flat(adapt_shifter_col_idx), .shift_val_flat(adapt_shifter_shift_val),
        .addr_flat(adapt_shifter_addr), .addr_valid_flat(adapt_shifter_addr_valid)
    );

    // Reference table: "m_base z_offset addr0 addr1 ... addr(rw-1)" per line, 324 lines
    reg [31:0] ref_mbase   [0:323];
    reg [31:0] ref_zoffset [0:323];
    reg [31:0] ref_addrs   [0:323][0:MAX_DR-1];
    reg [31:0] ref_count   [0:323];

    integer fd, code, line, k, got;
    integer errors, tests;
    integer tmp_mbase, tmp_zoffset;
    integer tmp_a0, tmp_a1, tmp_a2, tmp_a3, tmp_a4, tmp_a5, tmp_a6, tmp_a7;

    // sorted copies for order-independent comparison
    reg [31:0] dut_sorted [0:MAX_DR-1];
    reg [31:0] ref_sorted [0:MAX_DR-1];
    integer a, b, tmp;

    integer sx, sy;
    reg [31:0] stmp;

    initial begin
        // Parse sim/addr_ref_table.txt by reading ints with $fscanf
        fd = $fopen("sim/addr_ref_table.txt", "r");
        if (fd == 0) begin
            $display("ERROR: could not open sim/addr_ref_table.txt");
            $finish;
        end
        // Fixed-width format: every line has exactly 10 ints
        // (m_base z_offset addr0..addr7, addr padded with -1 sentinel).
        // No line-boundary guessing needed -- fscanf just reads 10 at a time.
        // (Read into plain scalars first -- this simulator won't accept a
        // variable-indexed array element directly as an $fscanf output arg.)
        for (line = 0; line < 324; line = line + 1) begin
            code = $fscanf(fd, "%d %d %d %d %d %d %d %d %d %d",
                            tmp_mbase, tmp_zoffset,
                            tmp_a0, tmp_a1, tmp_a2, tmp_a3, tmp_a4, tmp_a5, tmp_a6, tmp_a7);
            if (code != 10) begin
                $display("ERROR: malformed line %0d in reference table (got %0d fields)", line, code);
                $finish;
            end
            ref_mbase[line]   = tmp_mbase;
            ref_zoffset[line] = tmp_zoffset;
            ref_addrs[line][0] = (tmp_a0 == -1) ? 32'hFFFFFFFF : tmp_a0;
            ref_addrs[line][1] = (tmp_a1 == -1) ? 32'hFFFFFFFF : tmp_a1;
            ref_addrs[line][2] = (tmp_a2 == -1) ? 32'hFFFFFFFF : tmp_a2;
            ref_addrs[line][3] = (tmp_a3 == -1) ? 32'hFFFFFFFF : tmp_a3;
            ref_addrs[line][4] = (tmp_a4 == -1) ? 32'hFFFFFFFF : tmp_a4;
            ref_addrs[line][5] = (tmp_a5 == -1) ? 32'hFFFFFFFF : tmp_a5;
            ref_addrs[line][6] = (tmp_a6 == -1) ? 32'hFFFFFFFF : tmp_a6;
            ref_addrs[line][7] = (tmp_a7 == -1) ? 32'hFFFFFFFF : tmp_a7;
        end
        $fclose(fd);
        $display("Loaded reference table (first line: m_base=%0d z_offset=%0d addr0=%0d)",
                  ref_mbase[0], ref_zoffset[0], ref_addrs[0][0]);

        errors = 0; tests = 0;
        for (line = 0; line < 324; line = line + 1) begin
            m_base   = ref_mbase[line][3:0];
            z_offset = ref_zoffset[line][4:0];
            #1;
            tests = tests + 1;

            // count expected addrs for this line
            got = 0;
            for (k = 0; k < MAX_DR; k = k + 1)
                if (ref_addrs[line][k] != 32'hFFFFFFFF) got = got + 1;

            if (got !== row_weight) begin
                errors = errors + 1;
                $display("MISMATCH row_weight at m_base=%0d z_offset=%0d: dut=%0d ref=%0d",
                          m_base, z_offset, row_weight, got);
            end

            for (k = 0; k < MAX_DR; k = k + 1) begin
                dut_sorted[k] = (k < row_weight) ? addr[k] : 32'hFFFFFFFF;
                ref_sorted[k] = ref_addrs[line][k];
            end
            // inline bubble sort (task array ports unsupported in this simulator)
            for (sx = 0; sx < MAX_DR; sx = sx + 1)
                for (sy = sx+1; sy < MAX_DR; sy = sy + 1) begin
                    if (dut_sorted[sy] < dut_sorted[sx]) begin
                        stmp = dut_sorted[sx]; dut_sorted[sx] = dut_sorted[sy]; dut_sorted[sy] = stmp;
                    end
                    if (ref_sorted[sy] < ref_sorted[sx]) begin
                        stmp = ref_sorted[sx]; ref_sorted[sx] = ref_sorted[sy]; ref_sorted[sy] = stmp;
                    end
                end

            for (k = 0; k < got; k = k + 1) begin
                if (dut_sorted[k] !== ref_sorted[k]) begin
                    errors = errors + 1;
                    $display("MISMATCH addr set at m_base=%0d z_offset=%0d lane(sorted)=%0d dut=%0d ref=%0d",
                              m_base, z_offset, k, dut_sorted[k], ref_sorted[k]);
                end
            end
        end

        if (errors == 0)
            $display("\nPASS: all %0d check-node address sets (full 324-row sweep) matched the reference H matrix.", tests);
        else
            $display("\nFAIL: %0d mismatches across %0d tests.", errors, tests);

        $finish;
    end

endmodule
