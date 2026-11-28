# Out-of-context timing constraint: one clock, 5.000 ns = 200 MHz target.
# Change the period to explore other targets (the paper reports 192-240 MHz on this device).
create_clock -period 5.000 -name clk [get_ports clk]
