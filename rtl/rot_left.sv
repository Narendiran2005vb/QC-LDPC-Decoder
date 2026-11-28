// rot_left.v -- cyclic barrel shifter for a Z-element vector (Z need not be a power of 2).
// dout[z] = din[(z + sh) mod Z]. Built as a 5-stage logarithmic shifter: stage i rotates by 2^i
// when sh[i] = 1. Rotations compose additively mod Z, so any sh in 0..31 (we use 0..26) works.
// Rotating RIGHT by s is rot_left with sh = (Z - s) mod Z; the top level does that for write-back.
module rot_left #(
    parameter Z = 27,
    parameter W = 8
) (
    input  wire [Z*W-1:0] din,
    input  wire [4:0]     sh,
    output reg  [Z*W-1:0] dout
);
    function [Z*W-1:0] rot;
        input [Z*W-1:0] v;
        input integer   n;
        integer z;
        begin
            for (z = 0; z < Z; z = z + 1)
                rot[z*W +: W] = v[((z + n) % Z)*W +: W];
        end
    endfunction

    reg [Z*W-1:0] t;
    always @(*) begin
        t = din;
        if (sh[0]) t = rot(t, 1);
        if (sh[1]) t = rot(t, 2);
        if (sh[2]) t = rot(t, 4);
        if (sh[3]) t = rot(t, 8);
        if (sh[4]) t = rot(t, 16);
        dout = t;
    end
endmodule
