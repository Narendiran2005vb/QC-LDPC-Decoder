`timescale 1ns/1ps
// Board-level simulation: presses BTNC for each selected stored frame and prints what the LEDs show.
//   D <frame> <iterations> <converged> <pass> <bit_errors>      (same format as sim/demo_model.txt)
// Run a subset with +F0=<first> +F1=<last>.
module tb_zed_demo;
    reg GCLK = 0, BTNC = 0, BTNR = 1;
    reg [7:0] SW = 8'h00;
    wire [7:0] LED;
    zed_demo_top #(.USE_MMCM(0), .DEBOUNCE(3)) dut (.GCLK(GCLK), .BTNC(BTNC), .BTNR(BTNR), .SW(SW), .LED(LED));
    always #5 GCLK = ~GCLK;
    integer f, f0, f1, cyc;
    reg [7:0] st, er, it;
    initial begin
        if (!$value$plusargs("F0=%d", f0)) f0 = 0;
        if (!$value$plusargs("F1=%d", f1)) f1 = 7;
        repeat (8) @(posedge GCLK); BTNR = 0; repeat (8) @(posedge GCLK);
        for (f = f0; f <= f1; f = f + 1) begin
            SW = {5'b00000, f[2:0]};
            BTNC = 1; repeat (10) @(posedge GCLK); BTNC = 0;
            cyc = 0; while (!LED[7] && cyc < 100)  begin @(posedge GCLK); cyc = cyc + 1; end   // busy goes high
            cyc = 0; while (!LED[6] && cyc < 4000) begin @(posedge GCLK); cyc = cyc + 1; end   // done
            if (!LED[6]) begin $display("TIMEOUT on frame %0d", f); $finish; end
            st = LED; SW[6] = 1; repeat (3) @(posedge GCLK); it = LED; SW[6] = 0;
            SW[7] = 1; repeat (3) @(posedge GCLK); er = LED; SW[7] = 0;
            $display("D %0d %0d %0d %0d %0d", f, it[4:0], st[4], st[5], er);
            repeat (5) @(posedge GCLK);
        end
        $display("TB_DONE");
        $finish;
    end
endmodule
