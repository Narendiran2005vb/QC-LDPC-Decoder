# Vivado results and comparison

These values are taken from the supplied `vivado/reports_<type>/` files for the IEEE 802.11n rate-1/2, 648-bit decoder. All reports target the Zynq-7020 (`xc7z020clg484-1`). **Board was constrained at 7 ns for its generated decoder clock; the out-of-context cores were constrained at 5 ns.** A passing board row therefore does not mean its core meets the 200 MHz out-of-context target. See [README.md](README.md) and [Vivado usage](vivado/README.md) for the tops and reproduction commands.

## Report availability

| Type / top | Report files supplied | Result stage |
| --- | --- | --- |
| `board` / `zed_demo_top` | `timing_synth.rpt`, `util_synth.rpt`, `util_hier_synth.rpt`, `timing_impl.rpt`, `util_impl.rpt`, `power_impl.rpt` | Full board synthesis and implementation |
| `pipe` / `ldpc_pipe_core` | `timing_synth.rpt`, `util_synth.rpt`, `timing_impl.rpt`, `util_impl.rpt`, `power_impl.rpt` | Core synthesis and implementation |
| `zed` / `ldpc_decoder_zed` | Same five as `pipe` | Core synthesis and implementation |
| `serial` / `ldpc_decoder_top` | `timing_synth.rpt`, `util_synth.rpt` | Synthesis only |
| `par` / `ldpc_decoder_par` | No `.rpt` files in `reports_par/` | No result available |

The report links below are the checked-in raw evidence. `board` uses `zed_demo.xdc` and the MMCM generated clock; core runs use `clk.xdc`. Positive WNS means the specified setup timing is met. TNS is the sum of negative setup slack at failing endpoints.

## Timing comparison

| Type | Clock checked | Synthesis WNS / TNS | Routed WNS / TNS | Routed failing endpoints | Outcome at that target |
| --- | ---: | ---: | ---: | ---: | --- |
| [board](vivado/reports_board/timing_impl.rpt) | 7 ns / 142.857 MHz decoder; 10 ns input `GCLK` | +2.137 / 0 ns | **+0.098 / 0 ns** | 0 | **Meets timing** |
| [pipe](vivado/reports_pipe/timing_impl.rpt) | 5 ns / 200 MHz | +0.857 / 0 ns | **−0.174 / −1.386 ns** | 28 | **Fails routed timing** narrowly |
| [zed](vivado/reports_zed/timing_impl.rpt) | 5 ns / 200 MHz | −21.795 / −131,648.688 ns | **−34.330 / −239,575.938 ns** | 16,831 | **Fails timing** substantially |
| [serial](vivado/reports_serial/timing_synth.rpt) | 5 ns / 200 MHz | **−35.457 / −770,909.562 ns** | Not supplied | Not supplied | **Fails synthesis timing**; no routed result |
| `par` | Not documented by a report | Not supplied | Not supplied | Not supplied | No comparison possible |

The `pipe` core is close at 200 MHz after routing, while the board version passes at the slower 142.857 MHz generated clock. The `zed` and `serial` alternatives have large violations at their 200 MHz target. Synthesis slack is not a substitute for routed timing: `pipe` changes from +0.857 ns in synthesis to −0.174 ns after implementation. The `par` row must remain blank until a report exists.

## Resource comparison

All utilization figures below are from the matching stage of each [utilization report](vivado/reports_board/util_impl.rpt). The Zynq-7020 has 53,200 slice LUTs, 106,400 slice registers, and 140 block-RAM tiles.

| Type | Stage | Slice LUTs | Slice registers | Block-RAM tiles | Interpretation |
| --- | --- | ---: | ---: | ---: | --- |
| [board](vivado/reports_board/util_impl.rpt) | Implemented | 37,131 (69.80%) | 27,151 (25.52%) | 3 (2.14%) | Full demo includes ROM, clocking, loader, checker, and core. |
| [pipe](vivado/reports_pipe/util_impl.rpt) | Implemented | 36,589 (68.78%) | 26,977 (25.35%) | 0 | Core only. The APP storage is not evidenced as BRAM by this result. |
| [zed](vivado/reports_zed/util_impl.rpt) | Implemented | 42,723 (80.31%) | 8,807 (8.28%) | 0 | More LUTs, fewer registers than `pipe`; misses the 200 MHz target. |
| [serial](vivado/reports_serial/util_synth.rpt) | Synthesized | 62,191 (116.90%) | 21,410 (20.12%) | 0 | LUT estimate exceeds device capacity; no implementation report. |
| `par` | — | — | — | — | No report available. |

The board BRAM use is three **tiles**, comprising two RAMB36E1 and two RAMB18E1 primitives in [util_impl.rpt](vivado/reports_board/util_impl.rpt). These are whole-design counts; do not infer that APP memory or the 27 logical CTV banks were physically mapped to BRAM. Board versus core area includes different surrounding logic. The serial row is post-synthesis, so its count is not directly equivalent to implemented counts.

## Power comparison

| Type | Estimated total on-chip power | Dynamic / static | Report confidence |
| --- | ---: | ---: | --- |
| [board](vivado/reports_board/power_impl.rpt) | **0.915 W** | 0.796 / 0.120 W | Low |
| [pipe](vivado/reports_pipe/power_impl.rpt) | **1.506 W** | 1.377 / 0.129 W | Medium |
| [zed](vivado/reports_zed/power_impl.rpt) | **3.088 W** | 2.906 / 0.182 W | Medium |
| `serial`, `par` | Not supplied | — | — |

Power is a Vivado estimate, not a board measurement. The runs use different clock frequencies and possibly different activity assumptions, so the table is a report comparison rather than a controlled energy-efficiency experiment. The board power report explicitly says no simulation activity file was used and labels confidence Low.

## Formula-based throughput for the implemented board

The `pipe` RTL specifies `P=39` cycles per iteration, and the codeword has 648 coded bits (324 information bits). Using the **implemented board clock** of 142.857 MHz and the requested formula `T = frequency × block length / (cycles per iteration × iterations)` gives:

`T_coded = 142.857 × 648 / (39 × NOI) = 2373.626 / NOI Mb/s`.

| Iterations (`NOI`) | Coded-bit throughput | Information-bit throughput, rate 1/2 |
| ---: | ---: | ---: |
| 1 | 2,373.63 Mb/s | 1,186.81 Mb/s |
| 5 | 474.73 Mb/s | 237.36 Mb/s |
| 10 | 237.36 Mb/s | 118.68 Mb/s |
| 20 | 118.68 Mb/s | 59.34 Mb/s |

These are **calculated iteration-window rates**, not measured end-to-end throughput. The formula omits the 41-cycle flush, decision latency, 24-block input loading, and 24-block output readback. The `serial`, `zed`, and `par` results have different schedules and lack comparable measured per-frame cycle counts here, so applying the same 39-cycle CPI to them would be incorrect.

## Saved functional comparison

The supplied `sim/demo_rtl.txt` and `sim/demo_model.txt` agree on all eight stored board-demo frames. Frames 0–5 converge in 3–14 iterations with zero bit errors. Frames 6 and 7 reach 20 iterations without convergence, with 2 and 95 bit errors. These are saved outputs, not a new simulation of the GitHub copy.
