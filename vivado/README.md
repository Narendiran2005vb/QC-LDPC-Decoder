# Vivado flows

The board build is `vivado -mode batch -source vivado/build_board.tcl` from the repository root. It uses the `.sv` RTL files, top `zed_demo_top`, device `xc7z020clg484-1`, and `zed_demo.xdc`. The default `CLK_DIV=7` produces a 7 ns / 142.857 MHz decoder clock from the 10 ns / 100 MHz board clock.

`vivado/clk.xdc` is for an out-of-context core with a direct `clk` port. Do not use it with `zed_demo_top`, which has `GCLK` as its board clock port.

The six reports under `vivado/reports_board/` are saved implementation evidence from the original working snapshot. [Results and interpretation](../docs/RESULTS.md) gives the figures and their limits. Vivado projects, checkpoints, logs, and reports for other design variants are generated locally and ignored by Git.
