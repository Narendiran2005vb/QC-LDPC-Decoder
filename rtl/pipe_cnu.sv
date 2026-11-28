                                                       
module pipe_cnu #(
    parameter DW = 8
) (
    input  wire                clk,
    input  wire                zero,        // synchronously clears ctv_new_r (used to flush the CTV delay line)
    input  wire [8*DW-1:0]     a_in,        // 8 lanes of APP (lane k at [k*DW +: DW])
    input  wire [8*DW-1:0]     c_in,        // 8 lanes of old CTV
    input  wire [7:0]          lv,          // lane valid (row weight)
    output reg                 par_r,       // parity of this core's check on the hard decisions (valid t+2)
    output reg  [8*DW-1:0]     ctv_new_r,   // valid t+11
    output reg  [8*7-1:0]      delta_r      // 7-bit signed per lane, valid t+12
);
    localparam [DW-1:0] PMAX = {1'b0, {(DW-1){1'b1}}};      // +127
    localparam [DW-1:0] NMAX = {1'b1, {(DW-2){1'b0}}, 1'b1};// -127
    integer k;

    // ---------------- S1a: subtract + gated hard bits ----------------
    reg  signed [8*(DW+1)-1:0] diff_r;
    reg  [7:0]                 hb_r;
    reg  [7:0]                 lv1_r;
    always @(posedge clk) begin
        lv1_r <= lv;
        for (k = 0; k < 8; k = k + 1) begin
            diff_r[k*(DW+1) +: DW+1] <= $signed({a_in[k*DW+DW-1], a_in[k*DW +: DW]}) - $signed({c_in[k*DW+DW-1], c_in[k*DW +: DW]});
            // hard decision rule of the whole project: bit = 1 when APP <= 0 (so an APP of exactly 0 counts as 1)
            hb_r[k] <= lv[k] & (a_in[k*DW+DW-1] | (a_in[k*DW +: DW] == {DW{1'b0}}));
        end
    end

    // ---------------- S1b: symmetric saturation, unused lanes forced to +127; parity of the hard decisions ----------------
    reg  [8*DW-1:0] vtc_r;
    reg  [DW:0]     d;
    reg             ps, ns_;
    always @(posedge clk) begin
        par_r <= ^hb_r;
        for (k = 0; k < 8; k = k + 1) begin
            d   = diff_r[k*(DW+1) +: DW+1];
            ps  = ~d[DW] &  d[DW-1];
            ns_ =  d[DW] & (~d[DW-1] | (d[DW-2:0] == {(DW-1){1'b0}}));
            if (!lv1_r[k] || ps) vtc_r[k*DW +: DW] <= PMAX;
            else if (ns_)        vtc_r[k*DW +: DW] <= NMAX;
            else                 vtc_r[k*DW +: DW] <= d[DW-1:0];
        end
    end

    // ---------------- S2: magnitude, sign, XOR of signs ----------------
    reg [8*7-1:0] abs_r;
    reg [7:0]     sg_r;
    reg           gx_r;
    always @(posedge clk) begin
        gx_r <= ^{vtc_r[7*DW+DW-1], vtc_r[6*DW+DW-1], vtc_r[5*DW+DW-1], vtc_r[4*DW+DW-1],
                  vtc_r[3*DW+DW-1], vtc_r[2*DW+DW-1], vtc_r[1*DW+DW-1], vtc_r[DW-1]};
        for (k = 0; k < 8; k = k + 1) begin
            sg_r[k]          <= vtc_r[k*DW+DW-1];
            abs_r[k*7 +: 7]  <= vtc_r[k*DW+DW-1] ? (~vtc_r[k*DW +: 7] + 7'd1) : vtc_r[k*DW +: 7];
        end
    end

    // sign / XOR carried to S8 (5 more stages): plain shift register, no reset
    reg [8:0] sgc [0:4];
    always @(posedge clk) begin
        sgc[0] <= {gx_r, sg_r};
        for (k = 1; k < 5; k = k + 1) sgc[k] <= sgc[k-1];
    end

    // ---------------- S3: pairs (smallest, second smallest = the larger of the two, which lane) ----------------
    reg [4*7-1:0] am_r, as_r;
    reg [3:0]     ai_r;
    always @(posedge clk)
        for (k = 0; k < 4; k = k + 1) begin
            if (abs_r[(2*k)*7 +: 7] <= abs_r[(2*k+1)*7 +: 7]) begin
                am_r[k*7 +: 7] <= abs_r[(2*k)*7 +: 7];   as_r[k*7 +: 7] <= abs_r[(2*k+1)*7 +: 7];  ai_r[k] <= 1'b0;
            end else begin
                am_r[k*7 +: 7] <= abs_r[(2*k+1)*7 +: 7]; as_r[k*7 +: 7] <= abs_r[(2*k)*7 +: 7];    ai_r[k] <= 1'b1;
            end
        end

    // ---------------- S4: compare stage of the two quads (three comparisons in parallel) ----------------
    reg [2*7-1:0] qm1_r, qs1_r, qm2_r, qs2_r;       // the four values each quad merges
    reg [1:0]     qi1_r, qi2_r;                     // lane bit of each pair's winner
    reg [1:0]     qsel_r, qa_r, qb_r;
    always @(posedge clk)
        for (k = 0; k < 2; k = k + 1) begin
            qm1_r[k*7 +: 7] <= am_r[(2*k)*7 +: 7];   qs1_r[k*7 +: 7] <= as_r[(2*k)*7 +: 7];
            qm2_r[k*7 +: 7] <= am_r[(2*k+1)*7 +: 7]; qs2_r[k*7 +: 7] <= as_r[(2*k+1)*7 +: 7];
            qi1_r[k] <= ai_r[2*k];  qi2_r[k] <= ai_r[2*k+1];
            qsel_r[k] <= (am_r[(2*k)*7 +: 7] <= am_r[(2*k+1)*7 +: 7]);   // pair 1 holds the smallest
            qa_r[k]   <= (am_r[(2*k+1)*7 +: 7] < as_r[(2*k)*7 +: 7]);    // min(m2, s1) = m2
            qb_r[k]   <= (am_r[(2*k)*7 +: 7]   < as_r[(2*k+1)*7 +: 7]);  // min(m1, s2) = m1
        end

    // ---------------- S5: quad select ----------------
    reg [2*7-1:0] bm_r, bs_r;
    reg [3:0]     bi_r;                             // lane within the quad: {pair, bit}
    always @(posedge clk)
        for (k = 0; k < 2; k = k + 1) begin
            bm_r[k*7 +: 7] <= qsel_r[k] ? qm1_r[k*7 +: 7] : qm2_r[k*7 +: 7];
            bs_r[k*7 +: 7] <= qsel_r[k] ? (qa_r[k] ? qm2_r[k*7 +: 7] : qs1_r[k*7 +: 7])
                                        : (qb_r[k] ? qm1_r[k*7 +: 7] : qs2_r[k*7 +: 7]);
            bi_r[k*2 +: 2] <= qsel_r[k] ? {1'b0, qi1_r[k]} : {1'b1, qi2_r[k]};
        end

    // ---------------- S6: final compare ----------------
    reg [6:0] fm1_r, fs1_r, fm2_r, fs2_r;
    reg [1:0] fi1_r, fi2_r;
    reg       fsel_r, fa_r, fb_r;
    always @(posedge clk) begin
        fm1_r <= bm_r[6:0];  fs1_r <= bs_r[6:0];  fm2_r <= bm_r[13:7];  fs2_r <= bs_r[13:7];
        fi1_r <= bi_r[1:0];  fi2_r <= bi_r[3:2];
        fsel_r <= (bm_r[6:0] <= bm_r[13:7]);
        fa_r   <= (bm_r[13:7] < bs_r[6:0]);
        fb_r   <= (bm_r[6:0]  < bs_r[13:7]);
    end

    // ---------------- S7: final select ----------------
    reg [6:0] min1_r, min2_r;
    reg [2:0] ix_r;                                 // lane holding the smallest magnitude
    always @(posedge clk) begin
        min1_r <= fsel_r ? fm1_r : fm2_r;
        min2_r <= fsel_r ? (fa_r ? fm2_r : fs1_r) : (fb_r ? fm1_r : fs2_r);
        ix_r   <= fsel_r ? {1'b0, fi1_r} : {1'b1, fi2_r};
    end

    // ---------------- S8: alpha = 0.75 and per-lane output sign ----------------
    reg [6:0] o1_r, o2_r;
    reg [2:0] ix8_r;
    reg [7:0] ns8_r;
    always @(posedge clk) begin
        o1_r  <= min1_r - (min1_r >> 2);
        o2_r  <= min2_r - (min2_r >> 2);
        ix8_r <= ix_r;
        ns8_r <= {8{sgc[4][8]}} ^ sgc[4][7:0];
    end

    // ---------------- S9: per-lane magnitude (min2 for the argmin lane, min1 otherwise), clamp to 31 ----------------
    reg [8*5-1:0] mc_r;
    reg [7:0]     ns9_r;
    reg [6:0]     mg;
    always @(posedge clk) begin
        ns9_r <= ns8_r;
        for (k = 0; k < 8; k = k + 1) begin
            mg = (ix8_r == k) ? o2_r : o1_r;
            mc_r[k*5 +: 5] <= (mg[6] | mg[5]) ? 5'd31 : mg[4:0];
        end
    end

    // ---------------- S10: apply sign ----------------
    always @(posedge clk)
        for (k = 0; k < 8; k = k + 1)
            if (zero) ctv_new_r[k*DW +: DW] <= {DW{1'b0}};
            else      ctv_new_r[k*DW +: DW] <= ns9_r[k] ? (8'd0 - {3'b000, mc_r[k*5 +: 5]}) : {3'b000, mc_r[k*5 +: 5]};

    // ---------------- S11: delta = CTV_new - CTV_old (old CTV delayed 11 stages: SRL) ----------------
    reg [8*DW-1:0] cd [0:10];
    always @(posedge clk) begin
        cd[0] <= c_in;
        for (k = 1; k < 11; k = k + 1) cd[k] <= cd[k-1];
    end
    reg signed [DW:0] dl9;
    always @(posedge clk)
        for (k = 0; k < 8; k = k + 1) begin
            dl9 = $signed({ctv_new_r[k*DW+DW-1], ctv_new_r[k*DW +: DW]}) - $signed({cd[10][k*DW+DW-1], cd[10][k*DW +: DW]});
            delta_r[k*7 +: 7] <= dl9[6:0];
        end
endmodule
