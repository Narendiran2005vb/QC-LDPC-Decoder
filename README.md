# IEEE 802.11n QC-LDPC decoder

This repository is prepared from the working SystemVerilog project at `ldpc_decoder_wip_working/ldpc_decoder`. The original 19 `.sv` RTL files and ten `.v` testbenches are preserved. The ZedBoard implementation reports in `vivado/reports_board/` are included as measured evidence.

## Design

| Item | Value |
| --- | --- |
| Code | IEEE 802.11n QC-LDPC, rate 1/2 |
| Codeword / information length | 648 / 324 bits |
| Circulant size | 27 |
| Base matrix | 12 rows × 24 columns (`matrix/protoH_648_12.txt`) |
| Board top | `zed_demo_top` |
| Decoder in the board top | `ldpc_pipe_core` (default `PIPE=1`) |
| Pipelined core | 14 check-node cores, two passes, 39 clocks per iteration, up to 20 iterations |
| Board clock | `GCLK` = 100 MHz |
| Implemented decoder clock | MMCM output = 142.857 MHz (`CLK_DIV=7`) |

The board top contains a test-frame ROM, loader, decoder, output checker, switches, and LEDs. Other RTL variants are included for serial, generic parallel, and generated 27-way layered decoding. The pipelined core uses a flooding schedule with delta updates to the APP values. `rtl/` contains `.sv` files; `tb/` contains `.v` files.

## Layout

| Directory | Purpose |
| --- | --- |
| `rtl/` | Canonical SystemVerilog RTL; board source selection is in `vivado/build_board.tcl`. |
| `tb/` | Verilog testbenches. |
| `matrix/` | QC-LDPC base matrix. |
| `python/` | Bit-accurate models and vector/RTL generators. |
| `sim/` | Regression scripts, fixtures, and saved demo comparisons. |
| `vivado/` | Build, simulation, synthesis, constraints, and the six tracked `reports_board/*.rpt` reports. |
| `docs/RESULTS.md` | Results taken from the implementation reports and throughput calculation. |

## Measured board results

The supplied Vivado 2022.2 implementation report for `xc7z020clg484-1` (28 November 2026) shows **+0.098 ns worst setup slack** at a **7.000 ns / 142.857 MHz decoder clock**, with zero failing setup endpoints. It uses 37,131 slice LUTs, 27,151 slice registers, and three block-RAM tiles. The power report estimates 0.915 W total on-chip power with **Low** confidence. See [RESULTS.md](docs/RESULTS.md) for source names, detailed figures, and calculation limits.

The paper-style throughput formula `T = frequency × block length / (cycles per iteration × iterations)` gives **237.36 Mb/s coded-bit throughput at ten iterations** and **118.68 Mb/s at twenty iterations**, using 142.857 MHz, 648 bits, and 39 cycles. These values exclude startup, loading, and readback overhead; they are calculations, not measured board throughput.

## Build and simulation

Run from the repository root. Install NumPy for the Python models: `python3 -m pip install -r requirements.txt`.

```sh
vivado -mode batch -source vivado/build_board.tcl
sh sim/run_regression_demo.sh
```

The board script uses `rtl/*.sv`, `vivado/zed_demo.xdc`, and top `zed_demo_top`. That XDC constrains the board's `GCLK` to 10 ns; Vivado derives the MMCM's 7 ns decoder clock. `vivado/clk.xdc` is for a direct-`clk` out-of-context core, so do not add it to the board build.

The regression scripts and Python generators in this GitHub copy have been updated to point at `.sv` RTL and project-relative paths. The measured reports belong to the untouched source snapshot; no new Vivado implementation has been run on this prepared copy. The existing `sim/demo_rtl.txt` and `sim/demo_model.txt` agree on all eight stored frames. Other regression flows still need a fresh run on the destination machine.

`synth_genus.tcl` targets the pipelined decoder core, not the FPGA board wrapper. Set `GENUS_LIB_DIR` to the directory containing `fast_vdd1v0_basicCells.lib` and run Genus with SystemVerilog support. No successful ASIC timing, area, or power result is included here.

## GitHub

Generated Vivado projects, checkpoints, logs, and simulator binaries are ignored; the board reports are tracked. This directory is a separate copy, so the original working folder and full backup remain untouched. To publish, create an empty GitHub repository, then set its URL as `origin` and push the `main` branch. Do not commit proprietary standard-cell libraries or machine-specific Vivado caches.

```sh
git commit -m "Add QC-LDPC decoder and board results"
git remote add origin <your-GitHub-repository-URL>
git push -u origin main
```
