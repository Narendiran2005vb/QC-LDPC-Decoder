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

## FPGA and ASIC project report

The following report summary describes the later Verilog zed_soc_top implementation and the Cadence runs. Its FPGA measurements correspond to the saved results in results/fpga. The SystemVerilog source and build instructions above describe the earlier implementation summarized in result.md. The later implementation source is available in [Dharani Teja's project repository](https://github.com/Dharaniteja19/qc-ldpc-zedboard).

| Results | Files |
|---|---|
| Vivado implementation | [Reports and layout images](results/vivado) |
| Cadence Genus, Innovus and SimVision | [Reports and screenshots](results/cadence) |
| FPGA release | [Bitstream, checkpoint and checksums](results/fpga) |
| Functional verification | [Saved logs](results/verification) |
## Project report — Design and FPGA Implementation of an Optimized Min/Submin Check Node Unit for QC-LDPC Decoders

This project develops a shared minimum/second-minimum check-node unit, verifies its arithmetic against independent models, and integrates it into a pipelined QC-LDPC decoder. Implementation covers the ZedBoard FPGA and a 45 nm standard-cell ASIC flow.

This overview follows **QC_LDPC_Project_Report_v2.pdf**, dated 27 November 2026.

**Authors** — Dharani Teja M (124EC0016) and Narendiran VB (124EC0017)  
**Course** — VLSI System Design Practice, 2026–2027  
**Guide** — Dr. P Ranga Babu  
**Department** — Electronics and Communication Engineering, IIITDM Kurnool

## Configuration

| Parameter | Value |
|---|---|
| Code | IEEE 802.11n QC-LDPC, rate 1/2 |
| Codeword / information bits | 648 / 324 |
| Base matrix / lifting factor | 12 × 24 / 27 |
| Message representation | 8-bit signed fixed point |
| Active check degree | 7 or 8, with an 8-lane interface |
| Processing resources | 14 pipelined cores, two passes per base row |
| Schedule | Flooding with delta APP updates |
| Maximum iterations | 20 |
| FPGA | ZedBoard XC7Z020-CLG484-1, Vivado 2026.1 |
| ASIC | gsclib045, Genus 21.14 and Innovus 21.15 |

## Min/Submin algorithm

For incoming messages, the CNU computes the smallest magnitude, the second order statistic, one minimum index, and the XOR of all sign bits. Each outgoing lane selects the second minimum when its index matches the winning minimum index, and otherwise selects the first minimum. Its sign is the global parity XOR its own input sign.

Equal minima produce equal first and second minima, preserving the excluded-input result. Inactive lanes receive maximum positive magnitude and have masked write enables.

The pipelined path saturates VTC messages to −127 through +127. Magnitude correction uses u − (u >> 2), followed by clipping to 31. CTV messages therefore range from −31 to +31, and their differences fit the signed 7-bit delta path.

## Architecture

| Module | Function |
|---|---|
| check_node_unit.v | Minimum/subminimum reduction, index tracking, sign reconstruction and correction |
| pipe_cnu.v | Registered subtraction, saturation, minimum tree, correction and delta generation |
| ldpc_pipe_core.v | Fourteen cores, QC addressing, APP snapshot and accumulation banks, iteration and parity control |
| demo_rom.v | Stored channel LLRs and expected codewords |
| zed_demo_top.v | Clock generation, controls, frame loading, decoder and result checker |
| zed_soc_top.v | Autonomous decoder demonstration integrated with the configured Zynq PS7 |

The arithmetic pipeline has 12 registered stages. Fourteen cores process 27 lifted checks in two passes with the extra position masked. There are 24 issue slots per window, and drain and control extend the window to 39 clocks.

An APP snapshot supplies consistent inputs while a separate bank accumulates updates. APP storage uses registers and parallel read logic. Stored test frames use BRAM. The demonstration operates autonomously from the configured PS7.

## Functional verification

| Verification | Reported coverage | Outcome |
|---|---|---|
| Independent CNU model | 13,056 vectors over multiple widths and degrees | Pass |
| Directed CNU checks | 37 checks including ties, zero, extremes and correction modes | Pass |
| Streaming pipelined CNU | 20,000 vectors checking CTV, delta and parity alignment | Pass |
| Configurable array | 800 vectors | Pass |
| Full pipelined decoder | 12 frames against an independent model | Pass |
| Post-synthesis and post-route CNU | 20,000 vectors per netlist | Pass |
| Post-synthesis and post-route decoder | 12 frames per netlist | Pass |
| Board interface | Eight frames including loader, checker and LEDs | Pass |

Gate-level verification was functional. SDF-annotated timing simulation remains future work.

![CNU waveform](results/cadence/images/cnu_waveform.png)
![Pipelined CNU waveform](results/cadence/images/pipe_cnu_waveform.png)
![Decoder waveform](results/cadence/images/ldpc_pipe_core_waveform.png)

## FPGA implementation

The 100 MHz board oscillator drives an MMCM-generated 142.857 MHz decoder clock.

| Routed metric | Value |
|---|---:|
| Decoder period | 7.000 ns |
| Setup WNS / TNS | +0.172 ns / 0 ns |
| Hold WHS / THS | +0.023 ns / 0 ns |
| Failing setup / hold endpoints | 0 / 0 |
| LUTs | 37,126 (69.79%) |
| Slice registers | 27,103 (25.47%) |
| BRAM tiles | 3 |
| DSPs | 0 |
| DRC / methodology violations | 0 / 0 |
| Total estimated on-chip power | 2.456 W |
| Dynamic / static power | 2.288 W / 0.168 W |
| PS7 power contribution | 1.527 W |

The vectorless power estimate has low confidence. Laboratory power measurements and activity-based estimation remain pending. Timing closure was established at the reported 7 ns operating point.

![Vivado system schematic](results/vivado/images/vivado_top_schematic.png)
![Vivado device layout](results/vivado/images/vivado_device_layout.png)

## Cadence Genus synthesis

| Block | Constraint | Leaf cells | Cell area (µm²) | Setup slack | Estimated power (mW) |
|---|---|---:|---:|---:|---:|
| check_node_unit | 3.5 ns combinational maximum delay | 939 | 1,567.454 | +0.1 ps | 0.136 |
| pipe_cnu | 5 ns clock | 2,392 | 9,169.362 | +3,022.3 ps | 0.637 |
| ldpc_pipe_core | 5 ns clock | 119,117 | 434,615.994 | +2,195.7 ps | 30.365 |

![Genus decoder summary](results/cadence/images/ldpc_pipe_core_reports_summary.png)

## Cadence Innovus physical design

The flow includes floorplanning, placement, clock-tree synthesis for sequential blocks, routing, in-tool DRC and connectivity checks, and GDSII generation.

| Block | Instances | Setup slack | Hold slack | DRC / connectivity violations | Reported GDSII size |
|---|---:|---:|---:|---|---|
| check_node_unit | 1,734 | +0.132 ns | N/A, combinational | 0 / 0 | 1.1 MB |
| pipe_cnu | 3,947 | +2.997 ns | +0.002 ns | 0 / 0 | 2.4 MB |
| ldpc_pipe_core | 293,987 | +0.394 ns | −0.243 ns | 0 / 0 | 235 MB |

**The decoder core has an open post-route hold violation of −0.243 ns.** The report identifies clock skew between consecutive CTV delay-line stages and approximately 90.5% core density as contributing factors. Lower placement density, clock-skew control and further hold optimization are required.

GDSII sizes are reported project outcomes. The repository provides the associated reports and screenshots. Standalone LVS and foundry rule-deck DRC remain pending.

![Innovus decoder checks](results/cadence/images/ldpc_pipe_core_drc_timing.png)

## ZedBoard demonstration

Program the supplied bitstream through Vivado Hardware Manager over USB-JTAG.

| Control | Function |
|---|---|
| BTNR / BTNC | Reset / start |
| SW[2:0] | Select stored frame 0–7 |
| LED[3:0] | Iteration count saturated at 15 |
| LED[4] / LED[5] | Converged / zero bit errors |
| LED[6] / LED[7] | Done / busy |
| SW[7] / SW[6] | Error-count / exact iteration-count display |
| SW[5:3] | Diagnostic displays, keep off for normal status |

| Frame | Iterations | Converged | Bit errors |
|---|---:|---|---:|
| 0 | 4 | Yes | 0 |
| 1 | 3 | Yes | 0 |
| 2 | 3 | Yes | 0 |
| 3 | 6 | Yes | 0 |
| 4 | 7 | Yes | 0 |
| 5 | 14 | Yes | 0 |
| 6 | 20 | No | 2 |
| 7 | 20 | No | 95 |

These frame outcomes come from board-level simulation. Physical-board validation remains pending. The two difficult noisy frames agree with the model at the iteration limit.

## Remaining validation

- Test the generated bitstream on the physical ZedBoard.
- Close the full ASIC decoder's hold timing and rerun verification with SDF.
- Perform standalone LVS and rule-deck DRC.
- Measure board power and use representative switching activity for estimation.
- Investigate banked synchronous BRAM for APP storage with corresponding scheduling and verification changes.

