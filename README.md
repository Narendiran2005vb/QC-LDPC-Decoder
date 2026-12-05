# IEEE 802.11n QC-LDPC decoder

This repository contains the **SystemVerilog project used for the saved Vivado results**. It preserves the working `rtl/*.sv` sources and `tb/*.v` testbenches. The board implementation uses a 648-bit, rate-1/2 QC-LDPC code (`Z=27`, 12 × 24 base matrix) on a ZedBoard (`xc7z020clg484-1`).

Start with [result.md](result.md) for the measured comparison of `board`, `pipe`, `zed`, and `serial`. The `par` report directory is empty, so it has no result to compare.

## Project layout

| Path | What it contains |
| --- | --- |
| `rtl/` | 19 canonical SystemVerilog `.sv` files. `zed_demo_top` is the board top. |
| `tb/` | Ten `.v` testbenches, compiled with SystemVerilog support when they connect to `.sv` modules. |
| `matrix/` | IEEE 802.11n rate-1/2 base parity-check matrix. |
| `python/` | Reference decoders and generators for frames, ROM contents, and generated RTL. Requires NumPy. |
| `sim/` | Shell regressions, checked-in vectors, model outputs, and saved demo comparison. |
| `vivado/` | Build and simulation Tcl scripts, XDC constraints, and saved `reports_<type>/` results. See [Vivado instructions](vivado/README.md). |
| `synth_genus.tcl` | Separate ASIC core synthesis experiment; it is not the source of the FPGA results in `result.md`. |

## Decoder variants

| Type | Top module | Role |
| --- | --- | --- |
| `board` | `zed_demo_top` | Full ZedBoard demo: MMCM, test-frame ROM, loader, pipelined decoder, checker, switches, LEDs. |
| `pipe` | `ldpc_pipe_core` | Out-of-context pipelined decoder; flooding schedule, 14 check-node cores, two passes, 39 clocks per iteration. |
| `zed` | `ldpc_decoder_zed` | Generated 27-way layered core with matrix connections compiled into wiring. |
| `serial` | `ldpc_decoder_top` | One check-node layered decoder. |
| `par` | `ldpc_decoder_par` | Generic 27-way parallel core; included in source, but no saved result in `reports_par/`. |

The board's 100 MHz input is `GCLK`. Its MMCM uses `CLK_DIV=7` in `rtl/zed_demo_top.sv`, giving the implemented decoder clock **142.857 MHz (7 ns)**. The `pipe`, `zed`, and `serial` out-of-context reports instead use a **200 MHz (5 ns)** direct `clk` constraint. Their timing results must be compared with this difference in mind.

## Reproduce the board build

Install Vivado for the Zynq-7020 target. Run from the repository root:

```sh
vivado -mode batch -source vivado/build_board.tcl
```

This creates `vivado/proj_board/`, runs synthesis and implementation, writes a bitstream, and refreshes `vivado/reports_board/`. Generated project files and checkpoints are ignored by Git; the human-readable `.rpt` files are tracked. The board flow uses `vivado/zed_demo.xdc` to constrain `GCLK` at 10 ns. Do not add `vivado/clk.xdc` to the board project; it applies to out-of-context cores with a `clk` port. Confirm the board pin assignments against the ZedBoard master XDC before programming hardware.

## Run simulations and models

Install Python 3, NumPy (`python3 -m pip install -r requirements.txt`), Icarus Verilog, and `vvp`. Run from the repository root:

```sh
sh sim/run_regression_demo.sh
sh sim/run_regression_pipe.sh
sh sim/run_regression_zed.sh
sh sim/run_regression_par.sh
sh sim/run_regression.sh
```

The demo regression compares `sim/demo_rtl.txt` with `sim/demo_model.txt`; the saved files match on all eight frames. The scripts can regenerate vectors and RTL. Generators in `python/` now resolve paths from their own location and write `.sv` files, so inspect `git diff` after a regression before committing regenerated sources. These commands describe how to run the flows; only the saved demo comparison and reports are evidence included here.

## Other Vivado and Genus runs

See [vivado/README.md](vivado/README.md) for every type's synthesis, implementation, and XSIM commands. The `pipe`, `zed`, `serial`, and `par` cores are too wide for direct board I/O; `vivado/run_synth.tcl` uses out-of-context mode. `synth_genus.tcl` reads the pipelined core as SystemVerilog and needs an external standard-cell library directory through `GENUS_LIB_DIR`. No completed Genus result is included in the FPGA comparison.

## GitHub and preservation

This is a separate Git-ready copy. The Desktop working project was not edited, and a complete snapshot is stored in a separate backup folder. `.gitignore` excludes Vivado caches, generated projects, checkpoints, logs, and simulator binaries while retaining all available result reports. After reviewing the staged files, create an empty GitHub repository and publish this copy:

```sh
git commit -m "Add LDPC decoder and Vivado comparisons"
git remote add origin <your-GitHub-repository-URL>
git push -u origin main
```

## Additional project implementation evidence

