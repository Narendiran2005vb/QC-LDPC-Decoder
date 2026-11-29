# Vivado usage

Run every command from the repository root. The RTL sources are `rtl/*.sv`; testbenches are `tb/*.v`. `common.tcl` selects the modules and top for each design. The build scripts read SystemVerilog even though testbenches have `.v` extensions.

## Board build (`board`)

```sh
vivado -mode batch -source vivado/build_board.tcl
vivado -mode batch -source vivado/run_sim.tcl -tclargs board
```

`build_board.tcl` selects `zed_demo_top`, device `xc7z020clg484-1`, and `zed_demo.xdc`. The board input `GCLK` is constrained to 10 ns; the MMCM produces a 7 ns / 142.857 MHz decoder clock with `CLK_DIV=7`. The script writes synthesis and implementation reports to `vivado/reports_board/`, then a bitstream under the ignored `vivado/proj_board/`. The six supplied `.rpt` files are tracked as the baseline used in [the comparison](../result.md).

## Out-of-context core runs (`pipe`, `zed`, `serial`, `par`)

```sh
vivado -mode batch -source vivado/run_synth.tcl -tclargs pipe impl
vivado -mode batch -source vivado/run_synth.tcl -tclargs zed impl
vivado -mode batch -source vivado/run_synth.tcl -tclargs serial
vivado -mode batch -source vivado/run_synth.tcl -tclargs par
```

`run_synth.tcl` selects each top but reads the `.sv` source tree with `read_verilog -sv`. It uses `clk.xdc`, a direct `clk` constraint of 5 ns (200 MHz), and out-of-context synthesis because the decoder ports exceed board I/O capacity. Adding `impl` runs opt/place/route and writes `timing_impl.rpt`, `util_impl.rpt`, and `power_impl.rpt`. Without `impl`, only synthesis reports are written. The supplied result sets contain board, pipe, and zed implementation reports; serial has synthesis reports only; `reports_par/` is empty. A failed timing or resource result is still useful evidence and is described in [result.md](../result.md).

Run XSIM for any variant with:

```sh
vivado -mode batch -source vivado/run_sim.tcl -tclargs pipe 4
vivado -mode batch -source vivado/run_sim.tcl -tclargs zed 4
vivado -mode batch -source vivado/run_sim.tcl -tclargs serial
vivado -mode batch -source vivado/run_sim.tcl -tclargs par 4
```

The `pipe`, `zed`, and `par` simulations use the checked-in `sim/` vectors by default; generate new ones with the corresponding `python/gen_*_frames.py` script. XSIM output projects (`vivado/proj_sim_*/`) are ignored by Git.

## Read a result

Open `vivado/reports_<type>/timing_synth.rpt` for the estimated post-synthesis slack and `timing_impl.rpt` for routed timing. Compare resource counts at the same stage with `util_synth.rpt` or `util_impl.rpt`. `power_impl.rpt` is an estimate whose confidence and activity assumptions are printed in that report. [result.md](../result.md) records the supplied figures, explains their limits, and compares the variants at their actual constraints.
