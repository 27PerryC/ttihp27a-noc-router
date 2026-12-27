![](../../workflows/gds/badge.svg) ![](../../workflows/docs/badge.svg) ![](../../workflows/test/badge.svg)

# 3x3 NoC router (Tiny Tapeout IHP27a)

A 3-input, 3-output, 8-bit packet router for one Tiny Tapeout tile on IHP
SG13CMOS5L (`ihp-sg13cmos5l`), implemented with the official Tiny Tapeout
LibreLane flow. Each input has a depth-2 FIFO and each output a depth-2
stage with round-robin arbitration. All transfers use ready/valid
handshakes with backpressure.

## Project status

Submitted to the Tiny Tapeout IHP27a shuttle on December 26, 2026.
Fabrication and silicon validation are pending. Every result in this README
comes from simulation, formal proofs, static timing or physical
verification. None is a silicon measurement.

| Stage | Status (December 26, 2026) |
| --- | --- |
| Submission | Tiny Tapeout project 8011, submitted commit [`f342977`](https://github.com/27PerryC/ttihp27a-noc-router/commit/f342977969cd94c76683fd11a23380dbfb19139a) |
| Shuttle integration | [Official shuttle pull request #154](https://github.com/TinyTapeout/tinytapeout-ihp-27a/pull/154): both integration checks passed, including all 10 prechecks; the pull request is open and not yet merged |
| Fabrication | Pending; the shuttle closes on March 8, 2027 |
| Silicon validation | Pending; no chips yet |
| Layout | [Interactive 3D GDS viewer](https://27perryc.github.io/ttihp27a-noc-router/) |

Commits after `f342977` change documentation only.

<p align="center">
  <a href="images/01_full_chip.png"><img src="images/01_full_chip.png" width="750" alt="Routed layout of the router tile"></a>
</p>
<p align="center"><sub>
Routed layout of the full tile, 202.08 × 154.98 µm, IHP SG13CMOS5L 130 nm,
rendered from the final GDS with KLayout. Metal1 is blue, Metal2 magenta,
Metal3 teal and Metal4 amber. The wide amber column pairs are the Metal4
power stripes, and the short stubs along the top edge are the tile pins.
</sub></p>
<p align="center"><b><a href="https://27perryc.github.io/ttihp27a-noc-router/">Open the interactive 3D GDS viewer</a></b><br>
<sub>Built by this repository's GitHub Actions <code>gds</code> workflow from the same sources.</sub></p>

| Implementation highlights | |
| --- | --- |
| Technology | IHP SG13CMOS5L 130 nm, one 1×1 tile (202 × 155 µm) |
| Standard cells | 1,164 cells, 20,477 µm² |
| Utilization | 70.8% of the core area |
| Internal timing target | 20 ns (50 MHz) at the tile pins, slow, typical and fast corners |
| Setup WNS | +9.253 ns (slow corner), TNS 0 |
| Hold WNS | +0.115 ns (fast corner), TNS 0 |
| Estimated power | 1.82 mW at 50 MHz (typical corner, vectorless activity) |
| DRC / LVS | 0 errors / 0 errors |
| Tiny Tapeout precheck | pass, 10 of 10 checks (GitHub Actions and the shuttle pull request) |

## Architecture and interface

| Item | Value |
| --- | --- |
| Ports | 3 inputs and 3 outputs; any input can reach any output, including its own index (loopback) |
| Datapath | 8 bits, with a 2-bit destination per byte (value 3 sets a sticky error flag) |
| Buffering | 2-entry FIFO per input, 2-entry stage per output |
| Arbitration | Round robin per output (see [Verification](#verification) for the fairness check) |
| Flow control | Ready/valid with backpressure; a refused offer can be withdrawn and retried |
| Clocking and reset | One clock domain; reset through a two-flop synchronizer |

The tile has 24 user I/O, so the three ports share the pins. A 2-bit
selector, `SEL` on `uio[3:2]`, picks the input that is written and the
output that is read in the same cycle. `SEL` = 3 selects no port and shows
a status byte.

| Signal | Pins | Direction |
| --- | --- | --- |
| Ingress byte | `ui[7:0]` | in |
| Destination | `uio[1:0]` | in |
| `SEL` | `uio[3:2]` | in |
| `IN_VALID`, `OUT_READY` | `uio[4]`, `uio[5]` | in |
| `IN_READY`, `OUT_VALID` | `uio[6]`, `uio[7]` | out |
| Egress byte, or status while `OUT_VALID` is low | `uo[7:0]` | out |

### Clock targets

The design has two different clock figures:
- **Internal implementation constraint: 20 ns (50 MHz).** The flow
  constrains `clk` at the tile pins with 20% input and output delay and
  0.25 ns clock uncertainty. All slack values in this README refer to this
  constraint, and it is met in all three corners.
- **External operating target: 10 MHz** (`clock_hz` in `info.yaml`). The
  path through the chip pads and the Tiny Tapeout multiplexer is outside
  the tile's timing analysis. It was modeled at 10 MHz with the published
  IHP27a delay budgets and assumed host and board timing. In that model the
  outputs can be sampled 70–98 ns after the rising edge, with at least
  14 ns of margin at 84 ns. This window is modeled, not measured.

The [datasheet](docs/info.md) gives the host protocol, the rule that
avoids deadlock with a shared selector, the reset behavior and the
assumptions of the external timing model.

## Physical implementation results

The results come from the official Tiny Tapeout flow, LibreLane 3.1.0 with
IHP-Open-PDK `e73adb40`, run on these exact sources and `src/config.json`.
Two kinds of run produced them:
- **Local runs** in the official LibreLane container image. A rebuild from a
  clean checkout reproduced the netlist byte for byte and the GDS geometry
  exactly.
- **This repository's GitHub Actions** (the `gds` workflow, December 2026),
  which use a separately installed LibreLane 3.1.0. Their netlist is
  byte-identical to the local one, the GDS geometry is identical, and every
  timing, area, DRC, LVS and antenna metric matches.

| Metric | Result |
| --- | --- |
| Die (one 1×1 tile) | 202 × 155 µm (31,318 µm²) |
| Standard cells | 1,164 cells, 20,477 µm², 70.8% of the core area |
| Of which clock buffers | 41 (1,686 µm²) |
| Of which hold-repair buffers | 206 |
| Flip-flops | 150 |
| Clock constraint | 20 ns (50 MHz), with 20% I/O delay and 0.25 ns clock uncertainty |
| Setup, worst slack | +9.253 ns (slow corner, 1.08 V, 125 °C), total negative slack 0 |
| Hold, worst slack | +0.115 ns (fast corner, 1.32 V, −40 °C), total negative slack 0 |
| Timing corners | Slow, typical and fast, all with zero setup or hold violations |
| Slew, capacitance and fanout violations | 0 in every corner |
| Power (estimate) | 1.82 mW at 50 MHz, flow default (typical) corner, vectorless default switching activity |

Extraction uses the flow's single nominal RC corner. The power figure is a
tool estimate with assumed activity; at the 10 MHz operating clock the
dynamic part would be lower.

<table>
  <tr>
    <td width="50%" valign="top">
      <a href="images/02_placement.png"><img src="images/02_placement.png" width="100%" alt="Standard-cell placement"></a>
      <br><sub><b>Standard-cell placement</b> (OpenROAD, final database).
      Flip-flops are green. Clock buffers and the small clock load cells are
      olive, hold-repair delay cells cyan, fanout and input buffers magenta,
      and tie cells red. Black outlined cells are logic, filler and decap
      cells.</sub>
    </td>
    <td width="50%" valign="top">
      <a href="images/03_clock_tree.png"><img src="images/03_clock_tree.png" width="100%" alt="Clock tree"></a>
      <br><sub><b>Clock tree</b> (OpenROAD, final database). The clock
      enters at the top pin (triangle). The 42 routed clock nets are
      highlighted, with the clock buffers and load cells (olive) and the 150
      flip-flops (green) they drive. No clock buffer drives more than 8
      loads.</sub>
    </td>
  </tr>
</table>

Select either image to open it at full resolution.

### Clock tree, hold repair and the timing–area tradeoff

**Clock tree.** The flow builds an H-tree of buffers from the clock pin to
the 150 flip-flops. With the template default, the tree synthesis inserted
no buffers on the upper levels of this small tree. The root buffer then
drove 16 loads, twice the cell library's limit of 8. The flow's own checks
passed; signoff timing reported the fanout violation. Setting
`CTS_DISTANCE_BETWEEN_BUFFERS` to 100 µm forces buffers along the trunk,
and the worst clock fanout becomes 8. This was a one-variable experiment:

| Buffer distance | Fanout violations | Clock buffers | Area used | Power (estimate) |
| --- | --- | --- | --- | --- |
| default (0) | 1 | 49 (1,874 µm²) | 70.90% | 1.842 mW |
| 50 µm | 0 | 55 (2,016 µm²) | 71.84% | 1.883 mW |
| **100 µm (used)** | **0** | **41 (1,686 µm²)** | **70.75%** | **1.823 mW** |

100 µm removes the violation with fewer clock buffers, less area and less
power than the default. The clock latency skew between flip-flops is
0.04–0.08 ns (fast to slow corner), and insertion delay is at most 0.51 ns
in the slow corner. The clock skew that the timing tool reports,
0.28–0.30 ns, includes the 0.25 ns clock uncertainty.

**Hold repair.** A hold check requires that data launched at a clock edge
not reach the capturing flip-flop before that flip-flop has captured the
previous value. Many paths here are short, for example flip-flop to
flip-flop through one or two gates. The constraints apply the 0.25 ns clock
uncertainty to hold checks as well as setup checks, so every reported hold
slack already includes it. After clock tree synthesis, the resizer
(`repair_timing -hold`) repairs every endpoint whose reported hold slack is
below its 0.1 ns margin (`PL_RESIZER_HOLD_SLACK_MARGIN`). This step runs
before routing, so its wire delays are estimates. It found 148 such
endpoints and inserted 206 delay buffers. The flow runs no further hold
repair after routing.
After detailed routing and extraction, the worst hold slack is +0.115 ns
(fast corner) and the setup worst slack is +9.253 ns, with no setup or hold
violations in any of the three corners. None of the hold buffers connects
to a port or an input buffer.

**Tradeoff.** The design has a lot of setup slack (+9.25 ns of 20 ns), so
the binding constraint is hold, not speed. Closing hold cost area:
- placement repair: 15,373 µm² at 53% utilization;
- after clock tree synthesis: 17,113 µm²;
- after hold repair: 20,477 µm² at 70.8%.

Hold repair added about 3,360 µm² (+20%); the clock tree added about
1,740 µm². Because setup slack is large, the added delay did not reduce the
50 MHz timing closure. Relaxing the uncertainty or the hold margin would
save area but weaken the timing guarantee, so the constraints were left
unchanged. The design still routes with no congestion overflow and no DRC
violations.

### Routing and physical verification

<p align="center">
  <a href="images/05_routing_closeup.png"><img src="images/05_routing_closeup.png" width="750" alt="Detailed routing close-up"></a>
</p>
<p align="center"><sub>
A 24 × 16 µm window at the center of the core, from the final GDS (KLayout).
Every drawn layer is shown, from diffusion (green) and gate poly (red) up to
Metal4 (amber; a power stripe is at the right). The light squares are
contacts and vias.
</sub></p>

| Check | Local run | GitHub Actions |
| --- | --- | --- |
| Routing | 32,053 µm of wire, 6,548 vias, no congestion overflow | identical |
| Detailed-routing DRC | 0 violations | 0 violations |
| Magic DRC | 0 errors | 0 errors |
| LVS | 0 errors | 0 errors |
| Antenna | 0 violations | 0 violations |
| Tiny Tapeout precheck, including the KLayout SG13CMOS5L DRC | advisory run, pass | pass, 10 of 10 checks |

The precheck that runs in GitHub Actions is the authoritative one for Tiny
Tapeout, and it passed again, 10 of 10, in the shuttle pull request. The
`viewer` job of the same workflow publishes the layout to
GitHub Pages as the
[interactive GDS viewer](https://27perryc.github.io/ttihp27a-noc-router/).

<details>
<summary><b>Power distribution network</b></summary>
<p align="center">
  <a href="images/04_power_distribution.png"><img src="images/04_power_distribution.png" width="750" alt="Power distribution network"></a>
</p>
<p align="center"><sub>
Power and ground nets only (OpenROAD, final database). Metal1
standard-cell rails (blue) run along every row and are strapped by four
pairs of vertical Metal4 VPWR/VGND stripes (green).
</sub></p>

The flow's power-grid check reports 0 violations on VPWR and on VGND. Its
static IR-drop estimate is 0.56 mV worst case, with vectorless activity.
LVS passes with the supplies connected.
</details>

## Verification

| Check | Where | Result |
| --- | --- | --- |
| cocotb host-protocol test on the RTL (`test/test.py`) | local and the GitHub Actions `test` workflow | pass |
| The same test on the final gate-level netlist | local and the GitHub Actions `gl_test` job | pass |
| Final netlist equivalent to the RTL (unbounded sequential proof, three cell-library corners) | local | proved |
| Timing-annotated (SDF) gate-level simulation in the slow, typical and fast corners, at 50 MHz and at 10 MHz with modeled board delays | local | pass |
| Drain bound: the documented drain empties the router within 24 cycles | local, formal | proved |
| Round-robin fairness bound | local, simulation | no violation |
| Fault injection: injected RTL faults detected by `test/test.py` | local | 8 of 8 |

The cocotb runs check function only. The timing-annotated runs use the
flow's extracted delays.

### Assumptions behind the drain and fairness claims

**Drain bound (formal, unbounded).** A model checker (ABC PDR) proved the
property on the RTL. The proof that the final netlist is equivalent to the
RTL carries it to the netlist. The assumptions are:
- **Starting state:** any state reachable from reset, with `ena` high. The
  ingress byte, destination, `SEL`, `IN_VALID`, `OUT_READY` and `rst_n` are
  unconstrained before the drain starts. This covers stalled offers, full
  FIFOs, head-of-line blocking and reset during traffic.
- **Host during the drain:** `rst_n` high, `IN_VALID` low, `OUT_READY`
  high, and `SEL` stepping 0, 1, 2, 0, … once per clock cycle, starting
  at 0.
- **Proved:** from 24 cycles after the drain starts, `OUT_VALID` stays
  low, so all 12 buffer entries are empty and stay empty.
- **Tightness:** a counterexample exists at 23 cycles, so 24 is the
  exact bound. It matches the worst case of 8 bytes bound for one output
  (2 in its stage and 2 in each input FIFO), which is served once every 3
  cycles. At 10 MHz, 24 cycles is 2.4 µs.
- **Not proved:** other `SEL` orders or dwell times.

**Round-robin fairness (simulation).** A reference model checks every
cycle that while an input continuously requests an output, at most two
competing grants to that output are accepted before that input is served.
It ran in unit, core and pin-level simulations with fixed random seeds. It
is a simulation check, not a formal proof. A grant counts only when the
byte is accepted, so the bound gives no time limit unless the host keeps
reading that output. Liveness also assumes the host visits every output
that holds data.

### Reproducibility

The flow is pinned: LibreLane 3.1.0, IHP-Open-PDK `e73adb40` and the
`ttihp27a` version of the Tiny Tapeout GitHub actions. Two separate
installations of the same flow, the official container image and the
GitHub Actions runner, produced a byte-identical netlist, identical GDS
geometry and identical timing, area and physical-check metrics.

## Testing

```sh
cd test
pip install -r requirements.txt
make -B                                        # RTL simulation
python -m cocotb_tools.check_results results.xml
```

[`test/README.md`](test/README.md) describes the test and the gate-level
run. In GitHub Actions, the `test` workflow runs the RTL simulation. The
`gds` workflow builds the GDS, runs the precheck and repeats the test on the
gate-level netlist.

## Repository

| Path | Contents |
| --- | --- |
| `src/` | Verilog sources and the LibreLane configuration (`config.json`) |
| `test/` | cocotb testbench (RTL and gate level); see `test/README.md` |
| `docs/info.md` | Datasheet |
| `images/` | The layout images in this README |
| `info.yaml` | Tiny Tapeout project metadata |
| `.github/workflows/` | Official Tiny Tapeout GDS, precheck, gate-level test, viewer and docs workflows |

## License and attribution

Apache License 2.0 (see `LICENSE`).
- **Original work by Carson Perry:** the router RTL in `src/`, the
  directed test in `test/test.py`, the datasheet text and the layout
  images in `images/`.
- **From the Tiny Tapeout
  [ttihp-verilog-template](https://github.com/TinyTapeout/ttihp-verilog-template)
  (Apache-2.0):** the repository structure, the workflows, `.gitignore`,
  `LICENSE`, `test/requirements.txt`, and the skeletons of `info.yaml`,
  `docs/info.md`, `src/config.json`, `test/Makefile`, `test/tb.v`,
  `test/tb.gtkw`, `test/README.md` and `test/test.py`.

Each template-derived file that was changed carries a notice describing
the change. This README replaces the template's README.

The layout images were rendered with KLayout and OpenROAD from this
design's GDS and OpenDB database. The standard-cell layouts they show come
from IHP-Open-PDK (Apache-2.0).

Learn more about Tiny Tapeout at https://tinytapeout.com.
