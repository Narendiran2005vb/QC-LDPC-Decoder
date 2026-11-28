// Lint-only stand-ins for the two Xilinx primitives used by zed_demo_top (the real ones come with Vivado).
module MMCME2_BASE #(parameter BANDWIDTH = "OPTIMIZED", parameter integer DIVCLK_DIVIDE = 1, parameter real CLKFBOUT_MULT_F = 5.0,
                     parameter real CLKIN1_PERIOD = 0.0, parameter real CLKOUT0_DIVIDE_F = 1.0)
    (input CLKIN1, input CLKFBIN, output CLKFBOUT, output CLKOUT0, output LOCKED, input PWRDWN, input RST);
    assign CLKFBOUT = CLKIN1; assign CLKOUT0 = CLKIN1; assign LOCKED = 1'b1;
endmodule
module BUFG (input I, output O); assign O = I; endmodule
