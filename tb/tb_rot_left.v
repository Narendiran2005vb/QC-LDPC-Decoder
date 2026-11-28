`timescale 1ns/1ps
module tb_rot_left;
    localparam Z = 27, W = 8;
    reg  [Z*W-1:0] din;
    reg  [4:0]     sh;
    wire [Z*W-1:0] dout;
    wire [Z*W-1:0] back;
    reg  [4:0]     inv;
    rot_left #(.Z(Z), .W(W)) fwd (.din(din), .sh(sh), .dout(dout));
    rot_left #(.Z(Z), .W(W)) inv_r (.din(dout), .sh(inv), .dout(back));
    integer z, s, t, errors, tests;
    initial begin
        errors = 0; tests = 0;
        for (t = 0; t < 40; t = t + 1) begin
            for (z = 0; z < Z*W; z = z + 32) din[z +: 32] = $random;   // random vector (upper bits trimmed by width)
            for (s = 0; s < Z; s = s + 1) begin
                sh = s; inv = (s == 0) ? 0 : Z - s;
                #1; tests = tests + 1;
                for (z = 0; z < Z; z = z + 1)
                    if (dout[z*W +: W] !== din[((z + s) % Z)*W +: W]) begin
                        errors = errors + 1;
                        if (errors < 5) $display("MISMATCH s=%0d z=%0d", s, z);
                    end
                if (back !== din) begin errors = errors + 1; if (errors < 5) $display("ROUND TRIP FAIL s=%0d", s); end
            end
        end
        if (errors == 0) $display("PASS: all %0d rotations (shifts 0..26) and round trips correct.", tests);
        else $display("FAIL: %0d errors", errors);
        $finish;
    end
endmodule
