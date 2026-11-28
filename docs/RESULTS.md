# Results from the supplied board implementation

All measured values below come from the six reports in `vivado/reports_board/` of the supplied working project. The reports identify Vivado 2022.2, top `zed_demo_top`, device `xc7z020clg484-1`, and 28 November 2026. They describe this source snapshot with `CLK_DIV=7`.

| Metric | Result | Source |
| --- | ---: | --- |
| Input `GCLK` | 10.000 ns / 100.000 MHz | `timing_impl.rpt`, Clock Summary |
| Generated decoder clock `g_mmcm.clk0` | 7.000 ns / 142.857 MHz | `timing_impl.rpt`, Clock Summary |
| Worst setup slack | **+0.098 ns** | `timing_impl.rpt`, Design Timing Summary |
| Total negative slack / failing endpoints | **0 ns / 0** | `timing_impl.rpt`, Design Timing Summary |
| Slice LUTs | 37,131 / 53,200 (69.80%) | `util_impl.rpt`, Slice Logic |
| Slice registers | 27,151 / 106,400 (25.52%) | `util_impl.rpt`, Slice Logic |
| Block-RAM tiles | 3 / 140 (2.14%): 2 RAMB36E1 and 2 RAMB18E1 primitives | `util_impl.rpt`, Memory |
| Total on-chip power | 0.915 W estimated; 0.796 W dynamic, 0.120 W static | `power_impl.rpt`, Summary |

The power report labels its estimate **Low confidence** and shows no simulation activity file. Its figure should not be described as measured board power. The BRAM total is for the whole demo design; it does not establish that the decoder APP storage itself is in BRAM.

## Throughput calculation

The pipelined RTL specifies `P=39` clocks per iteration and a maximum of 20 iterations. The codeword has 648 coded bits and 324 information bits. Using the reported generated clock of 142.857 MHz in the supplied formula:

`T_coded = (142.857 MHz × 648 bits) / (39 × NOI) = 2373.626 / NOI Mb/s`.

| Iterations (`NOI`) | Coded-bit throughput | Information-bit throughput at rate 1/2 |
| ---: | ---: | ---: |
| 1 | 2,373.63 Mb/s | 1,186.81 Mb/s |
| 5 | 474.73 Mb/s | 237.36 Mb/s |
| 10 | 237.36 Mb/s | 118.68 Mb/s |
| 20 | 118.68 Mb/s | 59.34 Mb/s |

These are **formula-based estimates**, not observed frame rates. The formula omits the core's 41-clock initial flush, final decision latency, loading 24 input blocks, and reading 24 output blocks. It therefore overstates end-to-end throughput, especially for low iteration counts. The actual iteration count varies by input frame.

## Stored demo comparison

`sim/demo_rtl.txt` and `sim/demo_model.txt` both contain eight frame summaries. They match exactly: the first six frames converged in 3–14 iterations and decoded without bit errors; the last two reached 20 iterations without convergence, with 2 and 95 bit errors respectively. These are saved regression results from the supplied project, not a new run on this GitHub copy.