The later Verilog `zed_soc_top` implementation and Cadence ASIC runs are documented in [Dharani Teja's repository](https://github.com/Dharaniteja19/qc-ldpc-zedboard). Their saved evidence is collected here under [project_results](project_results). The board run targets a 7 ns decoder clock and reports +0.172 ns setup slack and +0.023 ns hold slack. The ASIC decoder core reports +0.394 ns setup slack and an open −0.243 ns hold violation.

| Stage | Evidence |
|---|---|
| [Vivado](project_results/vivado) | Timing, utilization, power, DRC, device layout and schematic |
| [Cadence](project_results/cadence) | Genus and Innovus reports, SimVision waveforms and layout screenshots |
| [FPGA](project_results/fpga) | Routed implementation reports |
| [Verification](project_results/verification) | Saved CNU, lane and pipeline logs |

<table>
<tr><td align="center"><a href="project_results/vivado/images/vivado_device_layout.png"><img src="project_results/vivado/images/vivado_device_layout.png" width="320" alt="Vivado device layout"></a><br><b>Vivado device layout</b></td><td align="center"><a href="project_results/cadence/images/ldpc_pipe_core_waveform.png"><img src="project_results/cadence/images/ldpc_pipe_core_waveform.png" width="320" alt="Decoder waveform"></a><br><b>Decoder waveform</b></td></tr>
<tr><td align="center"><a href="project_results/cadence/images/ldpc_pipe_core_drc_timing.png"><img src="project_results/cadence/images/ldpc_pipe_core_drc_timing.png" width="320" alt="Innovus timing and DRC"></a><br><b>Innovus timing and DRC</b></td></tr>
</table>

The results correspond to the later Verilog implementation. The existing SystemVerilog comparison in [result.md](result.md) remains the source for this repository's original board, pipe, zed and serial variants.

### Routed ZedBoard results

| Measurement | Result |
|---|---:|
| Decoder clock | 142.857 MHz (7 ns) |
| Setup WNS / hold WHS | +0.172 ns / +0.023 ns |
| Slice LUTs / registers | 37,126 / 27,103 |
| BRAM tiles / DSPs | 3 / 0 |
| DRC / methodology violations | 0 / 0 |
| Vectorless on-chip power estimate | 2.456 W |

The [timing](project_results/vivado/timing_impl.rpt), [utilization](project_results/vivado/util_impl.rpt), [power](project_results/vivado/power_impl.rpt), and [DRC](project_results/vivado/drc_impl.rpt) reports contain the saved implementation evidence.

<table>
<tr><td align="center"><a href="project_results/vivado/images/vivado_top_schematic.png"><img src="project_results/vivado/images/vivado_top_schematic.png" width="320" alt="Vivado top schematic"></a><br><b>Vivado top schematic</b></td><td align="center"><a href="project_results/vivado/images/vivado_device_layout.png"><img src="project_results/vivado/images/vivado_device_layout.png" width="320" alt="Vivado device layout"></a><br><b>Vivado device layout</b></td></tr>
</table>

### Cadence synthesis and physical design

| Block | Genus cell area (µm²) | Innovus setup slack | Innovus hold slack |
|---|---:|---:|---:|
| check_node_unit | 1,567.454 | +0.132 ns | N/A, combinational |
| pipe_cnu | 9,169.362 | +2.997 ns | +0.002 ns |
| ldpc_pipe_core | 434,615.994 | +0.394 ns | −0.243 ns |

All three blocks report zero Innovus DRC and connectivity violations. The full decoder's hold violation remains open. Its [post-route setup](project_results/cadence/ldpc_pipe_core_postroute_setup.rpt), [hold](project_results/cadence/ldpc_pipe_core_postroute_hold.rpt), [DRC](project_results/cadence/ldpc_pipe_core_drc.rpt), and [connectivity](project_results/cadence/ldpc_pipe_core_connectivity.rpt) reports provide the detailed results.

<table>
<tr><td align="center"><a href="project_results/cadence/images/cnu_reports_summary.png"><img src="project_results/cadence/images/cnu_reports_summary.png" width="320" alt="CNU Genus summary"></a><br><b>CNU Genus summary</b></td><td align="center"><a href="project_results/cadence/images/pipe_cnu_reports_summary.png"><img src="project_results/cadence/images/pipe_cnu_reports_summary.png" width="320" alt="Pipelined CNU Genus summary"></a><br><b>Pipelined CNU Genus summary</b></td></tr>
<tr><td align="center"><a href="project_results/cadence/images/ldpc_pipe_core_reports_summary.png"><img src="project_results/cadence/images/ldpc_pipe_core_reports_summary.png" width="320" alt="Decoder Genus summary"></a><br><b>Decoder Genus summary</b></td><td align="center"><a href="project_results/cadence/images/cnu_drc_timing.png"><img src="project_results/cadence/images/cnu_drc_timing.png" width="320" alt="CNU Innovus DRC and timing"></a><br><b>CNU Innovus DRC and timing</b></td></tr>
<tr><td align="center"><a href="project_results/cadence/images/pipe_cnu_drc_timing.png"><img src="project_results/cadence/images/pipe_cnu_drc_timing.png" width="320" alt="Pipelined CNU Innovus DRC and timing"></a><br><b>Pipelined CNU Innovus DRC and timing</b></td><td align="center"><a href="project_results/cadence/images/ldpc_pipe_core_drc_timing.png"><img src="project_results/cadence/images/ldpc_pipe_core_drc_timing.png" width="320" alt="Decoder Innovus DRC and timing"></a><br><b>Decoder Innovus DRC and timing</b></td></tr>
</table>

### Simulation images

The [verification logs](project_results/verification) contain the saved CNU, lane and pipeline checks. Board-level outcomes are simulation results; physical-board testing remains pending.

<table>
<tr><td align="center"><a href="project_results/cadence/images/cnu_waveform.png"><img src="project_results/cadence/images/cnu_waveform.png" width="320" alt="CNU waveform"></a><br><b>CNU waveform</b></td><td align="center"><a href="project_results/cadence/images/pipe_cnu_waveform.png"><img src="project_results/cadence/images/pipe_cnu_waveform.png" width="320" alt="Pipelined CNU waveform"></a><br><b>Pipelined CNU waveform</b></td></tr>
<tr><td align="center"><a href="project_results/cadence/images/ldpc_pipe_core_waveform.png"><img src="project_results/cadence/images/ldpc_pipe_core_waveform.png" width="320" alt="Decoder waveform"></a><br><b>Decoder waveform</b></td><td align="center"><a href="project_results/images/blk_2_sim_final_1.png"><img src="project_results/images/blk_2_sim_final_1.png" width="320" alt="Block simulation"></a><br><b>Block simulation</b></td></tr>
<tr><td align="center"><a href="project_results/images/final_sim_op_1.png"><img src="project_results/images/final_sim_op_1.png" width="320" alt="Final simulation output"></a><br><b>Final simulation output</b></td></tr>
</table>

### FPGA programming artifacts

The [ZedBoard bitstream](project_results/fpga/zed_soc_top.bit), [routed checkpoint](project_results/fpga/zed_soc_top_routed.dcp), and [checksums](project_results/fpga/SHA256SUMS.txt) accompany the later `zed_soc_top` implementation. The physical board test remains pending.

### Genus synthesis results

[Genus reports](project_results/genus/reports) contain area, cell, power, QoR and timing data for the standalone CNU, pipelined CNU and 14-core decoder.

<table>
<tr><td align="center"><a href="project_results/genus/images/cnu_schematic.gif"><img src="project_results/genus/images/cnu_schematic.gif" width="320" alt="Standalone CNU schematic"></a><br><b>Standalone CNU schematic</b></td><td align="center"><a href="project_results/genus/images/pipe_cnu_schematic.gif"><img src="project_results/genus/images/pipe_cnu_schematic.gif" width="320" alt="Pipelined CNU schematic"></a><br><b>Pipelined CNU schematic</b></td></tr>
<tr><td align="center"><a href="project_results/genus/images/ldpc_pipe_core_schematic.gif"><img src="project_results/genus/images/ldpc_pipe_core_schematic.gif" width="320" alt="Decoder schematic"></a><br><b>Decoder schematic</b></td><td align="center"><a href="project_results/genus/images/ldpc_pipe_core_timing_crit.png"><img src="project_results/genus/images/ldpc_pipe_core_timing_crit.png" width="320" alt="Decoder critical path"></a><br><b>Decoder critical path</b></td></tr>
</table>

### Innovus physical design results

[Innovus reports](project_results/innovus/reports) contain post-route setup and hold, DRC, connectivity and implementation summaries. The full decoder has an open −0.243 ns hold violation.

<table>
<tr><td align="center"><a href="project_results/innovus/images/ldpc_pipe_core_floorplan.gif"><img src="project_results/innovus/images/ldpc_pipe_core_floorplan.gif" width="320" alt="Decoder floorplan"></a><br><b>Decoder floorplan</b></td><td align="center"><a href="project_results/innovus/images/ldpc_pipe_core_placed.gif"><img src="project_results/innovus/images/ldpc_pipe_core_placed.gif" width="320" alt="Decoder placement"></a><br><b>Decoder placement</b></td></tr>
<tr><td align="center"><a href="project_results/innovus/images/ldpc_pipe_core_cts.gif"><img src="project_results/innovus/images/ldpc_pipe_core_cts.gif" width="320" alt="Decoder clock tree"></a><br><b>Decoder clock tree</b></td><td align="center"><a href="project_results/innovus/images/ldpc_pipe_core_routed.gif"><img src="project_results/innovus/images/ldpc_pipe_core_routed.gif" width="320" alt="Decoder routing"></a><br><b>Decoder routing</b></td></tr>
<tr><td align="center"><a href="project_results/innovus/images/pipe_cnu_routed.gif"><img src="project_results/innovus/images/pipe_cnu_routed.gif" width="320" alt="Pipelined CNU routing"></a><br><b>Pipelined CNU routing</b></td></tr>
</table>
